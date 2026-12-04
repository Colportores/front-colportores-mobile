// QA de #823: guías de accesibilidad (tamaño de toque de Android y de iOS, etiquetas y contraste) y overflow de
// los estados nuevos del cableado de «Llegó tarde» (fila de «Mis pedidos» con «Falta llegar: N» y el aviso de
// cada rechazo), a 360×640 y 412×915 con el texto al 100 % y al 200 %. Con Ahem: el contraste con las fuentes
// reales lo mide mal (ver nota del carril); los colores son los mismos.
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_llegada_tardia_823_arnes.dart';
import '../../helpers/qa_llegada_tardia_823_estados.dart';

void main() {
  for (final MapEntry(key: nombre, value: estado) in estados823.entries) {
    for (final tamano in [telefonoChico823, telefonoGrande823]) {
      for (final escala in [1.0, 2.0]) {
        final etiqueta = '$nombre · ${tamano.width.toInt()}×${tamano.height.toInt()} · $escala×';
        testWidgets('guías y overflow: $etiqueta', (tester) async {
          final manejador = tester.ensureSemantics();
          await con823(
            tester,
            estado.pantalla,
            (m) async {
              await estado.preparar?.call(tester);
              await tester.pump(const Duration(milliseconds: 600));
              expect(tester.takeException(), isNull);
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
              await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
              await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            },
            tamano: tamano,
            escala: escala,
            sembrar: estado.sembrar,
          );
          manejador.dispose();
        });
      }
    }
  }
}
