// HU-AUTH-010, vista 19: la contraseña de la confirmación final se valida en el teléfono, con 5
// intentos y una espera de 5 minutos que sobrevive al cierre de la app.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/presentation/mensaje_para.dart';
import 'package:colportores_mobile/core/reloj/reloj_monotono.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_intentos_borrado.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/intentos_borrado_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/verificar_password_borrado_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:test/test.dart';

import '../../../../../helpers/db_local_repository_en_memoria.dart';

final class _IntentosEnMemoria implements IntentosBorradoRepository {
  EstadoIntentosBorrado estado = EstadoIntentosBorrado.limpio;
  int limpiezas = 0;

  @override
  Future<EstadoIntentosBorrado> leer() async => estado;

  @override
  Future<void> guardar(EstadoIntentosBorrado nuevo) async => estado = nuevo;

  @override
  Future<void> limpiar() async {
    limpiezas++;
    estado = EstadoIntentosBorrado.limpio;
  }
}

void main() {
  late DbLocalRepositoryEnMemoria db;
  late _IntentosEnMemoria intentos;
  late DateTime ahora;
  late VerificarPasswordBorradoUseCase useCase;

  Future<Either<Failure, Unit>> probar(String password) =>
      useCase(VerificarPasswordBorradoParams(password: password));

  setUp(() {
    db = dbLocalYaPreparada();
    intentos = _IntentosEnMemoria();
    ahora = DateTime.utc(2026, 9, 30, 12);
    useCase = VerificarPasswordBorradoUseCase(db, intentos, () => ahora);
  });

  test('contraseña correcta: Right, destruye la DEK y limpia los intentos', () async {
    intentos.estado = EstadoIntentosBorrado(fallidos: 3);

    final r = await probar('Secreto123');

    expect(r, const Right<Failure, Unit>(unit));
    expect(db.entregadas, hasLength(1));
    expect(db.entregadas.single.destruida, isTrue, reason: 'la DEK no queda viva en memoria');
    expect(intentos.estado, EstadoIntentosBorrado.limpio);
  });

  test('contraseña incorrecta: cuenta un intento y dice cuántos quedan', () async {
    final r = await probar('otra');

    expect(r, const Left<Failure, Unit>(FailurePasswordBorradoIncorrecta(intentosRestantes: 4)));
    expect(intentos.estado.fallidos, 1);
    final r2 = await probar('otra');
    expect(r2, const Left<Failure, Unit>(FailurePasswordBorradoIncorrecta(intentosRestantes: 3)));
  });

  test('el quinto intento fallido bloquea 5 minutos y lo guarda', () async {
    for (var i = 0; i < 4; i++) {
      await probar('otra');
    }

    final r = await probar('otra');

    final fin = ahora.add(const Duration(minutes: 5));
    expect(r, Left<Failure, Unit>(FailureBorradoBloqueado(hasta: fin)));
    expect(intentos.estado.bloqueadoHasta, fin, reason: 'el fin de la espera se persiste');
    expect(intentos.estado.fallidos, 0);
  });

  test('en espera no prueba la contraseña, ni siquiera la correcta', () async {
    final fin = ahora.add(const Duration(minutes: 3));
    intentos.estado = EstadoIntentosBorrado(bloqueadoHasta: fin);

    final r = await probar('Secreto123');

    expect(r, Left<Failure, Unit>(FailureBorradoBloqueado(hasta: fin)));
    expect(db.llamadas, isNot(contains('desenvolver')));
  });

  test('pasada la espera, se empieza de nuevo con los 5 intentos', () async {
    intentos.estado = EstadoIntentosBorrado(bloqueadoHasta: ahora.add(const Duration(minutes: 5)));
    ahora = ahora.add(const Duration(minutes: 5));

    final r = await probar('otra');

    expect(r, const Left<Failure, Unit>(FailurePasswordBorradoIncorrecta(intentosRestantes: 4)));
  });

  test('contraseña vacía: validación, sin gastar un intento', () async {
    final r = await probar('');

    expect(r.isLeft(), isTrue);
    expect(intentos.estado.fallidos, 0);
    expect(db.llamadas, isNot(contains('desenvolver')));
  });

  test('una falla del almacén no cuenta como intento', () async {
    db.fallas['desenvolver'] = const FailureAlmacenSeguro();

    final r = await probar('Secreto123');

    expect(r, const Left<Failure, Unit>(FailureAlmacenSeguro()));
    expect(intentos.estado.fallidos, 0);
  });

  group('con la copia de la llave caída la valida el servidor (HU-AUTH-010, «Edge -sin conexión y '
      'con la copia de la llave caída»)', () {
    late List<String> alServidor;
    Failure? respuesta;

    setUp(() {
      alServidor = [];
      respuesta = null;
      useCase = VerificarPasswordBorradoUseCase(
        db,
        intentos,
        () => ahora,
        confirmarConServidor: (password) async {
          alServidor.add(password);
          return respuesta;
        },
      );
    });

    for (final (como, caer) in [
      ('falta', (DbLocalRepositoryEnMemoria d) => d.envoltorio = null),
      ('está dañada', (DbLocalRepositoryEnMemoria d) => d.envoltorioDanado = true),
    ]) {
      test('dado que la copia $como, cuando el servidor confirma la contraseña, entonces Right y '
          'limpia los intentos', () async {
        caer(db);
        intentos.estado = EstadoIntentosBorrado(fallidos: 2);

        final r = await probar('Secreto123');

        expect(r, const Right<Failure, Unit>(unit));
        expect(alServidor, ['Secreto123']);
        expect(intentos.estado, EstadoIntentosBorrado.limpio);
      });
    }

    test('dada la copia caída, cuando el servidor la rechaza, entonces cuenta un intento con el '
        'mismo límite', () async {
      db.envoltorio = null;
      respuesta = const FailureCredencialesInvalidas();

      final r = await probar('otra');

      expect(r, const Left<Failure, Unit>(FailurePasswordBorradoIncorrecta(intentosRestantes: 4)));
      expect(intentos.estado.fallidos, 1);
    });

    test('dada la copia caída, cuando no hay conexión, entonces FailureSinConexion sin gastar el '
        'intento', () async {
      db.envoltorioDanado = true;
      respuesta = const FailureSinConexion();

      final r = await probar('Secreto123');

      expect(r, const Left<Failure, Unit>(FailureSinConexion()));
      expect(intentos.estado.fallidos, 0);
      expect(
        mensajePara(const FailureSinConexion(), accion: 'borrar los datos locales.'),
        'Necesitás conexión para borrar los datos locales.',
      );
    });

    test('dada la copia caída, cuando el servidor falla por otra cosa, entonces sale tal cual y no '
        'cuenta', () async {
      db.envoltorio = null;
      respuesta = const FailureServidor();

      final r = await probar('Secreto123');

      expect(r, const Left<Failure, Unit>(FailureServidor()));
      expect(intentos.estado.fallidos, 0);
    });

    test(
      'dada la copia caída sin el servidor cableado, cuando confirma, entonces se trata como sin '
      'conexión y no borra',
      () async {
        useCase = VerificarPasswordBorradoUseCase(db, intentos, () => ahora);
        db.envoltorio = null;

        expect(await probar('Secreto123'), const Left<Failure, Unit>(FailureSinConexion()));
      },
    );

    test(
      'dada una copia sana, cuando la contraseña es correcta, entonces no va al servidor',
      () async {
        expect(await probar('Secreto123'), const Right<Failure, Unit>(unit));
        expect(alServidor, isEmpty);
      },
    );

    test(
      'dada la copia caída y una espera en curso, cuando confirma, entonces no va al servidor',
      () async {
        db.envoltorio = null;
        final fin = ahora.add(const Duration(minutes: 2));
        intentos.estado = EstadoIntentosBorrado(bloqueadoHasta: fin);

        expect(
          await probar('Secreto123'),
          Left<Failure, Unit>(FailureBorradoBloqueado(hasta: fin)),
        );
        expect(alServidor, isEmpty);
      },
    );

    test('los requisitos dicen si la copia está caída', () async {
      db.envoltorioDanado = true;

      final r = await useCase.requisitos();

      expect(r.getOrElse(() => throw StateError('')).copiaDeLaLlaveCaida, isTrue);
    });
  });

  group('requisitos', () {
    test('trae el estado de los intentos (la contraseña se pide siempre)', () async {
      final r = await useCase.requisitos();

      expect(
        r.getOrElse(() => throw StateError('')),
        RequisitosBorrado(estadoIntentos: EstadoIntentosBorrado.limpio),
      );
    });

    test('trae la espera en curso, y una vencida se da de baja', () async {
      intentos.estado = EstadoIntentosBorrado(
        bloqueadoHasta: ahora.add(const Duration(minutes: 2)),
      );
      var r = await useCase.requisitos();
      expect(
        r.getOrElse(() => throw StateError('')).estadoIntentos.bloqueadoHasta,
        ahora.add(const Duration(minutes: 2)),
      );

      ahora = ahora.add(const Duration(minutes: 3));
      r = await useCase.requisitos();
      expect(r.getOrElse(() => throw StateError('')).estadoIntentos.bloqueadoHasta, isNull);
      expect(intentos.limpiezas, 1);
    });

    test('si el almacén no se puede leer, falla (sin saberlo no se confirma nada)', () async {
      db.fallas['estado'] = const FailureAlmacenSeguro();

      final r = await useCase.requisitos();

      expect(r.isLeft(), isTrue);
    });
  });

  group('falla cerrado cuando no se sabe cuántos intentos van', () {
    test('contador ilegible: no prueba la contraseña, ni la correcta, y dice qué hacer', () async {
      intentos.estado = const EstadoIntentosBorrado.ilegible();

      final r = await probar('Secreto123');

      expect(r, const Left<Failure, Unit>(FailureIntentosBorradoIlegibles()));
      expect(db.entregadas, isEmpty, reason: 'no se llegó a desenvolver la DEK');
      expect(
        const FailureIntentosBorradoIlegibles().mensaje,
        allOf(contains('No se borró nada'), contains('reintentá')),
        reason: 'el aviso guía al usuario',
      );
    });

    test('los requisitos tampoco se arman: sin saber los intentos no se confirma nada', () async {
      intentos.estado = const EstadoIntentosBorrado.ilegible();

      final r = await useCase.requisitos();

      expect(r, const Left<Failure, RequisitosBorrado>(FailureIntentosBorradoIlegibles()));
    });
  });

  group('con el reloj monótono (RelojMonotono)', () {
    test('adelantar la hora del teléfono NO destraba la espera', () async {
      var sistema = DateTime.utc(2026, 9, 30, 12);
      var corrido = Duration.zero;
      final reloj = RelojMonotono(sistema: () => sistema, transcurrido: () => corrido);
      useCase = VerificarPasswordBorradoUseCase(db, intentos, reloj.ahora);
      for (var i = 0; i < 5; i++) {
        await probar('otra');
      }
      expect(intentos.estado.bloqueadoHasta, isNotNull);

      // El colportor mueve el reloj del sistema 1 hora adelante: el cronómetro no se entera.
      sistema = sistema.add(const Duration(hours: 1));
      corrido += const Duration(minutes: 1);
      final r = await probar('Secreto123');

      expect(r.swap().getOrElse(() => throw StateError('Right')), isA<FailureBorradoBloqueado>());
      expect(db.entregadas, isEmpty);

      // Pasado el tiempo real, sí se destraba.
      corrido += const Duration(minutes: 5);
      expect(await probar('Secreto123'), const Right<Failure, Unit>(unit));
    });
  });
}
