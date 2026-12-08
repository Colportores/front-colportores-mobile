import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/secure_storage/clave_db.dart';
import '../../../../core/secure_storage/envoltorio_dek.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/estado_db_local.dart';
import '../repositories/db_local_repository.dart';
import '../repositories/vigencia_sesion.dart';
import '../services/turno_db_local.dart';

final class RecuperarBaseConLaCopiaDeDriveParams extends Equatable {
  const RecuperarBaseConLaCopiaDeDriveParams({required this.copias, required this.password});

  /// Las copias de la llave que viajan con el respaldo de Drive (`BuscadorDeLaCopiaDeLaLlave`).
  final List<EnvoltorioDek> copias;

  /// La contraseña de la cuenta, la de ahora: cuando cambia, la app rehace la copia de Drive
  /// (decisión de Cristian, 30/11, front-colportores-mobile#283).
  final String password;

  /// Lleva la contraseña en texto plano: sin esto, interpolar los params en un log la filtraría.
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [copias, password];
}

/// Cómo terminó la prueba de las copias de Drive.
enum AperturaConLaCopiaDeDrive {
  /// Una copia abrió con la contraseña y su llave abre la base del teléfono: la DB quedó abierta
  /// como estaba (vista 13 B·07).
  abierta,

  /// La contraseña no abre ninguna copia (B·06): ninguna abrió y al menos una no abrió por la
  /// contraseña. No se tocó nada.
  contrasenaNoAbre,

  /// La contraseña abrió al menos una copia, pero ninguna llave abre la base del teléfono: la copia
  /// no sirve y sigue el respaldo (B·08) o empezar de nuevo (B·09). La contraseña quedó probada. No
  /// se tocó nada.
  ningunaAbreLaBase,

  /// No hay copias, o las que hay están dañadas o son de una versión de la app que esta no sabe
  /// abrir: como [ningunaAbreLaBase], pero sin haber probado la contraseña. No se tocó nada.
  ningunaSePuedeUsar,
}

/// «Recuperar mis datos» con la copia de la llave que viaja con el respaldo de Drive (HU-AUTH-009,
/// «Base cerrada»; ADR-006, «La base que no abre», paso 1): el almacén seguro perdió la DEK y la
/// copia del teléfono falta o está dañada.
///
/// Para cada copia:
/// 1. Argon2id la abre con la contraseña (1 a 2 s cada una). Si no abre, sigue con la próxima.
/// 2. Con esa DEK **abre la base del teléfono** (`abrirSiSigueVigente`, con el testigo de la sesión):
///    si no es la llave de esta base (`FailureClaveDbIncorrecta`), sigue con la próxima.
/// 3. Recién con la base abierta reconstruye el almacén seguro con la DEK (conserva la sesión y lo
///    demás) y rehace la copia de la llave del teléfono con la contraseña (`envolverConPassword`, que
///    también avisa a Drive). Si alguno de los dos falla, la base queda abierta igual —los datos
///    están—: el almacén se vuelve a reconstruir en la próxima recuperación y la copia la vuelve a
///    pedir «Hoy» (13C).
///
/// **Nunca borra nada.** Corre dentro de [TurnoDbLocal], como la inicialización y la recuperación con
/// la copia del teléfono, y el testigo se toma antes de esperar el turno: un cierre de sesión en el
/// medio no deja la DB abierta.
///
/// - `Left(FailureValidacion)`: contraseña vacía (no se toca nada).
/// - `Left(FailureSesionCerrada)`: la sesión se cerró antes de abrir.
/// - Otra falla al abrir la base (sin espacio, inesperada) sale tal cual: no es que la copia no sirva.
final class RecuperarBaseConLaCopiaDeDriveUseCase
    implements UseCase<AperturaConLaCopiaDeDrive, RecuperarBaseConLaCopiaDeDriveParams> {
  const RecuperarBaseConLaCopiaDeDriveUseCase(this._repository, this._vigencia, this._turno);

  final DbLocalRepository _repository;
  final VigenciaSesion _vigencia;
  final TurnoDbLocal _turno;

  @override
  Future<Either<Failure, AperturaConLaCopiaDeDrive>> call(
    RecuperarBaseConLaCopiaDeDriveParams params,
  ) async {
    if (params.password.isEmpty) {
      return const Left(FailureValidacion(campos: {'password': 'Ingresá tu contraseña'}));
    }
    final testigo = _vigencia.tomarTestigo();
    if (testigo == null) return const Left(FailureSesionCerrada());
    return _turno.enExclusiva(() => _recuperar(params, testigo));
  }

  Future<Either<Failure, AperturaConLaCopiaDeDrive>> _recuperar(
    RecuperarBaseConLaCopiaDeDriveParams params,
    TestigoSesion testigo,
  ) async {
    final estado = await _repository.estado();
    if (estado case Left(value: final falla)) return Left(falla);
    // Otro flujo ya la abrió mientras este esperaba el turno.
    if (estado case Right(value: EstadoDbLocal(abierta: true))) {
      return const Right(AperturaConLaCopiaDeDrive.abierta);
    }

    var algunaAbrioConLaContrasena = false;
    var algunaNoAbrioPorLaContrasena = false;
    for (final copia in params.copias) {
      if (!testigo.sigueVigente) return const Left(FailureSesionCerrada());
      final abierta = await _repository.abrirEnvoltorioDeDrive(copia, params.password);
      final ClaveDb dek;
      if (abierta case Right(:final value)) {
        dek = value;
      } else {
        // La contraseña no la abre; o está dañada, o es de una versión que esta app no conoce: no
        // sirve, la próxima.
        if (abierta case Left(value: FailurePasswordNoAbreDatos())) {
          algunaNoAbrioPorLaContrasena = true;
        }
        continue;
      }
      algunaAbrioConLaContrasena = true;

      // La DB se queda con [dek] al abrir (y la destruye si no abre): el almacén y la copia del
      // teléfono se rehacen con una copia propia.
      final paraElAlmacen = ClaveDb(Uint8List.fromList(dek.bytes));
      try {
        final enLaBase = await _repository.abrirSiSigueVigente(dek, testigo);
        switch (enLaBase) {
          case Left(value: FailureClaveDbIncorrecta()):
            // Es la llave de otro teléfono (o de una base anterior): la próxima.
            continue;
          case Left(value: final falla):
            return Left(falla);
          case Right():
        }
        await _repository.reconstruirAlmacen(paraElAlmacen);
        await _repository.envolverConPassword(paraElAlmacen, params.password);
        return const Right(AperturaConLaCopiaDeDrive.abierta);
      } finally {
        paraElAlmacen.destruir();
      }
    }
    // Si alguna abrió con la contraseña, la contraseña es buena y lo que falla es la copia: pedirla
    // de nuevo no sirve.
    if (algunaAbrioConLaContrasena) return const Right(AperturaConLaCopiaDeDrive.ningunaAbreLaBase);
    return Right(
      algunaNoAbrioPorLaContrasena
          ? AperturaConLaCopiaDeDrive.contrasenaNoAbre
          : AperturaConLaCopiaDeDrive.ningunaSePuedeUsar,
    );
  }
}
