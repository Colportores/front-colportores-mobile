// Capturas PNG de cada estado de #842 con las fuentes reales, para mirarlas contra el canvas 37C. Solo corren
// con `--dart-define=QA_CAPTURAS=true`; las dejan en `.dart_tool/qa_capturas/` (no se commitea).
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista37_387_arnes.dart'
    show cargarFuentes37, capturar37, conCapturas37, telefonoChico37, telefonoGrande37;
import '../../helpers/qa_vista37_autorizado_842_estados.dart';

void main() {
  var n = 0;
  for (final MapEntry(key: nombre, value: montar) in estados842.entries) {
    n++;
    for (final tamano in [telefonoChico37, telefonoGrande37]) {
      for (final escala in [1.0, 2.0]) {
        final archivo =
            '842_${n.toString().padLeft(2, '0')}_${tamano.width.toInt()}x${tamano.height.toInt()}_${escala.toInt()}x';
        testWidgets('captura: $nombre · $archivo', (tester) async {
          await cargarFuentes37(tester);
          await montar(tester, tamano, escala);
          await tester.pump(const Duration(milliseconds: 600));
          await capturar37(tester, archivo);
        }, skip: !conCapturas37);
      }
    }
  }
}
