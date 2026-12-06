// QA de #854 (HU-AUTH-006, «Logout sin conexión»: «la revocación del JWT queda pendiente y se reintenta
// sola cuando vuelve la conexión»): lo que los tests de la implementación no recorren. Sin vista nueva:
// los casos límite del repositorio (falla a mitad de la acción, acciones superpuestas, reentrada) y la
// privacidad (nada del token, del correo ni del nombre en los logs ni en el almacén).
import 'dart:async';
import 'dart:convert';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:colportores_mobile/features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:dartz/dartz.dart';
import 'package:logger/logger.dart';
import 'package:test/test.dart';

import '../../../../../helpers/logger_mudo.dart';

class _Salida extends LogOutput {
  final lineas = <String>[];

  @override
  void output(OutputEvent event) => lineas.addAll(event.lines);
}

/// Almacén que falla al leer una sola vez (el Keystore todavía bloqueado al arrancar) y después anda.
final class _AlmacenQueFallaAlLeerUnaVez implements AlmacenSeguro {
  _AlmacenQueFallaAlLeerUnaVez(this._real);

  final AlmacenSeguroEnMemoria _real;
  bool fallar = true;

  @override
  Future<String?> leer(ClaveSegura clave) async {
    if (fallar) {
      fallar = false;
      throw const AlmacenSeguroException(operacion: 'leer');
    }
    return _real.leer(clave);
  }

  @override
  Future<void> escribir(ClaveSegura clave, String valor) => _real.escribir(clave, valor);

  @override
  Future<void> borrar(ClaveSegura clave) => _real.borrar(clave);

  @override
  Future<void> borrarTodo() => _real.borrarTodo();
}

void main() {
  const ana = 'ana@example.com';
  const beto = 'beto@example.com';
  const password = 'secreto123';

  late AuthRemoteDataSourceEnMemoria remote;
  late AuthLocalDataSourceEnMemoria local;
  late AlmacenSeguroEnMemoria almacen;
  late _Salida salida;

  AuthRepositoryImpl repositorio({AlmacenSeguro? elAlmacen}) => AuthRepositoryImpl(
    remote,
    local,
    revocacionPendiente: RevocacionPendienteRepositoryImpl(
      elAlmacen ?? almacen,
      logger: loggerMudo(),
    ),
    logger: AppLogger(output: salida),
  );

  String tokenDe(String email) => 'token-en-memoria-${email.hashCode}';

  setUp(() {
    remote = AuthRemoteDataSourceEnMemoria(
      credenciales: const {ana: password, beto: password},
      ahora: () => DateTime.utc(2026, 12, 6, 12),
    );
    local = AuthLocalDataSourceEnMemoria();
    almacen = AlmacenSeguroEnMemoria();
    salida = _Salida();
  });

  group('privacidad: lo guardado y lo que se loguea', () {
    test('dado un cierre sin señal, el almacén guarda solo usuario_id y access_token', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();

      final json = jsonDecode(almacen.contenido[ClaveSegura.revocacionPendiente]!);
      expect((json as Map).keys.toSet(), {'usuario_id', 'access_token'});
      expect(almacen.contenido.values.join(), isNot(contains('ana')));
    });

    test('ningún log del cierre sin señal, del reintento ni del rechazo lleva el token, el correo '
        'ni la contraseña', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      // Sin señal otra vez, con el servidor rechazando y con el servidor atendiendo.
      await repo.reintentarRevocacionPendiente();
      remote.simularSinConexion = false;
      remote.tokensVencidos.add(tokenDe(ana));
      await repo.reintentarRevocacionPendiente();

      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      remote.simularSinConexion = false;
      await repo.reintentarRevocacionPendiente();

      final todo = salida.lineas.join('\n');
      expect(todo, isNotEmpty, reason: 'el recorrido deja huella en el log');
      expect(todo, contains('LOGOUT_OFFLINE'));
      expect(todo, isNot(contains(tokenDe(ana))));
      expect(todo, isNot(contains('token-en-memoria')));
      expect(todo, isNot(contains('ana@')));
      expect(todo, isNot(contains(password)));
    });

    test(
      'dado que el almacén no deja leer ni escribir, el log dice qué falló sin el token',
      () async {
        final roto = AlmacenSeguroEnMemoria()..simularFalla = true;
        final repo = AuthRepositoryImpl(
          remote,
          local,
          revocacionPendiente: RevocacionPendienteRepositoryImpl(
            roto,
            logger: AppLogger(output: salida),
          ),
          logger: AppLogger(output: salida),
        );
        await repo.iniciarSesion(email: ana, password: password);
        remote.simularSinConexion = true;
        await repo.cerrarSesion();
        remote.simularSinConexion = false;
        await repo.reintentarRevocacionPendiente();

        final todo = salida.lineas.join('\n');
        expect(todo, contains('REVOCACION_PENDIENTE_ESCRIBIR'));
        expect(todo, isNot(contains('token-en-memoria')));
      },
    );
  });

  group('acciones superpuestas y reentrada', () {
    test('un segundo «Cerrar sesión» sin sesión (doble toque) no pisa la pendiente', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      final guardada = almacen.contenido[ClaveSegura.revocacionPendiente];

      final otra = await repo.cerrarSesion();

      expect(otra.isRight(), isTrue);
      expect(almacen.contenido[ClaveSegura.revocacionPendiente], guardada);
    });

    test('con la pendiente de otra cuenta, entrar con una cuenta nueva revoca solo la vieja y no '
        'toca la sesión nueva', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      remote.simularSinConexion = false;

      await repo.iniciarSesion(email: beto, password: password);
      await repo.reintentarRevocacionPendiente();

      expect(remote.revocaciones, [tokenDe(ana)]);
      expect((await local.leerSesion())?.email, beto, reason: 'la sesión nueva sigue entera');
      expect(almacen.contenido, isEmpty);
    });

    test('un cierre completo (con señal) de otra cuenta no borra la pendiente que quedó', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      remote.simularSinConexion = false;

      await repo.iniciarSesion(email: beto, password: password);
      final r = await repo.cerrarSesion();

      expect(r, const Right<Failure, ResultadoCierreSesion>(ResultadoCierreSesion.completo));
      expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
    });

    test('un valor ilegible en el almacén cuenta como «no hay nada»: ni se cae ni inventa un '
        'token, y el próximo cierre sin señal lo reemplaza', () async {
      await almacen.escribir(ClaveSegura.revocacionPendiente, '{no es json');
      final repo = repositorio();

      expect(await repo.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));
      expect(remote.revocaciones, isEmpty);

      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      final json = jsonDecode(almacen.contenido[ClaveSegura.revocacionPendiente]!) as Map;
      expect(json['access_token'], tokenDe(ana));
    });

    test(
      'QA #854: dos cierres sin señal seguidos de cuentas distintas (el reintento del primero '
      'se cortó) revocan las dos sesiones',
      () async {
        // El almacén y el estado en memoria guardan UNA sola pendiente: la segunda pisa a la primera y
        // el JWT de la primera nunca se revoca en el servidor.
        final repo = repositorio();
        await repo.iniciarSesion(email: ana, password: password);
        remote.simularSinConexion = true;
        await repo.cerrarSesion();
        remote.simularSinConexion = false;

        await repo.iniciarSesion(email: beto, password: password);
        remote.fallaAlRevocar = const SinConexionException();
        await repo.reintentarRevocacionPendiente(); // se corta la señal al revocar la de Ana
        remote.fallaAlRevocar = null;
        remote.simularSinConexion = true;
        await repo.cerrarSesion(); // Beto cierra sin señal
        remote.simularSinConexion = false;

        await repo.reintentarRevocacionPendiente();
        await repo.reintentarRevocacionPendiente();

        expect(remote.revocaciones.toSet(), {tokenDe(ana), tokenDe(beto)});
      },
      skip:
          'QA #854: una sola pendiente: un segundo cierre sin señal pisa la revocación de la '
          'primera cuenta, que no se había podido completar',
    );
  });

  group('falla a mitad de la acción', () {
    test(
      'dado que el servidor contesta con un error pasajero (500, 429), la pendiente no se tira: '
      'sigue guardada para la próxima vez',
      () async {
        final repo = repositorio();
        await repo.iniciarSesion(email: ana, password: password);
        remote.simularSinConexion = true;
        await repo.cerrarSesion();
        remote.simularSinConexion = false;

        remote.fallaAlRevocar = const ServidorException(status: 500);
        await repo.reintentarRevocacionPendiente();
        remote.fallaAlRevocar = null;
        await repo.reintentarRevocacionPendiente();

        expect(remote.revocaciones, [tokenDe(ana)], reason: 'la sesión sigue viva en el servidor');
      },
      skip:
          'QA #854: un 500/429 del servidor se trata como «token rechazado» y borra la pendiente; '
          'la sesión nunca se revoca',
    );

    test(
      'dado que el almacén falló al leer al arrancar y después anda, cuando vuelve la señal la '
      'pendiente guardada sale igual',
      () async {
        final primero = repositorio();
        await primero.iniciarSesion(email: ana, password: password);
        remote.simularSinConexion = true;
        await primero.cerrarSesion();
        remote.simularSinConexion = false;

        final flaco = _AlmacenQueFallaAlLeerUnaVez(almacen);
        final reabierta = repositorio(elAlmacen: flaco);
        await reabierta.reintentarRevocacionPendiente(); // arranque: la lectura falla
        await reabierta.reintentarRevocacionPendiente(); // vuelve la señal: el Keystore ya anda

        expect(remote.revocaciones, [tokenDe(ana)]);
      },
      skip:
          'QA #854: una lectura fallida marca el almacén como «ya leído» y la pendiente guardada '
          'no se vuelve a mirar hasta el próximo arranque',
    );

    test('si se corta la señal al revocar, el control no queda trabado: el próximo disparo vuelve '
        'a intentar', () async {
      final repo = repositorio();
      await repo.iniciarSesion(email: ana, password: password);
      remote.simularSinConexion = true;
      await repo.cerrarSesion();
      remote.simularSinConexion = false;

      remote.fallaAlRevocar = const SinConexionException();
      expect(
        await repo.reintentarRevocacionPendiente(),
        const Left<Failure, Unit>(FailureSinConexion()),
      );
      remote.fallaAlRevocar = null;
      expect(await repo.reintentarRevocacionPendiente(), const Right<Failure, Unit>(unit));

      expect(remote.revocaciones, [tokenDe(ana)]);
      expect(almacen.contenido, isEmpty);
    });
  });
}
