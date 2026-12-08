// Confirmar lo recibido de un pedido despachado contra la base real (HU-STK-009, #796; backend-supabase 0216):
// qué se guarda en el teléfono, qué sube por el sync y en qué orden (las líneas ANTES que el pedido), que anda
// sin señal, que no se pierde ni se duplica con un reintento, y que el stock del teléfono muestra lo recibido
// mientras el servidor no lo sumó.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/armado_del_pedido_local_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/models/pedido_model.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/recepcion_del_pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
import 'package:colportores_mobile/features/transferencias/data/datasources/materiales_local_data_source_drift.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/logger_mudo.dart';

final _creado = DateTime.utc(2026, 11, 20, 12);
final _ahora = DateTime.utc(2026, 11, 28, 17, 40, 12);

Auditoria pedidoAuditoria() =>
    Auditoria(createdAt: _creado, updatedAt: _ahora, createdBy: 'col-1', syncVersion: 7);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late PedidoLocalDataSourceDrift local;
  late RecepcionDelPedidoRepositoryImpl repo;
  late PedidoRepositoryImpl pedidos;
  late ConfirmarRecepcionDelPedidoUseCase caso;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    local = PedidoLocalDataSourceDrift(db, encolador: encolador);
    repo = RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo());
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    caso = ConfirmarRecepcionDelPedidoUseCase(repo, ahora: () => _ahora);
  });
  tearDown(() => db.close());

  /// Un pedido como baja del servidor: despachado, con número, dos libros y una revista.
  Future<void> sembrar({
    String id = 'ped-1',
    String estado = 'DESPACHADO',
    String colportor = 'col-1',
    List<(String, String, int, int?)>? lineas,
  }) async {
    await db
        .into(db.pedidosCasaEditora)
        .insert(
          PedidosCasaEditoraCompanion.insert(
            id: id,
            colportorId: colportor,
            fechaPedido: _creado,
            estado: estado,
            montoTotal: const Value(1184000),
            numero: const Value(231),
            createdAt: _creado,
            updatedAt: _creado,
            syncVersion: const Value(7),
          ),
        );
    for (final (lid, producto, cantidad, autorizada)
        in lineas ??
            [
              ('$id-l1', 'p-salud', 4, null),
              ('$id-l2', 'p-hijos', 2, null),
              ('$id-l3', 'p-vida', 20, null),
            ]) {
      await db
          .into(db.pedidoItems)
          .insert(
            PedidoItemsCompanion.insert(
              id: lid,
              pedidoId: id,
              productoId: producto,
              cantidad: cantidad,
              cantidadAutorizada: Value(autorizada),
              precioUnitario: const Value(100000),
              createdAt: _creado,
              updatedAt: _creado,
              syncVersion: const Value(3),
            ),
          );
    }
  }

  Future<Pedido> leer(String id) async =>
      (await pedidos.observar('col-1').first).singleWhere((p) => p.id == id);

  RecepcionDelPedido cuenta(
    Map<String, int> porLinea, {
    String id = 'ped-1',
    String col = 'col-1',
  }) => RecepcionDelPedido(pedidoId: id, colportorId: col, recibidoPorLinea: porLinea);

  const llegoTodo = {'ped-1-l1': 4, 'ped-1-l2': 2, 'ped-1-l3': 20};
  const llegoMenos = {'ped-1-l1': 4, 'ped-1-l2': 1, 'ped-1-l3': 20};

  group('qué sube', () {
    test('la línea manda id y cantidad_recibida; el pedido, id, RECIBIDO y recibido_en', () {
      final a = pedidoAuditoria();
      final linea = PedidoModel.recepcionDeLineaAJson('l-1', 3, a);
      expect(linea.keys.toSet(), {
        'id',
        'cantidad_recibida',
        'created_at',
        'updated_at',
        'created_by',
        'deleted_at',
        'sync_version',
      });
      expect(linea['cantidad_recibida'], 3);
      final pedido = PedidoModel.recepcionDelPedidoAJson('p-1', _ahora, a);
      expect(pedido.keys.toSet(), {
        'id',
        'estado',
        'recibido_en',
        'created_at',
        'updated_at',
        'created_by',
        'deleted_at',
        'sync_version',
      });
      expect(pedido['estado'], 'RECIBIDO');
      expect(pedido['recibido_en'], '2026-11-28T17:40:12.000Z');
      // Lo que decide el servidor no sube.
      expect(pedido.containsKey('monto_faltante'), isFalse);
      expect(pedido.containsKey('despachado_en'), isFalse);
      expect(pedido.containsKey('monto_total'), isFalse);
    });

    test('la hora de recibido sube en UTC aunque llegue en hora local', () {
      final local = DateTime(2026, 11, 28, 14, 40, 12);
      final json = PedidoModel.recepcionDelPedidoAJson('p-1', local, pedidoAuditoria());
      expect(json['recibido_en'], endsWith('Z'));
      expect(DateTime.parse(json['recibido_en']! as String), local.toUtc());
    });
  });

  group('confirmar', () {
    test(
      'dado un pedido despachado, cuando confirma lo recibido, entonces queda RECIBIDO con lo contado '
      'y encola las líneas ANTES que el pedido',
      () async {
        await sembrar();
        final r = await caso(
          ConfirmarRecepcionParams(pedido: await leer('ped-1'), recibidoPorLinea: llegoMenos),
        );

        final p = r.getOrElse(() => throw StateError('falló'));
        expect(p.estado, EstadoDelPedido.recibido);
        expect(p.unidadesRecibidas, 25);
        expect((await leer('ped-1')).estado, EstadoDelPedido.recibido);
        final filas = await db.select(db.pedidoItems).get();
        expect(
          {for (final f in filas) f.id: f.cantidadRecibida},
          {'ped-1-l1': 4, 'ped-1-l2': 1, 'ped-1-l3': 20},
        );
        expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'RECIBIDO');

        expect(encolador.encolados.map((e) => (e.entidad, e.operacion)), [
          ('pedido_item', OperacionSync.update),
          ('pedido_item', OperacionSync.update),
          ('pedido_item', OperacionSync.update),
          ('pedido_casa_editora', OperacionSync.update),
        ]);
        expect(encolador.encolados.take(3).map((e) => e.payload['cantidad_recibida']), [4, 1, 20]);
        final ultimo = encolador.encolados.last.payload;
        expect(ultimo['estado'], 'RECIBIDO');
        expect(ultimo['recibido_en'], '2026-11-28T17:40:12.000Z');
        // La versión que el teléfono tiene sube en el job, para que el motor la mantenga al día.
        expect(ultimo['sync_version'], 7);
        expect(encolador.encolados.first.payload['sync_version'], 3);
      },
    );

    test('el teléfono no toca la deuda ni el monto: la diferencia es de la coordinadora', () async {
      await sembrar();
      await caso(
        ConfirmarRecepcionParams(pedido: await leer('ped-1'), recibidoPorLinea: llegoMenos),
      );
      final fila = await db.select(db.pedidosCasaEditora).getSingle();
      expect(fila.montoTotal, 1184000);
      expect(fila.montoAutorizado, isNull);
      expect(await db.select(db.stocks).get(), isEmpty);
      // Y lo que sube no lleva ningún monto.
      for (final e in encolador.encolados) {
        expect(e.payload.keys.where((k) => k.contains('monto')), isEmpty);
      }
    });

    test('con una línea autorizada en menos, el tope es lo autorizado', () async {
      await sembrar(lineas: [('ped-1-l1', 'p-salud', 4, 3), ('ped-1-l2', 'p-hijos', 2, null)]);
      final p = await leer('ped-1');
      final pasada = await caso(
        ConfirmarRecepcionParams(pedido: p, recibidoPorLinea: const {'ped-1-l1': 4, 'ped-1-l2': 2}),
      );
      expect(pasada.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>());
      final bien = await caso(
        ConfirmarRecepcionParams(pedido: p, recibidoPorLinea: const {'ped-1-l1': 3, 'ped-1-l2': 2}),
      );
      expect(bien.isRight(), isTrue);
    });

    test('con todo en cero no se confirma: no se escribe ni se encola nada', () async {
      await sembrar();
      final r = await caso(
        ConfirmarRecepcionParams(
          pedido: await leer('ped-1'),
          recibidoPorLinea: const {'ped-1-l1': 0, 'ped-1-l2': 0, 'ped-1-l3': 0},
        ),
      );
      expect(r.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
      expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'DESPACHADO');
      expect(
        [for (final f in await db.select(db.pedidoItems).get()) f.cantidadRecibida],
        [null, null, null],
      );
    });

    test(
      'el repositorio mismo se defiende del cero, de un exceso y de una línea que falta o sobra',
      () async {
        await sembrar();
        for (final malo in [
          <String, int>{'ped-1-l1': 0, 'ped-1-l2': 0, 'ped-1-l3': 0},
          {'ped-1-l1': 5, 'ped-1-l2': 2, 'ped-1-l3': 20},
          {'ped-1-l1': -1, 'ped-1-l2': 2, 'ped-1-l3': 20},
          {'ped-1-l1': 4, 'ped-1-l2': 2},
          {'ped-1-l1': 4, 'ped-1-l2': 2, 'ped-1-l3': 20, 'otra': 1},
          {'ped-1-l1': 4, 'ped-1-l2': 2, 'ped-1-lX': 20},
        ]) {
          final r = await repo.confirmar(cuenta(malo), ahora: _ahora);
          expect(r.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>(), reason: '$malo');
        }
        expect(encolador.encolados, isEmpty);
        expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'DESPACHADO');
      },
    );

    test('un pedido por autorizar, ajeno o inexistente no se confirma', () async {
      await sembrar(id: 'ped-1', estado: 'PENDIENTE_AUTORIZACION');
      await sembrar(id: 'ped-2', colportor: 'col-9');
      for (final r in [
        await repo.confirmar(cuenta(llegoTodo), ahora: _ahora),
        await repo.confirmar(
          cuenta(const {'ped-2-l1': 4, 'ped-2-l2': 2, 'ped-2-l3': 20}, id: 'ped-2'),
          ahora: _ahora,
        ),
        await repo.confirmar(cuenta(llegoTodo, id: 'no-existe'), ahora: _ahora),
        await repo.confirmar(
          cuenta(const {'ped-2-l1': 4, 'ped-2-l2': 2, 'ped-2-l3': 20}, id: 'ped-2', col: 'col-1'),
          ahora: _ahora,
        ),
      ]) {
        expect(r.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>());
      }
      expect(encolador.encolados, isEmpty);
    });

    test(
      'un segundo toque o un reintento no escribe ni encola de nuevo y devuelve lo que había',
      () async {
        await sembrar();
        final primera = await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
        expect(encolador.encolados, hasLength(4));
        final segunda = await repo.confirmar(
          cuenta(llegoTodo),
          ahora: _ahora.add(const Duration(minutes: 5)),
        );
        expect(segunda.isRight(), isTrue);
        // No se cambia lo que se confirmó: «después no se cambia».
        expect(segunda.getOrElse(() => throw StateError('')).unidadesRecibidas, 25);
        expect(segunda, primera);
        expect(encolador.encolados, hasLength(4));
        expect(
          [for (final f in await db.select(db.pedidoItems).get()) f.cantidadRecibida],
          [4, 1, 20],
        );
      },
    );

    test('dos confirmaciones al mismo tiempo se encolan una sola vez', () async {
      await sembrar();
      final rs = await Future.wait([
        repo.confirmar(cuenta(llegoMenos), ahora: _ahora),
        repo.confirmar(cuenta(llegoMenos), ahora: _ahora),
      ]);
      expect(rs.every((r) => r.isRight()), isTrue);
      expect(encolador.encolados, hasLength(4));
    });

    test(
      'si el motor falla a mitad, no queda nada a medias y se puede reintentar con lo mismo',
      () async {
        await sembrar();
        for (final despues in [0, 1, 3]) {
          encolador
            ..encolados.clear()
            ..fallarCon = StateError('motor apagado')
            ..fallarDespuesDe = despues;
          final r = await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
          expect(
            r.fold((f) => f, (_) => null),
            isA<FailureRecepcionNoGuardada>(),
            reason: '$despues',
          );
          expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'DESPACHADO');
          expect(
            [for (final f in await db.select(db.pedidoItems).get()) f.cantidadRecibida],
            [null, null, null],
          );
          expect(encolador.encolados, hasLength(despues));
        }
        encolador
          ..fallarCon = null
          ..encolados.clear();
        final r = await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
        expect(r.isRight(), isTrue);
        expect(encolador.encolados, hasLength(4));
      },
    );

    test('la falla de guardar no vuelca cantidades ni ids en el mensaje', () async {
      await sembrar();
      encolador.fallarCon = StateError('motor apagado');
      final f = (await repo.confirmar(
        cuenta(llegoMenos),
        ahora: _ahora,
      )).fold((f) => f, (_) => null);
      expect(f.toString(), isNot(contains('ped-1')));
      expect((f! as FailureRecepcionNoGuardada).causa, 'StateError');
    });

    test('la lectura vuelve a ver el pedido recibido y su resumen', () async {
      await sembrar();
      await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
      final p = await leer('ped-1');
      expect(p.estado, EstadoDelPedido.recibido);
      expect(p.lineasConFaltante.map((l) => l.id), ['ped-1-l2']);
    });
  });

  group('el stock del teléfono con lo recibido, hasta que baje el del servidor', () {
    late StockLocalDataSource stock;
    late ArmadoDelPedidoLocalDrift armado;
    late MaterialesLocalDataSourceDrift materiales;

    setUp(() {
      stock = StockLocalDataSource(db);
      armado = ArmadoDelPedidoLocalDrift(db);
      materiales = MaterialesLocalDataSourceDrift(db);
    });

    Future<void> filaDeStock(String producto, int cantidad) => db
        .into(db.stocks)
        .insert(
          StocksCompanion.insert(
            id: 'st-$producto',
            usuarioId: 'col-1',
            productoId: producto,
            cantidadDisponible: Value(cantidad),
            createdAt: _creado,
            updatedAt: _creado,
          ),
        );

    Future<void> producto(String id, String nombre) => db
        .into(db.productos)
        .insert(
          ProductosCompanion.insert(
            id: id,
            nombre: nombre,
            categoria: const Value('BONIFICABLES'),
            esBonificable: const Value(true),
            precioBaseCompra: const Value(100000),
            createdAt: _creado,
            updatedAt: _creado,
          ),
        );

    Future<Map<String, int>> hoy() async => {
      for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible,
    };

    Future<void> marcarJob(String estado) =>
        (db.update(db.syncQueue)..where((q) => q.entity.equals('pedido_casa_editora'))).write(
          SyncQueueCompanion(state: Value(estado)),
        );

    /// Un job de la cola con el estado que el motor le da: el encolador de memoria no escribe en la cola.
    Future<void> job(
      String estado, {
      String entidad = 'pedido_casa_editora',
      String op = 'update',
    }) => db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'job-$estado-$entidad',
            clientOpId: 'op-$estado-$entidad',
            entity: entidad,
            op: op,
            payload: '{}',
            createdAt: _ahora,
            state: estado,
            rowPk: const Value('ped-1'),
          ),
        );

    test('apenas se confirma, el stock suma lo recibido (con y sin fila del servidor)', () async {
      await sembrar();
      await filaDeStock('p-salud', 2);
      await job(EstadoJob.pending);
      expect(await hoy(), {'p-salud': 2});

      await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);

      expect(await hoy(), {'p-salud': 6, 'p-hijos': 1, 'p-vida': 20});
      final deUno = await stock.deProducto('col-1', 'p-hijos');
      expect(deUno!.cantidadDisponible, 1);
      expect((await stock.deProducto('col-1', 'p-salud'))!.cantidadDisponible, 6);
      expect(await stock.deProducto('col-1', 'otro'), isNull);
    });

    test('mientras el job está pendiente, en vuelo, bloqueado o en espera, suma', () async {
      await sembrar();
      await filaDeStock('p-salud', 2);
      await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
      for (final estado in EstadoJob.sinAplicar) {
        await db.delete(db.syncQueue).go();
        await job(estado);
        expect((await hoy())['p-salud'], 6, reason: estado);
      }
    });

    test('cuando el job subió (DONE) o el servidor lo rechazó (INVALID), deja de sumar', () async {
      await sembrar();
      await filaDeStock('p-salud', 6);
      await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
      for (final estado in [EstadoJob.done, EstadoJob.invalid]) {
        await db.delete(db.syncQueue).go();
        await job(estado);
        expect(await hoy(), {'p-salud': 6}, reason: estado);
      }
    });

    test(
      'el pedido que llegó recibido del servidor (sin job) no suma: el stock del servidor ya lo tiene',
      () async {
        await sembrar(estado: 'RECIBIDO', lineas: [('ped-1-l1', 'p-salud', 4, null)]);
        await (db.update(
          db.pedidoItems,
        )).write(const PedidoItemsCompanion(cantidadRecibida: Value(4)));
        await filaDeStock('p-salud', 4);
        expect(await hoy(), {'p-salud': 4});
      },
    );

    test('el job de otra entidad o de otro pedido no hace sumar', () async {
      await sembrar();
      await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
      await job(EstadoJob.pending, entidad: 'pedido_item');
      await job(EstadoJob.pending, op: 'insert');
      expect(await hoy(), isEmpty);
    });

    test('lo recibido de otra colportora no suma al stock de esta', () async {
      await sembrar(
        estado: 'RECIBIDO',
        colportor: 'col-9',
        lineas: [('ped-1-l1', 'p-salud', 4, null)],
      );
      await db.update(db.pedidoItems).write(const PedidoItemsCompanion(cantidadRecibida: Value(3)));
      await job(EstadoJob.pending);
      expect(await hoy(), isEmpty);
    });

    test('una línea recibida en cero no agrega un producto con cantidad cero', () async {
      await sembrar();
      final r = await repo.confirmar(
        cuenta(const {'ped-1-l1': 0, 'ped-1-l2': 1, 'ped-1-l3': 20}),
        ahora: _ahora,
      );
      expect(r.isRight(), isTrue);
      await job(EstadoJob.pending);
      expect(await hoy(), {'p-hijos': 1, 'p-vida': 20});
    });

    test('el stock del pedido (37A) y de las transferencias cuentan lo mismo', () async {
      await producto('p-salud', 'Salud y Hogar');
      await filaDeStock('p-salud', 2);
      await sembrar(lineas: [('ped-1-l1', 'p-salud', 4, null)]);
      await job(EstadoJob.pending);
      await repo.confirmar(cuenta(const {'ped-1-l1': 3}), ahora: _ahora);

      final productos = await armado.observarProductos('col-1').first;
      expect(productos.singleWhere((p) => p.id == 'p-salud').stock, 5);
      final mats = await materiales.observar('col-1').first;
      expect(mats.singleWhere((m) => m.id == 'p-salud').tengo, 5);

      await marcarJob(EstadoJob.done);
      expect((await armado.observarProductos('col-1').first).single.stock, 2);
      expect((await materiales.observar('col-1').first).single.tengo, 2);
    });

    test(
      'el stream avisa del cambio cuando se confirma y cuando el job sube, sin repetir lo igual',
      () async {
        await sembrar();
        await filaDeStock('p-salud', 2);
        final vistos = <Map<String, int>>[];
        final sub = stock
            .observarDe('col-1')
            .listen(
              (filas) => vistos.add({for (final f in filas) f.productoId: f.cantidadDisponible}),
            );
        addTearDown(sub.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await job(EstadoJob.pending);
        await repo.confirmar(cuenta(llegoMenos), ahora: _ahora);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await marcarJob(EstadoJob.done);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(vistos.first, {'p-salud': 2});
        expect(vistos, contains(equals({'p-salud': 6, 'p-hijos': 1, 'p-vida': 20})));
        expect(vistos.last, {'p-salud': 2});
        for (var i = 1; i < vistos.length; i++) {
          expect(vistos[i], isNot(vistos[i - 1]));
        }
      },
    );
  });
}
