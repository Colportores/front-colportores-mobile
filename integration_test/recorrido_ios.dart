// Recorrido de punta a punta de la app real en un iPhone simulado (#789, seguimiento de #780):
// arranque → inicio de sesión → Inicio → las pestañas → las pantallas que se abren desde ellas, con una
// captura por paso (#801: «todas las pantallas»; el inventario está en `_visitas`).
//
// NO va en el build de tienda: el build de tienda arranca `lib/main.dart`, y esto solo se compila
// con `flutter build ios --simulator --debug -t integration_test/recorrido_ios.dart`
// (`.github/workflows/ios-build.yml`, job «recorrido»). No usa el paquete `integration_test` (que, como
// plugin de `dev_dependencies`, entraría en el binario de App Store): maneja la app con los mismos
// eventos de toque que Flutter le da a un dedo.
//
// Corre el `main()` real (`prepararLaApp`) sin `SUPABASE_URL`, o sea con la cuenta de demostración
// demo@colportores.app / demo1234 y los datos simulados. Lo único distinto es el bloqueo de pantalla:
// un simulador no lo tiene y sin él la app se queda en «Activá el bloqueo de pantalla» (HU-AUTH-009).
//
// Cómo se saca cada captura: la app deja el nombre del paso en `Documents/recorrido/paso` y espera;
// `scripts/ios/recorrido.sh` (en la Mac) lo ve, saca la captura con `simctl io screenshot` y escribe
// el mismo número en `Documents/recorrido/ack`. Al terminar queda `fin`; si algo falla, `fallo` con lo
// que se veía (los textos de la pantalla) para entender por qué.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart' show navigatorKeyColportores;
import 'package:colportores_mobile/core/arranque/arranque_de_la_app.dart';
import 'package:colportores_mobile/core/arranque/guardia_de_errores.dart';
import 'package:colportores_mobile/core/dispositivo/fakes/seguridad_dispositivo_fija.dart';
import 'package:colportores_mobile/main.dart' show prepararLaApp;
import 'package:equatable/equatable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    GuardiaDeErrores.instalar();
    EquatableConfig.stringify = false;
    // ignore: riverpod_lint_plugin/missing_provider_scope
    runApp(
      ArranqueDeLaApp(
        preparar: () => prepararLaApp(seguridadDispositivo: SeguridadDispositivoFija()),
      ),
    );
    unawaited(_Recorrido().correr());
  }, GuardiaDeErrores.alErrorDeZona);
}

/// Las pestañas de Inicio, en el orden de la barra (`PestanaInicio`); su captura se llama como ellas.
const _pestanas = ['hoy', 'mapa', 'lista', 'agenda', 'ventas', 'cuenta'];

class _Recorrido {
  late final Directory _carpeta;
  var _paso = 0;

  Future<void> correr() async {
    try {
      final documentos = await getApplicationDocumentsDirectory();
      _carpeta = Directory('${documentos.path}/recorrido');
      if (_carpeta.existsSync()) _carpeta.deleteSync(recursive: true);
      _carpeta.createSync(recursive: true);

      await _esperarPrimerCuadro();
      await _capturar('arranque');

      await _esperar(_hay(const Key('login_email')), 'la pantalla de inicio de sesión');
      await _capturar('inicio-de-sesion');
      // Las pantallas a las que se llega desde el inicio de sesión, sin sesión iniciada.
      await _visitar(_visitasSinSesion.first);
      await _visitar(_visitasSinSesion.last);
      await _esperar(_hay(const Key('login_email')), 'la pantalla de inicio de sesión');

      await _escribir(const Key('login_email'), 'demo@colportores.app');
      await _escribir(const Key('login_password'), 'demo1234');
      await _capturar('datos-cargados');

      await _tocar(const Key('login_enviar'));
      // Antes de Inicio la app puede pasar, según el teléfono, por «Buscá tu respaldo» (HU-SYNC-006,
      // vista 34) y por el pedido del permiso de notificaciones (vista 24): se capturan y se sigue como
      // lo haría quien usa la app por primera vez («Empezar sin recuperar» y «Ahora no»).
      final inicio = _hay(const Key('inicio_principal'));
      final recuperar = _hay(const Key('recuperacion_pagina'));
      final permiso = _hay(const Key('permiso_notificaciones_pagina'));
      final limite = DateTime.now().add(const Duration(minutes: 5));
      var vioRecuperar = false;
      var vioPermiso = false;
      while (!inicio()) {
        if (DateTime.now().isAfter(limite)) {
          throw TimeoutException(
            'no apareció Inicio en 5 min (se pasó por: recuperar=$vioRecuperar, permiso=$vioPermiso)',
          );
        }
        if (recuperar() && !vioRecuperar) {
          vioRecuperar = true;
          await _pausa(const Duration(seconds: 2));
          await _capturar('buscar-respaldo');
          await _tocar(const Key('recuperacion_cta2'));
          await _esperar(
            _hay(const Key('recuperacion_hoja_confirmar')),
            'la hoja «¿Empezar sin recuperar?»',
          );
          await _pausa(const Duration(seconds: 1));
          await _capturar('empezar-sin-recuperar');
          await _tocar(const Key('recuperacion_hoja_confirmar'));
        } else if (permiso() && !vioPermiso) {
          vioPermiso = true;
          await _pausa(const Duration(seconds: 1));
          await _capturar('permiso-notificaciones');
          await _tocar(const Key('permiso_notificaciones_ahora_no'));
        } else {
          await _pausa(const Duration(milliseconds: 300));
        }
      }
      // Inicio termina de armarse (la lista, el aviso, el mapa de fondo).
      await _pausa(const Duration(seconds: 3));

      for (final pestana in _pestanas) {
        if (pestana != 'hoy') {
          await _tocar(Key('inicio_pestana_$pestana'));
          await _pausa(const Duration(seconds: 3));
        }
        await _capturar(pestana);
      }

      // Las pantallas que se abren desde las pestañas: cada visita es independiente, y una que no se
      // pueda hacer queda anotada en `omitidas` sin cortar el resto (el host la cuenta como falla).
      for (final visita in _visitas) {
        await _visitar(visita);
      }

      File('${_carpeta.path}/fin').writeAsStringSync('ok');
    } on Object catch (error, pila) {
      _fallar(error, pila);
    }
  }

  // ---- Visitas ---------------------------------------------------------------------------------------

  /// Hace los pasos de [visita] y vuelve a Inicio, pase lo que pase. Si algo falla lo anota en `omitidas`
  /// (la visita, el paso, el error y los textos que se veían) y sigue con la siguiente.
  Future<void> _visitar(_Visita visita) async {
    var indice = 0;
    try {
      if (visita.pestana != null) {
        await _volverAInicio();
        await _tocar(Key('inicio_pestana_${visita.pestana}'));
        await _pausa(const Duration(seconds: 2));
      }
      for (final paso in visita.pasos) {
        switch (paso) {
          case _K(:final clave):
            await _tocarSi(_conClave(clave), 'la clave $clave');
            await _pausa(const Duration(milliseconds: 2500));
          case _P(:final prefijo):
            await _tocarSi(_conClavePrefijo(prefijo), 'una clave que empieza con $prefijo');
            await _pausa(const Duration(milliseconds: 2500));
          case _C(:final nombre):
            await _capturar(nombre);
          case _Atras():
            await navigatorKeyColportores.currentState?.maybePop();
            await _pausa(const Duration(seconds: 1));
        }
        indice++;
      }
    } on Object catch (error) {
      _omitir(visita, indice, error);
    } finally {
      try {
        await _volverAInicio(destino: visita.pestana == null ? const Key('login_email') : null);
      } on Object catch (error) {
        _omitir(visita, indice, 'no volvió a Inicio: $error');
      }
    }
  }

  /// Cierra todo lo que esté encima de Inicio (pantallas, hojas, diálogos) y espera a verlo. Sin sesión
  /// el destino es el inicio de sesión ([destino]).
  Future<void> _volverAInicio({Key? destino}) async {
    final navegador = navigatorKeyColportores.currentState;
    if (navegador != null && navegador.canPop()) {
      navegador.popUntil((ruta) => ruta.isFirst);
    }
    await _pausa(const Duration(milliseconds: 800));
    await _esperar(
      _hay(destino ?? const Key('inicio_principal')),
      'volver a ${destino == null ? 'Inicio' : 'el inicio de sesión'}',
      tope: const Duration(seconds: 20),
    );
  }

  void _omitir(_Visita visita, int paso, Object error) {
    final textos = _textosVisibles().take(25).join(' | ');
    try {
      File('${_carpeta.path}/omitidas').writeAsStringSync(
        '${visita.nombre} · paso ${paso + 1}: $error · en pantalla: $textos\n',
        mode: FileMode.append,
      );
    } on Object {
      // Sin carpeta no hay dónde dejarlo: el host ve que la app dejó de responder.
    }
  }

  // ---- Capturas ------------------------------------------------------------------------------------

  /// Deja el nombre del paso y espera a que el host haya sacado la captura.
  Future<void> _capturar(String nombre) async {
    _paso++;
    await _pausa(const Duration(milliseconds: 600));
    final numerado = '${_paso.toString().padLeft(2, '0')}-$nombre';
    File('${_carpeta.path}/paso').writeAsStringSync('$_paso|$numerado');
    final ack = File('${_carpeta.path}/ack');
    await _esperar(
      () => ack.existsSync() && ack.readAsStringSync().trim() == '$_paso',
      'que el host saque la captura «$nombre»',
      tope: const Duration(minutes: 2),
    );
  }

  void _fallar(Object error, StackTrace pila) {
    final textos = _textosVisibles().take(60).join(' | ');
    final detalle = StringBuffer()
      ..writeln('paso: $_paso')
      ..writeln('error: $error')
      ..writeln('en pantalla: $textos')
      ..writeln(pila.toString().split('\n').take(12).join('\n'));
    try {
      File('${_carpeta.path}/fallo').writeAsStringSync(detalle.toString());
    } on Object {
      // Sin carpeta no hay dónde dejarlo: el host ve que la app dejó de responder.
    }
  }

  // ---- Esperas y búsqueda ---------------------------------------------------------------------------

  Future<void> _pausa(Duration d) => Future<void>.delayed(d);

  Future<void> _esperarPrimerCuadro() async {
    await WidgetsBinding.instance.endOfFrame;
    await _pausa(const Duration(milliseconds: 300));
  }

  Future<void> _esperar(
    bool Function() condicion,
    String que, {
    Duration tope = const Duration(seconds: 90),
  }) async {
    final limite = DateTime.now().add(tope);
    while (!condicion()) {
      if (DateTime.now().isAfter(limite)) {
        throw TimeoutException('no apareció $que en ${tope.inSeconds} s');
      }
      await _pausa(const Duration(milliseconds: 250));
    }
  }

  bool Function() _hay(Key clave) =>
      () => _buscar((e) => e.widget.key == clave) != null;

  /// El primer elemento del árbol que cumple [condicion] (recorrido en profundidad).
  Element? _buscar(bool Function(Element) condicion) {
    Element? encontrado;
    void visitar(Element e) {
      if (encontrado != null) return;
      if (condicion(e)) {
        encontrado = e;
        return;
      }
      e.visitChildren(visitar);
    }

    final raiz = WidgetsBinding.instance.rootElement;
    if (raiz != null) visitar(raiz);
    return encontrado;
  }

  Iterable<String> _textosVisibles() sync* {
    final textos = <String>[];
    void visitar(Element e) {
      final w = e.widget;
      if (w is Text && (w.data ?? '').isNotEmpty) textos.add(w.data!);
      e.visitChildren(visitar);
    }

    final raiz = WidgetsBinding.instance.rootElement;
    if (raiz != null) visitar(raiz);
    yield* textos;
  }

  // ---- Manos ------------------------------------------------------------------------------------------

  /// Toca el centro del widget con [clave], con los mismos eventos que un dedo.
  Future<void> _tocar(Key clave) =>
      _tocarSi((e) => e.widget.key == clave, 'el widget $clave para tocarlo');

  bool Function(Element) _conClave(String clave) =>
      (e) => e.widget.key == Key(clave);

  bool Function(Element) _conClavePrefijo(String prefijo) => (e) {
    final clave = e.widget.key;
    return clave is ValueKey<String> && clave.value.startsWith(prefijo);
  };

  /// Toca el centro del primer widget que cumple [condicion] (lo desliza a la vista si hace falta).
  Future<void> _tocarSi(bool Function(Element) condicion, String que) async {
    await _esperar(() => _buscar(condicion) != null, que, tope: const Duration(seconds: 25));
    final elemento = _buscar(condicion)!;
    try {
      await Scrollable.ensureVisible(
        elemento,
        alignment: 0.5,
        duration: const Duration(milliseconds: 150),
      );
    } on Object {
      // Sin área que se deslice: ya está a la vista.
    }
    await _pausa(const Duration(milliseconds: 300));
    final caja = elemento.renderObject! as RenderBox;
    final centro = caja.localToGlobal(caja.size.center(Offset.zero));
    final vista = ui.PlatformDispatcher.instance.implicitView!.viewId;
    final puntero = 1000 + _paso;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(pointer: puntero, position: centro, viewId: vista),
    );
    await _pausa(const Duration(milliseconds: 80));
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(pointer: puntero, position: centro, viewId: vista),
    );
    await _pausa(const Duration(milliseconds: 400));
  }

  /// Escribe [texto] en el campo con [clave], por el mismo camino que el teclado (avisa `onChanged`).
  Future<void> _escribir(Key clave, String texto) async {
    await _esperar(_hay(clave), 'el campo $clave para escribir');
    final elemento = _buscar((e) => e.widget.key == clave)!;
    EditableTextState? estado;
    void bajar(Element e) {
      if (estado != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        estado = e.state as EditableTextState;
        return;
      }
      e.visitChildren(bajar);
    }

    // El campo contiene un `EditableText` (o es él).
    bajar(elemento);
    if (estado == null) throw StateError('el campo $clave no tiene un EditableText');
    estado!.userUpdateTextEditingValue(
      TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: texto.length),
      ),
      SelectionChangedCause.keyboard,
    );
    await _pausa(const Duration(milliseconds: 300));
  }
}

// ---- El inventario de pantallas ---------------------------------------------------------------------

/// Un paso de una visita.
sealed class _Paso {
  const _Paso();
}

/// Toca el widget con esa clave exacta.
final class _K extends _Paso {
  const _K(this.clave);
  final String clave;
}

/// Toca el primer widget cuya clave empieza con [prefijo] (las filas llevan el id: `mapa_fila_<id>`).
final class _P extends _Paso {
  const _P(this.prefijo);
  final String prefijo;
}

/// Saca una captura con ese nombre.
final class _C extends _Paso {
  const _C(this.nombre);
  final String nombre;
}

/// El atrás del sistema, una pantalla.
final class _Atras extends _Paso {
  const _Atras();
}

/// Una visita: se pasa a [pestana] (de las de `PestanaInicio`; `null` si todavía no hay sesión) y se hacen los
/// pasos; al terminar se vuelve a Inicio (o al inicio de sesión).
final class _Visita {
  const _Visita(this.nombre, this.pestana, this.pasos);
  final String nombre;
  final String? pestana;
  final List<_Paso> pasos;
}

/// Sin sesión: la primera y la última se hacen desde el inicio de sesión (olvidé la clave y registrarme).
const _visitasSinSesion = [
  _Visita('recuperar-clave', null, [_K('login_olvidaste_clave'), _C('recuperar-clave'), _Atras()]),
  _Visita('registro', null, [_K('login_ir_a_registro'), _C('registro'), _Atras()]),
];

/// Las pantallas que se abren desde las pestañas de Inicio y desde su barra (#801). Cada visita se
/// hace sola y vuelve a Inicio; los textos de las pantallas salen con los datos de la cuenta de demostración.
const _visitas = [
  // Barra de Inicio: campana y engranaje.
  _Visita('centro-de-notificaciones', 'hoy', [
    _K('inicio_notificaciones'),
    _C('centro-de-notificaciones'),
  ]),
  _Visita('configuracion', 'hoy', [_K('inicio_configuracion'), _C('configuracion')]),
  _Visita('configuracion-notificaciones', 'hoy', [
    _K('inicio_configuracion'),
    _K('configuracion_notificaciones'),
    _C('configuracion-notificaciones'),
  ]),
  _Visita('mapas-sin-conexion', 'hoy', [
    _K('inicio_configuracion'),
    _K('configuracion_mapas_offline'),
    _C('mapas-sin-conexion'),
  ]),
  _Visita('sincronizacion', 'hoy', [
    _K('inicio_configuracion'),
    _K('configuracion_sincronizacion'),
    _C('sincronizacion'),
  ]),
  _Visita('borrar-datos-locales', 'hoy', [
    _K('inicio_configuracion'),
    _K('configuracion_borrar_datos'),
    _C('borrar-datos-locales'),
  ]),
  _Visita('eliminar-mi-cuenta', 'hoy', [
    _K('inicio_configuracion'),
    _K('configuracion_eliminar_cuenta'),
    _C('eliminar-mi-cuenta'),
  ]),
  // Hoy: la jornada (iniciar, y desde la jornada en curso el mapa y finalizar).
  _Visita('jornada-en-curso', 'hoy', [_K('jornada_iniciar'), _C('jornada-en-curso')]),
  _Visita('finalizar-jornada', 'hoy', [_K('jornada_finalizar'), _C('finalizar-jornada')]),
  // Mapa: el alta sobre el mapa (vista 41) y la hoja de una casa.
  _Visita('alta-sobre-el-mapa', 'mapa', [
    _K('mapa_nueva'),
    _C('alta-sobre-el-mapa'),
    _K('alta_mapa_principal'),
    _C('alta-que-hay-aca'),
  ]),
  _Visita('hoja-de-la-casa', 'mapa', [_P('mapa_fila_'), _C('hoja-de-la-casa')]),
  // Lo que se abre desde la hoja de una casa: editar el lugar, sumar o abrir una persona, la nota, la
  // visita, agendar y cobrar.
  _Visita('editar-ubicacion', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_editar'),
    _C('editar-ubicacion'),
  ]),
  _Visita('alta-de-persona', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_agregar_persona'),
    _C('alta-de-persona'),
  ]),
  _Visita('ficha-de-persona', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_abrir_persona'),
    _C('ficha-de-persona'),
  ]),
  _Visita('nota-de-la-casa', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_nota'),
    _C('nota-de-la-casa'),
  ]),
  _Visita('registrar-visita', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_registrar_visita'),
    _C('registrar-visita'),
  ]),
  _Visita('agendar-desde-la-casa', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_agendar'),
    _C('agendar-desde-la-casa'),
  ]),
  _Visita('cobrar-desde-la-casa', 'mapa', [
    _P('mapa_fila_'),
    _K('hoja_casa_cobrar'),
    _C('cobrar-desde-la-casa'),
  ]),
  // Lista: alta de ubicación en pantalla propia.
  _Visita('lista-nueva-ubicacion', 'lista', [_K('lista_nueva'), _C('lista-nueva-ubicacion')]),
  // Agenda: agendar una visita.
  _Visita('agendar-visita', 'agenda', [_K('agenda_agendar'), _C('agendar-visita')]),
  // Ventas: registrar una venta, precios y entregas pendientes.
  _Visita('elegir-persona-para-vender', 'ventas', [
    _K('ventas_registrar'),
    _C('elegir-persona-para-vender'),
  ]),
  _Visita('precios', 'ventas', [_K('ventas_precios'), _C('precios')]),
  _Visita('entregas-pendientes', 'ventas', [_K('ventas_entregas'), _C('entregas-pendientes')]),
  // Cuenta: las tres cifras, los pedidos, los tickets, los depósitos, las transferencias y el alquiler.
  _Visita('mi-plata-depositado', 'cuenta', [_K('cuenta_depositado'), _C('mi-plata-depositado')]),
  _Visita('mi-plata-en-mano', 'cuenta', [_K('cuenta_enMano'), _C('mi-plata-en-mano')]),
  _Visita('mi-plata-por-cobrar', 'cuenta', [_K('cuenta_porCobrar'), _C('mi-plata-por-cobrar')]),
  _Visita('pedir-pedido', 'cuenta', [_K('cuenta_hacer_un_pedido'), _C('pedir-pedido')]),
  _Visita('mis-pedidos', 'cuenta', [_K('cuenta_mis_pedidos'), _C('mis-pedidos')]),
  _Visita('cargar-ticket', 'cuenta', [_K('cuenta_cargar_ticket'), _C('cargar-ticket')]),
  _Visita('mis-tickets', 'cuenta', [_K('cuenta_mis_tickets'), _C('mis-tickets')]),
  _Visita('registrar-deposito', 'cuenta', [
    _K('cuenta_registrar_deposito'),
    _C('registrar-deposito'),
  ]),
  _Visita('pedir-transferencia', 'cuenta', [
    _K('cuenta_pedir_transferencia'),
    _C('pedir-transferencia'),
  ]),
  _Visita('transferencias', 'cuenta', [_K('cuenta_ver_transferencias'), _C('transferencias')]),
  _Visita('alquiler', 'cuenta', [_K('cuenta_fila_alquiler'), _C('alquiler')]),
];
