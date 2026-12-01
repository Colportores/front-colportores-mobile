// QA de #805, privacidad: ni `toString()` ni lo que se imprime del pedido deja la hora de recepción, la fecha
// de despacho ni la causa del rechazo a la vista (`EquatableConfig.stringify` queda apagado).
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pedidos_falsos.dart';

void main() {
  test('toString de un pedido con fechas y rechazo no imprime sus datos', () {
    final p = pedidoDe(
      estado: EstadoDelPedido.noSePudoConfirmar,
      rechazoAlConfirmar: CausaDelRechazoAlConfirmar.horaNoValida,
      despachadoEn: DateTime.utc(2026, 11, 25, 10),
      recibidoEn: DateTime.utc(2026, 11, 28, 17, 40, 12),
    );
    final texto = '$p';
    expect(texto, isNot(contains('2026')));
    expect(texto, isNot(contains('horaNoValida')));
    expect(texto, isNot(contains('col-1')));
  });

  test('las dos fechas y el rechazo entran en la igualdad del pedido', () {
    final base = pedidoDe(
      estado: EstadoDelPedido.recibido,
      recibidoEn: DateTime.utc(2026, 11, 28, 17),
    );
    expect(
      base,
      isNot(pedidoDe(estado: EstadoDelPedido.recibido, recibidoEn: DateTime.utc(2026, 11, 28, 18))),
    );
    expect(
      base,
      isNot(
        pedidoDe(
          estado: EstadoDelPedido.recibido,
          recibidoEn: DateTime.utc(2026, 11, 28, 17),
          despachadoEn: DateTime.utc(2026, 11, 20),
        ),
      ),
    );
    expect(
      pedidoDe(
        estado: EstadoDelPedido.noSePudoConfirmar,
        rechazoAlConfirmar: CausaDelRechazoAlConfirmar.faltoContar,
      ),
      isNot(
        pedidoDe(
          estado: EstadoDelPedido.noSePudoConfirmar,
          rechazoAlConfirmar: CausaDelRechazoAlConfirmar.horaNoValida,
        ),
      ),
    );
  });
}
