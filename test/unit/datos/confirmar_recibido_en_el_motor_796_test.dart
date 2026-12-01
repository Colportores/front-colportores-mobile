// Confirmar lo recibido de un pedido despachado con el motor real de sync (HU-STK-009, #796; backend-supabase
// 0216): el código real de los dos lados de la frontera. El pedido baja DESPACHADO por el pull, la colportora lo
// confirma SIN señal, el stock del teléfono ya lo muestra sumado, y al volver la señal sube primero cada línea
// con su `cantidad_recibida` y al final el pedido en `RECIBIDO` con la hora de la confirmación. Cuando el
// servidor ya sumó el stock, el teléfono deja de sumar para no contarlo dos veces.
import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/logger_mudo.dart';

final _ahora = DateTime.utc(2026, 11, 28, 17, 40, 12);

Map<String, Object?> _pedido({String estado = 'DESPACHADO', int version = 7, String? recibidoEn}) =>
    {
      'id': 'ped-1',
      'colportor_id': 'col-1',
      'coordinador_id': 'coord-1',
      'fecha_pedido': '2026-11-20T12:00:00+00:00',
      'estado': estado,
      'monto_total': 1184000,
      'origen': 'COLPORTOR',
      'excede_limite': false,
      'monto_autorizado': 1184000,
      'numero': 231,
      'despachado_en': '2026-11-25T10:00:00+00:00',
      'recibido_en': recibidoEn,
      'monto_faltante': null,
      'created_at': '2026-11-20T12:00:00+00:00',
      'updated_at': '2026-11-25T10:00:00+00:00',
      'created_by': 'col-1',
      'deleted_at': null,
      'sync_version': version,
    };

Map<String, Object?> _linea(
  String id,
  String producto,
  int cantidad, {
  int? recibida,
  int version = 3,
}) => {
  'id': id,
  'pedido_id': 'ped-1',
  'producto_id': producto,
  'cantidad': cantidad,
  'precio_unitario': 100000,
  'cantidad_recibida': recibida,
  'colportor_id': 'col-1',
  'cantidad_autorizada': null,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-25T10:00:00+00:00',
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': version,
};

Map<String, Object?> _stock(String producto, int cantidad, {int version = 1}) => {
  'id': 'st-$producto',
  'usuario_id': 'col-1',
  'producto_id': producto,
  'cantidad_disponible': cantidad,
  'cantidad_reservada': 0,
  'created_at': '2026-11-01T12:00:00+00:00',
  'updated_at': '2026-11-25T10:00:00+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': version,
};

/// El servidor falso, pero con el `update` como el de verdad: lo que el teléfono manda se funde sobre la fila
/// que el servidor tenía (el falso la reemplaza por el payload, y el pull le devolvería al teléfono una fila
/// sin `pedido_id`).
final class _Servidor extends FakeSyncTransport {
  @override
  Future<PushResult> push(PushBatch batch) async {
    final antes = {
      for (final j in batch.jobs)
        '${j.entity}/${j.payload['id']}': [
          for (final f in rowsOf(j.entity))
            if (f['id'] == j.payload['id']) f,
        ],
    };
    PushResult? r;
    Object? error;
    try {
      r = await super.push(batch);
    } on Object catch (e) {
      // El lote se aplicó aunque la respuesta se haya perdido: la fila se funde igual.
      error = e;
    }
    for (final j in batch.jobs) {
      final previa = antes['${j.entity}/${j.payload['id']}']!;
      if (j.op != Op.update || previa.isEmpty || !appliedOpIds.contains(j.clientOpId)) continue;
      final actual = rowsOf(j.entity).singleWhere((f) => f['id'] == j.payload['id']);
      seed(j.entity, [
        {...previa.single, ...actual},
      ]);
    }
    if (error != null) throw error;
    return r!;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late _Servidor servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;
  late ConfirmarRecepcionDelPedidoUseCase confirmar;
  late PedidoRepositoryImpl pedidos;
  late StockLocalDataSource stock;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    servidor = _Servidor();
    red = FakeConnectivityPort();
    motor = SyncEngine(
      specs: registroDeLaApp(db.allTables.map((t) => t.actualTableName)),
      transport: servidor,
      jobs: DriftJobStore(db),
      store: DriftLocalStore(db, entidades: entidadesQueEscribeElMotor),
      connectivity: red,
    );
    final local = PedidoLocalDataSourceDrift(db, encolador: EncoladorSyncMotor(motor));
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    confirmar = ConfirmarRecepcionDelPedidoUseCase(
      RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
    stock = StockLocalDataSource(db);
    servidor
      ..seed('pedido_casa_editora', [_pedido()])
      ..seed('pedido_item', [
        _linea('l-1', 'p-salud', 4),
        _linea('l-2', 'p-hijos', 2),
        _linea('l-3', 'p-vida', 20),
      ])
      ..seed('stock', [_stock('p-salud', 2)]);
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  Future<Pedido> pedido() async => (await pedidos.observar('col-1').first).single;

  Future<Map<String, int>> stockDeHoy() async => {
    for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible,
  };

  Future<List<SyncQueueFila>> cola() => (db.select(
    db.syncQueue,
  )..orderBy([(j) => OrderingTerm.asc(j.createdAt), (j) => OrderingTerm.asc(j.id)])).get();

  Future<void> confirmarLoQueLlego([Pedido? pedidoDeLaPantalla]) async {
    final r = await confirmar(
      ConfirmarRecepcionParams(
        pedido: pedidoDeLaPantalla ?? await pedido(),
        recibidoPorLinea: const {'l-1': 4, 'l-2': 1, 'l-3': 20},
      ),
    );
    expect(r.isRight(), isTrue, reason: '$r');
  }

  test('el catálogo declara las dos entidades como push con pull de lo propio', () {
    for (final entidad in ['pedido_casa_editora', 'pedido_item']) {
      final spec = specsDeLaApp.singleWhere((s) => s.entity == entidad);
      expect(spec.policy, SyncPolicy.push, reason: entidad);
      expect(spec.alsoPull, isTrue, reason: entidad);
    }
  });

  test(
    'sin señal se confirma, el stock lo muestra sumado y las tres escrituras esperan en la cola, '
    'las líneas antes que el pedido',
    () async {
      expect((await motor.syncNow()).ok, isTrue);
      expect((await pedido()).estado, EstadoDelPedido.despachado);
      expect(await stockDeHoy(), {'p-salud': 2});

      servidor.offline();
      await confirmarLoQueLlego();

      final r = await motor.syncNow();
      expect(r.ok, isFalse, reason: 'sin señal el sync no sube');
      expect((await pedido()).estado, EstadoDelPedido.recibido);
      expect(await stockDeHoy(), {'p-salud': 6, 'p-hijos': 1, 'p-vida': 20});
      final trabajos = await cola();
      expect(
        [for (final j in trabajos) (j.entity, j.op, j.state)],
        [
          ('pedido_item', 'update', EstadoJob.pending),
          ('pedido_item', 'update', EstadoJob.pending),
          ('pedido_item', 'update', EstadoJob.pending),
          ('pedido_casa_editora', 'update', EstadoJob.pending),
        ],
      );
      expect(
        [for (final j in trabajos.take(3)) (jsonDecode(j.payload) as Map)['cantidad_recibida']],
        [4, 1, 20],
      );
      final delPedido = jsonDecode(trabajos.last.payload) as Map<String, Object?>;
      expect(delPedido['estado'], 'RECIBIDO');
      expect(delPedido['recibido_en'], '2026-11-28T17:40:12.000Z');
      expect(delPedido.keys, isNot(contains('monto_total')));
      // El servidor todavía no sabe nada.
      expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'DESPACHADO');
      expect(
        servidor.rowsOf('pedido_item').map((f) => f['cantidad_recibida']),
        everyElement(isNull),
      );
    },
  );

  test(
    'al volver la señal sube cada línea y al final el pedido; después el teléfono no suma dos veces',
    () async {
      await motor.syncNow();
      servidor.offline();
      await confirmarLoQueLlego();
      await motor.syncNow();

      servidor.online();
      final r = await motor.syncNow();

      expect(r.ok, isTrue, reason: '$r');
      final subio = servidor.batches.last.jobs;
      expect(
        [for (final j in subio) j.entity],
        ['pedido_item', 'pedido_item', 'pedido_item', 'pedido_casa_editora'],
      );
      expect([for (final j in subio) j.op], everyElement(Op.update));
      expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
      // El servidor valida y suma al stock; el teléfono lo recibe en el pull y ya no agrega lo suyo.
      servidor
        ..seed('pedido_casa_editora', [
          _pedido(estado: 'RECIBIDO', version: 9, recibidoEn: '2026-11-28T17:40:12+00:00'),
        ])
        ..seed('pedido_item', [
          _linea('l-1', 'p-salud', 4, recibida: 4, version: 4),
          _linea('l-2', 'p-hijos', 2, recibida: 1, version: 4),
          _linea('l-3', 'p-vida', 20, recibida: 20, version: 4),
        ])
        ..seed('stock', [
          _stock('p-salud', 6, version: 2),
          _stock('p-hijos', 1),
          _stock('p-vida', 20),
        ]);
      expect((await motor.syncNow()).ok, isTrue);
      expect(await stockDeHoy(), {'p-salud': 6, 'p-hijos': 1, 'p-vida': 20});
      final p = await pedido();
      expect(p.estado, EstadoDelPedido.recibido);
      expect(p.unidadesRecibidas, 25);
      expect(p.lineasConFaltante.map((l) => l.id), ['l-2']);
    },
  );

  test('un segundo toque antes de sincronizar sube una sola confirmación', () async {
    await motor.syncNow();
    // El segundo toque llega con el pedido que la pantalla leyó antes del primero.
    final leido = await pedido();
    await confirmarLoQueLlego(leido);
    await confirmarLoQueLlego(leido);
    expect(await cola(), hasLength(4));
    expect((await motor.syncNow()).ok, isTrue);
    expect(servidor.batches.last.jobs, hasLength(4));
  });

  test(
    'si la respuesta del servidor se pierde, el reintento no duplica nada y el stock no se cuenta de más',
    () async {
      await motor.syncNow();
      await confirmarLoQueLlego();
      servidor.loseNextResponse();
      await motor.syncNow();
      final r = await motor.syncNow();
      expect(r.ok, isTrue, reason: '$r');
      expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
      expect(servidor.rowsOf('pedido_item'), hasLength(3));
    },
  );

  test(
    'si el servidor rechaza la confirmación (por ejemplo RC002), no se pierde: queda INVALID y no suma al stock',
    () async {
      await motor.syncNow();
      servidor.offline();
      await confirmarLoQueLlego();
      final trabajos = await cola();
      final delPedido = trabajos.last;
      servidor
        ..online()
        ..rejectJob(delPedido.clientOpId, 'RC002', 'falta contar una línea');

      final r = await motor.syncNow();

      expect(r.ok, isTrue, reason: '$r');
      final despues = await cola();
      expect(despues.last.state, EstadoJob.invalid);
      expect(despues.last.code, 'RC002');
      // Nada se borra del teléfono, pero el servidor no sumó: el stock no cuenta lo que no entró.
      expect(await db.select(db.pedidoItems).get(), hasLength(3));
      expect(await stockDeHoy(), {'p-salud': 2});
    },
  );
}
