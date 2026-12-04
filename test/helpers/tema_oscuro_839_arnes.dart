// Lo que comparten los tests del tema oscuro de catálogo, respaldo, auth y el resto (#839): cada
// pantalla se monta en claro (captura) y en oscuro (captura + ningún color claro fijo + contraste AA
// del texto con la guía de Flutter), con el mismo recorrido que ya usa su QA.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tema_oscuro_837_arnes.dart';

export 'tema_oscuro_837_arnes.dart' show coloresClarosEnPantalla, usarTemaOscuroEnElTest;

/// Los colores de la paleta clara que las pantallas de #839 dibujaban con un literal y que, además de
/// los de #837, no pueden aparecer en modo oscuro: el ámbar de pendientes y de los avisos y el blanco
/// cálido del aviso ámbar.
const coloresClarosFijos839 = <int, String>{
  0xFF8A6A22: 'ámbar de pendientes claro',
  0xFFA98330: 'ámbar de aviso claro',
  0xFFFFFDF6: 'blanco cálido del aviso ámbar',
  0xFF8A6A12: 'ámbar del aviso de Drive claro',
  0xFFFBE9E6: 'fondo de error claro de mapas',
  0xFF8A1C12: 'tinta de error clara de mapas',
};

/// Lo que hace falta para llegar a una pantalla y, después, soltarla (un registro que quedó esperando,
/// un cierre en vuelo). El `montar` devuelve esa limpieza o `null`.
typedef Montar839 = Future<Future<void> Function()?> Function(WidgetTester tester);

/// Una pantalla (o un estado de una pantalla) de las que cambió #839.
class Pantalla839 {
  const Pantalla839(this.nombre, this.montar, {this.salvo, this.contraste = true});

  final String nombre;
  final Montar839 montar;

  /// Lo que todavía no sale de los tokens del tema por ser de otra área (los chips de la agenda hasta
  /// #838): no se mira entre los colores claros fijos.
  final Finder? salvo;

  /// Si se mide el contraste con la guía de Flutter (con la letra real da falsos negativos).
  final bool contraste;
}

/// El teléfono en modo oscuro: lo lee la app entera (`MaterialApp.themeMode` sigue al sistema), a
/// diferencia de [usarTemaOscuroEnElTest], que cambia el tema que montan los arneses de una pantalla.
void telefonoEnModoOscuro(WidgetTester tester) {
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

/// Una captura PNG de lo que se ve en `.dart_tool/qa_capturas/` (gitignored, fuera del commit).
Future<void> capturar839(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/839_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

String _archivo(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

/// Registra, por cada pantalla, el test en claro (se ve como antes: sin error, con captura) y el test
/// en oscuro (usa los tokens del tema: sin colores claros fijos, con contraste AA).
void probarClaroYOscuro839(String area, List<Pantalla839> pantallas) {
  coloresClarosExtra = coloresClarosFijos839;
  for (final p in pantallas) {
    testWidgets(
      'dada la pantalla ${p.nombre}, cuando el teléfono está en modo claro, se ve como antes',
      (tester) async {
        final limpiar = await p.montar(tester);
        await capturar839(tester, '${area}_${_archivo(p.nombre)}_claro');
        expect(tester.takeException(), isNull);
        await limpiar?.call();
      },
    );

    testWidgets(
      'dada la pantalla ${p.nombre}, cuando el teléfono está en modo oscuro, usa los tokens del tema',
      (tester) async {
        usarTemaOscuroEnElTest();
        telefonoEnModoOscuro(tester);
        final semantica = tester.ensureSemantics();
        final limpiar = await p.montar(tester);
        await capturar839(tester, '${area}_${_archivo(p.nombre)}_oscuro');

        expect(tester.takeException(), isNull);
        expect(
          coloresClarosEnPantalla(tester, salvo: p.salvo),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        if (p.contraste && p.salvo == null) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        await limpiar?.call();
        semantica.dispose();
      },
    );
  }
}
