// Capturas PNG de los estados nuevos de #823 con las fuentes reales, para mirarlas contra las piezas vecinas
// (37B·01, 37C·01, 37C·06 y el aviso de 37C·08). Solo corren con `--dart-define=QA_CAPTURAS=true`; las dejan en
// `.dart_tool/qa_capturas/` (no se commitea).
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_llegada_tardia_823_arnes.dart';
import '../../helpers/qa_llegada_tardia_823_estados.dart';
import '../../helpers/qa_vista37_387_arnes.dart';

void main() {
  for (final MapEntry(key: nombre, value: estado) in estados823.entries) {
    for (final tamano in [telefonoChico823, telefonoGrande823]) {
      for (final escala in [1.0, 2.0]) {
        final archivo =
            '823_${nombre.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_'
            '${tamano.width.toInt()}x${tamano.height.toInt()}_${escala.toInt()}x';
        testWidgets('captura: $archivo', (tester) async {
          await cargarFuentes37(tester);
          await con823(
            tester,
            estado.pantalla,
            (m) async {
              await estado.preparar?.call(tester);
              await tester.pump(const Duration(milliseconds: 600));
              await capturar37(tester, archivo);
            },
            tamano: tamano,
            escala: escala,
            sembrar: estado.sembrar,
          );
        }, skip: !conCapturas37);
      }
    }
  }
}
