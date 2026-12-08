// Archivo común del envoltorio de la DEK (ADR-006), contra un directorio temporal real.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/core/secure_storage/archivo_envoltorio_dek.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

EnvoltorioDek _envoltorio(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

void main() {
  late Directory dir;
  late ArchivoEnvoltorioDek archivo;
  File enDisco() => File(p.join(dir.path, ArchivoEnvoltorioDek.nombreArchivoPorDefecto));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('envoltorio_');
    archivo = ArchivoEnvoltorioDek(directorio: () async => dir);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('ArchivoEnvoltorioDek', () {
    test('dado un equipo sin envoltorio, no existe y leerlo da null', () async {
      expect(await archivo.existe(), isFalse);
      expect(await archivo.leer(), isNull);
    });

    test('dado un envoltorio escrito, cuando se lee, vuelve igual', () async {
      await archivo.escribir(_envoltorio(1));

      expect(await archivo.existe(), isTrue);
      expect(await archivo.leer(), _envoltorio(1));
    });

    test('cuando se escribe otro, reemplaza al anterior y no deja el temporal', () async {
      await archivo.escribir(_envoltorio(1));
      await archivo.escribir(_envoltorio(2));

      expect(await archivo.leer(), _envoltorio(2));
      expect(await File('${enDisco().path}.tmp').exists(), isFalse);
    });

    test('cuando se borra, no queda nada; y borrar sin archivo no falla', () async {
      await archivo.escribir(_envoltorio(1));
      await File('${enDisco().path}.tmp').writeAsString('restos de una escritura cortada');

      await archivo.borrar();

      expect(await archivo.existe(), isFalse);
      expect(await File('${enDisco().path}.tmp').exists(), isFalse);
      await expectLater(archivo.borrar(), completes);
    });

    test('dado un envoltorio marcado como desactualizado (#125), la marca guarda el usuario; '
        'escribir otro la baja y marcar no toca el envoltorio', () async {
      await archivo.escribir(_envoltorio(1));
      expect(await archivo.desactualizadoPara(), isNull);

      await archivo.marcarDesactualizado('usuario-a');

      expect(await archivo.desactualizadoPara(), 'usuario-a');
      expect(await archivo.leer(), _envoltorio(1));

      await archivo.escribir(_envoltorio(2));

      expect(await archivo.desactualizadoPara(), isNull);
      expect(await archivo.leer(), _envoltorio(2));
    });

    test('cuando se borra, se va también la marca de desactualizado', () async {
      await archivo.escribir(_envoltorio(1));
      await archivo.marcarDesactualizado('usuario-a');

      await archivo.borrar();

      expect(await archivo.desactualizadoPara(), isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('dado un directorio que no existe, marcar lanza ArchivoEnvoltorioException', () async {
      final roto = ArchivoEnvoltorioDek(
        directorio: () async => Directory(p.join(dir.path, 'no', 'existe')),
      );

      await expectLater(
        roto.marcarDesactualizado('usuario-a'),
        throwsA(isA<ArchivoEnvoltorioException>().having((e) => e.operacion, 'op', 'marcar')),
      );
    });

    test('dado un archivo que no es un envoltorio, cuando se lee, lanza '
        'EnvoltorioCorruptoException', () async {
      await enDisco().writeAsString('basura');

      await expectLater(archivo.leer(), throwsA(isA<EnvoltorioCorruptoException>()));
    });

    test('dado un directorio que no existe, cuando escribe, lanza ArchivoEnvoltorioException '
        'con la causa de disco', () async {
      final roto = ArchivoEnvoltorioDek(
        directorio: () async => Directory(p.join(dir.path, 'no', 'existe')),
      );

      await expectLater(
        roto.escribir(_envoltorio(1)),
        throwsA(
          isA<ArchivoEnvoltorioException>()
              .having((e) => e.operacion, 'operacion', 'escribir')
              .having((e) => e.causa, 'causa', isA<FileSystemException>()),
        ),
      );
    });

    group('estructura, sin la contraseña (ADR-006, «Qué cuenta como copia dañada»)', () {
      test('dado un equipo sin envoltorio, cuando se mira, entonces está ausente', () async {
        expect(await archivo.estructura(), EstructuraEnvoltorio.ausente);
      });

      test('dado un envoltorio válido, cuando se mira, entonces está sano', () async {
        await archivo.escribir(_envoltorio(1));

        expect(await archivo.estructura(), EstructuraEnvoltorio.sana);
      });

      for (final (que, texto) in [
        ('no es JSON', 'basura'),
        ('está vacío', ''),
        ('le falta la cabecera', '{"cifrado":"AAAA"}'),
      ]) {
        test('dado un archivo que $que, cuando se mira, entonces está dañado', () async {
          await enDisco().writeAsString(texto);

          expect(await archivo.estructura(), EstructuraEnvoltorio.danada);
        });
      }

      test('dado un envoltorio de una versión posterior, cuando se mira, entonces es posterior '
          'y no dañado', () async {
        final mapa = jsonDecode(_envoltorio(1).codificar()) as Map<String, Object?>;
        mapa['v'] = EnvoltorioDek.versionActual + 1;
        await enDisco().writeAsString(jsonEncode(mapa));

        expect(await archivo.estructura(), EstructuraEnvoltorio.posterior);
      });

      test('dado que el disco falla al mirarlo, cuando se mira, entonces está dañado y no '
          'lanza', () async {
        final roto = ArchivoEnvoltorioDek(
          directorio: () async => throw const FileSystemException('sin permiso'),
        );

        expect(await roto.estructura(), EstructuraEnvoltorio.danada);
      });
    });

    test('la excepción no lleva la ruta', () {
      const falla = ArchivoEnvoltorioException(
        operacion: 'leer',
        causa: FileSystemException('x', '/data/user/0/app/dek_envuelta.json'),
      );

      expect(falla.toString(), 'ArchivoEnvoltorioException(leer)');
    });
  });
}
