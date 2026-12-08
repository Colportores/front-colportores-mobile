import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show Variable;

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/custodia_clave_db.dart';
import '../../../../datos/sync_queue_table.dart' show EstadoJob;
import '../../domain/entities/resumen_datos_locales.dart';
import '../../domain/repositories/datos_locales_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/backup_drive_data_source.dart';

/// Implementación de [DatosLocalesRepository] sobre la DB cifrada ([DatabaseHelper]; la abierta y
/// su cierre llegan como funciones, desde `dbLocalProvider`), la custodia de su clave
/// ([CustodiaClaveDb]) y el backup en Drive ([BackupDriveDataSource]).
///
/// ## Qué se cuenta hoy
///
/// - **Operaciones sin sincronizar**: los trabajos de la cola del motor (`sync_queue`) que el
///   servidor todavía no confirmó: todo estado salvo `DONE` (`PENDING`, `IN_FLIGHT`, en espera
///   —`BLOCKED`/`WAITING`— e `INVALID`; HU-AUTH-010). Las filas de negocio ya subidas no cuentan:
///   antes se contaban las de `jornada` y el borrado quedaba bloqueado para siempre (#679).
/// - **Personas y visitas**: sus tablas todavía no existen (HU-UBI, HU-VIS), así que no puede haber
///   ninguna en el teléfono.
///
/// Sin el archivo de la DB no hay nada que perder (cero de todo). Con el archivo pero sin la DB
/// abierta no se puede contar: el conteo llega como `null` y la pantalla **bloquea** el borrado
/// hasta poder contar (decisión de Cristian del 29/09, vista 19).
final class DatosLocalesRepositoryImpl implements DatosLocalesRepository {
  DatosLocalesRepositoryImpl(
    this._helper,
    this._dbAbierta,
    this._cerrarDb,
    this._custodia,
    this._backupDrive, {
    this.retirarPermisoDrive,
    this.borrarFotosDeTickets,
    AppLogger? logger,
  }) : _log = logger ?? AppLogger.instance;

  final DatabaseHelper _helper;
  final AppDatabase? Function() _dbAbierta;
  final Future<void> Function() _cerrarDb;
  final CustodiaClaveDb _custodia;
  final BackupDriveDataSource _backupDrive;

  /// Retira el permiso de Drive en Google (#184, decisión del agente de decisiones). De mejor
  /// esfuerzo; nunca borra el respaldo de Drive.
  final Future<void> Function()? retirarPermisoDrive;

  /// Borra la carpeta `tickets/` con las copias de las fotos de los comprobantes (imágenes sin
  /// cifrar, fuera de la DB; #426). Falla si no puede: sin esto «borrar todo» dejaría fotos.
  final Future<void> Function()? borrarFotosDeTickets;
  final AppLogger _log;

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    try {
      return Right(
        ResumenDatosLocales(
          personas: 0,
          visitas: 0,
          operacionesSinSincronizar: await _contarSinSincronizar(),
          hayBackupEnDrive: await _hayBackup(),
          fotosDeTicketsSinSubir: await _contarFotosSinSubir(),
        ),
      );
    } on Object catch (e, st) {
      _log.error(LogModulo.db, 'RESUMEN_LOCAL_FAIL', 'no se pudo contar lo local', const {}, e, st);
      return const Left(FailureDatosLocalesIlegibles());
    }
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    // La guarda: se cuenta acá, pegado al cierre de la DB, y no solo en el resumen que vio el
    // usuario (puede haberse sumado una fila en el medio). Sin poder contar (`null`), tampoco.
    //
    // Solo un reintento con la DB **ya cerrada** saltea el conteo: es el que sigue a una falla a
    // mitad del borrado (no se puede abrir de nuevo para contar). Si el cierre falló y la DB
    // sigue abierta, el colportor pudo cargar trabajo nuevo en el medio: se cuenta como la
    // primera vez (QA del PR #260).
    final saltaConteo = reintento && _dbAbierta() == null;
    final pendientes = saltaConteo ? 0 : await _contarSinSincronizar();
    if (!saltaConteo && pendientes != 0) {
      _log.warn(LogModulo.db, 'WIPE_RECHAZADO', 'hay trabajo sin sincronizar: no se borró nada', {
        'pendientes': pendientes,
      });
      // Sin poder contar no se sabe si se pierde algo: "no se pudo revisar", no "hay pendientes".
      return pendientes == null
          ? const Left(FailureDatosLocalesIlegibles())
          : Left(FailureBorradoConPendientes(pendientes: pendientes));
    }
    // Las fotos de tickets sin subir también frenan el borrado (decisión de Cristian «Foto sin sub»,
    // 03/11; seguimiento #806): sin la foto la coordinadora rechaza el ticket. Mismo criterio que las
    // operaciones: sin poder contarlas no se sabe si se pierde algo.
    if (!saltaConteo) {
      final fotos = await _contarFotos();
      if (fotos != 0) {
        _log.warn(
          LogModulo.db,
          'WIPE_RECHAZADO',
          'hay fotos de tickets sin subir: no se borró nada',
          {'fotos': fotos},
        );
        return fotos == null
            ? const Left(FailureDatosLocalesIlegibles())
            : Left(FailureBorradoConPendientes(pendientes: fotos));
      }
    }

    // 1. Lo local. Cada paso tolera que lo suyo ya no esté, así que reintentar tras una falla a
    // mitad termina el trabajo: sin DB abierta `cerrar` no hace nada, sin archivo `borrar` tampoco,
    // y no hay ninguna guarda que un intento a medias pueda dejar trabada.
    try {
      await _cerrarDb();
      await _helper.borrar();
      await _custodia.olvidarDatosDelUsuario();
      // Las fotos de los tickets viven fuera de la DB cifrada, sin cifrar: se borran también.
      await borrarFotosDeTickets?.call();
      // Caché de tiles del mapa: llega con el mapa (Sprint 5, ADR-011); hoy no existe.
    } on Object catch (e, st) {
      _log.error(LogModulo.db, 'WIPE_FAIL', 'el borrado local falló', const {}, e, st);
      return Left(FailureInesperado(causa: e));
    }

    // 2. Drive, si se pidió. Su falla no revierte lo local (HU-AUTH-010).
    var resultado = ResultadoBorradoDatosLocales.completo;
    if (incluirBackupDrive) {
      try {
        await _backupDrive.borrar();
      } on SinConexionException {
        resultado = ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion;
        _log.warn(LogModulo.backup, 'WIPE_DRIVE_OFFLINE', 'no se pudo borrar el backup: sin red');
      } on Object catch (e, st) {
        resultado = ResultadoBorradoDatosLocales.backupDriveNoBorrado;
        _log.error(
          LogModulo.backup,
          'WIPE_DRIVE_FAIL',
          'no se pudo borrar el backup',
          const {},
          e,
          st,
        );
      }
    }

    // 3. El permiso de Drive en Google. Va después de borrar el respaldo (hace falta el permiso
    // para borrarlo) y no depende de `incluirBackupDrive`: sin datos en el teléfono el permiso no
    // tiene para qué quedar. Los archivos que estén en el Drive no se tocan. Su falla no cuenta.
    await _retirarPermiso();

    // `audit_log` todavía no existe en la DB (y la DB se acaba de borrar): el evento queda en el
    // log con los campos de la HU salvo `device_id`, que la app todavía no tiene.
    _log.info(LogModulo.db, 'local_data_wipe', 'datos locales borrados', {
      'included_drive_backup': incluirBackupDrive,
      'drive_ok': resultado == ResultadoBorradoDatosLocales.completo,
      'pendientes_descartados': pendientes,
    });
    return Right(resultado);
  }

  Future<void> _retirarPermiso() async {
    final retirar = retirarPermisoDrive;
    if (retirar == null) return;
    try {
      await retirar();
    } on Object catch (e) {
      _log.warn(LogModulo.backup, 'WIPE_PERMISO_DRIVE', 'no se pudo retirar el permiso de Drive', {
        'error': e.runtimeType.toString(),
      });
    }
  }

  /// Fotos de tickets que todavía no subieron (`ticket_foto_local` en `PENDIENTE`; la cola de fotos
  /// las sube sola con conexión). Las rechazadas para siempre no cuentan: no hay cómo subirlas.
  /// Sin la DB abierta no hay nada que contar acá (de eso ya avisa el conteo de operaciones).
  Future<int> _contarFotosSinSubir() async {
    final db = _dbAbierta();
    if (db == null) return 0;
    final fila = await db
        .customSelect(
          'SELECT COUNT(*) AS n FROM ticket_foto_local WHERE estado = ?',
          variables: [Variable.withString('PENDIENTE')],
        )
        .getSingle();
    return fila.read<int>('n');
  }

  /// Como [_contarFotosSinSubir], pero `null` si contar falló (no se sabe si se pierde algo).
  Future<int?> _contarFotos() async {
    try {
      return await _contarFotosSinSubir();
    } on Object catch (e, st) {
      _log.error(
        LogModulo.db,
        'CONTEO_FOTOS_FAIL',
        'no se pudo contar las fotos sin subir',
        const {},
        e,
        st,
      );
      return null;
    }
  }

  /// `null` si no se puede saber: el archivo está pero la DB no está abierta, o contar falló.
  Future<int?> _contarSinSincronizar() async {
    try {
      final db = _dbAbierta();
      if (db == null) return await _helper.existe() ? null : 0;
      final fila = await db
          .customSelect(
            'SELECT COUNT(*) AS n FROM sync_queue WHERE state <> ?',
            variables: [Variable.withString(EstadoJob.done)],
          )
          .getSingle();
      return fila.read<int>('n');
    } on Object catch (e, st) {
      _log.error(
        LogModulo.db,
        'CONTEO_LOCAL_FAIL',
        'no se pudo contar lo pendiente',
        const {},
        e,
        st,
      );
      return null;
    }
  }

  /// Si Drive no responde, se trata como que no hay backup: la opción de incluirlo no aparece y el
  /// borrado local sigue siendo posible. Lo único que se pierde es ofrecer borrar el backup, y el
  /// usuario no puede hacer nada con eso: solo va al log.
  Future<bool> _hayBackup() async {
    try {
      return await _backupDrive.existe();
    } on Object catch (e, st) {
      _log.error(
        LogModulo.db,
        'BACKUP_DRIVE_FAIL',
        'no se pudo consultar el backup',
        const {},
        e,
        st,
      );
      return false;
    }
  }
}
