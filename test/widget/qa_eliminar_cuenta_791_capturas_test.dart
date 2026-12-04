// Capturas de cada estado de «Eliminar mi cuenta» (HU-AUTH-013, #791) para la revisión visual. Solo se
// sacan con `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas` (fuera de git).
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';

void main() {
  group('Capturas', () {
    for (final estado in Estado791.values) {
      for (final (tamano, escala) in [(chico791, 1.0), (chico791, 2.0), (grande791, 1.0)]) {
        testWidgets('${estado.name} · ${sufijo791(tamano, escala)}', (tester) async {
          final m = await llegarA791(tester, estado, tamano: tamano, escala: escala);
          await capturar791(tester, '${estado.name}_${sufijo791(tamano, escala)}');
          await liberar791(tester, m);
        });
      }
    }
  }, skip: !conCapturas408);
}
