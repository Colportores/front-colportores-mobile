// QA de #830 («Llegó antes», HU-STK-009; decisión de Cristian, 03/12): lo que el teléfono hace cuando el libro que
// faltaba llega ANTES de que la coordinadora elija esperar o descontar, con el motor real de sync y la base real.
// Casos que no cubre el archivo del implementador (`llegada_tardia_en_el_motor_823_test.dart`):
// - la coordinadora decide MIENTRAS la confirmación espera sin señal (el pull trae `faltante_decision`,
//   `monto_descontado` y sus fechas, columnas que el teléfono no guarda): sin conteo doble, nada trabado;
// - la primera confirmación todavía no subió (#835): el teléfono calcula «falta llegar» y las dos confirmaciones
//   de la misma línea suben en orden, primero la recepción y después lo que llegó.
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
    // Lo que valida el servidor de verdad (0217) y que el servidor falso no sabe:
    // - un `update` de una línea que cambia a la vez lo recibido y lo que llegó tarde vuelve 42501;
    // - lo que llegó tarde de una línea que todavía no está contada vuelve RC005 (nada que cerrar).
    final contadas = {
      for (final f in rowsOf('pedido_item'))
        if (f['cantidad_recibida'] != null) f['id'],
    };
    for (final j in batch.jobs) {
      if (j.entity != 'pedido_item' || j.op != Op.update) continue;
      final recepcion = j.payload.containsKey('cantidad_recibida');
      final tarde = j.payload.containsKey('cantidad_recibida_tarde');
      if (recepcion && tarde) {
        rejectJob(
          j.clientOpId,
          '42501',
          'lo que llegó después se confirma aparte de lo que recibiste',
        );
      } else if (tarde && !contadas.contains(j.payload['id'])) {
        rejectJob(j.clientOpId, 'RC005', 'este producto no estaba contado en lo que recibiste');
      }
      if (recepcion && !tarde) contadas.add(j.payload['id']);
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
      // Como el trigger de 0217: lo que falta es lo despachado menos lo recibido y lo que llegó tarde.
      if (j.entity == 'pedido_item' &&
          (actual.containsKey('cantidad_recibida_tarde') ||
              actual.containsKey('cantidad_recibida'))) {
        fundida['falta_llegar'] =
            (fundida['cantidad']! as int) -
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

  group('la primera confirmación todavía no subió (#835)', () {
    // Mariela recibió 25 de los 26 libros; el que faltaba (de «Vida») le llega al día siguiente. Las dos
    // confirmaciones son sin señal.
    const primera = {'l-1': 4, 'l-2': 2, 'l-3': 19};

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
        ])
        ..seed('stock', [
          for (final prod in ['p-salud', 'p-hijos', 'p-vida']) _stock(prod, 0, version: 2),
        ]);
      await motor.syncNow();
    }

    Future<void> confirmarLaPrimera([Map<String, int> recibido = primera]) async {
      final r = await confirmarPrimera(
        ConfirmarRecepcionParams(pedido: await pedido(), recibidoPorLinea: recibido),
      );
      expect(r.isRight(), isTrue, reason: '$r');
    }

    Future<List<String>> subidos() async => [
      for (final b in servidor.batches)
        for (final j in b.jobs)
          if (j.entity == 'pedido_item' || j.entity == 'pedido_casa_editora')
            '${j.entity}:${j.payload['id']}:'
                '${j.payload.keys.where((k) => const ['cantidad_recibida', 'cantidad_recibida_tarde', 'estado'].contains(k)).join('+')}',
    ];

    test('sin señal, apenas confirma la primera ya ve «Falta llegar: 1» y puede confirmar lo que '
        'llegó', () async {
      await despachado();
      servidor.offline();
      await confirmarLaPrimera();

      final p = await pedido();
      expect(p.estado, EstadoDelPedido.recibido);
      expect(p.faltaLlegar, 1);
      expect([for (final l in p.lineasPorLlegar) (l.id, l.faltaLlegar)], [('l-3', 1)]);
      expect(p.sePuedeConfirmarLoQueLlego, isTrue);
      expect(await cola(), hasLength(4), reason: '3 líneas y el pedido: la primera, sin tocar');
    });

    test(
      'las dos confirmaciones sin señal suben en orden: primero la recepción y después lo que llegó, '
      'cada una en su job, y el stock suma las dos una sola vez',
      () async {
        await despachado();
        servidor.offline();
        await confirmarLaPrimera();
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});

        // Al día siguiente, todavía sin señal, llega el que faltaba.
        expect((await confirmarLo({'l-3': 1})).falla, isNull);
        final p = await pedido();
        expect(p.faltaLlegar, 0);
        expect(p.sePuedeConfirmarLoQueLlego, isFalse);
        expect(p.lineas.singleWhere((l) => l.id == 'l-3').recibidaEnTotal, 20);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});

        // En la cola: la recepción de la línea NO se fundió con lo que llegó después.
        final jobs = await cola();
        expect(jobs, hasLength(5));
        final deVida = [
          for (final j in jobs)
            if (j.rowPk == 'l-3') j.payload,
        ];
        expect(deVida, hasLength(2));
        expect(deVida.first, contains('"cantidad_recibida":19'));
        expect(deVida.first, isNot(contains('cantidad_recibida_tarde')));
        expect(deVida.last, contains('"cantidad_recibida_tarde":1'));
        expect(deVida.last, isNot(contains('"cantidad_recibida":')));

        // Vuelve la señal: el servidor las acepta las dos, en ese orden, y no queda nada trabado.
        servidor.online();
        final r = await motor.syncNow();
        expect(r.ok, isTrue, reason: '$r');
        expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
        expect(await subidos(), [
          'pedido_item:l-1:cantidad_recibida',
          'pedido_item:l-2:cantidad_recibida',
          'pedido_item:l-3:cantidad_recibida',
          'pedido_casa_editora:ped-1:estado',
          'pedido_item:l-3:cantidad_recibida_tarde',
        ]);
        final enElServidor = servidor.rowsOf('pedido_item').singleWhere((f) => f['id'] == 'l-3');
        expect(enElServidor['cantidad_recibida'], 19);
        expect(enElServidor['cantidad_recibida_tarde'], 1);
        expect(enElServidor['falta_llegar'], 0);

        // Lo que baja del servidor (el pull) no cambia lo que se ve ni cuenta dos veces.
        servidor.seed('stock', [
          _stock('p-salud', 4, version: 3),
          _stock('p-hijos', 2, version: 3),
          _stock('p-vida', 20, version: 3),
        ]);
        expect((await motor.syncNow()).ok, isTrue);
        expect((await pedido()).faltaLlegar, 0);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});
      },
    );

    test(
      'si el servidor rechaza la segunda (RC005), el aviso de siempre: la línea queda como la tiene el '
      'servidor y se puede volver a confirmar',
      () async {
        await despachado();
        servidor.offline();
        await confirmarLaPrimera();
        expect((await confirmarLo({'l-3': 1})).falla, isNull);
        final segunda = (await cola()).last;
        servidor
          ..online()
          ..rejectJob(
            segunda.clientOpId,
            'RC005',
            'tu coordinador todavía no decidió qué hacer con lo que faltó',
          );

        expect((await motor.syncNow()).ok, isTrue);
        final estados = [for (final j in await cola()) j.state];
        expect(estados.take(4), everyElement(EstadoJob.done), reason: 'la primera sí subió');
        expect(estados.last, EstadoJob.invalid);
        servidor.clearRejections();
        servidor.seed('pedido_item', [
          _linea('l-1', 'p-salud', 4, recibida: 4, falta: 0, version: 4),
          _linea('l-2', 'p-hijos', 2, recibida: 2, falta: 0, version: 4),
          _linea('l-3', 'p-vida', 20, recibida: 19, falta: 1, version: 4),
        ]);
        // El servidor suma lo recibido a su stock, y lo de la segunda no.
        servidor.seed('stock', [
          _stock('p-salud', 4, version: 3),
          _stock('p-hijos', 2, version: 3),
          _stock('p-vida', 19, version: 3),
        ]);
        expect((await motor.syncNow()).ok, isTrue);

        final p = await pedido();
        expect(p.rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.sinDecisionDeLaCoordinadora);
        expect(p.faltaLlegar, 1, reason: 'lo que el servidor no aceptó sigue faltando');
        expect(p.sePuedeConfirmarLoQueLlego, isTrue);
        expect(await stockDeHoy(), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 19});
        expect((await confirmarLo({'l-3': 1})).falla, isNull);
        expect((await pedido()).rechazoDeLaLlegada, isNull);
      },
    );

    test(
      'varias llegadas seguidas antes de subir: una sola confirmación de lo que llegó con el total, y '
      'nunca más de lo que faltaba',
      () async {
        await despachado();
        servidor.offline();
        await confirmarLaPrimera(const {'l-1': 4, 'l-2': 1, 'l-3': 18});
        expect((await pedido()).faltaLlegar, 3);
        expect((await confirmarLo({'l-2': 0, 'l-3': 1})).falla, isNull);
        expect((await pedido()).faltaLlegar, 2);
        expect((await confirmarLo({'l-2': 1, 'l-3': 1})).falla, isNull);
        final p = await pedido();
        expect(p.faltaLlegar, 0);
        // Ya no falta nada: no se ofrece y, si se fuerza, no se acepta.
        final de = await confirmarLo({'l-3': 1}, p);
        expect(de.falla, isNotNull);

        servidor.online();
        expect((await motor.syncNow()).ok, isTrue);
        expect([for (final j in await cola()) j.state], everyElement(EstadoJob.done));
        expect(await subidos(), [
          'pedido_item:l-1:cantidad_recibida',
          'pedido_item:l-2:cantidad_recibida',
          'pedido_item:l-3:cantidad_recibida',
          'pedido_casa_editora:ped-1:estado',
          'pedido_item:l-3:cantidad_recibida_tarde',
          'pedido_item:l-2:cantidad_recibida_tarde',
        ]);
        final deVida = servidor.rowsOf('pedido_item').singleWhere((f) => f['id'] == 'l-3');
        expect(deVida['cantidad_recibida_tarde'], 2);
        expect(deVida['falta_llegar'], 0);
      },
    );

    test(
      'lo que se contó completo no ofrece nada, con o sin señal; y una línea sin contar tampoco',
      () async {
        await despachado();
        expect(
          (await pedido()).sePuedeConfirmarLoQueLlego,
          isFalse,
          reason: 'despachado: no es recibido',
        );
        servidor.offline();
        await confirmarLaPrimera(const {'l-1': 4, 'l-2': 2, 'l-3': 20});
        final p = await pedido();
        expect(p.faltaLlegar, 0);
        expect(p.sePuedeConfirmarLoQueLlego, isFalse);
      },
    );
  });
}

final class Either2 {
  const Either2({this.falla, this.pedido});

  final Failure? falla;
  final Pedido? pedido;
}
