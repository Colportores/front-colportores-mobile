// Guías de accesibilidad de Flutter sobre todos los estados de la vista 30 C (#422 y #587, PR #844): tamaño de
// toque, nombre de lo tocable y contraste, a 360×640 y 412×915 con el texto al 100 % y al 200 %. Con las cajas de
// Ahem la guía de contraste lee el color de verdad. Además, ningún estado desborda ni corta un texto.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_corregir_cobro_844_arnes.dart';
import '../../helpers/tema_de_prueba.dart';

void main() {
  usarFuentesReales408 = false;
  for (final tamano in const [chico844, grande844]) {
    for (final escala in const [1.0, 2.0]) {
      for (final estado in Estado844.values) {
        group('${estado.rotulo} · ${sufijo844(tamano, escala)}', () {
          Future<void> verificar(WidgetTester tester, AccessibilityGuideline guia) async {
            final h = tester.ensureSemantics();
            final l = await llegarA844(tester, estado, tamano, escala);
            await expectLater(tester, meetsGuideline(guia));
            expect(tester.takeException(), isNull);
            await liberar844(tester, l);
            h.dispose();
          }

          testWidgets(
            'tamaño de toque Android (48 dp)',
            (t) => verificar(t, androidTapTargetGuideline),
          );
          testWidgets('tamaño de toque iOS (44 pt)', (t) => verificar(t, iOSTapTargetGuideline));
          testWidgets(
            'todo lo tocable tiene nombre',
            (t) => verificar(t, labeledTapTargetGuideline),
          );
          testWidgets('contraste del texto', (t) => verificar(t, textContrastGuideline));
        });
      }
    }
  }

  // Tema oscuro (#837): las mismas guías, a 412×915 con el texto al 100 % y a 360×640 al 200 %.
  for (final (tamano, escala) in const [(grande844, 1.0), (chico844, 2.0)]) {
    for (final estado in Estado844.values) {
      group('OSCURO ${estado.rotulo} · ${sufijo844(tamano, escala)}', () {
        setUp(() => temaDeLasPruebas = temaOscuro);
        tearDown(() => temaDeLasPruebas = temaClaro);

        Future<void> verificar(WidgetTester tester, AccessibilityGuideline guia) async {
          final h = tester.ensureSemantics();
          final l = await llegarA844(tester, estado, tamano, escala);
          await expectLater(tester, meetsGuideline(guia));
          expect(tester.takeException(), isNull);
          await liberar844(tester, l);
          h.dispose();
        }

        testWidgets('contraste del texto', (t) => verificar(t, textContrastGuideline));
        testWidgets('todo lo tocable tiene nombre', (t) => verificar(t, labeledTapTargetGuideline));
      });
    }
  }
}
