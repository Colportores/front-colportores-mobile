// Lo que comparten los tests del tema oscuro de agenda, notificaciones, cuenta, pedidos y transferencias
// (#838): cada pantalla y cada estado se monta en claro (captura PNG) y en oscuro (captura + ningún color
// claro fijo dibujado + contraste AA del texto con la guía de Flutter).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tema_oscuro_837_arnes.dart';

export 'tema_oscuro_837_arnes.dart' show coloresClarosEnPantalla, usarTemaOscuroEnElTest;

/// El teléfono de referencia de la guía de contraste (a otro tamaño da falsos negativos con Ahem).
const telefono838 = Size(390, 844);

/// Una captura PNG de lo que se ve en `.dart_tool/qa_capturas/` (gitignored, fuera del commit).
Future<void> capturar838(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/838_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

String _archivo(String nombre) => nombre.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

/// Registra los dos tests de [pantalla]: en claro (se ve y se captura) y en oscuro (captura, ningún color
/// de la paleta clara dibujado y contraste AA). [montar] deja la pantalla a [telefono838] con el texto al
/// 100 %. [salvo] es lo que a propósito no cambia con el tema (el visor de la cámara, la cartografía).
void probarClaroYOscuro838(
  String pantalla,
  Future<void> Function(WidgetTester tester) montar, {
  Finder? salvo,
  bool contraste = true,
}) => probarConEntorno838(
  pantalla,
  (tester, comprobar) async {
    await montar(tester);
    await comprobar();
  },
  salvo: salvo,
  contraste: contraste,
);

/// Como [probarClaroYOscuro838], para las pantallas que se montan dentro de un entorno que se desarma al
/// terminar el cuerpo (una base real): [cuerpo] monta y llama a `comprobar` cuando la pantalla está lista.
void probarConEntorno838(
  String pantalla,
  Future<void> Function(WidgetTester tester, Future<void> Function() comprobar) cuerpo, {
  Finder? salvo,
  bool contraste = true,
}) {
  testWidgets(
    'dada la pantalla $pantalla, cuando el teléfono está en modo claro, entonces se ve como antes',
    (tester) async {
      await cuerpo(tester, () async {
        await tester.pump(const Duration(milliseconds: 600));
        await capturar838(tester, '${_archivo(pantalla)}_claro');
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets(
    'dada la pantalla $pantalla, cuando el teléfono está en modo oscuro, entonces usa los tokens del tema',
    (tester) async {
      usarTemaOscuroEnElTest();
      final semantica = tester.ensureSemantics();
      await cuerpo(tester, () async {
        // Las transiciones (un botón que se enciende, un aviso que entra) terminan antes de mirar.
        await tester.pump(const Duration(milliseconds: 600));
        await capturar838(tester, '${_archivo(pantalla)}_oscuro');

        expect(tester.takeException(), isNull);
        expect(
          coloresClarosEnPantalla(tester, salvo: salvo),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        if (contraste) await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
      semantica.dispose();
    },
  );
}
