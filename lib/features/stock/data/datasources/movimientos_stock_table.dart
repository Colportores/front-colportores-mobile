import 'package:drift/drift.dart';

import '../../../../core/database/fecha_utc_converter.dart';

/// Tabla `movimiento_stock` de la DB local (esquema-datos.md §movimiento_stock, HU-STK-004, backend-supabase
/// 0067, 0135, 0148 y 0160): el historial de lo que le pasó al stock de la colportora, un renglón por cambio.
///
/// Es `push` **con pull de lo propio** (contrato-sync-engine §2, `alsoPull`): el teléfono **solo inserta
/// ajustes** (`AJUSTE_ENTRADA` o `AJUSTE_SALIDA`, con su motivo; decisión de Cristian, 28/10, «Ajuste
/// stock»), que el servidor aplica al `stock`, y baja todos los movimientos propios (pedido recibido,
/// entrega, devolución, transferencia, misionero, ajuste) para que «Mi stock» cuente cada libro (vista 40 C·08).
///
/// Misma forma que `public.movimiento_stock`, con las diferencias del motor de siempre (ver `Stocks`):
/// fechas en epoch ms UTC, sin claves foráneas ni defaults de servidor. `usuario_id`, `fecha` y los ids de
/// origen los pone el servidor y el push los descarta; acá están porque bajan en el pull y de ellos sale
/// qué dice cada renglón del historial. `fecha` es `null` en el ajuste que todavía no subió: el renglón se
/// ordena por `created_at`, la hora de este teléfono.
///
/// **La cantidad es siempre positiva**: el `tipo` dice para qué lado va. `motivo` es un código de la lista
/// `STOCK_INICIAL` / `LIBROS_DANIADOS` / `CONTEO`, nunca texto libre (obligatorio en un ajuste, vacío en el
/// resto).
@DataClassName('MovimientoStockFila')
@TableIndex(name: 'movimiento_stock_usuario_producto_idx', columns: {#usuarioId, #productoId})
class MovimientosStock extends Table {
  @override
  String get tableName => 'movimiento_stock';

  TextColumn get id => text()();

  /// La colportora dueña del stock.
  TextColumn get usuarioId => text()();

  TextColumn get productoId => text()();

  /// `ENTRADA_PEDIDO`, `SALIDA_ENTREGA`, `SALIDA_TRANSFERENCIA`, `ENTRADA_TRANSFERENCIA`,
  /// `ENTRADA_ENTREGA_ANULADA`, `ENTRADA_ENTREGA_CORREGIDA`, `ENTRADA_DEVOLUCION`,
  /// `SALIDA_DEVOLUCION_ANULADA`, `AJUSTE_ENTRADA`, `AJUSTE_SALIDA`, `SALIDA_MISIONERO` o
  /// `ENTRADA_MISIONERO_ANULADO`. Un tipo que esta versión no conoce se muestra como «Movimiento».
  TextColumn get tipo => text()();

  /// Unidades; siempre mayor que cero.
  IntColumn get cantidad => integer()();

  /// Cuándo pasó, con el reloj del servidor. `null` en el ajuste que todavía no subió.
  IntColumn get fecha => integer().nullable().map(const FechaUtcConverter())();

  /// El motivo del ajuste: `STOCK_INICIAL`, `LIBROS_DANIADOS` o `CONTEO`. Vacío en lo que no es un ajuste.
  TextColumn get motivo => text().nullable()();

  /// De dónde viene el movimiento (a lo sumo uno): el pedido recibido, la transferencia, la entrega, la
  /// devolución o lo que se dejó en una entrevista.
  TextColumn get pedidoId => text().nullable()();

  TextColumn get transferenciaId => text().nullable()();

  TextColumn get entregaId => text().nullable()();

  TextColumn get devolucionId => text().nullable()();

  TextColumn get visitaMisioneroId => text().nullable()();

  IntColumn get createdAt => integer().map(const FechaUtcConverter())();

  IntColumn get updatedAt => integer().map(const FechaUtcConverter())();

  TextColumn get createdBy => text().nullable()();

  IntColumn get deletedAt => integer().nullable().map(const FechaUtcConverter())();

  IntColumn get syncVersion => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => const ['CHECK (cantidad > 0)'];
}
