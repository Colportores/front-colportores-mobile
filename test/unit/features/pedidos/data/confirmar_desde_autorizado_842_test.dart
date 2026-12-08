// Confirmar lo recibido desde un pedido AUTORIZADO, sin pasar por DESPACHADO, contra la base real (HU-STK-009,
// #842, docs-organizacion#249): las mismas reglas de siempre (cada línea de 0 a lo autorizado, con todo en cero
// no se confirma, no vuelve atrás, anda sin señal y sube por el sync); y el pedido que el coordinador dejó en
// BORRADOR a nombre de la colportora no se ve.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/recepcion_del_pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/logger_mudo.dart';

final _creado = DateTime.utc(2026, 11, 20, 12);
final _ahora = DateTime.utc(2026, 12, 4, 17, 40, 12);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late RecepcionDelPedidoRepositoryImpl repo;
  late PedidoRepositoryImpl pedidos;
  late ConfirmarRecepcionDelPedidoUseCase caso;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    final local = PedidoLocalDataSourceDrift(db, encolador: encolador);
    repo = RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo());
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    caso = ConfirmarRecepcionDelPedidoUseCase(repo, ahora: () => _ahora);
  });
  tearDown(() => db.close());

  /// Un pedido como baja del servidor, con dos libros y una revista; sin `despachado_en`.
  Future<void> sembrar({String id = 'ped-1', String estado = 'AUTORIZADO'}) async {
    await db
        .into(db.pedidosCasaEditora)
        .insert(
          PedidosCasaEditoraCompanion.insert(
            id: id,
            colportorId: 'col-1',
            fechaPedido: _creado,
            estado: estado,
            montoTotal: const Value(1184000),
            numero: const Value(231),
            createdAt: _creado,
            updatedAt: _creado,
            syncVersion: const Value(7),
          ),
        );
    for (final (lid, producto, cantidad, autorizada) in [
      ('$id-l1', 'p-salud', 4, null),
      ('$id-l2', 'p-hijos', 2, null),
      ('$id-l3', 'p-vida', 20, 18),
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

  Future<List<Pedido>> lista() => pedidos.observar('col-1').first;
  Future<Pedido> leer(String id) async => (await lista()).singleWhere((p) => p.id == id);

  const llegoTodo = {'ped-1-l1': 4, 'ped-1-l2': 2, 'ped-1-l3': 18};
  const llegoMenos = {'ped-1-l1': 4, 'ped-1-l2': 1, 'ped-1-l3': 18};

  group('confirmar desde AUTORIZADO', () {
    test(
      'dado un pedido autorizado, cuando llegó todo, entonces queda RECIBIDO y sube con la sincronización: '
      'las líneas ANTES que el pedido',
      () async {
        await sembrar();
        final antes = await leer('ped-1');
        expect(antes.estado, EstadoDelPedido.autorizado);
        expect(antes.despachadoEn, isNull);
        expect(antes.sePuedeConfirmar, isTrue);

        final r = await caso(ConfirmarRecepcionParams(pedido: antes, recibidoPorLinea: llegoTodo));

        final p = r.getOrElse(() => throw StateError('falló'));
        expect(p.estado, EstadoDelPedido.recibido);
        expect(p.unidadesRecibidas, 24);
        expect((await leer('ped-1')).estado, EstadoDelPedido.recibido);
        expect(encolador.encolados.map((e) => (e.entidad, e.operacion)), [
          ('pedido_item', OperacionSync.update),
          ('pedido_item', OperacionSync.update),
          ('pedido_item', OperacionSync.update),
          ('pedido_casa_editora', OperacionSync.update),
        ]);
        final ultimo = encolador.encolados.last.payload;
        expect(ultimo['estado'], 'RECIBIDO');
        expect(ultimo['recibido_en'], '2026-12-04T17:40:12.000Z');
      },
    );

    test('cuando llegó menos, guarda lo contado y el pedido queda recibido', () async {
      await sembrar();
      final r = await caso(
        ConfirmarRecepcionParams(pedido: await leer('ped-1'), recibidoPorLinea: llegoMenos),
      );

      expect(r.isRight(), isTrue);
      final filas = await db.select(db.pedidoItems).get();
      expect(
        {for (final f in filas) f.id: f.cantidadRecibida},
        {'ped-1-l1': 4, 'ped-1-l2': 1, 'ped-1-l3': 18},
      );
      expect((await leer('ped-1')).unidadesRecibidas, 23);
    });

    test('el tope de cada línea es lo autorizado', () async {
      await sembrar();
      final p = await leer('ped-1');
      final pasada = await caso(
        ConfirmarRecepcionParams(
          pedido: p,
          recibidoPorLinea: const {'ped-1-l1': 4, 'ped-1-l2': 2, 'ped-1-l3': 20},
        ),
      );
      expect(pasada.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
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
      expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'AUTORIZADO');
    });

    test('no vuelve atrás: un segundo toque devuelve lo que había sin encolar de nuevo', () async {
      await sembrar();
      final primera = await repo.confirmar(
        RecepcionDelPedido(pedidoId: 'ped-1', colportorId: 'col-1', recibidoPorLinea: llegoMenos),
        ahora: _ahora,
      );
      expect(encolador.encolados, hasLength(4));

      final segunda = await repo.confirmar(
        RecepcionDelPedido(pedidoId: 'ped-1', colportorId: 'col-1', recibidoPorLinea: llegoTodo),
        ahora: _ahora.add(const Duration(minutes: 5)),
      );

      expect(segunda, primera);
      expect(encolador.encolados, hasLength(4));
    });

    test('un pedido por autorizar o rechazado no se confirma', () async {
      for (final estado in ['PENDIENTE_AUTORIZACION', 'RECHAZADO', 'CANCELADO']) {
        await db.delete(db.pedidoItems).go();
        await db.delete(db.pedidosCasaEditora).go();
        await sembrar(estado: estado);
        final r = await repo.confirmar(
          RecepcionDelPedido(pedidoId: 'ped-1', colportorId: 'col-1', recibidoPorLinea: llegoTodo),
          ahora: _ahora,
        );
        expect(r.fold((f) => f, (_) => null), isA<FailureRecepcionInvalida>(), reason: estado);
      }
      expect(encolador.encolados, isEmpty);
    });

    test('si el motor falla a mitad, no queda nada a medias', () async {
      await sembrar();
      encolador
        ..fallarCon = StateError('motor apagado')
        ..fallarDespuesDe = 1;
      final r = await repo.confirmar(
        RecepcionDelPedido(pedidoId: 'ped-1', colportorId: 'col-1', recibidoPorLinea: llegoTodo),
        ahora: _ahora,
      );
      expect(r.fold((f) => f, (_) => null), isA<FailureRecepcionNoGuardada>());
      expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'AUTORIZADO');
    });
  });

  group('Mis pedidos: lo que baja del servidor', () {
    test('un pedido AUTORIZADO del coordinador se ve y un BORRADOR no', () async {
      await sembrar(id: 'coord-aut');
      await sembrar(id: 'coord-borr', estado: 'BORRADOR');

      final ids = [for (final p in await lista()) p.id];

      expect(ids, ['coord-aut']);
    });
  });
}
