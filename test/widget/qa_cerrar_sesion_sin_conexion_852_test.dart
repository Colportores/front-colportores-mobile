// QA de #852 (16A·05 «Cerrar sesión» sin conexión, HU-AUTH-006 «Logout sin conexión»): lo que el
// arnés de la implementación no recorre. Entrar de nuevo todavía sin señal, ir a «¿Olvidaste tu
// contraseña?» y volver, la revocación pendiente cuando vuelve la señal, el aviso con el teclado
// abierto y el aviso anunciado a quien usa lector de pantalla.
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

void main() {
  testWidgets('entrar de nuevo todavía sin señal: el aviso sigue, lo tipeado no se pierde y '
      '«Entrar» vuelve a habilitarse', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);

    await tester.enterText(k791('login_email'), correo791);
    await tester.enterText(k791('login_password'), password791);
    await tester.pump();
    await tocar791(tester, k791('login_enviar'));

    expect(login852, findsOneWidget, reason: 'sin señal no se puede entrar');
    expect(aviso852, findsOneWidget, reason: 'el cierre sigue pendiente');
    expect(m.remote.revocaciones, isEmpty);
    expect(tester.widget<TextField>(login852).controller!.text, correo791);
    expect(tester.widget<TextField>(k791('login_password')).controller!.text, password791);
    final enviar = tester.widget<FilledButton>(k791('login_enviar'));
    expect(enviar.onPressed, isNotNull, reason: 'el control no queda trabado en «cargando»');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    sinFallos852(tester);
  });

  testWidgets('ir a «¿Olvidaste tu contraseña?» y volver deja el aviso', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);

    await tocar791(tester, k791('login_olvidaste_clave'));
    expect(login852, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(login852, findsOneWidget);
    expect(aviso852, findsOneWidget);
    sinFallos852(tester);
  });

  testWidgets('el aviso se anuncia como estado, con el texto literal de la HU, y la ✕ del círculo '
      'no se lee', (tester) async {
    final semantica = tester.ensureSemantics();
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);

    final nodo = tester.getSemantics(
      find
          .ancestor(
            of: aviso852,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true,
            ),
          )
          .first,
    );
    expect(nodo.label, contains(avisoSinConexion852));
    expect(nodo.label, isNot(contains('close')), reason: 'el ícono es decorativo');
    expect(nodo.label, isNot(contains('Cerrar aviso')));
    semantica.dispose();
  });

  testWidgets('con el teclado abierto a 320x568 x2 los dos campos se pueden alcanzar', (
    tester,
  ) async {
    final m = await montar852(tester, tamano: const Size(320, 568), escala: 2);
    await cerrarSinSenal852(tester, m);

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    for (final campo in ['login_email', 'login_password']) {
      await tester.ensureVisible(k791(campo));
      await tester.pump();
      final r = tester.getRect(k791(campo));
      expect(r.bottom, lessThanOrEqualTo(568 - 280), reason: '$campo queda tapado por el teclado');
    }
    sinFallos852(tester);
  });

  // HU-AUTH-006: «la revocación del JWT queda pendiente y se reintenta sola cuando vuelve la conexión»
  // (seguimiento #854). La pendiente vive en el almacén seguro: sobrevive a que se cierre la app.
  testWidgets('con señal otra vez, la revocación pendiente sale sola, sin tener que entrar', (
    tester,
  ) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    expect(m.remote.revocaciones, isEmpty);
    expect(await m.pendientes.leer(), isNotEmpty, reason: 'queda guardada al cerrar sin señal');

    m.remote.simularSinConexion = false;
    m.monitor.controlador.add(TipoConexion.sinConexion);
    await tester.pump();
    m.monitor.controlador.add(TipoConexion.wifi);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(
      m.remote.revocaciones,
      hasLength(1),
      reason: 'HU-AUTH-006: la revocación «se reintenta sola cuando vuelve la conexión»',
    );
    expect(await m.pendientes.leer(), isEmpty, reason: 'si salió bien, se borra la pendiente');
    expect(login852, findsOneWidget, reason: 'sigue en el login: no hizo falta entrar');
    sinFallos852(tester);
  });

  testWidgets('si la señal vuelve pero el servidor todavía no contesta, sigue pendiente y sale '
      'en la próxima vuelta de la señal', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);

    m.monitor.controlador.add(TipoConexion.wifi);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(m.remote.revocaciones, isEmpty, reason: 'el servidor sigue sin responder');
    expect(await m.pendientes.leer(), isNotEmpty);

    m.remote.simularSinConexion = false;
    m.monitor.controlador.add(TipoConexion.datosMoviles);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1));
    expect(await m.pendientes.leer(), isEmpty);
  });

  testWidgets('la señal que parpadea no revoca dos veces', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    m.remote.simularSinConexion = false;

    for (final tipo in [TipoConexion.wifi, TipoConexion.sinConexion, TipoConexion.wifi]) {
      m.monitor.controlador.add(tipo);
      await tester.pump();
    }
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1));
  });

  testWidgets('con la app cerrada y abierta de nuevo sin señal, la pendiente sigue, y sale cuando '
      'vuelve la señal sin entrar', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    expect(m.remote.revocaciones, isEmpty);

    // La app se cierra (matan el proceso) y se abre otra vez, todavía sin señal.
    await reabrir852(tester, m);
    expect(login852, findsOneWidget);
    expect(m.remote.revocaciones, isEmpty, reason: 'sin señal no se puede revocar');
    expect(await m.pendientes.leer(), isNotEmpty, reason: 'la pendiente sobrevivió al cierre');

    m.remote.simularSinConexion = false;
    m.monitor.controlador.add(TipoConexion.sinConexion);
    await tester.pump();
    m.monitor.controlador.add(TipoConexion.wifi);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1), reason: 'sale sola, aunque no entre');
    expect(await m.pendientes.leer(), isEmpty);
    expect(login852, findsOneWidget);
    sinFallos852(tester);
  });

  testWidgets('con la app abierta de nuevo y con señal, la pendiente sale al arrancar', (
    tester,
  ) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    // La señal vuelve, pero la app se cierra antes de enterarse.
    m.remote.simularSinConexion = false;
    expect(m.remote.revocaciones, isEmpty);

    await reabrir852(tester, m);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1));
    expect(await m.pendientes.leer(), isEmpty);
  });

  testWidgets('entrar de nuevo con señal revoca la pendiente', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    m.remote.simularSinConexion = false;

    await tester.enterText(k791('login_email'), correo791);
    await tester.enterText(k791('login_password'), password791);
    await tester.pump();
    await tocar791(tester, k791('login_enviar'));

    expect(m.remote.revocaciones, hasLength(1));
    expect(await m.pendientes.leer(), isEmpty);
  });
}
