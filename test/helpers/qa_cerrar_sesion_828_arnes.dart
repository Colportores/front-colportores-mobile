// Arnés del QA de «Cerrar sesión» con la cuenta suspendida y fotos sin subir (HU-AUTH-006 /
// HU-AUTH-013, #828): la hoja «¿Cerrar sesión?» sola, abierta desde un botón, en cada estado que
// importa a este cambio, en cualquier tamaño y escala de texto. Las capturas solo se sacan con
// `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas` (fuera de git).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/configuracion/presentation/widgets/hoja_cerrar_sesion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_vista23_408_arnes.dart' show cargarFuentes408, conCapturas408;

export 'qa_vista23_408_arnes.dart' show conCapturas408, usarFuentesReales408;

const chico828 = Size(360, 640);
const grande828 = Size(412, 915);
const minimo828 = Size(320, 568);

/// (tamaño, escala de texto) de la matriz.
const matriz828 = <(Size, double)>[
  (chico828, 1),
  (chico828, 2),
  (grande828, 1),
  (grande828, 2),
  (minimo828, 2),
];

String sufijo828(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()}_x$e';

Finder k828(String clave) => find.byKey(Key(clave));

/// Lo que se le pasa a la hoja y lo que ella le devuelve a quien la abrió.
final class Hoja828 {
  Hoja828({
    this.pendientes = 0,
    this.fotos = 0,
    this.suspendida = true,
    this.contarTodo,
    this.cerrarResultados = const [true],
    this.demoraCerrar,
  });

  final int? pendientes;
  final int fotos;
  final bool suspendida;
  final Future<ConteoSinSubir> Function()? contarTodo;

  /// Lo que devuelve `cerrar` en cada llamada, en orden (el último se repite).
  final List<bool> cerrarResultados;
  Completer<void>? demoraCerrar;

  int llamadasCerrar = 0;
  int llamadasContar = 0;
  bool hojaCerrada = false;
}

/// Monta la hoja sola con el tema de la app y la abre.
Future<void> abrir828(
  WidgetTester tester,
  Hoja828 h, {
  Size tamano = chico828,
  double escala = 1,
}) async {
  await cargarFuentes408(tester);
  tester.view
    ..physicalSize = tamano
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaClaro(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('abrir_hoja'),
              onPressed: () => unawaited(
                mostrarHojaCerrarSesion(
                  context,
                  pendientes: h.pendientes,
                  fotosSinSubir: h.fotos,
                  cuentaSuspendida: h.suspendida,
                  contarTodo: h.contarTodo == null
                      ? null
                      : () {
                          h.llamadasContar++;
                          return h.contarTodo!();
                        },
                  cerrar: () async {
                    final i = h.llamadasCerrar++;
                    await h.demoraCerrar?.future;
                    return h.cerrarResultados[i < h.cerrarResultados.length
                        ? i
                        : h.cerrarResultados.length - 1];
                  },
                ).then((_) => h.hojaCerrada = true),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(k828('abrir_hoja'));
  await tester.pumpAndSettle();
}

/// Un cuadro corto: con un indicador girando `pumpAndSettle` no termina nunca.
Future<void> cuadro828(WidgetTester tester) => tester.pump(const Duration(milliseconds: 200));

/// Nada se desborda ni se corta con puntos suspensivos o renglones de más.
void sinFallos828(WidgetTester tester) {
  final e = tester.takeException();
  expect(e == null ? null : (e is FlutterError ? e.toStringDeep() : '$e'), isNull);
  for (final w in find.byType(RichText).evaluate()) {
    final p = w.renderObject! as RenderParagraph;
    expect(p.didExceedMaxLines, isFalse, reason: 'texto cortado: ${p.text.toPlainText()}');
  }
}

/// Una palabra partida a la mitad por falta de ancho.
void sinPalabrasPartidas828(WidgetTester tester) {
  for (final w in find.byType(RichText).evaluate()) {
    final p = w.renderObject! as RenderParagraph;
    if (!p.hasSize || p.size.width <= 0) continue;
    for (final palabra in p.text.toPlainText().split(RegExp(r'[\s\-·]+'))) {
      if (palabra.length < 4) continue;
      final medida = TextPainter(
        text: TextSpan(text: palabra, style: p.text.style),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
      )..layout();
      expect(
        medida.width <= p.size.width + 0.5,
        isTrue,
        reason: 'la palabra «$palabra» no entra en ${p.text.toPlainText()}',
      );
    }
  }
}

Future<void> capturar828(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/828_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

/// Los estados de la hoja que este cambio toca (y la referencia con la cuenta activa).
enum Estado828 {
  susp1Foto('susp_1foto'),
  susp3Fotos('susp_3fotos'),
  susp4500Fotos('susp_4500fotos'),
  susp3FotosYOps('susp_3fotos_2ops'),
  susp1FotoY1Op('susp_1foto_1op'),
  suspSoloOps('susp_solo_2ops'),
  suspSinNada('susp_sin_nada'),
  suspCerrando('susp_cerrando'),
  suspErrorCierre('susp_error_cierre'),
  activa3Fotos('activa_3fotos');

  const Estado828(this.rotulo);
  final String rotulo;
}

Hoja828 preparar828(Estado828 e) => switch (e) {
  Estado828.susp1Foto => Hoja828(fotos: 1),
  Estado828.susp3Fotos => Hoja828(fotos: 3),
  Estado828.susp4500Fotos => Hoja828(fotos: 4500),
  Estado828.susp3FotosYOps => Hoja828(pendientes: 2, fotos: 3),
  Estado828.susp1FotoY1Op => Hoja828(pendientes: 1, fotos: 1),
  Estado828.suspSoloOps => Hoja828(pendientes: 2),
  Estado828.suspSinNada => Hoja828(),
  Estado828.suspCerrando => Hoja828(fotos: 3)..demoraCerrar = Completer<void>(),
  Estado828.suspErrorCierre => Hoja828(fotos: 3, cerrarResultados: const [false]),
  Estado828.activa3Fotos => Hoja828(fotos: 3, suspendida: false),
};

/// Lleva la hoja al estado [e].
Future<Hoja828> llegarA828(
  WidgetTester tester,
  Estado828 e, {
  Size tamano = chico828,
  double escala = 1,
}) async {
  final h = preparar828(e);
  await abrir828(tester, h, tamano: tamano, escala: escala);
  switch (e) {
    case Estado828.suspCerrando:
      await tester.tap(k828('configuracion_dialogo_confirmar'));
      await cuadro828(tester);
    case Estado828.suspErrorCierre:
      await tester.tap(k828('configuracion_dialogo_confirmar'));
      await tester.pumpAndSettle();
    default:
      break;
  }
  return h;
}

Future<void> liberar828(WidgetTester tester, Hoja828 h) async {
  final c = h.demoraCerrar;
  if (c != null && !c.isCompleted) c.complete();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}
