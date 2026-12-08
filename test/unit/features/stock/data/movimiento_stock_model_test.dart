// El DTO del ajuste de stock (HU-STK-004, #549): lo que sube es exactamente lo que el servidor deja insertar
// (backend-supabase 0148, `grant insert (id, producto_id, tipo, cantidad, motivo, created_at, deleted_at)`).
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/features/stock/data/models/movimiento_stock_model.dart';
import 'package:colportores_mobile/features/stock/domain/entities/ajuste_de_stock.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 12, 3, 17, 40);

AjusteDeStock _ajuste(SentidoDeAjuste sentido, MotivoDeAjuste motivo) => AjusteDeStock(
  id: 'a-1',
  colportorId: 'juan',
  productoId: 'p-1',
  sentido: sentido,
  cantidad: 7,
  motivo: motivo,
  auditoria: Auditoria(createdAt: _t0, updatedAt: _t0, createdBy: 'juan'),
);

void main() {
  test(
    'dado un ajuste, cuando se arma el JSON, lleva los nombres de columna del cloud y la auditoría',
    () {
      final json = MovimientoStockModel.ajusteAJson(
        _ajuste(SentidoDeAjuste.entran, MotivoDeAjuste.stockInicial),
      );

      expect(json, {
        'id': 'a-1',
        'producto_id': 'p-1',
        'tipo': 'AJUSTE_ENTRADA',
        'cantidad': 7,
        'motivo': 'STOCK_INICIAL',
        'created_at': '2026-12-03T17:40:00.000Z',
        'updated_at': '2026-12-03T17:40:00.000Z',
        'created_by': 'juan',
        'deleted_at': null,
        'sync_version': 0,
      });
    },
  );

  test(
    'dado cada sentido y cada motivo, cuando se arma, el tipo y el código son los de la lista',
    () {
      for (final sentido in SentidoDeAjuste.values) {
        for (final motivo in MotivoDeAjuste.values) {
          final json = MovimientoStockModel.ajusteAJson(_ajuste(sentido, motivo));
          expect(
            json['tipo'],
            sentido == SentidoDeAjuste.entran ? 'AJUSTE_ENTRADA' : 'AJUSTE_SALIDA',
          );
          expect(json['motivo'], motivo.codigo);
          expect(
            json['cantidad'],
            7,
            reason: 'la cantidad es siempre positiva: el tipo dice el sentido',
          );
        }
      }
    },
  );

  test('dado un ajuste, cuando se arma, no lleva nada que decida el servidor ni texto libre', () {
    final claves = MovimientoStockModel.ajusteAJson(
      _ajuste(SentidoDeAjuste.salen, MotivoDeAjuste.conteo),
    ).keys;

    for (final prohibida in [
      'usuario_id',
      'fecha',
      'pedido_id',
      'transferencia_id',
      'entrega_id',
      'devolucion_id',
      'visita_misionero_id',
    ]) {
      expect(claves, isNot(contains(prohibida)));
    }
  });

  test('dado un ajuste con signo, cuando se lo pide, suma o resta', () {
    expect(_ajuste(SentidoDeAjuste.entran, MotivoDeAjuste.conteo).conSigno, 7);
    expect(_ajuste(SentidoDeAjuste.salen, MotivoDeAjuste.conteo).conSigno, -7);
    const entran = AjusteDeHoy(sentido: SentidoDeAjuste.entran, cantidad: 4, motivo: null);
    const salen = AjusteDeHoy(sentido: SentidoDeAjuste.salen, cantidad: 4, motivo: null);
    expect((entran.conSigno, salen.conSigno), (4, -4));
  });
}
