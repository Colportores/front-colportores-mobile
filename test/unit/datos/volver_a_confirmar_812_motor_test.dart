// «Volver a confirmar» (HU-STK-009, #812, seguimiento de #805) con el motor de sync real y la base real: el
// servidor rechaza la confirmación de lo recibido por algo que la colportora corrige (`RC004`, la hora de su
// teléfono; `RC003`, contó de más), ella confirma de nuevo y la segunda confirmación entra. La rechazada no se
// descarta: sigue en la cola, `INVALID`. Con el resto de los códigos no hay vuelta.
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

  group('RC004: la hora del teléfono estaba mal', () {
    test(
      'volver a confirmar con la hora corregida: la segunda confirmación sube y el servidor la acepta; '
      'la rechazada sigue en la cola',
      () async {
        await confirmarYRechazar('RC004');
        expect((await pedido()).sePuedeVolverAConfirmar, isTrue);

        // La colportora corrige la hora del teléfono y vuelve a confirmar, ya con señal.
        reloj = _ahora.add(const Duration(hours: 3));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(r.isRight(), isTrue, reason: '$r');

        // Mientras la nueva sube, ya no muestra el rechazo viejo y la hora es la nueva.
        final recibido = await pedido();
        expect(recibido.estado, EstadoDelPedido.recibido);
        expect(recibido.recibidoEn, reloj);
        expect(recibido.lineas.map((l) => l.cantidadRecibida), [4, 1, 20]);

        // La rechazada no se descartó: la cola tiene las dos, la vieja `INVALID` y la nueva pendiente.
        final delPedido = await colaDelPedido();
        expect(delPedido.where((j) => j.op == 'update'), hasLength(2));
        expect(delPedido.first.state, EstadoJob.invalid);
        expect(delPedido.first.code, 'RC004');
        expect(delPedido.last.state, isNot(EstadoJob.invalid));
        final payload = jsonDecode(delPedido.last.payload) as Map<String, Object?>;
        expect(DateTime.parse(payload['recibido_en']! as String), reloj);

        // La segunda confirmación entra: el servidor queda con el pedido recibido y la hora nueva.
        expect((await motor.syncNow()).ok, isTrue);
        final fila = servidor.rowsOf('pedido_casa_editora').single;
        expect(fila['estado'], 'RECIBIDO');
        expect(DateTime.parse(fila['recibido_en']! as String), reloj);
        expect((await colaDelPedido()).first.state, EstadoJob.invalid);
        expect((await pedido()).estado, EstadoDelPedido.recibido);
      },
    );

    test('sin señal: vuelve a confirmar y sube cuando vuelve la señal', () async {
      await confirmarYRechazar('RC004');
      servidor.offline();
      reloj = _ahora.add(const Duration(hours: 3));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
      expect((await pedido()).estado, EstadoDelPedido.recibido);
      servidor.online();
      expect((await motor.syncNow()).ok, isTrue);
      expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
    });

    test('mientras la segunda confirmación está por subir, el stock suma lo contado', () async {
      await confirmarYRechazar('RC004');
      expect(await stock.observarDe('col-1').first, isEmpty);
      servidor.offline();
      reloj = _ahora.add(const Duration(hours: 3));
      await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
      expect(
        {for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible},
        {'p-hijos': 1, 'p-salud': 4, 'p-vida': 20},
      );
    });
  });

  group('RC003: contó de más', () {
    test('vuelve a confirmar con menos: las líneas suben con lo nuevo y el pedido entra', () async {
      await confirmarYRechazar('RC003');
      reloj = _ahora.add(const Duration(minutes: 30));
      final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 15});
      expect(r.isRight(), isTrue, reason: '$r');
      expect((await pedido()).lineas.map((l) => l.cantidadRecibida), [4, 1, 15]);
      expect((await motor.syncNow()).ok, isTrue);
      final lineas = {
        for (final f in servidor.rowsOf('pedido_item')) f['id']: f['cantidad_recibida'],
      };
      expect(lineas, {'l-1': 4, 'l-2': 1, 'l-3': 15});
      expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
    });

    test(
      'la segunda confirmación puede ser rechazada otra vez: se ve la última y las dos quedan',
      () async {
        await confirmarYRechazar('RC003');
        reloj = _ahora.add(const Duration(minutes: 30));
        await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 19});
        final nueva = (await colaDelPedido()).last;
        servidor.rejectJob(nueva.clientOpId, 'RC004', '');
        await motor.syncNow();
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.horaNoValida);
        expect(p.sePuedeVolverAConfirmar, isTrue);
        final codigos = [
          for (final j in await colaDelPedido())
            if (j.op == 'update') j.code,
        ];
        expect(codigos, ['RC003', 'RC004']);
        // Y una tercera vez todavía se puede.
        reloj = _ahora.add(const Duration(hours: 1));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 18})).isRight(), isTrue);
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
      },
    );
  });

  group('el resto de los códigos no tiene vuelta', () {
    for (final codigo in ['RC001', 'RC002', '42501', 'XX999']) {
      test('$codigo: no se puede volver a confirmar y la cola no cambia', () async {
        await confirmarYRechazar(codigo);
        final p = await pedido();
        expect(p.sePuedeVolverAConfirmar, isFalse);
        expect(p.sePuedeConfirmar, isFalse);
        final antes = (await cola()).length;
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(r.isLeft(), isTrue);
        expect((await cola()).length, antes);
        expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
      });
    }
  });

  group('casos límite', () {
    test('doble toque: la segunda llamada responde lo que había y no encola otra vez', () async {
      await confirmarYRechazar('RC004');
      reloj = _ahora.add(const Duration(hours: 1));
      final primera = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
      final antes = (await cola()).length;
      final segunda = await confirmar(
        ConfirmarRecepcionParams(
          pedido: await pedido(),
          recibidoPorLinea: const {'l-1': 4, 'l-2': 1, 'l-3': 20},
        ),
      );
      // El pedido ya figura recibido (por subir): el caso de uso no lo deja repetir y no se escribe nada.
      expect(primera.isRight(), isTrue);
      expect(segunda.isLeft(), isTrue);
      expect((await cola()).length, antes);
    });

    test(
      'si falla a mitad de camino (el motor se cae al encolar el pedido) no queda nada a medias: sigue el '
      'rechazo, con lo contado antes, y se puede reintentar',
      () async {
        await confirmarYRechazar('RC003');
        final antes = (await cola()).length;
        encolador.fallarAlPedido = true;
        reloj = _ahora.add(const Duration(hours: 1));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 15});
        expect(r.isLeft(), isTrue);
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.lineas.map((l) => l.cantidadRecibida), [4, 1, 20]);
        expect((await cola()).length, antes);

        encolador.fallarAlPedido = false;
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 15})).isRight(), isTrue);
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
      },
    );

    test('lo que se cuenta no pasa de lo despachado ni queda en cero', () async {
      await confirmarYRechazar('RC003');
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 21})).isLeft(), isTrue);
      expect((await confirmarCon(const {'l-1': 0, 'l-2': 0, 'l-3': 0})).isLeft(), isTrue);
      expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
    });

    test(
      'si el servidor ya movió el pedido (lo vuelve a despachar), manda el servidor y se confirma como la primera vez',
      () async {
        await confirmarYRechazar('RC004');
        servidor.seed('pedido_casa_editora', [
          _pedido(version: 12, updatedAt: '2026-11-29T09:00:00+00:00'),
        ]);
        await motor.syncNow();
        expect((await pedido()).estado, EstadoDelPedido.despachado);
        reloj = _ahora.add(const Duration(days: 1));
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        expect((await pedido()).estado, EstadoDelPedido.recibido);
      },
    );
  });
}
