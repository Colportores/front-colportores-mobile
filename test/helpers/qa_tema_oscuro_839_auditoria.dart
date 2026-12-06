// QA #839: una auditoría independiente de lo que SE DIBUJA (píxeles de una captura con las fuentes
// reales), sin mirar de qué token sale cada color. Dos señales por pantalla en modo oscuro:
//
//  1. Contraste: por cada texto o ícono visible, el color que declara contra el fondo que de verdad
//     se pintó detrás (el color más repetido de su caja en la captura): 4,5:1, o 3:1 para íconos y
//     texto grande (WCAG 1.4.3 y 1.4.11).
//  2. Bloques claros: zonas uniformes de 12×12 px casi blancas (tarjetas, fondos de aviso o bordes
//     anchos de la paleta clara) que no son un relleno de la paleta oscura.
//
// Son señales, no veredictos: las pantallas con un aviso que se anima o una capa traslúcida pueden dar
// falsos positivos y se confirman mirando la captura (`QA_CAPTURAS=true` las deja en
// `.dart_tool/qa_capturas/`, fuera del commit).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart' show BottomSheet, ButtonStyleButton, Dialog;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart' show ModalBarrier;
import 'package:flutter_test/flutter_test.dart';

const conCapturas839QA = bool.fromEnvironment('QA_CAPTURAS');

/// Carga Inter, Source Serif, JetBrains Mono y los íconos de Material (sin ellos todo son cajas).
Future<void> cargarFuentes839QA() async {
  for (final f in ['Inter', 'SourceSerif4', 'JetBrainsMono']) {
    final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
    final cargador = FontLoader(f)..addFont(Future.value(ByteData.view(bytes.buffer)));
    await cargador.load();
  }
  final raizFlutter =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  for (final ruta in [
    '$raizFlutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '${Directory(Platform.resolvedExecutable).parent.parent.path}/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final archivo = File(ruta);
    if (archivo.existsSync()) {
      final cargador = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(archivo.readAsBytesSync().buffer)));
      await cargador.load();
      return;
    }
  }
}

double _lineal(int v) {
  final c = v / 255;
  return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Luminancia relativa de un color `0xRRGGBB`.
double luminancia839(int rgb) =>
    0.2126 * _lineal((rgb >> 16) & 0xFF) +
    0.7152 * _lineal((rgb >> 8) & 0xFF) +
    0.0722 * _lineal(rgb & 0xFF);

/// La razón de contraste WCAG entre dos colores opacos.
double contraste839(int a, int b) {
  final la = luminancia839(a);
  final lb = luminancia839(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

int _rgbDe(Color c) => c.toARGB32() & 0xFFFFFF;

/// [fg] con opacidad [alfa] sobre [bg].
int _mezclar(int fg, double alfa, int bg) {
  int canal(int s) {
    final f = (fg >> s) & 0xFF;
    final b = (bg >> s) & 0xFF;
    return (f * alfa + b * (1 - alfa)).round().clamp(0, 255);
  }

  return (canal(16) << 16) | (canal(8) << 8) | canal(0);
}

/// Todos los colores de la paleta oscura: un relleno claro de uno de ellos es intencional.
Set<int> coloresDeLaPaletaOscura839() {
  const c = ColoresColportaje.oscura;
  final s = temaOscuro().colorScheme;
  return {
    for (final x in [
      c.gris,
      c.placeholder,
      c.borde,
      c.bordeInput,
      c.rellenoSuave,
      c.tarjeta,
      c.texto,
      c.tinta,
      c.navy,
      c.sobreNavy,
      c.azul,
      c.azulFondo,
      c.seleccion,
      c.exito,
      c.exitoFondo,
      c.sobreExito,
      c.error,
      c.errorFondo,
      c.sobreError,
      c.ambar,
      c.ambarFondo,
      c.ambarMarca,
      c.sobreAmbarMarca,
      c.esqueleto,
      c.ambarFuerte,
      c.sobreAmbarFuerte,
      c.ambarBorde,
      c.sobreAmbarAviso,
      s.primary,
      s.onPrimary,
      s.secondary,
      s.onSecondary,
      s.surface,
      s.onSurface,
      s.error,
      s.onError,
      s.outline,
      s.onSurfaceVariant,
      s.surfaceContainerHighest,
      s.primaryContainer,
      s.secondaryContainer,
      s.tertiary,
      s.inverseSurface,
      s.onInverseSurface,
    ])
      _rgbDe(x),
  };
}

/// Una captura de la pantalla entera con sus píxeles.
final class Captura839 {
  Captura839(this.w, this.h, this.px);

  final int w;
  final int h;
  final Uint8List px;

  int rgb(int x, int y) {
    final i = (y * w + x) * 4;
    return (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
  }
}

/// Lo que se vio mal en una pantalla.
final class Auditoria839 {
  final contrastes = <String>[];
  final bloquesClaros = <String>[];

  bool get limpia => contrastes.isEmpty && bloquesClaros.isEmpty;

  @override
  String toString() =>
      'contraste:\n  ${contrastes.join('\n  ')}\nbloques claros:\n  ${bloquesClaros.join('\n  ')}';
}

Future<Captura839> tomarCaptura839(WidgetTester tester, {String? guardarComo}) async {
  late Captura839 captura;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final crudo = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    captura = Captura839(img.width, img.height, crudo.buffer.asUint8List());
    if (guardarComo != null && conCapturas839QA) {
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
      File('${dir.path}/qa839_$guardarComo.png').writeAsBytesSync(png.buffer.asUint8List());
    }
  });
  return captura;
}

void _recorrerTexto(
  InlineSpan span,
  TextStyle? heredado,
  void Function(String texto, TextStyle estilo) alHoja,
) {
  if (span is! TextSpan) return;
  final estilo = heredado == null ? span.style : heredado.merge(span.style);
  final texto = span.text;
  if (texto != null && texto.trim().isNotEmpty && estilo != null) alHoja(texto, estilo);
  for (final h in span.children ?? const <InlineSpan>[]) {
    _recorrerTexto(h, estilo, alHoja);
  }
}

/// Mira la captura [c] de lo que hay en pantalla ahora.
Auditoria839 auditar839(WidgetTester tester, Captura839 c, {bool contraste = true}) {
  final res = Auditoria839();
  final vista = tester.binding.renderViews.first;

  // Un control deshabilitado está exento de contraste (WCAG 1.4.3): no se mide lo que cae adentro.
  final apagados = <Rect>[
    for (final e in find.byWidgetPredicate((w) => w is ButtonStyleButton && !w.enabled).evaluate())
      MatrixUtils.transformRect(
        (e.renderObject! as RenderBox).getTransformTo(null),
        Offset.zero & (e.renderObject! as RenderBox).size,
      ),
  ];

  // Con una hoja o un diálogo abiertos, lo de abajo queda tapado por la cortina (WCAG no pide medir
  // lo inactivo): solo se mide lo que está dentro de la hoja o del diálogo.
  final conCortina = find
      .byWidgetPredicate((w) => w is ModalBarrier && w.color != null && w.color!.a > 0)
      .evaluate()
      .isNotEmpty;
  final hojasRender = <RenderBox>[
    if (conCortina)
      for (final e in find.byWidgetPredicate((w) => w is BottomSheet || w is Dialog).evaluate())
        e.renderObject! as RenderBox,
  ];
  final hojas = <Rect>[
    for (final r in hojasRender)
      MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.size),
  ];

  // 1. Contraste de cada texto e ícono contra el fondo realmente pintado.
  void visitar(RenderObject o) {
    // Lo que no se pinta (la ruta de abajo del Navigator, un Offstage) no se mide.
    if (o is RenderOffstage && o.offstage) return;
    if (o is RenderOpacity && o.opacity == 0) return;
    if (o is RenderIndexedStack) {
      // Las pestañas que no se ven siguen en el árbol: solo se recorre la activa.
      final activa = o.index;
      var i = 0;
      o.visitChildren((hijo) {
        if (i++ == activa) visitar(hijo);
      });
      return;
    }
    if (o is RenderParagraph) {
      final cajaGlobal = MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size);
      final caja = cajaGlobal.intersect(Offset.zero & vista.size);
      if (caja.width >= 4 &&
          caja.height >= 4 &&
          !apagados.any((r) => r.contains(caja.center)) &&
          (!conCortina || hojas.isEmpty || hojas.any((r) => r.contains(caja.center)))) {
        _contrasteDe(o, caja, c, res);
      }
    }
    o.visitChildren(visitar);
  }

  // Con una hoja abierta solo se recorre el subárbol de la hoja: el texto de la pantalla de abajo
  // queda en el árbol y su caja puede caer dentro de la hoja sin verse (falso positivo de la 1.ª pasada).
  if (contraste) {
    if (hojasRender.isNotEmpty) {
      hojasRender.forEach(visitar);
    } else {
      visitar(vista);
    }
  }

  // 2. Bloques claros uniformes de 12×12 que no son un relleno de la paleta oscura.
  final conocidos = coloresDeLaPaletaOscura839();
  const paso = 12;
  final porColor = <int, List<(int, int)>>{};
  for (var y = 0; y + paso <= c.h; y += paso) {
    for (var x = 0; x + paso <= c.w; x += paso) {
      final base = c.rgb(x, y);
      if (luminancia839(base) < 0.35 ||
          conocidos.any((k) => _distancia(k, base) <= 12) ||
          apagados.any((r) => r.contains(Offset(x + paso / 2, y + paso / 2)))) {
        continue;
      }
      var uniforme = true;
      for (var j = 0; j < paso && uniforme; j += 3) {
        for (var i = 0; i < paso; i += 3) {
          if (c.rgb(x + i, y + j) != base) {
            uniforme = false;
            break;
          }
        }
      }
      if (uniforme) porColor.putIfAbsent(base, () => []).add((x, y));
    }
  }
  for (final e in porColor.entries) {
    final xs = e.value.map((p) => p.$1);
    final ys = e.value.map((p) => p.$2);
    res.bloquesClaros.add(
      '#${e.key.toRadixString(16).padLeft(6, '0')} · ${e.value.length} bloques · '
      'x ${xs.reduce(math.min)}–${xs.reduce(math.max) + paso}, '
      'y ${ys.reduce(math.min)}–${ys.reduce(math.max) + paso}',
    );
  }
  return res;
}

void _contrasteDe(RenderParagraph p, Rect caja, Captura839 c, Auditoria839 res) {
  final x0 = caja.left.floor().clamp(0, c.w - 1);
  final x1 = caja.right.ceil().clamp(1, c.w);
  final y0 = caja.top.floor().clamp(0, c.h - 1);
  final y1 = caja.bottom.ceil().clamp(1, c.h);

  _recorrerTexto(p.text, null, (texto, estilo) {
    final color = estilo.color;
    if (color == null || color.a == 0) return;
    // El fondo: el color más repetido de la caja que no se parezca al del propio texto (un ícono lleno
    // ocupa casi toda su caja y el texto es una minoría de los píxeles).
    final propio = _rgbDe(color);
    final cuentas = <int, int>{};
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final px = c.rgb(x, y);
        if (_distancia(px, propio) <= 60) continue;
        cuentas.update(px, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    if (cuentas.isEmpty) return;
    final fondo = cuentas.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

    final frente = _mezclar(propio, color.a, fondo);
    // Si en su caja no hay ni un píxel del color con que se pintaría, no se ve (lo tapa otra pantalla,
    // una hoja o un fondo opaco: las rutas de abajo del Navigator siguen en el árbol): no se mide.
    var pintado = false;
    for (var y = y0; y < y1 && !pintado; y++) {
      for (var x = x0; x < x1; x++) {
        if (_distancia(c.rgb(x, y), frente) <= 90) {
          pintado = true;
          break;
        }
      }
    }
    if (!pintado) return;
    final esIcono = estilo.fontFamily == 'MaterialIcons';
    final tamano = estilo.fontSize ?? 14;
    final grande = tamano >= 24 || (tamano >= 18.66 && (estilo.fontWeight?.value ?? 400) >= 700);
    final minimo = (esIcono || grande) ? 3.0 : 4.5;
    final r = contraste839(frente, fondo);
    if (r < minimo) {
      res.contrastes.add(
        '«${texto.replaceAll('\n', ' ').trim()}»${esIcono ? ' (ícono)' : ''} en '
        '(${caja.left.round()},${caja.top.round()} ${caja.width.round()}×${caja.height.round()}): '
        '${r.toStringAsFixed(2)}:1 < $minimo (texto #${frente.toRadixString(16).padLeft(6, '0')} '
        'sobre fondo #${fondo.toRadixString(16).padLeft(6, '0')})',
      );
    }
  });
}

int _distancia(int a, int b) =>
    (((a >> 16) & 0xFF) - ((b >> 16) & 0xFF)).abs() +
    (((a >> 8) & 0xFF) - ((b >> 8) & 0xFF)).abs() +
    ((a & 0xFF) - (b & 0xFF)).abs();
