// Recorrido de punta a punta de la app real en un iPhone simulado (#789, seguimiento de #780):
// arranque → inicio de sesión → Inicio → las pestañas, con una captura por paso.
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

      File('${_carpeta.path}/fin').writeAsStringSync('ok');
    } on Object catch (error, pila) {
      _fallar(error, pila);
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
  Future<void> _tocar(Key clave) async {
    await _esperar(_hay(clave), 'el widget $clave para tocarlo');
    final elemento = _buscar((e) => e.widget.key == clave)!;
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
