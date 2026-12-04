// Corregir el monto o el medio de un cobro de punta a punta (HU-COB-006, vista 30 C, #587; decisiones de
// Cristian, 27 y 28/10, «Cobro fijo» y «Corregir off»): el código real de los dos lados. El DAO escribe en la
// DB Drift y encola por el motor, que sube a un servidor falso. La corrección sube con la hora del teléfono
// (`corregido_at`), también la que se hizo sin señal y todavía con el cobro en la cola; y si el servidor la
// rechaza (`CB007`), el teléfono devuelve el cobro a como estaba y lo deja fijo.
import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart' show OperacionSync;
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/features/cobranzas/data/datasources/cobranza_correcciones_table.dart';
import 'package:colportores_mobile/features/cobranzas/data/datasources/cobranza_local_data_source_drift.dart';
import 'package:colportores_mobile/features/cobranzas/data/models/cobranza_model.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/mapa/data/services/house_status_updater_drift.dart';
import 'package:colportores_mobile/features/ventas/data/datasources/venta_local_data_source_drift.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/campo_falsos.dart';
import '../../helpers/logger_mudo.dart';
import '../../helpers/venta_falsos.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final hora = t0.add(const Duration(hours: 1));

  late AppDatabase db;
  late FakeSyncTransport servidor;
  late SyncEngine motor;
  late CobranzaLocalDataSourceDrift cobros;
  late EncoladorSyncMotor encolador;
  late DateTime reloj;

  setUp(() async {
    reloj = t0;
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    servidor = FakeSyncTransport(pkFieldPorEntidad: const {'house_status': 'ubicacion_id'});
    motor = SyncEngine(
      specs: registroDeLaApp(db.allTables.map((t) => t.actualTableName)),
      transport: servidor,
      jobs: DriftJobStore(db),
      store: DriftLocalStore(db, entidades: entidadesQueEscribeElMotor),
      clock: () => reloj,
    );
    encolador = EncoladorSyncMotor(motor);
    final casas = HouseStatusUpdaterDrift(db, encolador: encolador);
    cobros = CobranzaLocalDataSourceDrift(db, encolador: encolador, estadoDeLasCasas: casas);
    await sembrarCasa(db);
    await VentaLocalDataSourceDrift(
      db,
      encolador: encolador,
      estadoDeLasCasas: casas,
    ).registrar(ventaDe('v-1', monto: 150000), [itemDe('i-1', 'v-1', cantidad: 1, precio: 150000)]);
    await cobros.registrar(
      Cobranza(
        id: 'c-1',
        ventaId: 'v-1',
        montoCentavos: 60000,
        medio: MedioCobranza.efectivo,
        fecha: t0,
        auditoria: Auditoria(createdAt: t0, updatedAt: t0, createdBy: 'col-1'),
      ),
    );
  });
  tearDown(() async {
    await motor.dispose();
    await db.close();
  });

  Future<void> corregir({
    int monto = 100000,
    MedioCobranza medio = MedioCobranza.efectivo,
    String? referencia,
  }) async {
    reloj = hora;
    await cobros.corregir(
      cobranzaId: 'c-1',
      colportorId: 'col-1',
      ahora: hora,
      montoCentavos: monto,
      medio: medio,
      referenciaTransferencia: referencia,
    );
  }

  Map<String, Object?> enElServidor() =>
      servidor.rowsOf('cobranza').firstWhere((f) => f['id'] == 'c-1');

  /// Otro update del cobro, que no es una corrección (el ticket ligado, por ejemplo): la fila entera, con la
  /// `corregido_at` de la última corrección, como la encola la app.
  Future<void> updateAjeno() async {
    final fila = await db.select(db.cobranzas).getSingle();
    await encolador.encolar(
      'cobranza',
      OperacionSync.update,
      CobranzaModel.toJson(CobranzaLocalDataSourceDrift.aEntidad(fila)),
    );
  }

  Future<List<SyncQueueFila>> trabajos() =>
      (db.select(db.syncQueue)..where((q) => q.entity.equals('cobranza'))).get();

  test(
    'la corrección sube con la hora del teléfono y el servidor termina igual que el teléfono',
    () async {
      await motor.syncNow();
      expect(enElServidor()['monto'], 60000);
      expect(enElServidor()['corregido_at'], isNull);

      await corregir(monto: 100000, medio: MedioCobranza.transferencia, referencia: '88213');
      final r = await motor.syncNow();

      expect(r.ok, isTrue);
      expect(r.invalidated, 0);
      final f = enElServidor();
      expect(
        [f['monto'], f['medio'], f['referencia_transferencia']],
        [100000, 'TRANSFERENCIA', '88213'],
      );
      expect(f['corregido_at'], hora.toIso8601String());
      expect(f['anulado_at'], isNull);
    },
  );

  test(
    'sin señal: una corrección con el cobro todavía en la cola sube igual, con su hora (Corregir off)',
    () async {
      // El cobro nunca subió: la corrección se funde con él y el servidor lo recibe ya corregido.
      await corregir(monto: 90000);

      final r = await motor.syncNow();

      expect(r.ok, isTrue);
      final f = enElServidor();
      expect(f['monto'], 90000);
      expect(f['corregido_at'], hora.toIso8601String());
    },
  );

  test(
    'dos correcciones seguidas sin subir llegan como la última, con la hora de la última',
    () async {
      await motor.syncNow();
      await corregir(monto: 100000);
      reloj = hora.add(const Duration(minutes: 5));
      await cobros.corregir(
        cobranzaId: 'c-1',
        colportorId: 'col-1',
        ahora: reloj,
        montoCentavos: 90000,
        medio: MedioCobranza.efectivo,
      );

      await motor.syncNow();

      final f = enElServidor();
      expect(f['monto'], 90000);
      expect(f['corregido_at'], reloj.toIso8601String());
    },
  );

  test(
    'si el servidor la rechaza (CB007), el cobro vuelve a como estaba, queda fijo y lo dice',
    () async {
      await motor.syncNow();
      await corregir(monto: 100000, medio: MedioCobranza.transferencia, referencia: '1');
      final trabajo = (await trabajos()).singleWhere(
        (q) => q.op == 'update' && q.state == 'PENDING',
      );
      servidor.rejectJob(trabajo.clientOpId, 'CB007');

      final r = await motor.syncNow();
      expect(r.invalidated, 1);
      final hechas = await cobros.deshacerCorreccionesRechazadas(
        ahora: hora.add(const Duration(minutes: 1)),
      );

      expect(hechas, ['c-1']);
      final local = await db.select(db.cobranzas).getSingle();
      expect(
        [local.monto, local.medio, local.referenciaTransferencia, local.corregidoAt],
        [60000, 'EFECTIVO', null, null],
      );
      expect(enElServidor()['monto'], 60000, reason: 'el servidor nunca la aplicó');
      final d = (await cobros.detalle('c-1'))!;
      expect(d.rechazoDeLaCorreccion, 'CB007');
      expect(d.venta.saldoCentavos, 90000);
      expect(
        (await db.select(db.correccionesDeCobro).getSingle()).estado,
        EstadoCorreccionLocal.rechazada,
      );
      // El trabajo sigue rechazado en la cola (se ve en Sincronización) y nada nuevo se encoló.
      final cola = await trabajos();
      expect(cola.where((q) => q.state == 'INVALID'), hasLength(1));
      expect(cola.where((q) => q.state == 'PENDING'), isEmpty);
      await expectLater(
        cobros.corregir(
          cobranzaId: 'c-1',
          colportorId: 'col-1',
          ahora: hora.add(const Duration(minutes: 2)),
          montoCentavos: 70000,
          medio: MedioCobranza.efectivo,
        ),
        throwsA(isA<CobroFijoException>()),
      );
    },
  );

  test(
    'una corrección que el servidor confirmó no se deshace porque rechace otro update del cobro',
    () async {
      await motor.syncNow();
      await corregir(monto: 100000);
      final r1 = await motor.syncNow();
      expect(r1.invalidated, 0);
      expect(enElServidor()['monto'], 100000);

      // Después, otro update del cobro (lleva la `corregido_at` de la corrección) que el servidor rechaza.
      await updateAjeno();
      final ajeno = (await trabajos()).singleWhere((q) => q.state == 'PENDING');
      servidor.rejectJob(ajeno.clientOpId, 'CB005');
      final r2 = await motor.syncNow();
      expect(r2.invalidated, 1);

      final hechas = await cobros.deshacerCorreccionesRechazadas(
        ahora: hora.add(const Duration(minutes: 1)),
      );

      expect(hechas, isEmpty);
      final local = await db.select(db.cobranzas).getSingle();
      expect([local.monto, local.corregidoAt], [100000, hora]);
      expect(enElServidor()['monto'], 100000);
      expect(await cobros.observarCorreccionesPorDeshacer().first, 0);
      final d = (await cobros.detalle('c-1'))!;
      expect(d.rechazoDeLaCorreccion, isNull);
      expect(
        d.antes,
        isNotNull,
        reason: 'sigue diciendo «Antes decía…» de la corrección que sí quedó',
      );
    },
  );

  test(
    'con una corrección confirmada y otro update sin subir, la corrección nueva guarda su propio «antes»',
    () async {
      await motor.syncNow();
      await corregir(monto: 100000);
      await motor.syncNow();
      await updateAjeno();

      reloj = hora.add(const Duration(minutes: 5));
      await cobros.corregir(
        cobranzaId: 'c-1',
        colportorId: 'col-1',
        ahora: reloj,
        montoCentavos: 80000,
        medio: MedioCobranza.efectivo,
      );
      expect((await cobros.detalle('c-1'))!.antes!.montoCentavos, 100000);

      // El servidor rechaza esa segunda: el cobro vuelve a lo que tiene el servidor ($ 1.000), no a $ 600.
      final job = (await trabajos()).singleWhere((q) => q.state == 'PENDING');
      servidor.rejectJob(job.clientOpId, 'CB007');
      await motor.syncNow();
      final hechas = await cobros.deshacerCorreccionesRechazadas(
        ahora: reloj.add(const Duration(minutes: 1)),
      );

      expect(hechas, ['c-1']);
      expect((await db.select(db.cobranzas).getSingle()).monto, 100000);
      expect(enElServidor()['monto'], 100000);
    },
  );
}
