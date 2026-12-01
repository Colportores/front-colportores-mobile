import 'package:drift/drift.dart';

import '../../../../core/database/fecha_utc_converter.dart';

/// Tabla `preferencia_de_avisos_pendiente` de la DB local cifrada: los cambios de avisos que la colportora
/// hizo **antes de que bajara su fila** de `preferencia_de_avisos` (el teléfono no terminó su primera
/// sincronización), a la espera de aplicarse cuando baje (decisión de Cristian, 30/11, «Avisos antes»:
/// «Guardar y aplicar después»; #783, seguimiento de #769).
///
/// Una fila por interruptor u hora: [clave] es la del objeto de las preferencias (`tickets`, `hora_cuota`…) y
/// [valor] lo que la persona dejó (`true`/`false` o `HH:MM`, como texto JSON). Dos cambios seguidos del mismo
/// interruptor ocupan la misma fila: gana el último. Sin texto libre ni dato personal.
///
/// **Solo local** (`SyncSpec.local`): no tiene tabla en el cloud y no sube. Cuando baja la fila, el pull
/// aplica estos cambios encima, encola un `update` normal sobre la versión que bajó y borra las filas de
/// acá. Como el resto de la base, desaparece al cerrar sesión y viaja en el backup E2E.
@DataClassName('PreferenciaDeAvisosPendienteFila')
class PreferenciasDeAvisosPendientes extends Table {
  @override
  String get tableName => 'preferencia_de_avisos_pendiente';

  /// La clave del interruptor u hora en el objeto de las preferencias.
  TextColumn get clave => text()();

  /// Lo que la persona dejó, como texto JSON (`true`, `false` o `"07:30"`).
  TextColumn get valor => text()();

  /// Cuándo se hizo el último cambio de esta clave.
  IntColumn get updatedAt => integer().map(const FechaUtcConverter())();

  @override
  Set<Column<Object>> get primaryKey => {clave};
}
