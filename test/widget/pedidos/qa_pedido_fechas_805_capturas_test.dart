// Capturas PNG de cada estado de #805 con las fuentes reales, para mirarlas contra las piezas vecinas (37B·01,
// 37B·03, 37C·02 y 37C·06). Solo corren con `--dart-define=QA_CAPTURAS=true`; las dejan en
// `.dart_tool/qa_capturas/` (no se commitea).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_pedido_fechas_805_estados.dart';
import '../../helpers/qa_vista37_387_arnes.dart';

Future<void> _capturar(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/805_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

void main() {
  for (final MapEntry(key: nombre, value: montar) in estados805.entries) {
    for (final tamano in [telefonoChico805, telefonoGrande805]) {
      for (final escala in [1.0, 2.0]) {
        final archivo =
            '${nombre.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_'
            '${tamano.width.toInt()}x${tamano.height.toInt()}_${escala.toInt()}x';
        testWidgets('captura: $archivo', (tester) async {
          await cargarFuentes37(tester);
          await montar(tester, tamano, escala);
          await tester.pump(const Duration(milliseconds: 600));
          await _capturar(tester, archivo);
        }, skip: !conCapturas37);
      }
    }
  }
}
