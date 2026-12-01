// Capturas PNG de cada estado de «Confirmar lo recibido» (vista 37C, #796) con las fuentes reales, para
// mirarlas contra el canvas. Solo corren con `--dart-define=QA_CAPTURAS=true`; las dejan en
// `.dart_tool/qa_capturas/` (no se commitea).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';
import '../../helpers/qa_vista37_387_arnes.dart' show cargarFuentes37, conCapturas37;

const _cta = Key('pedidos_boton_principal');

Future<void> _tocar2(WidgetTester tester, Finder f) => tocar(tester, f, cuadros: 8);

Future<void> _capturar(WidgetTester tester, String nombre) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/796_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

ArnesDePedidos _arnes() {
  final p = PedidosFalsos([despachadoDe()]);
  return ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
}

final _estados = <String, Future<void> Function(WidgetTester, Size, double)>{
  '03_todo': (t, s, e) => montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e),
  '04_menos': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await tocar(t, find.byKey(const Key('recibido_menos_desp-1-l2')), cuadros: 1);
  },
  '05_hoja': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await tocar(t, find.byKey(const Key('recibido_menos_desp-1-l2')), cuadros: 1);
    await _tocar2(t, find.byKey(_cta).last);
  },
  '06_recibido': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await tocar(t, find.byKey(const Key('recibido_menos_desp-1-l2')), cuadros: 1);
    await _tocar2(t, find.byKey(_cta).last);
    await _tocar2(t, find.byKey(const Key('recibido_hoja_confirmar')));
    await t.pumpAndSettle();
  },
  '07_sin_conexion': (t, s, e) => montarRecibir(
    t,
    _arnes(),
    'desp-1',
    tamano: s,
    escala: e,
    conexion: TipoConexion.sinConexion,
  ),
  '08_error': (t, s, e) async {
    final a = _arnes();
    a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
    await montarRecibir(t, a, 'desp-1', tamano: s, escala: e);
    await _tocar2(t, find.byKey(_cta).last);
    await _tocar2(t, find.byKey(const Key('recibido_hoja_confirmar')));
    await t.pumpAndSettle();
  },
};

void main() {
  for (final MapEntry(key: nombre, value: montar) in _estados.entries) {
    for (final tamano in const [Size(360, 640), Size(412, 915)]) {
      for (final escala in const [1.0, 2.0]) {
        final archivo =
            '${nombre}_${tamano.width.toInt()}x${tamano.height.toInt()}_${escala.toInt()}x';
        testWidgets('captura: $archivo', (tester) async {
          await cargarFuentes37(tester);
          await montar(tester, tamano, escala);
          await _capturar(tester, archivo);
        }, skip: !conCapturas37);
      }
    }
  }
}
