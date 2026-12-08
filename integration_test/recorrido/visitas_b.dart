// Visitas del grupo B del recorrido de iOS (#815): ubicaciones, personas, notas y agenda.
//
// Cada visita arranca desde una pestaña de Inicio y llega por la UI real (la hoja de una casa de la Lista, la
// ficha, las notas, la agenda…). Ninguna GUARDA nada: se fotografían los formularios vacíos, con errores y con
// texto escrito, y se sale por «Descartar» o por el atrás. Lo que cambia datos o programa notificaciones
// (`agendar_boton`, «Guardar …» válido, «Restaurar», «Cobrar», `comparar_conservar_y_unir`, elegir una ubicación
// alternativa, «Entregado hoy», …) NO se toca. La única siembra propia es la del par de duplicados
// (`sembrarDuplicados`), en la última visita de la lista.
//
// Los datos son los de `semilla.dart`: María (Mataojo 2044: venta con saldo, entrega pendiente, notas, agenda de
// mañana), Pedro (Grecia 3307: cuotas), Jorge (Av. Italia 1234: ficha vacía, sin teléfono) y el edificio de
// Av. Brasil 2700 (3B con Lucía, 4A vacío).
//
// Orden: las de la Lista, las de la Agenda, las del Mapa (dejan una casa elegida: terminan cerrándola) y, al
// final, la de duplicados (agrega dos casas que ven todas las visitas que sigan).
import 'dart:async';
import 'dart:math' as math;

import 'package:colportores_mobile/core/database/database_providers.dart' show dbLocalProvider;
import 'package:colportores_mobile/features/mapa/presentation/pages/notas_borradas_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/notas_de_persona_page.dart';
import 'package:flutter/material.dart';

import 'pasos.dart';
import 'semilla.dart';

// ---------------------------------------------------------------------------------------------------------
// Claves que `lib/` arma con una variable (por eso no están escritas completas): se verifican a mano.

const _pestanaHistorial = 'hoja_casa_pestana_historial';
const _pestanaNotas = 'hoja_casa_pestana_notas';
const _avisoDuplicados = 'lista_aviso_duplicados';
const _filtroConSaldo = 'ficha_filtro_conSaldo';
const _dia2 = 'agendar_dia_2';

/// Widgets de cada pantalla desde los que se encuentra su lista que se desliza (`_desplazableDe`).
const _anclaFicha = 'ficha_telefono';
const _anclaDetalle = 'detalle_agenda_titulo';
const _anclaAgenda = 'agenda_filas';

/// La clave de la fila de la casa en la hoja del Mapa («Cercanía»).
String _filaDelMapa(String ubicacionId) => 'mapa_fila_$ubicacionId';

const _unSegundo = Pausa(Duration(seconds: 1));

/// Una nota de más de 5000 caracteres: pasa el límite blando y el formulario avisa (deja guardar).
final _notaLarga = 'Una nota muy larga para ver el aviso del límite. ' * 110;

// ---------------------------------------------------------------------------------------------------------
// Pasos que se repiten

/// Abre la hoja de la casa de la Lista y la sube a «arriba» (pestañas Personas, Historial y Notas).
List<Paso> _hojaArriba(String ubicacionId) => [
  K(ubicacionId, navega: false),
  const Espera('hoja_casa_asa_de_la_lista'),
  _unSegundo,
  const K('hoja_casa_asa_de_la_lista', navega: false, ultimo: true),
  const Espera('hoja_casa_pestanas'),
  _unSegundo,
];

/// Abre la ficha de la persona de la casa (la hoja arriba de la Lista, `hoja_casa_abrir_persona`).
List<Paso> _fichaDe(String ubicacionId) => [
  ..._hojaArriba(ubicacionId),
  const K('hoja_casa_abrir_persona', ultimo: true),
  const Espera('ficha_telefono'),
  _unSegundo,
];

/// Escribe en el campo número [indice] (de [total]) de la pantalla de más arriba: los formularios de
/// persona no tienen claves en sus campos.
Fn _escribirEnCampo(String nombre, int total, int indice, String texto) =>
    Fn(nombre, (robot) async {
      final campos = _camposDeTexto();
      if (campos.length < total) {
        throw StateError('Se esperaban $total campos de texto y hay ${campos.length}');
      }
      final campo = campos[campos.length - total + indice];
      campo.userUpdateTextEditingValue(
        TextEditingValue(
          text: texto,
          selection: TextSelection.collapsed(offset: texto.length),
        ),
        SelectionChangedCause.keyboard,
      );
      await robot.pausa(const Duration(milliseconds: 400));
    });

/// Escribe [texto] en el campo cuyo texto hoy dice [actual] (el último del árbol: el de la pantalla de arriba).
Fn _escribirDonde(String nombre, String actual, String texto) => Fn(nombre, (robot) async {
  final campo = _camposDeTexto().lastWhere(
    (c) => c.widget.controller.text == actual,
    orElse: () => throw StateError('No hay un campo que diga «$actual»'),
  );
  campo.userUpdateTextEditingValue(
    TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    ),
    SelectionChangedCause.keyboard,
  );
  await robot.pausa(const Duration(milliseconds: 400));
});

/// Todos los `EditableText` del árbol, en orden (los de la pantalla de más arriba van al final).
List<EditableTextState> _camposDeTexto() {
  final campos = <EditableTextState>[];
  void visitar(Element e) {
    if (e is StatefulElement && e.state is EditableTextState) {
      campos.add(e.state as EditableTextState);
    }
    e.visitChildren(visitar);
  }

  final raiz = WidgetsBinding.instance.rootElement;
  if (raiz != null) visitar(raiz);
  return campos;
}

/// El `Scrollable` vertical de la pantalla que contiene al widget con [ancla]: el de un ancestro y, si el ancla es
/// la propia lista (`agenda_filas`), el de un descendiente. Las pestañas de Inicio siguen en el árbol bajo las
/// pantallas apiladas, así que «el último Scrollable del árbol» no sirve: se parte de un widget de esa pantalla.
/// Si no se encuentra el ancla se usa el último que se puede desplazar.
ScrollableState? _desplazableDe(String ancla) {
  Element? punto;
  final desplazables = <ScrollableState>[];
  void buscar(Element e) {
    if (e.widget.key == Key(ancla)) punto = e;
    if (e is StatefulElement) {
      final estado = e.state;
      if (estado is ScrollableState &&
          estado.position.hasContentDimensions &&
          estado.position.maxScrollExtent > 0 &&
          axisDirectionToAxis(estado.axisDirection) == Axis.vertical) {
        desplazables.add(estado);
      }
    }
    e.visitChildren(buscar);
  }

  final raiz = WidgetsBinding.instance.rootElement;
  if (raiz != null) buscar(raiz);
  final elemento = punto;
  if (elemento != null) {
    final delAncestro = Scrollable.maybeOf(elemento, axis: Axis.vertical);
    if (delAncestro != null) return delAncestro;
    ScrollableState? delDescendiente;
    void bajar(Element e) {
      if (delDescendiente != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        delDescendiente = e.state as ScrollableState;
        return;
      }
      e.visitChildren(bajar);
    }

    elemento.visitChildren(bajar);
    if (delDescendiente != null) return delDescendiente;
  }
  return desplazables.lastOrNull;
}

/// Desliza la pantalla del [ancla] hasta que exista el widget con [clave] (o el `Text` [texto]): las listas
/// perezosas (la ficha, la agenda) no construyen lo que queda lejos de la vista, y el robot solo espera.
Future<void> _traerClave(ManosDelRobot robot, String ancla, {String? clave, String? texto}) async {
  bool hay() => clave != null ? robot.hayClave(clave) : robot.hayTexto(texto!);
  for (var vuelta = 0; vuelta < 40 && !hay(); vuelta++) {
    final desplazable = _desplazableDe(ancla);
    if (desplazable == null) break;
    final posicion = desplazable.position;
    final alFinal = posicion.pixels >= posicion.maxScrollExtent - 1;
    posicion.jumpTo(alFinal ? 0 : math.min(posicion.pixels + 400, posicion.maxScrollExtent));
    await robot.pausa(const Duration(milliseconds: 250));
  }
  // Lo que se lee de la base puede tardar en llegar (la sección «COBRANZA» de la ficha): se espera al final.
  for (var vuelta = 0; vuelta < 60 && !hay(); vuelta++) {
    final desplazable = _desplazableDe(ancla);
    desplazable?.position.jumpTo(desplazable.position.maxScrollExtent);
    await robot.pausa(const Duration(milliseconds: 500));
  }
  if (!hay()) {
    final posicion = _desplazableDe(ancla)?.position;
    throw StateError(
      'No apareció ${clave ?? texto} al deslizar la pantalla '
      '(posición ${posicion?.pixels} de ${posicion?.maxScrollExtent}; ancla $ancla)',
    );
  }
  // Ya existe: se lo lleva al borde de arriba (con la lista toda construida no hizo falta deslizar, y la
  // captura tiene que mostrar lo que se pidió, no el principio de la pantalla).
  final elemento = _ultimoElemento(
    (e) => clave != null ? e.widget.key == Key(clave) : _textoDe(e) == texto,
  );
  if (elemento != null && elemento.renderObject != null) {
    try {
      await Scrollable.ensureVisible(
        elemento,
        alignment: 0.05,
        duration: const Duration(milliseconds: 200),
      );
    } on Object {
      // Sin lista que se deslice: ya está a la vista.
    }
    await robot.pausa(const Duration(milliseconds: 500));
  }
}

String? _textoDe(Element e) {
  final w = e.widget;
  return w is Text ? (w.data ?? w.textSpan?.toPlainText()) : null;
}

/// El último elemento del árbol que cumple [condicion] (el de la pantalla de más arriba).
Element? _ultimoElemento(bool Function(Element) condicion) {
  Element? encontrado;
  void visitar(Element e) {
    if (condicion(e)) encontrado = e;
    e.visitChildren(visitar);
  }

  final raiz = WidgetsBinding.instance.rootElement;
  if (raiz != null) visitar(raiz);
  return encontrado;
}

Fn _traer(String nombre, {required String ancla, String? clave, String? texto}) =>
    Fn(nombre, (robot) => _traerClave(robot, ancla, clave: clave, texto: texto));

/// Lleva la pantalla del [ancla] hasta el final (la lista perezosa se completa al llegar: se repite).
Future<void> _alFinal(ManosDelRobot robot, String ancla) async {
  for (var vuelta = 0; vuelta < 4; vuelta++) {
    final desplazable = _desplazableDe(ancla);
    if (desplazable == null) return;
    desplazable.position.jumpTo(desplazable.position.maxScrollExtent);
    await robot.pausa(const Duration(milliseconds: 400));
  }
}

// ---------------------------------------------------------------------------------------------------------
// El Mapa

/// Elige una casa en la hoja «Cercanía» del Mapa: sube la hoja con el asa hasta que se vea la fila de alguna de
/// [candidatas] (el asa da la vuelta minimizada → un tercio → a la mitad) y la toca.
Future<void> _elegirEnElMapa(ManosDelRobot robot, List<String> candidatas) async {
  String? fila;
  for (var vuelta = 0; vuelta < 4 && fila == null; vuelta++) {
    for (final id in candidatas) {
      if (robot.hayClave(_filaDelMapa(id))) {
        fila = id;
        break;
      }
    }
    if (fila == null) {
      await robot.tocarClave('mapa_asa');
      await robot.pausa(const Duration(milliseconds: 1500));
    }
  }
  if (fila == null) throw StateError('No hay la fila de ninguna casa en la hoja del Mapa');
  await robot.tocarClave(_filaDelMapa(fila));
  await robot.esperar(() => robot.hayClave('hoja_casa_titulo'), 'la hoja de la casa en el Mapa');
  await robot.pausa(const Duration(milliseconds: 2500));
}

/// Sube la hoja del Mapa a la mitad (con la casa elegida se ven las pestañas): toca el asa hasta que esté la
/// [clave] de lo que se espera ver arriba (las pestañas de una casa, o los deptos de un edificio).
Future<void> _subirLaHojaDelMapa(ManosDelRobot robot, String clave) async {
  for (var vuelta = 0; vuelta < 3 && !robot.hayClave(clave); vuelta++) {
    await robot.tocarClave('mapa_asa');
    await robot.pausa(const Duration(milliseconds: 1500));
  }
  await robot.esperar(() => robot.hayClave(clave), 'la hoja de la casa arriba ($clave)');
}

// ---------------------------------------------------------------------------------------------------------
// La agenda

/// Abre la cita de entrega de la semilla (su id lo arma la app: se busca en la base).
Future<void> _abrirLaCitaDeEntrega(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  final filas = await (db.select(db.agendas)..where((a) => a.tipo.equals('ENTREGA'))).get();
  final cita = filas.where((a) => a.estado == 'PROGRAMADA').firstOrNull;
  if (cita == null) throw StateError('No hay una cita de entrega programada en la semilla');
  await _traerClave(robot, _anclaAgenda, clave: cita.id);
  await robot.tocarClave(cita.id);
  await robot.esperar(() => robot.hayClave('detalle_agenda_titulo'), 'el detalle de la entrega');
  await robot.pausa(const Duration(milliseconds: 2500));
}

/// Toca el campo del día y la hora de «Agendar visita»: según la sugerencia es la tarjeta «SUGERIDA» o el campo.
Future<void> _tocarLaFecha(ManosDelRobot robot) async {
  final clave = robot.hayClave('agendar_tarjeta_fecha')
      ? 'agendar_tarjeta_fecha'
      : 'agendar_campo_dia_y_hora';
  await robot.tocarClave(clave);
  await robot.esperar(() => robot.hayClave('agendar_hoja_listo'), 'la hoja «Día y hora»');
  await robot.pausa(const Duration(milliseconds: 1500));
}

// ---------------------------------------------------------------------------------------------------------
// Las visitas

final visitasB = <Visita>[
  // ---- Hoja de una casa, desde la Lista ----
  // María: Mataojo 2044 (la casa de las notas, la venta con saldo y la cita de mañana). Resumen, y arriba con sus
  // tres pestañas.
  const Visita('hoja-casa-lista', 'lista', [
    K(IdsDemo.ubMataojo, navega: false),
    Espera('hoja_casa_asa_de_la_lista'),
    _unSegundo,
    C('hoja-casa-lista-resumen'),
    K('hoja_casa_asa_de_la_lista', navega: false, ultimo: true),
    Espera('hoja_casa_pestanas'),
    _unSegundo,
    C('hoja-casa-lista-arriba-personas'),
    K(_pestanaHistorial, navega: false, ultimo: true),
    _unSegundo,
    C('hoja-casa-lista-arriba-historial'),
    K(_pestanaNotas, navega: false, ultimo: true),
    _unSegundo,
    C('hoja-casa-lista-arriba-notas'),
  ]),
  // Las otras casas con persona: Jorge (sin historial ni teléfono) y Pedro (cuotas y deuda).
  const Visita('hoja-casa-lista-otras', 'lista', [
    K(IdsDemo.ubItalia, navega: false),
    Espera('hoja_casa_asa_de_la_lista'),
    _unSegundo,
    C('hoja-casa-lista-jorge-resumen'),
    K('hoja_casa_asa_de_la_lista', navega: false, ultimo: true),
    Espera('hoja_casa_pestanas'),
    _unSegundo,
    C('hoja-casa-lista-jorge-arriba'),
    K('mapa_vista_previa_cerrar', navega: false, ultimo: true),
    _unSegundo,
    K(IdsDemo.ubGrecia, navega: false),
    Espera('hoja_casa_asa_de_la_lista'),
    _unSegundo,
    C('hoja-casa-lista-pedro-resumen'),
    K('hoja_casa_asa_de_la_lista', navega: false, ultimo: true),
    Espera('hoja_casa_pestanas'),
    _unSegundo,
    C('hoja-casa-lista-pedro-arriba'),
  ]),

  // ---- Ficha de una persona ----
  // María: la cuenta (comprado, entregado, pagado, saldo) con sus acciones rápidas, el teléfono, el historial y su
  // filtro, y al final la sección «COBRANZA». No se toca «Llamar», «Cobrar» ni «Entregar».
  Visita('ficha-persona-maria', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    const C('ficha-persona-maria'),
    const K('ficha_ver_telefono', navega: false),
    const C('ficha-persona-telefono-visible'),
    _traer('traer la próxima visita', ancla: _anclaFicha, clave: 'ficha_proxima_visita'),
    _unSegundo,
    const C('ficha-persona-proxima-visita'),
    _traer('traer el historial', ancla: _anclaFicha, clave: 'ficha_historial'),
    _unSegundo,
    const C('ficha-persona-historial'),
    _traer('traer el filtro «Con saldo»', ancla: _anclaFicha, clave: _filtroConSaldo),
    const K(_filtroConSaldo, navega: false),
    _unSegundo,
    const C('ficha-persona-historial-con-saldo'),
    _traer('traer la sección COBRANZA', ancla: _anclaFicha, clave: 'alternativa_sin'),
    Fn('ir al final de la ficha', (robot) => _alFinal(robot, _anclaFicha)),
    const C('ficha-persona-cobranza'),
  ]),
  // Jorge: la ficha vacía (32B·05), el menú «⋯» y «Editar persona» con una persona sin teléfono.
  Visita('ficha-persona-vacia', 'lista', [
    ..._fichaDe(IdsDemo.ubItalia),
    const Espera('ficha_hero'),
    const C('ficha-persona-vacia-jorge'),
    const K('ficha_menu', navega: false),
    _unSegundo,
    const C('ficha-persona-menu'),
  ]),
  // «Agregar teléfono» de la ficha vacía lleva a la misma edición de persona (sin teléfono).
  Visita('modificar-persona-jorge', 'lista', [
    ..._fichaDe(IdsDemo.ubItalia),
    const K('ficha_agregar_telefono'),
    _unSegundo,
    const C('modificar-persona-jorge'),
  ]),

  // ---- Modificar y alta de persona ----
  // María con teléfono: el formulario cargado, el error del nombre vacío, los errores al intentar guardar, el
  // aviso «¿Es otra persona?» y «¿Descartar lo que escribiste?». No se guarda: con datos inválidos «Guardar
  // cambios» solo marca lo que falta, y el último estado válido no se toca.
  Visita('modificar-persona', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    const K('ficha_menu', navega: false),
    const K('ficha_opcion_editar'),
    _unSegundo,
    const C('modificar-persona-maria'),
    _escribirEnCampo('vaciar el nombre', 3, 0, ''),
    const C('modificar-persona-nombre-vacio'),
    _escribirEnCampo('un teléfono con letras', 3, 2, '12ab'),
    const T('Guardar cambios'),
    _unSegundo,
    const C('modificar-persona-errores'),
    _escribirEnCampo('otro nombre', 3, 0, 'Roberto'),
    _escribirEnCampo('otro apellido', 3, 1, 'Silva'),
    _escribirEnCampo('un teléfono válido', 3, 2, '099 765 432'),
    _unSegundo,
    const C('modificar-persona-otra-persona'),
    const Atras(),
    _unSegundo,
    const C('modificar-persona-descartar'),
    const T('Seguir escribiendo'),
  ]),
  // «+ Agregar persona» de la hoja: el alta corta de una persona (32A): vacía, con el error del nombre, con
  // datos y con el aviso de descartar. No se guarda.
  Visita('alta-persona', 'lista', [
    ..._hojaArriba(IdsDemo.ubItalia),
    const K('hoja_casa_agregar_persona'),
    _unSegundo,
    const C('alta-persona-vacia'),
    const T('Guardar persona'),
    _unSegundo,
    const C('alta-persona-error-nombre'),
    _escribirEnCampo('nombre', 4, 0, 'Ana'),
    _escribirEnCampo('apellido', 4, 1, 'Rodríguez'),
    _escribirEnCampo('teléfono con letras', 4, 2, '09x'),
    const T('Guardar persona'),
    _unSegundo,
    const C('alta-persona-error-telefono'),
    _escribirEnCampo('teléfono', 4, 2, '099 111 222'),
    _escribirEnCampo('nota', 4, 3, 'Prefiere que pasemos por la mañana.'),
    _unSegundo,
    const C('alta-persona-completa'),
    const Atras(),
    _unSegundo,
    const C('alta-persona-descartar'),
    const T('Seguir escribiendo'),
  ]),

  // ---- Notas de una persona ----
  // La lista de notas de María, las opciones de una nota, «Ver borradas». «Restaurar» y «Borrar» no se tocan.
  Visita('notas-de-persona', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    _traer('traer la última nota', ancla: _anclaFicha, clave: 'ficha_ultima_nota'),
    const K('ficha_ultima_nota'),
    _unSegundo,
    const C('notas-de-persona-maria'),
    const K('nota_${IdsDemo.notaMaria2}', navega: false),
    const Espera('notas_hoja_opciones'),
    _unSegundo,
    const C('notas-de-persona-opciones'),
    const Atras(),
    const T('Ver borradas (1)', navega: true),
    _unSegundo,
    const C('notas-borradas-de-persona'),
  ]),
  // El formulario de una nota nueva: vacío, con el error de «Guardar nota» sin texto, con texto, con una nota
  // de más de 5000 caracteres (aviso del límite) y el aviso de descartar.
  Visita('nota-nueva-de-persona', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    _traer('traer «+ Nota»', ancla: _anclaFicha, clave: 'ficha_boton_nota'),
    const K('ficha_boton_nota'),
    const Espera('notas_campo'),
    _unSegundo,
    const C('nota-de-persona-nueva-vacia'),
    const T('Guardar nota'),
    _unSegundo,
    const C('nota-de-persona-nueva-error'),
    const W('notas_campo', 'Dejó dicho que pasemos después de las 18.'),
    _unSegundo,
    const C('nota-de-persona-nueva-con-texto'),
    W('notas_campo', _notaLarga),
    _unSegundo,
    const C('nota-de-persona-nueva-muy-larga'),
    const Atras(),
    _unSegundo,
    const C('nota-de-persona-descartar'),
    const T('Seguir escribiendo'),
  ]),
  // Editar una nota de María: el formulario con el texto de la nota; al escribir se pregunta antes de salir.
  Visita('nota-editar-de-persona', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    _traer('traer la última nota', ancla: _anclaFicha, clave: 'ficha_ultima_nota'),
    const K('ficha_ultima_nota'),
    const K('nota_${IdsDemo.notaMaria2}', navega: false),
    const Espera('notas_hoja_opciones'),
    const K('notas_opcion_editar'),
    const Espera('notas_campo'),
    _unSegundo,
    const C('nota-de-persona-editar'),
    const W('notas_campo', 'Tiene un perro, tocar el timbre dos veces.'),
    _unSegundo,
    const C('nota-de-persona-editar-con-cambios'),
    const Atras(),
    _unSegundo,
    const C('nota-de-persona-editar-descartar'),
    const T('Seguir escribiendo'),
  ]),
  // Jorge no tiene notas: la sección de notas de su ficha vacía no se ve (solo con notas o historial), así que su
  // lista vacía (E·06) y su «Ver borradas» vacío no se alcanzan por la UI: se empujan las pantallas con su id.
  Visita('notas-de-persona-vacia', 'lista', [
    Fn(
      'abrir las notas de Jorge',
      (robot) => robot.empujar(
        MaterialPageRoute<void>(
          builder: (_) =>
              NotasDePersonaPage(personaId: IdsDemo.perJorge, colportorId: sembrado.colportorId),
        ),
      ),
    ),
    _unSegundo,
    const C('notas-de-persona-vacia'),
    Fn('abrir las notas borradas de Jorge', (robot) async {
      unawaited(
        NotasBorradasPage.abrir(
          robot.navegador.context,
          personaId: IdsDemo.perJorge,
          colportorId: sembrado.colportorId,
        ),
      );
      await robot.esperar(() => robot.hayTexto('No hay notas borradas.'), 'las borradas vacías');
      await robot.pausa(const Duration(milliseconds: 2500));
    }),
    const C('notas-borradas-de-persona-vacia'),
  ]),

  // ---- Notas del lugar ----
  // La pestaña Notas de la hoja de la casa, la nota del lugar nueva y editada, y las borradas del lugar.
  Visita('notas-del-lugar', 'lista', [
    ..._hojaArriba(IdsDemo.ubMataojo),
    const K(_pestanaNotas, navega: false, ultimo: true),
    const Espera('notas_lugar_nueva'),
    _unSegundo,
    const C('notas-del-lugar-pestana'),
    const K('notas_lugar_nueva'),
    const Espera('notas_campo'),
    _unSegundo,
    const C('nota-del-lugar-nueva'),
    const W('notas_campo', 'Entrar por el portón de la derecha.'),
    _unSegundo,
    const C('nota-del-lugar-nueva-con-texto'),
    const Atras(),
    const T('Descartar'),
    _unSegundo,
    const K('nota_lugar_${IdsDemo.notaLugar}', navega: false),
    const Espera('notas_hoja_opciones'),
    _unSegundo,
    const C('nota-del-lugar-opciones'),
    const K('notas_opcion_editar'),
    const Espera('notas_campo'),
    _unSegundo,
    const C('nota-del-lugar-editar'),
    const Atras(),
    _unSegundo,
    const K('notas_lugar_ver_borradas'),
    _unSegundo,
    const C('notas-borradas-del-lugar'),
  ]),

  // ---- El edificio: hoja de la ubicación, ficha del depto y edición ----
  // 3B con Lucía y 4A sin clientes (estado vacío). «+ Agregar cliente», «Registrar visita» y «Editar» no se tocan.
  const Visita('personas-del-espacio', 'lista', [
    K(IdsDemo.ubEdificio, navega: false),
    Espera('ubicacion_hoja'),
    _unSegundo,
    C('hoja-edificio-lista'),
    K('ubicacion_hoja_fila_${IdsDemo.espEdificio3B}'),
    _unSegundo,
    C('personas-del-espacio-3b'),
    Atras(),
    K('ubicacion_hoja_fila_${IdsDemo.espEdificio4A}'),
    _unSegundo,
    C('personas-del-espacio-4a-vacio'),
    K('personas_espacio_editar', navega: false),
    _unSegundo,
    C('personas-del-espacio-editar-depto'),
  ]),
  // «Editar casa»: la edición de una ubicación (vista 07), con «Mover el punto», con un cambio (aviso de
  // descartar) y la hoja de «Dar de baja». «Guardar cambios» y «Guardar posición» no se tocan.
  Visita('modificar-ubicacion-casa', 'lista', [
    ..._hojaArriba(IdsDemo.ubItalia),
    const K('hoja_casa_editar'),
    _unSegundo,
    const C('modificar-ubicacion-casa'),
    const T('Mover el punto'),
    _unSegundo,
    const C('modificar-ubicacion-mover-el-punto'),
    const T('Cancelar'),
    _unSegundo,
    const T('Dar de baja'),
    _unSegundo,
    const C('modificar-ubicacion-hoja-de-baja'),
    const Atras(),
    _unSegundo,
    _escribirDonde('cambiar el número', '1234', '1250'),
    _unSegundo,
    const C('modificar-ubicacion-con-cambios'),
    const Atras(),
    _unSegundo,
    const C('modificar-ubicacion-descartar'),
    const T('Seguir editando'),
  ]),
  // «Editar edificio»: la misma pantalla con un edificio (con sus espacios).
  const Visita('modificar-ubicacion-edificio', 'lista', [
    K(IdsDemo.ubEdificio, navega: false),
    Espera('ubicacion_hoja_editar'),
    _unSegundo,
    K('ubicacion_hoja_editar'),
    _unSegundo,
    C('modificar-ubicacion-edificio'),
  ]),
  // Alternativa de cobranza: el selector con las ubicaciones propias y la búsqueda sin resultados. Elegir una
  // ubicación (guarda el vínculo) y «+ Registrar una ubicación» (abre el alta) no se tocan.
  Visita('elegir-ubicacion-alternativa', 'lista', [
    ..._fichaDe(IdsDemo.ubMataojo),
    _traer('traer COBRANZA', ancla: _anclaFicha, clave: 'alternativa_sin'),
    const K('alternativa_sin'),
    const Espera('alternativa_selector'),
    _unSegundo,
    const C('elegir-ubicacion-alternativa'),
    const W('alternativa_selector_buscar', 'zzzz'),
    const Espera('alternativa_selector_sin_resultados'),
    _unSegundo,
    const C('elegir-ubicacion-alternativa-sin-resultados'),
  ]),

  // ---- Agenda ----
  // La cita de María (entrevista, mañana 10:00): el detalle, «Cancelar agenda» (la hoja se cierra sin cancelar)
  // y «Modificar» con su hoja «Día y hora». «Registrar resultado» y «Guardar cambios» no se tocan.
  Visita('detalle-agenda-entrevista', 'agenda', [
    _traer('traer la cita de María', ancla: _anclaAgenda, clave: IdsDemo.agendaMaria),
    const K(IdsDemo.agendaMaria),
    const Espera('detalle_agenda_titulo'),
    _unSegundo,
    const C('detalle-agenda-entrevista'),
    _traer('traer «Cancelar agenda»', ancla: _anclaDetalle, texto: 'Cancelar agenda'),
    const T('Cancelar agenda'),
    _unSegundo,
    const C('detalle-agenda-cancelar'),
    const Atras(),
    _traer('traer «Modificar»', ancla: _anclaDetalle, clave: 'detalle_agenda_modificar'),
    const K('detalle_agenda_modificar'),
    const Espera('modificar_agenda_titulo'),
    _unSegundo,
    const C('modificar-agenda-entrevista'),
    const K('agendar_campo_dia_y_hora', navega: false),
    const Espera('agendar_hoja_listo'),
    _unSegundo,
    const C('modificar-agenda-dia-y-hora'),
  ]),
  // La primera cuota del plan de Pedro (cobranza, hoy): su detalle y la modificación de una cobranza (con
  // «¿Dónde cobrar?»). «Ver las cuotas» es del grupo A.
  Visita('detalle-agenda-cobranza', 'agenda', [
    _traer('traer la cuota', ancla: _anclaAgenda, clave: IdsDemo.citaCuota1),
    const K(IdsDemo.citaCuota1),
    const Espera('detalle_agenda_titulo'),
    _unSegundo,
    const C('detalle-agenda-cobranza'),
    _traer('traer «Modificar»', ancla: _anclaDetalle, clave: 'detalle_agenda_modificar'),
    const K('detalle_agenda_modificar'),
    const Espera('modificar_agenda_titulo'),
    _unSegundo,
    const C('modificar-agenda-cobranza'),
  ]),
  // La cita de entrega de María (mañana 10:00): el detalle de una entrega, con «Entregado hoy» (no se toca).
  Visita('detalle-agenda-entrega', 'agenda', [
    const Fn('abrir la cita de entrega', _abrirLaCitaDeEntrega),
    _unSegundo,
    const C('detalle-agenda-entrega'),
    _traer('traer «Modificar»', ancla: _anclaDetalle, clave: 'detalle_agenda_modificar'),
    const K('detalle_agenda_modificar'),
    const Espera('modificar_agenda_titulo'),
    _unSegundo,
    const C('modificar-agenda-entrega'),
  ]),
  // «+ Agendar» de la Agenda: elegir la casa (la Lista en modo selección), el edificio que no se elige, y
  // «Agendar visita» con el día y la hora, la hora acordada y una cobranza. Jorge es la única persona de su casa:
  // no hay «¿Con quién?». «Agendar» no se toca (guarda y programa un recordatorio).
  const Visita('agendar-desde-la-agenda', 'agenda', [
    K('agenda_agendar'),
    Espera('elegir_casa_agendar_pantalla'),
    _unSegundo,
    C('elegir-casa-para-agendar'),
    K(IdsDemo.ubEdificio, navega: false, ultimo: true),
    _unSegundo,
    C('elegir-casa-para-agendar-edificio'),
    K(IdsDemo.ubItalia, ultimo: true),
    Espera('agendar_boton'),
    _unSegundo,
    C('agendar-visita'),
    Fn('tocar el día y la hora', _tocarLaFecha),
    C('agendar-visita-dia-y-hora'),
    K(_dia2, navega: false, ultimo: true),
    _unSegundo,
    C('agendar-visita-otro-dia'),
    K('agendar_hoja_listo', navega: false, ultimo: true),
    _unSegundo,
    C('agendar-visita-con-el-dia-elegido'),
    K('agendar_estricta', navega: false),
    Espera('agendar_campo_hora_acordada'),
    _unSegundo,
    C('agendar-visita-estricta'),
    K('agendar_estricta', navega: false),
    T('Cobranza'),
    _unSegundo,
    C('agendar-visita-cobranza'),
  ]),

  // ---- Hoja de una casa, desde el Mapa ----
  // La misma hoja dentro de la hoja del Mapa: resumen y arriba. La vista del mapa no se toca. Termina cerrando
  // la vista previa (la selección sobrevive a volver a Inicio).
  Visita('hoja-casa-mapa', 'mapa', [
    Fn(
      'elegir una casa en el Mapa',
      (robot) => _elegirEnElMapa(robot, [IdsDemo.ubMataojo, IdsDemo.ubItalia, IdsDemo.ubGrecia]),
    ),
    const C('hoja-casa-mapa-resumen'),
    Fn('subir la hoja del Mapa', (robot) => _subirLaHojaDelMapa(robot, 'hoja_casa_pestanas')),
    _unSegundo,
    const C('hoja-casa-mapa-arriba'),
    const K('mapa_vista_previa_cerrar', navega: false, ultimo: true),
  ]),
  // El edificio en la hoja del Mapa: la lista de deptos (C·09) y la hoja de un depto como una casa (C·10).
  Visita('hoja-edificio-mapa', 'mapa', [
    Fn('elegir el edificio en el Mapa', (robot) => _elegirEnElMapa(robot, [IdsDemo.ubEdificio])),
    _unSegundo,
    const C('hoja-edificio-mapa-deptos'),
    Fn(
      'subir la hoja del Mapa',
      (robot) => _subirLaHojaDelMapa(robot, 'hoja_casa_depto_${IdsDemo.espEdificio3B}'),
    ),
    const K('hoja_casa_depto_${IdsDemo.espEdificio3B}', navega: false, ultimo: true),
    _unSegundo,
    const C('hoja-edificio-mapa-depto-3b'),
    const K('mapa_vista_previa_cerrar', navega: false, ultimo: true),
  ]),

  // ---- Posibles duplicados (la última: deja dos casas más, y la franja, para todo lo que siga) ----
  // La franja «1 posible duplicado · Revisar» de la Lista, la pantalla con el par, la hoja de comparación y el
  // diálogo «¿Cuál querés editar?». «Conservar y unir», «Son distintos» e «Ignorar» no se tocan.
  Visita('posibles-duplicados', 'lista', [
    const Fn('sembrar duplicados', sembrarDuplicados),
    const Espera(_avisoDuplicados),
    _unSegundo,
    const C('lista-con-aviso-de-duplicados'),
    const K(_avisoDuplicados),
    const Espera('duplicados_titulo'),
    _unSegundo,
    const C('posibles-duplicados'),
    const K('revisar_${IdsDemo.parDuplicados}', navega: false),
    const Espera('comparar_conservar_y_unir'),
    _unSegundo,
    const C('posibles-duplicados-comparar'),
    _traer(
      'traer «Editar una de las dos»',
      ancla: 'comparar_conservar_y_unir',
      clave: 'comparar_editar_uno',
    ),
    const K('comparar_editar_uno', navega: false),
    _unSegundo,
    const C('posibles-duplicados-cual-editar'),
    const K('editar_opcion_${IdsDemo.ubArtigas1}'),
    _unSegundo,
    const C('modificar-ubicacion-del-par'),
  ]),
  // ---- Una casa sin personas (el par de duplicados no tiene a nadie) ----
  // La hoja de una casa sin personas («Todavía no hay…» y «+ Agregar persona») y «Agendar visita» sin persona.
  const Visita('hoja-casa-lista-sin-personas', 'lista', [
    Fn('sembrar duplicados', sembrarDuplicados),
    Espera(_avisoDuplicados),
    K(IdsDemo.ubArtigas1, navega: false),
    Espera('hoja_casa_asa_de_la_lista'),
    _unSegundo,
    C('hoja-casa-lista-sin-personas-resumen'),
    K('hoja_casa_asa_de_la_lista', navega: false, ultimo: true),
    Espera('hoja_casa_pestanas'),
    _unSegundo,
    C('hoja-casa-lista-sin-personas-arriba'),
  ]),
  const Visita('agendar-visita-sin-persona', 'agenda', [
    Fn('sembrar duplicados', sembrarDuplicados),
    _unSegundo,
    K('agenda_agendar'),
    Espera('elegir_casa_agendar_pantalla'),
    _unSegundo,
    K(IdsDemo.ubArtigas1, ultimo: true),
    Espera('agendar_boton'),
    _unSegundo,
    C('agendar-visita-sin-persona'),
  ]),
];
