// QA de #805 (HU-STK-009, seguimiento de #796): la fecha real de despacho y de recepción y la confirmación
// rechazada, de punta a punta con el motor de sync real y la base real (el servidor falso es el de #796).
// Lo que se prueba es lo que el implementador cubrió contra la base escrita a mano, pero ahora con las filas
// como las manda el servidor (formato `+00:00`), la subida real de `recibido_en` y el rechazo que pone el motor.
import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:colportores_mobile/features/pedidos/presentation/textos_pedidos.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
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
  String? despachadoEn = '2026-11-25T10:00:00+00:00',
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
  'despachado_en': despachadoEn,
  'recibido_en': recibidoEn,
  'monto_faltante': null,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': updatedAt,
  'created_by': 'col-1',
  'deleted_at': null,
  'sync_version': version,
};

Map<String, Object?> _linea(String id, String producto, int cantidad, {int? recibida}) => {
  'id': id,
  'pedido_id': 'ped-1',
  'producto_id': producto,
  'cantidad': cantidad,
  'precio_unitario': 100000,
  'cantidad_recibida': recibida,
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

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late _Servidor servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;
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
    final local = PedidoLocalDataSourceDrift(db, encolador: EncoladorSyncMotor(motor));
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

  Future<void> confirmarLoQueLlego({Map<String, int>? cuenta}) async {
    final r = await confirmar(
      ConfirmarRecepcionParams(
        pedido: await pedido(),
        recibidoPorLinea: cuenta ?? const {'l-1': 4, 'l-2': 1, 'l-3': 20},
      ),
    );
    expect(r.isRight(), isTrue, reason: '$r');
  }

  group('la fecha real que baja del servidor', () {
    test(
      'despachado_en baja con el formato de Postgres y dice «Despachado el 25/11 · 26 productos»',
      () async {
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.despachadoEn, DateTime.utc(2026, 11, 25, 10));
        expect(p.recibidoEn, isNull);
        // La hora del servidor está en UTC: el día que se dice es el del teléfono, no el del servidor.
        final dia = p.despachadoEn!.toLocal();
        String dos(int n) => n.toString().padLeft(2, '0');
        expect(
          TextosPedidos.subtituloDetalle(p, DateTime(2026, 11, 28, 10)),
          'Despachado el ${dos(dia.day)}/${dos(dia.month)} · 26 productos',
        );
      },
    );

    test('un despachado_en con fracción de segundo y desfase («-03:00») también baja', () async {
      servidor.seed('pedido_casa_editora', [
        _pedido(despachadoEn: '2026-11-25T23:30:00.123456-03:00', version: 8),
      ]);
      expect((await motor.syncNow()).ok, isTrue);
      expect((await pedido()).despachadoEn!.toUtc(), DateTime.utc(2026, 11, 26, 2, 30, 0, 123));
    });

    test(
      'un pedido recibido que bajó sin recibido_en dice la hora de la última actualización',
      () async {
        servidor
          ..seed('pedido_casa_editora', [
            _pedido(estado: 'RECIBIDO', version: 9, updatedAt: '2026-11-27T13:05:00+00:00'),
          ])
          ..seed('pedido_item', [_linea('l-1', 'p-salud', 4, recibida: 4)]);
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.recibidoEn, isNull);
        expect(p.estado, EstadoDelPedido.recibido);
        final ult = p.auditoria.updatedAt.toLocal();
        String dos(int n) => n.toString().padLeft(2, '0');
        expect(
          TextosPedidos.subtituloDetalle(p, DateTime(2026, 11, 28, 10)),
          'Recibido el ${dos(ult.day)}/${dos(ult.month)} ${dos(ult.hour)}:${dos(ult.minute)}',
        );
      },
    );
  });

  group('la hora de «Recibido»: la del teléfono, suba cuando suba', () {
    test(
      'confirma sin señal el 28/11 17:40; sube dos días después; sigue diciendo 28/11 y la hora de la confirmación',
      () async {
        await motor.syncNow();
        servidor.offline();
        await confirmarLoQueLlego();
        expect((await pedido()).recibidoEn, _ahora);
        // Lo que sube es la misma hora que se muestra.
        final delPedido = jsonDecode((await cola()).last.payload) as Map<String, Object?>;
        expect(DateTime.parse(delPedido['recibido_en']! as String), _ahora);

        // Vuelve la señal dos días después.
        reloj = _ahora.add(const Duration(days: 2));
        servidor.online();
        expect((await motor.syncNow()).ok, isTrue);
        expect(
          DateTime.parse(servidor.rowsOf('pedido_casa_editora').single['recibido_en']! as String),
          _ahora,
        );

        // El servidor devuelve el pedido con SU updated_at (la hora de la subida), pero con recibido_en tal cual.
        servidor.seed('pedido_casa_editora', [
          _pedido(
            estado: 'RECIBIDO',
            version: 9,
            recibidoEn: '2026-11-28T17:40:12+00:00',
            updatedAt: '2026-11-30T09:00:00+00:00',
          ),
        ]);
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.recibido);
        expect(p.recibidoEn, _ahora);
        final f = _ahora.toLocal();
        String dos(int n) => n.toString().padLeft(2, '0');
        expect(
          TextosPedidos.subtituloDetalle(p, DateTime(2026, 11, 30, 10)),
          'Recibido el ${dos(f.day)}/${dos(f.month)} ${dos(f.hour)}:${dos(f.minute)}',
        );
      },
    );

    test('la subida no toca despachado_en: el servidor lo sigue teniendo', () async {
      await motor.syncNow();
      await confirmarLoQueLlego();
      final payload = jsonDecode((await cola()).last.payload) as Map<String, Object?>;
      expect(payload.keys, isNot(contains('despachado_en')));
      expect((await motor.syncNow()).ok, isTrue);
      expect(
        servidor.rowsOf('pedido_casa_editora').single['despachado_en'],
        '2026-11-25T10:00:00+00:00',
      );
      expect((await pedido()).despachadoEn, DateTime.utc(2026, 11, 25, 10));
    });
  });

  group('la confirmación que el servidor rechaza, con el motor real', () {
    Future<void> confirmarYRechazar(String codigo) async {
      await motor.syncNow();
      servidor.offline();
      await confirmarLoQueLlego();
      final delPedido = (await cola()).last;
      servidor
        ..online()
        ..rejectJob(delPedido.clientOpId, codigo, 'rechazado');
      expect((await motor.syncNow()).ok, isTrue);
    }

    for (final (codigo, causa) in [
      ('RC001', CausaDelRechazoAlConfirmar.yaNoEstaDespachado),
      ('RC002', CausaDelRechazoAlConfirmar.faltoContar),
      ('RC003', CausaDelRechazoAlConfirmar.masDeLoDespachado),
      ('RC004', CausaDelRechazoAlConfirmar.horaNoValida),
      ('42501', CausaDelRechazoAlConfirmar.noPermitido),
      ('XX999', CausaDelRechazoAlConfirmar.otra),
    ]) {
      test(
        '$codigo: el pedido pasa a «No se pudo confirmar», sin perder lo contado ni la cola',
        () async {
          await confirmarYRechazar(codigo);
          final p = await pedido();
          expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
          expect(p.rechazoAlConfirmar, causa);
          // Lo contado sigue ahí y el job rechazado también (nunca se descarta).
          expect(p.lineas.map((l) => l.cantidadRecibida), [4, 1, 20]);
          expect(await db.select(db.pedidoItems).get(), hasLength(3));
          final trabajos = await cola();
          expect(trabajos.last.state, EstadoJob.invalid);
          expect(trabajos.last.code, codigo);
          // Y el texto de cada causa dice qué hacer.
          expect(
            TextosPedidos.noSePudoConfirmar(p.rechazoAlConfirmar).toLowerCase(),
            contains('avisale a tu coordinador'),
          );
        },
      );
    }

    test(
      'el rechazo llega a quien está mirando la lista (el stream se entera sin otro cambio de pedido)',
      () async {
        await motor.syncNow();
        servidor.offline();
        await confirmarLoQueLlego();
        final delPedido = (await cola()).last;
        final estados = <EstadoDelPedido>[];
        final sub = pedidos.observar('col-1').listen((l) => estados.add(l.single.estado));
        await pumpEventQueue();
        expect(estados.last, EstadoDelPedido.recibido);
        servidor
          ..online()
          ..rejectJob(delPedido.clientOpId, 'RC004', 'hora');
        await motor.syncNow();
        await pumpEventQueue();
        expect(estados.last, EstadoDelPedido.noSePudoConfirmar);
        await sub.cancel();
      },
    );

    test(
      'el stock no suma lo que el servidor no aceptó, y Mi stock no cambia al leer el rechazo',
      () async {
        await motor.syncNow();
        servidor.offline();
        await confirmarLoQueLlego();
        expect(
          {
            for (final f in await stock.observarDe('col-1').first)
              f.productoId: f.cantidadDisponible,
          },
          {'p-hijos': 1, 'p-salud': 4, 'p-vida': 20},
        );
        final delPedido = (await cola()).last;
        servidor
          ..online()
          ..rejectJob(delPedido.clientOpId, 'RC003', '');
        await motor.syncNow();
        expect(await stock.observarDe('col-1').first, isEmpty);
      },
    );

    test(
      'con el servidor sin cambios, el rechazo sigue visible tras otro sync y, si no es de los que ella corrige '
      '(#812), no hay cómo reconfirmar',
      () async {
        await confirmarYRechazar('RC001');
        // El servidor rechazó y su fila quedó como estaba: no hay nada nuevo que bajar.
        expect((await motor.syncNow()).ok, isTrue);
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.estado.sePuedeConfirmarLoRecibido, isFalse);
        // Reconfirmar desde el caso de uso tampoco deja: la colportora queda sin salida propia.
        final r = await confirmar(
          ConfirmarRecepcionParams(
            pedido: p,
            recibidoPorLinea: const {'l-1': 4, 'l-2': 1, 'l-3': 20},
          ),
        );
        expect(r.isLeft(), isTrue);
      },
    );

    test(
      'con el reloj del teléfono en hora local (como en producción), lo que se muestra y lo que sube es el mismo instante',
      () async {
        await motor.syncNow();
        reloj = DateTime(2026, 11, 28, 14, 40, 5);
        await confirmarLoQueLlego();
        final p = await pedido();
        expect(p.recibidoEn!.isAtSameMomentAs(reloj), isTrue);
        final delPedido = jsonDecode((await cola()).last.payload) as Map<String, Object?>;
        expect(DateTime.parse(delPedido['recibido_en']! as String).isAtSameMomentAs(reloj), isTrue);
        expect(delPedido['recibido_en'], endsWith('Z'));
        expect(TextosPedidos.subtituloDetalle(p, DateTime(2026, 11, 28, 20)), 'Recibido hoy 14:40');
      },
    );

    test(
      'rechazo, el servidor lo vuelve a despachar, se reconfirma y lo rechaza con OTRO código: se ve el último',
      () async {
        await confirmarYRechazar('RC004');
        servidor.seed('pedido_casa_editora', [
          _pedido(version: 12, updatedAt: '2026-11-29T09:00:00+00:00'),
        ]);
        await motor.syncNow();
        expect((await pedido()).estado, EstadoDelPedido.despachado);

        reloj = _ahora.add(const Duration(days: 1));
        await confirmarLoQueLlego();
        expect(
          (await pedido()).estado,
          EstadoDelPedido.recibido,
          reason: 'la nueva confirmación por subir no muestra el rechazo viejo',
        );
        final nueva = (await cola()).last;
        servidor.rejectJob(nueva.clientOpId, 'RC003', '');
        await motor.syncNow();
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.masDeLoDespachado);
      },
    );

    for (final codigo in ['RC001', '42501']) {
      test(
        '$codigo porque el servidor ya lo tiene recibido (otra confirmación): el pull lo trae RECIBIDO y se ve «Recibido» con SU hora, no el rechazo',
        () async {
          await confirmarYRechazar(codigo);
          expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
          servidor.seed('pedido_casa_editora', [
            _pedido(
              estado: 'RECIBIDO',
              version: 9,
              recibidoEn: '2026-11-28T16:00:00+00:00',
              updatedAt: '2026-11-28T16:00:05+00:00',
            ),
          ]);
          expect((await motor.syncNow()).ok, isTrue);
          final p = await pedido();
          expect(p.estado, EstadoDelPedido.recibido);
          expect(p.recibidoEn, DateTime.utc(2026, 11, 28, 16));
          // La cola no se toca: el job rechazado sigue ahí.
          expect((await cola()).last.state, EstadoJob.invalid);
        },
      );
    }

    test(
      'después del rechazo llega el pedido del servidor en DESPACHADO: ¿manda el servidor y se puede volver a confirmar?',
      () async {
        await confirmarYRechazar('RC004');
        // El servidor sigue con el pedido despachado, con una versión más nueva (corrigió algo de su lado).
        servidor.seed('pedido_casa_editora', [
          _pedido(version: 12, updatedAt: '2026-11-29T09:00:00+00:00'),
        ]);
        await motor.syncNow();
        final p = await pedido();
        expect(
          p.estado,
          isNot(EstadoDelPedido.recibido),
          reason: 'si el servidor dice DESPACHADO y el teléfono sigue «recibido», quedó trabado',
        );
      },
    );
  });
}
