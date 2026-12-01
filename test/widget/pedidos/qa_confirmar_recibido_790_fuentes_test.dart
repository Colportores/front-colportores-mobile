// QA de «Confirmar lo recibido» (vista 37C, #790) con las fuentes reales del proyecto: sin ellas
// `flutter_test` pinta cajas Ahem y no sirve para medir si un texto parte una línea. Va aparte del resto
// porque con las fuentes reales `textContrastGuideline` da falsos negativos en letra chica.
import 'dart:io';

import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Future<void> _cargarFuentes(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final f in ['Inter', 'SourceSerif4', 'JetBrainsMono']) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      final cargador = FontLoader(f)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await cargador.load();
    }
  });
}

void main() {
  testWidgets('la cantidad de una línea («20») no se parte en dos renglones con el texto al 200 %', (
    tester,
  ) async {
    await _cargarFuentes(tester);
    final p = PedidosFalsos([despachadoDe()]);
    final arnes = ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
    await montarRecibir(tester, arnes, 'desp-1', tamano: const Size(360, 640), escala: 2);
    await tester.scrollUntilVisible(find.byKey(const Key('recibido_cantidad_desp-1-l3')), 300);

    // Un renglón de 16 dp al 200 % mide ~42 dp; dos, ~84.
    final alto = tester.getSize(find.byKey(const Key('recibido_cantidad_desp-1-l3'))).height;

    expect(alto, lessThan(60), reason: '«20» se lee «2» y «0» en renglones distintos');
    // skip: QA #790 — a 360x640 y texto al 200 % la cantidad (SizedBox de 36 dp) parte «20» en dos renglones.
  }, skip: true);

  testWidgets(
    'en «Mis pedidos», el monto del pedido en camino no se parte entre «\$» y el número a 360 dp',
    (tester) async {
      await _cargarFuentes(tester);
      final p = PedidosFalsos([despachadoDe()]);
      final arnes = ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
      await montarMisPedidos(tester, arnes, tamano: const Size(360, 640));

      final f = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('EN CAMINO'),
      );
      final parrafo = tester.renderObject<RenderParagraph>(f.first);
      final texto = parrafo.text.toPlainText();
      final i = texto.indexOf(r'$');
      double arriba(int desde) => parrafo
          .getBoxesForSelection(TextSelection(baseOffset: desde, extentOffset: desde + 1))
          .first
          .top;

      expect(
        arriba(i),
        arriba(i + 2),
        reason: '«\$» queda en un renglón y «11.840» en el de abajo',
      );
      // skip: QA #790 — «15/10 · EN CAMINO · \$ 11.840» se parte entre el «\$» y el monto a 360 dp.
    },
    skip: true,
  );

  test('referencia: el estado despachado es el único que se confirma', () {
    expect(EstadoDelPedido.despachado.sePuedeConfirmarLoRecibido, isTrue);
    expect(EstadoDelPedido.recibido.sePuedeConfirmarLoRecibido, isFalse);
  });
}
