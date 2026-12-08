import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../../catalogo/domain/entities/catalogo_local.dart' show CategoriaDeProducto;
import '../../../ventas/domain/services/reglas_de_venta.dart';
import '../../domain/entities/mi_stock.dart';
import 'stock_sin_reflejar.dart';

/// Lee del teléfono «Mi stock» (HU-STK-004, vista 40 C): cada producto con lo que la colportora tiene **ahora**
/// y de dónde sale ese número. Solo lee: `stock` es una réplica del servidor y la app nunca la escribe.
///
/// Lo que tiene ahora es lo que dice el servidor más lo que el teléfono hizo y el servidor todavía no reflejó
/// ([StockSinReflejarEnElServidor]): entregas, devoluciones, lo recibido y los ajustes. Se calcula al leer, y
/// con cada cambio de cualquiera de las tablas vuelve a leer.
final class MiStockLocalDataSource {
  MiStockLocalDataSource(this._db, {DateTime Function()? ahora})
    : _sinReflejar = StockSinReflejarEnElServidor(_db),
      _ahora = ahora ?? DateTime.now;

  final AppDatabase _db;
  final StockSinReflejarEnElServidor _sinReflejar;
  final DateTime Function() _ahora;

  Set<TableInfo<Table, dynamic>> get _tablas => {
    _db.productos,
    _db.stocks,
    _db.pedidosCasaEditora,
    _db.pedidoItems,
    _db.movimientosStock,
    _db.transferenciasStock,
    _db.campaniaCompanieros,
    _db.syncQueue,
    ..._sinReflejar.tablas,
  };

  /// Los productos de los que [colportorId] tiene stock (o algo sin reflejar), con lo que tiene ahora.
  Stream<List<ProductoEnMiStock>> observar(String colportorId) => _cambios(
    'cambio_de_mi_stock',
  ).asyncMap((_) => _leer(colportorId, soloConStock: true)).distinct(_mismos);

  /// Todo lo que se puede ajustar: lo que se vende y lo que ya tiene stock.
  Stream<List<ProductoEnMiStock>> observarAjustables(String colportorId) => _cambios(
    'cambio_de_ajustables',
  ).asyncMap((_) => _leer(colportorId, soloConStock: false)).distinct(_mismos);

  Stream<void> _cambios(String alias) {
    final tablas = [
      'stock',
      'producto',
      'pedido_item',
      'pedido_casa_editora',
      'sync_queue',
      'movimiento_stock',
      'entrega',
      'venta',
      'devolucion',
      'visita_misionero',
      'visita',
    ];
    return _db
        .customSelect(
          tablas.map((t) => 'SELECT 1 AS $alias FROM $t').join(' UNION ALL '),
          readsFrom: _tablas,
        )
        .watch();
  }

  Future<List<ProductoEnMiStock>> _leer(String colportorId, {required bool soloConStock}) async {
    final productos = await (_db.select(_db.productos)..where((p) => p.deletedAt.isNull())).get();
    final filas = await (_db.select(
      _db.stocks,
    )..where((s) => s.usuarioId.equals(colportorId) & s.deletedAt.isNull())).get();
    final delServidor = {for (final f in filas) f.productoId: f.cantidadDisponible};
    final sinReflejar = await _sinReflejar.leer(colportorId);
    final porEntregar = await _porEntregar(colportorId);
    final ultimoPedido = await _ultimoPedido(colportorId);
    final ajustesDeHoy = await _ajustesDeHoy(colportorId);

    final lista = <ProductoEnMiStock>[];
    for (final producto in productos) {
      final categoria = CategoriaDeProducto.desdeCodigo(producto.categoria);
      final tieneFila = delServidor.containsKey(producto.id);
      final neto = sinReflejar.netoDe(producto.id);
      final conStock = tieneFila || neto != 0 || ajustesDeHoy.containsKey(producto.id);
      if (soloConStock ? !conStock : !(categoria.seVende || conStock)) continue;
      lista.add(
        ProductoEnMiStock(
          id: producto.id,
          nombre: producto.nombre,
          categoria: switch (categoria) {
            CategoriaDeProducto.misioneros => CategoriaDelStock.misioneros,
            CategoriaDeProducto.revistas => CategoriaDelStock.revistas,
            CategoriaDeProducto.material => CategoriaDelStock.materiales,
            _ => CategoriaDelStock.libros,
          },
          esBonificable: producto.esBonificable,
          tengo: (delServidor[producto.id] ?? 0) + neto,
          delServidor: delServidor[producto.id],
          entregadoSinSubir: math.max(0, sinReflejar.porProducto[producto.id]?.entregado ?? 0),
          porEntregar: porEntregar[producto.id] ?? 0,
          ultimoPedido: ultimoPedido[producto.id],
          ajusteDeHoy: ajustesDeHoy[producto.id],
        ),
      );
    }
    lista.sort((a, b) {
      if (a.esBonificable != b.esBonificable) return a.esBonificable ? -1 : 1;
      final porNombre = a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      return porNombre != 0 ? porNombre : a.id.compareTo(b.id);
    });
    return lista;
  }

  /// `producto → unidades` vendidas que todavía hay que entregar (HU-VEN-003).
  Future<Map<String, int>> _porEntregar(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT e.producto_id AS producto_id, SUM(e.cantidad) AS unidades '
          'FROM entrega e JOIN venta v ON v.id = e.venta_id '
          'WHERE v.colportor_id = ?1 AND v.deleted_at IS NULL AND e.pendiente = 1 '
          'AND e.deleted_at IS NULL GROUP BY e.producto_id',
          variables: [Variable<String>(colportorId)],
          readsFrom: _tablas,
        )
        .get();
    return {for (final f in filas) f.read<String>('producto_id'): f.read<int>('unidades')};
  }

  /// `producto → cuándo` fue el último pedido autorizado o recibido que lo incluyó.
  Future<Map<String, DateTime>> _ultimoPedido(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT i.producto_id AS producto_id, MAX(p.fecha_pedido) AS cuando '
          'FROM pedido_item i JOIN pedido_casa_editora p ON p.id = i.pedido_id '
          'WHERE p.colportor_id = ?1 AND p.deleted_at IS NULL AND i.deleted_at IS NULL '
          "AND p.estado IN ('AUTORIZADO', 'DESPACHADO', 'RECIBIDO') GROUP BY i.producto_id",
          variables: [Variable<String>(colportorId)],
          readsFrom: _tablas,
        )
        .get();
    return {
      for (final f in filas)
        f.read<String>('producto_id'): DateTime.fromMillisecondsSinceEpoch(
          f.read<int>('cuando'),
          isUtc: true,
        ),
    };
  }

  /// El último ajuste de hoy (día de Montevideo) de cada producto.
  Future<Map<String, AjusteDeHoy>> _ajustesDeHoy(String colportorId) async {
    final hoy = ReglasDeVenta.diaDeMontevideo(_ahora().toUtc());
    final filas =
        await (_db.select(_db.movimientosStock)
              ..where(
                (m) =>
                    m.usuarioId.equals(colportorId) &
                    m.deletedAt.isNull() &
                    m.tipo.isIn(['AJUSTE_ENTRADA', 'AJUSTE_SALIDA']),
              )
              ..orderBy([(m) => OrderingTerm.desc(m.createdAt), (m) => OrderingTerm.desc(m.id)]))
            .get();
    // Un ajuste que el servidor rechazó no pasó: no se dice «Ajustaste hoy».
    final rechazados = await _idsConAltaEn(
      [for (final m in filas) m.id],
      const [EstadoJob.invalid],
    );
    final porProducto = <String, AjusteDeHoy>{};
    for (final m in filas) {
      if (porProducto.containsKey(m.productoId) || rechazados.contains(m.id)) continue;
      final cuando = (m.fecha ?? m.createdAt).toUtc();
      if (ReglasDeVenta.diaDeMontevideo(cuando) != hoy) continue;
      porProducto[m.productoId] = AjusteDeHoy(
        sentido: m.tipo == 'AJUSTE_ENTRADA' ? SentidoDeAjuste.entran : SentidoDeAjuste.salen,
        cantidad: m.cantidad,
        motivo: MotivoDeAjuste.desdeCodigo(m.motivo),
      );
    }
    return porProducto;
  }

  /// El historial de [productoId]: lo que bajó del servidor y lo que el teléfono hizo y todavía no subió, el
  /// más nuevo primero.
  Stream<List<MovimientoDeStock>> observarMovimientos(String colportorId, String productoId) =>
      _cambios(
        'cambio_de_movimientos',
      ).asyncMap((_) => _movimientos(colportorId, productoId)).distinct(_mismos);

  Future<List<MovimientoDeStock>> _movimientos(String colportorId, String productoId) async {
    final filas =
        await (_db.select(_db.movimientosStock)..where(
              (m) =>
                  m.usuarioId.equals(colportorId) &
                  m.productoId.equals(productoId) &
                  m.deletedAt.isNull(),
            ))
            .get();
    final ids = filas.map((m) => m.id).toList();
    final sinSubir = await _idsConAltaEn(ids, EstadoJob.sinAplicar);
    final rechazados = await _idsConAltaEn(ids, const [EstadoJob.invalid]);
    final talonarios = await _talonarios([
      for (final m in filas)
        if (m.entregaId != null) m.entregaId!,
    ]);
    final numeros = await _numerosDePedido([
      for (final m in filas)
        if (m.pedidoId != null) m.pedidoId!,
    ]);
    final nombres = await _nombresDeTransferencias(colportorId, [
      for (final m in filas)
        if (m.transferenciaId != null) m.transferenciaId!,
    ]);

    final movimientos = <MovimientoDeStock>[];
    for (final m in filas) {
      final clase = _claseDe(m.tipo);
      // Un tipo que esta versión no conoce suma, salvo que diga que es una salida: la cantidad es siempre positiva.
      final sale = m.tipo.startsWith('SALIDA_') || m.tipo == 'AJUSTE_SALIDA';
      movimientos.add(
        MovimientoDeStock(
          id: m.id,
          clase: clase,
          cuando: (m.fecha ?? m.createdAt).toUtc(),
          unidades: sale ? -m.cantidad : m.cantidad,
          contraparte: nombres[m.transferenciaId],
          talonario: talonarios[m.entregaId],
          numeroDePedido: numeros[m.pedidoId],
          motivo: MotivoDeAjuste.desdeCodigo(m.motivo),
          loCargoElla: m.createdBy == null || m.createdBy == colportorId,
          autorizada: m.transferenciaId != null,
          sinSubir: sinSubir.contains(m.id),
          rechazado: rechazados.contains(m.id) && !sinSubir.contains(m.id),
        ),
      );
    }

    final sinReflejar = await _sinReflejar.leer(colportorId);
    for (final e in sinReflejar.efectos) {
      if (e.productoId != productoId) continue;
      movimientos.add(
        MovimientoDeStock(
          id: 'sin-subir-${e.id}',
          clase: e.esEntrega
              ? ClaseDeMovimiento.entrega
              : (e.unidades > 0 ? ClaseDeMovimiento.devolucion : ClaseDeMovimiento.misionero),
          cuando: e.cuando,
          unidades: e.unidades,
          talonario: e.talonario,
          sinSubir: true,
        ),
      );
    }
    final recibido = sinReflejar.porProducto[productoId]?.recibido ?? 0;
    if (recibido != 0) {
      movimientos.add(
        MovimientoDeStock(
          id: 'sin-subir-recibido-$productoId',
          clase: ClaseDeMovimiento.pedidoRecibido,
          cuando: _ahora().toUtc(),
          unidades: recibido,
          sinSubir: true,
        ),
      );
    }
    movimientos.sort((a, b) {
      final porFecha = b.cuando.compareTo(a.cuando);
      return porFecha != 0 ? porFecha : b.id.compareTo(a.id);
    });
    return movimientos;
  }

  static ClaseDeMovimiento _claseDe(String tipo) => switch (tipo) {
    'SALIDA_ENTREGA' => ClaseDeMovimiento.entrega,
    'ENTRADA_ENTREGA_ANULADA' => ClaseDeMovimiento.entregaAnulada,
    'ENTRADA_ENTREGA_CORREGIDA' => ClaseDeMovimiento.entregaCorregida,
    'SALIDA_TRANSFERENCIA' => ClaseDeMovimiento.transferenciaQueSale,
    'ENTRADA_TRANSFERENCIA' => ClaseDeMovimiento.transferenciaQueEntra,
    'AJUSTE_ENTRADA' || 'AJUSTE_SALIDA' => ClaseDeMovimiento.ajuste,
    'ENTRADA_PEDIDO' => ClaseDeMovimiento.pedidoRecibido,
    'ENTRADA_DEVOLUCION' => ClaseDeMovimiento.devolucion,
    'SALIDA_DEVOLUCION_ANULADA' => ClaseDeMovimiento.devolucionAnulada,
    'SALIDA_MISIONERO' => ClaseDeMovimiento.misionero,
    'ENTRADA_MISIONERO_ANULADO' => ClaseDeMovimiento.misioneroAnulado,
    _ => ClaseDeMovimiento.otro,
  };

  static const _porConsulta = 400;

  /// Los ids de [ids] cuyo alta tiene un job en alguno de [estados] (`sinAplicar`: todavía no salió del teléfono;
  /// `invalid`: el servidor no lo aceptó).
  Future<Set<String>> _idsConAltaEn(List<String> ids, List<String> estados) async {
    final encontrados = <String>{};
    for (var desde = 0; desde < ids.length; desde += _porConsulta) {
      final lote = ids.sublist(desde, math.min(desde + _porConsulta, ids.length));
      final filas = await _db
          .customSelect(
            'SELECT DISTINCT row_pk FROM sync_queue WHERE entity = ? AND op = ? '
            'AND state IN (${List.filled(estados.length, '?').join(',')}) '
            'AND row_pk IN (${List.filled(lote.length, '?').join(',')})',
            variables: [
              const Variable<String>('movimiento_stock'),
              const Variable<String>('insert'),
              for (final e in estados) Variable<String>(e),
              for (final id in lote) Variable<String>(id),
            ],
            readsFrom: {_db.syncQueue},
          )
          .get();
      encontrados.addAll(filas.map((f) => f.read<String>('row_pk')));
    }
    return encontrados;
  }

  Future<Map<String?, String>> _talonarios(List<String> entregaIds) async {
    if (entregaIds.isEmpty) return const {};
    final resultado = <String?, String>{};
    for (var desde = 0; desde < entregaIds.length; desde += _porConsulta) {
      final lote = entregaIds.sublist(desde, math.min(desde + _porConsulta, entregaIds.length));
      final filas = await _db
          .customSelect(
            'SELECT e.id AS id, v.numero_talonario AS talonario FROM entrega e '
            'JOIN venta v ON v.id = e.venta_id '
            'WHERE e.id IN (${List.filled(lote.length, '?').join(',')})',
            variables: [for (final id in lote) Variable<String>(id)],
            readsFrom: {_db.entregas, _db.ventas},
          )
          .get();
      for (final f in filas) {
        resultado[f.read<String>('id')] = f.read<String>('talonario');
      }
    }
    return resultado;
  }

  Future<Map<String?, int>> _numerosDePedido(List<String> pedidoIds) async {
    if (pedidoIds.isEmpty) return const {};
    final filas = await (_db.select(
      _db.pedidosCasaEditora,
    )..where((p) => p.id.isIn(pedidoIds))).get();
    return {
      for (final p in filas)
        if (p.numero != null) p.id: p.numero!,
    };
  }

  /// `transferencia → nombre de la otra punta`, si el teléfono lo sabe (`campania_companiero`).
  Future<Map<String?, String>> _nombresDeTransferencias(
    String colportorId,
    List<String> transferenciaIds,
  ) async {
    if (transferenciaIds.isEmpty) return const {};
    final transferencias = await (_db.select(
      _db.transferenciasStock,
    )..where((t) => t.id.isIn(transferenciaIds))).get();
    final otras = {
      for (final t in transferencias) t.id: t.origenId == colportorId ? t.destinoId : t.origenId,
    };
    if (otras.isEmpty) return const {};
    final personas = await (_db.select(
      _db.campaniaCompanieros,
    )..where((c) => c.usuarioId.isIn(otras.values.toSet().toList()) & c.deletedAt.isNull())).get();
    final nombres = <String, String>{};
    for (final p in personas) {
      final nombre = '${p.nombre} ${p.apellido}'.trim();
      if (nombre.isNotEmpty) nombres.putIfAbsent(p.usuarioId, () => nombre);
    }
    return {
      for (final e in otras.entries)
        if (nombres[e.value] != null) e.key: nombres[e.value]!,
    };
  }

  static bool _mismos<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
