// «Volver a confirmar» (HU-STK-009, #812, seguimiento de #805) con el motor de sync real, la base real y un
// servidor que aplica las reglas de verdad de 0216 (ver `_Servidor`): el servidor rechaza la confirmación de lo
// recibido por algo que la colportora corrige, ella confirma de nuevo y la segunda confirmación entra. La
// rechazada no se descarta: sigue en la cola, `INVALID`.
// - `RC004` (la hora del teléfono): lo rechaza el pedido y las líneas ya quedaron aceptadas; al volver solo
//   sube la hora, porque el servidor no deja cambiar una línea ya confirmada (`42501`).
// - `RC003` (contó de más): lo rechaza la línea y el pedido vuelve `RC002`; al volver solo se cuentan las
//   líneas rechazadas.
// Con el resto de los códigos no hay vuelta.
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
import 'package:colportores_mobile/features/sincronizacion/data/repositories/confirmaciones_superadas_repository_impl.dart';
import 'package:colportores_mobile/features/sincronizacion/data/services/servicio_sincronizacion_motor.dart';
import 'package:colportores_mobile/features/sincronizacion/domain/repositories/uniones_deshechas_repository.dart';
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

/// El servidor falso de #796 con las reglas de verdad de backend-supabase 0216, que el `FakeSyncTransport` no
/// trae solo (por eso los tests viejos no veían estos rechazos):
/// - una línea: `RC003` si pasa de lo despachado; `42501` si ya estaba confirmada con otra cantidad (con la misma
///   es idempotente);
/// - el pedido a `RECIBIDO`: `RC004` si la hora es futura o anterior al despacho; `RC002` si alguna línea
///   quedó sin contar (por ejemplo, porque la línea falló).
/// El `update` aceptado se funde sobre la fila que el servidor tenía.
final class _Servidor extends FakeSyncTransport {
  @override
  Future<PushResult> push(PushBatch batch) async {
    final cuentas = {
      for (final f in rowsOf('pedido_item')) f['id']! as String: f['cantidad_recibida'] as int?,
    };
    final despachadas = {
      for (final f in rowsOf('pedido_item'))
        f['id']! as String: (f['cantidad_autorizada'] ?? f['cantidad'])! as int,
    };
    for (final j in batch.jobs) {
      if (j.op != Op.update) continue;
      if (j.entity == 'pedido_item') {
        final id = j.payload['id']! as String;
        final nueva = j.payload['cantidad_recibida'] as int?;
        if (nueva == cuentas[id]) continue;
        if (cuentas[id] != null) {
          rejectJob(j.clientOpId, '42501', 'ya está confirmado y después no se cambia');
        } else if (nueva != null && nueva > despachadas[id]!) {
          rejectJob(j.clientOpId, 'RC003', 'más de lo que te mandaron');
        } else {
          cuentas[id] = nueva;
        }
      } else if (j.entity == 'pedido_casa_editora' && j.payload['estado'] == 'RECIBIDO') {
        final hora = DateTime.parse(j.payload['recibido_en']! as String);
        final despacho = DateTime.parse(
          rowsOf('pedido_casa_editora').single['despachado_en']! as String,
        );
        if (hora.isAfter(DateTime.now().add(const Duration(minutes: 5))) ||
            hora.isBefore(despacho)) {
          rejectJob(j.clientOpId, 'RC004', 'la hora no es válida');
        } else if (cuentas.values.any((c) => c == null)) {
          rejectJob(j.clientOpId, 'RC002', 'falta contar algún producto');
        }
      }
    }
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

  /// El teléfono confirma sin señal (con el reloj en [hora]), vuelve la señal y el servidor decide.
  Future<void> confirmarYSubir(Map<String, int> cuenta, {DateTime? hora}) async {
    await motor.syncNow();
    servidor.offline();
    if (hora != null) reloj = hora;
    final r = await confirmarCon(cuenta);
    expect(r.isRight(), isTrue, reason: '$r');
    servidor.online();
    expect((await motor.syncNow()).ok, isTrue);
  }

  /// Como [confirmarYSubir], pero el rechazo del pedido lo dicta el test con [codigo] (códigos que el
  /// servidor falso no deriva de las reglas: `RC001`, `42501`…).
  Future<void> confirmarYRechazarElPedido(String codigo) async {
    await motor.syncNow();
    servidor.offline();
    final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
    expect(r.isRight(), isTrue, reason: '$r');
    servidor
      ..online()
      ..rejectJob((await colaDelPedido()).last.clientOpId, codigo, 'rechazado');
    expect((await motor.syncNow()).ok, isTrue);
    expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
  }

  /// La hora del teléfono está en el futuro: el servidor la rechaza con `RC004`.
  final horaMala = DateTime.utc(2030, 1, 1, 12);

  Map<Object?, int?> cuentasDelServidor() => {
    for (final f in servidor.rowsOf('pedido_item')) f['id']: f['cantidad_recibida'] as int?,
  };

  group('RC004: la hora del teléfono estaba mal', () {
    test(
      'las líneas ya subieron: al volver a confirmar solo sube la hora, el servidor la acepta y la '
      'rechazada sigue en la cola',
      () async {
        await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
        var p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.horaNoValida);
        expect(p.sePuedeVolverAConfirmar, isTrue);
        // El servidor aceptó las líneas: ya no se cambian.
        expect(cuentasDelServidor(), {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(p.lineas.every((l) => l.cantidadFirme), isTrue);
        final lineasEnCola = (await cola()).where((j) => j.entity == 'pedido_item').length;

        // La colportora corrige la hora y vuelve a confirmar.
        reloj = _ahora.add(const Duration(hours: 3));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(r.isRight(), isTrue, reason: '$r');
        p = await pedido();
        expect(p.estado, EstadoDelPedido.recibido);
        expect(p.recibidoEn, reloj);

        // Solo se encoló el pedido: las líneas firmes no se vuelven a mandar.
        expect(
          (await cola()).where((j) => j.entity == 'pedido_item').length,
          lineasEnCola,
          reason: 'sin líneas nuevas',
        );
        final delPedido = await colaDelPedido();
        expect(delPedido.where((j) => j.op == 'update'), hasLength(2));
        expect(delPedido.first.state, EstadoJob.invalid);
        expect(delPedido.first.code, 'RC004');
        final payload = jsonDecode(delPedido.last.payload) as Map<String, Object?>;
        expect(DateTime.parse(payload['recibido_en']! as String), reloj);

        // La segunda confirmación entra y ninguna línea quedó rechazada.
        expect((await motor.syncNow()).ok, isTrue);
        final fila = servidor.rowsOf('pedido_casa_editora').single;
        expect(fila['estado'], 'RECIBIDO');
        expect(DateTime.parse(fila['recibido_en']! as String), reloj);
        expect(cuentasDelServidor(), {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(
          (await cola()).where((j) => j.entity == 'pedido_item' && j.state == EstadoJob.invalid),
          isEmpty,
        );
        expect((await pedido()).estado, EstadoDelPedido.recibido);
      },
    );

    test(
      'cambiar una cantidad al volver a confirmar no se deja: el servidor la rechazaría (42501) y el '
      'teléfono y el servidor quedarían con números distintos',
      () async {
        await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
        final antes = (await cola()).length;
        reloj = _ahora.add(const Duration(hours: 3));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 15});
        expect(r.isLeft(), isTrue);
        expect((await cola()).length, antes);
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.lineas.map((l) => l.cantidadRecibida), [4, 1, 20]);
      },
    );

    test('sin señal: vuelve a confirmar y sube cuando vuelve la señal', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
      servidor.offline();
      reloj = _ahora.add(const Duration(hours: 3));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
      expect((await pedido()).estado, EstadoDelPedido.recibido);
      servidor.online();
      expect((await motor.syncNow()).ok, isTrue);
      expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
    });

    test('mientras la segunda confirmación está por subir, el stock suma lo contado', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
      expect(await stock.observarDe('col-1').first, isEmpty);
      servidor.offline();
      reloj = _ahora.add(const Duration(hours: 3));
      await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
      expect(
        {for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible},
        {'p-hijos': 1, 'p-salud': 4, 'p-vida': 20},
      );
    });

    test('si la hora sigue mal, se rechaza otra vez: se ve la última y las dos quedan', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
      reloj = horaMala.add(const Duration(minutes: 5));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      var p = await pedido();
      expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
      expect(p.sePuedeVolverAConfirmar, isTrue);
      expect(
        [
          for (final j in await colaDelPedido())
            if (j.op == 'update') j.code,
        ],
        ['RC004', 'RC004'],
      );
      // Y una tercera vez, ya con la hora bien, entra.
      reloj = _ahora.add(const Duration(hours: 1));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
      p = await pedido();
      expect(p.estado, EstadoDelPedido.recibido);
    });
  });

  group('RC003: contó de más', () {
    /// El coordinador redujo «Vida» a 15 y el teléfono todavía no lo sabía: confirma 20, el servidor rechaza la
    /// línea con `RC003` y el pedido con `RC002`; después el pull trae lo autorizado.
    Future<void> contarDeMas() async {
      await motor.syncNow();
      servidor
        ..offline()
        ..seed('pedido_item', [
          {..._linea('l-3', 'p-vida', 20), 'cantidad_autorizada': 15, 'sync_version': 4},
        ]);
      final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
      expect(r.isRight(), isTrue, reason: '$r');
      servidor.online();
      expect((await motor.syncNow()).ok, isTrue);
    }

    test(
      'el servidor rechaza la LÍNEA con RC003 y el pedido con RC002: el teléfono lo lee como «contó de más»',
      () async {
        await contarDeMas();
        final trabajos = await cola();
        expect(
          [
            for (final j in trabajos)
              if (j.state == EstadoJob.invalid) (j.entity, j.code),
          ],
          [('pedido_item', 'RC003'), ('pedido_casa_editora', 'RC002')],
        );
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect(p.rechazoAlConfirmar, CausaDelRechazoAlConfirmar.masDeLoDespachado);
        expect(p.sePuedeVolverAConfirmar, isTrue);
        // Las dos líneas que el servidor aceptó quedan firmes; la rechazada, abierta.
        expect(
          {for (final l in p.lineas) l.id: l.cantidadFirme},
          {'l-1': true, 'l-2': true, 'l-3': false},
        );
      },
    );

    test(
      'vuelve a confirmar solo la línea rechazada: sube esa y el pedido, y el servidor queda con todo',
      () async {
        await contarDeMas();
        final lineasAntes = (await cola()).where((j) => j.entity == 'pedido_item').length;
        reloj = _ahora.add(const Duration(minutes: 30));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 15});
        expect(r.isRight(), isTrue, reason: '$r');
        expect(
          (await cola()).where((j) => j.entity == 'pedido_item').length,
          lineasAntes + 1,
          reason: 'solo la línea rechazada',
        );
        expect((await pedido()).estado, EstadoDelPedido.recibido);

        expect((await motor.syncNow()).ok, isTrue);
        expect(cuentasDelServidor(), {'l-1': 4, 'l-2': 1, 'l-3': 15});
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
        expect((await pedido()).estado, EstadoDelPedido.recibido);
      },
    );

    test('cambiar una línea que el servidor ya aceptó no se deja', () async {
      await contarDeMas();
      final antes = (await cola()).length;
      reloj = _ahora.add(const Duration(minutes: 30));
      expect(
        (await confirmarCon(const {'l-1': 3, 'l-2': 1, 'l-3': 15})).isLeft(),
        isTrue,
        reason: 'l-1 ya está confirmada con 4',
      );
      expect((await cola()).length, antes);
      expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
    });

    test('la línea vuelve a pasarse: se rechaza otra vez y se puede corregir de nuevo', () async {
      await contarDeMas();
      // El pull trajo lo autorizado (15); la colportora se vuelve a pasar a mano… el tope local lo impide:
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 16})).isLeft(), isTrue);
      reloj = _ahora.add(const Duration(minutes: 30));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 14})).isRight(), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      expect(cuentasDelServidor()['l-3'], 14);
    });
  });

  group('«Reintentar» en Sincronización (decisión del 01/12, P1 del QA de #813)', () {
    ServicioSincronizacionMotor servicio() => ServicioSincronizacionMotor(
      motor,
      const SinUnionesDeshechas(),
      ConfirmacionesSuperadasRepositoryImpl(db),
    );

    test(
      'la confirmación rechazada que ya reemplazó una nueva sigue a la vista, pero «Reintentar» no la reenvía',
      () async {
        await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
        reloj = _ahora.add(const Duration(hours: 3));
        servidor.offline();
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        final jobs = await colaDelPedido();
        final vieja = jobs.first;
        final nueva = jobs.last;
        expect(vieja.state, EstadoJob.invalid);

        // Sigue en la lista de «no se pudieron enviar».
        expect((await servicio().operacionesFallidas()).map((o) => o.id), contains(vieja.id));
        // Ni uno ni todos la vuelven a la cola.
        expect(await servicio().reintentarFallidas(id: vieja.id), 0);
        expect(await servicio().reintentarFallidas(), 0);
        expect((await colaDelPedido()).first.state, EstadoJob.invalid);

        servidor.online();
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
        final despues = await colaDelPedido();
        expect(despues.singleWhere((j) => j.id == nueva.id).state, EstadoJob.done);
        expect(despues.first.state, EstadoJob.invalid, reason: 'la vieja nunca salió de nuevo');
        expect((await servicio().operacionesFallidas()).map((o) => o.id), contains(vieja.id));
      },
    );

    test('si la nueva también se rechaza, esa sí se reintenta y la vieja no', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
      reloj = horaMala.add(const Duration(minutes: 5));
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
      expect((await motor.syncNow()).ok, isTrue);
      final jobs = await colaDelPedido();
      expect(jobs.map((j) => j.state), [EstadoJob.invalid, EstadoJob.invalid]);

      expect(await servicio().reintentarFallidas(id: jobs.first.id), 0);
      expect(await servicio().reintentarFallidas(id: jobs.last.id), 1);
    });

    test('una confirmación rechazada que nadie reemplazó se sigue pudiendo reintentar', () async {
      await confirmarYRechazarElPedido('XX999');
      expect(await servicio().reintentarFallidas(), 1);
    });
  });

  group('el resto de los códigos no tiene vuelta', () {
    for (final codigo in ['RC001', 'RC002', '42501', 'XX999']) {
      test('$codigo: no se puede volver a confirmar y la cola no cambia', () async {
        await confirmarYRechazarElPedido(codigo);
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
    test('doble toque: la segunda llamada no encola otra vez', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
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
      'rechazo y se puede reintentar',
      () async {
        await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
        final antes = (await cola()).length;
        encolador.fallarAlPedido = true;
        reloj = _ahora.add(const Duration(hours: 1));
        final r = await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20});
        expect(r.isLeft(), isTrue);
        final p = await pedido();
        expect(p.estado, EstadoDelPedido.noSePudoConfirmar);
        expect((await cola()).length, antes);

        encolador.fallarAlPedido = false;
        expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 20})).isRight(), isTrue);
        expect((await motor.syncNow()).ok, isTrue);
        expect(servidor.rowsOf('pedido_casa_editora').single['estado'], 'RECIBIDO');
      },
    );

    test('no pasa de lo despachado ni queda todo en cero', () async {
      await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
      expect((await confirmarCon(const {'l-1': 4, 'l-2': 1, 'l-3': 21})).isLeft(), isTrue);
      expect((await confirmarCon(const {'l-1': 0, 'l-2': 0, 'l-3': 0})).isLeft(), isTrue);
      expect((await pedido()).estado, EstadoDelPedido.noSePudoConfirmar);
    });

    test(
      'si el servidor ya movió el pedido (lo vuelve a despachar), manda el servidor y se confirma como la primera vez',
      () async {
        await confirmarYSubir(const {'l-1': 4, 'l-2': 1, 'l-3': 20}, hora: horaMala);
        servidor.seed('pedido_casa_editora', [
          _pedido(version: 12, updatedAt: '2026-11-29T09:00:00+00:00'),
        ]);
        await motor.syncNow();
        expect((await pedido()).estado, EstadoDelPedido.despachado);
      },
    );
  });
}
