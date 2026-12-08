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
/// cada línea (esquema-datos §`pedido_casa_editora.estado`); el stock del teléfono lo muestra sumado apenas se
/// confirma y el del servidor lo suma cuando sube.
///
/// Lo guarda el teléfono y lo sube el sync (decisión de Cristian, 30/11, «Recibido»: «Desde el teléfono, sube
/// después»; contrato en backend-supabase#334, migración 0216): en una sola transacción se guarda la cantidad
/// recibida de cada línea y el pedido pasa a `RECIBIDO`, y se encolan las líneas primero y el pedido al final.
/// Funciona sin señal. La deuda no se toca: si llegó menos de lo autorizado, la diferencia la resuelve la
/// coordinadora en el panel (decisión de Cristian, 30/11, «No llegó»).
abstract interface class RecepcionDelPedidoRepository {
  /// Guarda lo recibido y pasa el pedido a recibido, todo o nada. Con un pedido ya recibido devuelve lo que
  /// había, sin escribir nada (un segundo toque o un reintento).
  Future<Either<Failure, Pedido>> confirmar(
    RecepcionDelPedido recepcion, {
    required DateTime ahora,
  });
}
