import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../entities/pedido.dart';

/// Lo que la colportora contó de la caja de un pedido despachado (vista 37C, HU-STK-009).
final class RecepcionDelPedido extends Equatable {
  RecepcionDelPedido({
    required this.pedidoId,
    required this.colportorId,
    required Map<String, int> recibidoPorLinea,
  }) : recibidoPorLinea = Map.unmodifiable(recibidoPorLinea);

  final String pedidoId;
  final String colportorId;

  /// `id de la línea → unidades que llegaron`, una por cada línea del pedido.
  final Map<String, int> recibidoPorLinea;

  /// Cuántas unidades se suman al stock.
  int get unidades => recibidoPorLinea.values.fold(0, (a, b) => a + b);

  @override
  List<Object?> get props => [pedidoId, colportorId, recibidoPorLinea];
}

/// Confirmar lo recibido de un pedido despachado: el pedido pasa a `RECIBIDO`, con la cantidad recibida de
/// cada línea, y recién ahí se suma el stock (esquema-datos §`pedido_casa_editora.estado`).
///
/// **Sin implementación todavía** (#790): el contrato de sync no define qué sube el teléfono para esto (hoy el
/// servidor solo deja cambiar un pedido a `CANCELADO`, `42501` en cualquier otro caso), así que el provider
/// no tiene nada que entregar y la pantalla no ofrece el flujo. Cuando el contrato exista, la implementación
/// guarda en el teléfono y encola el sync en una sola transacción, como [PedidoRepository.cancelar].
abstract interface class RecepcionDelPedidoRepository {
  /// Guarda lo recibido y pasa el pedido a recibido, todo o nada. Con un pedido ya recibido devuelve lo que
  /// había, sin escribir nada (un segundo toque o un reintento).
  Future<Either<Failure, Pedido>> confirmar(
    RecepcionDelPedido recepcion, {
    required DateTime ahora,
  });
}
