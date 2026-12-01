// QA de #152 (HU-VIS-006, vista 22 grupos B, C y D): las guías de accesibilidad y el desborde en cada
// artboard y en los estados que el canvas no dibuja (leyendo, falla la lectura, falla al vincular), a
// 360×640 y 412×915 con texto 1,0 y 2,0.
//
// Lo que el implementador no midió: `androidTapTargetGuideline`, `iOSTapTargetGuideline`,
// `labeledTapTargetGuideline` y `textContrastGuideline` (sus tests miran textos y flujos, no las guías) ni
// los dos tamaños chicos con la pantalla entera. Un `RenderFlex overflowed` hace fallar el test.
import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista22_cobranza_152_arnes.dart';

Future<void> _guias(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

/// `--dart-define=QA_HALLAZGOS=true` corre los tests que documentan un hallazgo (hoy fallan).
const _hallazgos = bool.fromEnvironment('QA_HALLAZGOS');

/// Los artboards de la hoja de la alternativa (22D·01) con «\$ Cobrar»: a 360×640 y texto 2,0 la fila
/// (`FilaVisitaAgendada`) desborda 1 px y el texto queda en una columna de un carácter de ancho.
bool _conHallazgo(String nombre, Size tamano, double escala) =>
    nombre.startsWith('22D·01') && tamano.width == 360 && escala == 2.0;

void main() {
  for (final MapEntry(key: nombre, value: preparar) in estados152.entries) {
    for (final tamano in tamanos152) {
      for (final escala in escalas152) {
        final cuando = '${tamano.width.toInt()}×${tamano.height.toInt()} · texto $escala';
        // skip: QA #152: la fila de «$ Cobrar» (22D·01) desborda a 360×640 con texto 2,0 (visitas_agendadas_de_la_casa.dart).
        final skip = _conHallazgo(nombre, tamano, escala) && !_hallazgos;
        testWidgets('$nombre · $cuando: sin desborde y con las cuatro guías', skip: skip, (
          tester,
        ) async {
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
