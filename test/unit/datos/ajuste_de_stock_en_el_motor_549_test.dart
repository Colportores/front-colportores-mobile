// El stock de punta a punta con el código real de los dos lados de la frontera (HU-STK-004 y HU-STK-007, #549):
// el ajuste sube por el motor, el historial baja con el pull y «Mi stock» cuenta cada cosa una sola vez, antes y
// después de que el servidor la aplique. `movimiento_stock` es `push` con `alsoPull`.
import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart' show OperacionSync;
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/drift_sync_meta.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/stock/data/datasources/ajuste_de_stock_local_data_source_drift.dart';
import 'package:colportores_mobile/features/stock/data/datasources/mi_stock_local_data_source.dart';
import 'package:colportores_mobile/features/stock/data/repositories/mi_stock_repository_impl.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/stock/domain/usecases/ajustar_stock_use_case.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/logger_mudo.dart';

final _t0 = DateTime.utc(2026, 12, 3, 17, 0);
const _yo = 'juan';

/// El stock tal como lo entrega el servidor en el pull.
Map<String, Object?> _stock(int cantidad, {int version = 1, String producto = 'p-1'}) => {
  'id': 'st-$producto',
  'usuario_id': _yo,
  'producto_id': producto,
  'cantidad_disponible': cantidad,
  'cantidad_reservada': 0,
  'created_at': '2026-12-01T12:00:00+00:00',
  'updated_at': '2026-12-03T17:05:00+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': version,
};

/// Un movimiento tal como lo entrega el servidor en el pull (con lo que decide él: dueño y hora).
Map<String, Object?> _movimiento(
  String id,
  String tipo,
  int cantidad, {
  String? motivo,
  String? entregaId,
  String hora = '2026-12-03T17:05:00+00:00',
  int version = 1,
}) => {
  'id': id,
  'usuario_id': _yo,
  'producto_id': 'p-1',
  'tipo': tipo,
  'cantidad': cantidad,
  'fecha': hora,
  'motivo': motivo,
  'pedido_id': null,
  'transferencia_id': null,
  'entrega_id': entregaId,
  'devolucion_id': null,
  'created_at': hora,
  'updated_at': hora,
  'created_by': _yo,
  'deleted_at': null,
  'sync_version': version,
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeSyncTransport servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    servidor = FakeSyncTransport();
    red = FakeConnectivityPort();
    motor = SyncEngine(
      specs: registroDeLaApp(db.allTables.map((t) => t.actualTableName)),
      transport: servidor,
      jobs: DriftJobStore(db),
      store: DriftLocalStore(db, entidades: entidadesQueEscribeElMotor),
      connectivity: red,
      meta: DriftSyncMeta(db),
    );
    await db
        .into(db.productos)
        .insert(
          ProductosCompanion.insert(
            id: 'p-1',
            nombre: 'Salud y Hogar',
            createdAt: _t0,
            updatedAt: _t0,
          ),
        );
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  MiStockRepositoryImpl repositorio() => MiStockRepositoryImpl(
    MiStockLocalDataSource(db, ahora: () => _t0),
    AjusteDeStockLocalDataSourceDrift(db, encolador: EncoladorSyncMotor(motor)),
    logger: loggerMudo(),
  );

  Future<ProductoEnMiStock> miStock() async => (await repositorio().observar(_yo).first).single;

  AjustarStockUseCase ajustar() => AjustarStockUseCase(repositorio(), ahora: () => _t0);

  AjustarStockParams entran(int n, {String id = 'a-1', int tengo = 0}) => AjustarStockParams(
    ajusteId: id,
    colportorId: _yo,
    productoId: 'p-1',
    sentido: SentidoDeAjuste.entran,
    cantidad: n,
    motivo: MotivoDeAjuste.stockInicial,
    tengo: tengo,
  );

  test('el catálogo declara movimiento_stock como push con pull', () {
    final spec = specsDeLaApp.singleWhere((s) => s.entity == 'movimiento_stock');
    expect(spec.policy, SyncPolicy.push);
    expect(spec.alsoPull, isTrue);
    expect(spec.pullable, isTrue);
  });

  test(
    '«tengo 10»: el ajuste suma al instante, sube con las claves que el servidor acepta y no se cuenta dos '
    'veces cuando el stock baja',
    () async {
      final r = await ajustar()(entran(10));
      expect(r.isRight(), isTrue);

      // Antes de subir: sin fila del servidor, ya se ve 10, y la réplica no se escribió.
      final antes = await miStock();
      expect((antes.tengo, antes.delServidor, antes.sinSubir), (10, null, true));
      expect(await db.select(db.stocks).get(), isEmpty);

      final cola = await db.select(db.syncQueue).get();
      expect([for (final j in cola) (j.entity, j.op)], [('movimiento_stock', 'insert')]);
      final payload = jsonDecode(cola.single.payload) as Map<String, Object?>;
      expect(payload['tipo'], 'AJUSTE_ENTRADA');
      expect(payload['motivo'], 'STOCK_INICIAL');
      expect(payload['cantidad'], 10);
      expect(payload.keys, isNot(contains('usuario_id')));
      expect(payload.keys, isNot(contains('fecha')));

      // El servidor, al recibirlo, lo aplica: guarda el movimiento con su dueño y su hora, y mueve el stock (el
      // insert del teléfono sobre una fila que ya existe es un éxito idempotente).
      servidor
        ..seed('stock', [_stock(10)])
        ..seed('movimiento_stock', [
          _movimiento('a-1', 'AJUSTE_ENTRADA', 10, motivo: 'STOCK_INICIAL', version: 2),
        ]);
      final sincronizado = await motor.syncNow();
      expect(sincronizado.ok, isTrue);
      final enviado = servidor.batches.expand((b) => b.jobs).single;
      expect(enviado.entity, 'movimiento_stock');
      expect(enviado.payload.keys, isNot(contains('usuario_id')));
      expect(enviado.payload['cantidad'], 10);

      final despues = await miStock();
      expect((despues.tengo, despues.delServidor, despues.sinSubir), (10, 10, false));
      final movimientos = await db.select(db.movimientosStock).get();
      expect(movimientos, hasLength(1));
      expect(movimientos.single.fecha, isNotNull, reason: 'la hora la puso el servidor');
      // Lo que baja del servidor no vuelve a subir.
      expect(
        await (db.select(db.syncQueue)..where((q) => q.state.isIn(EstadoJob.sinAplicar))).get(),
        isEmpty,
      );
    },
  );

  test('un reintento con el mismo id no ajusta dos veces', () async {
    await ajustar()(entran(10));
    final segunda = await ajustar()(entran(10));

    expect(segunda.isRight(), isTrue);
    expect(await db.select(db.movimientosStock).get(), hasLength(1));
    expect(await db.select(db.syncQueue).get(), hasLength(1));
    expect((await miStock()).tengo, 10);
  });

  test(
    'sin señal: Ana entrega 3 y ve 6 hasta que sube, y después 6 sin descontar de nuevo',
    () async {
      servidor.seed('stock', [_stock(9)]);
      await motor.syncNow();
      expect((await miStock()).tengo, 9);

      await db
          .into(db.ventas)
          .insert(
            VentasCompanion.insert(
              id: 'v-1',
              espacioPersonaId: 'ep-1',
              numeroTalonario: '0042',
              montoTotal: 1000,
              fecha: _t0,
              colportorId: _yo,
              createdAt: _t0,
              updatedAt: _t0,
            ),
          );
      await db
          .into(db.entregas)
          .insert(
            EntregasCompanion.insert(
              id: 'e-1',
              ventaId: 'v-1',
              productoId: 'p-1',
              cantidad: 3,
              pendiente: const Value(false),
              fechaEntrega: Value(_t0),
              createdAt: _t0,
              updatedAt: _t0,
            ),
          );
      await EncoladorSyncMotor(motor).encolar('entrega', OperacionSync.insert, {
        'id': 'e-1',
        'venta_id': 'v-1',
        'producto_id': 'p-1',
        'cantidad': 3,
        'fecha_prevista': null,
        'fecha_entrega': _t0.toIso8601String(),
        'pendiente': false,
        'created_at': _t0.toIso8601String(),
        'updated_at': _t0.toIso8601String(),
        'created_by': null,
        'deleted_at': null,
        'sync_version': 0,
      });

      final sinSenal = await miStock();
      expect((sinSenal.tengo, sinSenal.delServidor, sinSenal.entregadoSinSubir), (6, 9, 3));

      // Vuelve la señal: sube la entrega y el servidor, que la descontó, baja el stock nuevo.
      servidor.seed('stock', [_stock(6, version: 2)]);
      final r = await motor.syncNow();
      expect(r.ok, isTrue);
      expect(servidor.rowsOf('entrega'), hasLength(1));

      final despues = await miStock();
      expect((despues.tengo, despues.delServidor, despues.sinSubir), (6, 6, false));
    },
  );

  test('lo que baja: los movimientos propios llegan con su clase, su cantidad y su hora', () async {
    servidor
      ..seed('stock', [_stock(8)])
      ..seed('movimiento_stock', [
        _movimiento('m-1', 'ENTRADA_PEDIDO', 10, hora: '2026-10-15T15:00:00+00:00'),
        _movimiento(
          'm-2',
          'SALIDA_ENTREGA',
          2,
          entregaId: 'e-9',
          hora: '2026-11-02T15:00:00+00:00',
        ),
      ]);

    await motor.syncNow();

    final lista = await MiStockLocalDataSource(
      db,
      ahora: () => _t0,
    ).observarMovimientos(_yo, 'p-1').first;
    expect(lista.map((m) => (m.id, m.clase, m.unidades)), [
      ('m-2', ClaseDeMovimiento.entrega, -2),
      ('m-1', ClaseDeMovimiento.pedidoRecibido, 10),
    ]);
    expect(lista.every((m) => !m.sinSubir), isTrue);
    expect((await miStock()).tengo, 8);
    expect(await db.select(db.syncQueue).get(), isEmpty, reason: 'el pull no encola nada');
  });

  test(
    'si el servidor rechaza el ajuste, no cuenta en lo que tengo, no dice «Ajustaste hoy» y el historial lo dice',
    () async {
      await ajustar()(entran(10));
      final cola = await db.select(db.syncQueue).get();
      servidor.rejectJob(cola.single.clientOpId, '23514', 'cantidad inválida');

      await motor.syncNow();

      final trabajo = (await db.select(db.syncQueue).get()).single;
      expect(trabajo.state, EstadoJob.invalid);
      expect(await repositorio().observar(_yo).first, isEmpty);
      final historial = await repositorio().observarMovimientos(_yo, 'p-1').first;
      expect(
        (historial.single.rechazado, historial.single.sinSubir, historial.single.unidades),
        (true, false, 10),
      );
    },
  );
}
