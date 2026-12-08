import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/borrado_por_terminar.dart';
import '../entities/resumen_datos_locales.dart';
import '../repositories/auth_repository.dart';
import '../repositories/baja_cuenta_repository.dart';
import '../repositories/borrado_por_terminar_repository.dart';
import '../repositories/datos_locales_repository.dart';
import 'borrar_datos_locales_use_case.dart';

final class EliminarMiCuentaParams extends Equatable {
  const EliminarMiCuentaParams({
    required this.incluirBackupDrive,
    this.reintento = false,
    this.alAvanzar,
  });

  final bool incluirBackupDrive;

  /// `true` si es el reintento de una baja que **el servidor ya confirmó** y cuyo borrado del
  /// teléfono falló a mitad: no se vuelve a pedir la baja ni a contar lo pendiente (la DB puede
  /// estar cerrada), solo se termina de borrar y se cierra la sesión.
  final bool reintento;

  /// Avisa en qué etapa va. No se compara: no es parte de lo que se pide.
  final void Function(PasoBorrado paso)? alAvanzar;

  @override
  List<Object?> get props => [incluirBackupDrive, reintento];
}

/// HU-AUTH-013 — «Eliminar mi cuenta»: da de baja la cuenta en el servidor y, **solo si el servidor
/// la confirmó**, borra el teléfono como «Borrar datos locales» (HU-AUTH-010) y cierra la sesión.
///
/// El orden es a propósito y es lo que protege las ventas:
///
/// 1. Se cuenta lo que el teléfono tiene sin subir (operaciones de la `sync_queue` y fotos de
///    tickets). Con algo sin subir, o sin poder contarlo, no se pide nada: `Left`.
/// 2. Se pide la baja al servidor avisándole lo contado. Si no la confirma (sin conexión, error,
///    rechazo), `Left` y **el teléfono no se toca**: la cuenta sigue activa y la sesión abierta.
/// 3. Con la baja confirmada, **primero se deja la marca «baja confirmada» en el almacén seguro** y
///    recién después se borra el teléfono y se cierra la sesión. Si el borrado falla, o la app se
///    cierra entre la baja y el borrado, la cuenta ya está de baja y la marca hace que la próxima
///    vez la app abra directamente en «Terminar el borrado» (seguimiento #806): el `Left` lo dice y
///    [EliminarMiCuentaParams.reintento] lo termina sin volver a pedir la baja.
/// 4. La marca se borra **al final**, con el teléfono borrado y la sesión cerrada: hasta ahí, un
///    corte en cualquier punto deja la salida a mano.
final class EliminarMiCuentaUseCase
    implements UseCase<ResultadoBorradoDatosLocales, EliminarMiCuentaParams> {
  const EliminarMiCuentaUseCase(this._datosLocales, this._baja, this._auth, this._porTerminar);

  final DatosLocalesRepository _datosLocales;
  final BajaCuentaRepository _baja;
  final AuthRepository _auth;
  final BorradoPorTerminarRepository _porTerminar;

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> call(EliminarMiCuentaParams params) async {
    if (!params.reintento) {
      final resumen = await _datosLocales.resumen();
      if (resumen case Left(value: final falla)) return Left(falla);
      final r = resumen.getOrElse(() => throw StateError('el resumen no es Right'));
      final operaciones = r.operacionesSinSincronizar;
      // Sin saber si hay algo sin subir no se pide la baja: ante la duda se bloquea.
      if (operaciones == null) return const Left(FailureDatosLocalesIlegibles());
      final sinSubir = operaciones + r.fotosDeTicketsSinSubir;
      if (sinSubir != 0) return Left(FailureBorradoConPendientes(pendientes: sinSubir));

      params.alAvanzar?.call(PasoBorrado.dandoDeBaja);
      final baja = await _baja.darDeBaja(operacionesSinSubir: sinSubir);
      if (baja.isLeft()) return baja.map((_) => ResultadoBorradoDatosLocales.completo);
    }

    // La baja ya salió (recién o en un intento anterior): antes de tocar el teléfono se deja escrito
    // que falta terminarlo. Si se corta acá, la app abre en «Terminar el borrado».
    await _porTerminar.guardar(BorradoPorTerminar(incluirBackupDrive: params.incluirBackupDrive));

    params.alAvanzar?.call(PasoBorrado.borrandoDatos);
    final borrado = await _datosLocales.borrar(
      incluirBackupDrive: params.incluirBackupDrive,
      reintento: params.reintento,
    );
    if (borrado.isLeft()) return borrado;

    params.alAvanzar?.call(PasoBorrado.cerrandoSesion);
    final cierre = await _auth.cerrarSesion();
    if (cierre case Left(value: final falla)) return Left(falla);
    // Todo terminado: recién ahora la marca ya no hace falta.
    await _porTerminar.borrar();
    return borrado;
  }
}
