// QA de #830 («Llegó antes», HU-STK-009; decisión de Cristian, 03/12): lo que el teléfono hace cuando el libro que
// faltaba llega ANTES de que la coordinadora elija esperar o descontar, con el motor real de sync y la base real.
// Casos que no cubre el archivo del implementador (`llegada_tardia_en_el_motor_823_test.dart`):
// - la coordinadora decide MIENTRAS la confirmación espera sin señal (el pull trae `faltante_decision`,
//   `monto_descontado` y sus fechas, columnas que el teléfono no guarda): sin conteo doble, nada trabado;
// - la primera confirmación todavía no subió (el teléfono no tiene «falta llegar», lo trae el servidor).
import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/llegada_tardia_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_lo_que_llego_despues_use_case.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/logger_mudo.dart';

final _ahora = DateTime.utc(2026, 12, 2, 14, 40, 12);

Map<String, Object?> _pedido({int version = 9}) => {
  'id': 'ped-1',
  'colportor_id': 'col-1',
  'coordinador_id': 'coord-1',
  'fecha_pedido': '2026-11-20T12:00:00+00:00',
  'estado': 'RECIBIDO',
  'monto_total': 1184000,
  'origen': 'COLPORTOR',
  'excede_limite': false,
  'monto_autorizado': 1184000,
  'numero': 231,
  'despachado_en': '2026-11-25T10:00:00+00:00',
  'recibido_en': '2026-11-28T17:40:12+00:00',
  'monto_faltante': 300000,
  'monto_llegado_tarde': 0,
  'monto_devuelto': 0,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-28T17:40:12+00:00',
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': version,
};

/// Una línea como baja del servidor: [recibida] en la primera recepción, [tarde] después y lo que [falta].
Map<String, Object?> _linea(
  String id,
  String producto,
  int cantidad, {
  required int recibida,
  int? tarde,
  required int falta,
  int version = 3,
}) => {
  'id': id,
  'pedido_id': 'ped-1',
  'producto_id': producto,
  'cantidad': cantidad,
  'precio_unitario': 100000,
  'cantidad_recibida': recibida,
  'cantidad_recibida_tarde': tarde,
  'recibido_tarde_en': tarde == null ? null : '2026-12-02T14:40:12+00:00',
  'falta_llegar': falta,
  'colportor_id': 'col-1',
  'cantidad_autorizada': null,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-28T17:40:12+00:00',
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
  'updated_at': '2026-11-28T17:40:12+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': version,
};

/// El servidor falso, pero con el `update` como el de verdad: lo que el teléfono manda se funde sobre la fila
/// que el servidor tenía.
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
      error = e;
    }
    for (final j in batch.jobs) {
      final previa = antes['${j.entity}/${j.payload['id']}']!;
      if (j.op != Op.update || previa.isEmpty || !appliedOpIds.contains(j.clientOpId)) continue;
      final actual = rowsOf(j.entity).singleWhere((f) => f['id'] == j.payload['id']);
      final fundida = {...previa.single, ...actual};
      // Como el trigger de 0217: lo que falta es lo despachado menos lo recibido y lo que llegó tarde.
      if (j.entity == 'pedido_item' && actual.containsKey('cantidad_recibida_tarde')) {
        fundida['falta_llegar'] =
            (fundida['cantidad']! as int) -
            (fundida['cantidad_recibida']! as int) -
            (fundida['cantidad_recibida_tarde']! as int);
      }
      seed(j.entity, [fundida]);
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
  late ConfirmarLoQueLlegoDespuesUseCase confirmar;
  late ConfirmarRecepcionDelPedidoUseCase confirmarPrimera;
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
    confirmar = ConfirmarLoQueLlegoDespuesUseCase(
      LlegadaTardiaDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
    confirmarPrimera = ConfirmarRecepcionDelPedidoUseCase(
      RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
    stock = StockLocalDataSource(db);
    // Mariela recibió 25 de 26 libros y la coordinadora dejó la diferencia en espera: faltan 1 de Hijos y 2 de Vida.
    servidor
      ..seed('pedido_casa_editora', [_pedido()])
      ..seed('pedido_item', [
        _linea('l-1', 'p-salud', 4, recibida: 4, falta: 0),
        _linea('l-2', 'p-hijos', 2, recibida: 1, falta: 1),
        _linea('l-3', 'p-vida', 20, recibida: 18, falta: 2),
      ])
      ..seed('stock', [_stock('p-salud', 4), _stock('p-hijos', 1), _stock('p-vida', 18)]);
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

  Future<Either2> confirmarLo(Map<String, int> llego, [Pedido? deLaPantalla]) async {
    final r = await confirmar(
      ConfirmarLlegadaTardiaParams(pedido: deLaPantalla ?? await pedido(), llegoPorLinea: llego),
    );
    return r.fold((f) => Either2(falla: f), (p) => Either2(pedido: p));
  }

  /// Lo que la coordinadora deja en el servidor al decidir: las columnas de la decisión que el pull baja.
  Map<String, Object?> pedidoConDecision(String? decision, {int version = 12}) => {
    ..._pedido(version: version),
    'monto_descontado': decision == 'DESCONTAR' ? 300000 : null,
    'faltante_decision': decision,
    'faltante_decidido_por': decision == null ? null : 'coord-1',
    'faltante_decidido_en': decision == null ? null : '2026-12-02T09:00:00+00:00',
    'updated_at': '2026-12-02T09:00:00+00:00',
  };

  group('la coordinadora decide mientras la confirmación espera sin señal (#830)', () {
    for (final decision in ['DESCONTAR', 'ESPERAR']) {
      test(
        '$decision: al subir se suma una sola vez, el pull con la decisión no rompe nada y no queda '
        'nada trabado',
        () async {
          await motor.syncNow();
          servidor.offline();
          expect((await confirmarLo({'l-2': 1, 'l-3': 1})).falla, isNull);
          expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});

          // Mientras tanto, la coordinadora decide sobre lo que ella ve que falta (todo).
          servidor.seed('pedido_casa_editora', [pedidoConDecision(decision)]);
          servidor.online();
          final r = await motor.syncNow();

          expect(r.ok, isTrue, reason: '$r');
          expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
          // El servidor suma lo que llegó y recalcula lo que falta; el teléfono lo recibe sin agregar lo suyo.
          servidor
            ..seed('pedido_item', [
              _linea('l-1', 'p-salud', 4, recibida: 4, falta: 0, version: 4),
              _linea('l-2', 'p-hijos', 2, recibida: 1, tarde: 1, falta: 0, version: 4),
              _linea('l-3', 'p-vida', 20, recibida: 18, tarde: 1, falta: 1, version: 4),
            ])
            ..seed('stock', [_stock('p-hijos', 2, version: 2), _stock('p-vida', 19, version: 2)]);
          expect((await motor.syncNow()).ok, isTrue);

          final p = await pedido();
          expect(p.estado, EstadoDelPedido.recibido);
          expect(p.rechazoDeLaLlegada, isNull);
          expect(p.faltaLlegar, 1);
          expect(p.sePuedeConfirmarLoQueLlego, isTrue, reason: 'queda 1 de «Vida» por llegar');
          expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});
          // Lo que sigue faltando se puede confirmar también: no quedó nada «ocupado».
          expect((await confirmarLo({'l-3': 1})).falla, isNull);
          expect((await pedido()).faltaLlegar, 0);
          expect((await motor.syncNow()).ok, isTrue);
          expect(servidor.batches.last.jobs.single.payload['cantidad_recibida_tarde'], 2);
        },
      );
    }

    test(
      'el pedido con la decisión ya tomada se ofrece igual: el teléfono no mira la decisión',
      () async {
        servidor.seed('pedido_casa_editora', [pedidoConDecision('ESPERAR', version: 10)]);
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.faltaLlegar, 3);
        expect(p.sePuedeConfirmarLoQueLlego, isTrue);
        expect(p.rechazoDeLaLlegada, isNull);
      },
    );

    test(
      'sin decisión y con la decisión se ve lo mismo: lo que falta, el monto y lo confirmable',
      () async {
        await motor.syncNow();
        final sin = await pedido();
        servidor.seed('pedido_casa_editora', [pedidoConDecision('DESCONTAR')]);
        await motor.syncNow();
        final con = await pedido();
        expect(con.faltaLlegar, sin.faltaLlegar);
        expect(con.sePuedeConfirmarLoQueLlego, sin.sePuedeConfirmarLoQueLlego);
        expect(con.montoVigenteCentavos, sin.montoVigenteCentavos);
        expect(con.lineasPorLlegar.map((l) => (l.id, l.faltaLlegar)), [('l-2', 1), ('l-3', 2)]);
      },
    );
  });

  group('la primera confirmación todavía no subió (fuera de alcance de #830)', () {
    Future<void> despachado() async {
      servidor
        ..seed('pedido_casa_editora', [
          {
            ..._pedido(version: 9),
            'estado': 'DESPACHADO',
            'recibido_en': null,
            'monto_faltante': null,
          },
        ])
        ..seed('pedido_item', [
          for (final (id, prod, cant) in [
            ('l-1', 'p-salud', 4),
            ('l-2', 'p-hijos', 2),
            ('l-3', 'p-vida', 20),
          ])
            {
              ..._linea(id, prod, cant, recibida: 0, falta: 0),
              'cantidad_recibida': null,
              'falta_llegar': null,
            },
        ]);
      await motor.syncNow();
    }

    test('sin señal y sin que la primera haya subido, el teléfono todavía no ofrece la segunda '
        '(no tiene «falta llegar», lo trae el servidor); al subir y bajar, se ofrece', () async {
      await despachado();
      servidor.offline();
      final r = await confirmarPrimera(
        ConfirmarRecepcionParams(
          pedido: await pedido(),
          recibidoPorLinea: const {'l-1': 4, 'l-2': 1, 'l-3': 18},
        ),
      );
      expect(r.isRight(), isTrue, reason: '$r');
      final p = await pedido();
      expect(p.estado, EstadoDelPedido.recibido);
      expect(p.faltaLlegar, 0, reason: 'hoy: sin la respuesta del servidor no hay «falta llegar»');
      expect(p.sePuedeConfirmarLoQueLlego, isFalse);

      servidor.online();
      expect((await motor.syncNow()).ok, isTrue);
      servidor
        ..seed('pedido_casa_editora', [_pedido(version: 11)])
        ..seed('pedido_item', [
          _linea('l-1', 'p-salud', 4, recibida: 4, falta: 0, version: 4),
          _linea('l-2', 'p-hijos', 2, recibida: 1, falta: 1, version: 4),
          _linea('l-3', 'p-vida', 20, recibida: 18, falta: 2, version: 4),
        ]);
      expect((await motor.syncNow()).ok, isTrue);
      final despues = await pedido();
      expect(despues.faltaLlegar, 3);
      expect(despues.sePuedeConfirmarLoQueLlego, isTrue);
    });
  });
}

final class Either2 {
  const Either2({this.falla, this.pedido});

  final Failure? falla;
  final Pedido? pedido;
}
