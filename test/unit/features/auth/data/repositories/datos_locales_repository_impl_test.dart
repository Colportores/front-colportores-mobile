// Borrado de datos locales (HU-AUTH-010) y conteo de lo que se perdería. Con SQLCipher real en un
// directorio temporal, como el resto de los tests de la DB.
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_helper.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/archivo_envoltorio_dek.dart';
import 'package:colportores_mobile/core/secure_storage/clave_db.dart';
import 'package:colportores_mobile/core/secure_storage/cripto_sodium.dart';
import 'package:colportores_mobile/core/secure_storage/custodia_clave_db.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/backup_drive_data_source.dart';
import 'package:colportores_mobile/features/auth/data/repositories/datos_locales_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/tickets/data/services/almacen_de_fotos_en_disco.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/ticket.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/logger_mudo.dart';
import '../../../../../helpers/proveedor_clave_db_falso.dart';
import '../../../../../helpers/tickets_falsos.dart';

final class _DriveFake implements BackupDriveDataSource {
  bool hay = true;
  Object? fallaAlBorrar;
  Object? fallaAlConsultar;
  int borrados = 0;

  @override
  Future<bool> existe() async {
    if (fallaAlConsultar != null) throw fallaAlConsultar!;
    return hay;
  }

  @override
  Future<void> borrar() async {
    if (fallaAlBorrar != null) throw fallaAlBorrar!;
    borrados++;
  }
}

/// Drive que anota en [eventos] cuándo se le pidió borrar.
final class _DriveQueAnota implements BackupDriveDataSource {
  _DriveQueAnota(this.eventos);

  final List<String> eventos;

  @override
  Future<bool> existe() async => true;

  @override
  Future<void> borrar() async => eventos.add('borrar respaldo');
}

void main() {
  late Directory directorio;
  late DatabaseHelper helper;
  late AlmacenSeguroEnMemoria almacen;
  late CustodiaClaveDb custodia;
  late _DriveFake drive;
  AppDatabase? db;
  late DatosLocalesRepositoryImpl repo;

  setUp(() async {
    directorio = await Directory.systemTemp.createTemp('colportores_wipe_test');
    helper = DatabaseHelper(
      directorio: () async => directorio,
      directorioTemporal: () async => directorio,
      logger: loggerMudo(),
    );
    almacen = AlmacenSeguroEnMemoria();
    custodia = CustodiaClaveDb(
      almacen,
      ArchivoEnvoltorioDek(directorio: () async => directorio),
      ProveedorClaveDbFalso(),
      CriptoSodium(),
      parametros: const ParametrosArgon2id(memoriaBytes: 64 * 1024, iteraciones: 1, paralelismo: 1),
      logger: loggerMudo(),
    );
    drive = _DriveFake();
    db = null;
    repo = DatosLocalesRepositoryImpl(
      helper,
      () => db,
      () async {
        await helper.cerrar();
        db = null;
      },
      custodia,
      drive,
      logger: loggerMudo(),
    );
  });

  tearDown(() async {
    await helper.cerrar();
    await directorio.delete(recursive: true);
  });

  /// Un trabajo de la cola del motor en [estado] (`sync_queue`, contrato §5.1).
  Future<void> encolar(String id, {String estado = 'PENDING'}) => db!.customStatement(
    'INSERT INTO sync_queue (id, client_op_id, entity, op, payload, created_at, state) '
    "VALUES ('$id', 'op-$id', 'jornada', 'insert', '{}', 0, '$estado')",
  );

  /// La DB abierta con [cantidad] trabajos pendientes de subir.
  Future<void> abrirConPendientes(int cantidad) async {
    db = await helper.abrir(ClaveDb(Uint8List.fromList(List<int>.filled(32, 7))));
    for (var i = 0; i < cantidad; i++) {
      await encolar('j$i');
    }
  }

  group('fotos de tickets sin subir (HU-AUTH-013)', () {
    Future<void> foto(String id, String estado) => db!.customStatement(
      'INSERT INTO ticket_foto_local (ticket_id, tipo_de_imagen, bytes, estado, creada_en) '
      "VALUES ('$id', 'image/jpeg', 1000, '$estado', 0)",
    );

    test('cuenta las fotos pendientes, no las subidas ni las rechazadas para siempre', () async {
      await abrirConPendientes(0);
      await foto('t1', 'PENDIENTE');
      await foto('t2', 'PENDIENTE');
      await foto('t3', 'SUBIDA');
      await foto('t4', 'RECHAZADA');

      final r = await repo.resumen();

      final resumen = r.getOrElse(() => throw StateError('era Left'));
      expect(resumen.fotosDeTicketsSinSubir, 2);
      expect(resumen.operacionesSinSincronizar, 0, reason: 'las fotos no son operaciones');
    });

    test('sin fotos, cero', () async {
      await abrirConPendientes(1);

      final r = await repo.resumen();

      final resumen = r.getOrElse(() => throw StateError('era Left'));
      expect(resumen.fotosDeTicketsSinSubir, 0);
      expect(resumen.operacionesSinSincronizar, 1);
    });
  });

  group('resumen', () {
    test('sin archivo de DB, no hay nada que perder', () async {
      final r = await repo.resumen();

      expect(
        r,
        const Right<Failure, ResumenDatosLocales>(
          ResumenDatosLocales(
            personas: 0,
            visitas: 0,
            operacionesSinSincronizar: 0,
            hayBackupEnDrive: true,
          ),
        ),
      );
    });

    test('con la DB abierta, cuenta los trabajos de la cola que el servidor no confirmó', () async {
      await abrirConPendientes(2);

      final r = await repo.resumen();

      expect(r.getOrElse(() => throw StateError('Left')).operacionesSinSincronizar, 2);
    });

    // #679: se contaban las filas de `jornada`, así que lo ya subido seguía «sin sincronizar» y el
    // borrado no se podía confirmar nunca.
    test(
      'dado todo ya subido (trabajos DONE y filas de negocio), no hay nada sin sincronizar',
      () async {
        await abrirConPendientes(0);
        await db!.customStatement(
          'INSERT INTO jornada (id, colportor_id, inicio, created_at, updated_at) '
          "VALUES ('j-subida', 'c1', 0, 0, 0)",
        );
        await encolar('hecho', estado: 'DONE');

        final r = await repo.resumen();

        expect(r.getOrElse(() => throw StateError('Left')).operacionesSinSincronizar, 0);
      },
    );

    test('cuentan como sin sincronizar los trabajos en vuelo, en espera y con error', () async {
      await abrirConPendientes(0);
      for (final estado in ['PENDING', 'IN_FLIGHT', 'BLOCKED', 'WAITING', 'INVALID', 'DONE']) {
        await encolar('t-$estado', estado: estado);
      }

      final r = await repo.resumen();

      expect(r.getOrElse(() => throw StateError('Left')).operacionesSinSincronizar, 5);
    });

    test('con el archivo pero sin la DB abierta, el conteo llega como desconocido', () async {
      await abrirConPendientes(0);
      await helper.cerrar();
      db = null;

      final r = await repo.resumen();

      expect(r.getOrElse(() => throw StateError('Left')).operacionesSinSincronizar, isNull);
    });

    test('si Drive no responde, se muestra como sin backup', () async {
      drive.fallaAlConsultar = Exception('drive caído');

      final r = await repo.resumen();

      expect(r.getOrElse(() => throw StateError('Left')).hayBackupEnDrive, isFalse);
    });
  });

  /// La DEK en el almacén y envuelta con la contraseña, como deja el primer login (ADR-006).
  Future<void> guardarDekYEnvoltorio() async {
    final dek = custodia.generarDek();
    await custodia.guardarDek(dek);
    await custodia.envolverConPassword(dek, 'secreto123');
  }

  /// HU-AUTH-010: se borra la DEK envuelta, en el almacén y en el archivo del envoltorio.
  Future<void> esperarDekOlvidada() async {
    expect(await custodia.leerDek(), isNull);
    expect(await custodia.hayEnvoltorioPorPassword(), isFalse);
  }

  group('borrar', () {
    test('con operaciones sin sincronizar, se niega: no cierra ni toca nada', () async {
      await abrirConPendientes(1);
      await guardarDekYEnvoltorio();

      final r = await repo.borrar(incluirBackupDrive: false);

      expect(
        r,
        const Left<Failure, ResultadoBorradoDatosLocales>(
          FailureBorradoConPendientes(pendientes: 1),
        ),
      );
      expect(helper.abierta, isTrue);
      expect(await helper.existe(), isTrue);
      expect(await custodia.leerDek(), isNotNull, reason: 'la DEK sigue ahí');
    });

    test('la carrera: una fila que entra DESPUÉS del resumen no se borra sin aviso', () async {
      await abrirConPendientes(0);
      await guardarDekYEnvoltorio();
      final resumen = await repo.resumen();
      expect(resumen.getOrElse(() => throw StateError('Left')).operacionesSinSincronizar, 0);

      // La pantalla de jornada, viva debajo en la pila, escribe (y encola) entre el resumen y el
      // borrado.
      await encolar('nueva');
      final r = await repo.borrar(incluirBackupDrive: false);

      expect(
        r,
        const Left<Failure, ResultadoBorradoDatosLocales>(
          FailureBorradoConPendientes(pendientes: 1),
        ),
      );
      expect(helper.abierta, isTrue, reason: 'no se cerró la DB');
      expect(await helper.existe(), isTrue, reason: 'la fila nueva sigue en el teléfono');
      final filas = await db!.customSelect('SELECT COUNT(*) AS n FROM sync_queue').getSingle();
      expect(filas.read<int>('n'), 1);
    });

    test(
      'sin poder contar (archivo presente, DB cerrada), se niega con «no se pudo revisar»',
      () async {
        await abrirConPendientes(0);
        await helper.cerrar();
        db = null;

        final r = await repo.borrar(incluirBackupDrive: false);

        expect(
          r,
          const Left<Failure, ResultadoBorradoDatosLocales>(FailureDatosLocalesIlegibles()),
        );
        expect(await helper.existe(), isTrue);
      },
    );

    group('fotos de tickets sin subir (decisión «Foto sin sub», 03/11; #806)', () {
      Future<void> foto(String id, String estado) => db!.customStatement(
        'INSERT INTO ticket_foto_local (ticket_id, tipo_de_imagen, bytes, estado, creada_en) '
        "VALUES ('$id', 'image/jpeg', 1000, '$estado', 0)",
      );

      test(
        'con fotos sin subir no borra nada: la DB, el almacén y Drive quedan como estaban',
        () async {
          await abrirConPendientes(0);
          await foto('t1', 'PENDIENTE');
          await foto('t2', 'PENDIENTE');
          await guardarDekYEnvoltorio();

          final r = await repo.borrar(incluirBackupDrive: true);

          expect(
            r,
            const Left<Failure, ResultadoBorradoDatosLocales>(
              FailureBorradoConPendientes(pendientes: 2),
            ),
          );
          expect(db, isNotNull, reason: 'no se cerró la DB');
          expect(await helper.existe(), isTrue);
          expect(await custodia.leerDek(), isNotNull, reason: 'la clave sigue en el almacén');
          expect(drive.borrados, 0);
        },
      );

      test('las subidas y las rechazadas para siempre no frenan el borrado', () async {
        await abrirConPendientes(0);
        await foto('t1', 'SUBIDA');
        await foto('t2', 'RECHAZADA');

        final r = await repo.borrar(incluirBackupDrive: false);

        expect(r.isRight(), isTrue);
        expect(await helper.existe(), isFalse);
      });

      test('si no se pueden contar las fotos no se sabe si se pierde algo: no borra', () async {
        await abrirConPendientes(0);
        await db!.customStatement('DROP TABLE ticket_foto_local');

        final r = await repo.borrar(incluirBackupDrive: false);

        expect(
          r,
          const Left<Failure, ResultadoBorradoDatosLocales>(FailureDatosLocalesIlegibles()),
        );
        expect(await helper.existe(), isTrue);
      });

      test(
        'con reintento y la DB ya cerrada (un borrado que ya empezó) no se vuelve a bloquear',
        () async {
          await abrirConPendientes(0);
          await foto('t1', 'PENDIENTE');
          await helper.cerrar();
          db = null;

          final r = await repo.borrar(incluirBackupDrive: false, reintento: true);

          expect(r.isRight(), isTrue);
          expect(await helper.existe(), isFalse);
        },
      );
    });

    test('con reintento (un borrado que ya empezó) no cuenta ni se vuelve a bloquear', () async {
      await abrirConPendientes(0);
      await helper.cerrar();
      db = null;

      final r = await repo.borrar(incluirBackupDrive: false, reintento: true);

      expect(r.isRight(), isTrue);
      expect(await helper.existe(), isFalse);
    });

    test(
      'dado un intento que falló después de cerrar la DB, reintentar termina el borrado',
      () async {
        await abrirConPendientes(0);
        await guardarDekYEnvoltorio();
        var intentos = 0;
        final conFallaAMitad = DatosLocalesRepositoryImpl(
          helper,
          () => db,
          () async {
            intentos++;
            await helper.cerrar();
            db = null;
            if (intentos == 1) throw const DbLocalException(operacion: 'cerrar');
          },
          custodia,
          drive,
          logger: loggerMudo(),
        );

        final primero = await conFallaAMitad.borrar(incluirBackupDrive: false);
        expect(primero.isLeft(), isTrue);
        expect(await helper.existe(), isTrue, reason: 'quedó a mitad: DB cerrada, archivo y DEK');

        final segundo = await conFallaAMitad.borrar(incluirBackupDrive: false, reintento: true);

        expect(segundo.isRight(), isTrue);
        expect(await helper.existe(), isFalse);
        await esperarDekOlvidada();
      },
    );

    test(
      'borra también la carpeta tickets/ con las fotos sin cifrar de los comprobantes',
      () async {
        await abrirConPendientes(0);
        await guardarDekYEnvoltorio();
        final fotos = AlmacenDeFotosEnDisco(directorio.path);
        await fotos.guardar('t-1', TipoDeImagen.jpeg, fotoDePrueba());
        await fotos.guardar('t-2', TipoDeImagen.png, fotoDePrueba(500));
        final carpeta = Directory('${directorio.path}${Platform.pathSeparator}tickets');
        expect(carpeta.listSync(), hasLength(2));
        final conFotos = DatosLocalesRepositoryImpl(
          helper,
          () => db,
          () async {
            await helper.cerrar();
            db = null;
          },
          custodia,
          drive,
          borrarFotosDeTickets: fotos.borrarTodo,
          logger: loggerMudo(),
        );

        final r = await conFotos.borrar(incluirBackupDrive: false);

        expect(r.isRight(), isTrue);
        expect(carpeta.existsSync(), isFalse);
        expect(await helper.existe(), isFalse);
      },
    );

    test('si no se pueden borrar las fotos de los tickets, el borrado falla y reintentar lo '
        'termina (nunca se da por borrado con fotos sueltas)', () async {
      await abrirConPendientes(0);
      await guardarDekYEnvoltorio();
      final fotos = AlmacenDeFotosEnDisco(directorio.path);
      await fotos.guardar('t-1', TipoDeImagen.jpeg, fotoDePrueba());
      var intentos = 0;
      final conFalla = DatosLocalesRepositoryImpl(
        helper,
        () => db,
        () async {
          await helper.cerrar();
          db = null;
        },
        custodia,
        drive,
        borrarFotosDeTickets: () async {
          intentos++;
          if (intentos == 1) throw const FileSystemException('bloqueada');
          await fotos.borrarTodo();
        },
        logger: loggerMudo(),
      );

      final primero = await conFalla.borrar(incluirBackupDrive: false);
      expect(primero.isLeft(), isTrue);
      expect(Directory('${directorio.path}${Platform.pathSeparator}tickets').existsSync(), isTrue);

      final segundo = await conFalla.borrar(incluirBackupDrive: false, reintento: true);

      expect(segundo.isRight(), isTrue);
      expect(Directory('${directorio.path}${Platform.pathSeparator}tickets').existsSync(), isFalse);
    });

    test(
      'sin pendientes, cierra y borra la DB, olvida la DEK y su envoltorio y respeta Drive',
      () async {
        await abrirConPendientes(0);
        await guardarDekYEnvoltorio();

        final r = await repo.borrar(incluirBackupDrive: false);

        expect(
          r,
          const Right<Failure, ResultadoBorradoDatosLocales>(ResultadoBorradoDatosLocales.completo),
        );
        expect(helper.abierta, isFalse);
        expect(await helper.existe(), isFalse);
        await esperarDekOlvidada();
        expect(drive.borrados, 0);
      },
    );

    test('borra también el último estado de cuenta y el reloj de la sesión; la sesión la borra el '
        'cierre de sesión que sigue (#122)', () async {
      await guardarDekYEnvoltorio();
      await almacen.escribir(ClaveSegura.estadoCuenta, 'u-1:activa');
      await almacen.escribir(ClaveSegura.relojSesion, '2026-09-25T12:00:00.000Z');
      await almacen.escribir(ClaveSegura.sesionAuth, 'sesion');
      await almacen.escribir(ClaveSegura.sesionMigrada, '1');

      final r = await repo.borrar(incluirBackupDrive: false);

      expect(r.isRight(), isTrue);
      expect(
        almacen.contenido.keys,
        unorderedEquals(<ClaveSegura>[ClaveSegura.sesionAuth, ClaveSegura.sesionMigrada]),
      );
    });

    test('es idempotente: reintentar sin nada que borrar no falla', () async {
      await repo.borrar(incluirBackupDrive: false);

      final r = await repo.borrar(incluirBackupDrive: false);

      expect(r.isRight(), isTrue);
    });

    test('incluyendo Drive, lo borra', () async {
      final r = await repo.borrar(incluirBackupDrive: true);

      expect(r.isRight(), isTrue);
      expect(drive.borrados, 1);
    });

    test('Drive sin red: lo local se borra igual y se informa', () async {
      drive.fallaAlBorrar = const SinConexionException();

      final r = await repo.borrar(incluirBackupDrive: true);

      expect(
        r,
        const Right<Failure, ResultadoBorradoDatosLocales>(
          ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion,
        ),
      );
    });

    test('Drive falla por otro motivo: lo local se borra igual y se informa', () async {
      drive.fallaAlBorrar = Exception('403');

      final r = await repo.borrar(incluirBackupDrive: true);

      expect(
        r,
        const Right<Failure, ResultadoBorradoDatosLocales>(
          ResultadoBorradoDatosLocales.backupDriveNoBorrado,
        ),
      );
    });

    group('permiso de Drive en Google (#184)', () {
      late List<String> eventos;
      Object? fallaAlRetirar;

      DatosLocalesRepositoryImpl conPermiso({bool localFalla = false}) {
        return DatosLocalesRepositoryImpl(
          helper,
          () => db,
          localFalla
              ? () async => throw const DbLocalException(operacion: 'cerrar')
              : () async {
                  await helper.cerrar();
                  db = null;
                },
          custodia,
          drive,
          retirarPermisoDrive: () async {
            eventos.add('permiso');
            if (fallaAlRetirar != null) throw fallaAlRetirar!;
          },
          logger: loggerMudo(),
        );
      }

      setUp(() {
        eventos = [];
        fallaAlRetirar = null;
      });

      test(
        'sin pedir borrar el respaldo, retira el permiso y NO borra lo que hay en Drive',
        () async {
          final r = await conPermiso().borrar(incluirBackupDrive: false);

          expect(r.isRight(), isTrue);
          expect(eventos, ['permiso']);
          expect(drive.borrados, 0);
        },
      );

      test('pidiendo borrar el respaldo, lo borra antes de retirar el permiso', () async {
        final repoConPermiso = DatosLocalesRepositoryImpl(
          helper,
          () => db,
          () async {
            await helper.cerrar();
            db = null;
          },
          custodia,
          _DriveQueAnota(eventos),
          retirarPermisoDrive: () async => eventos.add('permiso'),
          logger: loggerMudo(),
        );

        final r = await repoConPermiso.borrar(incluirBackupDrive: true);

        expect(r.isRight(), isTrue);
        expect(eventos, ['borrar respaldo', 'permiso']);
      });

      test('si Google no deja retirar el permiso, el borrado igual termina completo', () async {
        fallaAlRetirar = Exception('sin red');

        final r = await conPermiso().borrar(incluirBackupDrive: false);

        expect(
          r,
          const Right<Failure, ResultadoBorradoDatosLocales>(ResultadoBorradoDatosLocales.completo),
        );
        expect(eventos, ['permiso']);
      });

      test('si el borrado local falla, no retira el permiso: se reintenta entero', () async {
        final r = await conPermiso(localFalla: true).borrar(incluirBackupDrive: false);

        expect(r.isLeft(), isTrue);
        expect(eventos, isEmpty);
      });

      test('con trabajo sin sincronizar se niega y no toca el permiso', () async {
        await abrirConPendientes(1);

        final r = await conPermiso().borrar(incluirBackupDrive: false);

        expect(r.isLeft(), isTrue);
        expect(eventos, isEmpty);
      });
    });

    test('si el borrado local falla, devuelve Left', () async {
      final roto = DatosLocalesRepositoryImpl(
        helper,
        () => null,
        () async => throw const DbLocalException(operacion: 'cerrar'),
        custodia,
        drive,
        logger: loggerMudo(),
      );

      final r = await roto.borrar(incluirBackupDrive: false);

      expect(r.isLeft(), isTrue);
    });
  });

  test('BackupDriveNoDisponible no ofrece nada que borrar', () async {
    const drive = BackupDriveNoDisponible();

    expect(await drive.existe(), isFalse);
    await expectLater(drive.borrar(), completes);
  });
}
