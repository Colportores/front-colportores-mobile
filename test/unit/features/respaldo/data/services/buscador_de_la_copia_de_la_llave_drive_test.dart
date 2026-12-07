// HU-AUTH-009, «Base cerrada» (vista 13 B·03): trae de Drive solo las copias de la llave (los
// envoltorios), todas, sin la DB abierta. Drive es un KeyEnvelopePort en memoria.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/features/respaldo/data/services/buscador_de_la_copia_de_la_llave_drive.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/buscador_de_la_copia_de_la_llave.dart';
import 'package:sync_engine/adapters.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:test/test.dart';

import '../../../../../helpers/logger_mudo.dart';

EnvoltorioDek _copia(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

final class _EnvoltoriosEnMemoria implements KeyEnvelopePort {
  final guardados = <String, List<int>>{};
  Object? errorAlListar;
  Object? errorAlLeer;
  int lecturas = 0;

  @override
  Future<Set<String>> envelopeKeyIds() async {
    if (errorAlListar case final e?) throw e;
    return guardados.keys.toSet();
  }

  @override
  Future<List<int>?> getEnvelope(String keyId) async {
    lecturas++;
    if (errorAlLeer case final e?) throw e;
    return guardados[keyId];
  }

  @override
  Future<void> putEnvelope(String keyId, List<int> bytes) async =>
      throw StateError('buscar la copia nunca sube nada');
}

void main() {
  late _EnvoltoriosEnMemoria drive;
  late bool conToken;
  late bool hayConexion;
  late BuscadorDeLaCopiaDeLaLlaveDrive buscador;

  setUp(() {
    drive = _EnvoltoriosEnMemoria();
    conToken = true;
    hayConexion = true;
    buscador = BuscadorDeLaCopiaDeLaLlaveDrive(
      envoltorios: () async => conToken ? drive : null,
      hayConexion: () async => hayConexion,
      logger: loggerMudo(),
    );
  });

  test('dadas las copias de dos teléfonos, cuando busca, entonces trae las dos', () async {
    drive.guardados
      ..['llave-a'] = utf8.encode(_copia(1).codificar())
      ..['llave-b'] = utf8.encode(_copia(2).codificar());

    final r = await buscador.buscar();

    expect(r, isA<CopiasDeLaLlaveEnDrive>());
    r as CopiasDeLaLlaveEnDrive;
    expect(r.copias, unorderedEquals([_copia(1), _copia(2)]));
    expect(r.descartadas, 0);
  });

  test('dada una copia dañada, una ilegible y una de una versión más nueva, cuando busca, entonces '
      'las descarta, las cuenta y trae la sana', () async {
    final posterior = jsonDecode(_copia(3).codificar()) as Map<String, Object?>;
    posterior['v'] = EnvoltorioDek.versionActual + 1;
    drive.guardados
      ..['sana'] = utf8.encode(_copia(1).codificar())
      ..['danada'] = utf8.encode('{"v": 1}')
      ..['ilegible'] = [0xff, 0xfe, 0x00]
      ..['posterior'] = utf8.encode(jsonEncode(posterior));

    final r = await buscador.buscar() as CopiasDeLaLlaveEnDrive;

    expect(r.copias, [_copia(1)]);
    expect(r.descartadas, 3);
  });

  test('dado un Drive sin copias, cuando busca, entonces no trae ninguna', () async {
    final r = await buscador.buscar() as CopiasDeLaLlaveEnDrive;

    expect(r.copias, isEmpty);
    expect(r.descartadas, 0);
  });

  test('dado que no hay token de Drive, cuando busca, entonces pide el permiso (B·04)', () async {
    conToken = false;

    expect(await buscador.buscar(), isA<CopiaSinPermisoDeDrive>());
    expect(drive.lecturas, 0);
  });

  for (final (nombre, error) in [
    ('sin token', const ArchiveSinToken('sin token')),
    ('401', const ArchiveUnauthorized('401')),
  ]) {
    test('dado que Drive contesta $nombre a mitad de camino, cuando busca, entonces pide el '
        'permiso', () async {
      drive.guardados['llave-a'] = utf8.encode(_copia(1).codificar());
      drive.errorAlLeer = error;

      expect(await buscador.buscar(), isA<CopiaSinPermisoDeDrive>());
    });
  }

  for (final (nombre, error) in [
    ('el socket', const SocketException('sin red')),
    ('el tiempo de espera', TimeoutException('lento')),
    ('el transporte', const TransportFailure(FailureKind.transient)),
  ]) {
    test('dado que se cae $nombre, cuando busca, entonces es sin conexión (B·11)', () async {
      drive.errorAlListar = error;

      expect(await buscador.buscar(), isA<CopiaSinConexion>());
    });
  }

  test(
    'dado otro error con el teléfono sin conexión, cuando busca, entonces es sin conexión',
    () async {
      drive.errorAlListar = StateError('raro');
      hayConexion = false;

      expect(await buscador.buscar(), isA<CopiaSinConexion>());
    },
  );

  test(
    'dado otro error con conexión, cuando busca, entonces falló y se puede reintentar',
    () async {
      drive.errorAlListar = StateError('raro');

      expect(await buscador.buscar(), isA<CopiaBusquedaFallida>());
    },
  );

  test('dado que el token mismo falla, cuando busca, entonces no lanza', () async {
    buscador = BuscadorDeLaCopiaDeLaLlaveDrive(
      envoltorios: () async => throw StateError('google'),
      hayConexion: () async => throw StateError('monitor'),
      logger: loggerMudo(),
    );

    expect(await buscador.buscar(), isA<CopiaBusquedaFallida>());
  });
}
