// Guías de accesibilidad de Flutter (tamaño de toque de Android y de iOS, etiqueta y contraste) sobre
// cada estado de la hoja «¿Cerrar sesión?» con la cuenta suspendida (#828), en 360×640, 412×915 y
// 320×568 a 1,0× y 2,0×. Van en un archivo aparte: las guías de contraste dan falsos negativos con
// las fuentes reales cargadas.
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_cerrar_sesion_828_arnes.dart';

void main() {
  setUpAll(() => usarFuentesReales408 = false);

  group('Guías de accesibilidad de cada estado', () {
    for (final estado in Estado828.values) {
      for (final (tamano, escala) in matriz828) {
        testWidgets('${estado.rotulo} · ${sufijo828(tamano, escala)}', (tester) async {
          final h = await llegarA828(tester, estado, tamano: tamano, escala: escala);
          await tester.pump(const Duration(milliseconds: 500));

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await liberar828(tester, h);
        });
      }
    }
  });
}
