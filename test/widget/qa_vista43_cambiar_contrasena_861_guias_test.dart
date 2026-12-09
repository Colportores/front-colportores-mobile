// Guías de accesibilidad de Flutter (toque de Android y de iOS, etiqueta y contraste de texto) sobre
// cada estado de la vista 43 (#861), en tema claro y oscuro, a 360×640 y 412×915 a 1,0× y 2,0×.
// Aparte del archivo principal: con las fuentes reales `textContrastGuideline` da falsos negativos.
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_vista43_861_arnes.dart';

void main() {
  for (final oscuro in [false, true]) {
    group('Guías · tema ${oscuro ? 'oscuro' : 'claro'}', () {
      for (final e in Estado43.values) {
        for (final (tam, esc) in matriz) {
          testWidgets('${e.rotulo} · ${sufijo(tam, esc)}', (tester) async {
            final semantica = tester.ensureSemantics();
            final m = await montar(tester, tam: tam, escala: esc, oscuro: oscuro);
            await e.llegar(tester, m);
            // El botón se anima al encenderse: se espera antes de medir el contraste.
            await tester.pump(const Duration(milliseconds: 500));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await liberar(tester, m);
            semantica.dispose();
          });
        }
      }
    });
  }
}
