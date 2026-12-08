import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/domain/entities/auditoria.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../domain/entities/pedido.dart';
import '../../domain/repositories/llegada_tardia_del_pedido_repository.dart';
import '../../domain/repositories/recepcion_del_pedido_repository.dart';
import '../models/pedido_model.dart';
import 'llegadas_tardias_en_la_cola.dart';

/// La persistencia no dejó cancelar el pedido: no es de quien cancela, ya no está por autorizar o no existe.
/// El repositorio la traduce a `FailurePedidoNoCancelable`.
final class PedidoNoCancelableException implements Exception {
  const PedidoNoCancelableException();

  @override
  String toString() => 'PedidoNoCancelableException';
}

/// La persistencia no dejó confirmar lo recibido: el pedido no es de quien confirma, no existe, ya no está
/// despachado, las líneas no son las suyas, una cantidad es negativa o pasa de lo despachado, o no llegó
/// nada. El repositorio la traduce a `FailureRecepcionInvalida`.
final class RecepcionNoPermitidaException implements Exception {
  const RecepcionNoPermitidaException();

  @override
  String toString() => 'RecepcionNoPermitidaException';
}

/// Lee y escribe los pedidos en `pedido_casa_editora` y `pedido_item` de la DB cifrada.
///
/// Cada escritura es **una transacción de Drift** (contrato-sync-engine §3: [EncoladorSync] se llama adentro,
/// así que si falla se revierte todo): el pedido, sus líneas y los jobs de sync. El pedido se encola **antes**
/// que sus líneas, que es el orden en que suben (una línea antes que su pedido vuelve `42501`).
///
/// **Lo que el servidor rechazó** (#748): un pedido cuya alta quedó `INVALID` en `sync_queue` y que nunca
/// llegó (sin número) se lee como [EstadoDelPedido.noSeEnvio], con la causa del código del rechazo. La cola
/// no se toca: si se reintenta y el servidor lo acepta, el pedido vuelve a «por autorizar» solo.
///
/// **Lo mismo con la confirmación de lo recibido** (#805): un pedido que el teléfono tiene `RECIBIDO` y cuyo
/// último `update` quedó `INVALID` se lee como [EstadoDelPedido.noSePudoConfirmar], con la causa del código
/// (`RC001` a `RC004`, `42501`). La cola no se toca y el stock deja de sumar lo que el servidor no aceptó. Si
/// el pull trae el pedido en su estado de verdad, manda el servidor.
///
/// **Lo que llegó tarde** (#823, «Llegó tarde»): la confirmación de lo que llegó después de la primera
/// recepción no escribe la línea (es un espejo del servidor); encola el total y la línea se lee con él
/// ([LlegadasTardiasEnLaCola]) hasta que baja del servidor. Un rechazo deja la línea como la tiene el servidor.
///
/// **Sin esperar a que suba la primera recepción** (#835): si la línea se contó en este teléfono y el servidor
/// todavía no devolvió `falta_llegar`, lo que falta llegar se calcula acá igual que lo calcula el servidor
/// (despachado − recibido − llegado tarde), y la segunda confirmación se encola detrás de la primera: suben en
/// ese orden (`columnasQueNoSeFunden` de `pedido_item`).
final class PedidoLocalDataSourceDrift {
  PedidoLocalDataSourceDrift(this._db, {required this._encolador});

  final AppDatabase _db;
  final EncoladorSync _encolador;

  /// Ver [PedidoRepository.enviar].
  Future<PedidoEnviado> enviar(Pedido pedido) => _db.transaction(() async {
    final existente = await (_db.select(
      _db.pedidosCasaEditora,
    )..where((p) => p.id.equals(pedido.id))).getSingleOrNull();
    if (existente != null) {
      // Un segundo toque o un reintento con el mismo id: no se escribe nada y la respuesta dice lo mismo.
      return PedidoEnviado(pedido: await _leer(existente), yaEstaba: true);
    }
    await _db
        .into(_db.pedidosCasaEditora)
        .insert(
          PedidosCasaEditoraCompanion.insert(
            id: pedido.id,
            colportorId: pedido.colportorId,
            fechaPedido: pedido.fecha,
            estado: pedido.estado.codigo,
            montoTotal: Value(pedido.montoCentavos),
            excedeLimite: Value(pedido.excedeLimite),
            createdAt: pedido.auditoria.createdAt,
            updatedAt: pedido.auditoria.updatedAt,
            createdBy: Value(pedido.auditoria.createdBy),
          ),
        );
    await _encolador.encolar(
      'pedido_casa_editora',
      OperacionSync.insert,
      PedidoModel.encabezadoAJson(pedido.id, pedido.estado, pedido.auditoria),
    );
    for (final l in pedido.lineas) {
      await _db
          .into(_db.pedidoItems)
          .insert(
            PedidoItemsCompanion.insert(
              id: l.id,
              pedidoId: pedido.id,
              productoId: l.productoId,
              cantidad: l.cantidad,
              precioUnitario: Value(l.precioUnitarioCentavos),
              createdAt: pedido.auditoria.createdAt,
              updatedAt: pedido.auditoria.updatedAt,
              createdBy: Value(pedido.auditoria.createdBy),
            ),
          );
      await _encolador.encolar(
        'pedido_item',
        OperacionSync.insert,
        PedidoModel.lineaAJson(l, pedido.id, pedido.auditoria),
      );
    }
    return PedidoEnviado(pedido: pedido);
  });

  /// Ver [PedidoRepository.cancelar]. Lanza [PedidoNoCancelableException] si no se puede.
  Future<Pedido> cancelar({
    required String id,
    required String colportorId,
    required DateTime ahora,
  }) => _db.transaction(() async {
    final fila = await (_db.select(
      _db.pedidosCasaEditora,
    )..where((p) => p.id.equals(id) & p.deletedAt.isNull())).getSingleOrNull();
    if (fila == null || fila.colportorId != colportorId) {
      throw const PedidoNoCancelableException();
    }
    final actual = await _leer(fila);
    // Ya cancelado: un segundo toque o un reintento responde lo mismo sin escribir nada.
    if (actual.estado == EstadoDelPedido.cancelado) return actual;
    if (!actual.estado.sePuedeCancelar) throw const PedidoNoCancelableException();
    await (_db.update(_db.pedidosCasaEditora)..where((p) => p.id.equals(id))).write(
      PedidosCasaEditoraCompanion(
        estado: Value(EstadoDelPedido.cancelado.codigo),
        updatedAt: Value(ahora),
      ),
    );
    final auditoria = Auditoria(
      createdAt: actual.auditoria.createdAt,
      updatedAt: ahora,
      createdBy: actual.auditoria.createdBy,
      deletedAt: actual.auditoria.deletedAt,
      syncVersion: actual.auditoria.syncVersion,
    );
    await _encolador.encolar(
      'pedido_casa_editora',
      OperacionSync.update,
      PedidoModel.encabezadoAJson(id, EstadoDelPedido.cancelado, auditoria),
    );
    return Pedido(
      id: actual.id,
      colportorId: actual.colportorId,
      estado: EstadoDelPedido.cancelado,
      lineas: actual.lineas,
      fecha: actual.fecha,
      montoCentavos: actual.montoCentavos,
      excedeLimite: actual.excedeLimite,
      montoAutorizadoCentavos: actual.montoAutorizadoCentavos,
      motivoRechazo: actual.motivoRechazo,
      numero: actual.numero,
      despachadoEn: actual.despachadoEn,
      auditoria: auditoria,
    );
  });

  /// Ver [RecepcionDelPedidoRepository.confirmar]. Lanza [RecepcionNoPermitidaException] si no se puede.
  ///
  /// Todo en **una transacción**: la cantidad de cada línea, el paso del pedido a `RECIBIDO` y los jobs de sync,
  /// que se encolan **las líneas primero y el pedido al final** (el servidor, al pasar a `RECIBIDO`, exige todas
  /// las líneas contadas: backend-supabase 0216, `RC002`). Se valida contra lo que hay en la base en este
  /// momento, no contra lo que la pantalla leyó al tocar. El stock del teléfono no se escribe: lo recibido se
  /// ve sumado mientras el job no subió (`RecibidoSinConfirmarDelServidor`) y el stock del servidor baja en el
  /// pull.
  Future<Pedido> confirmarRecepcion(
    RecepcionDelPedido recepcion, {
    required DateTime ahora,
  }) => _db.transaction(() async {
    final fila = await (_db.select(
      _db.pedidosCasaEditora,
    )..where((p) => p.id.equals(recepcion.pedidoId) & p.deletedAt.isNull())).getSingleOrNull();
    if (fila == null || fila.colportorId != recepcion.colportorId) {
      throw const RecepcionNoPermitidaException();
    }
    final actual = await _leer(fila);
    // Ya recibido: un segundo toque o un reintento responde lo que había, sin escribir ni encolar nada.
    if (actual.estado == EstadoDelPedido.recibido) return actual;
    // Despachado, o con la confirmación rechazada por algo que ella corrige (#812): en ese caso la fila ya
    // está `RECIBIDO` y el job rechazado queda en la cola; se encola otro con la hora de ahora y, de las
    // líneas, solo las que el servidor no aceptó.
    if (!actual.sePuedeConfirmar) throw const RecepcionNoPermitidaException();
    final cuenta = recepcion.recibidoPorLinea;
    final lineas = actual.lineas;
    final valida =
        lineas.isNotEmpty &&
        cuenta.length == lineas.length &&
        lineas.every((l) {
          final n = cuenta[l.id];
          // Una línea que el servidor ya aceptó no se cambia: volver a confirmarla con otra cantidad vuelve
          // `42501` y el teléfono quedaría con lo nuevo y el servidor con lo viejo (#812).
          return n != null &&
              n >= 0 &&
              n <= l.cantidadVigente &&
              (!l.cantidadFirme || n == l.cantidadRecibida);
        }) &&
        cuenta.values.any((n) => n > 0);
    if (!valida) throw const RecepcionNoPermitidaException();

    final filasDeLineas = await (_db.select(
      _db.pedidoItems,
    )..where((l) => l.pedidoId.equals(actual.id) & l.deletedAt.isNull())).get();
    final porId = {for (final f in filasDeLineas) f.id: f};
    // Al volver a confirmar solo se escriben y se encolan las líneas que el servidor no aceptó; las firmes
    // quedan como están (#812). En un pedido despachado ninguna lo es.
    final aEscribir = [
      for (final l in lineas)
        if (!l.cantidadFirme) l,
    ];
    for (final l in aEscribir) {
      final f = porId[l.id];
      if (f == null) throw const RecepcionNoPermitidaException();
      await (_db.update(_db.pedidoItems)..where((i) => i.id.equals(l.id))).write(
        PedidoItemsCompanion(cantidadRecibida: Value(cuenta[l.id]), updatedAt: Value(ahora)),
      );
    }
    await (_db.update(_db.pedidosCasaEditora)..where((p) => p.id.equals(actual.id))).write(
      PedidosCasaEditoraCompanion(
        estado: Value(EstadoDelPedido.recibido.codigo),
        // La hora de este teléfono: es la que sube y la que dice «Recibido hoy 14:40», suba cuando suba.
        recibidoEn: Value(ahora),
        updatedAt: Value(ahora),
      ),
    );

    // Las líneas ANTES que el pedido: es el orden de la cola y, por lo tanto, el del lote.
    for (final l in aEscribir) {
      final f = porId[l.id]!;
      await _encolador.encolar(
        'pedido_item',
        OperacionSync.update,
        PedidoModel.recepcionDeLineaAJson(
          l.id,
          cuenta[l.id]!,
          Auditoria(
            createdAt: f.createdAt,
            updatedAt: ahora,
            createdBy: f.createdBy,
            deletedAt: f.deletedAt,
            syncVersion: f.syncVersion,
          ),
        ),
      );
    }
    final auditoria = Auditoria(
      createdAt: actual.auditoria.createdAt,
      updatedAt: ahora,
      createdBy: actual.auditoria.createdBy,
      deletedAt: actual.auditoria.deletedAt,
      syncVersion: actual.auditoria.syncVersion,
    );
    await _encolador.encolar(
      'pedido_casa_editora',
      OperacionSync.update,
      PedidoModel.recepcionDelPedidoAJson(actual.id, ahora, auditoria),
    );
    return Pedido(
      id: actual.id,
      colportorId: actual.colportorId,
      estado: EstadoDelPedido.recibido,
      lineas: [
        for (final l in lineas)
          LineaDelPedido(
            id: l.id,
            productoId: l.productoId,
            cantidad: l.cantidad,
            cantidadAutorizada: l.cantidadAutorizada,
            precioUnitarioCentavos: l.precioUnitarioCentavos,
            cantidadRecibida: cuenta[l.id],
            // Lo que falta llegar, como lo diría el servidor (#835): lo despachado menos lo contado.
            faltaLlegar: l.cantidadVigente > cuenta[l.id]! ? l.cantidadVigente - cuenta[l.id]! : 0,
          ),
      ],
      fecha: actual.fecha,
      montoCentavos: actual.montoCentavos,
      excedeLimite: actual.excedeLimite,
      montoAutorizadoCentavos: actual.montoAutorizadoCentavos,
      motivoRechazo: actual.motivoRechazo,
      numero: actual.numero,
      despachadoEn: actual.despachadoEn,
      recibidoEn: ahora,
      auditoria: auditoria,
    );
  });

  /// Ver [LlegadaTardiaDelPedidoRepository.confirmar]. Lanza [RecepcionNoPermitidaException] si no se puede.
  ///
  /// Todo en **una transacción**: se valida contra lo que hay en la base en este momento (la dueña, el pedido
  /// recibido, cada línea de 0 a lo que le falta llegar y algo que haya llegado) y se encola, por cada línea
  /// que llegó, un `update` con el **total** llegado tarde y la hora de este teléfono. El pedido no se vuelve a
  /// subir. La línea no se escribe: el total y lo que falta se leen de la cola hasta que el servidor los baja,
  /// y el stock del teléfono suma lo que llegó mientras el job no subió (`RecibidoSinConfirmarDelServidor`).
  Future<Pedido> confirmarLlegadaTardia(
    LlegadaTardiaDelPedido llegada, {
    required DateTime ahora,
  }) => _db.transaction(() async {
    final fila = await (_db.select(
      _db.pedidosCasaEditora,
    )..where((p) => p.id.equals(llegada.pedidoId) & p.deletedAt.isNull())).getSingleOrNull();
    if (fila == null || fila.colportorId != llegada.colportorId) {
      throw const RecepcionNoPermitidaException();
    }
    final actual = await _leer(fila);
    if (actual.estado != EstadoDelPedido.recibido || !actual.sePuedeConfirmarLoQueLlego) {
      throw const RecepcionNoPermitidaException();
    }
    final llego = llegada.llegoPorLinea;
    final porLlegar = {for (final l in actual.lineasPorLlegar) l.id: l};
    final valida =
        llego.length == porLlegar.length &&
        llego.entries.every((e) {
          final linea = porLlegar[e.key];
          return linea != null && e.value >= 0 && e.value <= linea.faltaLlegar;
        }) &&
        llego.values.any((n) => n > 0);
    if (!valida) throw const RecepcionNoPermitidaException();

    final filasDeLineas = await (_db.select(
      _db.pedidoItems,
    )..where((l) => l.pedidoId.equals(actual.id) & l.deletedAt.isNull())).get();
    final porId = {for (final f in filasDeLineas) f.id: f};
    for (final e in llego.entries) {
      if (e.value == 0) continue;
      final f = porId[e.key];
      if (f == null) throw const RecepcionNoPermitidaException();
      await _encolador.encolar(
        'pedido_item',
        OperacionSync.update,
        PedidoModel.llegadaTardiaDeLineaAJson(
          e.key,
          porLlegar[e.key]!.cantidadRecibidaTarde + e.value,
          ahora,
          Auditoria(
            createdAt: f.createdAt,
            updatedAt: ahora,
            createdBy: f.createdBy,
            deletedAt: f.deletedAt,
            syncVersion: f.syncVersion,
          ),
        ),
      );
    }
    return _leer(fila);
  });

  /// Ver [PedidoRepository.observar].
  Stream<List<Pedido>> observar(String colportorId) {
    final consulta = _db.customSelect(
      'SELECT 1 AS cambio_de_pedidos FROM pedido_casa_editora '
      'UNION ALL SELECT 1 FROM pedido_item '
      'UNION ALL SELECT 1 FROM sync_queue',
      readsFrom: {_db.pedidosCasaEditora, _db.pedidoItems, _db.syncQueue},
    );
    // Cada cambio de estas tablas vuelve a leer todo: son pocas filas. La cola de sync cambia con cada
    // operación de la app, así que solo se emite cuando la lista de pedidos cambió de verdad.
    return consulta.watch().asyncMap((_) => _leerDe(colportorId)).distinct(_mismosPedidos);
  }

  static bool _mismosPedidos(List<Pedido> a, List<Pedido> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<List<Pedido>> _leerDe(String colportorId) => _db.transaction(() async {
    final filas =
        await (_db.select(_db.pedidosCasaEditora)..where(
              (p) =>
                  p.colportorId.equals(colportorId) &
                  p.deletedAt.isNull() &
                  // Un borrador no se muestra: el teléfono nunca lo crea.
                  p.estado.isNotValue('BORRADOR'),
            ))
            .get();
    final leidas = await _lineasDe([for (final f in filas) f.id]);
    final lineas = leidas.lineas;
    final ids = [for (final f in filas) f.id];
    final rechazos = await _rechazosDe(ids);
    final noConfirmados = await _confirmacionesRechazadasDe(filas);
    final lineasRechazadas = await _lineasRechazadasDe([
      for (final ls in lineas.values)
        for (final l in ls) l.id,
    ]);
    final todos = [
      for (final f in filas)
        _aPedido(
          f,
          lineas[f.id] ?? const [],
          rechazos[f.id],
          noConfirmados[f.id],
          lineasRechazadas,
          leidas.rechazosDeLaLlegada[f.id],
        ),
    ];
    // El más nuevo primero; el que todavía no subió se ordena por la hora de este teléfono.
    todos.sort((a, b) {
      final porFecha = b.fecha.compareTo(a.fecha);
      return porFecha != 0 ? porFecha : b.id.compareTo(a.id);
    });
    return todos;
  });

  Future<Pedido> _leer(PedidoCasaEditoraFila fila) async {
    final leidas = await _lineasDe([fila.id]);
    final lineas = leidas.lineas;
    final rechazos = await _rechazosDe([fila.id]);
    final noConfirmados = await _confirmacionesRechazadasDe([fila]);
    final lineasRechazadas = await _lineasRechazadasDe([
      for (final l in lineas[fila.id] ?? const <LineaDelPedido>[]) l.id,
    ]);
    return _aPedido(
      fila,
      lineas[fila.id] ?? const [],
      rechazos[fila.id],
      noConfirmados[fila.id],
      lineasRechazadas,
      leidas.rechazosDeLaLlegada[fila.id],
    );
  }

  /// Los pedidos de [ids] cuyo alta el servidor rechazó (`INVALID` en la cola), con el código del rechazo.
  /// Solo el alta del pedido: lo que rechaza una línea de un pedido que sí llegó no lo marca (queda para
  /// una decisión).
  Future<Map<String, String>> _rechazosDe(List<String> ids) async {
    if (ids.isEmpty) return const {};
    final filas =
        await (_db.select(_db.syncQueue)
              ..where(
                (q) =>
                    q.entity.equals('pedido_casa_editora') &
                    q.op.equals(OperacionSync.insert.name) &
                    q.state.equals(EstadoJob.invalid) &
                    q.rowPk.isIn(ids),
              )
              // Si hubiera más de uno, vale el más nuevo.
              ..orderBy([(q) => OrderingTerm.asc(q.createdAt), (q) => OrderingTerm.asc(q.id)]))
            .get();
    return {for (final q in filas) q.rowPk!: q.code};
  }

  /// Los pedidos de [ids] cuya última modificación pendiente de subir (el `update` más nuevo de la cola) el
  /// servidor rechazó (`INVALID`), con el código del rechazo. Solo cuenta el último: si la colportora volvió a
  /// confirmar y ese job está por subir, ya no hay rechazo que mostrar.
  ///
  /// **Un rechazo viejo no vale si el servidor se movió después**: «ya figura recibido» (`RC001`) o «ya
  /// estaba confirmado» (`42501`) rechazan la confirmación porque el servidor ya tiene el pedido recibido, y
  /// el pull lo trae `RECIBIDO` (un job `INVALID` no frena el pull). Para distinguirlo se compara la
  /// `sync_version` que el teléfono tenía al confirmar (va en el payload del job) con la de la fila: si la
  /// fila trae una mayor, el servidor la cambió después y el rechazo ya no es del pedido que se ve. Un
  /// payload sin esa versión, o ilegible, se toma como rechazo vigente: ante la duda se avisa.
  Future<Map<String, String>> _confirmacionesRechazadasDe(
    List<PedidoCasaEditoraFila> pedidos,
  ) async {
    if (pedidos.isEmpty) return const {};
    final ids = [for (final p in pedidos) p.id];
    final versiones = {for (final p in pedidos) p.id: p.syncVersion};
    final filas =
        await (_db.select(_db.syncQueue)
              ..where(
                (q) =>
                    q.entity.equals('pedido_casa_editora') &
                    q.op.equals(OperacionSync.update.name) &
                    q.rowPk.isIn(ids),
              )
              ..orderBy([(q) => OrderingTerm.asc(q.createdAt), (q) => OrderingTerm.asc(q.id)]))
            .get();
    // El orden es de más viejo a más nuevo: el último de cada pedido pisa a los anteriores.
    final ultimo = <String, SyncQueueFila>{for (final q in filas) q.rowPk!: q};
    return {
      for (final e in ultimo.entries)
        if (e.value.state == EstadoJob.invalid && !_servidorSeMovio(e.value, versiones[e.key]!))
          e.key: e.value.code,
    };
  }

  /// Las líneas de [ids] cuyo último `update` en la cola (lo recibido de la línea) el servidor rechazó
  /// (`INVALID`), con el código. Es de donde sale `RC003` (#812): el servidor lo levanta sobre la **línea** que
  /// pasa de lo despachado, y el pedido, que sube después, vuelve `RC002` porque esa línea quedó sin contar.
  /// Una línea cuyo último job no está `INVALID` ya la aceptó el servidor (o está por subir).
  Future<Map<String, String>> _lineasRechazadasDe(List<String> ids) async {
    if (ids.isEmpty) return const {};
    final filas =
        await (_db.select(_db.syncQueue)
              ..where(
                (q) =>
                    q.entity.equals('pedido_item') &
                    q.op.equals(OperacionSync.update.name) &
                    q.rowPk.isIn(ids) &
                    // Lo que llegó tarde (#823) tiene su propio rechazo: no es el de lo recibido.
                    q.payload.like('%"${LlegadasTardiasEnLaCola.columna}"%').not(),
              )
              ..orderBy([(q) => OrderingTerm.asc(q.createdAt), (q) => OrderingTerm.asc(q.id)]))
            .get();
    final ultimo = <String, SyncQueueFila>{for (final q in filas) q.rowPk!: q};
    return {
      for (final e in ultimo.entries)
        if (e.value.state == EstadoJob.invalid) e.key: e.value.code,
    };
  }

  /// La fila trae una `sync_version` mayor que la del payload del [job] rechazado.
  static bool _servidorSeMovio(SyncQueueFila job, int versionDeLaFila) {
    try {
      final payload = jsonDecode(job.payload);
      final version = payload is Map<String, Object?> ? payload['sync_version'] : null;
      return version is num && versionDeLaFila > version.toInt();
    } on FormatException {
      return false;
    }
  }

  /// Las líneas de los pedidos [ids] y, por pedido, el código del rechazo de lo que llegó tarde si el servidor
  /// no lo aceptó (#823). Lo que llegó tarde y lo que falta llegar de cada línea sale de lo que bajó del
  /// servidor y de lo que está en la cola ([LlegadasTardiasEnLaCola]).
  Future<({Map<String, List<LineaDelPedido>> lineas, Map<String, String> rechazosDeLaLlegada})>
  _lineasDe(List<String> ids) async {
    if (ids.isEmpty) {
      return (
        lineas: const <String, List<LineaDelPedido>>{},
        rechazosDeLaLlegada: const <String, String>{},
      );
    }
    final filas =
        await (_db.select(_db.pedidoItems)
              ..where((l) => l.pedidoId.isIn(ids) & l.deletedAt.isNull())
              ..orderBy([(l) => OrderingTerm.asc(l.createdAt), (l) => OrderingTerm.asc(l.id)]))
            .get();
    final trabajos = await LlegadasTardiasEnLaCola.de(_db, [for (final l in filas) l.id]);
    final porPedido = <String, List<LineaDelPedido>>{};
    final rechazos = <String, String>{};
    for (final l in filas) {
      final jobs = trabajos[l.id] ?? const <LlegadaTardiaEnLaCola>[];
      final delServidor = l.cantidadRecibidaTarde ?? 0;
      final total = LlegadasTardiasEnLaCola.totalVigente(delServidor, jobs);
      // Lo que falta llegar es lo que dice el servidor menos lo que ya se confirmó acá y todavía no bajó.
      final falta = _loQueDiceElServidor(l, delServidor) - (total - delServidor);
      (porPedido[l.pedidoId] ??= []).add(
        LineaDelPedido(
          id: l.id,
          productoId: l.productoId,
          cantidad: l.cantidad,
          cantidadAutorizada: l.cantidadAutorizada,
          precioUnitarioCentavos: l.precioUnitario,
          cantidadRecibida: l.cantidadRecibida,
          cantidadRecibidaTarde: total,
          faltaLlegar: falta < 0 ? 0 : falta,
        ),
      );
      final rechazo = LlegadasTardiasEnLaCola.rechazoVigente(delServidor, jobs);
      if (rechazo != null) rechazos[l.pedidoId] = rechazo.codigo;
    }
    return (lineas: porPedido, rechazosDeLaLlegada: rechazos);
  }

  /// Lo que falta llegar de la línea según el servidor: lo que trae `falta_llegar`. Si todavía no lo trae porque
  /// la primera recepción de esta línea se contó en este teléfono y no subió (#835), el
  /// teléfono lo calcula como el servidor (backend-supabase 0217): lo despachado menos lo recibido y menos lo
  /// que llegó tarde y ya bajó, sin pasar de cero. Una línea sin contar no tiene nada por llegar.
  static int _loQueDiceElServidor(PedidoItemFila l, int llegadoTardeSegunElServidor) {
    final delServidor = l.faltaLlegar;
    if (delServidor != null) return delServidor;
    final recibida = l.cantidadRecibida;
    if (recibida == null) return 0;
    final faltan = (l.cantidadAutorizada ?? l.cantidad) - recibida - llegadoTardeSegunElServidor;
    return faltan < 0 ? 0 : faltan;
  }

  static Pedido _aPedido(
    PedidoCasaEditoraFila f,
    List<LineaDelPedido> lineas,
    String? rechazo,
    String? rechazoDeLaConfirmacion,
    Map<String, String> lineasRechazadas,
    String? rechazoDeLaLlegada,
  ) {
    final estado = EstadoDelPedido.desdeCodigo(f.estado);
    // Solo un pedido que todavía espera su alta y que nunca llegó (sin número) puede no haberse enviado.
    final noSeEnvio = rechazo != null && estado == EstadoDelPedido.porAutorizar && f.numero == null;
    // Solo un pedido que el teléfono tiene recibido puede tener la confirmación rechazada: si el pull ya lo
    // trajo en otro estado, vale el del servidor.
    final noSePudoConfirmar = rechazoDeLaConfirmacion != null && estado == EstadoDelPedido.recibido;
    // `RC003` sale de la línea (el pedido vuelve `RC002` por consecuencia): si alguna línea lo trae, es la
    // causa de verdad. Las líneas que el servidor ya aceptó quedan firmes (#812).
    final codigoDeLaConfirmacion = noSePudoConfirmar
        ? (lineas.any((l) => lineasRechazadas[l.id] == 'RC003') ? 'RC003' : rechazoDeLaConfirmacion)
        : null;
    return _construir(
      f,
      noSePudoConfirmar
          ? [
              for (final l in lineas)
                LineaDelPedido(
                  id: l.id,
                  productoId: l.productoId,
                  cantidad: l.cantidad,
                  cantidadAutorizada: l.cantidadAutorizada,
                  precioUnitarioCentavos: l.precioUnitarioCentavos,
                  cantidadRecibida: l.cantidadRecibida,
                  cantidadFirme: l.cantidadRecibida != null && !lineasRechazadas.containsKey(l.id),
                ),
            ]
          : lineas,
      noSeEnvio
          ? EstadoDelPedido.noSeEnvio
          : noSePudoConfirmar
          ? EstadoDelPedido.noSePudoConfirmar
          : estado,
      noSeEnvio ? CausaDelRechazoAlEnviar.desdeCodigo(rechazo) : null,
      noSePudoConfirmar ? CausaDelRechazoAlConfirmar.desdeCodigo(codigoDeLaConfirmacion!) : null,
      estado == EstadoDelPedido.recibido && rechazoDeLaLlegada != null
          ? CausaDelRechazoDeLaLlegada.desdeCodigo(rechazoDeLaLlegada)
          : null,
    );
  }

  static Pedido _construir(
    PedidoCasaEditoraFila f,
    List<LineaDelPedido> lineas,
    EstadoDelPedido estado,
    CausaDelRechazoAlEnviar? rechazoAlEnviar,
    CausaDelRechazoAlConfirmar? rechazoAlConfirmar,
    CausaDelRechazoDeLaLlegada? rechazoDeLaLlegada,
  ) => Pedido(
    id: f.id,
    colportorId: f.colportorId,
    estado: estado,
    rechazoAlEnviar: rechazoAlEnviar,
    rechazoAlConfirmar: rechazoAlConfirmar,
    rechazoDeLaLlegada: rechazoDeLaLlegada,
    despachadoEn: f.despachadoEn,
    recibidoEn: f.recibidoEn,
    lineas: lineas,
    fecha: f.fechaPedido,
    montoCentavos: f.montoTotal,
    excedeLimite: f.excedeLimite,
    montoAutorizadoCentavos: f.montoAutorizado,
    motivoRechazo: f.motivoRechazo,
    numero: f.numero,
    auditoria: Auditoria(
      createdAt: f.createdAt,
      updatedAt: f.updatedAt,
      createdBy: f.createdBy,
      deletedAt: f.deletedAt,
      syncVersion: f.syncVersion,
    ),
  );
}
