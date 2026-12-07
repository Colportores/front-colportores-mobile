import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/domain/entities/auditoria.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/ajuste_de_stock.dart';
import '../entities/mi_stock.dart';
import '../repositories/mi_stock_repository.dart';

/// Parámetros de [AjustarStockUseCase].
final class AjustarStockParams extends Equatable {
  const AjustarStockParams({
    required this.ajusteId,
    required this.colportorId,
    required this.productoId,
    required this.sentido,
    required this.cantidad,
    required this.motivo,
    required this.tengo,
  });

  /// El id del movimiento: lo genera quien abre la pantalla y se repite en los reintentos.
  final String ajusteId;
  final String colportorId;
  final String productoId;
  final SentidoDeAjuste sentido;
  final int cantidad;
  final MotivoDeAjuste motivo;

  /// Lo que la colportora tiene del libro cuando guarda: «Salen» no puede pasar de ahí.
  final int tengo;

  @override
  List<Object?> get props => [ajusteId, colportorId, productoId, sentido, cantidad, motivo, tengo];
}

/// HU-STK-004: la colportora carga su stock o lo corrige desde el teléfono.
///
/// 1. Valida lo que el servidor rechazaría (`23514`: cantidad cero o negativa, motivo fuera de la lista) y lo
///    que la pantalla promete (40D·05: no pueden salir más de los que tiene). **No guarda nada** si algo está
///    mal.
/// 2. Guarda el movimiento de ajuste por [MiStockRepository.ajustar], que escribe todo o nada y encola el
///    sync. No toca la réplica `stock`: «Mi stock» suma el ajuste al leer hasta que el servidor lo aplique.
///
/// Con el mismo `ajusteId` es idempotente. Sin texto libre: el motivo es de una lista (decisión de Cristian,
/// 28/10, «Ajuste stock»).
final class AjustarStockUseCase implements UseCase<AjusteGuardado, AjustarStockParams> {
  AjustarStockUseCase(this._repository, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;

  final MiStockRepository _repository;
  final DateTime Function() _ahora;

  /// Lo más que cabe en un ajuste (el mismo tope del selector de cantidades).
  static const maximo = 999;

  /// Por qué [params] no se puede guardar, o `null` si se puede.
  static Failure? validar(AjustarStockParams params) {
    if (params.ajusteId.trim().isEmpty ||
        params.colportorId.trim().isEmpty ||
        params.productoId.trim().isEmpty ||
        params.cantidad <= 0 ||
        params.cantidad > maximo) {
      return const FailureAjusteDeStockInvalido();
    }
    if (params.sentido == SentidoDeAjuste.salen && params.cantidad > params.tengo) {
      return const FailureAjusteDeStockInvalido();
    }
    return null;
  }

  @override
  Future<Either<Failure, AjusteGuardado>> call(AjustarStockParams params) async {
    final falla = validar(params);
    if (falla != null) return Left(falla);
    final ahora = _ahora().toUtc();
    final colportor = params.colportorId.trim();
    return _repository.ajustar(
      AjusteDeStock(
        id: params.ajusteId.trim(),
        colportorId: colportor,
        productoId: params.productoId.trim(),
        sentido: params.sentido,
        cantidad: params.cantidad,
        motivo: params.motivo,
        auditoria: Auditoria(createdAt: ahora, updatedAt: ahora, createdBy: colportor),
      ),
    );
  }
}
