// Guías de accesibilidad de Flutter (tamaño de toque de Android y de iOS, etiqueta y contraste) sobre
// cada estado de «Eliminar mi cuenta» (HU-AUTH-013, #791), en 360×640 y 412×915 a 1,0× y 2,0×. Van en un
// archivo aparte: las guías de contraste dan falsos negativos con las fuentes reales cargadas.
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';

void main() {
  setUpAll(() => usarFuentesReales408 = false);

  group('Guías de accesibilidad de cada estado', () {
    for (final estado in Estado791.values) {
      for (final tamano in [chico791, grande791]) {
        for (final escala in [1.0, 2.0]) {
          testWidgets('${estado.rotulo} · ${sufijo791(tamano, escala)}', (tester) async {
            final m = await llegarA791(tester, estado, tamano: tamano, escala: escala);
            // El botón se anima al encenderse: se mide ya quieto.
            await tester.pump(const Duration(milliseconds: 500));

            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await liberar791(tester, m);
          });
        }
      }
    }
  });
}
