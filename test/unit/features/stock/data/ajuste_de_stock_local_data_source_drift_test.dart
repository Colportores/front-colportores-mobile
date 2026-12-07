// El ajuste de stock contra las tablas reales (HU-STK-004, #549): AppDatabase en memoria, mismo esquema y mismos
// CHECK que en el dispositivo.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/stock/data/datasources/ajuste_de_stock_local_data_source_drift.dart';
import 'package:colportores_mobile/features/stock/data/models/movimiento_stock_model.dart';
import 'package:colportores_mobile/features/stock/domain/entities/ajuste_de_stock.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../helpers/logger_mudo.dart';

final _t0 = DateTime.utc(2026, 12, 3, 17, 40);

AjusteDeStock _ajuste({
  String id = 'a-1',
  SentidoDeAjuste sentido = SentidoDeAjuste.entran,
  int cantidad = 10,
  MotivoDeAjuste motivo = MotivoDeAjuste.stockInicial,
}) => AjusteDeStock(
  id: id,
  colportorId: 'juan',
  productoId: 'p-1',
  sentido: sentido,
  cantidad: cantidad,
  motivo: motivo,
  auditoria: Auditoria(createdAt: _t0, updatedAt: _t0, createdBy: 'juan'),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late AjusteDeStockLocalDataSourceDrift local;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    local = AjusteDeStockLocalDataSourceDrift(db, encolador: encolador);
  });
  tearDown(() => db.close());

  test(
    'dado un ajuste de entrada, cuando se guarda, queda en movimiento_stock sin hora del servidor',
    () async {
      final r = await local.ajustar(_ajuste());

      expect(r.yaEstaba, isFalse);
      final fila = await db.select(db.movimientosStock).getSingle();
      expect(fila.id, 'a-1');
      expect(fila.usuarioId, 'juan');
      expect(fila.productoId, 'p-1');
      expect(fila.tipo, 'AJUSTE_ENTRADA');
      expect(fila.cantidad, 10);
      expect(fila.motivo, 'STOCK_INICIAL');
      expect(fila.fecha, isNull, reason: 'la hora la pone el servidor al recibirlo');
      expect(fila.createdAt, _t0);
      expect(fila.createdBy, 'juan');
      expect(fila.pedidoId, isNull);
    },
  );

  test(
    'dado un ajuste de salida, cuando se guarda, es AJUSTE_SALIDA con la cantidad en positivo',
    () async {
      await local.ajustar(
        _ajuste(sentido: SentidoDeAjuste.salen, cantidad: 2, motivo: MotivoDeAjuste.librosDaniados),
      );

      final fila = await db.select(db.movimientosStock).getSingle();
      expect((fila.tipo, fila.cantidad, fila.motivo), ('AJUSTE_SALIDA', 2, 'LIBROS_DANIADOS'));
    },
  );

  test(
    'dado un ajuste, cuando se guarda, se encola un solo alta con la lista exacta de claves',
    () async {
      await local.ajustar(_ajuste());

      expect(encolador.encolados, hasLength(1));
      final job = encolador.encolados.single;
      expect((job.entidad, job.operacion), ('movimiento_stock', OperacionSync.insert));
      // Lo que el teléfono puede mandar (grant insert de la 0148) más la auditoría de siempre: nada de
      // `usuario_id`, `fecha` ni los ids de origen, que decide el servidor.
      expect(job.payload.keys.toSet(), {
        'id',
        'producto_id',
        'tipo',
        'cantidad',
        'motivo',
        'created_at',
        'updated_at',
        'created_by',
        'deleted_at',
        'sync_version',
      });
      expect(job.payload['tipo'], 'AJUSTE_ENTRADA');
      expect(job.payload['motivo'], 'STOCK_INICIAL');
      expect(job.payload['cantidad'], 10);
      expect(job.payload, MovimientoStockModel.ajusteAJson(_ajuste()));
      expect(job.payload.containsKey('usuario_id'), isFalse);
      expect(job.payload.containsKey('fecha'), isFalse);
    },
  );

  test(
    'dado el mismo id, cuando se guarda dos veces, la segunda no escribe ni encola nada',
    () async {
      await local.ajustar(_ajuste());
      final segunda = await local.ajustar(_ajuste(cantidad: 99));

      expect(segunda.yaEstaba, isTrue);
      expect(segunda.ajuste.cantidad, 10, reason: 'responde lo que quedó guardado');
      expect(await db.select(db.movimientosStock).get(), hasLength(1));
      expect(encolador.encolados, hasLength(1));
    },
  );

  test('dado dos ajustes distintos, cuando se guardan, se encolan los dos en orden', () async {
    await local.ajustar(_ajuste());
    await local.ajustar(_ajuste(id: 'a-2', cantidad: 1, motivo: MotivoDeAjuste.conteo));

    expect([for (final c in encolador.encolados) c.payload['id']], ['a-1', 'a-2']);
    expect(await db.select(db.movimientosStock).get(), hasLength(2));
  });

  test('dado que encolar falla, cuando se guarda, no queda la fila (todo o nada)', () async {
    final roto = AjusteDeStockLocalDataSourceDrift(db, encolador: _EncoladorQueFalla());

    await expectLater(roto.ajustar(_ajuste()), throwsStateError);

    expect(await db.select(db.movimientosStock).get(), isEmpty);
  });

  test(
    'dado una cantidad cero, cuando se intenta guardar, la base lo rechaza (CHECK del servidor)',
    () async {
      await expectLater(local.ajustar(_ajuste(cantidad: 0)), throwsA(anything));

      expect(await db.select(db.movimientosStock).get(), isEmpty);
      expect(encolador.encolados, isEmpty);
    },
  );
}

class _EncoladorQueFalla implements EncoladorSync {
  @override
  Future<void> encolar(String entidad, OperacionSync operacion, Map<String, Object?> payload) =>
      Future.error(StateError('sin cola'));
}
