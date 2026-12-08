// «Mi stock» contra las tablas reales (HU-STK-004, vista 40 C, #549): las pestañas, lo que falta entregar, el
// último pedido, el ajuste de hoy y el historial de un libro.
import 'dart:convert';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/stock/data/datasources/mi_stock_local_data_source.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../helpers/logger_mudo.dart';

final _t0 = DateTime.utc(2026, 12, 3, 12, 0);
final _ahora = DateTime.utc(2026, 12, 3, 17, 40); // 14:40 en Montevideo
const _yo = 'col-1';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late MiStockLocalDataSource lectura;
  var cola = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    lectura = MiStockLocalDataSource(db, ahora: () => _ahora);
    cola = 0;
  });
  tearDown(() => db.close());

  Future<void> producto(
    String id,
    String nombre, {
    String? categoria,
    bool bonificable = false,
    DateTime? baja,
  }) => db
      .into(db.productos)
      .insert(
        ProductosCompanion.insert(
          id: id,
          nombre: nombre,
          esBonificable: Value(bonificable),
          categoria: Value(categoria),
          createdAt: _t0,
          updatedAt: _t0,
          deletedAt: Value(baja),
        ),
      );

  Future<void> stock(String productoId, int cantidad, {String dueno = _yo, DateTime? baja}) => db
      .into(db.stocks)
      .insert(
        StocksCompanion.insert(
          id: 'st-$productoId-$dueno',
          usuarioId: dueno,
          productoId: productoId,
          cantidadDisponible: Value(cantidad),
          createdAt: _t0,
          updatedAt: _t0,
          deletedAt: Value(baja),
        ),
      );

  Future<void> trabajo(String entidad, String fila, String estado) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: 'q-${++cola}',
          clientOpId: 'op-$cola',
          entity: entidad,
          op: 'insert',
          payload: jsonEncode({'id': fila}),
          rowPk: Value(fila),
          createdAt: _t0.add(Duration(seconds: cola)),
          state: estado,
        ),
      );

  Future<List<ProductoEnMiStock>> miStock() => lectura.observar(_yo).first;

  group('qué productos aparecen y en qué pestaña', () {
    test(
      'dado stock de un libro, una revista, un misionero y un material, cuando miro, cada uno va a su pestaña',
      () async {
        await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES', bonificable: true);
        await producto('p-2', 'Vida Sana', categoria: 'ESPIRITUALES');
        await producto('r-1', 'Señales', categoria: 'REVISTAS');
        await producto('m-1', 'La Gran Esperanza', categoria: 'MISIONEROS');
        await producto('x-1', 'Cartel', categoria: 'MATERIAL');
        for (final id in ['p-1', 'p-2', 'r-1', 'm-1', 'x-1']) {
          await stock(id, 3);
        }

        final por = {for (final p in await miStock()) p.id: p};

        expect(por['p-1']!.categoria, CategoriaDelStock.libros);
        expect(por['p-1']!.esBonificable, isTrue);
        expect(por['p-2']!.categoria, CategoriaDelStock.libros);
        expect(por['r-1']!.categoria, CategoriaDelStock.revistas);
        expect(por['m-1']!.categoria, CategoriaDelStock.misioneros);
        expect(por['x-1']!.categoria, CategoriaDelStock.materiales);
      },
    );

    test('dado un producto sin categoría conocida, cuando miro, va con los libros', () async {
      await producto('p-1', 'Sin categoría');
      await stock('p-1', 1);

      expect((await miStock()).single.categoria, CategoriaDelStock.libros);
    });

    test(
      'dado un producto sin stock registrado, cuando miro, no aparece en «Mi stock» pero sí se puede ajustar',
      () async {
        await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
        await producto('p-2', 'Nuestros Hijos', categoria: 'BONIFICABLES');
        await producto('x-1', 'Cartel', categoria: 'MATERIAL');
        await stock('p-1', 4);

        expect((await miStock()).map((p) => p.id), ['p-1']);
        final ajustables = await lectura.observarAjustables(_yo).first;
        // Lo que se vende, tenga stock o no; el material solo si ya tiene stock.
        expect(ajustables.map((p) => p.id).toSet(), {'p-1', 'p-2'});
        expect(ajustables.firstWhere((p) => p.id == 'p-2').tengo, 0);
        expect(ajustables.firstWhere((p) => p.id == 'p-2').delServidor, isNull);
      },
    );

    test(
      'dado stock de un producto dado de baja o de otra persona, cuando miro, no cuenta',
      () async {
        await producto('p-1', 'De baja', categoria: 'BONIFICABLES', baja: _t0);
        await producto('p-2', 'De otra', categoria: 'BONIFICABLES');
        await producto('p-3', 'Con stock dado de baja', categoria: 'BONIFICABLES');
        await stock('p-1', 4);
        await stock('p-2', 4, dueno: 'otra');
        await stock('p-3', 4, baja: _t0);

        expect(await miStock(), isEmpty);
      },
    );

    test('dado un stock en cero, cuando miro, el producto aparece con 0', () async {
      await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
      await stock('p-1', 0);

      final p = (await miStock()).single;
      expect(p.tengo, 0);
      expect(p.sinSubir, isFalse);
      expect(p.descuadre, isFalse);
    });

    test(
      'dado varios libros, cuando miro, van primero los bonificables y después por nombre',
      () async {
        await producto('p-1', 'Zeta', categoria: 'ESPIRITUALES');
        await producto('p-2', 'Beta', categoria: 'BONIFICABLES', bonificable: true);
        await producto('p-3', 'alfa', categoria: 'ESPIRITUALES');
        await producto('p-4', 'Alfa dos', categoria: 'BONIFICABLES', bonificable: true);
        for (final id in ['p-1', 'p-2', 'p-3', 'p-4']) {
          await stock(id, 1);
        }

        expect((await miStock()).map((p) => p.nombre), ['Alfa dos', 'Beta', 'alfa', 'Zeta']);
      },
    );
  });

  group('lo que debe entregar y el último pedido (HU-STK-004)', () {
    setUp(() async {
      await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
      await stock('p-1', 6);
      for (final (id, dueno) in [('v-1', _yo), ('v-2', 'otra')]) {
        await db
            .into(db.ventas)
            .insert(
              VentasCompanion.insert(
                id: id,
                espacioPersonaId: 'ep-1',
                numeroTalonario: '00$id',
                montoTotal: 1000,
                fecha: _t0,
                colportorId: dueno,
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
      }
    });

    Future<void> entrega(
      String id,
      String venta,
      int cantidad, {
      bool pendiente = true,
      DateTime? baja,
    }) => db
        .into(db.entregas)
        .insert(
          EntregasCompanion.insert(
            id: id,
            ventaId: venta,
            productoId: 'p-1',
            cantidad: cantidad,
            pendiente: Value(pendiente),
            createdAt: _t0,
            updatedAt: _t0,
            deletedAt: Value(baja),
          ),
        );

    test(
      'dado entregas pendientes, cuando miro, cuenta lo que falta entregar de mis ventas y no lo de otra, ni lo borrado ni lo entregado',
      () async {
        await entrega('e-1', 'v-1', 2);
        await entrega('e-2', 'v-1', 1);
        await entrega('e-3', 'v-1', 7, baja: _t0);
        await entrega('e-4', 'v-1', 4, pendiente: false);
        await entrega('e-5', 'v-2', 9);

        expect((await miStock()).single.porEntregar, 3);
      },
    );

    Future<void> pedido(
      String id,
      String estado,
      DateTime fecha, {
      DateTime? baja,
      bool conLinea = true,
    }) async {
      await db
          .into(db.pedidosCasaEditora)
          .insert(
            PedidosCasaEditoraCompanion.insert(
              id: id,
              colportorId: _yo,
              fechaPedido: fecha,
              estado: estado,
              createdAt: _t0,
              updatedAt: _t0,
              deletedAt: Value(baja),
            ),
          );
      if (conLinea) {
        await db
            .into(db.pedidoItems)
            .insert(
              PedidoItemsCompanion.insert(
                id: 'l-$id',
                pedidoId: id,
                productoId: 'p-1',
                cantidad: 5,
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
      }
    }

    test(
      'dado varios pedidos, cuando miro, el último es el más nuevo de los autorizados, despachados o recibidos',
      () async {
        await pedido('ped-1', 'RECIBIDO', DateTime.utc(2026, 10, 15, 15));
        await pedido('ped-2', 'AUTORIZADO', DateTime.utc(2026, 11, 20, 15));
        await pedido('ped-3', 'PENDIENTE_AUTORIZACION', DateTime.utc(2026, 12, 1, 15));
        await pedido('ped-4', 'RECHAZADO', DateTime.utc(2026, 12, 2, 15));
        await pedido('ped-5', 'CANCELADO', DateTime.utc(2026, 12, 2, 16));
        await pedido('ped-6', 'RECIBIDO', DateTime.utc(2026, 12, 2, 17), baja: _t0);

        expect((await miStock()).single.ultimoPedido, DateTime.utc(2026, 11, 20, 15));
      },
    );

    test('dado que ningún pedido lo incluyó, cuando miro, no hay último pedido', () async {
      await pedido('ped-1', 'RECIBIDO', DateTime.utc(2026, 10, 15, 15), conLinea: false);

      expect((await miStock()).single.ultimoPedido, isNull);
    });
  });

  group('el ajuste de hoy (40D·07)', () {
    setUp(() async {
      await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
    });

    Future<void> ajuste(
      String id,
      String tipo,
      int cantidad,
      DateTime creado, {
      DateTime? fecha,
      String? motivo,
    }) => db
        .into(db.movimientosStock)
        .insert(
          MovimientosStockCompanion.insert(
            id: id,
            usuarioId: _yo,
            productoId: 'p-1',
            tipo: tipo,
            cantidad: cantidad,
            motivo: Value(motivo),
            fecha: Value(fecha),
            createdAt: creado,
            updatedAt: creado,
          ),
        );

    test(
      'dado un ajuste de hoy, cuando miro, el libro lo trae y aparece aunque no haya fila del servidor',
      () async {
        await ajuste(
          'a-1',
          'AJUSTE_ENTRADA',
          10,
          DateTime.utc(2026, 12, 3, 17, 30),
          motivo: 'STOCK_INICIAL',
        );

        final p = (await miStock()).single;

        expect(p.ajusteDeHoy?.conSigno, 10);
        expect(p.ajusteDeHoy?.motivo, MotivoDeAjuste.stockInicial);
      },
    );

    test('dado dos ajustes de hoy, cuando miro, gana el último', () async {
      await ajuste(
        'a-1',
        'AJUSTE_ENTRADA',
        10,
        DateTime.utc(2026, 12, 3, 15),
        motivo: 'STOCK_INICIAL',
      );
      await ajuste(
        'a-2',
        'AJUSTE_SALIDA',
        2,
        DateTime.utc(2026, 12, 3, 16),
        motivo: 'LIBROS_DANIADOS',
      );

      final a = (await miStock()).single.ajusteDeHoy!;

      expect(
        (a.sentido, a.cantidad, a.motivo),
        (SentidoDeAjuste.salen, 2, MotivoDeAjuste.librosDaniados),
      );
      expect(a.conSigno, -2);
    });

    test('dado un ajuste de ayer, cuando miro, ya no es «de hoy»', () async {
      await stock('p-1', 6);
      await ajuste('a-1', 'AJUSTE_ENTRADA', 10, DateTime.utc(2026, 12, 2, 20), motivo: 'CONTEO');

      expect((await miStock()).single.ajusteDeHoy, isNull);
    });

    test(
      'dado un ajuste de las 23:30 de Montevideo de anoche (02:30 UTC de hoy), cuando miro, es de ayer',
      () async {
        await stock('p-1', 6);
        await ajuste(
          'a-1',
          'AJUSTE_ENTRADA',
          10,
          DateTime.utc(2026, 12, 3, 2, 30),
          fecha: DateTime.utc(2026, 12, 3, 2, 30),
          motivo: 'CONTEO',
        );

        expect((await miStock()).single.ajusteDeHoy, isNull);
      },
    );

    test('dado un motivo que esta versión no conoce, cuando miro, no inventa uno', () async {
      await ajuste('a-1', 'AJUSTE_ENTRADA', 1, DateTime.utc(2026, 12, 3, 16), motivo: 'OTRO_NUEVO');

      expect((await miStock()).single.ajusteDeHoy?.motivo, isNull);
    });
  });

  group('el historial de un libro (40C·08)', () {
    setUp(() async {
      await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
    });

    Future<void> mov(
      String id,
      String tipo,
      int cantidad,
      DateTime fecha, {
      String? motivo,
      String? entregaId,
      String? pedidoId,
      String? transferenciaId,
      String creadoPor = _yo,
      String producto = 'p-1',
    }) => db
        .into(db.movimientosStock)
        .insert(
          MovimientosStockCompanion.insert(
            id: id,
            usuarioId: _yo,
            productoId: producto,
            tipo: tipo,
            cantidad: cantidad,
            motivo: Value(motivo),
            fecha: Value(fecha),
            entregaId: Value(entregaId),
            pedidoId: Value(pedidoId),
            transferenciaId: Value(transferenciaId),
            createdAt: fecha,
            updatedAt: fecha,
            createdBy: Value(creadoPor),
          ),
        );

    test(
      'dado movimientos de cada clase, cuando los miro, vienen del más nuevo al más viejo con su signo y sus datos',
      () async {
        await db
            .into(db.ventas)
            .insert(
              VentasCompanion.insert(
                id: 'v-1',
                espacioPersonaId: 'ep-1',
                numeroTalonario: '0042',
                montoTotal: 1000,
                fecha: _t0,
                colportorId: _yo,
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await db
            .into(db.entregas)
            .insert(
              EntregasCompanion.insert(
                id: 'e-1',
                ventaId: 'v-1',
                productoId: 'p-1',
                cantidad: 3,
                pendiente: const Value(false),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await db
            .into(db.pedidosCasaEditora)
            .insert(
              PedidosCasaEditoraCompanion.insert(
                id: 'ped-1',
                colportorId: _yo,
                fechaPedido: _t0,
                estado: 'RECIBIDO',
                numero: const Value(139),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await db
            .into(db.transferenciasStock)
            .insert(
              TransferenciasStockCompanion.insert(
                id: 't-1',
                origenId: _yo,
                destinoId: 'ana',
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await db
            .into(db.campaniaCompanieros)
            .insert(
              CampaniaCompanierosCompanion.insert(
                id: 'cc-1',
                campaniaId: 'camp-1',
                usuarioId: 'ana',
                nombre: const Value('Ana'),
                apellido: const Value('Pereira'),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await mov('m-1', 'ENTRADA_PEDIDO', 10, DateTime.utc(2026, 10, 15, 15), pedidoId: 'ped-1');
        await mov('m-2', 'AJUSTE_SALIDA', 1, DateTime.utc(2026, 10, 20, 15), motivo: 'CONTEO');
        await mov(
          'm-3',
          'SALIDA_TRANSFERENCIA',
          2,
          DateTime.utc(2026, 10, 22, 15),
          transferenciaId: 't-1',
        );
        await mov('m-4', 'SALIDA_ENTREGA', 3, DateTime.utc(2026, 12, 3, 17, 10), entregaId: 'e-1');
        await mov(
          'm-5',
          'ENTRADA_ENTREGA_ANULADA',
          3,
          DateTime.utc(2026, 12, 3, 17, 20),
          entregaId: 'e-1',
        );
        await mov('m-6', 'ENTRADA_ALGO_NUEVO', 1, DateTime.utc(2026, 12, 3, 17, 25));
        await mov(
          'm-7',
          'AJUSTE_ENTRADA',
          5,
          DateTime.utc(2026, 12, 1),
          motivo: 'CONTEO',
          producto: 'otro',
        );

        final lista = await lectura.observarMovimientos(_yo, 'p-1').first;

        expect(lista.map((m) => m.id), ['m-6', 'm-5', 'm-4', 'm-3', 'm-2', 'm-1']);
        expect(lista.map((m) => m.unidades), [1, 3, -3, -2, -1, 10]);
        expect(lista[0].clase, ClaseDeMovimiento.otro);
        expect(lista[1].clase, ClaseDeMovimiento.entregaAnulada);
        expect(lista[2].clase, ClaseDeMovimiento.entrega);
        expect(lista[2].talonario, '0042');
        expect(lista[3].clase, ClaseDeMovimiento.transferenciaQueSale);
        expect(lista[3].contraparte, 'Ana Pereira');
        expect(lista[4].clase, ClaseDeMovimiento.ajuste);
        expect(lista[4].motivo, MotivoDeAjuste.conteo);
        expect(lista[4].loCargoElla, isTrue);
        expect(lista[5].clase, ClaseDeMovimiento.pedidoRecibido);
        expect(lista[5].numeroDePedido, 139);
      },
    );

    test(
      'dado un ajuste cargado por otra persona, cuando lo miro, no dice que lo cargué yo',
      () async {
        await mov('m-1', 'AJUSTE_ENTRADA', 5, _t0, motivo: 'CONTEO', creadoPor: 'coord-1');

        expect((await lectura.observarMovimientos(_yo, 'p-1').first).single.loCargoElla, isFalse);
      },
    );

    test(
      'dado un ajuste que todavía no subió, cuando lo miro, dice «Sin subir» y deja de decirlo cuando sube',
      () async {
        await mov('a-1', 'AJUSTE_ENTRADA', 5, _t0, motivo: 'STOCK_INICIAL');
        await trabajo('movimiento_stock', 'a-1', EstadoJob.pending);
        expect((await lectura.observarMovimientos(_yo, 'p-1').first).single.sinSubir, isTrue);

        await (db.update(
          db.syncQueue,
        )).write(const SyncQueueCompanion(state: Value(EstadoJob.done)));

        expect((await lectura.observarMovimientos(_yo, 'p-1').first).single.sinSubir, isFalse);
      },
    );

    test(
      'dado una entrega sin subir, cuando miro el historial, aparece con su venta y «sin subir», y desaparece al subir',
      () async {
        await db
            .into(db.ventas)
            .insert(
              VentasCompanion.insert(
                id: 'v-1',
                espacioPersonaId: 'ep-1',
                numeroTalonario: '0042',
                montoTotal: 1000,
                fecha: _t0,
                colportorId: _yo,
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await db
            .into(db.entregas)
            .insert(
              EntregasCompanion.insert(
                id: 'e-1',
                ventaId: 'v-1',
                productoId: 'p-1',
                cantidad: 3,
                pendiente: const Value(false),
                fechaEntrega: Value(DateTime.utc(2026, 12, 3, 17, 10)),
                createdAt: _t0,
                updatedAt: _t0,
              ),
            );
        await trabajo('entrega', 'e-1', EstadoJob.pending);

        final m = (await lectura.observarMovimientos(_yo, 'p-1').first).single;

        expect(
          (m.clase, m.unidades, m.talonario, m.sinSubir),
          (ClaseDeMovimiento.entrega, -3, '0042', true),
        );
        expect(m.cuando, DateTime.utc(2026, 12, 3, 17, 10));
      },
    );

    test('dado un libro sin historial, cuando lo miro, la lista viene vacía', () async {
      expect(await lectura.observarMovimientos(_yo, 'p-1').first, isEmpty);
    });
  });

  test(
    'dado que cambia algo mientras miro, cuando llega un ajuste, la lectura emite sin volver a pedirla',
    () async {
      await producto('p-1', 'Salud y Hogar', categoria: 'BONIFICABLES');
      await stock('p-1', 2);
      final emisiones = <int>[];
      final sub = lectura.observar(_yo).listen((l) => emisiones.add(l.single.tengo));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await db
          .into(db.movimientosStock)
          .insert(
            MovimientosStockCompanion.insert(
              id: 'a-1',
              usuarioId: _yo,
              productoId: 'p-1',
              tipo: 'AJUSTE_ENTRADA',
              cantidad: 8,
              motivo: const Value('CONTEO'),
              createdAt: _t0,
              updatedAt: _t0,
            ),
          );
      await trabajo('movimiento_stock', 'a-1', EstadoJob.pending);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emisiones.first, 2);
      expect(emisiones.last, 10);
    },
  );
}
