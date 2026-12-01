// HU-AUTH-013 — «Eliminar mi cuenta» pide la baja a la RPC `dar_de_baja_mi_cuenta(integer)` de
// Supabase (backend-supabase#330). Importa supabase_flutter, así que usa flutter_test.
import 'dart:async';
import 'dart:io';

import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/baja_cuenta_remote_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../helpers/logger_mudo.dart';

BajaCuentaSupabase _fuente(Future<Object?> Function(int n) rpc) =>
    BajaCuentaSupabase(rpc, logger: loggerMudo());

Matcher _rechazada(String codigo) =>
    isA<BajaRechazadaException>().having((e) => e.codigo, 'codigo', codigo);

void main() {
  group('dado que el servidor confirma la baja', () {
    test('cuando contesta la fila (baja_en, ya_estaba), entonces es una baja confirmada', () async {
      final fuente = _fuente(
        (_) async => {'baja_en': '2026-11-30T15:00:00+00:00', 'ya_estaba': false},
      );

      final baja = await fuente.darDeBaja(operacionesSinSubir: 0);

      expect(baja.bajaEn, DateTime.utc(2026, 11, 30, 15));
      expect(baja.yaEstaba, isFalse);
    });

    test('cuando PostgREST la entrega como lista de una fila, también', () async {
      final fuente = _fuente(
        (_) async => [
          {'baja_en': '2026-11-30T15:00:00Z', 'ya_estaba': true},
        ],
      );

      final baja = await fuente.darDeBaja(operacionesSinSubir: 0);

      expect(baja.yaEstaba, isTrue);
    });

    test('cuando pide la baja, entonces le avisa al servidor cuántas operaciones tiene', () async {
      final recibidas = <int>[];
      final fuente = _fuente((n) async {
        recibidas.add(n);
        return {'baja_en': '2026-11-30T15:00:00Z', 'ya_estaba': false};
      });

      await fuente.darDeBaja(operacionesSinSubir: 3);

      expect(recibidas, [3]);
    });

    for (final raro in <Object?>[
      null,
      '',
      'OK',
      7,
      <Object?>[],
      {'baja_en': 'ayer', 'ya_estaba': false},
      {'baja_en': '2026-11-30T15:00:00Z'},
      {'baja_en': '2026-11-30T15:00:00Z', 'ya_estaba': 'no'},
    ]) {
      test(
        'cuando contesta algo que la app no entiende ($raro), no se da por confirmada',
        () async {
          // Sin una baja confirmada con todas las letras no se borra el teléfono.
          await expectLater(
            _fuente((_) async => raro).darDeBaja(operacionesSinSubir: 0),
            throwsA(isA<ServidorException>().having((e) => e.status, 'status', 200)),
          );
        },
      );
    }
  });

  group('dado que el servidor la rechaza', () {
    for (final codigo in ['BA001', 'BA002', 'BA003']) {
      test('cuando el código es $codigo, entonces lo lleva en la excepción', () async {
        final fuente = _fuente((_) async => throw PostgrestException(message: 'no', code: codigo));
        await expectLater(fuente.darDeBaja(operacionesSinSubir: 0), throwsA(_rechazada(codigo)));
      });
    }

    test('cuando no hay sesión válida (42501), entonces la sesión no sirve', () async {
      final fuente = _fuente(
        (_) async => throw const PostgrestException(message: 'sin sesión', code: '42501'),
      );
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<SesionRevocadaException>()),
      );
    });

    test('cuando el aviso de operaciones es inválido (22023), es un error del servidor', () async {
      final fuente = _fuente(
        (_) async => throw const PostgrestException(message: 'x', code: '22023'),
      );
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<ServidorException>().having((e) => e.status, 'status', isNull)),
      );
    });

    test('cuando el servidor responde con un código HTTP, entonces lo lleva como status', () async {
      final fuente = _fuente(
        (_) async => throw const PostgrestException(message: 'upstream', code: '503'),
      );
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<ServidorException>().having((e) => e.status, 'status', 503)),
      );
    });

    test('cuando el error no trae código, es un error del servidor sin status', () async {
      final fuente = _fuente((_) async => throw const PostgrestException(message: 'raro'));
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<ServidorException>().having((e) => e.status, 'status', isNull)),
      );
    });

    test('cuando el mensaje lleva datos del usuario, no llegan a la excepción', () async {
      final fuente = _fuente(
        (_) async => throw const PostgrestException(message: 'lucia@ejemplo.uy', code: '500'),
      );
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<ServidorException>().having((e) => e.mensaje, 'mensaje', isNull)),
      );
    });
  });

  group('dado que el servidor no contesta', () {
    test('cuando pasa el tope de tiempo, es «no se pudo confirmar» (no «sin conexión»)', () async {
      final fuente = BajaCuentaSupabase(
        (_) => Completer<Object?>().future,
        logger: loggerMudo(),
        tope: const Duration(milliseconds: 20),
      );

      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<ServidorException>().having((e) => e.status, 'status', isNull)),
      );
    });

    test('el tope por defecto es de 20 segundos', () {
      expect(BajaCuentaSupabase.topeDeLaBaja, const Duration(seconds: 20));
    });

    test('si contesta a tiempo, el tope no molesta', () async {
      final fuente = BajaCuentaSupabase(
        (_) async => {'baja_en': '2026-11-30T15:00:00Z', 'ya_estaba': false},
        logger: loggerMudo(),
        tope: const Duration(seconds: 5),
      );

      expect((await fuente.darDeBaja(operacionesSinSubir: 0)).yaEstaba, isFalse);
    });
  });

  group('dado que la llamada falla antes de llegar', () {
    final fallasDeRed = <String, Object>{
      'sin red (SocketException)': const SocketException('sin ruta'),
      'corte a mitad (ClientException)': http.ClientException('cortado'),
      'tiempo agotado (TimeoutException)': TimeoutException('lento'),
      'la sesión no se pudo renovar por la red': AuthRetryableFetchException(message: 'sin red'),
    };
    fallasDeRed.forEach((nombre, falla) {
      test('cuando hay $nombre, entonces es sin conexión', () async {
        final fuente = _fuente((_) async => throw falla);
        await expectLater(
          fuente.darDeBaja(operacionesSinSubir: 0),
          throwsA(isA<SinConexionException>()),
        );
      });
    });

    test('cuando la sesión no se pudo renovar por otra causa, la sesión no sirve', () async {
      final fuente = _fuente((_) async => throw const AuthException('vencida', code: 'bad_jwt'));
      await expectLater(
        fuente.darDeBaja(operacionesSinSubir: 0),
        throwsA(isA<SesionRevocadaException>()),
      );
    });

    test('cuando falla algo que no es de red ni del servidor, sube tal cual', () async {
      final fuente = _fuente((_) async => throw StateError('boom'));
      await expectLater(fuente.darDeBaja(operacionesSinSubir: 0), throwsA(isA<StateError>()));
    });
  });
}
