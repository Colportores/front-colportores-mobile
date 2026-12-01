// Arnés de la QA de #789 (PR #800: «Abrir ajustes» en iOS y aviso del mapa que no se dibuja): tamaño y
// escala del teléfono, fuentes reales del proyecto, las cuatro guías de accesibilidad de Flutter,
// las palabras que se parten y las capturas.
//
// Las capturas solo se sacan con `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas/`
// (ignorado por git: nunca se commitean).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const conCapturas = bool.fromEnvironment('QA_CAPTURAS');

/// Los teléfonos de la matriz de la QA: el chico y el grande.
const tamanosQa = [Size(360, 640), Size(412, 915)];
const escalasQa = [1.0, 2.0];

/// Un nombre de test: «360×640 · 200 %».
String rotuloQa(Size tam, double escala) =>
    '${tam.width.toInt()}×${tam.height.toInt()} · ${(escala * 100).toInt()} %';

/// Fija el tamaño del teléfono (dp = px) y lo devuelve a su valor al terminar el test.
void fijarTamanoQa(WidgetTester tester, Size tam) {
  tester.view.physicalSize = tam;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

bool _fuentesCargadas = false;

/// Sin las fuentes del proyecto `flutter_test` pinta cajas (Ahem) y las medidas no son las reales.
Future<void> cargarFuentesQa(WidgetTester tester) async {
  if (_fuentesCargadas) return;
  await tester.runAsync(() async {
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
  });
  _fuentesCargadas = true;
}

/// Las guías de toque (Android e iOS) y de etiquetas. El contraste de texto no va acá: con las fuentes
/// reales (que las pruebas de geometría necesitan) la guía de Flutter da falsos negativos (trazos de
/// 1 px); los colores del aviso se miden por separado con [contrasteQa].
Future<void> guiasQa(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

/// Un `testWidgets` que carga antes las fuentes reales del proyecto (sin ellas `flutter_test` pinta
/// con Ahem y las medidas no son las del teléfono).
void pruebaQa(
  String descripcion,
  Future<void> Function(WidgetTester tester) cuerpo, {
  bool skip = false,
}) {
  testWidgets(descripcion, (tester) async {
    await cargarFuentesQa(tester);
    await cuerpo(tester);
  }, skip: skip);
}

/// La razón de contraste WCAG entre dos colores opacos.
double contrasteQa(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final claro = la > lb ? la : lb;
  final oscuro = la > lb ? lb : la;
  return (claro + 0.05) / (oscuro + 0.05);
}

/// Las palabras que no entran enteras en el ancho de su renglón (se parten a la mitad).
List<String> palabrasPartidasQa(WidgetTester tester) {
  final partidas = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    final raiz = p.text;
    if (raiz is! TextSpan) continue;
    final ancho = p.size.width;
    for (final palabra in raiz.toPlainText().split(RegExp(r'\s+'))) {
      if (palabra.isEmpty) continue;
      final medida = TextPainter(
        text: TextSpan(text: palabra, style: raiz.style),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
      )..layout();
      if (medida.width > ancho + 0.5) partidas.add('«$palabra» (${medida.width} > $ancho)');
    }
  }
  return partidas;
}

/// Guarda la pantalla como PNG en `.dart_tool/qa_capturas/` (solo con `QA_CAPTURAS=true`).
Future<void> capturarQa(WidgetTester tester, String nombre) async {
  if (!conCapturas) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    final limpio = nombre.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    File('${dir.path}/qa789_$limpio.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
