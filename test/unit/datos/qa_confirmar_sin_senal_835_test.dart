// QA de #835 («Llegó antes», segunda recepción sin esperar a que suba la primera; HU-STK-009): casos que no
// cubren `qa_llego_antes_830_test.dart` ni `columnas_que_no_se_funden_test.dart`, con el motor real de sync y la
// base real:
// - una línea que no llegó nada (contada en 0): lo que falta es todo lo despachado y se puede confirmar después;
// - una línea con lo autorizado reducido por la coordinadora: lo que falta sale de lo autorizado, no de lo pedido;
// - la señal vuelve a medias (falla transitoria): nada se duplica ni se traba;
// - el servidor rechaza la PRIMERA recepción de la línea con la segunda ya encolada detrás: nada queda trabado ni
//   se pierde la posibilidad de volver a confirmar.
import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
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

final _ahora = DateTime.utc(2026, 12, 3, 14, 40, 12);

Map<String, Object?> _pedido() => {
  'id': 'ped-1',
  'colportor_id': 'col-1',
  'coordinador_id': 'coord-1',
  'fecha_pedido': '2026-11-20T12:00:00+00:00',
  'estado': 'DESPACHADO',
  'monto_total': 1184000,
  'origen': 'COLPORTOR',
  'excede_limite': false,
  'monto_autorizado': 1184000,
  'numero': 231,
  'despachado_en': '2026-11-25T10:00:00+00:00',
  'recibido_en': null,
  'monto_faltante': null,
  'monto_llegado_tarde': 0,
  'monto_devuelto': 0,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-28T17:40:12+00:00',
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': 9,
};

Map<String, Object?> _linea(String id, String producto, int cantidad, {int? autorizada}) => {
  'id': id,
  'pedido_id': 'ped-1',
  'producto_id': producto,
  'cantidad': cantidad,
  'precio_unitario': 100000,
  'cantidad_recibida': null,
  'cantidad_recibida_tarde': null,
  'recibido_tarde_en': null,
  'falta_llegar': null,
  'colportor_id': 'col-1',
  'cantidad_autorizada': autorizada,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-28T17:40:12+00:00',
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': 3,
};

Map<String, Object?> _stock(String producto, int cantidad) => {
  'id': 'st-$producto',
  'usuario_id': 'col-1',
  'producto_id': producto,
  'cantidad_disponible': cantidad,
  'cantidad_reservada': 0,
  'created_at': '2026-11-01T12:00:00+00:00',
  'updated_at': '2026-11-28T17:40:12+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': 2,
};

/// El servidor falso con lo que valida el de verdad (0217): un `update` que cambia a la vez lo recibido y lo que
/// llegó tarde vuelve 42501; lo que llegó tarde de una línea sin contar vuelve RC005; y, al aplicar, calcula
/// `falta_llegar` como el trigger.
final class _Servidor extends FakeSyncTransport {
  final _rechazados = <String>{};

  @override
  void rejectJob(String clientOpId, String code, [String message = '']) {
    _rechazados.add(clientOpId);
    super.rejectJob(clientOpId, code, message);
  }

  @override
  Future<PushResult> push(PushBatch batch) async {
    final contadas = {
      for (final f in rowsOf('pedido_item'))
        if (f['cantidad_recibida'] != null) f['id'],
    };
    for (final j in batch.jobs) {
      if (j.entity != 'pedido_item' || j.op != Op.update) continue;
      final recepcion = j.payload.containsKey('cantidad_recibida');
      final tarde = j.payload.containsKey('cantidad_recibida_tarde');
      if (recepcion && tarde) {
        rejectJob(j.clientOpId, '42501', 'lo que llegó después se confirma aparte');
      } else if (tarde && !contadas.contains(j.payload['id'])) {
        rejectJob(j.clientOpId, 'RC005', 'este producto no estaba contado');
      }
      if (recepcion && !tarde && !_rechazados.contains(j.clientOpId)) contadas.add(j.payload['id']);
    }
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
      if (j.entity == 'pedido_item' &&
          (actual.containsKey('cantidad_recibida_tarde') ||
              actual.containsKey('cantidad_recibida'))) {
        fundida['falta_llegar'] =
            ((fundida['cantidad_autorizada'] ?? fundida['cantidad'])! as int) -
            (fundida['cantidad_recibida']! as int) -
            ((fundida['cantidad_recibida_tarde'] as int?) ?? 0);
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
  late ConfirmarLoQueLlegoDespuesUseCase confirmarTarde;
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
    confirmarTarde = ConfirmarLoQueLlegoDespuesUseCase(
      LlegadaTardiaDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
    confirmarPrimera = ConfirmarRecepcionDelPedidoUseCase(
      RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
    stock = StockLocalDataSource(db);
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  Future<void> sembrar({int? autorizadaDeVida}) async {
    servidor
      ..seed('pedido_casa_editora', [_pedido()])
      ..seed('pedido_item', [
        _linea('l-1', 'p-salud', 4),
        _linea('l-2', 'p-hijos', 2),
        _linea('l-3', 'p-vida', 20, autorizada: autorizadaDeVida),
      ])
      ..seed('stock', [_stock('p-salud', 0), _stock('p-hijos', 0), _stock('p-vida', 0)]);
    await motor.syncNow();
  }

  Future<Pedido> pedido() async => (await pedidos.observar('col-1').first).single;

  Future<Map<String, int>> stockDeHoy() async => {
    for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible,
  };

  Future<List<SyncQueueFila>> cola() => (db.select(
    db.syncQueue,
  )..orderBy([(j) => OrderingTerm.asc(j.createdAt), (j) => OrderingTerm.asc(j.id)])).get();

  Future<bool> primera(Map<String, int> recibido) async {
    final r = await confirmarPrimera(
      ConfirmarRecepcionParams(pedido: await pedido(), recibidoPorLinea: recibido),
    );
    return r.isRight();
  }

  Future<bool> tarde(Map<String, int> llego) async {
    final r = await confirmarTarde(
      ConfirmarLlegadaTardiaParams(pedido: await pedido(), llegoPorLinea: llego),
    );
    return r.isRight();
  }

  /// Lo que subió, en el orden en que subió (una entrada por job aplicado).
  List<String> subidos() => [
    for (final b in servidor.batches)
      for (final j in b.jobs)
        if (j.entity == 'pedido_item' || j.entity == 'pedido_casa_editora')
          '${j.payload['id']}:${j.payload.keys.where((k) => const ['cantidad_recibida', 'cantidad_recibida_tarde', 'estado'].contains(k)).join('+')}',
  ];

  group('una línea que no llegó nada (contada en 0)', () {
    test(
      'sin señal, lo que falta es todo lo despachado; la segunda confirmación sube detrás de la primera y el '
      'stock suma una sola vez',
      () async {
        await sembrar();
        servidor.offline();
        expect(await primera(const {'l-1': 4, 'l-2': 2, 'l-3': 0}), isTrue);
        var p = await pedido();
        expect(p.faltaLlegar, 20, reason: 'la línea quedó contada en 0: faltan los 20');
        expect(p.sePuedeConfirmarLoQueLlego, isTrue);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 0});

        expect(await tarde(const {'l-3': 20}), isTrue);
        p = await pedido();
        expect(p.faltaLlegar, 0);
        expect(p.sePuedeConfirmarLoQueLlego, isFalse);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});

        servidor.online();
        expect((await motor.syncNow()).ok, isTrue);
        expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
        expect(subidos().where((s) => s.startsWith('l-3')), [
          'l-3:cantidad_recibida',
          'l-3:cantidad_recibida_tarde',
        ]);
        final enElServidor = servidor.rowsOf('pedido_item').singleWhere((f) => f['id'] == 'l-3');
        expect(enElServidor['cantidad_recibida'], 0);
        expect(enElServidor['cantidad_recibida_tarde'], 20);
        expect(enElServidor['falta_llegar'], 0);
      },
    );
  });

  group('una línea con lo autorizado reducido', () {
    test('lo que falta sale de lo autorizado (15), no de lo pedido (20), sin señal', () async {
      await sembrar(autorizadaDeVida: 15);
      servidor.offline();
      expect(await primera(const {'l-1': 4, 'l-2': 2, 'l-3': 14}), isTrue);
      final p = await pedido();
      expect(p.faltaLlegar, 1, reason: 'se autorizaron 15 y llegaron 14');
      expect(p.lineasPorLlegar.single.faltaLlegar, 1);

      // No se puede confirmar más de lo que faltaba.
      expect(await tarde(const {'l-3': 2}), isFalse);
      expect(await tarde(const {'l-3': 1}), isTrue);
      expect((await pedido()).faltaLlegar, 0);
    });
  });

  group('la señal vuelve a medias', () {
    test(
      'una falla transitoria a mitad de la subida no duplica ni traba las dos confirmaciones',
      () async {
        await sembrar();
        servidor.offline();
        expect(await primera(const {'l-1': 4, 'l-2': 2, 'l-3': 19}), isTrue);
        expect(await tarde(const {'l-3': 1}), isTrue);

        // La señal vuelve y se corta a mitad de la subida: la primera vuelta falla y la siguiente cierra. (La
        // «respuesta perdida» no se prueba acá: el servidor falso contesta `duplicate` sin `sync_version`, y el de
        // verdad lo trae, 0123.)
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});
        servidor
          ..online()
          ..failTransient(2);
        for (var i = 0; i < 3; i++) {
          await motor.syncNow();
        }
        servidor.clearFailures();
        expect((await motor.syncNow()).ok, isTrue);

        expect(
          [for (final j in await cola()) j.state],
          everyElement(EstadoJob.done),
          reason: 'nada quedó pendiente ni inválido',
        );
        final enElServidor = servidor.rowsOf('pedido_item').singleWhere((f) => f['id'] == 'l-3');
        expect(enElServidor['cantidad_recibida'], 19);
        expect(enElServidor['cantidad_recibida_tarde'], 1);
        expect(enElServidor['falta_llegar'], 0);
        final p = await pedido();
        expect(p.faltaLlegar, 0);
        expect(p.rechazoDeLaLlegada, isNull);
      },
    );
  });

  group('el servidor rechaza la primera recepción de la línea con la segunda detrás', () {
    test('la segunda también vuelve rechazada, nada queda trabado y se puede volver a confirmar', () async {
      await sembrar();
      servidor.offline();
      expect(await primera(const {'l-1': 4, 'l-2': 2, 'l-3': 19}), isTrue);
      expect(await tarde(const {'l-3': 1}), isTrue);
      final delaLinea = [
        for (final j in await cola())
          if (j.rowPk == 'l-3') j,
      ];
      expect(delaLinea, hasLength(2));
      final delPedido = (await cola()).singleWhere((j) => j.entity == 'pedido_casa_editora');
      // Como el servidor de verdad (0216): la línea pasada vuelve RC003 y el pedido, que sube después, RC002.
      servidor
        ..online()
        ..rejectJob(delaLinea.first.clientOpId, 'RC003', 'contó de más')
        ..rejectJob(delPedido.clientOpId, 'RC002', 'falta una línea');
      expect((await motor.syncNow()).ok, isTrue);

      final estados = {for (final j in await cola()) j.id: j.state};
      expect(
        estados.values.where((s) => s == EstadoJob.pending),
        isEmpty,
        reason: 'ningún job queda esperando para siempre: $estados',
      );
      final p = await pedido();
      // Lo que se ve tiene salida: o el pedido se puede volver a confirmar, o la línea se puede corregir.
      expect(
        p.sePuedeVolverAConfirmar || p.estado == EstadoDelPedido.noSePudoConfirmar,
        isTrue,
        reason: 'estado=${p.estado} rechazoAlConfirmar=${p.rechazoAlConfirmar}',
      );
      // El pedido no muestra a la vez «Falta llegar» y que no se pudo confirmar: la persona no puede confirmar lo
      // que llegó después de una recepción que el servidor no aceptó.
      expect(
        p.sePuedeConfirmarLoQueLlego && p.estado == EstadoDelPedido.noSePudoConfirmar,
        isFalse,
      );
      // Vuelve a confirmar lo recibido (la salida de «No se pudo confirmar»), esta vez el servidor lo acepta.
      servidor.clearRejections();
      expect(await primera(const {'l-1': 4, 'l-2': 2, 'l-3': 19}), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      var q = await pedido();
      expect(q.estado, EstadoDelPedido.recibido);
      expect(
        q.faltaLlegar,
        1,
        reason: 'lo que llegó después no lo aceptó el servidor: sigue faltando',
      );
      expect(q.sePuedeConfirmarLoQueLlego, isTrue);
      // Y confirma de nuevo lo que llegó: sube y el pedido queda completo.
      expect(await tarde(const {'l-3': 1}), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      q = await pedido();
      expect(q.faltaLlegar, 0);
      final enElServidor = servidor.rowsOf('pedido_item').singleWhere((f) => f['id'] == 'l-3');
      expect(enElServidor['cantidad_recibida'], 19);
      expect(enElServidor['cantidad_recibida_tarde'], 1);
      // Y las dos subidas fueron cada una en su job, con sus columnas.
      final payloads = [for (final j in delaLinea) jsonDecode(j.payload) as Map<String, Object?>];
      expect(payloads.first.containsKey('cantidad_recibida'), isTrue);
      expect(payloads.first.containsKey('cantidad_recibida_tarde'), isFalse);
      expect(payloads.last.containsKey('cantidad_recibida_tarde'), isTrue);
      expect(payloads.last.containsKey('cantidad_recibida'), isFalse);
    });
  });
}
