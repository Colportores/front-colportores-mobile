import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/pedido.dart';
import '../repositories/recepcion_del_pedido_repository.dart';

/// Parámetros de [ConfirmarRecepcionDelPedidoUseCase]: el pedido que la pantalla tiene delante y lo que
/// contó por línea.
final class ConfirmarRecepcionParams extends Equatable {
  ConfirmarRecepcionParams({required this.pedido, required Map<String, int> recibidoPorLinea})
    : recibidoPorLinea = Map.unmodifiable(recibidoPorLinea);

  final Pedido pedido;

  /// `id de la línea → unidades que llegaron`.
  final Map<String, int> recibidoPorLinea;

  @override
  List<Object?> get props => [pedido, recibidoPorLinea];
}

/// HU-STK-009: la colportora confirma lo que recibió de un pedido despachado (37C). Arranca de lo despachado y
/// baja lo que faltó; no puede pasarse de lo despachado, y un libro que no estaba en el pedido no se suma acá
/// (decisión de Cristian, 30/11: lo resuelve el coordinador). La deuda de lo que no llegó no se descuenta sola
/// (decisión de Cristian, 30/11): este caso de uso no la toca.
///
/// También se confirma de nuevo un pedido cuya confirmación rechazó el servidor por algo que la colportora
/// corrige (`RC003`, `RC004`; #812): vale lo mismo que la primera vez, y las líneas que el servidor ya aceptó
/// ([LineaDelPedido.cantidadFirme]) no se cambian.
///
/// Se rechaza (con [FailureRecepcionInvalida]) un pedido que no está despachado, una línea que falta o
/// sobra, una cantidad negativa o mayor que la despachada, y no haber recibido nada: «después no se cambia»,
/// y un pedido sin una sola unidad no tiene nada que sumar (mapa §2: caso límite).
final class ConfirmarRecepcionDelPedidoUseCase
    implements UseCase<Pedido, ConfirmarRecepcionParams> {
  ConfirmarRecepcionDelPedidoUseCase(this._repository, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;

  final RecepcionDelPedidoRepository _repository;
  final DateTime Function() _ahora;

  @override
  Future<Either<Failure, Pedido>> call(ConfirmarRecepcionParams params) {
    final pedido = params.pedido;
    final recibido = params.recibidoPorLinea;
    final ids = {for (final l in pedido.lineas) l.id: l};
    final valido =
        pedido.id.trim().isNotEmpty &&
        pedido.colportorId.trim().isNotEmpty &&
        pedido.sePuedeConfirmar &&
        ids.isNotEmpty &&
        recibido.length == ids.length &&
        recibido.entries.every((e) {
          final linea = ids[e.key];
          return linea != null &&
              e.value >= 0 &&
              e.value <= linea.cantidadVigente &&
              // Lo que el servidor ya aceptó de una línea no se cambia (#812).
              (!linea.cantidadFirme || e.value == linea.cantidadRecibida);
        }) &&
        recibido.values.any((n) => n > 0);
    if (!valido) return Future.value(const Left(FailureRecepcionInvalida()));
    return _repository.confirmar(
      RecepcionDelPedido(
        pedidoId: pedido.id,
        colportorId: pedido.colportorId,
        recibidoPorLinea: recibido,
      ),
      ahora: _ahora().toUtc(),
    );
  }
}
