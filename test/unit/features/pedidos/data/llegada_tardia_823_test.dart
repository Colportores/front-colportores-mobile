// Confirmar lo que llegó después de la primera recepción contra la base real (HU-STK-009, #823; backend-supabase
// 0217, «Llegó tarde»): qué sube (un update por línea con el TOTAL y la hora del teléfono, sin el pedido), qué
// se valida contra lo que hay en la base en ese momento, que la línea no se escribe (es un espejo del servidor)
// y cómo se lee lo que falta llegar y el rechazo con lo que está en la cola de sync.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/llegadas_tardias_en_la_cola.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/models/pedido_model.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/llegada_tardia_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_lo_que_llego_despues_use_case.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/logger_mudo.dart';

final _creado = DateTime.utc(2026, 11, 20, 12);
final _ahora = DateTime.utc(2026, 12, 2, 14, 40, 12);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late PedidoLocalDataSourceDrift local;
  late PedidoRepositoryImpl pedidos;
  late ConfirmarLoQueLlegoDespuesUseCase caso;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    local = PedidoLocalDataSourceDrift(db, encolador: encolador);
    pedidos = PedidoRepositoryImpl(local, logger: loggerMudo());
    caso = ConfirmarLoQueLlegoDespuesUseCase(
      LlegadaTardiaDelPedidoRepositoryImpl(local, logger: loggerMudo()),
      ahora: () => _ahora,
    );
  });
  tearDown(() => db.close());

  /// Un pedido recibido como baja del servidor: Hijos faltan 1 (llegó 1 de 2) y Vida faltan 2 (llegaron 18 de 20),
  /// con lo que llegó tarde ([tardeVida]) y lo que falta ([faltaVida]) de Vida a elección.
  Future<void> sembrar({
    String estado = 'RECIBIDO',
    String colportor = 'col-1',
    int? faltaHijos = 1,
    int? tardeVida,
    int? faltaVida = 2,
    int? recibidaVida = 18,
  }) async {
    await db
        .into(db.pedidosCasaEditora)
        .insert(
          PedidosCasaEditoraCompanion.insert(
            id: 'ped-1',
            colportorId: colportor,
            fechaPedido: _creado,
            estado: estado,
            montoTotal: const Value(1184000),
            numero: const Value(231),
            createdAt: _creado,
            updatedAt: _creado,
            syncVersion: const Value(9),
          ),
        );
    for (final (id, producto, cantidad, recibida, tarde, falta) in [
      ('l-1', 'p-salud', 4, 4, null, 0),
      ('l-2', 'p-hijos', 2, 1, null, faltaHijos),
      ('l-3', 'p-vida', 20, recibidaVida, tardeVida, faltaVida),
    ]) {
      await db
          .into(db.pedidoItems)
          .insert(
            PedidoItemsCompanion.insert(
              id: id,
              pedidoId: 'ped-1',
              productoId: producto,
              cantidad: cantidad,
              precioUnitario: const Value(100000),
              cantidadRecibida: Value(recibida),
              cantidadRecibidaTarde: Value(tarde),
              faltaLlegar: Value(falta),
              createdAt: _creado,
              updatedAt: _creado,
              syncVersion: const Value(3),
            ),
          );
    }
  }

  Future<Pedido> leer() async => (await pedidos.observar('col-1').first).single;

  Future<Either2> confirmar(Map<String, int> llego, {String col = 'col-1', Pedido? pedido}) async {
    final r = await caso(
      ConfirmarLlegadaTardiaParams(
        pedido: pedido ?? (await leer()).copyWithColportor(col),
        llegoPorLinea: llego,
      ),
    );
    return r.fold((f) => Either2(falla: f), (p) => Either2(pedido: p));
  }

  Future<void> encolarEnLaCola(
    String linea,
    int total, {
    String estado = EstadoJob.pending,
    String codigo = '',
    String id = 'q-1',
    int ms = 1,
  }) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: id,
          clientOpId: 'op-$id',
          entity: 'pedido_item',
          op: 'update',
          payload: '{"id":"$linea","cantidad_recibida_tarde":$total}',
          rowPk: Value(linea),
          createdAt: DateTime.utc(2026, 12, 2, 14, 0, ms),
          state: estado,
          code: Value(codigo),
        ),
      );

  group('qué sube', () {
    test(
      'la línea manda id, el total llegado tarde y la hora; nada de lo que decide el servidor',
      () {
        final json = PedidoModel.llegadaTardiaDeLineaAJson(
          'l-1',
          2,
          DateTime(2026, 12, 2, 11, 40, 12),
          Auditoria(createdAt: _creado, updatedAt: _ahora, createdBy: 'col-1', syncVersion: 3),
        );

        expect(json.keys.toSet(), {
          'id',
          'cantidad_recibida_tarde',
          'recibido_tarde_en',
          'created_at',
          'updated_at',
          'created_by',
          'deleted_at',
          'sync_version',
        });
        expect(json['cantidad_recibida_tarde'], 2);
        expect(json['recibido_tarde_en'], endsWith('Z'));
        expect(
          DateTime.parse(json['recibido_tarde_en']! as String),
          DateTime(2026, 12, 2, 11, 40, 12).toUtc(),
        );
        expect(json.containsKey('falta_llegar'), isFalse);
        expect(json.containsKey('cantidad_recibida'), isFalse);
        expect(json.containsKey('estado'), isFalse);
      },
    );
  });

  group('confirmar', () {
    test(
      'dado un pedido recibido al que le falta llegar, cuando confirma lo que llegó, encola un update por línea '
      'con el total y la hora del teléfono, sin el pedido ni escribir la línea',
      () async {
        await sembrar(tardeVida: 1, faltaVida: 1);
        final r = await confirmar({'l-2': 1, 'l-3': 1});

        expect(r.falla, isNull);
        expect(encolador.encolados.map((e) => (e.entidad, e.operacion)), [
          ('pedido_item', OperacionSync.update),
          ('pedido_item', OperacionSync.update),
        ]);
        expect(encolador.encolados.map((e) => e.payload['id']), ['l-2', 'l-3']);
        // El total: lo que ya había llegado tarde (1 de Vida) más lo de ahora.
        expect(encolador.encolados.map((e) => e.payload['cantidad_recibida_tarde']), [1, 2]);
        expect(
          encolador.encolados.map((e) => e.payload['recibido_tarde_en']),
          everyElement('2026-12-02T14:40:12.000Z'),
        );
        expect(encolador.encolados.map((e) => e.payload['sync_version']), everyElement(3));
        // La línea es un espejo del servidor: no se escribe.
        final filas = await db.select(db.pedidoItems).get();
        expect(
          {for (final f in filas) f.id: (f.cantidadRecibidaTarde, f.faltaLlegar)},
          {'l-1': (null, 0), 'l-2': (null, 1), 'l-3': (1, 1)},
        );
        expect((await db.select(db.pedidosCasaEditora).getSingle()).estado, 'RECIBIDO');
      },
    );

    test('una línea que no llegó (cero) no sube nada, y lo que llegó puede ser parcial', () async {
      await sembrar();

      final r = await confirmar({'l-2': 0, 'l-3': 1});

      expect(r.falla, isNull);
      expect(encolador.encolados.map((e) => e.payload['id']), ['l-3']);
      expect(encolador.encolados.single.payload['cantidad_recibida_tarde'], 1);
    });

    test('con todo en cero no se confirma ni se encola nada', () async {
      await sembrar();

      final r = await confirmar({'l-2': 0, 'l-3': 0});

      expect(r.falla, isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
    });

    test('no se confirma más de lo que faltaba ni una cantidad negativa', () async {
      await sembrar();

      expect((await confirmar({'l-2': 2, 'l-3': 1})).falla, isA<FailureRecepcionInvalida>());
      expect((await confirmar({'l-2': -1, 'l-3': 1})).falla, isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
    });

    test(
      'se valida contra la base de ahora: una línea que se cerró desde que se leyó no se manda',
      () async {
        await sembrar();
        final leido = await leer();
        // Baja del servidor: ya llegó lo que faltaba de Hijos.
        await (db.update(db.pedidoItems)..where((l) => l.id.equals('l-2'))).write(
          const PedidoItemsCompanion(cantidadRecibidaTarde: Value(1), faltaLlegar: Value(0)),
        );

        final r = await confirmar({'l-2': 1, 'l-3': 1}, pedido: leido);

        expect(r.falla, isA<FailureRecepcionInvalida>());
        expect(encolador.encolados, isEmpty);
      },
    );

    test('un pedido que no está recibido, ajeno o sin nada por llegar no se confirma', () async {
      await sembrar(estado: 'DESPACHADO');
      expect((await confirmar({'l-2': 1, 'l-3': 1})).falla, isA<FailureRecepcionInvalida>());
      await db.delete(db.pedidoItems).go();
      await db.delete(db.pedidosCasaEditora).go();

      await sembrar(faltaHijos: 0, faltaVida: 0);
      final sinFalta = await confirmar({'l-2': 1, 'l-3': 1});
      expect(sinFalta.falla, isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
    });

    test('un pedido de otra colportora no se confirma', () async {
      await sembrar();
      final ajeno = (await leer()).copyWithColportor('col-2');

      final r = await confirmar({'l-2': 1, 'l-3': 1}, col: 'col-2', pedido: ajeno);

      expect(r.falla, isA<FailureRecepcionInvalida>());
      expect(encolador.encolados, isEmpty);
    });

    test(
      'si el motor falla a mitad, no se pierde nada: se puede reintentar con lo mismo',
      () async {
        await sembrar();
        encolador
          ..fallarCon = StateError('motor apagado')
          ..fallarDespuesDe = 1;

        final r = await confirmar({'l-2': 1, 'l-3': 2});

        expect(r.falla, isA<FailureRecepcionNoGuardada>());
        expect(r.falla!.mensaje, isNot(contains('motor apagado')));
        encolador.fallarCon = null;
        encolador.encolados.clear();
        expect((await confirmar({'l-2': 1, 'l-3': 2})).falla, isNull);
        expect(encolador.encolados, hasLength(2));
      },
    );
  });

  group('lo que se lee con lo que hay en la cola', () {
    test('lo que falta llegar baja con lo confirmado que todavía no bajó del servidor', () async {
      await sembrar();
      await encolarEnLaCola('l-3', 1);

      final p = await leer();

      expect(p.lineas.map((l) => (l.id, l.cantidadRecibidaTarde, l.faltaLlegar)), [
        ('l-1', 0, 0),
        ('l-2', 0, 1),
        ('l-3', 1, 1),
      ]);
      expect(p.faltaLlegar, 2);
    });

    test('cuando el servidor ya lo trae, no se descuenta dos veces', () async {
      await sembrar(tardeVida: 1, faltaVida: 1);
      await encolarEnLaCola('l-3', 1, estado: EstadoJob.done);

      final p = await leer();

      expect(p.lineas.last.cantidadRecibidaTarde, 1);
      expect(p.lineas.last.faltaLlegar, 1);
    });

    test('lo rechazado no cuenta y deja el aviso; una confirmación nueva lo reemplaza', () async {
      await sembrar();
      await encolarEnLaCola('l-3', 2, estado: EstadoJob.invalid, codigo: 'RC005');

      final p = await leer();

      expect(p.lineas.last.faltaLlegar, 2);
      expect(p.rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.sinDecisionDeLaCoordinadora);
      await encolarEnLaCola('l-3', 2, id: 'q-2', ms: 5);
      expect((await leer()).rechazoDeLaLlegada, isNull);
    });

    test('el rechazo de lo que llegó tarde no se confunde con el de lo recibido (#812)', () async {
      await sembrar();
      await encolarEnLaCola('l-3', 2, estado: EstadoJob.invalid, codigo: 'RC003');

      final p = await leer();

      expect(p.estado, EstadoDelPedido.recibido);
      expect(p.rechazoAlConfirmar, isNull);
      expect(p.rechazoDeLaLlegada, CausaDelRechazoDeLaLlegada.masDeLoQueFaltaba);
    });

    test('una línea sin contar (sin recibida ni falta_llegar) no ofrece nada', () async {
      await sembrar(faltaHijos: null, faltaVida: null, recibidaVida: null);

      final p = await leer();

      // Hijos se contó acá (llegó 1 de 2) y sigue faltando 1; Vida no está contada: no tiene nada por llegar.
      expect([for (final l in p.lineasPorLlegar) (l.id, l.faltaLlegar)], [('l-2', 1)]);
      expect(p.lineas.last.faltaLlegar, 0);
    });

    group(
      'sin falta_llegar porque la primera recepción se contó acá y todavía no subió (#835)',
      () {
        test(
          'el teléfono la calcula como el servidor: despachado − recibido − llegado tarde',
          () async {
            await sembrar(faltaHijos: null, faltaVida: null);

            final p = await leer();

            expect(p.faltaLlegar, 3);
            expect(
              [for (final l in p.lineasPorLlegar) (l.id, l.faltaLlegar)],
              [('l-2', 1), ('l-3', 2)],
            );
            expect(p.sePuedeConfirmarLoQueLlego, isTrue);
          },
        );

        test('lo que llegó tarde y ya bajó se descuenta, y no pasa de cero', () async {
          await sembrar(faltaHijos: null, tardeVida: 1, faltaVida: null);
          expect((await leer()).lineas.last.faltaLlegar, 1);

          await (db.update(db.pedidoItems)..where((l) => l.id.equals('l-3'))).write(
            const PedidoItemsCompanion(cantidadRecibidaTarde: Value(5)),
          );
          expect((await leer()).lineas.last.faltaLlegar, 0);
        });

        test('lo autorizado manda sobre lo pedido: se descuenta de lo que se despachó', () async {
          await sembrar(faltaHijos: null, faltaVida: null);
          await (db.update(db.pedidoItems)..where((l) => l.id.equals('l-3'))).write(
            const PedidoItemsCompanion(cantidadAutorizada: Value(19)),
          );

          expect((await leer()).lineas.last.faltaLlegar, 1);
        });

        test(
          'lo que se confirma acá y todavía no subió baja lo que falta, sin esperar al servidor',
          () async {
            await sembrar(faltaHijos: null, faltaVida: null);
            // La confirmación de lo que llegó: queda en la cola, no en la línea.
            await encolarEnLaCola('l-3', 1);

            final p = await leer();

            expect(p.lineas.last.cantidadRecibidaTarde, 1);
            expect(p.lineas.last.faltaLlegar, 1);
            expect(p.faltaLlegar, 2, reason: 'queda 1 de Hijos y 1 de Vida');
          },
        );

        test('si el servidor ya devolvió falta_llegar, manda el servidor', () async {
          await sembrar(faltaHijos: 0, faltaVida: 1);

          expect((await leer()).faltaLlegar, 1);
        });
      },
    );

    test('un payload ilegible o sin total se ignora', () async {
      await sembrar();
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-x',
              clientOpId: 'op-x',
              entity: 'pedido_item',
              op: 'update',
              payload: '{"id":"l-3","cantidad_recibida_tarde":"no"}',
              rowPk: const Value('l-3'),
              createdAt: _ahora,
              state: EstadoJob.pending,
            ),
          );

      expect((await leer()).faltaLlegar, 3);
    });
  });

  group('LlegadasTardiasEnLaCola', () {
    LlegadaTardiaEnLaCola job(String estado, int total, {String codigo = ''}) =>
        LlegadaTardiaEnLaCola(lineaId: 'l', estado: estado, codigo: codigo, total: total);

    test('el total vigente es el mayor entre el servidor y lo que subió o está por subir', () {
      expect(LlegadasTardiasEnLaCola.totalVigente(1, [job(EstadoJob.pending, 3)]), 3);
      expect(LlegadasTardiasEnLaCola.totalVigente(4, [job(EstadoJob.done, 3)]), 4);
      expect(LlegadasTardiasEnLaCola.totalVigente(1, [job(EstadoJob.invalid, 9)]), 1);
    });

    test('lo que el servidor todavía no sumó es lo que está por subir menos lo que ya tiene', () {
      const s = LlegadasTardiasEnLaCola.sinSumarEnElServidor;
      expect(s(0, [job(EstadoJob.pending, 2)]), 2);
      expect(s(1, [job(EstadoJob.pending, 2)]), 1);
      expect(s(0, [job(EstadoJob.done, 1), job(EstadoJob.pending, 3)]), 2);
      expect(s(0, [job(EstadoJob.inFlight, 3)]), 3);
      expect(s(0, [job(EstadoJob.done, 3)]), 0);
      expect(s(3, [job(EstadoJob.pending, 2)]), 0);
      expect(s(0, [job(EstadoJob.invalid, 3)]), 0);
    });

    test(
      'el rechazo vigente es el último job si lo rechazó el servidor y pedía más de lo que tiene',
      () {
        const r = LlegadasTardiasEnLaCola.rechazoVigente;
        expect(r(0, [job(EstadoJob.invalid, 2, codigo: 'RC005')])?.codigo, 'RC005');
        expect(r(2, [job(EstadoJob.invalid, 2, codigo: 'RC005')]), isNull);
        expect(r(0, [job(EstadoJob.invalid, 2), job(EstadoJob.pending, 2)]), isNull);
        expect(r(0, const []), isNull);
      },
    );
  });
}

/// El resultado de confirmar, para no repetir `fold`.
final class Either2 {
  const Either2({this.falla, this.pedido});

  final Failure? falla;
  final Pedido? pedido;
}

extension on Pedido {
  /// El mismo pedido a nombre de otra colportora (para probar que uno ajeno no se confirma).
  Pedido copyWithColportor(String colportorId) => Pedido(
    id: id,
    colportorId: colportorId,
    estado: estado,
    lineas: lineas,
    fecha: fecha,
    montoCentavos: montoCentavos,
    auditoria: auditoria,
    numero: numero,
  );
}
