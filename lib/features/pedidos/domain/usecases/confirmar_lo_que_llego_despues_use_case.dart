import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/pedido.dart';
import '../repositories/llegada_tardia_del_pedido_repository.dart';

/// Parámetros de [ConfirmarLoQueLlegoDespuesUseCase]: el pedido que la pantalla tiene delante y lo que llegó
/// por línea.
final class ConfirmarLlegadaTardiaParams extends Equatable {
  ConfirmarLlegadaTardiaParams({required this.pedido, required Map<String, int> llegoPorLinea})
    : llegoPorLinea = Map.unmodifiable(llegoPorLinea);

  final Pedido pedido;

  /// `id de la línea → unidades que llegaron ahora`, solo de las líneas a las que les faltaba llegar algo.
  final Map<String, int> llegoPorLinea;

  @override
  List<Object?> get props => [pedido, llegoPorLinea];
}

/// HU-STK-009 (#820, decisión de Cristian, 02/12, «Llegó tarde»): la colportora confirma lo que llegó después
/// de que la coordinadora dejó en espera o descontó lo que faltaba de un pedido recibido. Es una segunda
/// recepción solo por esa diferencia: cada línea de 0 a lo que le faltaba llegar, parcial permitida.
///
/// Se rechaza (con [FailureRecepcionInvalida]) un pedido al que no le falta nada por llegar, una línea que
/// falta o sobra, una cantidad negativa o mayor que lo que faltaba, y no haber recibido nada: «después no se
/// cambia» y con todo en cero no hay qué sumar (mismas reglas que la primera, vista 37C).
final class ConfirmarLoQueLlegoDespuesUseCase
    implements UseCase<Pedido, ConfirmarLlegadaTardiaParams> {
  ConfirmarLoQueLlegoDespuesUseCase(this._repository, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;

  final LlegadaTardiaDelPedidoRepository _repository;
  final DateTime Function() _ahora;

  @override
  Future<Either<Failure, Pedido>> call(ConfirmarLlegadaTardiaParams params) {
    final pedido = params.pedido;
    final llego = params.llegoPorLinea;
    final porLlegar = {for (final l in pedido.lineasPorLlegar) l.id: l};
    final valido =
        pedido.id.trim().isNotEmpty &&
        pedido.colportorId.trim().isNotEmpty &&
        pedido.sePuedeConfirmarLoQueLlego &&
        llego.length == porLlegar.length &&
        llego.entries.every((e) {
          final linea = porLlegar[e.key];
          return linea != null && e.value >= 0 && e.value <= linea.faltaLlegar;
        }) &&
        llego.values.any((n) => n > 0);
    if (!valido) return Future.value(const Left(FailureRecepcionInvalida()));
    return _repository.confirmar(
      LlegadaTardiaDelPedido(
        pedidoId: pedido.id,
        colportorId: pedido.colportorId,
        llegoPorLinea: llego,
      ),
      ahora: _ahora().toUtc(),
    );
  }
}
