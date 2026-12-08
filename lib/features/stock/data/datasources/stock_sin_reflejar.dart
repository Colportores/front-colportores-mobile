import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/drift_sync_meta.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../../ventas/data/datasources/estado_de_devolucion.dart';
import '../../../ventas/data/datasources/estado_de_entrega.dart';
import '../../../ventas/domain/services/reglas_de_devolucion.dart';
import 'recibido_sin_confirmar_del_servidor.dart';

/// Qué cambió en el stock de un producto por algo que la colportora hizo en este teléfono y el servidor todavía
/// no reflejó en el `stock` que baja en el pull.
final class SinReflejarDeProducto {
  const SinReflejarDeProducto({
    this.recibido = 0,
    this.entregado = 0,
    this.devuelto = 0,
    this.ajustado = 0,
  });

  /// Lo que confirmó recibir de un pedido (suma).
  final int recibido;

  /// Lo que entregó en una venta o dejó en una entrevista (resta): nunca negativo salvo que una entrega ya
  /// descontada se haya deshecho, y entonces es lo que el servidor todavía tiene que devolver.
  final int entregado;

  /// Lo que volvió por una devolución (suma, solo lo que estaba entregado).
  final int devuelto;

  /// Lo que se ajustó (suma o resta con su signo).
  final int ajustado;

  /// Lo que hay que sumar al stock del servidor para ver el de ahora.
  int get neto => recibido + devuelto + ajustado - entregado;

  SinReflejarDeProducto operator +(SinReflejarDeProducto otro) => SinReflejarDeProducto(
    recibido: recibido + otro.recibido,
    entregado: entregado + otro.entregado,
    devuelto: devuelto + otro.devuelto,
    ajustado: ajustado + otro.ajustado,
  );
}

/// Un movimiento que el teléfono hizo y el servidor todavía no tiene, para el historial de un libro (40C·08).
final class EfectoSinReflejar {
  const EfectoSinReflejar({
    required this.id,
    required this.productoId,
    required this.esEntrega,
    required this.unidades,
    required this.cuando,
    this.talonario,
  });

  final String id;
  final String productoId;

  /// `true` si es una entrega de una venta; `false` si es lo que se dejó en una entrevista o una devolución.
  final bool esEntrega;

  /// Con signo, como cambia el stock: `−3` entregó, `+2` devolvió.
  final int unidades;
  final DateTime cuando;

  /// El número del talonario de la venta, para decir «Venta 0042».
  final String? talonario;
}

/// El resultado de leer todo lo que falta reflejar.
final class StockSinReflejar {
  const StockSinReflejar({this.porProducto = const {}, this.efectos = const []});

  final Map<String, SinReflejarDeProducto> porProducto;
  final List<EfectoSinReflejar> efectos;

  /// El cambio neto de [productoId]; 0 si no hay nada sin reflejar.
  int netoDe(String productoId) => porProducto[productoId]?.neto ?? 0;
}

/// Lo que el teléfono hizo con el stock y el servidor todavía no aplicó (HU-STK-004: «Mi stock» descuenta al
/// instante lo que la colportora registró sin conexión; decisión del agente de decisiones, 28/10, regla R4).
///
/// La tabla `stock` es una réplica del servidor y la app no la escribe: sumarle o restarle acá pisaría el valor
/// que baja en el pull y, cuando el servidor ya lo aplicó, lo contaría dos veces. Por eso el cambio se **suma al
/// leer**, y solo mientras el servidor no lo tenga: una fila cuenta desde que se guarda hasta que el job que la
/// sube sale del teléfono (`PENDING`, `IN_FLIGHT`, `BLOCKED` o `WAITING` en `sync_queue`). Un job rechazado
/// (`INVALID`) o ya subido (`DONE`) no suma: en el primer caso el servidor no lo aplicó (y lo dice su pull) y en
/// el segundo ya lo aplicó y el pull lo trae.
///
/// Qué cuenta:
/// - **Lo recibido** de un pedido ([RecibidoSinConfirmarDelServidor], HU-STK-009).
/// - **Las entregas** hechas (`pendiente = 0`, sin baja) que el servidor no descontó (HU-STK-007), **sin las
///   entregas para otro día** (`pendiente = 1`): esas no salieron de la mochila. Si la colportora deshace una
///   entrega que el servidor ya descontó (la anula, la vuelve a pendiente o le baja la cantidad), el stock sube
///   lo que el servidor todavía tiene que devolver. Lo que ya descontó el servidor sale de los jobs `DONE` de la
///   misma fila.
/// - **Lo dejado en una entrevista** (`visita_misionero`), que el servidor descuenta igual (backend 0160).
/// - **Las devoluciones** (HU-VEN-004): al stock vuelve solo lo que estaba entregado de esa venta y no volvió ya
///   en otra devolución, como lo calcula el servidor (backend 0148).
/// - **Los ajustes** de la colportora (`movimiento_stock` con un job sin subir).
final class StockSinReflejarEnElServidor {
  StockSinReflejarEnElServidor(this._db) : _recibido = RecibidoSinConfirmarDelServidor(_db);

  final AppDatabase _db;
  final RecibidoSinConfirmarDelServidor _recibido;

  /// Las tablas de las que depende: quien las observe vuelve a leer cuando alguna cambia.
  Set<TableInfo<Table, dynamic>> get tablas => {
    ..._recibido.tablas,
    _db.entregas,
    _db.ventas,
    _db.ventaItems,
    _db.devoluciones,
    _db.visitaMisioneros,
    _db.visitas,
    _db.movimientosStock,
    _db.syncMetas,
  };

  static const _porConsulta = 400;

  /// Lee todo lo que está sin reflejar para [colportorId].
  Future<StockSinReflejar> leer(String colportorId) async {
    final porProducto = <String, SinReflejarDeProducto>{};
    final efectos = <EfectoSinReflejar>[];
    // Hasta cuándo bajó el servidor lo suyo: lo que subió después todavía no está en `stock`.
    final bajada = (await DriftSyncMeta(_db).read()).lastPullAt?.millisecondsSinceEpoch ?? -1;
    void sumar(String producto, SinReflejarDeProducto cambio) =>
        porProducto[producto] = (porProducto[producto] ?? const SinReflejarDeProducto()) + cambio;

    for (final e in (await _recibido.porProducto(colportorId)).entries) {
      sumar(e.key, SinReflejarDeProducto(recibido: e.value));
    }
    for (final e in await _entregas(colportorId, bajada)) {
      sumar(e.productoId, SinReflejarDeProducto(entregado: -e.unidades));
      efectos.add(e);
    }
    for (final e in await _misioneros(colportorId, bajada)) {
      sumar(e.productoId, SinReflejarDeProducto(entregado: -e.unidades));
      efectos.add(e);
    }
    for (final e in await _devoluciones(colportorId, bajada)) {
      sumar(e.productoId, SinReflejarDeProducto(devuelto: e.unidades));
      efectos.add(e);
    }
    for (final e in (await _ajustes(colportorId, bajada)).entries) {
      sumar(e.key, SinReflejarDeProducto(ajustado: e.value));
    }
    porProducto.removeWhere((_, v) => v.neto == 0 && v.entregado == 0 && v.devuelto == 0);
    return StockSinReflejar(porProducto: porProducto, efectos: efectos);
  }

  /// `producto → cambio neto` de lo que está sin reflejar, para quien solo necesita sumarlo al stock del servidor
  /// («Tenés N» al pedir una transferencia o armar un pedido).
  Future<Map<String, int>> netoPorProducto(String colportorId) async {
    final sin = await leer(colportorId);
    return {
      for (final e in sin.porProducto.entries)
        if (e.value.neto != 0) e.key: e.value.neto,
    };
  }

  /// `id → estado aplicado` de las filas [ids] de [entidad]: la mezcla, en orden, de los payloads de sus jobs
  /// `DONE` (lo que el servidor ya tiene). Una fila sin job `DONE` no figura.
  Future<Map<String, Map<String, Object?>>> _loQueYaAplico(
    String entidad,
    List<String> ids,
    int bajada,
  ) async {
    final aplicado = <String, Map<String, Object?>>{};
    for (var desde = 0; desde < ids.length; desde += _porConsulta) {
      final lote = ids.sublist(desde, (desde + _porConsulta).clamp(0, ids.length));
      final marcas = List.filled(lote.length, '?').join(',');
      final filas = await _db
          .customSelect(
            'SELECT row_pk, op, payload FROM sync_queue WHERE entity = ? AND state = ? '
            'AND (done_at IS NULL OR done_at <= ?) AND row_pk IN ($marcas) ORDER BY created_at, id',
            variables: [
              Variable<String>(entidad),
              const Variable<String>(EstadoJob.done),
              Variable<int>(bajada),
              for (final id in lote) Variable<String>(id),
            ],
            readsFrom: {_db.syncQueue},
          )
          .get();
      for (final f in filas) {
        final id = f.read<String>('row_pk');
        final estado = aplicado.putIfAbsent(id, () => {});
        if (f.read<String>('op') == 'delete') {
          estado['deleted_at'] ??= 'baja';
          continue;
        }
        try {
          if (jsonDecode(f.read<String>('payload')) case final Map<String, Object?> payload) {
            estado.addAll(payload);
          }
        } on FormatException {
          // Un payload que no se puede leer no dice nada de lo aplicado.
        }
      }
    }
    return aplicado;
  }

  /// «El servidor todavía no lo reflejó en `stock`»: el job no salió del teléfono, o salió después de la última
  /// bajada (el servidor lo aplicó pero el pull que trae su efecto todavía no llegó: entre el push y el pull, o con
  /// el pull pausado por el ahorro de datos). Un `DONE` sin hora (de antes de que se anotara) se da por reflejado.
  static const _sinReflejarSql =
      "(q.state IN (?, ?, ?, ?) OR (q.state = 'DONE' AND q.done_at IS NOT NULL AND q.done_at > ?))";

  List<Variable<Object>> _estadosSinReflejar(int bajada) => [
    for (final estado in EstadoJob.sinAplicar) Variable<String>(estado),
    Variable<int>(bajada),
  ];

  /// Lo que salió de la mochila por una entrega (o por lo dejado en una entrevista) y el servidor todavía no
  /// descontó: `local − aplicado`, con signo de stock (negativo = salió).
  int _salidaAplicada(Map<String, Object?>? aplicado) {
    if (aplicado == null || aplicado['deleted_at'] != null) return 0;
    if (aplicado['pendiente'] == true) return 0;
    return switch (aplicado['cantidad']) {
      final num n => n.toInt(),
      _ => 0,
    };
  }

  Future<List<EfectoSinReflejar>> _entregas(String colportorId, int bajada) async {
    final filas = await _db
        .customSelect(
          'SELECT e.id AS id, e.producto_id AS producto_id, e.cantidad AS cantidad, '
          'e.pendiente AS pendiente, e.deleted_at AS deleted_at, v.numero_talonario AS talonario, '
          'COALESCE(e.fecha_entrega, e.updated_at) AS cuando '
          'FROM entrega e JOIN venta v ON v.id = e.venta_id '
          'WHERE v.colportor_id = ?1 AND EXISTS (SELECT 1 FROM sync_queue q WHERE q.entity = ?2 '
          'AND q.row_pk = e.id AND $_sinReflejarSql)',
          variables: [
            Variable<String>(colportorId),
            const Variable<String>('entrega'),
            ..._estadosSinReflejar(bajada),
          ],
          readsFrom: tablas,
        )
        .get();
    if (filas.isEmpty) return const [];
    final aplicado = await _loQueYaAplico('entrega', [
      for (final f in filas) f.read<String>('id'),
    ], bajada);
    final efectos = <EfectoSinReflejar>[];
    for (final f in filas) {
      final id = f.read<String>('id');
      final hecha = f.read<int>('pendiente') == 0 && f.read<int?>('deleted_at') == null;
      final salida = (hecha ? f.read<int>('cantidad') : 0) - _salidaAplicada(aplicado[id]);
      if (salida == 0) continue;
      efectos.add(
        EfectoSinReflejar(
          id: id,
          productoId: f.read<String>('producto_id'),
          esEntrega: true,
          unidades: -salida,
          cuando: DateTime.fromMillisecondsSinceEpoch(f.read<int>('cuando'), isUtc: true),
          talonario: f.read<String>('talonario'),
        ),
      );
    }
    return efectos;
  }

  Future<List<EfectoSinReflejar>> _misioneros(String colportorId, int bajada) async {
    final filas = await _db
        .customSelect(
          'SELECT m.id AS id, m.producto_id AS producto_id, m.cantidad AS cantidad, '
          'm.deleted_at AS deleted_at, m.updated_at AS cuando '
          'FROM visita_misionero m JOIN visita v ON v.id = m.visita_id '
          'WHERE v.colportor_id = ?1 AND EXISTS (SELECT 1 FROM sync_queue q WHERE q.entity = ?2 '
          'AND q.row_pk = m.id AND $_sinReflejarSql)',
          variables: [
            Variable<String>(colportorId),
            const Variable<String>('visita_misionero'),
            ..._estadosSinReflejar(bajada),
          ],
          readsFrom: tablas,
        )
        .get();
    if (filas.isEmpty) return const [];
    final aplicado = await _loQueYaAplico('visita_misionero', [
      for (final f in filas) f.read<String>('id'),
    ], bajada);
    final efectos = <EfectoSinReflejar>[];
    for (final f in filas) {
      final id = f.read<String>('id');
      final dejada = f.read<int?>('deleted_at') == null ? f.read<int>('cantidad') : 0;
      // Lo dejado en una entrevista no tiene «pendiente»: sale de la mochila al registrarlo.
      final ya = aplicado[id];
      final aplicada = ya == null || ya['deleted_at'] != null
          ? 0
          : (ya['cantidad'] is num ? (ya['cantidad']! as num).toInt() : 0);
      final salida = dejada - aplicada;
      if (salida == 0) continue;
      efectos.add(
        EfectoSinReflejar(
          id: id,
          productoId: f.read<String>('producto_id'),
          esEntrega: false,
          unidades: -salida,
          cuando: DateTime.fromMillisecondsSinceEpoch(f.read<int>('cuando'), isUtc: true),
        ),
      );
    }
    return efectos;
  }

  Future<List<EfectoSinReflejar>> _devoluciones(String colportorId, int bajada) async {
    final ventas = await _db
        .customSelect(
          'SELECT DISTINCT d.venta_id AS venta_id FROM devolucion d JOIN venta v ON v.id = d.venta_id '
          'WHERE v.colportor_id = ?1 AND EXISTS (SELECT 1 FROM sync_queue q WHERE q.entity = ?2 '
          'AND q.row_pk = d.id AND $_sinReflejarSql)',
          variables: [
            Variable<String>(colportorId),
            const Variable<String>('devolucion'),
            ..._estadosSinReflejar(bajada),
          ],
          readsFrom: tablas,
        )
        .get();
    final efectos = <EfectoSinReflejar>[];
    for (final fila in ventas) {
      final ventaId = fila.read<String>('venta_id');
      final devoluciones =
          await (_db.select(_db.devoluciones)
                ..where((d) => d.ventaId.equals(ventaId))
                ..orderBy([(d) => OrderingTerm.asc(d.createdAt), (d) => OrderingTerm.asc(d.id)]))
              .get();
      final aplicado = await _loQueYaAplico('devolucion', [
        for (final d in devoluciones) d.id,
      ], bajada);
      final entregado = await EstadoDeEntrega.entregadoDe(_db, ventaId);
      final yaDevuelto = <String, int>{};
      for (final d in devoluciones) {
        final ya = aplicado[d.id];
        final vigenteAca = d.deletedAt == null;
        final vigenteAlla = ya != null && ya['deleted_at'] == null;
        if (!vigenteAca && !vigenteAlla) continue;
        final libros = ReglasDeDevolucion.librosPorProducto(EstadoDeDevolucion.productosDe(d));
        for (final MapEntry(key: producto, value: cantidad) in libros.entries) {
          final libres = (entregado[producto] ?? 0) - (yaDevuelto[producto] ?? 0);
          final vuelve = math.max(0, math.min(cantidad, libres));
          yaDevuelto[producto] = (yaDevuelto[producto] ?? 0) + vuelve;
          final cambio = (vigenteAca ? vuelve : 0) - (vigenteAlla ? vuelve : 0);
          if (cambio == 0) continue;
          efectos.add(
            EfectoSinReflejar(
              id: '${d.id}-$producto',
              productoId: producto,
              esEntrega: false,
              unidades: cambio,
              cuando: d.fechaDevolucion,
            ),
          );
        }
      }
    }
    return efectos;
  }

  /// `producto → unidades` de los ajustes de [colportorId] que el servidor todavía no aplicó.
  Future<Map<String, int>> _ajustes(String colportorId, int bajada) async {
    final filas = await _db
        .customSelect(
          'SELECT m.producto_id AS producto_id, m.tipo AS tipo, SUM(m.cantidad) AS unidades '
          'FROM movimiento_stock m WHERE m.usuario_id = ?1 AND m.deleted_at IS NULL '
          'AND m.tipo IN (?2, ?3) AND EXISTS (SELECT 1 FROM sync_queue q WHERE q.entity = ?4 '
          'AND q.op = ?5 AND q.row_pk = m.id AND $_sinReflejarSql) '
          'GROUP BY m.producto_id, m.tipo',
          variables: [
            Variable<String>(colportorId),
            const Variable<String>('AJUSTE_ENTRADA'),
            const Variable<String>('AJUSTE_SALIDA'),
            const Variable<String>('movimiento_stock'),
            const Variable<String>('insert'),
            ..._estadosSinReflejar(bajada),
          ],
          readsFrom: tablas,
        )
        .get();
    final porProducto = <String, int>{};
    for (final f in filas) {
      final producto = f.read<String>('producto_id');
      final unidades = f.read<int>('unidades');
      porProducto[producto] =
          (porProducto[producto] ?? 0) +
          (f.read<String>('tipo') == 'AJUSTE_ENTRADA' ? unidades : -unidades);
    }
    return porProducto;
  }
}
