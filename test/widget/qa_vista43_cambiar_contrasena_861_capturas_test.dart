// Capturas de la QA de #861: cada artboard de la vista 43 en 360×640 y 412×915 (1,0×), 360×640 a
// 2,0× y tema oscuro. Solo corren con `--dart-define=QA_CAPTURAS=true` y van a
// `.dart_tool/qa_capturas/` (gitignored, nunca al commit). Letra real.
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_hojas_teclado_324_arnes.dart' show cargarTipografias;
import '../helpers/qa_vista43_861_arnes.dart';

void main() {
  setUpAll(cargarTipografias);

  final variantes = <(String, Size, double, bool)>[
    ('360', const Size(360, 640), 1.0, false),
    ('412', const Size(412, 915), 1.0, false),
    ('360x2', const Size(360, 640), 2.0, false),
    ('360osc', const Size(360, 640), 1.0, true),
  ];
  for (final (nombre, tam, esc, oscuro) in variantes) {
    for (final e in Estado43.values) {
      testWidgets('captura ${e.name} $nombre', (tester) async {
        final m = await montar(tester, tam: tam, escala: esc, oscuro: oscuro);
        await e.llegar(tester, m);
        await tester.pump(const Duration(milliseconds: 500));
        await foto43(tester, '${e.name}_$nombre');
        await liberar(tester, m);
      }, skip: !conCapturas43);
    }
  }
}
