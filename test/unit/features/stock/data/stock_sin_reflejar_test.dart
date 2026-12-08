// Lo que el teléfono hizo con el stock y el servidor todavía no reflejó (HU-STK-004, HU-STK-007, #549):
// «Mi stock» descuenta al instante, sin escribir la réplica `stock`, y deja de contar cuando el servidor lo tiene.
import 'dart:convert';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/datos/drift_sync_meta.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/stock/data/datasources/mi_stock_local_data_source.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_sin_reflejar.dart';
import 'package:colportores_mobile/features/ventas/data/models/devolucion_model.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/devolucion.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../helpers/logger_mudo.dart';

final _t0 = DateTime.utc(2026, 12, 3, 17, 0);
const _yo = 'col-1';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late StockSinReflejarEnElServidor sin;
  var cola = 0;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    sin = StockSinReflejarEnElServidor(db);
    cola = 0;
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
  tearDown(() => db.close());

  Future<void> stockDelServidor(int cantidad, {String producto = 'p-1', String dueno = _yo}) => db
      .into(db.stocks)
      .insert(
        StocksCompanion.insert(
          id: 'st-$producto-$dueno',
          usuarioId: dueno,
          productoId: producto,
          cantidadDisponible: Value(cantidad),
          createdAt: _t0,
          updatedAt: _t0,
        ),
      );

  Future<void> venta([String id = 'v-1', String dueno = _yo]) => db
      .into(db.ventas)
      .insert(
        VentasCompanion.insert(
          id: id,
          espacioPersonaId: 'ep-1',
          numeroTalonario: '0042',
          montoTotal: 100000,
          fecha: _t0,
          colportorId: dueno,
          createdAt: _t0,
          updatedAt: _t0,
        ),
      );

  Future<void> entrega(
    String id, {
    int cantidad = 3,
    bool pendiente = false,
    DateTime? baja,
    String producto = 'p-1',
    String ventaId = 'v-1',
  }) => db
      .into(db.entregas)
      .insert(
        EntregasCompanion.insert(
          id: id,
          ventaId: ventaId,
          productoId: producto,
          cantidad: cantidad,
          pendiente: Value(pendiente),
          fechaEntrega: Value(pendiente ? null : _t0),
          createdAt: _t0,
          updatedAt: _t0,
          deletedAt: Value(baja),
        ),
      );

  Future<void> trabajo(
    String entidad,
    String fila,
    String estado, {
    String op = 'insert',
    Map<String, Object?> payload = const {},
    DateTime? hecho,
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: 'q-${++cola}',
          clientOpId: 'op-$cola',
          entity: entidad,
          op: op,
          payload: jsonEncode(payload),
          rowPk: Value(fila),
          createdAt: _t0.add(Duration(seconds: cola)),
          state: estado,
          doneAt: Value(hecho),
        ),
      );

  Map<String, Object?> payloadDeEntrega({int cantidad = 3, bool pendiente = false}) => {
    'cantidad': cantidad,
    'pendiente': pendiente,
    'deleted_at': null,
  };

  Future<int> neto([String producto = 'p-1']) async => (await sin.leer(_yo)).netoDe(producto);

  group('las entregas (HU-STK-007)', () {
    test(
      'dado que entregué 3 sin señal, cuando miro, el stock baja de 9 a 6 y la réplica no se toca',
      () async {
        await stockDelServidor(9);
        await venta();
        await entrega('e-1');
        await trabajo('entrega', 'e-1', EstadoJob.pending);

        expect(await neto(), -3);
        final lectura = await MiStockLocalDataSource(db).observar(_yo).first;
        expect(lectura.single.tengo, 6);
        expect(lectura.single.delServidor, 9);
        expect(lectura.single.entregadoSinSubir, 3);
        expect(lectura.single.sinSubir, isTrue);
        // La réplica sigue diciendo lo que dijo el servidor.
        expect((await db.select(db.stocks).getSingle()).cantidadDisponible, 9);
      },
    );

    test('dado que la entrega es para otro día, cuando miro, no sale de la mochila', () async {
      await stockDelServidor(9);
      await venta();
      await entrega('e-1', pendiente: true);
      await trabajo(
        'entrega',
        'e-1',
        EstadoJob.pending,
        payload: payloadDeEntrega(pendiente: true),
      );

      expect(await neto(), 0);
      final lectura = await MiStockLocalDataSource(db).observar(_yo).first;
      expect(lectura.single.tengo, 9);
      expect(lectura.single.porEntregar, 3);
    });

    test(
      'dado que la entrega para otro día se hace hoy, cuando miro, baja y deja de estar por entregar',
      () async {
        await stockDelServidor(9);
        await venta();
        await entrega('e-1');
        // Se creó pendiente y subió así; ahora sale un update que la marca entregada.
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega(pendiente: true));
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.pending,
          op: 'update',
          payload: payloadDeEntrega(),
        );

        expect(await neto(), -3);
      },
    );

    test(
      'dado que el servidor ya la descontó, cuando el job sube, deja de contar y no se resta dos veces',
      () async {
        await stockDelServidor(6);
        await venta();
        await entrega('e-1');
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());

        expect(await neto(), 0);
        expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 6);
      },
    );

    for (final estado in EstadoJob.sinAplicar) {
      test(
        'dado un job $estado, cuando miro, la entrega cuenta hasta que el servidor la tenga',
        () async {
          await venta();
          await entrega('e-1');
          await trabajo('entrega', 'e-1', estado);

          expect(await neto(), -3);
        },
      );
    }

    test('dado un job rechazado, cuando miro, no cuenta: el servidor no lo aplicó', () async {
      await venta();
      await entrega('e-1');
      await trabajo('entrega', 'e-1', EstadoJob.invalid);

      expect(await neto(), 0);
    });

    test(
      'dado que deshice una entrega que el servidor ya descontó, cuando miro, el stock vuelve a subir',
      () async {
        await stockDelServidor(6);
        await venta();
        await entrega('e-1', baja: _t0);
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.pending,
          op: 'update',
          payload: {'deleted_at': 'x'},
        );

        expect(await neto(), 3);
        expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 9);
      },
    );

    test(
      'dado que le bajé la cantidad a una entrega ya descontada, cuando miro, sube la diferencia',
      () async {
        await stockDelServidor(6);
        await venta();
        await entrega('e-1', cantidad: 1);
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.pending,
          op: 'update',
          payload: payloadDeEntrega(cantidad: 1),
        );

        expect(await neto(), 2);
      },
    );

    test(
      'dado que entregué más de lo que tenía, cuando miro, el descuadre queda a la vista',
      () async {
        await stockDelServidor(2);
        await venta();
        await entrega('e-1', cantidad: 5);
        await trabajo('entrega', 'e-1', EstadoJob.pending);

        final p = (await MiStockLocalDataSource(db).observar(_yo).first).single;
        expect(p.tengo, -3);
        expect(p.descuadre, isTrue);
        expect(p.registrado, 2);
        expect(p.entregadoSinSubir, 5);
      },
    );

    test(
      'dado que no tengo stock cargado, cuando entrego, aparece con el número en negativo',
      () async {
        await venta();
        await entrega('e-1');
        await trabajo('entrega', 'e-1', EstadoJob.pending);

        final p = (await MiStockLocalDataSource(db).observar(_yo).first).single;
        expect(p.tengo, -3);
        expect(p.delServidor, isNull);
      },
    );

    test('dado la venta de otra colportora en el mismo teléfono, cuando miro, no cuenta', () async {
      await venta('v-ajena', 'otra');
      await entrega('e-1', ventaId: 'v-ajena');
      await trabajo('entrega', 'e-1', EstadoJob.pending);

      expect(await neto(), 0);
    });

    test(
      'dado un payload ilegible en un job subido, cuando miro, no rompe y cuenta la entrega entera',
      () async {
        await venta();
        await entrega('e-1');
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-x',
                clientOpId: 'op-x',
                entity: 'entrega',
                op: 'insert',
                payload: 'no es json',
                rowPk: const Value('e-1'),
                createdAt: _t0,
                state: EstadoJob.done,
              ),
            );
        await trabajo('entrega', 'e-1', EstadoJob.pending, op: 'update');

        expect(await neto(), -3);
      },
    );
  });

  group('entre el push y el pull (el servidor ya lo aplicó, el stock todavía no bajó)', () {
    final bajada = _t0.add(const Duration(minutes: 10));

    Future<void> bajoEn(DateTime cuando) => DriftSyncMeta(db).write(lastPullAt: cuando);

    test(
      'dado una entrega de 3 con el stock en 9 y el job subido después de la última bajada, cuando miro, sigue en 6',
      () async {
        await bajoEn(bajada);
        await stockDelServidor(9);
        await venta();
        await entrega('e-1');
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.done,
          payload: payloadDeEntrega(),
          hecho: bajada.add(const Duration(minutes: 1)),
        );

        expect(await neto(), -3);
        expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 6);
      },
    );

    test(
      'dado que el pull bajó después de que subió, cuando miro, el stock del servidor ya la trae y no se resta de nuevo',
      () async {
        await bajoEn(bajada);
        await stockDelServidor(6);
        await venta();
        await entrega('e-1');
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.done,
          payload: payloadDeEntrega(),
          hecho: bajada.subtract(const Duration(minutes: 1)),
        );

        expect(await neto(), 0);
        expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 6);
      },
    );

    test('dado que nunca bajó nada, cuando miro, lo que subió cuenta', () async {
      await venta();
      await entrega('e-1');
      await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega(), hecho: _t0);

      expect(await neto(), -3);
    });

    test(
      'dado un ajuste de +10 subido y sin bajar, cuando miro, el stock dice 10 y «Ajustaste hoy: +10»',
      () async {
        await bajoEn(bajada);
        await db
            .into(db.movimientosStock)
            .insert(
              MovimientosStockCompanion.insert(
                id: 'a-1',
                usuarioId: _yo,
                productoId: 'p-1',
                tipo: 'AJUSTE_ENTRADA',
                cantidad: 10,
                motivo: const Value('STOCK_INICIAL'),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await trabajo(
          'movimiento_stock',
          'a-1',
          EstadoJob.done,
          hecho: bajada.add(const Duration(minutes: 1)),
        );

        final p = (await MiStockLocalDataSource(db, ahora: () => _t0).observar(_yo).first).single;
        expect((p.tengo, p.delServidor), (10, null));
        expect(p.ajusteDeHoy?.conSigno, 10);
      },
    );

    test(
      'dado que la entrega ya estaba reflejada y se deshace y sube después, cuando miro, devuelve lo que falta',
      () async {
        await bajoEn(bajada);
        await stockDelServidor(6);
        await venta();
        await entrega('e-1', baja: _t0);
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.done,
          payload: payloadDeEntrega(),
          hecho: bajada.subtract(const Duration(minutes: 5)),
        );
        await trabajo(
          'entrega',
          'e-1',
          EstadoJob.done,
          op: 'update',
          payload: {'deleted_at': 'x'},
          hecho: bajada.add(const Duration(minutes: 1)),
        );

        expect(await neto(), 3);
      },
    );
  });

  group('lo dejado en una entrevista (backend 0160)', () {
    Future<void> dejar({int cantidad = 2, DateTime? baja}) async {
      await db
          .into(db.visitas)
          .insert(
            VisitasCompanion.insert(
              id: 'vis-1',
              espacioId: 'esp-1',
              fecha: _t0,
              tipoResultado: 'ENTREVISTA',
              colportorId: _yo,
              createdAt: _t0,
              updatedAt: _t0,
            ),
          );
      await db
          .into(db.visitaMisioneros)
          .insert(
            VisitaMisionerosCompanion.insert(
              id: 'vm-1',
              visitaId: 'vis-1',
              productoId: 'p-1',
              cantidad: cantidad,
              createdAt: _t0,
              updatedAt: _t0,
              deletedAt: Value(baja),
            ),
          );
    }

    test('dado que dejé 2 sin señal, cuando miro, el stock baja 2', () async {
      await dejar();
      await trabajo('visita_misionero', 'vm-1', EstadoJob.pending);

      expect(await neto(), -2);
    });

    test('dado que ya subió, cuando miro, deja de contar', () async {
      await dejar();
      await trabajo('visita_misionero', 'vm-1', EstadoJob.done, payload: {'cantidad': 2});

      expect(await neto(), 0);
    });

    test('dado que corregí a 1 lo que ya había subido como 2, cuando miro, sube 1', () async {
      await dejar(cantidad: 1);
      await trabajo('visita_misionero', 'vm-1', EstadoJob.done, payload: {'cantidad': 2});
      await trabajo(
        'visita_misionero',
        'vm-1',
        EstadoJob.pending,
        op: 'update',
        payload: {'cantidad': 1},
      );

      expect(await neto(), 1);
    });
  });

  group('las devoluciones (HU-VEN-004)', () {
    Future<void> devolver(String id, int cantidad) => db
        .into(db.devoluciones)
        .insert(
          DevolucionesCompanion.insert(
            id: id,
            ventaId: 'v-1',
            productosDevueltos: DevolucionModel.productosAJson([
              ProductoDevuelto(productoId: 'p-1', ventaItemId: 'i-1', cantidad: cantidad),
            ]),
            fechaDevolucion: _t0,
            createdAt: _t0.add(Duration(seconds: cola)),
            updatedAt: _t0,
          ),
        );

    test('dado que devolví lo entregado, cuando miro, vuelve al stock', () async {
      await venta();
      await entrega('e-1');
      await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
      await devolver('d-1', 2);
      await trabajo('devolucion', 'd-1', EstadoJob.pending);

      expect(await neto(), 2);
    });

    test(
      'dado que devolví más de lo entregado, cuando miro, solo vuelve lo que salió de la mochila',
      () async {
        await venta();
        await entrega('e-1');
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
        await devolver('d-1', 5);
        await trabajo('devolucion', 'd-1', EstadoJob.pending);

        expect(await neto(), 3);
      },
    );

    test('dado que devolví lo que nunca entregué, cuando miro, no sube nada', () async {
      await venta();
      await entrega('e-1', pendiente: true);
      await devolver('d-1', 2);
      await trabajo('devolucion', 'd-1', EstadoJob.pending);

      expect(await neto(), 0);
    });

    test(
      'dado dos devoluciones de lo mismo, cuando miro, la segunda solo suma lo que quedaba',
      () async {
        await venta();
        await entrega('e-1');
        await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
        await devolver('d-1', 2);
        await trabajo('devolucion', 'd-1', EstadoJob.done, payload: {'deleted_at': null});
        await devolver('d-2', 2);
        await trabajo('devolucion', 'd-2', EstadoJob.pending);

        // La primera ya subió y el servidor la trae; de la segunda solo vuelve 1 (entregó 3, ya volvieron 2).
        expect(await neto(), 1);
      },
    );

    test('dado que ya subió la devolución, cuando miro, deja de contar', () async {
      await venta();
      await entrega('e-1');
      await trabajo('entrega', 'e-1', EstadoJob.done, payload: payloadDeEntrega());
      await devolver('d-1', 2);
      await trabajo('devolucion', 'd-1', EstadoJob.done, payload: {'deleted_at': null});

      expect(await neto(), 0);
    });
  });

  group('los ajustes (HU-STK-004)', () {
    Future<void> ajuste(String id, String tipo, int cantidad, {String motivo = 'STOCK_INICIAL'}) =>
        db
            .into(db.movimientosStock)
            .insert(
              MovimientosStockCompanion.insert(
                id: id,
                usuarioId: _yo,
                productoId: 'p-1',
                tipo: tipo,
                cantidad: cantidad,
                motivo: Value(motivo),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );

    test('dado un ajuste sin subir, cuando miro, suma o resta y la réplica no se toca', () async {
      await stockDelServidor(0);
      await ajuste('a-1', 'AJUSTE_ENTRADA', 10);
      await ajuste('a-2', 'AJUSTE_SALIDA', 2, motivo: 'LIBROS_DANIADOS');
      await trabajo('movimiento_stock', 'a-1', EstadoJob.pending);
      await trabajo('movimiento_stock', 'a-2', EstadoJob.pending);

      expect(await neto(), 8);
      expect((await db.select(db.stocks).getSingle()).cantidadDisponible, 0);
      expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 8);
    });

    test(
      'dado que el servidor ya lo aplicó y bajó en el pull, cuando miro, no se cuenta dos veces',
      () async {
        await stockDelServidor(10);
        await ajuste('a-1', 'AJUSTE_ENTRADA', 10);
        await trabajo('movimiento_stock', 'a-1', EstadoJob.done);

        expect(await neto(), 0);
        expect((await MiStockLocalDataSource(db).observar(_yo).first).single.tengo, 10);
      },
    );

    test(
      'dado un movimiento que bajó del servidor y nunca tuvo job, cuando miro, no cuenta',
      () async {
        await stockDelServidor(10);
        await ajuste('m-9', 'AJUSTE_ENTRADA', 10);

        expect(await neto(), 0);
      },
    );

    test('dado un ajuste rechazado, cuando miro, no cuenta', () async {
      await ajuste('a-1', 'AJUSTE_ENTRADA', 10);
      await trabajo('movimiento_stock', 'a-1', EstadoJob.invalid);

      expect(await neto(), 0);
    });
  });

  test('dado todo junto, cuando miro, cada cosa suma o resta una sola vez', () async {
    await stockDelServidor(10);
    await venta();
    await entrega('e-1');
    await trabajo('entrega', 'e-1', EstadoJob.pending); // −3
    await db
        .into(db.movimientosStock)
        .insert(
          MovimientosStockCompanion.insert(
            id: 'a-1',
            usuarioId: _yo,
            productoId: 'p-1',
            tipo: 'AJUSTE_ENTRADA',
            cantidad: 4,
            motivo: const Value('CONTEO'),
            createdAt: _t0,
            updatedAt: _t0,
          ),
        );
    await trabajo('movimiento_stock', 'a-1', EstadoJob.pending); // +4

    final lectura = await sin.leer(_yo);
    expect(lectura.netoDe('p-1'), 1);
    expect(lectura.porProducto['p-1']!.entregado, 3);
    expect(lectura.porProducto['p-1']!.ajustado, 4);
    expect(await sin.netoPorProducto(_yo), {'p-1': 1});
    expect(lectura.efectos.single.talonario, '0042');
    final p = (await MiStockLocalDataSource(db).observar(_yo).first).single;
    expect((p.tengo, p.delServidor, p.sinSubir), (11, 10, true));
  });

  test('dado un producto sin nada sin reflejar, cuando miro, no hay nada que sumar', () async {
    await stockDelServidor(5);

    final lectura = await sin.leer(_yo);

    expect(lectura.porProducto, isEmpty);
    expect(lectura.netoDe('p-1'), 0);
    expect(await sin.netoPorProducto(_yo), isEmpty);
    expect((await MiStockLocalDataSource(db).observar(_yo).first).single.sinSubir, isFalse);
  });
}
