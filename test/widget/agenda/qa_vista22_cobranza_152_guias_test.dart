// QA de #152 (HU-VIS-006, vista 22 grupos B, C y D): las guías de accesibilidad y el desborde en cada
// artboard y en los estados que el canvas no dibuja (leyendo, falla la lectura, falla al vincular), a
// 360×640 y 412×915 con texto 1,0 y 2,0.
//
// Lo que el implementador no midió: `androidTapTargetGuideline`, `iOSTapTargetGuideline`,
// `labeledTapTargetGuideline` y `textContrastGuideline` (sus tests miran textos y flujos, no las guías) ni
// los dos tamaños chicos con la pantalla entera. Un `RenderFlex overflowed` hace fallar el test.
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista22_cobranza_152_arnes.dart';

Future<void> _guias(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  for (final MapEntry(key: nombre, value: preparar) in estados152.entries) {
    for (final tamano in tamanos152) {
      for (final escala in escalas152) {
        final cuando = '${tamano.width.toInt()}×${tamano.height.toInt()} · texto $escala';
        testWidgets('$nombre · $cuando: sin desborde y con las cuatro guías', (tester) async {
          final semantica = tester.ensureSemantics();
          await preparar(tester, tamano, escala);
          // Las animaciones de entrada (hoja, snack) terminan antes de medir.
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);
          await _guias(tester);
          semantica.dispose();
        });
      }
    }
  }
}
