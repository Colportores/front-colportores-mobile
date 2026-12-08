// La fecha real de despacho y de recepción, y la confirmación que el servidor rechazó (HU-STK-009, #805;
// seguimiento de #796, decisiones del 01/12; backend-supabase 0216), contra la base real:
// - `despachado_en` y `recibido_en` se guardan y se leen (el pull los trae, la confirmación local pone la suya);
// - la hora de «Recibido» es la de la confirmación en el teléfono aunque suba días después;
// - un `update` rechazado (`RC001` a `RC004`, `42501`) se lee como «No se pudo confirmar» con la causa, sin
//   tocar la cola y sin borrar nada, y si hay una confirmación nueva por subir, deja de mostrarse.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/recepcion_del_pedido_repository.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/logger_mudo.dart';

final _creado = DateTime.utc(2026, 11, 20, 12);
final _despachado = DateTime.utc(2026, 11, 21, 15, 30);
final _confirmo = DateTime.utc(2026, 11, 28, 17, 40, 12);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late PedidoLocalDataSourceDrift local;
  late PedidoRepositoryImpl pedidos;
  late RecepcionDelPedidoRepositoryImpl recepcion;
  var n = 0;

  setUp(() {
    n = 0;
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    local = PedidoLocalDataSourceDrift(db, encolador: EncoladorSyncEnMemoria());
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    recepcion = RecepcionDelPedidoRepositoryImpl(local, logger: loggerMudo());
  });
  tearDown(() => db.close());

  Future<void> sembrar({
    String id = 'ped-1',
    String estado = 'DESPACHADO',
    DateTime? despachadoEn,
    DateTime? recibidoEn,
    int? cantidadRecibida,
    int syncVersion = 0,
  }) async {
    await db
        .into(db.pedidosCasaEditora)
        .insert(
          PedidosCasaEditoraCompanion.insert(
            id: id,
            colportorId: 'col-1',
            fechaPedido: _creado,
            estado: estado,
            numero: const Value(231),
            despachadoEn: Value(despachadoEn),
            recibidoEn: Value(recibidoEn),
            createdAt: _creado,
            updatedAt: _creado,
            syncVersion: Value(syncVersion),
          ),
        );
    await db
        .into(db.pedidoItems)
        .insert(
          PedidoItemsCompanion.insert(
            id: '$id-l1',
            pedidoId: id,
            productoId: 'p-salud',
            cantidad: 4,
            cantidadRecibida: Value(cantidadRecibida),
            createdAt: _creado,
            updatedAt: _creado,
          ),
        );
  }

  Future<void> trabajo(
    String pk, {
    required String estado,
    String codigo = '',
    String entidad = 'pedido_casa_editora',
    String op = 'update',
    String payload = '{}',
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: 'job-${++n}',
          clientOpId: 'op-$n',
          entity: entidad,
          op: op,
          payload: payload,
          createdAt: DateTime.utc(2026, 11, 28, 17, 41, n),
          state: estado,
          code: Value(codigo),
          rowPk: Value(pk),
        ),
      );

  Future<Pedido> leer(String id) async =>
      (await pedidos.observar('col-1').first).singleWhere((p) => p.id == id);

  group('la fecha real', () {
    test('un pedido que baja con despachado_en y recibido_en los trae en el pedido', () async {
      await sembrar(
        estado: 'RECIBIDO',
        despachadoEn: _despachado,
        recibidoEn: _confirmo,
        cantidadRecibida: 4,
      );
      final p = await leer('ped-1');
      expect(p.despachadoEn, _despachado);
      expect(p.recibidoEn, _confirmo);
    });

    test('un pedido de antes, sin las columnas llenas, las trae en null', () async {
      await sembrar();
      final p = await leer('ped-1');
      expect(p.despachadoEn, isNull);
      expect(p.recibidoEn, isNull);
    });

    test(
      'al confirmar lo recibido se guarda la hora de la confirmación, que es la que sube',
      () async {
        await sembrar(despachadoEn: _despachado);
        final r = await recepcion.confirmar(
          RecepcionDelPedido(
            pedidoId: 'ped-1',
            colportorId: 'col-1',
            recibidoPorLinea: const {'ped-1-l1': 4},
          ),
          ahora: _confirmo,
        );
        final devuelto = r.getOrElse(() => throw StateError('falló'));
        expect(devuelto.recibidoEn, _confirmo);
        expect(devuelto.despachadoEn, _despachado);

        final fila = await db.select(db.pedidosCasaEditora).getSingle();
        expect(fila.recibidoEn, _confirmo);
        expect(fila.despachadoEn, _despachado);
        // Y lo que se lee es lo mismo.
        expect((await leer('ped-1')).recibidoEn, _confirmo);
      },
    );

    test('un segundo toque a confirmar no pisa la hora de la primera confirmación', () async {
      await sembrar(despachadoEn: _despachado);
      final cuenta = RecepcionDelPedido(
        pedidoId: 'ped-1',
        colportorId: 'col-1',
        recibidoPorLinea: const {'ped-1-l1': 4},
      );
      await recepcion.confirmar(cuenta, ahora: _confirmo);
      await recepcion.confirmar(cuenta, ahora: _confirmo.add(const Duration(days: 2)));
      expect((await db.select(db.pedidosCasaEditora).getSingle()).recibidoEn, _confirmo);
    });

    test('cancelar un pedido conserva lo que el pedido ya traía', () async {
      await sembrar(estado: 'PENDIENTE_AUTORIZACION', despachadoEn: null);
      final r = await pedidos.cancelar(id: 'ped-1', colportorId: 'col-1', ahora: _confirmo);
      expect(r.isRight(), isTrue);
      expect((await leer('ped-1')).estado, EstadoDelPedido.cancelado);
    });
  });

  group('la confirmación rechazada', () {
    const codigos = {
      'RC001': CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
      'RC002': CausaDelRechazoAlConfirmar.faltoContar,
      'RC003': CausaDelRechazoAlConfirmar.masDeLoDespachado,
      'RC004': CausaDelRechazoAlConfirmar.horaNoValida,
      '42501': CausaDelRechazoAlConfirmar.noPermitido,
      '23514': CausaDelRechazoAlConfirmar.otra,
      'FILA_INEXISTENTE': CausaDelRechazoAlConfirmar.otra,
      '': CausaDelRechazoAlConfirmar.otra,
    };
    for (final MapEntry(key: codigo, value: causa) in codigos.entries) {
      test(
        'dado el update de RECIBIDO rechazado con «$codigo», se lee «No se pudo confirmar» ($causa)',
        () async {
          await sembrar(
            estado: 'RECIBIDO',
            despachadoEn: _despachado,
            recibidoEn: _confirmo,
            cantidadRecibida: 3,
          );
          await trabajo('ped-1', estado: EstadoJob.invalid, codigo: codigo);

          final p = await leer('ped-1');
          expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
          expect(p.rechazoAlConfirmar, causa);
          // No se borra nada: lo contado, la hora de la confirmación y el pedido siguen.
          expect(p.lineas.single.cantidadRecibida, 3);
          expect(p.recibidoEn, _confirmo);
          expect(await db.select(db.pedidosCasaEditora).get(), hasLength(1));
          expect(await db.select(db.pedidoItems).get(), hasLength(1));
        },
      );
    }

    test('la cola no se toca: el job rechazado sigue ahí, igual que estaba', () async {
      await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4);
      await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC004');
      await leer('ped-1');
      final job = await db.select(db.syncQueue).getSingle();
      expect(job.state, EstadoJob.invalid);
      expect(job.code, 'RC004');
    });

    test('con el update todavía por subir, o ya subido, el pedido sigue «Recibido»', () async {
      await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4);
      for (final estado in [EstadoJob.pending, EstadoJob.inFlight, EstadoJob.done]) {
        await db.delete(db.syncQueue).go();
        await trabajo('ped-1', estado: estado);
        expect((await leer('ped-1')).estado, EstadoDelPedido.recibido, reason: estado);
      }
    });

    test(
      'si la colportora vuelve a confirmar y el job nuevo está por subir, deja de verse rechazado',
      () async {
        await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4);
        await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC004');
        expect((await leer('ped-1')).estado, EstadoDelPedido.noSePudoConfirmar);
        await trabajo('ped-1', estado: EstadoJob.pending);
        final p = await leer('ped-1');
        expect(p.estado, EstadoDelPedido.recibido);
        expect(p.rechazoAlConfirmar, isNull);
        // Y si el segundo también lo rechazan, vale la causa del segundo.
        await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC001');
        expect(
          (await leer('ped-1')).rechazoAlConfirmar,
          CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
        );
      },
    );

    test('si el pull ya trajo el pedido en otro estado, manda el del servidor', () async {
      await sembrar(estado: 'DESPACHADO');
      await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC001');
      final p = await leer('ped-1');
      expect(p.estado, EstadoDelPedido.despachado);
      expect(p.rechazoAlConfirmar, isNull);
    });

    test('un update de otro pedido o de otra entidad, o un alta rechazada, no lo marcan', () async {
      await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4);
      await sembrar(id: 'ped-2', estado: 'RECIBIDO', cantidadRecibida: 4);
      await trabajo('ped-2', estado: EstadoJob.invalid, codigo: 'RC001');
      await trabajo('ped-1-l1', estado: EstadoJob.invalid, codigo: 'RC003', entidad: 'pedido_item');
      await trabajo('ped-1', estado: EstadoJob.invalid, codigo: '42501', op: 'insert');
      expect((await leer('ped-1')).estado, EstadoDelPedido.recibido);
      expect((await leer('ped-2')).estado, EstadoDelPedido.noSePudoConfirmar);
    });

    group('un rechazo viejo no vale si el servidor se movió después', () {
      // El payload del job lleva la `sync_version` que el teléfono tenía al confirmar.
      String conVersion(int v) => '{"id":"ped-1","estado":"RECIBIDO","sync_version":$v}';

      test(
        'RC001 «ya figura recibido»: el pull trajo el pedido RECIBIDO con una versión mayor, y se ve «Recibido»',
        () async {
          await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4, syncVersion: 8);
          await trabajo(
            'ped-1',
            estado: EstadoJob.invalid,
            codigo: 'RC001',
            payload: conVersion(7),
          );
          final p = await leer('ped-1');
          expect(p.estado, EstadoDelPedido.recibido);
          expect(p.rechazoAlConfirmar, isNull);
          // La cola sigue como estaba.
          expect((await db.select(db.syncQueue).getSingle()).state, EstadoJob.invalid);
        },
      );

      test('42501 «ya estaba confirmado»: lo mismo', () async {
        await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4, syncVersion: 12);
        await trabajo('ped-1', estado: EstadoJob.invalid, codigo: '42501', payload: conVersion(7));
        expect((await leer('ped-1')).estado, EstadoDelPedido.recibido);
      });

      test(
        'con la misma versión (el servidor no cambió nada), sigue «No se pudo confirmar»',
        () async {
          await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4, syncVersion: 7);
          await trabajo(
            'ped-1',
            estado: EstadoJob.invalid,
            codigo: 'RC004',
            payload: conVersion(7),
          );
          final p = await leer('ped-1');
          expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
          expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.horaNoValida);
        },
      );

      test(
        'un payload sin versión o ilegible se toma como rechazo vigente: ante la duda se avisa',
        () async {
          await sembrar(estado: 'RECIBIDO', cantidadRecibida: 4, syncVersion: 9);
          await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC004', payload: 'no es json');
          expect((await leer('ped-1')).estado, EstadoDelPedido.noSePudoConfirmar);
          await db.delete(db.syncQueue).go();
          await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC004', payload: '[1,2]');
          expect((await leer('ped-1')).estado, EstadoDelPedido.noSePudoConfirmar);
        },
      );
    });

    test(
      'un pedido «Por autorizar» con un update rechazado no pasa a «No se pudo confirmar»',
      () async {
        await sembrar(estado: 'PENDIENTE_AUTORIZACION');
        await trabajo('ped-1', estado: EstadoJob.invalid, codigo: 'RC001');
        expect((await leer('ped-1')).estado, EstadoDelPedido.porAutorizar);
      },
    );
  });
}
