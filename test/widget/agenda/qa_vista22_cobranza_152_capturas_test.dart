// QA de #152 (HU-VIS-006, vista 22 grupos B, C y D): capturas de cada artboard, con las fuentes reales, a 360×640 y 412×915 con texto 1,0 y 2,0.
// No corren solas: `--dart-define=QA_CAPTURAS=true` las deja en `.dart_tool/qa_capturas/152_*.png`
// (fuera de git). La app no tiene tema oscuro: el tema claro es el único.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista22_cobranza_152_arnes.dart';

const _sacarCapturas = bool.fromEnvironment('QA_CAPTURAS');

Future<void> _cargarFuentes() async {
  for (final f in ['Inter', 'SourceSerif4', 'JetBrainsMono']) {
    final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
    final cargador = FontLoader(f)..addFont(Future.value(ByteData.view(bytes.buffer)));
    await cargador.load();
  }
  final raiz = Platform.environment['FLUTTER_ROOT'];
  final iconos = File('$raiz/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (raiz != null && iconos.existsSync()) {
    final bytes = iconos.readAsBytesSync();
    final cargador = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await cargador.load();
  }
}

Future<void> _capturar(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final capa = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & tester.view.physicalSize, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/152_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

String _archivo(String s) => s
    .replaceAll(RegExp(r'[·…:«»]'), '')
    .replaceAll(RegExp(r'\s+'), '_')
    .replaceAll('×', 'x')
    .toLowerCase();

void main() {
  setUpAll(() async {
    if (_sacarCapturas) await _cargarFuentes();
  });

  group('capturas', skip: !_sacarCapturas, () {
    for (final MapEntry(key: nombre, value: preparar) in estados152.entries) {
      for (final tamano in tamanos152) {
        for (final escala in escalas152) {
          final cuando = '${tamano.width.toInt()}x${tamano.height.toInt()}_x$escala';
          testWidgets('$nombre · $cuando', (tester) async {
            await preparar(tester, tamano, escala);
            await tester.pump(const Duration(milliseconds: 600));
            expect(tester.takeException(), isNull);
            await _capturar(tester, '${_archivo(nombre)}_$cuando');
          });
        }
      }
    }
  });
}
