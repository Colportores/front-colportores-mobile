// El inicio de sesión con el tema oscuro (#829): sale con el logo para fondo oscuro, sin desbordes a
// 320 dp ni con el texto al 200 %, y con el contraste y los objetivos táctiles de la versión clara.
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';

Future<void> _tamano(WidgetTester tester, Size tamano) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'dado el tema oscuro, cuando se abre el login, entonces sale oscuro con el logo para fondo oscuro',
    (tester) async {
      await _tamano(tester, const Size(390, 844));
      await montarAcceso(tester, home: const LoginPage(), tema: temaOscuro());
      await tester.pumpAndSettle();

      final tema = Theme.of(tester.element(find.byType(Scaffold).first));
      expect(tema.brightness, Brightness.dark);
      expect(tema.scaffoldBackgroundColor, const Color(0xFF0E1A2B));
      final logo = tester.widget<Image>(
        find.descendant(of: find.byType(LogoColportores), matching: find.byType(Image)),
      );
      expect((logo.image as AssetImage).assetName, AssetsDeMarca.logoOscuro);
      expect(find.byKey(const Key('login_email')), findsOneWidget);
      expect(find.byKey(const Key('login_enviar')), findsOneWidget);
    },
  );

  for (final (nombre, tamano, escala) in [
    ('390x844 al 100 %', const Size(390, 844), 1.0),
    ('320x640 al 200 %', const Size(320, 640), 2.0),
  ]) {
    testWidgets('dado el tema oscuro a $nombre, cuando se ve el login, entonces cumple las guías', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await _tamano(tester, tamano);
      await montarAcceso(tester, home: const LoginPage(), tema: temaOscuro(), escala: escala);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      if (escala == 1.0) await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantica.dispose();
    });
  }

  testWidgets(
    'dado el tema oscuro, cuando falla el correo, entonces el error se lee con contraste',
    (tester) async {
      final semantica = tester.ensureSemantics();
      await _tamano(tester, const Size(390, 844));
      await montarAcceso(tester, home: const LoginPage(), tema: temaOscuro());
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('login_email')), 'no-es-un-correo');
      await tester.ensureVisible(find.byKey(const Key('login_enviar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('login_enviar')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantica.dispose();
    },
  );
}
