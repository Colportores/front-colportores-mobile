import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/estado_db_local.dart';
import '../repositories/db_local_repository.dart';
import '../services/turno_db_local.dart';

// HU-AUTH-009, «Copia llave» (ADR-006, «La copia de la llave: se revisa al abrir y se rehace»): la DB
// abre con la DEK del almacén seguro, pero la copia de la llave —el envoltorio por contraseña, lo único
// que la abre si el almacén pierde la DEK— falta o está dañada. La app lo revisa cada vez que la DB se
// abre y lo rehace con la contraseña que la persona confirma contra el servidor. El pedido nunca
// impide trabajar: si no se completa, se vuelve a pedir al próximo abrir.

/// Revisa, con la DB abierta, si la copia de la llave falta o está dañada
/// (`EstadoDbLocal.copiaDeLaLlaveCaida`). Sin la DB abierta no hay nada que pedir: `Right(false)`.
///
/// Corre en [TurnoDbLocal]: si otro flujo (una inicialización que arma el envoltorio, una
/// recuperación) está en curso, mira cuando termina y ve lo que dejó.
final class RevisarCopiaDeLaLlaveUseCase implements UseCase<bool, NoParams> {
  const RevisarCopiaDeLaLlaveUseCase(this._repository, this._turno);

  final DbLocalRepository _repository;
  final TurnoDbLocal _turno;

  @override
  Future<Either<Failure, bool>> call(NoParams params) => _turno.enExclusiva(() async {
    final estado = await _repository.estado();
    return estado.map((EstadoDbLocal e) => e.abierta && e.copiaDeLaLlaveCaida);
  });
}

final class RehacerCopiaDeLaLlaveParams extends Equatable {
  const RehacerCopiaDeLaLlaveParams({required this.password});

  /// La contraseña de la cuenta, **ya confirmada contra el servidor** por quien llama
  /// (`SesionNotifier.confirmarPassword`): una copia armada con una contraseña equivocada no
  /// serviría el día que haga falta.
  final String password;

  /// Lleva la contraseña en texto plano: sin esto, interpolar los params en un log la filtraría.
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [password];
}

/// Rehace la copia de la llave con la DEK que tiene la DB abierta: la envuelve con Argon2id(password)
/// (1 a 2 s) y la guarda en el archivo del envoltorio. El repositorio avisa a Drive para que suba
/// la copia nueva. La DB no se toca.
///
/// - `Left(FailureValidacion)`: contraseña vacía (no se toca nada).
/// - `Left(FailureSesionCerrada)`: la DB ya no está abierta (se cerró la sesión mientras tanto).
/// - `Left(FailureAlmacenSeguro)`: el almacén no da la DEK (o no responde). No se rehace nada: con
///   la DB abierta la DEK tendría que estar; se vuelve a intentar desde la franja de «Hoy».
/// - Cualquier otra falla del envoltorio (sin espacio, Argon2id) sale tal cual.
///
/// La copia de la DEK leída del almacén se destruye siempre al terminar. Corre en [TurnoDbLocal].
final class RehacerCopiaDeLaLlaveUseCase implements UseCase<Unit, RehacerCopiaDeLaLlaveParams> {
  const RehacerCopiaDeLaLlaveUseCase(this._repository, this._turno);

  final DbLocalRepository _repository;
  final TurnoDbLocal _turno;

  @override
  Future<Either<Failure, Unit>> call(RehacerCopiaDeLaLlaveParams params) async {
    if (params.password.isEmpty) {
      return const Left(FailureValidacion(campos: {'password': 'Ingresá tu contraseña'}));
    }
    return _turno.enExclusiva(() => _rehacer(params.password));
  }

  Future<Either<Failure, Unit>> _rehacer(String password) async {
    final estado = await _repository.estado();
    if (estado case Left(value: final falla)) return Left(falla);
    if (estado case Right(value: EstadoDbLocal(abierta: false))) {
      return const Left(FailureSesionCerrada());
    }

    final leida = await _repository.leerDek();
    if (leida case Left(value: final falla)) return Left(falla);
    final dek = leida.getOrElse(() => null);
    if (dek == null) return const Left(FailureAlmacenSeguro());
    try {
      return await _repository.envolverConPassword(dek, password);
    } finally {
      dek.destruir();
    }
  }
}
