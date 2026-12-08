// #828 (seguimiento de #806): «Cerrar sesión» con la cuenta suspendida y fotos de tickets sin subir
// (HU-AUTH-013 / HU-AUTH-006; decisión de Cristian, 03/12, «Cerrar susp.»): la hoja dice la verdad
// (la cuenta está suspendida y las fotos quedan guardadas en el teléfono hasta que se la
// reactiven), no pide conectarse, deja «Cancelar» como acción principal y «Cerrar sesión igual»
// como secundaria. Con la cuenta activa la hoja sigue como estaba («Foto sin sub»).
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';

const _fotos3Suspendida =
    'Tu cuenta está suspendida: las 3 fotos de tickets que tenés sin subir quedan guardadas en '
    'este teléfono hasta que te la reactiven.';
const _fotos1Suspendida =
    'Tu cuenta está suspendida: la foto de ticket que tenés sin subir queda guardada en este '
    'teléfono hasta que te la reactiven.';

Mundo791 _mundo({
  int pendientes = 0,
  int fotos = 0,
  EstadoCuenta cuenta = EstadoCuenta.suspendida,
}) {
  final m = Mundo791(cuenta: cuenta);
  m.datos.respuestas
    ..clear()
    ..add(Right(resumen791(pendientes: pendientes, fotos: fotos)));
  return m;
}

/// Desde la pantalla de la cuenta suspendida («Ir a Configuración») hasta la hoja de cierre.
Future<void> _abrirHoja(WidgetTester tester, Mundo791 m) async {
  if (m.desdeSuspendida) {
    await tocar791(tester, k791('espera_ir_a_configuracion'));
  }
  await tocar791(tester, k791('configuracion_cerrar_sesion'));
}

bool _esPrincipal(WidgetTester tester, String clave) =>
    k791(clave).evaluate().single.widget is FilledButton;

void main() {
  group('«Cerrar sesión» con la cuenta suspendida y fotos sin subir (#828)', () {
    testWidgets('dado que mi cuenta está suspendida y tengo 3 fotos sin subir, cuando toco «Cerrar '
        'sesión», entonces la hoja dice la verdad y no pide conectarse', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(k791('configuracion_dialogo_cierre'), findsOneWidget);
      expect(find.text(_fotos3Suspendida), findsOneWidget);
      expect(k791('configuracion_aviso_fotos_suspendida'), findsOneWidget);
      expect(k791('configuracion_aviso_fotos'), findsNothing);
      expect(find.textContaining('Conectate'), findsNothing, reason: 'no puede subir: no se pide');
      expect(k791('configuracion_reintentar_conteo'), findsNothing);
      expect(k791('configuracion_todo_sincronizado'), findsNothing, reason: 'no está todo subido');
      expect(find.text('Cerrar sesión igual'), findsOneWidget);
      sinFallos791(tester);
      sinTextoCortado791(tester);
    });

    testWidgets('«Cancelar» es la acción principal y «Cerrar sesión igual» la secundaria, en ese '
        'orden', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(_esPrincipal(tester, 'configuracion_dialogo_cancelar'), isTrue);
      expect(_esPrincipal(tester, 'configuracion_dialogo_confirmar'), isFalse);
      expect(
        tester.getTopLeft(k791('configuracion_dialogo_cancelar')).dy,
        lessThan(tester.getTopLeft(k791('configuracion_dialogo_confirmar')).dy),
      );
    });

    testWidgets('con una sola foto, el aviso va en singular', (tester) async {
      final m = _mundo(fotos: 1);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(find.text(_fotos1Suspendida), findsOneWidget);
    });

    testWidgets('«Cerrar sesión igual» cierra la sesión y no borra nada del teléfono', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await _abrirHoja(tester, m);

      await tocar791(tester, k791('configuracion_dialogo_confirmar'));

      expect(m.container.read(sesionProvider).value, isNull);
      expect(k791('login_enviar'), findsOneWidget);
      expect(m.datos.borrados, isEmpty, reason: 'cerrar sesión no borra datos locales');
    });

    testWidgets('«Cancelar» cierra la hoja y la sesión sigue abierta', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await _abrirHoja(tester, m);

      await tocar791(tester, k791('configuracion_dialogo_cancelar'));

      expect(k791('configuracion_dialogo_cierre'), findsNothing);
      expect(m.container.read(sesionProvider).value, isNotNull);
      expect(m.datos.borrados, isEmpty);
    });

    testWidgets('doble toque en «Cerrar sesión igual»: cierra una sola vez y la hoja no se traba', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await _abrirHoja(tester, m);

      await tester.tap(k791('configuracion_dialogo_confirmar'));
      await tester.tap(k791('configuracion_dialogo_confirmar'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(m.container.read(sesionProvider).value, isNull);
      expect(k791('login_enviar'), findsOneWidget);
      sinFallos791(tester);
    });

    testWidgets('con operaciones y fotos sin subir, avisa las dos cosas y deja cerrar igual', (
      tester,
    ) async {
      final m = _mundo(pendientes: 2, fotos: 3);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(find.text(_fotos3Suspendida), findsOneWidget);
      expect(k791('configuracion_aviso_pendientes'), findsOneWidget);
      expect(find.textContaining('cuando vuelvas a iniciar sesión'), findsNothing);
      expect(_esPrincipal(tester, 'configuracion_dialogo_cancelar'), isTrue);
      expect(find.text('Cerrar sesión igual'), findsOneWidget);
    });

    testWidgets('con solo operaciones sin sincronizar, dice que quedan guardadas hasta que se la '
        'reactiven (P1, decisión del orquestador 03/12)', (tester) async {
      final m = _mundo(pendientes: 2);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(
        find.text(
          'Tenés 2 operaciones sin sincronizar. Tu cuenta está suspendida: quedan guardadas en '
          'este teléfono hasta que te la reactiven.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('cuando vuelvas a iniciar sesión'), findsNothing);
      expect(_esPrincipal(tester, 'configuracion_dialogo_cancelar'), isTrue);
      expect(find.text('Cerrar sesión igual'), findsOneWidget);
    });

    testWidgets('con una sola operación, el aviso va en singular', (tester) async {
      final m = _mundo(pendientes: 1);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(
        find.text(
          'Tenés 1 operación sin sincronizar. Tu cuenta está suspendida: queda guardada en este '
          'teléfono hasta que te la reactiven.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('datos límite: 4500 fotos', (tester) async {
      final m = _mundo(fotos: 4500);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(
        find.text(
          'Tu cuenta está suspendida: las 4500 fotos de tickets que tenés sin subir quedan '
          'guardadas en este teléfono hasta que te la reactiven.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('sin fotos, la hoja de una cuenta suspendida sigue como siempre', (tester) async {
      final m = _mundo();
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(k791('configuracion_aviso_fotos_suspendida'), findsNothing);
      expect(k791('configuracion_todo_sincronizado'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsWidgets);
      expect(_esPrincipal(tester, 'configuracion_dialogo_confirmar'), isTrue);
    });

    testWidgets('volver atrás y reentrar: la hoja vuelve a decir lo mismo', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await _abrirHoja(tester, m);
      await tocar791(tester, k791('configuracion_dialogo_cancelar'));

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      expect(find.text(_fotos3Suspendida), findsOneWidget);
      expect(k791('configuracion_dialogo_cancelar'), findsOneWidget);
    });

    testWidgets('texto al 200 % en 320×568: el aviso y los botones se leen enteros', (
      tester,
    ) async {
      final m = _mundo(pendientes: 2, fotos: 3);
      await montar791(tester, m, tamano: const Size(320, 568), escala: 2);

      await _abrirHoja(tester, m);

      sinFallos791(tester);
      sinTextoCortado791(tester);
    });
  });

  group('con la cuenta activa la hoja sigue como estaba («Foto sin sub»)', () {
    testWidgets('con operaciones sin sincronizar, el aviso es el de siempre', (tester) async {
      final m = _mundo(pendientes: 2, cuenta: EstadoCuenta.activa);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(
        find.text(
          'Tenés 2 operaciones sin sincronizar. Si cerrás sesión ahora, se subirán cuando vuelvas '
          'a iniciar sesión.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('con 3 fotos sin subir pide conectarse y no deja cerrar', (tester) async {
      final m = _mundo(fotos: 3, cuenta: EstadoCuenta.activa);
      await montar791(tester, m);

      await _abrirHoja(tester, m);

      expect(
        find.text('Tenés 3 fotos de tickets sin subir. Conectate para que suban antes de seguir.'),
        findsOneWidget,
      );
      expect(k791('configuracion_aviso_fotos_suspendida'), findsNothing);
      expect(k791('configuracion_dialogo_confirmar'), findsNothing);
      expect(k791('configuracion_reintentar_conteo'), findsOneWidget);
    });
  });
}
