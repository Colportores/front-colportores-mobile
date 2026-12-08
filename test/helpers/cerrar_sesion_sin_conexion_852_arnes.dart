// Arnés de «Cerrar sesión» sin conexión (HU-AUTH-006, «Logout sin conexión»; artboard 16A·05, #852):
// lleva la app, con la sesión iniciada, hasta la hoja «¿Cerrar sesión?», corta la señal y confirma. El
// artboard dibuja el login con el aviso «Cerraste sesión en este teléfono…»: no hay un estado de la
// hoja para esto, porque sin señal el cierre sale bien (la revocación queda pendiente).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_eliminar_cuenta_791_arnes.dart';

export 'qa_eliminar_cuenta_791_arnes.dart';

/// El texto literal de HU-AUTH-006, «Logout sin conexión».
const avisoSinConexion852 =
    'Cerraste sesión en este teléfono. Se va a cerrar por completo cuando haya conexión.';

const errorAlCerrar852 = 'No pudimos cerrar la sesión. Probá de nuevo.';

final login852 = find.byKey(const Key('login_email'));
final aviso852 = find.byKey(const Key('login_aviso_sesion'));
final bordeDiscontinuo852 = find.byKey(const Key('login_aviso_sesion_borde_discontinuo'));
final cerrarAviso852 = find.byKey(const Key('login_aviso_sesion_cerrar'));

/// La sesión guardada en el teléfono, que puede fallar al borrarla (un fallo a mitad del cierre).
final class LocalQueNoBorra852 implements AuthLocalDataSource {
  SesionModel? _sesion;
  bool fallar = false;
  int intentos = 0;

  @override
  Future<SesionModel?> leerSesion() async => _sesion;

  @override
  Future<void> guardarSesion(SesionModel sesion) async => _sesion = sesion;

  @override
  Future<void> borrarSesion() async {
    intentos++;
    if (fallar) throw Exception('keystore');
    _sesion = null;
  }
}

/// Monta la app con la sesión iniciada, en Configuración.
Future<Mundo791> montar852(
  WidgetTester tester, {
  Mundo791? mundo,
  Size tamano = chico791,
  double escala = 1,
  bool oscuro = false,
  bool conReintentoDeRevocacion = false,
}) async {
  tester.platformDispatcher.platformBrightnessTestValue = oscuro
      ? Brightness.dark
      : Brightness.light;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  return montar791(
    tester,
    mundo ?? Mundo791(),
    tamano: tamano,
    escala: escala,
    conReintentoDeRevocacion: conReintentoDeRevocacion,
  );
}

/// Abre la hoja «¿Cerrar sesión?» desde Configuración (o desde la pantalla de la cuenta suspendida).
Future<void> abrirHoja852(WidgetTester tester, Mundo791 m) async {
  if (m.desdeSuspendida) await tocar791(tester, k791('espera_ir_a_configuracion'));
  await tocar791(tester, k791('configuracion_cerrar_sesion'));
}

/// Hasta el login con el aviso de 16A·05: sin señal, abre la hoja y confirma el cierre.
Future<void> cerrarSinSenal852(
  WidgetTester tester,
  Mundo791 m, {
  String confirmar = 'configuracion_dialogo_confirmar',
}) async {
  await abrirHoja852(tester, m);
  m.remote.simularSinConexion = true;
  await tocar791(tester, k791(confirmar));
}

/// La app se cierra (matan el proceso) y se abre de nuevo, sin sesión y con lo que quedó guardado en el
/// teléfono (#854): la misma sesión local, el mismo almacén de la revocación pendiente y el mismo
/// servidor.
Future<void> reabrir852(
  WidgetTester tester,
  Mundo791 m, {
  bool conReintentoDeRevocacion = false,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  m.container.dispose();
  await montar791(tester, m, entrar: false, conReintentoDeRevocacion: conReintentoDeRevocacion);
}

/// Nada se desborda y ningún texto queda cortado con puntos suspensivos.
void sinFallos852(WidgetTester tester) {
  sinFallos791(tester);
  sinTextoCortado791(tester);
}

Future<void> capturar852(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/852_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
