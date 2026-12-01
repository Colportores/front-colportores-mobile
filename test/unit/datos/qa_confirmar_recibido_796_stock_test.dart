// QA de «Confirmar lo recibido» (HU-STK-009, #796): el stock del teléfono durante la subida. Con el motor real y
// un servidor que, como el de verdad (backend-supabase 0216), suma lo recibido al stock al aplicar el pedido en
// `RECIBIDO`, se mira qué ve la colportora en cada momento de la sincronización: ni de menos (el stock que ya
// confirmó no puede «bajar» mientras baja el del servidor) ni de más (nunca se cuenta dos veces).
import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/encolador_sync_motor.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/recepcion_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../helpers/logger_mudo.dart';

/// `--dart-define=QA_HALLAZGOS=true` corre los tests de los hallazgos (los que llevan `skip`).
const _verHallazgos = bool.fromEnvironment('QA_HALLAZGOS');

final _ahora = DateTime.utc(2026, 11, 28, 17, 40, 12);

Map<String, Object?> _pedido({String estado = 'DESPACHADO', int version = 7}) => {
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
  'recibido_en': null,
  'monto_faltante': null,
  'created_at': '2026-11-20T12:00:00+00:00',
  'updated_at': '2026-11-25T10:00:00+00:00',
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

Map<String, Object?> _stock(String producto, int cantidad, {int version = 1}) => {
  'id': 'st-$producto',
  'usuario_id': 'col-1',
  'producto_id': producto,
  'cantidad_disponible': cantidad,
  'cantidad_reservada': 0,
  'created_at': '2026-11-01T12:00:00+00:00',
  'updated_at': '2026-11-25T10:00:00+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': version,
};

/// El servidor de verdad: el `update` funde lo que manda el teléfono sobre la fila que tenía y, al aplicar el
/// pedido en `RECIBIDO`, suma lo recibido de cada línea al stock. Antes de cada pull deja pasar [alEmpezarElPull]
/// (para mirar al teléfono justo ahí: el trabajo ya subió y el stock del servidor todavía no bajó).
final class _ServidorQueSuma extends FakeSyncTransport {
  Future<void> Function()? alEmpezarElPull;
  final _stockDelServidor = <String, int>{};
  final _recibidoPorProducto = <String, int>{};
  var _version = 1;

  void conStock(String producto, int cantidad) {
    _stockDelServidor[producto] = cantidad;
    seed('stock', [_stock(producto, cantidad, version: _version)]);
  }

  @override
  Future<PushResult> push(PushBatch batch) async {
    final previas = {
      for (final j in batch.jobs)
        '${j.entity}/${j.payload['id']}': [
          for (final f in rowsOf(j.entity))
            if (f['id'] == j.payload['id']) f,
        ],
    };
    final r = await super.push(batch);
    for (final j in batch.jobs) {
      final previa = previas['${j.entity}/${j.payload['id']}']!;
      if (j.op != Op.update || previa.isEmpty) continue;
      final actual = rowsOf(j.entity).singleWhere((f) => f['id'] == j.payload['id']);
      final fundida = {...previa.single, ...actual};
      seed(j.entity, [fundida]);
      if (j.entity == 'pedido_item') {
        _recibidoPorProducto[fundida['producto_id']! as String] =
            j.payload['cantidad_recibida']! as int;
      }
      if (j.entity == 'pedido_casa_editora' && j.payload['estado'] == 'RECIBIDO') {
        _version++;
        for (final e in _recibidoPorProducto.entries) {
          _stockDelServidor[e.key] = (_stockDelServidor[e.key] ?? 0) + e.value;
          seed('stock', [_stock(e.key, _stockDelServidor[e.key]!, version: _version)]);
        }
      }
    }
    return r;
  }

  @override
  Future<PullDelta> pull({required List<String> entities, String? watermark, int? limit}) async {
    final espera = alEmpezarElPull;
    if (espera != null && entities.contains('stock')) await espera();
    return super.pull(entities: entities, watermark: watermark, limit: limit);
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late _ServidorQueSuma servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;
  late ConfirmarRecepcionDelPedidoUseCase confirmar;
  late PedidoRepositoryImpl pedidos;
  late StockLocalDataSource stock;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    servidor = _ServidorQueSuma();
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
      ahora: () => _ahora,
    );
    stock = StockLocalDataSource(db);
    servidor
      ..seed('pedido_casa_editora', [_pedido()])
      ..seed('pedido_item', [
        _linea('l-1', 'p-salud', 4),
        _linea('l-2', 'p-hijos', 2),
        _linea('l-3', 'p-vida', 20),
      ])
      ..conStock('p-salud', 2);
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  Future<Map<String, int>> stockDeHoy() async => {
    for (final f in await stock.observarDe('col-1').first) f.productoId: f.cantidadDisponible,
  };

  test(
    'durante la subida el stock confirmado no baja: cuando el trabajo sube y el servidor todavía no mandó '
    'su stock, el teléfono sigue mostrando lo que la colportora confirmó',
    () async {
      await motor.syncNow();
      final pedido = (await pedidos.observar('col-1').first).single;
      final r = await confirmar(
        ConfirmarRecepcionParams(
          pedido: pedido,
          recibidoPorLinea: const {'l-1': 4, 'l-2': 1, 'l-3': 20},
        ),
      );
      expect(r.isRight(), isTrue, reason: '$r');
      const esperado = {'p-salud': 6, 'p-hijos': 1, 'p-vida': 20};
      expect(await stockDeHoy(), esperado, reason: 'apenas se confirma ya suma');

      final vistos = <Map<String, int>>[];
      servidor.alEmpezarElPull = () async => vistos.add(await stockDeHoy());
      final sub = stock.observarDe('col-1').listen((_) {});
      final ok = await motor.syncNow();
      await sub.cancel();

      expect(ok.ok, isTrue, reason: '$ok');
      expect(
        await stockDeHoy(),
        esperado,
        reason: 'al terminar, el del servidor y sin contar dos veces',
      );
      expect(
        vistos,
        isNotEmpty,
        reason: 'el motor tiene que haber pedido el stock después de subir el pedido',
      );
      for (final visto in vistos) {
        expect(
          visto,
          esperado,
          reason:
              'entre que el pedido sube y baja el stock del servidor, el teléfono mostró $visto',
        );
      }
    },
    skip: _verHallazgos
        ? null
        : 'QA #796: al pasar el job a DONE el stock del teléfono baja hasta que el pull trae el del servidor',
  );
}
