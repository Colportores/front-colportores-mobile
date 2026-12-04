import 'package:drift/drift.dart';

import '../../../../core/database/fecha_utc_converter.dart';

/// Los estados de una fila de [CorreccionesDeCobro], tal como van a la columna `estado`.
abstract final class EstadoCorreccionLocal {
  /// La corrección está hecha en el teléfono y el servidor no la rechazó (todavía puede estar por subir).
  static const aplicada = 'APLICADA';

  /// El servidor rechazó la corrección (`CB007`, `CB008`, `CB009`…): el cobro volvió a como estaba antes y
  /// la colportora lo ve (30C-09).
  static const rechazada = 'RECHAZADA';
}

/// Tabla `cobranza_correccion_local` de la DB local cifrada: **cómo estaba el cobro antes** de corregirle el
/// monto o el medio (HU-COB-006, vista 30 C, #587), para dos cosas:
///
/// - decir «Antes decía $ 600 en efectivo» en el detalle del cobro (30C-07);
/// - devolver el cobro a como estaba si el servidor rechaza la corrección (30C-09): el push no revierte la fila
///   local y el pull no la trae de nuevo si el servidor no la tocó.
///
/// Una fila por cobro, la de la corrección más vieja que todavía no confirmó el servidor: con otra corrección
/// encima, [antes] sigue siendo lo que tiene el servidor. [antes] es un JSON con las columnas del cobro que una
/// corrección puede cambiar (`CobroAntesDeCorregir`); no lleva dato del cliente. Cuando el servidor acepta la
/// corrección, el JSON suma `"confirmada": true`: desde entonces un trabajo rechazado del cobro (un ticket, por
/// ejemplo) ya no se toma por el rechazo de la corrección, y una corrección nueva guarda su propio «antes».
///
/// **Solo local** (`SyncSpec.local`): no tiene tabla en el cloud y no sube. Viaja en el backup E2E con la cola
/// de sync, que es donde está el job de la corrección que podría volver rechazado.
@DataClassName('CorreccionDeCobroFila')
class CorreccionesDeCobro extends Table {
  @override
  String get tableName => 'cobranza_correccion_local';

  /// El `id` del cobro corregido.
  TextColumn get cobranzaId => text()();

  /// Cómo estaba el cobro antes de la corrección, en JSON.
  TextColumn get antes => text()();

  /// La hora del teléfono de la última corrección (la misma `cobranza.corregido_at` que subió).
  IntColumn get corregidaEn => integer().map(const FechaUtcConverter())();

  /// Ver [EstadoCorreccionLocal].
  TextColumn get estado => text().withDefault(const Constant(EstadoCorreccionLocal.aplicada))();

  /// El código con que el servidor rechazó la corrección (`CB007`…), cuando se deshizo.
  TextColumn get codigoRechazo => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {cobranzaId};

  @override
  List<String> get customConstraints => const ["CHECK (estado IN ('APLICADA', 'RECHAZADA'))"];
}
