// QA de #813 con el motor de sync real y la base real: lo que el teléfono hace con la confirmación rechazada
// cuando la colportora ya confirmó de nuevo (la fila de «Sincronización» con «Reintentar», un segundo rechazo con
// otro código, el stock).

import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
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
import 'package:dartz/dartz.dart' show Either;
import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/logger_mudo.dart';

final _ahora = DateTime.utc(2026, 11, 28, 17, 40, 12);

Map<String, Object?> _pedido({
  String estado = 'DESPACHADO',
  int version = 7,
  String? recibidoEn,
  String updatedAt = '2026-11-25T10:00:00+00:00',
}) => {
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
  'updated_at': updatedAt,
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': version,
};

Map<String, Object?> _linea(String id, String producto, int cantidad) => {
  'id': id,
  'pedido_id': 'ped-1',
  'producto_id': producto,
  'cantidad': cantidad,
  'precio_unitario': 100000,
  'cantidad_recibida': null,
  'colportor_id': 'col-1',
  'cantidad_autorizada': null,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-25T10:00:00+00:00',
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': 3,
};

/// El servidor falso de #796: el `update` se funde sobre la fila que el servidor tenía.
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
    final r = await super.push(batch);
    for (final j in batch.jobs) {
      final previa = antes['${j.entity}/${j.payload['id']}']!;
      if (j.op != Op.update || previa.isEmpty || !appliedOpIds.contains(j.clientOpId)) continue;
      final actual = rowsOf(j.entity).singleWhere((f) => f['id'] == j.payload['id']);
      seed(j.entity, [
        {...previa.single, ...actual},
      ]);
    }
    return r;
  }
}

/// El encolador del motor, que puede caerse al encolar el pedido (después de las líneas).
final class _EncoladorQueFalla implements EncoladorSync {
  _EncoladorQueFalla(this._real);

  final EncoladorSync _real;
  var fallarAlPedido = false;

  @override
  Future<void> encolar(
    String entidad,
    OperacionSync operacion,
    Map<String, Object?> payload,
  ) async {
    if (fallarAlPedido && entidad == 'pedido_casa_editora') throw StateError('motor apagado');
    await _real.encolar(entidad, operacion, payload);
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late _Servidor servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;
  late _EncoladorQueFalla encolador;
  late ConfirmarRecepcionDelPedidoUseCase confirmar;
  late PedidoRepositoryImpl pedidos;
  late StockLocalDataSource stock;
  var reloj = _ahora;

  setUp(() {
    reloj = _ahora;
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
    encolador = _EncoladorQueFalla(EncoladorSyncMotor(motor));
    final local = PedidoLocalDataSourceDrift(db, encolador: encolador);
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    confirmar = ConfirmarRecepcionDelPedidoUseCase(
      RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => reloj,
    );
    stock = StockLocalDataSource(db);
    servidor
      ..seed('pedido_casa_editora', [_pedido()])
      ..seed('pedido_item', [
        _linea('l-1', 'p-salud', 4),
        _linea('l-2', 'p-hijos', 2),
        _linea('l-3', 'p-vida', 20),
      ]);
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  Future<Pedido> pedido() async => (await pedidos.observar('col-1').first).single;

  Future<List<SyncQueueFila>> cola() => (db.select(
    db.syncQueue,
  )..orderBy([(j) => OrderingTerm.asc(j.createdAt), (j) => OrderingTerm.asc(j.id)])).get();

  Future<List<SyncQueueFila>> colaDelPedido() async => [
    for (final j in await cola())
      if (j.entity == 'pedido_casa_editora') j,
  ];

  Future<Either<Failure, Pedido>> confirmarCon(Map<String, int> cuenta) async =>
      confirmar(ConfirmarRecepcionParams(pedido: await pedido(), recibidoPorLinea: cuenta));

  /// Confirma sin señal, el servidor rechaza la confirmación con [codigo] y el teléfono queda con el rechazo.
  Future<void> confirmarYRechazar(String codigo, {Map<String, int>? cuenta}) async {
    await motor.syncNow();
    servidor.offline();
    final r = await confirmarCon(cuenta ?? const {'l-1': 4, 'l-2': 1, 'l-3': 20});
    expect(r.isRight(), isTrue, reason: '$r');
    final delPedido = (await colaDelPedido()).last;
    servidor
      ..online()
      ..rejectJob(delPedido.clientOpId, codigo, 'rechazado');
    expect((await motor.syncNow()).ok, isTrue);
    expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
  }

  Future<List<SyncQueueFila>> colaDeLineas() async => [
    for (final j in await cola())
      if (j.entity == 'pedido_item') j,
  ];

  /// Confirma sin señal y el servidor rechaza como lo hace de verdad `RC003` (backend-supabase 0216): la línea
  /// que pasó de lo despachado vuelve `RC003` y el pedido, que sube después, `RC002` (esa línea quedó sin contar).
  Future<void> confirmarYRechazarLaLinea(Map<String, int> cuenta, String linea) async {
    await motor.syncNow();
    servidor.offline();
    final r = await confirmarCon(cuenta);
    expect(r.isRight(), isTrue, reason: '$r');
    final deLaLinea = (await colaDeLineas()).singleWhere(
      (j) => (jsonDecode(j.payload) as Map<String, Object?>)['id'] == linea,
    );
    final delPedido = (await colaDelPedido()).last;
    servidor
      ..online()
      ..rejectJob(deLaLinea.clientOpId, 'RC003', 'contó de más')
      ..rejectJob(delPedido.clientOpId, 'RC002', 'falta una línea');
    expect((await motor.syncNow()).ok, isTrue);
    expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
  }

  group('la rechazada que quedó atrás', () {
    test(
      'reencolar la rechazada vieja con la nueva por subir: el servidor la rechaza otra vez y la nueva entra',
      () async {
        await confirmarYRechazar('RC004');
        servidor.offline();
        reloj = _ahora.add(const Duration(hours: 3));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        final jobs = await colaDelPedido();
        final vieja = jobs.first;
        final nueva = jobs.last;
        expect(vieja.state, EstadoJob.invalid);

        // «Reintentar» en Sincronización sobre la rechazada vieja.
        expect((await motor.failedOperations(limit: 10)).map((f) => f.jobId), contains(vieja.id));
        await motor.requeue(vieja.id);

        servidor
          ..online()
          ..rejectJob(vieja.clientOpId, 'RC004', 'rechazado');
        expect((await motor.syncNow()).ok, isTrue);

        final fila = servidor.rowsOf('pedido_casa_editora').single;
        expect(fila['estado'], 'RECIBIDO');
        expect(DateTime.parse(fila['recibido_en']! as String), reloj);
        final despues = await colaDelPedido();
        expect(despues.singleWhere((j) => j.id == nueva.id).state, EstadoJob.done);
        expect((await pedido()).estado, EstadoDelPedido.recibido);
      },
    );

    test(
      'RC004 con las líneas ya aceptadas: se vuelve a mandar solo el pedido con la hora nueva, sin tocar las '
      'líneas, y el stock sigue sumando lo contado',
      () async {
        await confirmarYRechazar('RC004');
        final lineasAntes = (await colaDeLineas()).length;
        final p = await pedido();
        expect(p.lineas.every((l) => l.cantidadFirme), isTrue);

        servidor.offline();
        reloj = _ahora.add(const Duration(hours: 3));
        // Cambiar una cantidad que el servidor ya aceptó no se deja (volvería `42501`).
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 19})).isLeft(), isTrue);
        expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
        expect((await colaDeLineas()).length, lineasAntes);

        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        expect((await colaDeLineas()).length, lineasAntes, reason: 'no se reencolan las líneas');
        expect(
          {
            for (final f in await stock.observarDe('col-1').first)
              f.productoId: f.cantidadDisponible,
          },
          {'p-hijos': 1, 'p-salud': 4, 'p-vida': 20},
        );
        servidor.online();
        expect((await motor.syncNow()).ok, isTrue);
        final fila = servidor.rowsOf('pedido_casa_editora').single;
        expect(fila['estado'], 'RECIBIDO');
        expect(DateTime.parse(fila['recibido_en']! as String), reloj);
      },
    );

    test(
      'RC003 sale de la línea: solo la línea rechazada se puede corregir; las otras quedan firmes; y la segunda '
      'confirmación entra',
      () async {
        await confirmarYRechazarLaLinea(const {'l-1': 4, 'l-2': 2, 'l-3': 20}, 'l-3');
        final p = await pedido();
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.masDeLoDespachado);
        expect(p.sePuedeVolverAConfirmar, isTrue);
        expect(
          {for (final l in p.lineas) l.id: l.cantidadFirme},
          {'l-1': true, 'l-2': true, 'l-3': false},
        );

        // Cambiar lo que ya aceptó el servidor no se deja; la línea rechazada sí.
        expect((await confirmarCon(const {'l-1': 3, 'l-2': 2, 'l-3': 18})).isLeft(), isTrue);
        final lineasAntes = (await colaDeLineas()).length;
        reloj = _ahora.add(const Duration(hours: 1));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 2, 'l-3': 18})).isRight(), isTrue);
        expect((await colaDeLineas()).length, lineasAntes + 1, reason: 'solo la línea rechazada');
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
        final items = {
          for (final f in servidor.rowsOf('pedido_item')) f['id']: f['cantidad_recibida'],
        };
        expect(items['l-3'], 18);
      },
    );

    test(
      'RC003 y el servidor vuelve a rechazar la línea corregida: se ve el último rechazo y se puede repetir, '
      'sin perder lo contado',
      () async {
        await confirmarYRechazarLaLinea(const {'l-1': 4, 'l-2': 2, 'l-3': 20}, 'l-3');
        servidor.offline();
        reloj = _ahora.add(const Duration(hours: 1));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 2, 'l-3': 19})).isRight(), isTrue);
        final deLaLinea = (await colaDeLineas()).last;
        final delPedido = (await colaDelPedido()).last;
        servidor
          ..online()
          ..rejectJob(deLaLinea.clientOpId, 'RC003', 'contó de más')
          ..rejectJob(delPedido.clientOpId, 'RC002', 'falta una línea');
        expect((await motor.syncNow()).ok, isTrue);

        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.masDeLoDespachado);
        expect(p.sePuedeVolverAConfirmar, isTrue);
        expect(p.lineas.map((l) => l.cantidadRecibida), [4, 2, 19]);
        // El teléfono no suma lo que el servidor no aceptó.
        expect(await stock.observarDe('col-1').first, isEmpty);

        reloj = _ahora.add(const Duration(hours: 2));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 2, 'l-3': 15})).isRight(), isTrue);
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
        expect((await colaDelPedido()).where((j) => j.state == EstadoJob.invalid), hasLength(2));
      },
    );

    test('tres vueltas seguidas con RC004: la cola solo crece y nada se descarta', () async {
      await confirmarYRechazar('RC004');
      for (var vuelta = 1; vuelta <= 3; vuelta++) {
        reloj = _ahora.add(Duration(hours: vuelta));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        final nueva = (await colaDelPedido()).last;
        servidor.rejectJob(nueva.clientOpId, 'RC004', 'rechazado');
        expect((await motor.syncNow()).ok, isTrue);
        expect(
          (await pedido()).estado,
          EstadoDelPedido.noSePudoConfirmar,
          reason: 'vuelta $vuelta',
        );
      }
      final invalidas = (await colaDelPedido()).where((j) => j.state == EstadoJob.invalid);
      expect(invalidas, hasLength(4));
    });
  });
}
