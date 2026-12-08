import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/secure_storage/clave_db.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/estado_intentos_borrado.dart';
import '../repositories/db_local_repository.dart';
import '../repositories/intentos_borrado_repository.dart';

final class VerificarPasswordBorradoParams extends Equatable {
  const VerificarPasswordBorradoParams({required this.password});

  final String password;

  /// Lleva la contraseña en texto plano: sin esto, interpolar los params en un log la filtraría.
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [password];
}

/// Cómo va el límite de intentos de la contraseña, para armar la confirmación final. La contraseña
/// se pide siempre (decisión de Cristian, 02/10: sin login con Google, toda cuenta tiene una).
final class RequisitosBorrado extends Equatable {
  const RequisitosBorrado({required this.estadoIntentos, this.copiaDeLaLlaveCaida = false});

  final EstadoIntentosBorrado estadoIntentos;

  /// La copia de la llave (el envoltorio por contraseña) falta o está dañada y todavía no se rehízo
  /// (HU-AUTH-009, «Copia llave»): la contraseña no se puede validar en el teléfono, se valida con
  /// el servidor y sin conexión no se borra (HU-AUTH-010, «Edge -sin conexión y con la copia de la
  /// llave caída»).
  final bool copiaDeLaLlaveCaida;

  @override
  List<Object?> get props => [estadoIntentos, copiaDeLaLlaveCaida];
}

/// Confirma con la contraseña el borrado de datos locales (HU-AUTH-010, vista 19): intenta abrir la
/// DEK envuelta por contraseña (ADR-006) **en el teléfono, sin red**, y la destruye enseguida.
///
/// Hay [maxIntentos] intentos; al agotarlos, [espera] sin poder probar. La espera se guarda en
/// [IntentosBorradoRepository] para que cerrar la app no la reinicie. Pasada la espera, se empieza
/// de nuevo. Un intento bueno limpia el contador.
///
/// - `Left(FailureBorradoBloqueado)`: hay espera en curso (**no** se prueba la contraseña) o se
///   acaba de agotar el último intento.
/// - `Left(FailurePasswordBorradoIncorrecta)`: no abre; cuenta un intento.
/// - `Left(FailureIntentosBorradoIlegibles)`: el contador de intentos no se pudo leer o está mal
///   formado. Falla cerrado: no se prueba la contraseña.
/// - Cualquier otra falla (almacén ilegible) sale tal cual y **no** cuenta: no es culpa de la
///   contraseña.
///
/// Con la copia de la llave caída (falta o está dañada, HU-AUTH-009) el teléfono no puede revisar
/// la contraseña solo: se confirma con el servidor ([_confirmarConServidor], en producción
/// `SesionNotifier.confirmarPassword`). Una contraseña que el servidor rechaza
/// (`FailureCredencialesInvalidas`) cuenta un intento, con el mismo contador y el mismo límite.
/// Sin conexión devuelve `Left(FailureSinConexion)`, **sin** contar el intento ni borrar nada: la
/// pantalla dice «Necesitás conexión para borrar los datos locales.» (HU-AUTH-010, `mensajePara`
/// con la acción «borrar los datos locales.»).
///
/// El reloj [_ahora] tiene que ser monótono (`RelojMonotono`): con el del sistema, adelantar la
/// hora del teléfono destrabaría la espera.
final class VerificarPasswordBorradoUseCase
    implements UseCase<Unit, VerificarPasswordBorradoParams> {
  const VerificarPasswordBorradoUseCase(
    this._db,
    this._intentos,
    this._ahora, {
    this._confirmarConServidor,
  });

  static const maxIntentos = 5;
  static const espera = Duration(minutes: 5);

  final DbLocalRepository _db;
  final IntentosBorradoRepository _intentos;
  final DateTime Function() _ahora;

  /// Confirma la contraseña contra el servidor: `null` si es la de la cuenta, o la falla
  /// (`FailureCredencialesInvalidas`, `FailureSinConexion`, …). Solo se usa con la copia de la
  /// llave caída. Sin ella (tests que no la cablean) se trata como sin conexión: no se borra.
  final Future<Failure?> Function(String password)? _confirmarConServidor;

  /// Cómo van los intentos. `Left` si el almacén no se puede leer: sin saberlo no se puede
  /// confirmar nada, y no se borra.
  Future<Either<Failure, RequisitosBorrado>> requisitos() async {
    final estado = await _db.estado();
    if (estado case Left(value: final falla)) return Left(falla);
    final intentos = await _vigente();
    // Sin saber cuántos intentos van no se puede confirmar nada: falla cerrado.
    if (intentos.ilegible) return const Left(FailureIntentosBorradoIlegibles());
    final copiaCaida = estado.fold((_) => false, (e) => e.copiaDeLaLlaveCaida);
    return Right(RequisitosBorrado(estadoIntentos: intentos, copiaDeLaLlaveCaida: copiaCaida));
  }

  /// Si la copia de la llave está caída. Un estado que no se puede leer no la da por caída.
  Future<bool> _copiaCaida() async =>
      (await _db.estado()).fold((_) => false, (e) => e.copiaDeLaLlaveCaida);

  /// El estado guardado, con la espera ya vencida dada de baja.
  Future<EstadoIntentosBorrado> _vigente() async {
    final guardado = await _intentos.leer();
    final hasta = guardado.bloqueadoHasta;
    if (hasta != null && !_ahora().isBefore(hasta)) {
      await _intentos.limpiar();
      return EstadoIntentosBorrado.limpio;
    }
    return guardado;
  }

  @override
  Future<Either<Failure, Unit>> call(VerificarPasswordBorradoParams params) async {
    if (params.password.isEmpty) {
      return const Left(FailureValidacion(campos: {'password': 'Ingresá tu contraseña'}));
    }

    final estado = await _vigente();
    if (estado.ilegible) return const Left(FailureIntentosBorradoIlegibles());
    final hasta = estado.bloqueadoHasta;
    if (hasta != null) return Left(FailureBorradoBloqueado(hasta: hasta));

    final abierta = await _db.desenvolverConPassword(params.password);
    if (abierta case Right(value: final ClaveDb dek)) {
      dek.destruir();
      await _intentos.limpiar();
      return const Right(unit);
    }
    final falla = (abierta as Left<Failure, ClaveDb>).value;
    if (falla is FailurePasswordNoAbreDatos) return _contarFallido(estado);
    // Sin copia de la llave que abrir (o una que no se puede leer): la valida el servidor.
    if (falla is FailureAlmacenSeguroSinRecuperacion || await _copiaCaida()) {
      return _confirmarConElServidor(params.password, estado);
    }
    return Left(falla);
  }

  Future<Either<Failure, Unit>> _confirmarConElServidor(
    String password,
    EstadoIntentosBorrado estado,
  ) async {
    final confirmar = _confirmarConServidor;
    final falla = confirmar == null ? const FailureSinConexion() : await confirmar(password);
    switch (falla) {
      case null:
        await _intentos.limpiar();
        return const Right(unit);
      case FailureCredencialesInvalidas():
        return _contarFallido(estado);
      // Sin conexión no se gasta el intento: no es culpa de la contraseña.
      case FailureSinConexion():
        return const Left(FailureSinConexion());
      case final Failure otra:
        return Left(otra);
    }
  }

  /// Una contraseña que no es la de la cuenta: cuenta un intento y, al llegar a [maxIntentos],
  /// arranca la [espera].
  Future<Either<Failure, Unit>> _contarFallido(EstadoIntentosBorrado estado) async {
    final fallidos = estado.fallidos + 1;
    if (fallidos >= maxIntentos) {
      final fin = _ahora().add(espera);
      await _intentos.guardar(EstadoIntentosBorrado(bloqueadoHasta: fin));
      return Left(FailureBorradoBloqueado(hasta: fin));
    }
    await _intentos.guardar(EstadoIntentosBorrado(fallidos: fallidos));
    return Left(FailurePasswordBorradoIncorrecta(intentosRestantes: maxIntentos - fallidos));
  }
}
