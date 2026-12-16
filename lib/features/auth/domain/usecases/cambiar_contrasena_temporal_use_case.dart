import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/secure_storage/clave_db.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/estado_db_local.dart';
import '../entities/politica_password.dart';
import '../repositories/contrasena_temporal_repository.dart';
import '../repositories/db_local_repository.dart';
import '../repositories/recuperacion_password_repository.dart';
import '../services/turno_db_local.dart';
import 'confirmar_recuperacion_password_use_case.dart';

/// «Cambiá tu contraseña» en el primer acceso con una contraseña temporal (#861).
///
/// Igual que la confirmación de la recuperación (HU-AUTH-005, ADR-006, #125), con la sesión
/// iniciada en lugar de la del enlace y **sin** cerrar las sesiones (la persona sigue adentro):
///
/// 1. Valida la contraseña nueva con la política del registro y que las dos coincidan.
/// 2. Marca el envoltorio de la DEK como desactualizado antes de tocar el servidor: si el cambio
///    entra y la respuesta se pierde, el próximo login con la contraseña nueva re-envuelve.
/// 3. La fija en Supabase Auth (`updateUser`); el servidor apaga solo
///    `usuario.debe_cambiar_contrasena`. Si falla, no se toca nada más.
/// 4. Re-envuelve la DEK con Argon2id(contraseña nueva): la base cifrada sigue abriéndose y nunca se
///    pide la temporal.
/// 5. Borra la copia de la marca del teléfono.
///
/// Los pasos 2 y 4 corren en [TurnoDbLocal], como los otros flujos de la DB local. La pantalla
/// aparece antes de que termine de prepararse la base del primer ingreso (que la envuelve con la
/// temporal, la contraseña del login): por eso el paso 4 mira si hay base **después** del cambio,
/// dentro del turno, que espera a que la preparación termine.
///
/// Devuelve si había base local y se re-envolvió su DEK (la franja de éxito lo dice).
final class CambiarContrasenaTemporalUseCase
    implements UseCase<bool, ConfirmarRecuperacionPasswordParams> {
  const CambiarContrasenaTemporalUseCase(this._cambio, this._dbLocal, this._turno, this._temporal);

  /// El cambio de contraseña en el servidor: el mismo de la recuperación (con su tope de 15 s, la
  /// fila de pedidos y el reintento que reconoce un cambio que entró sin respuesta).
  final RecuperacionPasswordRepository _cambio;
  final DbLocalRepository _dbLocal;
  final TurnoDbLocal _turno;
  final ContrasenaTemporalRepository _temporal;

  @override
  Future<Either<Failure, bool>> call(ConfirmarRecuperacionPasswordParams params) async {
    final errores = <String, String>{};
    if (PoliticaPassword.validar(params.nueva, vacia: 'Ingresá la contraseña nueva')
        case final error?) {
      errores['password'] = error;
    }
    if (params.repetida.isEmpty) {
      errores['repetida'] = 'Repetí la contraseña nueva';
    } else if (params.repetida != params.nueva) {
      errores['repetida'] = 'Las contraseñas no coinciden';
    }
    if (errores.isNotEmpty) return Left(FailureValidacion(campos: errores));

    final usuarioId = _cambio.usuarioId;
    await _turno.enExclusiva(() => _marcarEnvoltorio(usuarioId));

    final actualizada = await _cambio.actualizarPassword(params.nueva);
    if (actualizada case Left(value: final falla)) return Left(falla);

    final reenvuelta = await _turno.enExclusiva(() => _reenvolverDek(params.nueva));
    if (usuarioId != null) await _temporal.olvidarMarca(usuarioId);
    return Right(reenvuelta);
  }

  /// Paso 2. Si no se puede marcar, igual se sigue (la falla queda en el log del repositorio).
  Future<void> _marcarEnvoltorio(String? usuarioId) async {
    final estado = await _dbLocal.estado();
    if (estado case Right(value: final EstadoDbLocal e)) {
      if (e.envoltorioExiste && usuarioId != null) {
        await _dbLocal.marcarEnvoltorioDesactualizado(usuarioId);
      }
    }
  }

  /// Paso 4, si hay DB local. Devuelve si la DEK quedó envuelta con la contraseña nueva. Si el
  /// almacén no da la DEK o envolver falla, la marca del paso 2 queda puesta para el próximo login.
  Future<bool> _reenvolverDek(String nueva) async {
    final estado = await _dbLocal.estado();
    final hayDbLocal = switch (estado) {
      Right(value: final EstadoDbLocal e) => e.archivoExiste && e.marca == MarcaDbLocal.puesta,
      _ => false,
    };
    if (!hayDbLocal) return false;
    final leida = await _dbLocal.leerDek();
    if (leida case Right(value: final ClaveDb dek)) {
      try {
        final envuelta = await _dbLocal.envolverConPassword(dek, nueva);
        return envuelta.isRight();
      } finally {
        dek.destruir();
      }
    }
    return false;
  }
}
