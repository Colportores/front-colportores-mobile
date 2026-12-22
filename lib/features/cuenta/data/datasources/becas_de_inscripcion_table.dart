import 'package:drift/drift.dart';

/// Tabla `beca_inscripcion` de la DB local cifrada: la beca de cada inscripción **propia** (HU-BEC-003,
/// «Mi progreso hacia la beca»), como la calcula el servidor (backend-supabase 0231 y 0232).
///
/// **De solo bajada**: la llena el pull de `campania_colportor` y **nunca sube** (la app no la escribe).
/// El servidor no tiene una entidad «beca»: manda `tipo_beca` y `meta_monto_ces` (columnas de la
/// inscripción) y, calculadas, `compra_ces`, `libros_faltantes`, `libros_de_la_compra` y
/// `beca_alcanzada_tipo` dentro de la misma fila (contrato del motor §2). Va en una tabla aparte para que
/// «todavía no llegó la beca» (sin fila, vista 33E·08) sea distinto de «sin beca asignada» (fila con
/// [tipoBeca] en `null`, 33E·06). Una fila del servidor sin `compra_ces` (uno anterior a la 0231) no la
/// toca.
///
/// Sin `CHECK`: es réplica de lo que calculó el servidor, y un valor nuevo no puede trabar el delta
/// entero.
@DataClassName('BecaInscripcionFila')
class BecasDeInscripcion extends Table {
  @override
  String get tableName => 'beca_inscripcion';

  /// `campania_colportor.id`.
  TextColumn get inscripcionId => text()();

  /// `MEDIA` o `COMPLETA`; `null` = sin beca asignada.
  TextColumn get tipoBeca => text().nullable()();

  /// La meta de compra a la casa editora, en **centavos**; `null` = sin beca.
  IntColumn get metaMontoCes => integer().nullable()();

  /// Lo comprado a la casa editora en la campaña (solo bonificables), en **centavos**. `null` = en esa
  /// campaña no hay becas (permanente).
  IntColumn get compraCes => integer().nullable()();

  /// Los libros que faltan para la meta; 0 = alcanzada; `null` = sin beca.
  IntColumn get librosFaltantes => integer().nullable()();

  /// Los libros que cubre lo comprado, con o sin beca; `null` = sin el valor del combo en el servidor.
  IntColumn get librosDeLaCompra => integer().nullable()();

  /// El tipo que alcanzó, aunque después se lo cambien o quiten (`MEDIA` | `COMPLETA`); `null` = ninguno.
  TextColumn get becaAlcanzadaTipo => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {inscripcionId};
}
