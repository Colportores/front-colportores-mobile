// QA de «Validado por» y «Retiró» (38B·03, #728): contraste (`textContrastGuideline`) del detalle con el
// nombre en los dos teléfonos. Va aparte y sin fuentes reales: con ellas la guía da falsos negativos.
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista38_validado_por_728_arnes.dart';

void main() {
  usarFuentesReales443 = false;

  for (final estado in Validado728.values) {
    for (final tamano in tamanos388) {
      final nombre = '${estado.name}_${sufijo388(tamano, 1)}';
      testWidgets('contraste: $nombre', (tester) async {
        final semantica = tester.ensureSemantics();
        await llegarA728(tester, estado, tamano: tamano);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      });
    }
  }
}
