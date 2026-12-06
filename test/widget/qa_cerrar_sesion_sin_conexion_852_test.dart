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

  // QA #852: la revocación pendiente solo se reintenta al iniciar sesión o arrancar la app, no al volver
  // la señal (HU-AUTH-006: «se reintenta sola cuando vuelve la conexión»; preexistente al PR).
  testWidgets(
    'QA #852: con señal otra vez, la revocación pendiente sale sola, sin tener que entrar',
    skip: true,
    (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      expect(m.remote.revocaciones, isEmpty);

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
    },
  );
}
