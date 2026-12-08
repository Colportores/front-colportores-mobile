// QA de #856 (PR #857), HU-AUTH-006 «Logout sin conexión»: con la app montada, lo que la
// implementación no recorre: volver al frente sin nada pendiente, lo tipeado en el registro cuando
// el aviso cambia de texto, y accesibilidad del aviso «Tu sesión se cerró por completo.».
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

const _completo = 'Tu sesión se cerró por completo.';

Future<void> _irseYVolver(WidgetTester tester) async {
  for (final estado in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(estado);
  }
  await tester.pump();
}

void main() {
  setUpAll(() => usarFuentesReales408 = false);

  testWidgets('dada la sesión iniciada y nada pendiente, cuando la app vuelve al frente varias '
      'veces, entonces no llama al servidor, no avisa nada y no deja una espera colgada', (
    tester,
  ) async {
    final m = await montar852(tester, conReintentoDeRevocacion: true);

    await _irseYVolver(tester);
    await _irseYVolver(tester);
    // Con una espera programada de más, esto dejaría un Timer pendiente y el test fallaría.
    await tester.pump(SesionNotifier.esperasDeLaRevocacion.last);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, isEmpty);
    expect(aviso852, findsNothing);
    sinFallos852(tester);
  });

  testWidgets('dado el registro a medio llenar, cuando la revocación sale y el aviso pasa a «cerró '
      'por completo», entonces la pantalla no se mueve y lo tipeado sigue', (tester) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    await tocar791(tester, k791('login_ir_a_registro'));
    await tester.enterText(k791('registro_nombre'), 'Lucía');
    await tester.pump();

    m.remote.simularSinConexion = false;
    await _irseYVolver(tester);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1));
    expect(login852, findsNothing, reason: 'sigue en el registro');
    expect(tester.widget<TextField>(k791('registro_nombre')).controller!.text, 'Lucía');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(_completo), findsOneWidget);
  });

  for (final oscuro in [false, true]) {
    final modo = oscuro ? 'oscuro' : 'claro';
    testWidgets(
      'dado el aviso «Tu sesión se cerró por completo.» en modo $modo, cuando se mira con '
      'accesibilidad, entonces cumple toque, etiqueta y contraste',
      (tester) async {
        final semantica = tester.ensureSemantics();
        final m = await montar852(tester, tamano: const Size(390, 844), oscuro: oscuro);
        await cerrarSinSenal852(tester, m);
        m.remote.simularSinConexion = false;
        await _irseYVolver(tester);
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(find.text(_completo), findsOneWidget);
        await capturar852(tester, 'qa857_completo_$modo');

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );
  }
}
