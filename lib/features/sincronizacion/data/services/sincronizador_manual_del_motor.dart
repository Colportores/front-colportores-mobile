import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../auth/domain/services/sincronizador_manual.dart';
import '../../domain/entities/estado_sincronizacion.dart';
import '../../domain/services/servicio_sincronizacion.dart';

/// «Sincronizar ahora» de los flujos que borran el teléfono (HU-AUTH-010 y HU-AUTH-013) sobre el
/// motor de sync real: sube lo pendiente y después las fotos de los tickets (su foto solo puede
/// subir cuando el ticket ya llegó al servidor, por eso va en ese orden).
///
/// `Right` es que la corrida terminó: puede haber quedado algo sin subir (lo rechazado, lo que
/// espera un conflicto) y la pantalla vuelve a contar. `Left` es que no se pudo correr.
final class SincronizadorManualDelMotor implements SincronizadorManual {
  /// [servicio] se pide en cada corrida: el motor se arma y se cierra con la DB local.
  SincronizadorManualDelMotor(this._servicio, this._subirFotos, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final ServicioSincronizacion Function() _servicio;
  final Future<void> Function() _subirFotos;
  final AppLogger _log;

  @override
  Future<Either<Failure, Unit>> sincronizarAhora() async {
    final ResultadoActualizacion resultado;
    try {
      resultado = await _servicio().actualizarAhora();
    } on Object catch (e) {
      // El motor no debería lanzar, pero si lo hace la pantalla no puede quedar «sincronizando».
      _log.warn(LogModulo.net, 'SYNC_AHORA_FAIL', 'el motor lanzó al sincronizar', {
        'tipo': e.runtimeType.toString(),
      });
      return const Left(_fallaDelServidor);
    }
    try {
      await _subirFotos();
    } on Object catch (e) {
      // Las fotos que no subieron se cuentan de nuevo y la cola las reintenta sola.
      _log.warn(LogModulo.net, 'SYNC_AHORA_FOTOS_FAIL', 'no se pudieron subir las fotos', {
        'tipo': e.runtimeType.toString(),
      });
    }
    return switch (resultado) {
      ActualizacionCompleta() => const Right(unit),
      ActualizacionFallida(motivo: MotivoFallaActualizacion.sesion) => const Left(
        FailureServidor(
          status: 401,
          mensaje:
              'Tu sesión venció y no pudimos renovarla. Cerrá sesión, volvé a entrar y probá de '
              'nuevo.',
        ),
      ),
      ActualizacionFallida() => const Left(_fallaDelServidor),
    };
  }

  static const _fallaDelServidor = FailureServidor(
    mensaje:
        'No pudimos sincronizar ahora. Revisá tu conexión y probá de nuevo: no se perdió '
        'nada.',
  );
}
