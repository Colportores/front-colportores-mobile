// Lo que comparten los tests del tema oscuro de ventas, cobranzas y tickets (#837): buscar en el árbol
// de widgets los colores fijos de la paleta clara y sacar una captura PNG de lo que se ve.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tema_de_prueba.dart';

/// Los colores de la paleta clara que dibujaban las pantallas con un literal: ninguno puede aparecer
/// en una pantalla en modo oscuro (ahí sale del tema: blanco → tarjeta, navy → acento, etc.).
const coloresClarosFijos = <int, String>{
  0xFFFFFFFF: 'blanco',
  0xFFF2F6FB: 'selección clara',
  0xFFDDE8D3: 'fondo verde claro',
  0xFFE3E7EE: 'borde claro',
  0xFFFBEDEC: 'fondo rojo claro',
  0xFFFBF1DA: 'fondo ámbar claro',
  0xFFE6EEF8: 'fondo azul claro',
  0xFFEDEBE4: 'esqueleto claro',
  0xFFF3F1EA: 'relleno suave claro',
  0xFFCFD6E1: 'borde de chip claro',
  0xFF002856: 'navy',
  0xFF1F6E3A: 'verde oscuro',
  0xFFA8312A: 'rojo oscuro',
  0xFF6E5212: 'ámbar oscuro',
  0xFF13407A: 'azul oscuro',
  0xFF5B6B82: 'gris claro',
  0xFF6B7688: 'gris de cuota',
  0xFF2A3A52: 'tinta clara',
};

/// Monta con el tema oscuro mientras dura el test (los arneses leen [temaDeLasPruebas]).
void usarTemaOscuroEnElTest() {
  temaDeLasPruebas = temaOscuro;
  addTearDown(() => temaDeLasPruebas = temaClaro);
}

/// Más colores claros que un test quiere prohibir en modo oscuro (los que otro cambio sacó de las
/// pantallas; #839): se suman a [coloresClarosFijos] en el `main()` del test.
Map<int, String> coloresClarosExtra = const {};

void _mirar(String donde, Color? c, List<String> halladas) {
  if (c == null) return;
  final nombre = coloresClarosFijos[c.toARGB32()] ?? coloresClarosExtra[c.toARGB32()];
  if (nombre != null && c.a > 0.99) {
    halladas.add('$donde: $nombre (#${c.toARGB32().toRadixString(16)})');
  }
}

void _mirarBorde(String donde, BoxBorder? b, List<String> halladas) {
  if (b is Border) {
    for (final lado in [b.top, b.right, b.bottom, b.left]) {
      if (lado.style != BorderStyle.none) _mirar('$donde (borde)', lado.color, halladas);
    }
  }
}

/// Un ícono es un glifo de la fuente de íconos (área de uso privado de Unicode).
bool _esIcono(String texto) =>
    texto.isNotEmpty && texto.runes.every((r) => r >= 0xE000 && r <= 0xF8FF);

void _mirarTexto(InlineSpan span, List<String> halladas) {
  if (span is TextSpan) {
    // El ícono blanco es el color que el tema oscuro da a los íconos sin color propio: no es un
    // color claro fijo.
    final blancoDeIcono =
        _esIcono(span.toPlainText()) && span.style?.color?.toARGB32() == 0xFFFFFFFF;
    if (!blancoDeIcono) _mirar('texto «${span.toPlainText()}»', span.style?.color, halladas);
    for (final h in span.children ?? const <InlineSpan>[]) {
      _mirarTexto(h, halladas);
    }
  }
}

/// Los colores de la paleta clara que quedan dibujados en lo que se ve ahora: rellenos y bordes de
/// cajas, de `Material` y de botones, y el color de cada texto e ícono. Lo de [salvo] (y lo que cuelga
/// de ahí) no se mira: es lo que a propósito no cambia con el tema (el visor de la cámara).
List<String> coloresClarosEnPantalla(WidgetTester tester, {Finder? salvo}) {
  final afuera = <Element>{};
  if (salvo != null) {
    for (final e in salvo.evaluate()) {
      afuera.add(e);
      e.visitChildElements(function(afuera));
    }
  }
  final halladas = <String>[];
  for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
    if (afuera.contains(e)) continue;
    final w = e.widget;
    final antes = halladas.length;
    if (w is DecoratedBox) {
      final d = w.decoration;
      if (d is BoxDecoration) {
        _mirar('caja', d.color, halladas);
        _mirarBorde('caja', d.border, halladas);
      }
    } else if (w is ColoredBox) {
      _mirar('caja', w.color, halladas);
    } else if (w is Material) {
      _mirar('material', w.color, halladas);
      final forma = w.shape;
      if (forma is OutlinedBorder) _mirar('material (borde)', forma.side.color, halladas);
    } else if (w is RichText) {
      _mirarTexto(w.text, halladas);
    }
    if (halladas.length > antes) {
      halladas[halladas.length - 1] += ' EN ${e.debugGetCreatorChain(6)}';
    }
  }
  return halladas;
}

/// Un visitante que pone en [afuera] a todos los descendientes de un elemento.
ElementVisitor function(Set<Element> afuera) {
  late ElementVisitor visitar;
  visitar = (e) {
    afuera.add(e);
    e.visitChildElements(visitar);
  };
  return visitar;
}

/// Una captura PNG de lo que se ve en `.dart_tool/qa_capturas/` (gitignored, fuera del commit).
Future<void> capturar837(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/837_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
