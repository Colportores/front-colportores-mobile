// Confirmar lo que llegó después de la primera recepción con el motor real de sync (HU-STK-009, #823; backend-
// supabase 0217, «Llegó tarde»): el código real de los dos lados de la frontera. El pedido baja RECIBIDO con
// «falta llegar» por línea, la colportora confirma lo que llegó SIN señal, el teléfono ya lo muestra sumado a su
// stock y descontado de lo que falta, y al volver la señal sube un `update` por línea con el TOTAL llegado tarde
// y la hora de su teléfono (el pedido no se vuelve a subir). Cuando el servidor ya lo sumó, el teléfono deja de
// sumar para no contarlo dos veces; si lo rechaza (RC005: la coordinadora todavía no decidió), la línea queda
// como la tiene el servidor y se puede volver a confirmar.
import 'dart:convert';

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
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_lo_que_llego_despues_use_case.dart';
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

  Map<String, Object?> payload(SyncQueueFila j) => jsonDecode(j.payload) as Map<String, Object?>;

  test('baja «Falta llegar» por línea con el pull y el pedido lo muestra', () async {
    expect((await motor.syncNow()).ok, isTrue);

    final p = await pedido();
    expect(p.estado, EstadoDelPedido.recibido);
    expect(p.faltaLlegar, 3);
    expect(p.lineasPorLlegar.map((l) => (l.id, l.faltaLlegar)), [('l-2', 1), ('l-3', 2)]);
    expect(p.sePuedeConfirmarLoQueLlego, isTrue);
  });

  test(
    'sin señal se confirma, el stock lo muestra sumado, baja lo que falta y solo sube un update por línea',
    () async {
      await motor.syncNow();
      servidor.offline();

      final r = await confirmarLo({'l-2': 1, 'l-3': 1});

      expect(r.falla, isNull);
      final p = await pedido();
      expect(p.faltaLlegar, 1);
      expect(p.lineas.map((l) => (l.id, l.cantidadRecibidaTarde, l.faltaLlegar)), [
        ('l-1', 0, 0),
        ('l-2', 1, 0),
        ('l-3', 1, 1),
      ]);
      expect(p.unidadesRecibidas, 23 + 2);
      expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});

      expect((await motor.syncNow()).ok, isFalse, reason: 'sin señal el sync no sube');
      final trabajos = await cola();
      expect(
        [for (final j in trabajos) (j.entity, j.op, j.state)],
        [
          ('pedido_item', 'update', EstadoJob.pending),
          ('pedido_item', 'update', EstadoJob.pending),
        ],
      );
      expect([for (final j in trabajos) payload(j)['id']], ['l-2', 'l-3']);
      for (final j in trabajos) {
        final cuerpo = payload(j);
        expect(cuerpo['cantidad_recibida_tarde'], 1);
        expect(cuerpo['recibido_tarde_en'], '2026-12-02T14:40:12.000Z');
        expect(cuerpo.keys, isNot(contains('cantidad_recibida')));
        expect(cuerpo.keys, isNot(contains('falta_llegar')));
      }
      // El servidor todavía no sabe nada y el espejo de la línea no se tocó.
      expect(
        servidor.rowsOf('pedido_item').map((f) => f['cantidad_recibida_tarde']),
        everyElement(isNull),
      );
      expect(
        (await db.select(db.pedidoItems).get()).map((f) => f.cantidadRecibidaTarde),
        everyElement(isNull),
      );
    },
  );

  test(
    'al volver la señal sube cada línea con el total y sin el pedido; después el teléfono no suma dos veces',
    () async {
      await motor.syncNow();
      servidor.offline();
      await confirmarLo({'l-2': 1, 'l-3': 1});
      await motor.syncNow();

      servidor.online();
      final r = await motor.syncNow();

      expect(r.ok, isTrue, reason: '$r');
      final subio = servidor.batches.last.jobs;
      expect([for (final j in subio) j.entity], ['pedido_item', 'pedido_item']);
      expect([for (final j in subio) j.op], everyElement(Op.update));
      expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
      // Ya subió: el teléfono sigue mostrando lo confirmado (sube el total) hasta que baje lo del servidor.
      expect((await pedido()).faltaLlegar, 1);
      // El servidor valida, suma al stock y recalcula lo que falta; el teléfono lo recibe y ya no agrega lo suyo.
      servidor
        ..seed('pedido_item', [
          _linea('l-1', 'p-salud', 4, recibida: 4, falta: 0, version: 4),
          _linea('l-2', 'p-hijos', 2, recibida: 1, tarde: 1, falta: 0, version: 4),
          _linea('l-3', 'p-vida', 20, recibida: 18, tarde: 1, falta: 1, version: 4),
        ])
        ..seed('stock', [_stock('p-hijos', 2, version: 2), _stock('p-vida', 19, version: 2)]);
      expect((await motor.syncNow()).ok, isTrue);
      expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});
      final p = await pedido();
      expect(p.faltaLlegar, 1);
      expect(p.lineas.map((l) => (l.id, l.cantidadRecibidaTarde, l.faltaLlegar)), [
        ('l-1', 0, 0),
        ('l-2', 1, 0),
        ('l-3', 1, 1),
      ]);
      expect(p.rechazoDeLaLlegada, isNull);
    },
  );

  test(
    'dos confirmaciones seguidas antes de sincronizar suman el total, no se pisan ni se pierden',
    () async {
      await motor.syncNow();
      servidor.offline();

      expect((await confirmarLo({'l-2': 1, 'l-3': 1})).falla, isNull);
      expect((await confirmarLo({'l-3': 1})).falla, isNull);

      final p = await pedido();
      expect(p.faltaLlegar, 0);
      expect(p.lineas.map((l) => (l.id, l.cantidadRecibidaTarde)), [
        ('l-1', 0),
        ('l-2', 1),
        ('l-3', 2),
      ]);
      expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});
      // Lo que sube es el total de cada línea, así que un reintento no suma dos veces.
      servidor.online();
      expect((await motor.syncNow()).ok, isTrue);
      final totales = {
        for (final j in servidor.batches.last.jobs)
          j.payload['id']: j.payload['cantidad_recibida_tarde'],
      };
      expect(totales, {'l-2': 1, 'l-3': 2});
    },
  );

  test('un segundo toque con el pedido que la pantalla leyó antes no suma de más', () async {
    await motor.syncNow();
    final leido = await pedido();
    expect((await confirmarLo({'l-2': 1, 'l-3': 2}, leido)).falla, isNull);

    // Ya llegó todo: el segundo toque no tiene nada que confirmar y no encola nada.
    final segundo = await confirmarLo({'l-2': 1, 'l-3': 2}, leido);

    expect(segundo.falla, isA<FailureRecepcionInvalida>());
    expect(await cola(), hasLength(2));
    expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});
  });

  test(
    'si la respuesta del servidor se pierde, el reintento no duplica nada y el stock no se cuenta de más',
    () async {
      await motor.syncNow();
      await confirmarLo({'l-2': 1, 'l-3': 1});
      servidor.loseNextResponse();
      await motor.syncNow();
      final r = await motor.syncNow();
      expect(r.ok, isTrue, reason: '$r');
      expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
      expect(servidor.rowsOf('pedido_item'), hasLength(3));
      expect(
        servidor.rowsOf('pedido_item').map((f) => f['cantidad_recibida_tarde']).whereType<int>(),
        [1, 1],
      );
    },
  );

  test(
    'si el servidor rechaza lo que llegó (RC005, la coordinadora no decidió), no se pierde: la línea queda '
    'como la tiene el servidor, el stock no suma y se puede volver a confirmar',
    () async {
      await motor.syncNow();
      servidor.offline();
      await confirmarLo({'l-2': 0, 'l-3': 2});
      final job = (await cola()).single;
      servidor
        ..online()
        ..rejectJob(job.clientOpId, 'RC005', 'la coordinadora todavía no decidió');

      final r = await motor.syncNow();

      expect(r.ok, isTrue, reason: '$r');
      final despues = (await cola()).single;
      expect(despues.state, EstadoJob.invalid);
      expect(despues.code, 'RC005');
      final p = await pedido();
      expect(p.rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.sinDecisionDeLaCoordinadora);
      expect(p.faltaLlegar, 3, reason: 'el servidor sigue teniendo lo que faltaba');
      expect(p.sePuedeConfirmarLoQueLlego, isTrue);
      expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 1, 'p-vida': 18});

      // La coordinadora decide y ella vuelve a confirmar: el aviso desaparece y el job nuevo sube.
      final otra = await confirmarLo({'l-2': 0, 'l-3': 2});
      expect(otra.falla, isNull);
      final nuevo = await pedido();
      expect(nuevo.rechazoDeLaLlegada, isNull);
      expect(nuevo.faltaLlegar, 1);
      expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 1, 'p-vida': 20});
      expect((await motor.syncNow()).ok, isTrue);
      expect(servidor.batches.last.jobs.single.payload['cantidad_recibida_tarde'], 2);
    },
  );

  // «Llegó antes» (#830; decisión de Cristian, 03/12): el libro que faltaba llega ANTES de que la coordinadora
  // elija esperar o descontar. El pedido de esta prueba baja sin decisión (el teléfono ni la conoce), y aun así la
  // colportora lo confirma: se suma a su stock al momento y la deuda no cambia.
  group('llegó antes de que la coordinadora decida (#830)', () {
    test(
      'sin decisión se ofrece confirmar, sin señal se suma al stock al momento y la deuda no se toca',
      () async {
        await motor.syncNow();
        servidor.offline();
        final antes = await pedido();
        expect(antes.sePuedeConfirmarLoQueLlego, isTrue);
        expect(antes.rechazoDeLaLlegada, isNull);

        final r = await confirmarLo({'l-2': 1, 'l-3': 2});

        expect(r.falla, isNull);
        final p = await pedido();
        expect(p.faltaLlegar, 0);
        expect(
          p.sePuedeConfirmarLoQueLlego,
          isFalse,
          reason: 'llegó todo: no queda nada por confirmar',
        );
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});
        // La deuda no cambia: ni el monto del pedido ni la cola tienen nada de plata; solo las líneas.
        expect(p.montoVigenteCentavos, antes.montoVigenteCentavos);
        expect(p.montoAutorizadoCentavos, antes.montoAutorizadoCentavos);
        expect(
          [for (final j in await cola()) (j.entity, j.op)],
          [('pedido_item', 'update'), ('pedido_item', 'update')],
        );
      },
    );

    test(
      'al volver la señal el servidor nuevo lo acepta (sin RC005) y lo que siga faltando queda para la '
      'coordinadora',
      () async {
        await motor.syncNow();
        servidor.offline();
        // Llega 1 de 2 de «Vida»: lo que sigue faltando queda como estaba.
        await confirmarLo({'l-2': 1, 'l-3': 1});
        servidor.online();

        final r = await motor.syncNow();

        expect(r.ok, isTrue, reason: '$r');
        expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
        expect([for (final j in await cola()) j.code], everyElement(anyOf(isNull, isEmpty)));
        // El servidor lo sumó a su stock (la deuda no cambia: no toca el pedido) y el teléfono lo recibe.
        servidor.seed('stock', [
          _stock('p-hijos', 2, version: 2),
          _stock('p-vida', 19, version: 2),
        ]);
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.rechazoDeLaLlegada, isNull);
        expect(p.faltaLlegar, 1);
        expect(p.sePuedeConfirmarLoQueLlego, isTrue, reason: 'queda 1 de «Vida» por llegar');
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});
      },
    );

    test(
      'con el servidor viejo (RC005) el aviso de hoy queda de respaldo, no se pierde nada y se vuelve a '
      'confirmar cuando el servidor lo acepte',
      () async {
        await motor.syncNow();
        servidor.offline();
        await confirmarLo({'l-2': 1, 'l-3': 0});
        final job = (await cola()).single;
        servidor
          ..online()
          ..rejectJob(job.clientOpId, 'RC005', 'todavía no hay nada que cerrar');

        expect((await motor.syncNow()).ok, isTrue);

        final p = await pedido();
        expect(p.rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.sinDecisionDeLaCoordinadora);
        expect(p.faltaLlegar, 3);
        expect(p.sePuedeConfirmarLoQueLlego, isTrue);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 1, 'p-vida': 18});
        // El servidor ya se actualizó: lo mismo, reconfirmado, sube y el aviso desaparece.
        expect((await confirmarLo({'l-2': 1, 'l-3': 0})).falla, isNull);
        expect((await motor.syncNow()).ok, isTrue);
        expect((await pedido()).rechazoDeLaLlegada, isNull);
        expect(servidor.batches.last.jobs.single.payload['cantidad_recibida_tarde'], 1);
      },
    );
  });

  test('un rechazo viejo no se ve si el servidor ya tiene lo que se mandó', () async {
    await motor.syncNow();
    servidor.offline();
    await confirmarLo({'l-2': 0, 'l-3': 1});
    final job = (await cola()).single;
    servidor
      ..online()
      ..rejectJob(job.clientOpId, '42501', 'ya estaba confirmado');
    await motor.syncNow();
    expect((await pedido()).rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.noPermitido);

    // Otro teléfono lo había confirmado: baja con el total y el rechazo ya no es del pedido que se ve.
    servidor.seed('pedido_item', [
      _linea('l-3', 'p-vida', 20, recibida: 18, tarde: 1, falta: 1, version: 4),
    ]);
    expect((await motor.syncNow()).ok, isTrue);

    final p = await pedido();
    expect(p.rechazoDeLaLlegada, isNull);
    expect(p.faltaLlegar, 2, reason: 'l-2 sigue con 1 y l-3 con 1 que ya bajaron');
  });
}

/// El resultado de confirmar, para no repetir `fold`.
final class Either2 {
  const Either2({this.falla, this.pedido});

  final Failure? falla;
  final Pedido? pedido;
}
