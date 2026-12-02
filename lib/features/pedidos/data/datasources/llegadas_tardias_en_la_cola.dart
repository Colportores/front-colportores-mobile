import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/sync_queue_table.dart';

/// Una confirmación de «lo que llegó tarde» (HU-STK-009, «Llegó tarde», backend-supabase 0217) que está en la
/// cola de sync: el `update` de una línea de pedido con `cantidad_recibida_tarde`.
final class LlegadaTardiaEnLaCola {
  const LlegadaTardiaEnLaCola({
    required this.lineaId,
    required this.estado,
    required this.codigo,
    required this.total,
  });

  final String lineaId;

  /// El `state` del job (`EstadoJob`).
  final String estado;

  /// Por qué el servidor lo rechazó (`sync_queue.code`); vacío si no lo rechazó.
  final String codigo;

  /// El **total** que llegó después de la primera recepción, tal como subió (no lo de esta vez).
  final int total;

  bool get rechazada => estado == EstadoJob.invalid;
  bool get yaSubio => estado == EstadoJob.done;
  bool get porSubir => EstadoJob.sinAplicar.contains(estado);
}

/// Lo que el teléfono sabe de lo que llegó tarde por línea **sin escribir la línea**: la tabla `pedido_item` es
/// un espejo del servidor (el pull la pisa) y el total que contó la colportora vive en la cola de sync hasta
/// que baja del servidor. Así un rechazo (`RC005` cuando la coordinadora todavía no decidió, p. ej.) deja la
/// línea exactamente como la tiene el servidor y se puede volver a confirmar, sin deshacer nada a mano.
///
/// El total vigente de una línea es el mayor entre lo que bajó del servidor y lo que subió o está por subir;
/// un job rechazado no cuenta.
abstract final class LlegadasTardiasEnLaCola {
  /// El nombre de la columna que marca a un `update` de línea como «llegó tarde».
  static const columna = 'cantidad_recibida_tarde';

  /// Los jobs de lo que llegó tarde de las líneas [ids], del más viejo al más nuevo.
  static Future<Map<String, List<LlegadaTardiaEnLaCola>>> de(
    AppDatabase db,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final filas =
        await (db.select(db.syncQueue)
              ..where(
                (q) =>
                    q.entity.equals('pedido_item') &
                    q.op.equals('update') &
                    q.rowPk.isIn(ids) &
                    q.payload.like('%"$columna"%'),
              )
              ..orderBy([(q) => OrderingTerm.asc(q.createdAt), (q) => OrderingTerm.asc(q.id)]))
            .get();
    return aLlegadas(filas.map((q) => (q.rowPk, q.state, q.code, q.payload)));
  }

  /// Arma las llegadas de los jobs ya leídos (`rowPk`, `state`, `code`, `payload`), en el orden en que vienen.
  static Map<String, List<LlegadaTardiaEnLaCola>> aLlegadas(
    Iterable<(String?, String, String, String)> jobs,
  ) {
    final porLinea = <String, List<LlegadaTardiaEnLaCola>>{};
    for (final (lineaId, estado, codigo, payload) in jobs) {
      final total = _totalDe(payload);
      if (lineaId == null || total == null) continue;
      (porLinea[lineaId] ??= []).add(
        LlegadaTardiaEnLaCola(lineaId: lineaId, estado: estado, codigo: codigo, total: total),
      );
    }
    return porLinea;
  }

  static int? _totalDe(String payload) {
    try {
      final json = jsonDecode(payload);
      final total = json is Map<String, Object?> ? json[columna] : null;
      return total is num ? total.toInt() : null;
    } on FormatException {
      return null;
    }
  }

  /// El total vigente de la línea: lo que bajó del servidor ([delServidor]) o, si es más, lo que ya subió o
  /// está por subir. Lo rechazado no cuenta.
  static int totalVigente(int delServidor, List<LlegadaTardiaEnLaCola> jobs) {
    var total = delServidor;
    for (final j in jobs) {
      if (!j.rechazada && j.total > total) total = j.total;
    }
    return total;
  }

  /// Lo que la línea tiene **por subir y que el servidor todavía no sumó a su stock**: el total de lo que está
  /// por subir menos lo que ya bajó del servidor o ya subió. Sin nada por subir, `0`.
  static int sinSumarEnElServidor(int delServidor, List<LlegadaTardiaEnLaCola> jobs) {
    var base = delServidor;
    var porSubir = 0;
    for (final j in jobs) {
      if (j.yaSubio && j.total > base) base = j.total;
      if (j.porSubir && j.total > porSubir) porSubir = j.total;
    }
    return porSubir > base ? porSubir - base : 0;
  }

  /// El job rechazado que la línea todavía tiene sin resolver: el último de la cola si lo rechazó el servidor
  /// y pedía más de lo que el servidor ya tiene. Un job posterior (otra confirmación) lo reemplaza.
  static LlegadaTardiaEnLaCola? rechazoVigente(int delServidor, List<LlegadaTardiaEnLaCola> jobs) {
    if (jobs.isEmpty) return null;
    final ultimo = jobs.last;
    return ultimo.rechazada && ultimo.total > totalVigente(delServidor, jobs) ? ultimo : null;
  }
}
