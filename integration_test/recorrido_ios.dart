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
import 'package:colportores_mobile/features/mapa/presentation/providers/pantallas_sobre_el_mapa.dart';
import 'package:colportores_mobile/main.dart' show prepararLaApp;
import 'package:equatable/equatable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'recorrido/foto_falsa.dart';
import 'recorrido/pasos.dart';
import 'recorrido/semilla.dart';
import 'recorrido/visitas_a.dart';
import 'recorrido/visitas_b.dart';
import 'recorrido/visitas_c.dart';
import 'recorrido/visitas_d.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    GuardiaDeErrores.instalar();
    EquatableConfig.stringify = false;
    // ignore: riverpod_lint/missing_provider_scope
    runApp(
      ArranqueDeLaApp(
        // La cámara y la galería son de mentira: el selector del sistema corre en otro proceso (#824).
        preparar: () => prepararLaApp(
          seguridadDispositivo: SeguridadDispositivoFija(),
          capturadorDeFoto: CapturadorDelRecorrido(),
        ),
      ),
    );
    unawaited(_Recorrido().correr());
  }, GuardiaDeErrores.alErrorDeZona);
}

/// Archivo (en `Documents`, fuera de la carpeta `recorrido/` que la app borra al arrancar) que deja
/// `scripts/ios/recorrido.sh` cuando la configuración corre la segunda tanda de pantallas (#815). Solo
/// iPhone chico y texto al 200 % la corren (decisión de Cristian del 03/12): las demás hacen la primera tanda.
const _banderaSegundaTanda = 'recorrido_segunda_tanda';

/// Las pestañas de Inicio, en el orden de la barra (`PestanaInicio`); su captura se llama como ellas.
const _pestanas = ['hoy', 'mapa', 'lista', 'agenda', 'ventas', 'cuenta'];

class _Recorrido implements ManosDelRobot {
  late final Directory _carpeta;
  var _paso = 0;

  Future<void> correr() async {
    try {
      final documentos = await getApplicationDocumentsDirectory();
      final segundaTanda = File('${documentos.path}/$_banderaSegundaTanda').existsSync();
      _carpeta = Directory('${documentos.path}/recorrido');
      if (_carpeta.existsSync()) _carpeta.deleteSync(recursive: true);
      _carpeta.createSync(recursive: true);

      await _esperarPrimerCuadro();
      await capturar('arranque');

      await esperar(_hay(const Key('login_email')), 'la pantalla de inicio de sesión');
      await capturar('inicio-de-sesion');
      // Las pantallas a las que se llega desde el inicio de sesión, sin sesión iniciada.
      await _visitar(_visitasSinSesion.first, sinSesion: true);
      await _visitar(_visitasSinSesion.last, sinSesion: true);
      await esperar(_hay(const Key('login_email')), 'la pantalla de inicio de sesión');

      await _escribir(const Key('login_email'), 'demo@colportores.app');
      await _escribir(const Key('login_password'), 'demo1234');
      await capturar('datos-cargados');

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
          await pausa(const Duration(seconds: 2));
          await capturar('buscar-respaldo');
          await _tocar(const Key('recuperacion_cta2'));
          await esperar(
            _hay(const Key('recuperacion_hoja_confirmar')),
            'la hoja «¿Empezar sin recuperar?»',
          );
          await pausa(const Duration(seconds: 1));
          await capturar('empezar-sin-recuperar');
          await _tocar(const Key('recuperacion_hoja_confirmar'));
        } else if (permiso() && !vioPermiso) {
          vioPermiso = true;
          await pausa(const Duration(seconds: 1));
          await capturar('permiso-notificaciones');
          await _tocar(const Key('permiso_notificaciones_ahora_no'));
        } else {
          await pausa(const Duration(milliseconds: 300));
        }
      }
      // Inicio termina de armarse (la lista, el aviso, el mapa de fondo).
      await pausa(const Duration(seconds: 3));

      for (final pestana in _pestanas) {
        if (pestana != 'hoy') {
          await _tocar(Key('inicio_pestana_$pestana'));
          await pausa(const Duration(seconds: 3));
        }
        await capturar(pestana);
      }

      // Las pantallas que se abren desde las pestañas: cada visita es independiente, y una que no se
      // pueda hacer queda anotada en `omitidas` sin cortar el resto (el host la cuenta como falla).
      for (final visita in _visitas) {
        await _visitar(visita);
      }

      // Los datos de la cuenta de demostración para las pantallas que cuelgan de ellos (#815): se siembran
      // después de las visitas de arriba, que se hicieron con la cuenta vacía (la Lista sin ubicaciones
      // ofrece «Registrar la primera»; con datos esa clave desaparece).
      // La segunda tanda (#815): sin el archivo `recorrido_segunda_tanda` el recorrido es el de #814.
      // `recorrido_todo.sh` lo deja (por `recorrido.sh`) solo en iPhone chico y texto al 200 %.
      if (segundaTanda) {
        final sembrada = await _sembrar();
        // Sin datos no hay nada que visitar con datos: las visitas de abajo cuentan como omitidas.
        final nuevas = [...visitasA, ...visitasB, ...visitasC, ...visitasD];
        for (final visita in nuevas) {
          if (sembrada) {
            await _visitar(visita);
          } else {
            _omitir(
              visita,
              0,
              'la semilla de la cuenta de demostración falló (ver la primera omitida)',
            );
          }
        }
      }

      File('${_carpeta.path}/fin').writeAsStringSync('ok');
    } on Object catch (error, pila) {
      _fallar(error, pila);
    }
  }

  // ---- Visitas ---------------------------------------------------------------------------------------

  /// Hace los pasos de [visita] y vuelve a Inicio, pase lo que pase. Si algo falla lo anota en `omitidas`
  /// (la visita, el paso, el error y los textos que se veían) y sigue con la siguiente.
  Future<void> _visitar(Visita visita, {bool sinSesion = false}) async {
    var indice = 0;
    try {
      if (visita.pestana != null) {
        await _volverAInicio();
        await _tocar(Key('inicio_pestana_${visita.pestana}'));
        await pausa(const Duration(seconds: 2));
      }
      for (final paso in visita.pasos) {
        switch (paso) {
          case K(:final clave, :final navega, :final ultimo):
            // Un toque a un botón apagado (la cuenta de demostración tiene $ 0 en mano, sin tickets ni
            // depósitos que cargar) no hace nada y la captura saldría de la pantalla de antes: si el
            // toque tiene que abrir una pantalla, se espera a que se apile; si no, la visita cae en
            // `omitidas` y cuenta como falla (#801, revisión del PR #814).
            await _tocarYEsperar(
              () => tocarClave(clave, ultimo: ultimo),
              navega: navega,
              que: 'la clave $clave',
            );
          case T(:final texto, :final navega):
            await _tocarYEsperar(() => tocarTexto(texto), navega: navega, que: 'el texto «$texto»');
          case Tip(:final mensaje, :final navega):
            await _tocarYEsperar(
              () => tocarTooltip(mensaje),
              navega: navega,
              que: 'el botón «$mensaje»',
            );
          case W(:final clave, :final texto):
            await escribir(clave, texto);
          case C(:final nombre):
            await capturar(nombre);
          case Atras():
            await navigatorKeyColportores.currentState?.maybePop();
            await pausa(const Duration(seconds: 1));
          case Espera(:final clave, :final tope):
            await esperar(() => hayClave(clave), 'la clave $clave', tope: tope);
          case Pausa(:final duracion):
            await pausa(duracion);
          case Fn(:final accion):
            await accion(this);
        }
        indice++;
      }
    } on Object catch (error) {
      _omitir(visita, indice, error);
    } finally {
      try {
        await _volverAInicio(destino: sinSesion ? const Key('login_email') : null);
        // Un hilo que se cortó a mitad (una venta, un cobro) puede seguir vivo y empujar su próxima pantalla
        // después del `popUntil`: se espera a que deje de moverse y se vuelve a cerrar.
        if (!sinSesion) await _asentarNavegacion();
      } on Object catch (error) {
        _omitir(visita, indice, 'no volvió a Inicio: $error');
      }
    }
  }

  /// Toca con [tocar] y, si [navega], espera a que se apile una pantalla.
  Future<void> _tocarYEsperar(
    Future<void> Function() tocar, {
    required bool navega,
    required String que,
  }) async {
    final pantallas = _pantallas();
    final antes = pantallas.cambios.value;
    await tocar();
    if (navega) {
      await esperar(
        () => pantallas.cambios.value != antes,
        'que $que abra una pantalla (¿el botón está apagado?)',
        tope: const Duration(seconds: 10),
      );
    }
    await pausa(const Duration(milliseconds: 2500));
  }

  /// Espera a que ninguna pantalla se apile ni se desapile durante 3 s y deja Inicio a la vista.
  Future<void> _asentarNavegacion() async {
    final pantallas = _pantallas();
    for (var vuelta = 0; vuelta < 3; vuelta++) {
      final antes = pantallas.cambios.value;
      await pausa(const Duration(seconds: 3));
      if (pantallas.cambios.value == antes) return;
      await _volverAInicio();
    }
  }

  /// Siembra la cuenta de demostración (`recorrido/semilla.dart`). Si falla no hay nada que visitar con datos:
  /// el recorrido entero queda como fallido.
  Future<bool> _sembrar() async {
    try {
      await _volverAInicio();
      await sembrarRecorrido(this);
      await pausa(const Duration(seconds: 2));
      return true;
    } on Object catch (error) {
      _omitir(const Visita('semilla', null, []), 0, error);
      return false;
    }
  }

  /// El observador de navegación de la app: su contador sube cada vez que se apila o desapila una pantalla.
  PantallasSobreElMapa _pantallas() => ProviderScope.containerOf(
    navigatorKeyColportores.currentContext!,
  ).read(pantallasSobreElMapaProvider);

  /// Cierra todo lo que esté encima de Inicio (pantallas, hojas, diálogos) y espera a verlo. Sin sesión
  /// el destino es el inicio de sesión ([destino]).
  Future<void> _volverAInicio({Key? destino}) async {
    final navegador = navigatorKeyColportores.currentState;
    if (navegador != null && navegador.canPop()) {
      navegador.popUntil((ruta) => ruta.isFirst);
    }
    await pausa(const Duration(milliseconds: 800));
    await esperar(
      _hay(destino ?? const Key('inicio_principal')),
      'volver a ${destino == null ? 'Inicio' : 'el inicio de sesión'}',
      tope: const Duration(seconds: 20),
    );
  }

  void _omitir(Visita visita, int paso, Object error) {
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
  @override
  Future<void> capturar(String nombre) async {
    _paso++;
    await pausa(const Duration(milliseconds: 600));
    final numerado = '${_paso.toString().padLeft(2, '0')}-$nombre';
    File('${_carpeta.path}/paso').writeAsStringSync('$_paso|$numerado');
    final ack = File('${_carpeta.path}/ack');
    await esperar(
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

  @override
  Future<void> pausa(Duration d) => Future<void>.delayed(d);

  Future<void> _esperarPrimerCuadro() async {
    await WidgetsBinding.instance.endOfFrame;
    await pausa(const Duration(milliseconds: 300));
  }

  @override
  Future<void> esperar(
    bool Function() condicion,
    String que, {
    Duration tope = const Duration(seconds: 90),
  }) async {
    final limite = DateTime.now().add(tope);
    while (!condicion()) {
      if (DateTime.now().isAfter(limite)) {
        throw TimeoutException('no apareció $que en ${tope.inSeconds} s');
      }
      await pausa(const Duration(milliseconds: 250));
    }
  }

  bool Function() _hay(Key clave) =>
      () => _buscar((e) => e.widget.key == clave) != null;

  /// El primer elemento del árbol que cumple [condicion] (recorrido en profundidad); con [ultimo], el último:
  /// las pantallas de abajo siguen en el árbol y el último es el de la pantalla de más arriba.
  Element? _buscar(bool Function(Element) condicion, {bool ultimo = false}) {
    Element? encontrado;
    void visitar(Element e) {
      if (encontrado != null && !ultimo) return;
      if (condicion(e)) {
        encontrado = e;
        if (!ultimo) return;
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

  // ---- Lo que el robot le ofrece a los pasos con código propio ([Fn]) -----------------------------------

  @override
  ProviderContainer get contenedor =>
      ProviderScope.containerOf(navigatorKeyColportores.currentContext!);

  @override
  NavigatorState get navegador => navigatorKeyColportores.currentState!;

  @override
  bool hayClave(String clave) => _buscar(_conClave(clave)) != null;

  @override
  bool hayTexto(String texto) => _buscar(_esTexto(texto)) != null;

  bool Function(Element) _esTexto(String texto) =>
      (e) => e.widget is Text && _textoDe(e.widget as Text) == texto;

  String? _textoDe(Text t) => t.data ?? t.textSpan?.toPlainText();

  @override
  Future<void> tocarClave(String clave, {bool ultimo = false}) =>
      _tocarSi(_conClave(clave), 'la clave $clave', ultimo: ultimo);

  @override
  Future<void> tocarTexto(String texto) =>
      _tocarSi(_esTexto(texto), 'el texto «$texto»', ultimo: true);

  @override
  Future<void> tocarTooltip(String mensaje) => _tocarSi(
    (e) => e.widget is Tooltip && (e.widget as Tooltip).message == mensaje,
    'el botón «$mensaje»',
    ultimo: true,
  );

  @override
  Future<void> escribir(String clave, String texto) => _escribir(Key(clave), texto);

  @override
  Future<void> empujar(Route<void> ruta) async {
    final pantallas = _pantallas();
    final antes = pantallas.cambios.value;
    unawaited(navegador.push(ruta));
    await esperar(
      () => pantallas.cambios.value != antes,
      'que se apile la pantalla empujada',
      tope: const Duration(seconds: 10),
    );
    await pausa(const Duration(milliseconds: 2500));
  }

  @override
  Future<void> volverAInicio() => _volverAInicio();

  // ---- Manos ------------------------------------------------------------------------------------------

  /// Toca el centro del widget con [clave], con los mismos eventos que un dedo.
  Future<void> _tocar(Key clave) =>
      _tocarSi((e) => e.widget.key == clave, 'el widget $clave para tocarlo');

  bool Function(Element) _conClave(String clave) =>
      (e) => e.widget.key == Key(clave);

  /// Toca el centro del primer widget que cumple [condicion] (lo desliza a la vista si hace falta).
  Future<void> _tocarSi(bool Function(Element) condicion, String que, {bool ultimo = false}) async {
    await esperar(
      () => _buscar(condicion, ultimo: ultimo) != null,
      que,
      tope: const Duration(seconds: 25),
    );
    final elemento = _buscar(condicion, ultimo: ultimo)!;
    try {
      await Scrollable.ensureVisible(
        elemento,
        alignment: 0.5,
        duration: const Duration(milliseconds: 150),
      );
    } on Object {
      // Sin área que se deslice: ya está a la vista.
    }
    await pausa(const Duration(milliseconds: 300));
    final caja = elemento.renderObject! as RenderBox;
    final centro = caja.localToGlobal(caja.size.center(Offset.zero));
    final vista = ui.PlatformDispatcher.instance.implicitView!.viewId;
    final puntero = 1000 + _paso;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(pointer: puntero, position: centro, viewId: vista),
    );
    await pausa(const Duration(milliseconds: 80));
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(pointer: puntero, position: centro, viewId: vista),
    );
    await pausa(const Duration(milliseconds: 400));
  }

  /// Escribe [texto] en el campo con [clave], por el mismo camino que el teclado (avisa `onChanged`).
  Future<void> _escribir(Key clave, String texto) async {
    await esperar(_hay(clave), 'el campo $clave para escribir');
    final elemento = _buscar((e) => e.widget.key == clave, ultimo: true)!;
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
    await pausa(const Duration(milliseconds: 300));
  }
}

// ---- El inventario de pantallas ---------------------------------------------------------------------

/// Sin sesión: la primera y la última se hacen desde el inicio de sesión (olvidé la clave y registrarme).
const _visitasSinSesion = [
  Visita('recuperar-clave', null, [K('login_olvidaste_clave'), C('recuperar-clave'), Atras()]),
  Visita('registro', null, [K('login_ir_a_registro'), C('registro'), Atras()]),
];

/// Las pantallas que se abren desde las pestañas de Inicio y desde su barra (#801). Cada visita se
/// hace sola y vuelve a Inicio; los textos de las pantallas salen con los datos de la cuenta de demostración.
const _visitas = [
  // Barra de Inicio: campana y engranaje.
  Visita('centro-de-notificaciones', 'hoy', [
    K('inicio_notificaciones'),
    C('centro-de-notificaciones'),
  ]),
  Visita('configuracion', 'hoy', [K('inicio_configuracion'), C('configuracion')]),
  Visita('configuracion-notificaciones', 'hoy', [
    K('inicio_configuracion'),
    K('configuracion_notificaciones'),
    C('configuracion-notificaciones'),
  ]),
  Visita('mapas-sin-conexion', 'hoy', [
    K('inicio_configuracion'),
    K('configuracion_mapas_offline'),
    C('mapas-sin-conexion'),
  ]),
  Visita('sincronizacion', 'hoy', [
    K('inicio_configuracion'),
    K('configuracion_sincronizacion'),
    C('sincronizacion'),
  ]),
  Visita('borrar-datos-locales', 'hoy', [
    K('inicio_configuracion'),
    K('configuracion_borrar_datos'),
    C('borrar-datos-locales'),
  ]),
  Visita('eliminar-mi-cuenta', 'hoy', [
    K('inicio_configuracion'),
    K('configuracion_eliminar_cuenta'),
    C('eliminar-mi-cuenta'),
  ]),
  // Hoy: la jornada (iniciar, y desde la jornada en curso el mapa y finalizar).
  Visita('jornada-en-curso', 'hoy', [K('jornada_iniciar', navega: false), C('jornada-en-curso')]),
  Visita('finalizar-jornada', 'hoy', [K('jornada_finalizar'), C('finalizar-jornada')]),
  // Mapa: el alta sobre el mapa (vista 41). La cuenta de demostración no trae ubicaciones: la hoja de una
  // casa y lo que se abre desde ella no se alcanzan sin crear una antes (pendiente P2 de #801).
  Visita('alta-sobre-el-mapa', 'mapa', [
    K('mapa_nueva'),
    C('alta-sobre-el-mapa'),
    K('alta_mapa_principal', navega: false),
    C('alta-que-hay-aca'),
  ]),
  // Lista: alta de ubicación en pantalla propia.
  Visita('lista-nueva-ubicacion', 'lista', [
    K('lista_registrar_primera'),
    C('lista-nueva-ubicacion'),
  ]),
  // Ventas: registrar una venta, precios y entregas pendientes.
  Visita('elegir-persona-para-vender', 'ventas', [
    K('ventas_registrar'),
    C('elegir-persona-para-vender'),
  ]),
  Visita('precios', 'ventas', [K('ventas_precios'), C('precios')]),
  Visita('entregas-pendientes', 'ventas', [K('ventas_entregas'), C('entregas-pendientes')]),
  // Cuenta: las cifras, los pedidos, los tickets y las transferencias. «Cargar ticket» y «Registrar depósito»
  // están apagados con $ 0 en mano (la cuenta de demostración): van a #815.
  Visita('mi-plata-en-mano', 'cuenta', [K('cuenta_enMano'), C('mi-plata-en-mano')]),
  Visita('mi-plata-por-cobrar', 'cuenta', [K('cuenta_porCobrar'), C('mi-plata-por-cobrar')]),
  Visita('pedir-pedido', 'cuenta', [K('cuenta_hacer_un_pedido'), C('pedir-pedido')]),
  Visita('mis-pedidos', 'cuenta', [K('cuenta_mis_pedidos'), C('mis-pedidos')]),
  Visita('mis-tickets', 'cuenta', [K('cuenta_mis_tickets'), C('mis-tickets')]),
  Visita('pedir-transferencia', 'cuenta', [
    K('cuenta_pedir_transferencia'),
    C('pedir-transferencia'),
  ]),
  Visita('transferencias', 'cuenta', [K('cuenta_ver_transferencias'), C('transferencias')]),
];
