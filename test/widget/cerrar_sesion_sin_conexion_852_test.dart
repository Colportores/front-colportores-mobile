// #852 (seguimiento de #839): «Cerrar sesión» sin conexión, artboard 16A·05 de la vista 16
// (HU-AUTH-006, «Logout sin conexión»). Marta, en la calle y sin señal, abre «¿Cerrar sesión?» y
// confirma: el cierre sale bien (la revocación queda pendiente), la app vuelve al login y el login
// muestra el aviso neutro del canvas (borde de trazos gris, el círculo con una ✕, sin botón de
// cierre), no «No pudimos cerrar la sesión». Claro y oscuro, con los tokens del tema.
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

Mundo791 _mundo({
  int pendientes = 0,
  int fotos = 0,
  EstadoCuenta cuenta = EstadoCuenta.activa,
  LocalQueNoBorra852? local,
}) {
  final m = Mundo791(cuenta: cuenta, local: local);
  m.datos.respuestas
    ..clear()
    ..add(Right(resumen791(pendientes: pendientes, fotos: fotos)));
  return m;
}

/// El fondo con que el login pinta el aviso.
Color _fondoDelAviso(WidgetTester tester) {
  final caja = tester.widget<Container>(aviso852);
  return (caja.decoration! as BoxDecoration).color!;
}

void main() {
  // Las guías de contraste de Flutter dan falsos negativos con las fuentes reales: las medidas con la
  // letra real están en `cerrar_sesion_sin_conexion_852_medidas_test.dart`.
  usarFuentesReales408 = false;

  for (final oscuro in [false, true]) {
    final tema = oscuro ? 'oscuro' : 'claro';

    group('16A·05 «Cerrar sesión» sin conexión — tema $tema', () {
      testWidgets('dado que no tengo señal, cuando confirmo «Cerrar sesión», entonces vuelvo al '
          'login con el aviso del canvas y no veo el error genérico', (tester) async {
        final semantica = tester.ensureSemantics();
        final m = await montar852(tester, mundo: _mundo(), oscuro: oscuro);

        await cerrarSinSenal852(tester, m);

        expect(login852, findsOneWidget, reason: 'la UI navega al login');
        expect(k791('configuracion_dialogo_cierre'), findsNothing, reason: 'la hoja se fue');
        expect(
          find.descendant(of: aviso852, matching: find.text(avisoSinConexion852)),
          findsOneWidget,
        );
        expect(find.text(errorAlCerrar852), findsNothing);
        expect(find.text('Reintentar'), findsNothing);
        expect(m.container.read(sesionProvider).value, isNull);
        expect(m.datos.borrados, isEmpty, reason: 'cerrar sesión nunca borra datos locales');
        expect(m.remote.revocaciones, isEmpty, reason: 'la revocación queda pendiente');
        sinFallos852(tester);
        semantica.dispose();
      });

      testWidgets('el aviso es el neutro del canvas: borde de trazos gris, círculo con una ✕, sin '
          '✕ para cerrarlo y anunciado como estado', (tester) async {
        final semantica = tester.ensureSemantics();
        final m = await montar852(tester, mundo: _mundo(), oscuro: oscuro);
        await cerrarSinSenal852(tester, m);

        expect(bordeDiscontinuo852, findsOneWidget);
        expect(cerrarAviso852, findsNothing, reason: 'el canvas no dibuja ✕: dura hasta el login');
        expect(
          find.descendant(of: aviso852, matching: find.byIcon(Icons.close)),
          findsOneWidget,
          reason: 'el círculo lleno con una ✕, no el reloj de los avisos de vencimiento',
        );
        expect(
          find.descendant(of: aviso852, matching: find.byIcon(Icons.timer_outlined)),
          findsNothing,
        );
        final anunciado = find.ancestor(
          of: aviso852,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        );
        expect(anunciado, findsOneWidget);

        // Con los tokens del tema: en oscuro, el fondo del aviso es oscuro (no la tarjeta blanca).
        final fondo = _fondoDelAviso(tester);
        expect(
          fondo.computeLuminance(),
          oscuro ? lessThan(0.2) : greaterThan(0.7),
          reason: 'fondo del aviso $fondo en tema $tema',
        );
        final tema0 = Theme.of(tester.element(aviso852));
        expect(fondo, tema0.colorScheme.surfaceContainerHighest);
        semantica.dispose();
      });

      testWidgets('cumple las guías de accesibilidad con el aviso a 390x844', (tester) async {
        final semantica = tester.ensureSemantics();
        final m = await montar852(
          tester,
          mundo: _mundo(),
          tamano: const Size(390, 844),
          oscuro: oscuro,
        );
        await cerrarSinSenal852(tester, m);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        sinFallos852(tester);
        semantica.dispose();
      });
    });
  }

  group('16A·05 — con lo que hay en el teléfono', () {
    testWidgets('con operaciones sin sincronizar, «Cerrar sesión igual» también deja el aviso y no '
        'borra nada', (tester) async {
      final m = await montar852(tester, mundo: _mundo(pendientes: 3));

      await abrirHoja852(tester, m);
      expect(find.text('Cerrar sesión igual'), findsOneWidget);
      m.remote.simularSinConexion = true;
      await tocar791(tester, k791('configuracion_dialogo_confirmar'));

      expect(login852, findsOneWidget);
      expect(
        find.descendant(of: aviso852, matching: find.text(avisoSinConexion852)),
        findsOneWidget,
      );
      expect(m.datos.borrados, isEmpty);
      expect(find.text(errorAlCerrar852), findsNothing);
    });

    testWidgets('con la cuenta suspendida y 3 fotos sin subir, la hoja mantiene el aviso de #828 y '
        'cerrar sin señal deja el aviso de 16A·05', (tester) async {
      final m = await montar852(tester, mundo: _mundo(fotos: 3, cuenta: EstadoCuenta.suspendida));

      await abrirHoja852(tester, m);
      expect(k791('configuracion_aviso_fotos_suspendida'), findsOneWidget);
      expect(find.textContaining('Tu cuenta está suspendida'), findsOneWidget);
      expect(find.textContaining('Conectate'), findsNothing);
      m.remote.simularSinConexion = true;
      await tocar791(tester, k791('configuracion_dialogo_confirmar'));

      expect(login852, findsOneWidget);
      expect(
        find.descendant(of: aviso852, matching: find.text(avisoSinConexion852)),
        findsOneWidget,
      );
      expect(m.datos.borrados, isEmpty, reason: 'las fotos quedan guardadas en el teléfono');
    });
  });

  group('16A·05 — casos límite', () {
    testWidgets('doble toque en «Cerrar sesión»: se cierra una sola vez y el aviso sale una vez', (
      tester,
    ) async {
      final local = LocalQueNoBorra852();
      final m = await montar852(tester, mundo: _mundo(local: local));
      await abrirHoja852(tester, m);
      m.remote.simularSinConexion = true;

      final confirmar = k791('configuracion_dialogo_confirmar');
      await tester.tap(confirmar);
      await tester.pump();
      await tester.tap(confirmar, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(local.intentos, 1, reason: 'el segundo toque no repite el cierre');
      expect(login852, findsOneWidget);
      expect(aviso852, findsOneWidget);
      sinFallos852(tester);
    });

    testWidgets('falla a mitad del cierre: avisa el error con «Reintentar», nada queda cargando y, '
        'al reintentar sin señal, sale el aviso de 16A·05', (tester) async {
      final local = LocalQueNoBorra852();
      final m = await montar852(tester, mundo: _mundo(local: local));
      await abrirHoja852(tester, m);
      m.remote.simularSinConexion = true;
      local.fallar = true;

      await tocar791(tester, k791('configuracion_dialogo_confirmar'));

      expect(find.text(errorAlCerrar852), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'nada queda cargando');
      expect(aviso852, findsNothing, reason: 'todavía no cerró: no hay aviso de 16A·05');
      expect(m.container.read(sesionProvider).value, isNotNull);
      final reintentar = tester.widget<FilledButton>(k791('configuracion_reintentar'));
      expect(reintentar.onPressed, isNotNull, reason: 'el control vuelve a habilitarse');
      expect(find.text('Cancelar'), findsOneWidget);

      local.fallar = false;
      await tocar791(tester, k791('configuracion_reintentar'));

      expect(login852, findsOneWidget);
      expect(
        find.descendant(of: aviso852, matching: find.text(avisoSinConexion852)),
        findsOneWidget,
      );
      expect(find.text(errorAlCerrar852), findsNothing);
      expect(local.intentos, 2);
    });

    testWidgets('cancelar la hoja sin señal no cierra nada ni deja aviso', (tester) async {
      final local = LocalQueNoBorra852();
      final m = await montar852(tester, mundo: _mundo(local: local));
      await abrirHoja852(tester, m);
      m.remote.simularSinConexion = true;

      await tocar791(tester, k791('configuracion_dialogo_cancelar'));

      expect(k791('configuracion_dialogo_cierre'), findsNothing);
      expect(m.container.read(sesionProvider).value, isNotNull);
      expect(aviso852, findsNothing);
      expect(local.intentos, 0);
    });

    testWidgets('el aviso sigue al ir a «Crear cuenta» y volver atrás', (tester) async {
      final m = await montar852(tester, mundo: _mundo());
      await cerrarSinSenal852(tester, m);

      await tocar791(tester, k791('login_ir_a_registro'));
      expect(login852, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(login852, findsOneWidget);
      expect(
        find.descendant(of: aviso852, matching: find.text(avisoSinConexion852)),
        findsOneWidget,
      );
      sinFallos852(tester);
    });

    testWidgets(
      'al volver la señal y entrar de nuevo, el aviso se va, la revocación pendiente sale '
      'y un cierre con señal ya no deja aviso',
      (tester) async {
        final m = await montar852(tester, mundo: _mundo());
        await cerrarSinSenal852(tester, m);
        expect(aviso852, findsOneWidget);

        m.remote.simularSinConexion = false;
        await tester.enterText(k791('login_email'), correo791);
        await tester.enterText(k791('login_password'), password791);
        await tester.pump();
        await tocar791(tester, k791('login_enviar'));

        expect(aviso852, findsNothing, reason: 'entró: el aviso ya no vale');
        expect(m.remote.revocaciones, hasLength(1), reason: 'la revocación pendiente se reintenta');
        expect(find.text(avisoSinConexion852), findsNothing);

        // Reentrar a la hoja y cerrar CON señal: el login sale sin el aviso.
        await tocar791(tester, k791('inicio_configuracion'));
        await abrirHoja852(tester, m);
        await tocar791(tester, k791('configuracion_dialogo_confirmar'));

        expect(login852, findsOneWidget);
        expect(aviso852, findsNothing, reason: 'con señal el cierre es completo: nada que avisar');
      },
    );
  });
}
