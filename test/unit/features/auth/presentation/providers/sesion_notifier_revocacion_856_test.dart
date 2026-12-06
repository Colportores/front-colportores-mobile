// El reintento de la revocación pendiente del cierre de sesión sin señal (HU-AUTH-006, «Logout sin
// conexión»; front-colportores-mobile#856): con espera creciente mientras siga pendiente, al volver la
// app al frente, y el aviso del login que pasa a «Tu sesión se cerró por completo.» cuando sale.
import 'dart:async';
import 'dart:io';

import 'package:colportores_mobile/core/database/database_helper.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/aviso_sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:dartz/dartz.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../../../../../helpers/logger_mudo.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

const _sinSenal = Left<Failure, Unit>(FailureSinConexion());
const _servidorCaido = Left<Failure, Unit>(FailureServidor(status: 503));
const _nadaPendiente = Right<Failure, Unit>(unit);

void main() {
  late _MockAuthRepository repo;
  late List<Either<Failure, Unit>> respuestas;
  late int intentos;

  /// El repositorio contesta lo que haya en [respuestas] (la última se repite).
  void preparar() {
    repo = _MockAuthRepository();
    respuestas = [];
    intentos = 0;
    when(repo.sesionActual).thenAnswer((_) async => const Right(null));
    when(() => repo.expiraciones).thenAnswer((_) => const Stream.empty());
    when(repo.reintentarRevocacionPendiente).thenAnswer((_) async {
      intentos++;
      return respuestas.length > 1 ? respuestas.removeAt(0) : respuestas.single;
    });
  }

  /// Corre [cuerpo] con el reloj falso y un container con la sesión ya leída (el arranque hace el
  /// primer intento).
  void conReloj(void Function(FakeAsync reloj, ProviderContainer container) cuerpo) {
    fakeAsync((reloj) {
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      container.listen(sesionProvider, (_, _) {});
      reloj.flushMicrotasks();
      try {
        cuerpo(reloj, container);
      } finally {
        container.dispose();
      }
    });
  }

  setUp(preparar);

  test('dado que la pendiente sigue sin salir, cuando pasa el tiempo, reintenta cada vez más '
      'espaciado, hasta un tope', () {
    respuestas = [_sinSenal];
    conReloj((reloj, container) {
      expect(intentos, 1, reason: 'al arrancar');

      var acumulado = Duration.zero;
      var esperados = 1;
      for (final espera in [
        ...SesionNotifier.esperasDeLaRevocacion,
        SesionNotifier.esperasDeLaRevocacion.last,
        SesionNotifier.esperasDeLaRevocacion.last,
      ]) {
        reloj.elapse(espera - const Duration(seconds: 1));
        expect(intentos, esperados, reason: 'todavía no pasó la espera de $espera');
        reloj.elapse(const Duration(seconds: 1));
        esperados++;
        acumulado += espera;
        expect(intentos, esperados, reason: 'a los $acumulado');
      }
      expect(SesionNotifier.esperasDeLaRevocacion.first, const Duration(seconds: 30));
      for (var i = 1; i < SesionNotifier.esperasDeLaRevocacion.length; i++) {
        expect(
          SesionNotifier.esperasDeLaRevocacion[i],
          greaterThan(SesionNotifier.esperasDeLaRevocacion[i - 1]),
        );
      }
    });
  });

  test('dado un error pasajero del servidor, también reintenta con espera', () {
    respuestas = [_servidorCaido];
    conReloj((reloj, container) {
      reloj.elapse(SesionNotifier.esperasDeLaRevocacion.first);
      expect(intentos, 2);
    });
  });

  test('dado que el almacén no se pudo leer, también reintenta con espera', () {
    respuestas = [const Left(FailureAlmacenSeguro())];
    conReloj((reloj, container) {
      reloj.elapse(SesionNotifier.esperasDeLaRevocacion.first);
      expect(intentos, 2);
    });
  });

  test('cuando la pendiente sale, deja de reintentar y no queda ningún temporizador', () {
    respuestas = [_sinSenal, _sinSenal, _nadaPendiente];
    conReloj((reloj, container) {
      reloj.elapse(const Duration(minutes: 1));
      expect(intentos, 2);
      reloj.elapse(const Duration(minutes: 1));
      expect(intentos, 3, reason: 'a los 30 s y al minuto siguiente');

      reloj.elapse(const Duration(hours: 5));

      expect(intentos, 3, reason: 'salió: no se vuelve a intentar');
      expect(reloj.nonPeriodicTimerCount, 0);
    });
  });

  test('sin nada pendiente, el arranque pregunta una vez y no programa nada', () {
    respuestas = [_nadaPendiente];
    conReloj((reloj, container) {
      reloj.elapse(const Duration(hours: 1));

      expect(intentos, 1);
      expect(reloj.nonPeriodicTimerCount, 0);
    });
  });

  test('al volver la app al frente reintenta enseguida, sin esperar la espera programada', () {
    respuestas = [_sinSenal];
    conReloj((reloj, container) {
      reloj.elapse(const Duration(seconds: 10));
      expect(intentos, 1);

      container.read(sesionProvider.notifier).alVolverAlFrente();
      reloj.flushMicrotasks();

      expect(intentos, 2);
      reloj.elapse(const Duration(seconds: 25));
      expect(intentos, 2, reason: 'la espera vieja se descartó: queda una sola programada');
      reloj.elapse(const Duration(minutes: 1));
      expect(intentos, 3);
      expect(reloj.nonPeriodicTimerCount, 1);
    });
  });

  test('dos disparos a la vez (volvió la app y la señal) comparten un solo reintento', () {
    respuestas = [_sinSenal];
    final enVuelo = Completer<Either<Failure, Unit>>();
    conReloj((reloj, container) {
      when(repo.reintentarRevocacionPendiente).thenAnswer((_) {
        intentos++;
        return enVuelo.future;
      });
      final notifier = container.read(sesionProvider.notifier);

      notifier
        ..alVolverAlFrente()
        ..alVolverAlFrente()
        ..alVolverAlFrente();
      reloj.flushMicrotasks();
      expect(intentos, 2, reason: 'uno del arranque y uno de los tres disparos');

      enVuelo.complete(_nadaPendiente);
      reloj.flushMicrotasks();
      expect(reloj.nonPeriodicTimerCount, 0);
    });
  });

  test('si el reintento lanza, no explota: se programa otro', () {
    respuestas = [_sinSenal];
    conReloj((reloj, container) {
      when(repo.reintentarRevocacionPendiente).thenAnswer((_) async {
        intentos++;
        throw StateError('no debería');
      });

      container.read(sesionProvider.notifier).alVolverAlFrente();
      reloj.flushMicrotasks();
      reloj.elapse(const Duration(minutes: 20));

      expect(intentos, greaterThan(2));
    });
  });

  test('al soltar el container, la espera programada se cancela', () {
    respuestas = [_sinSenal];
    fakeAsync((reloj) {
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      )..listen(sesionProvider, (_, _) {});
      reloj.flushMicrotasks();
      expect(reloj.nonPeriodicTimerCount, 1);

      container.dispose();

      expect(reloj.nonPeriodicTimerCount, 0);
    });
  });

  group('al cerrar la sesión sin señal', () {
    late Directory directorio;
    late DatabaseHelper helper;

    setUp(() async {
      directorio = await Directory.systemTemp.createTemp('colportores_revocacion_856');
      helper = DatabaseHelper(
        directorio: () async => directorio,
        directorioTemporal: () async => directorio,
        logger: loggerMudo(),
      );
    });

    tearDown(() async {
      await helper.cerrar();
      await directorio.delete(recursive: true);
    });

    /// Un container que anota cada espera que se programa (sin dejar un temporizador de verdad).
    ProviderContainer conEsperasAnotadas(List<Duration> programadas) {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          databaseHelperProvider.overrideWithValue(helper),
          esperaRevocacionProvider.overrideWithValue((espera, _) {
            programadas.add(espera);
            return () {};
          }),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('dado que la revocación quedó pendiente, deja programado el primer reintento aunque la '
        'conexión no cambie (#856)', () async {
      final programadas = <Duration>[];
      respuestas = [_nadaPendiente];
      when(
        repo.cerrarSesion,
      ).thenAnswer((_) async => const Right(ResultadoCierreSesion.revocacionPendiente));
      final container = conEsperasAnotadas(programadas);
      await container.read(sesionProvider.future);
      expect(programadas, isEmpty, reason: 'sin pendiente no se programa nada');

      await container.read(sesionProvider.notifier).cerrarSesion();

      expect(programadas, [SesionNotifier.esperasDeLaRevocacion.first]);
    });

    test('dado un cierre completo, no programa nada', () async {
      final programadas = <Duration>[];
      respuestas = [_nadaPendiente];
      when(repo.cerrarSesion).thenAnswer((_) async => const Right(ResultadoCierreSesion.completo));
      final container = conEsperasAnotadas(programadas);
      await container.read(sesionProvider.future);

      await container.read(sesionProvider.notifier).cerrarSesion();

      expect(programadas, isEmpty);
    });

    test('dado un reintento que falla, programa el siguiente con una espera más larga', () async {
      final programadas = <Duration>[];
      respuestas = [_sinSenal];
      final container = conEsperasAnotadas(programadas);
      await container.read(sesionProvider.future);
      await pumpEventQueue();
      expect(programadas, [SesionNotifier.esperasDeLaRevocacion[0]], reason: 'el del arranque');

      container.read(sesionProvider.notifier).alVolverAlFrente();
      await pumpEventQueue();
      container.read(sesionProvider.notifier).alVolverAlFrente();
      await pumpEventQueue();

      expect(programadas, SesionNotifier.esperasDeLaRevocacion.take(3).toList());
    });
  });

  group('el aviso del login (P6)', () {
    test('dado el aviso «Cerraste sesión…», cuando la revocación sale, pasa a «Tu sesión se cerró '
        'por completo.»', () {
      respuestas = [_sinSenal, _nadaPendiente];
      conReloj((reloj, container) {
        container
            .read(avisoSesionProvider.notifier)
            .mostrar(const FailureCierreSesionSinConexion());
        reloj.elapse(const Duration(seconds: 30));

        expect(container.read(avisoSesionProvider), const FailureCierreSesionCompletado());
        expect(container.read(avisoSesionProvider)?.mensaje, 'Tu sesión se cerró por completo.');
      });
    });

    test('mientras sigue pendiente, el aviso no cambia', () {
      respuestas = [_sinSenal];
      conReloj((reloj, container) {
        container
            .read(avisoSesionProvider.notifier)
            .mostrar(const FailureCierreSesionSinConexion());
        reloj.elapse(const Duration(minutes: 20));

        expect(container.read(avisoSesionProvider), const FailureCierreSesionSinConexion());
      });
    });

    test('sin aviso, o con otro aviso, no inventa uno', () {
      respuestas = [_sinSenal, _nadaPendiente];
      conReloj((reloj, container) {
        reloj.elapse(const Duration(seconds: 30));
        expect(container.read(avisoSesionProvider), isNull);
      });

      preparar();
      respuestas = [_sinSenal, _nadaPendiente];
      conReloj((reloj, container) {
        container.read(avisoSesionProvider.notifier).mostrar(const FailureSesionRevocada());
        reloj.elapse(const Duration(seconds: 30));
        expect(container.read(avisoSesionProvider), const FailureSesionRevocada());
      });
    });

    test('si la persona ya entró (el aviso se descartó), la revocación que sale no lo vuelve a '
        'mostrar', () {
      respuestas = [_sinSenal, _nadaPendiente];
      conReloj((reloj, container) {
        container.read(avisoSesionProvider.notifier)
          ..mostrar(const FailureCierreSesionSinConexion())
          ..descartar();
        reloj.elapse(const Duration(seconds: 30));

        expect(container.read(avisoSesionProvider), isNull);
      });
    });
  });
}
