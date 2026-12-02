import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../entities/pedido.dart';

/// Lo que llegó después de un pedido ya recibido, contado por la colportora (#820, «Llegó tarde»): solo las
/// líneas a las que todavía les faltaba llegar algo.
final class LlegadaTardiaDelPedido extends Equatable {
  LlegadaTardiaDelPedido({
    required this.pedidoId,
    required this.colportorId,
    required Map<String, int> llegoPorLinea,
  }) : llegoPorLinea = Map.unmodifiable(llegoPorLinea);

  final String pedidoId;
  final String colportorId;

  /// `id de la línea → unidades que llegaron ahora`, una por cada línea a la que le faltaba llegar algo.
  final Map<String, int> llegoPorLinea;

  /// Cuántas unidades se suman al stock.
  int get unidades => llegoPorLinea.values.fold(0, (a, b) => a + b);

  @override
  List<Object?> get props => [pedidoId, colportorId, llegoPorLinea];
}

/// Confirmar lo que llegó después de «esperar» o «descontar» (#820; decisión de Cristian, 02/12, «Llegó tarde»:
/// la confirma la colportora): una segunda recepción del mismo pedido, solo por la diferencia que faltaba.
///
/// Mismas reglas que la primera ([RecepcionDelPedidoRepository]): funciona sin señal y sube después, suma al
/// stock del teléfono al instante, no vuelve atrás y puede ser parcial (llega 1 de 2: lo que sigue faltando
/// queda como estaba). La deuda no se toca desde el teléfono.
///
/// Lo que sube es un `update` de cada línea con el **total** llegado tarde y la hora de este teléfono, y lo que
/// baja es lo que falta llegar por línea (backend-supabase 0217, #341; #823).
abstract interface class LlegadaTardiaDelPedidoRepository {
  /// Guarda lo que llegó y lo encola para subir, todo o nada. Devuelve el pedido con lo que sigue faltando.
  Future<Either<Failure, Pedido>> confirmar(
    LlegadaTardiaDelPedido llegada, {
    required DateTime ahora,
  });
}
