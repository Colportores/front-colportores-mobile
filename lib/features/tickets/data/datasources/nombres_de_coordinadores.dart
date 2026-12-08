import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../jornada/domain/entities/acompaniante.dart';

/// `usuario_id` → «nombre apellido» de los coordinadores de [ids] que el teléfono tiene en
/// `campania_coordinador` (filas vivas). No filtra a los que `sync_fuera_del_area` marca: dejar de contar
/// para «¿Quién te acompaña?» no cambia quién validó un ticket. Quien no está en la lista (o no tiene
/// nombre) no aparece: no se inventa. El nombre es un dato personal: nunca va a un log.
Future<Map<String, String>> nombresDeCoordinadoresDeLaCampania(
  AppDatabase db,
  Iterable<String?> ids,
) async {
  final buscados = {for (final id in ids) ?id};
  if (buscados.isEmpty) return const {};
  final filas =
      await (db.select(db.campaniaCoordinadores)
            ..where((c) => c.usuarioId.isIn(buscados) & c.deletedAt.isNull())
            ..orderBy([(c) => OrderingTerm.asc(c.id)]))
          .get();
  final nombres = <String, String>{};
  for (final f in filas) {
    final nombre = CoordinadorDeCampania(
      usuarioId: f.usuarioId,
      nombre: f.nombre,
      apellido: f.apellido,
    ).nombreCompleto;
    if (nombre != null) nombres.putIfAbsent(f.usuarioId, () => nombre);
  }
  return nombres;
}
