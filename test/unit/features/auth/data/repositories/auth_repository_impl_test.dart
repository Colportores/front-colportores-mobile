// Test de la capa data: Dart puro, con los data sources en memoria.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:colportores_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:colportores_mobile/features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/motivo_expiracion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_registro.dart';
import 'package:colportores_mobile/features/auth/domain/entities/revocacion_pendiente.dart';
import 'package:colportores_mobile/features/auth/domain/entities/sesion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/usuario.dart';
import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';
import 'package:test/test.dart';

import '../../../../../helpers/logger_mudo.dart';
import '../../../../../helpers/remoto_sin_sesion_deslizante.dart';

class _SalidaEnMemoria extends LogOutput {
  final lineas = <String>[];

  @override
  void output(OutputEvent event) => lineas.addAll(event.lines);
}

/// Remoto roto a propósito: para probar que el repositorio traduce cualquier excepción no
/// tipada a [FailureInesperado] (no solo las [AuthRemoteException] conocidas), en varios de sus
/// métodos — [renovarSesion] incluido, a diferencia del resto de los remotos de este archivo que
/// usan [RemotoSinSesionDeslizante] tal cual (con su [SinConexionException] de relleno).
final class _RemoteQueLanzaExcepcionGenerica
    with RemotoSinSesionDeslizante
    implements AuthRemoteDataSource {
  @override
  Future<SesionModel> iniciarSesion({required String email, required String password}) async {
    throw Exception('boom');
  }

  @override
  Future<SesionModel?> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required String terminosVersion,
  }) async {
    throw Exception('boom');
  }

  @override
  Future<SesionModel?> obtenerSesionActual() async => throw Exception('boom');

  @override
  Future<SesionModel> renovarSesion() async => throw Exception('boom');

  @override
  SesionModel? sesionEnElCliente() => throw Exception('boom');

  @override
  Future<void> cerrarSesion(String accessToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> revocarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> reenviarVerificacion(String email) async => throw Exception('boom');

  @override
  Stream<void> get erroresVerificacionEmail => const Stream.empty();

  @override
  Stream<void> get verificacionesExitosas => const Stream.empty();

  @override
  Future<void> solicitarRecuperacionPassword(String email) async => throw Exception('boom');
}

/// Remoto que "recuerda" una sesión persistida por el proveedor (como supabase_flutter tras
/// reiniciar la app), o que falla al consultarla.
final class _RemoteConSesionRecordada
    with RemotoSinSesionDeslizante
    implements AuthRemoteDataSource {
  _RemoteConSesionRecordada({this.recordada, this.falla});

  final SesionModel? recordada;
  final AuthRemoteException? falla;

  @override
  Future<SesionModel?> obtenerSesionActual() async {
    if (falla != null) throw falla!;
    return recordada;
  }

  @override
  SesionModel? sesionEnElCliente() => recordada;

  @override
  Future<SesionModel> iniciarSesion({required String email, required String password}) async {
    if (falla != null) throw falla!;
    throw UnimplementedError();
  }

  @override
  Future<SesionModel?> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required String terminosVersion,
  }) => throw UnimplementedError();

  @override
  Future<void> cerrarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> revocarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> reenviarVerificacion(String email) => throw UnimplementedError();

  @override
  Stream<void> get erroresVerificacionEmail => const Stream.empty();

  @override
  Stream<void> get verificacionesExitosas => const Stream.empty();

  @override
  Future<void> solicitarRecuperacionPassword(String email) => throw UnimplementedError();
}

/// Remoto que devuelve una única excepción fija en `registrar` — para probar cómo el repositorio
/// traduce casos que el fake en memoria no modela (p. ej. contraseña débil).
final class _RemoteQueLanzaEnRegistrar
    with RemotoSinSesionDeslizante
    implements AuthRemoteDataSource {
  _RemoteQueLanzaEnRegistrar(this.excepcion);

  final AuthRemoteException excepcion;

  @override
  Future<SesionModel> iniciarSesion({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<SesionModel?> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required String terminosVersion,
  }) async => throw excepcion;

  @override
  Future<SesionModel?> obtenerSesionActual() => throw UnimplementedError();

  @override
  SesionModel? sesionEnElCliente() => throw UnimplementedError();

  @override
  Future<void> cerrarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> revocarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> reenviarVerificacion(String email) => throw UnimplementedError();

  @override
  Stream<void> get erroresVerificacionEmail => const Stream.empty();

  @override
  Stream<void> get verificacionesExitosas => const Stream.empty();

  @override
  Future<void> solicitarRecuperacionPassword(String email) => throw UnimplementedError();
}

/// Remoto en memoria cuyo cliente ya renovó el JWT del login (como hace `supabase_flutter` con
/// `autoRefreshToken`): [sesionEnElCliente] devuelve [vigente], o lanza [falla]. Refrescar por red
/// ([obtenerSesionActual]) no responde nunca: el logout no puede depender de eso.
final class _RemoteConTokenRenovado with RemotoSinSesionDeslizante implements AuthRemoteDataSource {
  _RemoteConTokenRenovado(this.interno);

  final AuthRemoteDataSourceEnMemoria interno;
  SesionModel? vigente;
  AuthRemoteException? falla;
  int refrescos = 0;

  @override
  SesionModel? sesionEnElCliente() {
    if (falla != null) throw falla!;
    return vigente;
  }

  @override
  Future<SesionModel?> obtenerSesionActual() {
    refrescos++;
    return Completer<SesionModel?>().future;
  }

  @override
  Future<SesionModel> iniciarSesion({required String email, required String password}) =>
      interno.iniciarSesion(email: email, password: password);

  @override
  Future<SesionModel?> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required String terminosVersion,
  }) => interno.registrar(
    nombre: nombre,
    apellido: apellido,
    cedula: cedula,
    email: email,
    password: password,
    terminosVersion: terminosVersion,
  );

  @override
  Future<void> cerrarSesion(String accessToken) => interno.cerrarSesion(accessToken);

  @override
  Future<void> revocarSesion(String accessToken) => interno.revocarSesion(accessToken);

  @override
  Future<void> reenviarVerificacion(String email) => interno.reenviarVerificacion(email);

  @override
  Stream<void> get erroresVerificacionEmail => interno.erroresVerificacionEmail;

  @override
  Stream<void> get verificacionesExitosas => interno.verificacionesExitosas;

  @override
  Future<void> solicitarRecuperacionPassword(String email) =>
      interno.solicitarRecuperacionPassword(email);
}

/// Remoto cuyo [renovarSesion] falla con un error genuino del servidor (ni offline ni
/// revocada) — para "Escenario: refresh fallido" (HU-AUTH-007, issue #60), distinto de
/// [SinConexionException] y de [SesionRevocadaException], ya cubiertos aparte.
final class _RemoteQueFallaAlRenovar
    with RemotoSinSesionDeslizante
    implements AuthRemoteDataSource {
  _RemoteQueFallaAlRenovar(this.interno, this.falla);

  final AuthRemoteDataSourceEnMemoria interno;
  final AuthRemoteException falla;

  @override
  Future<SesionModel> renovarSesion() async => throw falla;

  @override
  Future<SesionModel> iniciarSesion({required String email, required String password}) =>
      interno.iniciarSesion(email: email, password: password);

  @override
  Future<SesionModel?> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required String terminosVersion,
  }) => throw UnimplementedError();

  @override
  Future<SesionModel?> obtenerSesionActual() => throw UnimplementedError();

  @override
  SesionModel? sesionEnElCliente() => throw UnimplementedError();

  @override
  Future<void> cerrarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> revocarSesion(String accessToken) => throw UnimplementedError();

  @override
  Future<void> reenviarVerificacion(String email) => throw UnimplementedError();

  @override
  Stream<void> get erroresVerificacionEmail => const Stream.empty();

  @override
  Stream<void> get verificacionesExitosas => const Stream.empty();

  @override
  Future<void> solicitarRecuperacionPassword(String email) => throw UnimplementedError();
}

void main() {
  late AuthRemoteDataSourceEnMemoria remote;
  late AuthLocalDataSourceEnMemoria local;
  late AuthRepositoryImpl repository;

  setUp(() {
    remote = AuthRemoteDataSourceEnMemoria(
      credenciales: const {'ana@example.com': 'secreto123', 'beto@example.com': 'secreto123'},
      ahora: () => DateTime.utc(2026, 9, 1, 12),
    );
    local = AuthLocalDataSourceEnMemoria();
    repository = AuthRepositoryImpl(remote, local, logger: loggerMudo());
  });

  group('AuthRepositoryImpl.iniciarSesion', () {
    group('dado que las credenciales son válidas', () {
      test('cuando inicia sesión, devuelve la Sesion y la persiste localmente', () async {
        final resultado = await repository.iniciarSesion(
          email: 'ana@example.com',
          password: 'secreto123',
        );

        expect(resultado.isRight(), isTrue);
        final sesion = resultado.getOrElse(() => throw StateError('esperaba Right'));
        expect(sesion.runtimeType, Sesion, reason: 'el dominio recibe entidades, no modelos');
        expect(sesion.email, 'ana@example.com');
        expect(sesion.estaVigente(ahora: DateTime.utc(2026, 9, 1, 12, 30)), isTrue);
        expect((await local.leerSesion())?.toEntity(), sesion);
      });
    });

    group('dado que las credenciales son inválidas', () {
      test('cuando inicia sesión, devuelve FailureCredencialesInvalidas y no persiste', () async {
        final resultado = await repository.iniciarSesion(
          email: 'ana@example.com',
          password: 'otra',
        );

        expect(resultado, const Left<Failure, Sesion>(FailureCredencialesInvalidas()));
        expect(await local.leerSesion(), isNull);
      });
    });

    group('dado que no hay conexión', () {
      test('cuando inicia sesión, devuelve FailureSinConexion', () async {
        remote.simularSinConexion = true;

        final resultado = await repository.iniciarSesion(
          email: 'ana@example.com',
          password: 'secreto123',
        );

        expect(resultado, const Left<Failure, Sesion>(FailureSinConexion()));
      });
    });

    group('dado que el data source falla de otra forma', () {
      test('cuando lanza algo no tipado, devuelve FailureInesperado y no persiste', () async {
        final repo = AuthRepositoryImpl(
          _RemoteQueLanzaExcepcionGenerica(),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repo.iniciarSesion(
          email: 'ana@example.com',
          password: 'secreto123',
        );

        expect(resultado.fold((f) => f, (_) => null), isA<FailureInesperado>());
        expect(await local.leerSesion(), isNull);
      });

      test('un ServidorException con mensaje llega como FailureServidor con ese mensaje', () async {
        final repo = AuthRepositoryImpl(
          _RemoteConSesionRecordada(falla: const ServidorException(mensaje: 'No se completó')),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repo.iniciarSesion(
          email: 'ana@example.com',
          password: 'secreto123',
        );

        expect(resultado, const Left<Failure, Sesion>(FailureServidor(mensaje: 'No se completó')));
      });
    });
  });

  group('AuthRepositoryImpl.solicitarRecuperacionPassword', () {
    test('dado un email registrado, cuando solicita, devuelve Right(unit)', () async {
      final resultado = await repository.solicitarRecuperacionPassword(email: 'ana@example.com');

      expect(resultado, const Right<Failure, Unit>(unit));
      expect(remote.solicitudesRecuperacionPorEmail['ana@example.com'], 1);
    });

    test('dado un email no registrado, cuando solicita, devuelve Right(unit) igual — '
        'anti-enumeración', () async {
      final resultado = await repository.solicitarRecuperacionPassword(
        email: 'noexiste@example.com',
      );

      expect(resultado, const Right<Failure, Unit>(unit));
    });

    test('dado que el proveedor rechaza por rate limit (429), devuelve Right(unit) igual — no '
        'revela el límite', () async {
      remote.fallaAlSolicitarRecuperacion = const ServidorException(
        status: 429,
        mensaje: 'Demasiados intentos. Esperá unos minutos y volvé a probar.',
      );

      final resultado = await repository.solicitarRecuperacionPassword(email: 'ana@example.com');

      expect(resultado, const Right<Failure, Unit>(unit));
    });

    test('dado que el proveedor falla por un error genérico del servidor (no rate limit), '
        'devuelve la falla visible en vez de enmascararla', () async {
      remote.fallaAlSolicitarRecuperacion = const ServidorException(status: 500);

      final resultado = await repository.solicitarRecuperacionPassword(email: 'ana@example.com');

      // Sin texto propio: la falla trae el genérico y cada pantalla compone el suyo (#542).
      expect(resultado, const Left<Failure, Unit>(FailureServidor(status: 500)));
    });

    test('dado que no hay conexión, devuelve FailureSinConexion', () async {
      remote.simularSinConexion = true;

      final resultado = await repository.solicitarRecuperacionPassword(email: 'ana@example.com');

      expect(resultado, const Left<Failure, Unit>(FailureSinConexion()));
    });

    test('cuando el data source lanza algo no tipado, devuelve FailureInesperado', () async {
      final repo = AuthRepositoryImpl(
        _RemoteQueLanzaExcepcionGenerica(),
        local,
        logger: loggerMudo(),
      );

      final resultado = await repo.solicitarRecuperacionPassword(email: 'ana@example.com');

      expect(resultado.fold((f) => f, (_) => null), isA<FailureInesperado>());
    });
  });

  group('AuthRepositoryImpl.registrar', () {
    group('dado un email nuevo', () {
      test('cuando registra, devuelve la Sesion, la persiste localmente y guarda el perfil en el '
          'fake remoto', () async {
        final resultado = await repository.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        expect(resultado.isRight(), isTrue);
        final r = resultado.getOrElse(() => throw StateError('esperaba Right'));
        expect(r.requiereVerificacion, isFalse);
        final sesion = r.sesion!;
        expect(sesion.runtimeType, Sesion, reason: 'el dominio recibe entidades, no modelos');
        expect(sesion.email, 'bruno@example.com');
        expect((await local.leerSesion())?.toEntity(), sesion);
        expect(
          remote.usuariosRegistrados['bruno@example.com'],
          Usuario(
            id: sesion.usuarioId,
            nombre: 'Bruno',
            apellido: 'Díaz',
            cedula: '12345678',
            email: 'bruno@example.com',
          ),
        );
      });

      test('cuando registra y luego inicia sesión, entra con esas credenciales', () async {
        await repository.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        final resultado = await repository.iniciarSesion(
          email: 'bruno@example.com',
          password: 'Secreto123',
        );

        expect(resultado.isRight(), isTrue);
      });
    });

    group('dado un email ya registrado', () {
      test('cuando registra, devuelve FailureEmailYaRegistrado y no persiste', () async {
        final resultado = await repository.registrar(
          nombre: 'Ana',
          apellido: 'Pérez',
          cedula: '12345678',
          email: 'ana@example.com',
          password: 'OtraSecreta1',
          terminosVersion: 'v1',
        );

        expect(resultado, const Left<Failure, ResultadoRegistro>(FailureEmailYaRegistrado()));
        expect(await local.leerSesion(), isNull);
      });
    });

    group('dado que no hay conexión', () {
      test('cuando registra, devuelve FailureSinConexion', () async {
        remote.simularSinConexion = true;

        final resultado = await repository.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        expect(resultado, const Left<Failure, ResultadoRegistro>(FailureSinConexion()));
      });
    });

    group('dado que falta verificar el email (Confirm email activo)', () {
      test('cuando registra, devuelve ResultadoRegistro sin sesión y no persiste', () async {
        final remotePendiente = AuthRemoteDataSourceEnMemoria(
          credenciales: const {},
          requiereVerificacionAlRegistrar: true,
        );
        final repositoryPendiente = AuthRepositoryImpl(
          remotePendiente,
          local,
          logger: loggerMudo(),
        );

        final resultado = await repositoryPendiente.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        expect(resultado.isRight(), isTrue);
        final r = resultado.getOrElse(() => throw StateError('esperaba Right'));
        expect(r.requiereVerificacion, isTrue);
        expect(r.sesion, isNull);
        expect(r.email, 'bruno@example.com');
        expect(await local.leerSesion(), isNull);
      });

      test('cuando intenta entrar antes de confirmar, devuelve FailureServidor; después de '
          'confirmarEmail, entra normal', () async {
        final remotePendiente = AuthRemoteDataSourceEnMemoria(
          credenciales: const {},
          requiereVerificacionAlRegistrar: true,
        );
        final repositoryPendiente = AuthRepositoryImpl(
          remotePendiente,
          local,
          logger: loggerMudo(),
        );
        await repositoryPendiente.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        final antes = await repositoryPendiente.iniciarSesion(
          email: 'bruno@example.com',
          password: 'Secreto123',
        );
        expect(antes, const Left<Failure, Sesion>(FailureEmailNoVerificado()));

        remotePendiente.confirmarEmail('bruno@example.com');

        final despues = await repositoryPendiente.iniciarSesion(
          email: 'bruno@example.com',
          password: 'Secreto123',
        );
        expect(despues.isRight(), isTrue);
      });
    });

    group('dado que la contraseña es débil', () {
      test('cuando registra, devuelve FailureValidacion con el error en password', () async {
        final repositorioRoto = AuthRepositoryImpl(
          _RemoteQueLanzaEnRegistrar(const PasswordDebilException()),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repositorioRoto.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'debil',
          terminosVersion: 'v1',
        );

        expect(
          resultado,
          const Left<Failure, ResultadoRegistro>(
            FailureValidacion(campos: {'password': 'La contraseña es demasiado débil.'}),
          ),
        );
      });
    });

    group('dado que el servidor rechaza la contraseña por larga (72 bytes)', () {
      test(
        'cuando registra, devuelve FailureValidacion con el texto del tope en password',
        () async {
          final repositorioRoto = AuthRepositoryImpl(
            _RemoteQueLanzaEnRegistrar(const PasswordDemasiadoLargaException()),
            local,
            logger: loggerMudo(),
          );

          final resultado = await repositorioRoto.registrar(
            nombre: 'Bruno',
            apellido: 'Díaz',
            cedula: '12345678',
            email: 'bruno@example.com',
            password: 'Aa1${'x' * 80}',
            terminosVersion: 'v1',
          );

          expect(
            resultado,
            const Left<Failure, ResultadoRegistro>(
              FailureValidacion(campos: {'password': 'Es demasiado larga. Acortala.'}),
            ),
          );
        },
      );
    });

    group('dado un error inesperado del data source', () {
      test('cuando registra, devuelve FailureInesperado en vez de dejarla escapar', () async {
        final repositorioRoto = AuthRepositoryImpl(
          _RemoteQueLanzaExcepcionGenerica(),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repositorioRoto.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        expect(resultado.isLeft(), isTrue);
        final failure = resultado.swap().getOrElse(() => throw StateError('esperaba Left'));
        expect(failure, isA<FailureInesperado>());
      });
    });

    // "Edge - fallo intermitente del backend" (HU-AUTH-001, issue #90): el repositorio solo
    // propaga el status — el mensaje accionable de la HU lo arma RegistroPage (mismo patrón que
    // "sin conexión"), no el repositorio.
    group('dado que el servidor responde con un 5xx', () {
      test('cuando registra, devuelve FailureServidor con ese status', () async {
        final repositorioRoto = AuthRepositoryImpl(
          _RemoteQueLanzaEnRegistrar(const ServidorException(status: 503)),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repositorioRoto.registrar(
          nombre: 'Bruno',
          apellido: 'Díaz',
          cedula: '12345678',
          email: 'bruno@example.com',
          password: 'Secreto123',
          terminosVersion: 'v1',
        );

        expect(resultado, const Left<Failure, ResultadoRegistro>(FailureServidor(status: 503)));
      });
    });
  });

  group('AuthRepositoryImpl.sesionActual', () {
    test('cuando no hubo login, devuelve Right(null)', () async {
      expect(await repository.sesionActual(), const Right<Failure, Sesion?>(null));
    });

    test(
      'sin sesión local pero con una recordada por el proveedor, la restaura y la persiste',
      () async {
        final recordada = SesionModel(
          usuarioId: '01920000-0000-7000-8000-000000000009',
          email: 'ana@example.com',
          accessToken: 'jwt-restaurado',
          expiraEn: DateTime.utc(2026, 9, 1, 13),
        );
        final repo = AuthRepositoryImpl(
          _RemoteConSesionRecordada(recordada: recordada),
          local,
          logger: loggerMudo(),
        );

        final resultado = await repo.sesionActual();

        expect(resultado.getOrElse(() => null), recordada.toEntity());
        expect(await local.leerSesion(), recordada);
      },
    );

    test(
      'si el proveedor no puede restaurarla (sin red), arranca deslogueado sin Failure',
      () async {
        final repo = AuthRepositoryImpl(
          _RemoteConSesionRecordada(falla: const SinConexionException()),
          local,
          logger: loggerMudo(),
        );

        expect(await repo.sesionActual(), const Right<Failure, Sesion?>(null));
      },
    );

    test('si leer la sesión explota, devuelve FailureInesperado', () async {
      final repo = AuthRepositoryImpl(
        _RemoteQueLanzaExcepcionGenerica(),
        local,
        logger: loggerMudo(),
      );

      final resultado = await repo.sesionActual();

      expect(resultado.fold((f) => f, (_) => null), isA<FailureInesperado>());
    });

    test('cuando hubo login, devuelve la sesión guardada', () async {
      await repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123');

      final resultado = await repository.sesionActual();

      expect(resultado.getOrElse(() => null)?.email, 'ana@example.com');
    });
  });

  group('AuthRepositoryImpl.cerrarSesion', () {
    setUp(() async {
      await repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
    });

    test('cuando hay conexión, cierra remoto y borra la sesión local', () async {
      final resultado = await repository.cerrarSesion();

      expect(
        resultado,
        const Right<Failure, ResultadoCierreSesion>(ResultadoCierreSesion.completo),
      );
      expect(remote.llamadasCerrarSesion, 1);
      expect(await local.leerSesion(), isNull);
    });

    test('cuando no hay conexión, borra la sesión local y deja la revocación pendiente', () async {
      remote.simularSinConexion = true;

      final resultado = await repository.cerrarSesion();

      expect(
        resultado,
        const Right<Failure, ResultadoCierreSesion>(ResultadoCierreSesion.revocacionPendiente),
      );
      expect(await local.leerSesion(), isNull);
    });

    test(
      'dado una revocación pendiente, cuando vuelve la red, la reintenta una sola vez',
      () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();

        expect(
          await repository.reintentarRevocacionPendiente(),
          const Left<Failure, Unit>(FailureSinConexion()),
          reason: 'sin red sigue pendiente',
        );

        remote.simularSinConexion = false;
        expect(await repository.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
        expect(await repository.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));

        expect(remote.revocaciones, hasLength(1), reason: 'una sola revocación, por el token');
      },
    );

    test('sin revocación pendiente, reintentar no llama al remoto', () async {
      expect(await repository.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
      expect(remote.revocaciones, isEmpty);
    });

    group('la revocación pendiente se guarda en el almacén seguro (#854)', () {
      late AlmacenSeguroEnMemoria almacen;
      late String tokenDeAna;

      AuthRepositoryImpl repositorioConAlmacen({
        AuthRemoteDataSource? remoto,
        AlmacenSeguro? elAlmacen,
      }) => AuthRepositoryImpl(
        remoto ?? remote,
        local,
        revocacionPendiente: RevocacionPendienteRepositoryImpl(
          elAlmacen ?? almacen,
          logger: loggerMudo(),
        ),
        logger: loggerMudo(),
      );

      setUp(() async {
        almacen = AlmacenSeguroEnMemoria();
        repository = repositorioConAlmacen();
        await repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
        tokenDeAna = (await local.leerSesion())!.accessToken;
      });

      test('dado un cierre sin señal, queda guardada y el cierre completo no la guarda', () async {
        await repository.cerrarSesion();
        expect(almacen.contenido, isEmpty, reason: 'con señal no queda nada pendiente');

        await repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
        remote.simularSinConexion = true;
        await repository.cerrarSesion();

        expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
      });

      test('dado que se cerró la app con el cierre pendiente, cuando vuelve la señal, la app '
          'nueva la revoca con el token guardado y la borra', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();

        final reabierta = repositorioConAlmacen();
        remote.simularSinConexion = false;
        expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));

        expect(remote.revocaciones, [tokenDeAna]);
        expect(almacen.contenido, isEmpty, reason: 'si salió bien, se borra la pendiente');
        expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
        expect(remote.revocaciones, hasLength(1), reason: 'no se revoca dos veces');
      });

      test(
        'dado que sigue sin señal, la pendiente queda guardada para el próximo intento',
        () async {
          remote.simularSinConexion = true;
          await repository.cerrarSesion();

          final reabierta = repositorioConAlmacen();
          expect(
            await reabierta.reintentarRevocacionPendiente(),
            const Left<Failure, Unit>(FailureSinConexion()),
          );
          expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);

          remote.simularSinConexion = false;
          await reabierta.reintentarRevocacionPendiente();
          expect(remote.revocaciones, [tokenDeAna]);
          expect(almacen.contenido, isEmpty);
        },
      );

      test(
        'si el servidor rechaza el token (vencido), se borra: reintentar no cambia nada',
        () async {
          remote.simularSinConexion = true;
          await repository.cerrarSesion();
          remote.simularSinConexion = false;
          remote.tokensVencidos.add(tokenDeAna);

          final reabierta = repositorioConAlmacen();
          expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));

          expect(remote.revocaciones, isEmpty);
          expect(almacen.contenido, isEmpty);
        },
      );

      test('si se corta la señal justo al revocar, sigue guardada', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;
        remote.fallaAlRevocar = const SinConexionException();

        final reabierta = repositorioConAlmacen();
        expect(
          await reabierta.reintentarRevocacionPendiente(),
          const Left<Failure, Unit>(FailureSinConexion()),
        );

        expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
      });

      test(
        'dos disparos a la vez (volvió la señal y entró la persona) revocan una sola vez',
        () async {
          remote.simularSinConexion = true;
          await repository.cerrarSesion();
          remote.simularSinConexion = false;

          final reabierta = repositorioConAlmacen();
          final resultados = await Future.wait([
            reabierta.reintentarRevocacionPendiente(),
            reabierta.reintentarRevocacionPendiente(),
            reabierta.reintentarRevocacionPendiente(),
          ]);

          expect(resultados, everyElement(const Right<Failure, Unit>(unit)));
          expect(remote.revocaciones, [tokenDeAna]);
          expect(almacen.contenido, isEmpty);
        },
      );

      test('dado que el almacén no deja escribir, el cierre sigue andando y la revocación sale '
          'mientras la app corre', () async {
        final roto = AlmacenSeguroEnMemoria()..simularFalla = true;
        final sinAlmacen = repositorioConAlmacen(elAlmacen: roto);

        remote.simularSinConexion = true;
        expect(
          await sinAlmacen.cerrarSesion(),
          const Right<Failure, ResultadoCierreSesion>(ResultadoCierreSesion.revocacionPendiente),
        );
        expect(await local.leerSesion(), isNull);

        remote.simularSinConexion = false;
        expect(await sinAlmacen.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
        expect(remote.revocaciones, [tokenDeAna]);
      });

      test('un cierre sin señal nuevo mientras se revoca el anterior no se pierde', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;

        final reabierta = repositorioConAlmacen();
        final enVuelo = reabierta.reintentarRevocacionPendiente();
        await reabierta.iniciarSesion(email: 'beto@example.com', password: 'secreto123');
        remote.simularSinConexion = true;
        await reabierta.cerrarSesion();
        await enVuelo;

        expect(almacen.contenido.keys, [
          ClaveSegura.revocacionPendiente,
        ], reason: 'la pendiente nueva sigue guardada');
        remote.simularSinConexion = false;
        await reabierta.reintentarRevocacionPendiente();
        expect(remote.revocaciones, hasLength(2), reason: 'las dos sesiones se revocan');
        expect(almacen.contenido, isEmpty);
      });

      test('dos cierres sin señal de cuentas distintas dejan dos pendientes, y las dos salen '
          '(#856, P3)', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;
        await repository.iniciarSesion(email: 'beto@example.com', password: 'secreto123');
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        final guardadas = await RevocacionPendienteRepositoryImpl(
          almacen,
          logger: loggerMudo(),
        ).leer();
        expect(guardadas, hasLength(2), reason: 'la segunda no pisa a la primera');

        final reabierta = repositorioConAlmacen();
        remote.simularSinConexion = false;
        expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));

        expect(remote.revocaciones, hasLength(2));
        expect(remote.revocaciones, contains(tokenDeAna));
        expect(almacen.contenido, isEmpty);
      });

      test('con dos pendientes, si una sale y la otra falla un rato, queda solo la que falló '
          '(#856)', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;
        await repository.iniciarSesion(email: 'beto@example.com', password: 'secreto123');
        final tokenDeBeto = (await local.leerSesion())!.accessToken;
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;
        remote.fallasPorToken[tokenDeBeto] = const ServidorException(status: 503);

        final reabierta = repositorioConAlmacen();
        expect(
          await reabierta.reintentarRevocacionPendiente(),
          const Left<Failure, Unit>(FailureServidor(status: 503)),
        );
        expect(remote.revocaciones, [tokenDeAna]);
        final quedan = await RevocacionPendienteRepositoryImpl(
          almacen,
          logger: loggerMudo(),
        ).leer();
        expect(quedan!.map((p) => p.accessToken), [tokenDeBeto]);

        remote.fallasPorToken.clear();
        expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
        expect(remote.revocaciones, [tokenDeAna, tokenDeBeto]);
        expect(almacen.contenido, isEmpty);
      });

      group('qué errores del servidor borran la pendiente y cuáles la conservan (#856, P2)', () {
        Future<void> conPendiente() async {
          remote.simularSinConexion = true;
          await repository.cerrarSesion();
          remote.simularSinConexion = false;
        }

        for (final status in [401, 403, 404]) {
          test('un $status rechaza el token: se borra y no se vuelve a intentar', () async {
            await conPendiente();
            remote.fallaAlRevocar = ServidorException(status: status);

            final reabierta = repositorioConAlmacen();
            expect(
              await reabierta.reintentarRevocacionPendiente(),
              const Right<Failure, Unit>(unit),
            );

            expect(almacen.contenido, isEmpty);
          });
        }

        for (final status in [429, 500, 502, 503, 504]) {
          test('un $status es pasajero: se conserva y se reintenta', () async {
            await conPendiente();
            remote.fallaAlRevocar = ServidorException(status: status);

            final reabierta = repositorioConAlmacen();
            expect(
              await reabierta.reintentarRevocacionPendiente(),
              Left<Failure, Unit>(FailureServidor(status: status)),
            );
            expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);

            remote.fallaAlRevocar = null;
            expect(
              await reabierta.reintentarRevocacionPendiente(),
              const Right<Failure, Unit>(unit),
            );
            expect(remote.revocaciones, [tokenDeAna]);
            expect(almacen.contenido, isEmpty);
          });
        }

        test('un error que no es del servidor (algo no previsto) también se conserva', () async {
          await conPendiente();
          remote.fallaAlRevocar = StateError('raro');

          final reabierta = repositorioConAlmacen();
          expect(
            await reabierta.reintentarRevocacionPendiente(),
            const Left<Failure, Unit>(FailureServidor()),
          );
          expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
        });
      });

      test('dado que el almacén falló al leer, no se da por leído: la próxima vez la pendiente '
          'guardada sale (#856, P4)', () async {
        remote.simularSinConexion = true;
        await repository.cerrarSesion();
        remote.simularSinConexion = false;

        final pendientes = RevocacionPendienteEnMemoria([
          RevocacionPendiente(usuarioId: 'u', accessToken: tokenDeAna),
        ])..fallaAlLeer = true;
        final reabierta = AuthRepositoryImpl(
          remote,
          local,
          revocacionPendiente: pendientes,
          logger: loggerMudo(),
        );
        expect(
          await reabierta.reintentarRevocacionPendiente(),
          const Left<Failure, Unit>(FailureAlmacenSeguro()),
          reason: 'no se pudo ver si hay pendientes: «sin nada» sería mentira',
        );
        expect(remote.revocaciones, isEmpty);

        pendientes.fallaAlLeer = false;
        expect(await reabierta.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
        expect(remote.revocaciones, [tokenDeAna]);
      });
    });

    group('con el JWT del login ya renovado por el cliente (#102)', () {
      late _RemoteConTokenRenovado renovado;
      late AuthRepositoryImpl conRenovado;
      late SesionModel delLogin;

      setUp(() async {
        renovado = _RemoteConTokenRenovado(remote);
        conRenovado = AuthRepositoryImpl(renovado, local, logger: loggerMudo());
        await conRenovado.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
        delLogin = (await local.leerSesion())!;
        renovado.vigente = SesionModel(
          usuarioId: delLogin.usuarioId,
          email: delLogin.email,
          accessToken: 'token-renovado',
          expiraEn: DateTime.utc(2026, 9, 1, 13),
        );
      });

      Future<void> cerrarSinRedYVolverLaRed() async {
        remote.simularSinConexion = true;
        await conRenovado.cerrarSesion();
        remote.simularSinConexion = false;
        await conRenovado.reintentarRevocacionPendiente();
      }

      test(
        'dado un logout sin red, la revocación pendiente usa el token vigente, no el del login',
        () async {
          await cerrarSinRedYVolverLaRed();

          expect(remote.revocaciones, ['token-renovado']);
        },
      );

      test('dado un remoto que no responde al refrescar, el logout no lo espera: lee el token del '
          'cliente sin tocar la red (revisión de #107)', () async {
        remote.simularSinConexion = true;

        final resultado = await conRenovado.cerrarSesion().timeout(const Duration(seconds: 1));

        expect(resultado.isRight(), isTrue);
        expect(renovado.refrescos, 0);
      });

      test('dado que el cliente no puede dar su sesión, usa el token guardado', () async {
        renovado.falla = const SinConexionException();

        await cerrarSinRedYVolverLaRed();

        expect(remote.revocaciones, [delLogin.accessToken]);
      });

      test(
        'dado que el cliente tiene la sesión de otro usuario, no la toca: usa la guardada',
        () async {
          renovado.vigente = SesionModel(
            usuarioId: 'otro',
            email: 'otro@example.com',
            accessToken: 'token-de-otro',
            expiraEn: DateTime.utc(2026, 9, 1, 13),
          );

          await cerrarSinRedYVolverLaRed();

          expect(remote.revocaciones, [delLogin.accessToken]);
        },
      );
    });
  });

  group('AuthRepositoryImpl.confirmarPassword (HU-AUTH-009, revisión del PR #130, N3)', () {
    late String idDeAna;
    late Sesion restaurada;

    setUp(() async {
      idDeAna = (await remote.iniciarSesion(
        email: 'ana@example.com',
        password: 'secreto123',
      )).usuarioId;
      // La del arranque: su JWT ya venció, el servidor lo rechaza.
      restaurada = Sesion(
        usuarioId: idDeAna,
        email: 'ana@example.com',
        accessToken: 'token-del-arranque',
        expiraEn: DateTime.utc(2026, 9, 30),
      );
      remote.tokensVencidos.add('token-del-arranque');
    });

    /// El cliente del proveedor renovó el JWT de esa misma sesión mientras tanto.
    void clienteRenovado() => remote.enElCliente = SesionModel(
      usuarioId: idDeAna,
      email: 'ana@example.com',
      accessToken: 'token-renovado-por-el-cliente',
      expiraEn: DateTime.utc(2026, 9, 30),
    );

    test('revoca el token vigente del cliente, tomado antes del login: ni el vencido del arranque '
        'ni el de la sesión nueva', () async {
      clienteRenovado();

      final resultado = await repository.confirmarPassword(
        sesion: restaurada,
        password: 'secreto123',
      );
      await pumpEventQueue();

      final nueva = resultado.getOrElse(() => throw StateError('debía entrar'));
      expect(nueva.usuarioId, idDeAna);
      expect((await local.leerSesion())?.accessToken, nueva.accessToken, reason: 'queda guardada');
      expect(remote.revocaciones, ['token-renovado-por-el-cliente']);
      expect(remote.revocaciones, isNot(contains(nueva.accessToken)));
      expect(remote.llamadasCerrarSesion, 0, reason: 'la sesión nueva del cliente sigue');
    });

    test(
      'si el servidor rechaza la revocación (JWT vencido), confirma igual y deja un warn',
      () async {
        final salida = _SalidaEnMemoria();
        final repo = AuthRepositoryImpl(remote, local, logger: AppLogger(output: salida));

        final resultado = await repo.confirmarPassword(sesion: restaurada, password: 'secreto123');
        await pumpEventQueue();

        expect(resultado.isRight(), isTrue);
        expect(remote.revocaciones, isEmpty, reason: 'el fake rechaza el token vencido');
        expect(
          salida.lineas,
          anyElement(startsWith('[WARN][AUTH][SESION_REEMPLAZADA_REVOCACION_FAIL]')),
        );
      },
    );

    test('si la revocación lanza algo no tipado, confirma igual', () async {
      clienteRenovado();
      remote.fallaAlRevocar = const FormatException('inesperado');

      final resultado = await repository.confirmarPassword(
        sesion: restaurada,
        password: 'secreto123',
      );
      await pumpEventQueue();

      expect(resultado.isRight(), isTrue);
      expect(remote.revocaciones, isEmpty);
    });

    test('con la contraseña incorrecta no entra ni revoca nada', () async {
      clienteRenovado();

      final resultado = await repository.confirmarPassword(sesion: restaurada, password: 'otra');
      await pumpEventQueue();

      expect(resultado, const Left<Failure, Sesion>(FailureCredencialesInvalidas()));
      expect(remote.revocaciones, isEmpty);
    });
  });

  group('AuthRepositoryImpl.reenviarVerificacion', () {
    test('cuando reenvía, delega en el remoto y devuelve Right(unit)', () async {
      final resultado = await repository.reenviarVerificacion(email: 'ana@example.com');

      expect(resultado, const Right<Failure, Unit>(unit));
      expect(remote.reenviosPorEmail['ana@example.com'], 1);
    });

    test(
      'cuando el remoto rechaza por rate limit, devuelve FailureServidor con ese mensaje',
      () async {
        remote.fallaAlReenviar = const ServidorException(
          mensaje: 'Demasiados intentos. Esperá unos minutos y volvé a probar.',
        );

        final resultado = await repository.reenviarVerificacion(email: 'ana@example.com');

        expect(
          resultado,
          const Left<Failure, Unit>(
            FailureServidor(mensaje: 'Demasiados intentos. Esperá unos minutos y volvé a probar.'),
          ),
        );
      },
    );

    test('cuando el data source lanza algo no tipado, devuelve FailureInesperado', () async {
      final repo = AuthRepositoryImpl(
        _RemoteQueLanzaExcepcionGenerica(),
        local,
        logger: loggerMudo(),
      );

      final resultado = await repo.reenviarVerificacion(email: 'ana@example.com');

      expect(resultado.fold((f) => f, (_) => null), isA<FailureInesperado>());
    });
  });

  group('AuthRepositoryImpl — el servidor no manda correos a la dirección (#353)', () {
    // 400 `email_address_invalid`: llega al campo del email con un aviso que dice qué hacer, igual
    // en las cuatro pantallas, y no es un error general ni una falla del servidor.
    const aviso = FailureValidacion(
      campos: {'email': 'Revisá el email: no podemos mandar correos a esa dirección.'},
    );

    test('al registrar, devuelve FailureValidacion en el campo email', () async {
      final repo = AuthRepositoryImpl(
        _RemoteQueLanzaEnRegistrar(const EmailInvalidoException()),
        local,
        logger: loggerMudo(),
      );

      final resultado = await repo.registrar(
        nombre: 'Lucía',
        apellido: 'Silva',
        cedula: '12345678',
        email: 'lucia@gmial.com',
        password: 'Secreto123',
        terminosVersion: 'v1',
      );

      expect(resultado, const Left<Failure, ResultadoRegistro>(aviso));
    });

    test('al reenviar la verificación, devuelve FailureValidacion en el campo email', () async {
      remote.fallaAlReenviar = const EmailInvalidoException();

      final resultado = await repository.reenviarVerificacion(email: 'lucia@gmial.com');

      expect(resultado, const Left<Failure, Unit>(aviso));
    });

    // HU-AUTH-004 «nunca debe revelar si el email existe» (#363): el servidor rechaza la dirección
    // solo al armar el correo, o sea solo si la cuenta existe; mostrarlo la distinguiría de una que
    // no existe. Vuelve como el éxito de siempre.
    test('al pedir la recuperación, vuelve como éxito (no revela que la cuenta existe)', () async {
      remote.fallaAlSolicitarRecuperacion = const EmailInvalidoException();

      final resultado = await repository.solicitarRecuperacionPassword(email: 'lucia@gmial.com');

      expect(resultado, const Right<Failure, Unit>(unit));
    });

    test('al pedir la recuperación, el rechazo deja un warn sin el correo', () async {
      remote.fallaAlSolicitarRecuperacion = const EmailInvalidoException();
      final salida = _SalidaEnMemoria();
      final repo = AuthRepositoryImpl(remote, local, logger: AppLogger(output: salida));

      await repo.solicitarRecuperacionPassword(email: 'lucia@gmial.com');

      expect(
        salida.lineas,
        anyElement(startsWith('[WARN][AUTH][RECUPERACION_EMAIL_RECHAZADO]')),
        reason: 'queda registrado que el servidor rechazó la dirección',
      );
      expect(salida.lineas.join('\n'), isNot(contains('lucia')));
      expect(salida.lineas.join('\n'), isNot(contains('gmial')));
    });
  });

  group('AuthRepositoryImpl.erroresVerificacionEmail', () {
    test('reenvía lo que emite el remoto', () async {
      final futuro = repository.erroresVerificacionEmail.first;

      remote.simularEnlaceVerificacionInvalido();

      await expectLater(futuro, completes);
    });
  });

  group('AuthRepositoryImpl.verificacionesExitosas', () {
    test('reenvía lo que emite el remoto', () async {
      final futuro = repository.verificacionesExitosas.first;

      remote.simularEnlaceVerificacionExitoso('ana@example.com');

      await expectLater(futuro, completes);
    });
  });

  group('AuthRepositoryImpl.renovarSesion (HU-AUTH-007)', () {
    setUp(() => repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123'));

    test('Escenario: Refresh transparente con uso regular — guarda la sesión nueva en lugar de la '
        'anterior', () async {
      final resultado = await repository.renovarSesion();

      final nueva = resultado.getOrElse(() => throw StateError('esperaba Right'));
      expect(nueva.accessToken, 'token-renovado-1');
      expect((await local.leerSesion())?.accessToken, 'token-renovado-1');
    });

    test('varias llamadas a la vez comparten un solo refresh', () async {
      remote.demoraAlRenovar = Completer<void>();

      final a = repository.renovarSesion();
      final b = repository.renovarSesion();
      remote.demoraAlRenovar!.complete();

      expect(await a, await b);
      expect(remote.llamadasRenovarSesion, 1);
      expect((await repository.renovarSesion()).isRight(), isTrue);
      expect(remote.llamadasRenovarSesion, 2, reason: 'terminado el anterior, uno nuevo');
    });

    test(
      'Escenario: Refresh offline con JWT vigente — sin red se mantiene la sesión anterior',
      () async {
        final antes = await local.leerSesion();
        remote.simularSinConexion = true;

        expect(await repository.renovarSesion(), const Left<Failure, Sesion>(FailureSinConexion()));
        expect(await local.leerSesion(), antes);
      },
    );

    test('Escenario: Edge - backend revocó la sesión — devuelve FailureSesionRevocada', () async {
      remote.sesionRevocadaEnElServidor = true;

      expect(
        await repository.renovarSesion(),
        const Left<Failure, Sesion>(FailureSesionRevocada()),
      );
      expect(
        const FailureSesionRevocada().mensaje,
        'Tu sesión se cerró porque se cerró sesión en todos tus teléfonos o se cambió la contraseña. Entrá de nuevo.',
      );
    });

    test('dado un error inesperado del remoto, devuelve FailureInesperado', () async {
      final roto = AuthRepositoryImpl(
        _RemoteQueLanzaExcepcionGenerica(),
        local,
        logger: loggerMudo(),
      );

      expect((await roto.renovarSesion()).fold((f) => f, (_) => null), isA<FailureInesperado>());
    });

    test('Escenario: refresh fallido — un error genuino del servidor (ni offline ni revocada) se '
        'traduce y no toca la sesión guardada', () async {
      final repo = AuthRepositoryImpl(
        _RemoteQueFallaAlRenovar(remote, const ServidorException(status: 500)),
        local,
        logger: loggerMudo(),
      );
      await repo.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
      final antes = await local.leerSesion();

      expect(await repo.renovarSesion(), const Left<Failure, Sesion>(FailureServidor(status: 500)));
      expect(await local.leerSesion(), antes);
    });
  });

  group('AuthRepositoryImpl.sesionActual con la sesión deslizante (HU-AUTH-007)', () {
    test(
      'dado que al arrancar se descartó la sesión por 30 días sin uso, lo dice una sola vez',
      () async {
        remote.vencidaPorInactividadAlArrancar = true;

        expect(
          await repository.sesionActual(),
          const Left<Failure, Sesion?>(FailureSesionExpiradaPorInactividad()),
        );
        expect(await repository.sesionActual(), const Right<Failure, Sesion?>(null));
      },
    );

    test(
      'dado que el cliente del proveedor ya renovó el JWT, devuelve esa y reemplaza la guardada',
      () async {
        final renovado = _RemoteConTokenRenovado(remote);
        final repo = AuthRepositoryImpl(renovado, local, logger: loggerMudo());
        await repo.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
        final delLogin = (await local.leerSesion())!;
        renovado.vigente = SesionModel(
          usuarioId: delLogin.usuarioId,
          email: delLogin.email,
          accessToken: 'token-renovado',
          expiraEn: DateTime.utc(2026, 10, 1, 12),
        );

        final sesion = (await repo.sesionActual()).getOrElse(() => null);

        expect(sesion?.accessToken, 'token-renovado');
        expect((await local.leerSesion())?.accessToken, 'token-renovado');
      },
    );
  });

  group('AuthRepositoryImpl.expirarSesion (HU-AUTH-007)', () {
    test('borra la sesión guardada sin tocar la red', () async {
      await repository.iniciarSesion(email: 'ana@example.com', password: 'secreto123');

      expect(
        await repository.expirarSesion(MotivoExpiracion.revocada),
        const Right<Failure, Unit>(unit),
      );
      expect(await local.leerSesion(), isNull);
      expect(remote.llamadasCerrarSesion, 0);
    });

    test('por inactividad, el próximo arranque no lo vuelve a avisar', () async {
      remote.vencidaPorInactividadAlArrancar = true;

      await repository.expirarSesion(MotivoExpiracion.inactividad);

      expect(await repository.sesionActual(), const Right<Failure, Sesion?>(null));
    });

    test(
      'si el cliente del proveedor todavía la tiene, la suelta sin esperar; sin red no falla',
      () async {
        final renovado = _RemoteConTokenRenovado(remote);
        final repo = AuthRepositoryImpl(renovado, local, logger: loggerMudo());
        await repo.iniciarSesion(email: 'ana@example.com', password: 'secreto123');
        renovado.vigente = (await local.leerSesion())!;

        expect(
          await repo.expirarSesion(MotivoExpiracion.inactividad),
          const Right<Failure, Unit>(unit),
        );
        await pumpEventQueue();
        expect(remote.llamadasCerrarSesion, 1);

        remote.simularSinConexion = true;
        expect(
          await repo.expirarSesion(MotivoExpiracion.inactividad),
          const Right<Failure, Unit>(unit),
        );
        await pumpEventQueue();
      },
    );

    test(
      'dado que el cliente del proveedor falla al consultarlo, igual borra la guardada',
      () async {
        final renovado = _RemoteConTokenRenovado(remote)..falla = const SinConexionException();
        final repo = AuthRepositoryImpl(renovado, local, logger: loggerMudo());
        await local.guardarSesion(
          SesionModel(
            usuarioId: 'u',
            email: 'ana@example.com',
            accessToken: 't',
            expiraEn: DateTime.utc(2026, 10, 1),
          ),
        );

        expect(
          await repo.expirarSesion(MotivoExpiracion.revocada),
          const Right<Failure, Unit>(unit),
        );
        expect(await local.leerSesion(), isNull);
      },
    );

    test('dado que no se puede leer la sesión guardada, devuelve FailureInesperado', () async {
      final repo = AuthRepositoryImpl(remote, _LocalQueNoLee(), logger: loggerMudo());

      expect(
        (await repo.expirarSesion(MotivoExpiracion.revocada)).fold((f) => f, (_) => null),
        isA<FailureInesperado>(),
      );
    });

    test('las expiraciones del remoto llegan tal cual', () async {
      final futuro = repository.expiraciones.first;

      remote.simularExpiracion(MotivoExpiracion.revocada);

      expect(await futuro, MotivoExpiracion.revocada);
    });
  });
}

final class _LocalQueNoLee implements AuthLocalDataSource {
  @override
  Future<SesionModel?> leerSesion() async => throw StateError('almacén roto');

  @override
  Future<void> guardarSesion(SesionModel sesion) async {}

  @override
  Future<void> borrarSesion() async {}
}
