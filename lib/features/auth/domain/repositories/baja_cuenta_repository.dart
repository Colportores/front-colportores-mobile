import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';

/// La baja de la cuenta que el servidor confirmó (HU-AUTH-013).
final class BajaConfirmada extends Equatable {
  const BajaConfirmada({required this.bajaEn, required this.yaEstaba});

  /// La hora del servidor en que quedó dada de baja.
  final DateTime bajaEn;

  /// La cuenta ya estaba dada de baja (otro teléfono, la administración o un intento anterior que
  /// no llegó a borrar el teléfono): no se tocó nada y igual se termina de borrar.
  final bool yaEstaba;

  @override
  List<Object?> get props => [bajaEn, yaEstaba];
}

/// Pide al servidor la baja de la cuenta de quien tiene la sesión (HU-AUTH-013, ADR-005: soft
/// delete, el historial se conserva). Es la única puerta: la app nunca decide la baja, la confirma
/// el servidor.
abstract interface class BajaCuentaRepository {
  /// Da de baja la cuenta de la sesión. [operacionesSinSubir] es lo que el teléfono avisa que tiene
  /// sin subir (0 si no tiene nada): con más de 0 el servidor la rechaza, nunca se pierde una venta.
  ///
  /// `Left` con: [FailureBajaSinConexion], [FailureBajaConPendientes] (`BA001`),
  /// [FailureBajaCoordinaCampania] (`BA002`), [FailureBajaAdministrador] (`BA003`),
  /// [FailureBajaSesionVencida] (sin sesión válida) o [FailureBajaNoConfirmada] (cualquier otra
  /// respuesta). En todos el servidor no hizo nada.
  Future<Either<Failure, BajaConfirmada>> darDeBaja({required int operacionesSinSubir});
}
