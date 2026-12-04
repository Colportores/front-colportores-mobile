// QA de #842 (vista 37C, HU-STK-009): guías de accesibilidad (tamaño de toque de Android y de iOS, etiquetas y
// contraste) y overflow de cada estado de «Mis pedidos» y «Confirmar lo recibido» con el pedido Autorizado, a
// 360×640 y 412×915 con el texto al 100 % y al 200 %. Con Ahem: el contraste con las fuentes reales lo mide
// mal (ver nota del carril); los colores son los mismos.
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista37_387_arnes.dart' show telefonoChico37, telefonoGrande37;
import '../../helpers/qa_vista37_autorizado_842_estados.dart';

void main() {
  for (final MapEntry(key: nombre, value: montar) in estados842.entries) {
    for (final tamano in [telefonoChico37, telefonoGrande37]) {
      for (final escala in [1.0, 2.0]) {
        final etiqueta = '$nombre · ${tamano.width.toInt()}×${tamano.height.toInt()} · $escala×';
        testWidgets('guías y overflow: $etiqueta', (tester) async {
          final manejador = tester.ensureSemantics();
          await montar(tester, tamano, escala);
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull, reason: 'overflow o error al pintar');
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          manejador.dispose();
        });
      }
    }
  }
}
