// Test de la custodia de la DEK (ADR-006): almacén seguro en memoria, envoltorio en un directorio
// temporal, Argon2id de juguete y el cifrado de la DEK real (libsodium).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/archivo_envoltorio_dek.dart';
import 'package:colportores_mobile/core/secure_storage/clave_db.dart';
import 'package:colportores_mobile/core/secure_storage/cripto_sodium.dart';
import 'package:colportores_mobile/core/secure_storage/custodia_clave_db.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/core/secure_storage/generacion_datos_locales.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../../helpers/logger_mudo.dart';
import '../../../helpers/proveedor_clave_db_falso.dart';

/// Almacén que falla al borrar una clave puntual y deja el resto en el almacén interno. Simula el
/// Keystore muriéndose a mitad de `olvidar()`, para ver con qué estado queda el dispositivo.
final class _AlmacenQueFallaAlBorrar implements AlmacenSeguro {
  _AlmacenQueFallaAlBorrar(this._interno, {required this.fallaEn});

  final AlmacenSeguroEnMemoria _interno;
  final ClaveSegura fallaEn;

  @override
  Future<String?> leer(ClaveSegura clave) => _interno.leer(clave);

  @override
  Future<void> escribir(ClaveSegura clave, String valor) => _interno.escribir(clave, valor);

  @override
  Future<void> borrar(ClaveSegura clave) {
    if (clave == fallaEn) {
      throw AlmacenSeguroException(operacion: 'borrar', clave: clave);
    }
    return _interno.borrar(clave);
  }

  @override
  Future<void> borrarTodo() => _interno.borrarTodo();
}

/// Almacén que falla en la escritura número [fallaEnEscritura] (contando desde 1) y deja escrito
/// lo anterior: un Keystore que se corta a mitad de la reconstrucción.
final class _AlmacenQueFallaAlEscribir implements AlmacenSeguro {
  _AlmacenQueFallaAlEscribir(this._interno, {required this.fallaEnEscritura});

  final AlmacenSeguroEnMemoria _interno;
  final int fallaEnEscritura;
  int _escrituras = 0;

  @override
  Future<String?> leer(ClaveSegura clave) => _interno.leer(clave);

  @override
  Future<void> escribir(ClaveSegura clave, String valor) {
    if (++_escrituras == fallaEnEscritura) {
      throw AlmacenSeguroException(operacion: 'escribir', clave: clave);
    }
    return _interno.escribir(clave, valor);
  }

  @override
  Future<void> borrar(ClaveSegura clave) => _interno.borrar(clave);

  @override
  Future<void> borrarTodo() => _interno.borrarTodo();
}

/// Almacén en el que, justo después de `borrarTodo`, el refresco automático de Supabase guarda una
/// sesión nueva y adelanta el reloj. Es **solo ese orden** de la carrera de `reconstruirAlmacen`
/// (#122): un refresco antes de `borrarTodo`, o un cierre de sesión en el medio, no están cubiertos
/// (ver el dartdoc del método).
final class _AlmacenConRefrescoConcurrente implements AlmacenSeguro {
  _AlmacenConRefrescoConcurrente(this._interno);

  final AlmacenSeguroEnMemoria _interno;

  @override
  Future<String?> leer(ClaveSegura clave) => _interno.leer(clave);

  @override
  Future<void> escribir(ClaveSegura clave, String valor) => _interno.escribir(clave, valor);

  @override
  Future<void> borrar(ClaveSegura clave) => _interno.borrar(clave);

  @override
  Future<void> borrarTodo() async {
    await _interno.borrarTodo();
    await _interno.escribir(ClaveSegura.sesionAuth, 'sesion-nueva');
    await _interno.escribir(ClaveSegura.relojSesion, '2026-09-25T13:00:00.000Z');
  }
}

const _parametros = ParametrosArgon2id(memoriaBytes: 64 * 1024, iteraciones: 1, paralelismo: 1);

void main() {
  late Directory dir;
  late AlmacenSeguroEnMemoria almacen;
  late ArchivoEnvoltorioDek archivo;
  late ProveedorClaveDbFalso proveedor;
  late CustodiaClaveDb custodia;

  CustodiaClaveDb custodiaCon(
    AlmacenSeguro almacen, {
    ParametrosArgon2id? parametros,
    GeneracionDatosLocales? generacion,
  }) => CustodiaClaveDb(
    almacen,
    archivo,
    proveedor,
    CriptoSodium(),
    parametros: parametros ?? _parametros,
    generacion: generacion,
    logger: loggerMudo(),
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('custodia_');
    almacen = AlmacenSeguroEnMemoria();
    archivo = ArchivoEnvoltorioDek(directorio: () async => dir);
    proveedor = ProveedorClaveDbFalso();
    custodia = custodiaCon(almacen);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> contenidoDelEnvoltorio() =>
      File(p.join(dir.path, ArchivoEnvoltorioDek.nombreArchivoPorDefecto)).readAsString();

  group('CustodiaClaveDb — DEK en el almacén seguro', () {
    test('dado un dispositivo nuevo, no hay DEK', () async {
      expect(await custodia.leerDek(), isNull);
    });

    test('cuando genera una DEK, tiene 32 bytes, es distinta cada vez y no la guarda', () async {
      final a = custodia.generarDek();
      final b = custodia.generarDek();

      expect(a.bytes, hasLength(32));
      expect(a.bytes, isNot(b.bytes));
      expect(almacen.contenido, isEmpty);
    });

    test('dada una DEK guardada, cuando se lee, vuelve la misma y se puede destruir', () async {
      final dek = custodia.generarDek();
      await custodia.guardarDek(dek);

      final leida = await custodia.leerDek();

      expect(leida!.bytes, dek.bytes);
      expect(almacen.contenido[ClaveSegura.dekDb], base64Encode(dek.bytes));
      expect(leida.destruir, returnsNormally);
    });

    test(
      'cuando guarda otra DEK sin marca puesta, reemplaza la anterior (reintento desde cero)',
      () async {
        await custodia.guardarDek(custodia.generarDek());
        final segunda = custodia.generarDek();

        await custodia.guardarDek(segunda);

        expect((await custodia.leerDek())!.bytes, segunda.bytes);
      },
    );

    group('dado un dispositivo ya inicializado', () {
      late ClaveDb original;

      setUp(() async {
        original = custodia.generarDek();
        await custodia.guardarDek(original);
        await custodia.marcarDbInicializada();
      });

      test('cuando se intenta guardar otra DEK, lanza StateError y no pisa la de la DB', () async {
        await expectLater(custodia.guardarDek(custodia.generarDek()), throwsA(isA<StateError>()));
        expect((await custodia.leerDek())!.bytes, original.bytes);
      });

      test('cuando se olvida primero, la puede reemplazar', () async {
        await custodia.olvidar();

        await expectLater(custodia.guardarDek(custodia.generarDek()), completes);
      });
    });

    group('dado que lo guardado no es una DEK', () {
      test('cuando no es base64, lanza DekCorruptaException sin el valor', () async {
        await almacen.escribir(ClaveSegura.dekDb, 'no es base64!!');

        await expectLater(
          custodia.leerDek(),
          throwsA(
            isA<DekCorruptaException>().having(
              (e) => e.toString(),
              'toString',
              isNot(contains('!!')),
            ),
          ),
        );
      });

      test('cuando no tiene 32 bytes, lanza DekCorruptaException', () async {
        await almacen.escribir(ClaveSegura.dekDb, base64Encode(List<int>.filled(16, 0)));

        await expectLater(custodia.leerDek(), throwsA(isA<DekCorruptaException>()));
      });
    });
  });

  group('CustodiaClaveDb — envoltorio por contraseña', () {
    test(
      'dado un equipo sin envoltorio, no lo hay y desenvolver lanza SinEnvoltorioException',
      () async {
        expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
        await expectLater(
          custodia.desenvolverConPassword('secreto123'),
          throwsA(isA<SinEnvoltorioException>()),
        );
      },
    );

    test('cuando envuelve con la contraseña, la misma contraseña la desenvuelve', () async {
      final dek = custodia.generarDek();

      await custodia.envolverConPassword(dek, 'secreto123');
      final recuperada = await custodia.desenvolverConPassword('secreto123');

      expect(await custodia.hayEnvoltorioPorPassword(), isTrue);
      expect(recuperada.bytes, dek.bytes);
      expect(dek.destruida, isFalse, reason: 'envolver no toca la DEK de quien la pasó');
    });

    test('dada otra contraseña, lanza EnvoltorioNoAbreException', () async {
      await custodia.envolverConPassword(custodia.generarDek(), 'secreto123');

      await expectLater(
        custodia.desenvolverConPassword('otra-cosa'),
        throwsA(isA<EnvoltorioNoAbreException>()),
      );
    });

    test('el archivo lleva la cabecera con los parámetros y nunca la DEK en claro', () async {
      final dek = custodia.generarDek();

      await custodia.envolverConPassword(dek, 'secreto123');
      final texto = await contenidoDelEnvoltorio();
      final envoltorio = EnvoltorioDek.decodificar(texto);

      expect(envoltorio.parametros, _parametros);
      expect(envoltorio.algoritmo, EnvoltorioDek.algoritmoActual);
      expect(envoltorio.sal, hasLength(EnvoltorioDek.bytesSal));
      expect(texto, isNot(contains(base64Encode(dek.bytes))));
      expect(texto, isNot(contains('secreto123')));
    });

    test('cada envoltorio usa una sal nueva', () async {
      final dek = custodia.generarDek();

      await custodia.envolverConPassword(dek, 'secreto123');
      final primera = EnvoltorioDek.decodificar(await contenidoDelEnvoltorio()).sal;
      await custodia.envolverConPassword(dek, 'secreto123');
      final segunda = EnvoltorioDek.decodificar(await contenidoDelEnvoltorio()).sal;

      expect(primera, isNot(segunda));
    });

    test('la clave derivada se destruye al terminar, salga bien o mal', () async {
      await custodia.envolverConPassword(custodia.generarDek(), 'secreto123');
      await expectLater(custodia.desenvolverConPassword('otra'), throwsA(anything));

      expect(proveedor.entregadas, hasLength(2));
      expect(proveedor.entregadas.every((c) => c.destruida), isTrue);
    });

    test(
      'dado un envoltorio armado con otros parámetros, desenvuelve con los de su cabecera',
      () async {
        const viejos = ParametrosArgon2id(memoriaBytes: 32 * 1024, iteraciones: 2, paralelismo: 1);
        final dek = custodia.generarDek();
        await custodiaCon(almacen, parametros: viejos).envolverConPassword(dek, 'secreto123');

        final recuperada = await custodia.desenvolverConPassword('secreto123');

        expect(recuperada.bytes, dek.bytes);
        expect(proveedor.parametrosPedidos.last, viejos);
      },
    );

    test(
      'dado un envoltorio de un algoritmo desconocido, lanza EnvoltorioCorruptoException',
      () async {
        await custodia.envolverConPassword(custodia.generarDek(), 'secreto123');
        final json = jsonDecode(await contenidoDelEnvoltorio()) as Map<String, Object?>;
        json['alg'] = 'rot13';
        await File(
          p.join(dir.path, ArchivoEnvoltorioDek.nombreArchivoPorDefecto),
        ).writeAsString(jsonEncode(json));

        await expectLater(
          custodia.desenvolverConPassword('secreto123'),
          throwsA(isA<EnvoltorioCorruptoException>()),
        );
      },
    );

    test('dado que la derivación falla, la falla se propaga y no se escribe nada', () async {
      proveedor.falla = const CriptoException('derivar', 'sin memoria');

      await expectLater(
        custodia.envolverConPassword(custodia.generarDek(), 'secreto123'),
        throwsA(isA<CriptoException>()),
      );
      expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
    });
  });

  group('CustodiaClaveDb — envoltorio que viaja con el backup (HU-SYNC-006)', () {
    test('sin envoltorio en el equipo, no hay texto que subir', () async {
      expect(await custodia.leerEnvoltorioCodificado(), isNull);
    });

    test(
      'el texto que se sube es el del archivo y otro equipo lo abre con la contraseña',
      () async {
        final dek = custodia.generarDek();
        await custodia.envolverConPassword(dek, 'secreto123');

        final texto = await custodia.leerEnvoltorioCodificado();
        final recuperada = await custodia.abrirEnvoltorio(
          EnvoltorioDek.decodificar(texto!),
          'secreto123',
        );

        expect(texto, EnvoltorioDek.decodificar(await contenidoDelEnvoltorio()).codificar());
        expect(texto, isNot(contains(base64Encode(dek.bytes))), reason: 'nunca la DEK en claro');
        expect(recuperada.bytes, dek.bytes);
      },
    );

    test('un archivo roto no se sube: lanza EnvoltorioCorruptoException', () async {
      await File(
        p.join(dir.path, ArchivoEnvoltorioDek.nombreArchivoPorDefecto),
      ).writeAsString('esto no es un envoltorio');

      await expectLater(
        custodia.leerEnvoltorioCodificado(),
        throwsA(isA<EnvoltorioCorruptoException>()),
      );
    });

    test('con otra contraseña, el envoltorio de Drive no abre', () async {
      await custodia.envolverConPassword(custodia.generarDek(), 'secreto123');
      final envoltorio = EnvoltorioDek.decodificar((await custodia.leerEnvoltorioCodificado())!);

      await expectLater(
        custodia.abrirEnvoltorio(envoltorio, 'otra'),
        throwsA(isA<EnvoltorioNoAbreException>()),
      );
      expect(proveedor.entregadas.every((c) => c.destruida), isTrue);
    });
  });

  group('CustodiaClaveDb — marca de inicialización', () {
    test('dado un dispositivo nuevo, no está inicializado', () async {
      expect(await custodia.dbInicializada(), isFalse);
    });

    test('cuando se marca, queda inicializado', () async {
      await custodia.marcarDbInicializada();

      expect(await custodia.dbInicializada(), isTrue);
    });

    group('dado que la marca guardada no es la esperada', () {
      setUp(() async {
        await almacen.escribir(ClaveSegura.dbInicializada, 'cualquier cosa');
      });

      test('cuando se consulta, lanza MarcaInicializacionCorruptaException', () async {
        await expectLater(
          custodia.dbInicializada(),
          throwsA(isA<MarcaInicializacionCorruptaException>()),
        );
      });

      test(
        'cuando se intenta guardar una DEK, la guarda no se desactiva: lanza y no escribe',
        () async {
          await expectLater(
            custodia.guardarDek(custodia.generarDek()),
            throwsA(isA<MarcaInicializacionCorruptaException>()),
          );
          expect(almacen.contenido.containsKey(ClaveSegura.dekDb), isFalse);
        },
      );

      test('cuando se olvida, se sale del estado corrupto sin leer la marca', () async {
        await custodia.olvidar();

        expect(await custodia.dbInicializada(), isFalse);
        await expectLater(custodia.guardarDek(custodia.generarDek()), completes);
      });
    });
  });

  test('cuando se registra el consentimiento de S10, queda en el almacén', () async {
    await custodia.registrarConsentimientoAlmacenSoftware();

    expect(almacen.contenido[ClaveSegura.consentimientoAlmacenSoftware], 'true');
  });

  group('CustodiaClaveDb.reconstruirAlmacen (recuperación guiada)', () {
    test('conserva el consentimiento de S10 (#81)', () async {
      final dek = custodia.generarDek();
      await custodia.registrarConsentimientoAlmacenSoftware();

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.consentimientoAlmacenSoftware], 'true');
    });

    test('conserva tal cual el último estado de cuenta (HU-AUTH-008)', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.estadoCuenta, 'u-1:pendiente');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.estadoCuenta], 'u-1:pendiente');
      expect((await custodia.leerDek())!.bytes, dek.bytes);
    });

    test('conserva tal cual la sesión, su reloj y la marca de migrada (HU-AUTH-007): recuperar '
        'los datos no cierra la sesión', () async {
      final dek = custodia.generarDek();
      const sesion = '{"access_token":"a","refresh_token":"r"}';
      await almacen.escribir(ClaveSegura.sesionAuth, sesion);
      await almacen.escribir(ClaveSegura.relojSesion, '2026-09-25T12:00:00.000Z');
      await almacen.escribir(ClaveSegura.sesionMigrada, 'true');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.sesionAuth], sesion);
      expect(almacen.contenido[ClaveSegura.relojSesion], '2026-09-25T12:00:00.000Z');
      expect(almacen.contenido[ClaveSegura.sesionMigrada], 'true');
    });

    test('conserva el correo y el motivo del último cierre forzado (#302): recuperar los datos '
        'no borra el aviso de «Sesión vencida»', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.ultimoCorreo, 'ana@example.com');
      await almacen.escribir(ClaveSegura.cierreForzado, 'inactividad|2026-10-07T08:02:30.000Z');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.ultimoCorreo], 'ana@example.com');
      expect(almacen.contenido[ClaveSegura.cierreForzado], 'inactividad|2026-10-07T08:02:30.000Z');
    });

    test('conserva la hora del último enlace de recuperación pedido (#281): recuperar los datos '
        'no reinicia la espera de 60 s', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.ultimoEnvioRecuperacion, '2026-10-08T10:30:15.000Z');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.ultimoEnvioRecuperacion], '2026-10-08T10:30:15.000Z');
    });

    test('conserva los candados del reenvío de verificación (#249): recuperar los datos no '
        'libera una dirección que Supabase todavía bloquea', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(
        ClaveSegura.bloqueoReenvioVerificacion,
        '{"ana@correo.com":"2026-10-08T11:00:00.000Z"}',
      );

      await custodia.reconstruirAlmacen(dek);

      expect(
        almacen.contenido[ClaveSegura.bloqueoReenvioVerificacion],
        '{"ana@correo.com":"2026-10-08T11:00:00.000Z"}',
      );
    });

    test('conserva las zonas ya avisadas (#251): recuperar los datos no repite «Te asignaron la '
        'zona…»', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.zonasAvisadas, '{"insc-1":"zona-1","insc-2":null}');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.zonasAvisadas], '{"insc-1":"zona-1","insc-2":null}');
    });

    test(
      'conserva las preferencias de los recordatorios (HU-NOT-004) al recuperar los datos',
      () async {
        final dek = custodia.generarDek();
        await almacen.escribir(ClaveSegura.recordatoriosActivados, '0');
        await almacen.escribir(ClaveSegura.anticipacionRecordatorios, '90');

        await custodia.reconstruirAlmacen(dek);

        expect(almacen.contenido[ClaveSegura.recordatoriosActivados], '0');
        expect(almacen.contenido[ClaveSegura.anticipacionRecordatorios], '90');
      },
    );

    test(
      'conserva hasta dónde se revisaron los recordatorios (HU-NOT-005) al recuperar los datos',
      () async {
        final dek = custodia.generarDek();
        await almacen.escribir(ClaveSegura.ultimaConciliacionRecordatorios, '1790000000000');

        await custodia.reconstruirAlmacen(dek);

        expect(almacen.contenido[ClaveSegura.ultimaConciliacionRecordatorios], '1790000000000');
      },
    );

    test('conserva lo contestado sobre las notificaciones (HU-NOT-001): recuperar los datos no '
        'vuelve a pedir el permiso ni a mostrar el aviso cerrado', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.permisoNotificaciones, 'ahora_no');
      await almacen.escribir(ClaveSegura.avisoNotificacionesCerrado, '1');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.permisoNotificaciones], 'ahora_no');
      expect(almacen.contenido[ClaveSegura.avisoNotificacionesCerrado], '1');
    });
    test(
      'conserva quién escondió el aviso de privacidad (#445): recuperar los datos no lo vuelve a '
      'mostrar',
      () async {
        final dek = custodia.generarDek();
        await almacen.escribir(ClaveSegura.avisoPrivacidadOculto, '["u-1"]');

        await custodia.reconstruirAlmacen(dek);

        expect(almacen.contenido[ClaveSegura.avisoPrivacidadOculto], '["u-1"]');
      },
    );

    test('conserva el modo ahorro de datos (HU-SYNC-008): recuperar los datos no vuelve a gastar '
        'datos móviles sin que la persona lo pida', () async {
      final dek = custodia.generarDek();
      await almacen.escribir(ClaveSegura.modoAhorroDatos, '1');

      await custodia.reconstruirAlmacen(dek);

      expect(almacen.contenido[ClaveSegura.modoAhorroDatos], '1');
    });

    for (final (escritura, queda) in [(1, 'nada'), (2, 'la marca sin DEK')]) {
      test('dado que el Keystore falla en la escritura $escritura, queda $queda: nunca "DEK sin '
          'marca", que se tomaría por una inicialización cortada (#81)', () async {
        final fragil = custodiaCon(
          _AlmacenQueFallaAlEscribir(almacen, fallaEnEscritura: escritura),
        );

        await expectLater(
          fragil.reconstruirAlmacen(custodia.generarDek()),
          throwsA(isA<AlmacenSeguroException>()),
        );

        expect(almacen.contenido.containsKey(ClaveSegura.dekDb), isFalse);
        expect(almacen.contenido.containsKey(ClaveSegura.dbInicializada), escritura == 2);
      });
    }

    // Solo el orden "refresco después de borrarTodo": el único que cubre reconstruirAlmacen.
    test('dado que el refresco de Supabase guarda una sesión nueva después de borrarTodo, no la '
        'pisa con la vieja (#122)', () async {
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion-vieja');
      await almacen.escribir(ClaveSegura.relojSesion, '2026-09-25T12:00:00.000Z');
      await almacen.escribir(ClaveSegura.estadoCuenta, 'u-1:activa');
      final conRefresco = custodiaCon(_AlmacenConRefrescoConcurrente(almacen));

      await conRefresco.reconstruirAlmacen(custodia.generarDek());

      expect(almacen.contenido[ClaveSegura.sesionAuth], 'sesion-nueva');
      expect(almacen.contenido[ClaveSegura.relojSesion], '2026-09-25T13:00:00.000Z');
      expect(almacen.contenido[ClaveSegura.estadoCuenta], 'u-1:activa');
    });

    test('limpia el almacén y lo reescribe con la DEK y la marca; el envoltorio queda', () async {
      final dek = custodia.generarDek();
      await custodia.envolverConPassword(dek, 'secreto123');
      await almacen.escribir(ClaveSegura.dekDb, 'basura');

      await custodia.reconstruirAlmacen(dek);

      expect(
        almacen.contenido.keys,
        unorderedEquals(<ClaveSegura>[ClaveSegura.dekDb, ClaveSegura.dbInicializada]),
      );
      expect((await custodia.leerDek())!.bytes, dek.bytes);
      expect(await custodia.dbInicializada(), isTrue);
      expect(await custodia.hayEnvoltorioPorPassword(), isTrue);
      expect(dek.destruida, isFalse);
    });
  });

  group('CustodiaClaveDb.olvidar', () {
    test('cuando se olvida, borra la marca, la DEK, el consentimiento y el envoltorio', () async {
      final dek = custodia.generarDek();
      await custodia.guardarDek(dek);
      await custodia.envolverConPassword(dek, 'secreto123');
      await custodia.registrarConsentimientoAlmacenSoftware();
      await custodia.marcarDbInicializada();

      await custodia.olvidar();

      expect(await custodia.leerDek(), isNull);
      expect(await custodia.dbInicializada(), isFalse);
      expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
      expect(almacen.contenido, isEmpty);
    });

    test('dado un Keystore roto, borra igual el envoltorio y relanza la falla (#81)', () async {
      await custodia.envolverConPassword(custodia.generarDek(), 'secreto123');
      almacen.simularFalla = true;

      await expectLater(custodia.olvidar(), throwsA(isA<AlmacenSeguroException>()));

      expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
    });

    group('dado que el almacén muere después del primer borrado', () {
      // Fija el orden marca → DEK. Si fuera al revés, el estado parcial sería "sin DEK + marca
      // puesta", y guardarDek() lanzaría StateError siempre.
      late CustodiaClaveDb custodiaFragil;

      setUp(() async {
        await custodia.guardarDek(custodia.generarDek());
        await custodia.marcarDbInicializada();
        custodiaFragil = custodiaCon(_AlmacenQueFallaAlBorrar(almacen, fallaEn: ClaveSegura.dekDb));
      });

      test('cuando se olvida, propaga la falla y la marca ya no está', () async {
        await expectLater(custodiaFragil.olvidar(), throwsA(isA<AlmacenSeguroException>()));

        expect(almacen.contenido.containsKey(ClaveSegura.dbInicializada), isFalse);
        expect(almacen.contenido.containsKey(ClaveSegura.dekDb), isTrue);
      });

      test('cuando se olvida a medias, el dispositivo puede rehacerse', () async {
        await expectLater(custodiaFragil.olvidar(), throwsA(isA<AlmacenSeguroException>()));

        expect(await custodia.dbInicializada(), isFalse);
        await expectLater(custodia.guardarDek(custodia.generarDek()), completes);
      });
    });
  });

  group('CustodiaClaveDb.olvidarDatosDelUsuario (HU-AUTH-010, #122)', () {
    test('borra lo de la DB, el estado de cuenta y el reloj; la sesión y la marca de migrada '
        'quedan', () async {
      final dek = custodia.generarDek();
      await custodia.guardarDek(dek);
      await custodia.envolverConPassword(dek, 'secreto123');
      await custodia.marcarDbInicializada();
      await custodia.registrarConsentimientoAlmacenSoftware();
      await almacen.escribir(ClaveSegura.estadoCuenta, 'u-1:activa');
      await almacen.escribir(ClaveSegura.relojSesion, '2026-09-25T12:00:00.000Z');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');
      await almacen.escribir(ClaveSegura.sesionMigrada, '1');

      await custodia.olvidarDatosDelUsuario();

      expect(
        almacen.contenido.keys,
        unorderedEquals(<ClaveSegura>[ClaveSegura.sesionAuth, ClaveSegura.sesionMigrada]),
      );
      expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
    });

    test('es idempotente: sin nada que borrar, no falla', () async {
      await custodia.olvidarDatosDelUsuario();

      await expectLater(custodia.olvidarDatosDelUsuario(), completes);
    });

    test(
      'la marca de la baja confirmada (HU-AUTH-013, #806) no se borra acá: la borra «Eliminar mi '
      'cuenta» al final, con la sesión cerrada',
      () async {
        await almacen.escribir(ClaveSegura.borradoPorTerminar, 'drive=1');
        await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

        await custodia.olvidarDatosDelUsuario();

        expect(almacen.contenido[ClaveSegura.borradoPorTerminar], 'drive=1');
        expect(
          CustodiaClaveDb.quedanFueraDelBorradoDeDatos,
          contains(ClaveSegura.borradoPorTerminar),
        );
      },
    );

    test('borra también el correo de la última cuenta (vista 19)', () async {
      await almacen.escribir(ClaveSegura.ultimoCorreo, 'ana@example.com');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.ultimoCorreo), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también el motivo del último cierre forzado (#302)', () async {
      await almacen.escribir(ClaveSegura.cierreForzado, 'revocada|2026-10-07T08:02:30.000Z');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.cierreForzado), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también la hora del último enlace de recuperación pedido (#281): es de la '
        'persona que se va', () async {
      await almacen.escribir(ClaveSegura.ultimoEnvioRecuperacion, '2026-10-08T10:30:15.000Z');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.ultimoEnvioRecuperacion), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también los candados del reenvío de verificación (#249): son de la persona que '
        'se va', () async {
      await almacen.escribir(
        ClaveSegura.bloqueoReenvioVerificacion,
        '{"ana@correo.com":"2026-10-08T11:00:00.000Z"}',
      );
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.bloqueoReenvioVerificacion), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también las zonas ya avisadas (#251): son de la persona que se va', () async {
      await almacen.escribir(ClaveSegura.zonasAvisadas, '{"insc-1":"zona-1"}');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.zonasAvisadas), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también lo contestado sobre las notificaciones (HU-NOT-001): la próxima persona '
        'que entre en este teléfono ve el pedido', () async {
      await almacen.escribir(ClaveSegura.permisoNotificaciones, 'sistema');
      await almacen.escribir(ClaveSegura.avisoNotificacionesCerrado, '1');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.permisoNotificaciones), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.avisoNotificacionesCerrado), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también las preferencias de los recordatorios (HU-NOT-004)', () async {
      await almacen.escribir(ClaveSegura.recordatoriosActivados, '0');
      await almacen.escribir(ClaveSegura.anticipacionRecordatorios, '60');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.recordatoriosActivados), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.anticipacionRecordatorios), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('borra también hasta dónde se revisaron los recordatorios (HU-NOT-005)', () async {
      await almacen.escribir(ClaveSegura.ultimaConciliacionRecordatorios, '1790000000000');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.ultimaConciliacionRecordatorios), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('«Empezar de nuevo» (olvidar) no toca las preferencias de los recordatorios', () async {
      await almacen.escribir(ClaveSegura.recordatoriosActivados, '0');
      await almacen.escribir(ClaveSegura.anticipacionRecordatorios, '60');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.recordatoriosActivados], '0');
      expect(almacen.contenido[ClaveSegura.anticipacionRecordatorios], '60');
    });

    test('borra también el modo ahorro de datos (HU-SYNC-008): la próxima persona que entre en '
        'este teléfono arranca con el comportamiento estándar', () async {
      await almacen.escribir(ClaveSegura.modoAhorroDatos, '1');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

      await custodia.olvidarDatosDelUsuario();

      expect(almacen.contenido.containsKey(ClaveSegura.modoAhorroDatos), isFalse);
      expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
    });

    test('«Empezar de nuevo» (olvidar) no toca el modo ahorro de datos', () async {
      await almacen.escribir(ClaveSegura.modoAhorroDatos, '1');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.modoAhorroDatos], '1');
    });

    test('«Empezar de nuevo» (olvidar) no toca lo contestado sobre las notificaciones', () async {
      await almacen.escribir(ClaveSegura.permisoNotificaciones, 'sistema');
      await almacen.escribir(ClaveSegura.avisoNotificacionesCerrado, '1');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.permisoNotificaciones], 'sistema');
      expect(almacen.contenido[ClaveSegura.avisoNotificacionesCerrado], '1');
    });
    test(
      'borra también quién escondió el aviso de privacidad (#445): es de la persona que se va',
      () async {
        await almacen.escribir(ClaveSegura.avisoPrivacidadOculto, '["u-1"]');
        await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');

        await custodia.olvidarDatosDelUsuario();

        expect(almacen.contenido.containsKey(ClaveSegura.avisoPrivacidadOculto), isFalse);
        expect(almacen.contenido.containsKey(ClaveSegura.sesionAuth), isTrue);
      },
    );

    test('«Empezar de nuevo» (olvidar) no toca las zonas ya avisadas', () async {
      await almacen.escribir(ClaveSegura.zonasAvisadas, '{"insc-1":"zona-1"}');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.zonasAvisadas], '{"insc-1":"zona-1"}');
    });

    test('«Empezar de nuevo» (olvidar) no toca los candados del reenvío de verificación', () async {
      await almacen.escribir(
        ClaveSegura.bloqueoReenvioVerificacion,
        '{"ana@correo.com":"2026-10-08T11:00:00.000Z"}',
      );

      await custodia.olvidar();

      expect(
        almacen.contenido[ClaveSegura.bloqueoReenvioVerificacion],
        '{"ana@correo.com":"2026-10-08T11:00:00.000Z"}',
      );
    });

    test('«Empezar de nuevo» (olvidar) no toca la hora del último enlace de recuperación '
        'pedido', () async {
      await almacen.escribir(ClaveSegura.ultimoEnvioRecuperacion, '2026-10-08T10:30:15.000Z');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.ultimoEnvioRecuperacion], '2026-10-08T10:30:15.000Z');
    });

    test('«Empezar de nuevo» (olvidar) no toca el motivo del último cierre forzado', () async {
      await almacen.escribir(ClaveSegura.cierreForzado, 'revocada|2026-10-07T08:02:30.000Z');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.cierreForzado], 'revocada|2026-10-07T08:02:30.000Z');
    });

    test('«Empezar de nuevo» (olvidar) no toca el correo de la última cuenta', () async {
      await almacen.escribir(ClaveSegura.ultimoCorreo, 'ana@example.com');

      await custodia.olvidar();

      expect(almacen.contenido[ClaveSegura.ultimoCorreo], 'ana@example.com');
    });
  });

  group('CustodiaClaveDb.olvidarDatosDelUsuario — generación de los datos locales (#319)', () {
    late GeneracionDatosLocales generacion;

    setUp(() {
      generacion = GeneracionDatosLocales();
      custodia = custodiaCon(almacen, generacion: generacion);
    });

    test('dado un borrado de datos, cuando termina, la generación ya no es la de antes', () async {
      final antes = generacion.valor;

      await custodia.olvidarDatosDelUsuario();

      expect(generacion.valor, isNot(antes));
    });

    test('dado un borrado en curso, la generación ya cambió antes de que termine: lo que se '
        'pida mientras tanto tampoco vale', () async {
      final antes = generacion.valor;

      final borrado = custodia.olvidarDatosDelUsuario();
      final alEmpezar = generacion.valor;
      await borrado;

      expect(alEmpezar, isNot(antes));
      expect(generacion.valor, isNot(alEmpezar));
    });

    test('dado un borrado que falla a mitad, la generación cambia igual', () async {
      final antes = generacion.valor;
      final fragil = custodiaCon(
        _AlmacenQueFallaAlBorrar(almacen, fallaEn: ClaveSegura.relojSesion),
        generacion: generacion,
      );

      await expectLater(fragil.olvidarDatosDelUsuario(), throwsA(isA<AlmacenSeguroException>()));

      expect(generacion.valor, isNot(antes));
    });

    test('«Empezar de nuevo» (olvidar) no toca el estado de cuenta ni la generación', () async {
      await almacen.escribir(ClaveSegura.estadoCuenta, 'u-1:activa');
      final antes = generacion.valor;

      await custodia.olvidar();

      expect(generacion.valor, antes);
      expect(almacen.contenido[ClaveSegura.estadoCuenta], 'u-1:activa');
    });
  });

  group('CustodiaClaveDb — cada ClaveSegura tiene un destino (#122)', () {
    // Una clave nueva que no se sume a ninguna lista se borraría en silencio al reconstruir, o
    // sobreviviría al borrado de datos sin que nadie lo haya decidido.
    test('al reconstruir el almacén: es de la DB o se conserva, nunca las dos', () {
      expect([
        ClaveSegura.dekDb,
        ClaveSegura.dbInicializada,
        ...CustodiaClaveDb.seConservanAlReconstruir,
      ], unorderedEquals(ClaveSegura.values));
    });

    test('al borrar los datos: la borra olvidar(), la borra el borrado de datos o queda fuera con '
        'motivo, una sola de las tres', () {
      expect([
        ...CustodiaClaveDb.seBorranAlOlvidar,
        ...CustodiaClaveDb.seBorranAlBorrarDatos,
        ...CustodiaClaveDb.quedanFueraDelBorradoDeDatos,
      ], unorderedEquals(ClaveSegura.values));
    });

    test(
      'la marca de la baja confirmada (HU-AUTH-013, #806) sobrevive a reconstruir el almacén',
      () {
        expect(CustodiaClaveDb.seConservanAlReconstruir, contains(ClaveSegura.borradoPorTerminar));
        expect(CustodiaClaveDb.seBorranAlOlvidar, isNot(contains(ClaveSegura.borradoPorTerminar)));
      },
    );

    test('la revocación pendiente de un cierre sin conexión (HU-AUTH-006, #854) sobrevive a '
        'reconstruir el almacén y al borrado de datos', () {
      expect(CustodiaClaveDb.seConservanAlReconstruir, contains(ClaveSegura.revocacionPendiente));
      expect(
        CustodiaClaveDb.quedanFueraDelBorradoDeDatos,
        contains(ClaveSegura.revocacionPendiente),
        reason: 'borrarla dejaría viva en el servidor una sesión que la persona ya cerró',
      );
      expect(
        CustodiaClaveDb.seBorranAlBorrarDatos,
        isNot(contains(ClaveSegura.revocacionPendiente)),
      );
      expect(CustodiaClaveDb.seBorranAlOlvidar, isNot(contains(ClaveSegura.revocacionPendiente)));
    });

    test('la cuenta de Drive del respaldo (HU-SYNC-004) sobrevive a reconstruir el almacén y se '
        'va con el borrado de datos', () {
      expect(CustodiaClaveDb.seConservanAlReconstruir, contains(ClaveSegura.respaldoDrive));
      expect(CustodiaClaveDb.seBorranAlBorrarDatos, contains(ClaveSegura.respaldoDrive));
      expect(CustodiaClaveDb.seBorranAlOlvidar, isNot(contains(ClaveSegura.respaldoDrive)));
    });

    test('la marca de que el asistente de recuperación se resolvió (HU-SYNC-006) sobrevive a '
        'reconstruir el almacén y se va con el borrado de datos', () {
      expect(CustodiaClaveDb.seConservanAlReconstruir, contains(ClaveSegura.recuperacionResuelta));
      expect(CustodiaClaveDb.seBorranAlBorrarDatos, contains(ClaveSegura.recuperacionResuelta));
      expect(CustodiaClaveDb.seBorranAlOlvidar, isNot(contains(ClaveSegura.recuperacionResuelta)));
    });
  });

  group('CustodiaClaveDb — invariantes de seguridad', () {
    test(
      'el almacén solo guarda la DEK y la marca: nunca la contraseña ni la clave derivada',
      () async {
        final dek = custodia.generarDek();
        await custodia.guardarDek(dek);
        await custodia.envolverConPassword(dek, 'secreto123');
        await custodia.marcarDbInicializada();

        expect(
          almacen.contenido.keys,
          unorderedEquals(<ClaveSegura>[ClaveSegura.dekDb, ClaveSegura.dbInicializada]),
        );
        expect(almacen.contenido.values, isNot(contains(contains('secreto123'))));
      },
    );

    test('cuando el almacén seguro falla, la falla se propaga sin inventar una DEK', () async {
      almacen.simularFalla = true;
      final falla = throwsA(isA<AlmacenSeguroException>());

      await expectLater(custodia.leerDek(), falla);
      await expectLater(custodia.guardarDek(custodia.generarDek()), falla);
      await expectLater(custodia.marcarDbInicializada(), falla);
      await expectLater(custodia.reconstruirAlmacen(custodia.generarDek()), falla);
      await expectLater(custodia.olvidar(), falla);
    });
  });

  test('las excepciones de la custodia dicen el motivo sin el valor leído', () {
    expect(
      const DekCorruptaException('no es base64').toString(),
      'DekCorruptaException(no es base64)',
    );
    expect(
      const MarcaInicializacionCorruptaException('x').toString(),
      'MarcaInicializacionCorruptaException(x)',
    );
    expect(const SinEnvoltorioException().toString(), 'SinEnvoltorioException()');
  });

  test('una DEK leída del almacén no comparte buffer con otra lectura', () async {
    await custodia.guardarDek(ClaveDb(Uint8List.fromList(List<int>.filled(32, 9))));

    final a = await custodia.leerDek();
    final b = await custodia.leerDek();
    a!.destruir();

    expect(b!.bytes, List<int>.filled(32, 9), reason: 'destruir una no rompe la otra');
  });
}
