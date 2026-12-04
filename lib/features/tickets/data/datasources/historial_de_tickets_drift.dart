import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/drift_sync_meta.dart';
import '../../../cobranzas/data/datasources/cobranza_local_data_source_drift.dart';
import '../../../cobranzas/domain/entities/cobranza.dart';
import '../../../depositos/data/datasources/deposito_local_data_source_drift.dart';
import '../../../jornada/domain/entities/acompaniante.dart';
import '../../domain/entities/item_del_historial.dart';
import '../../domain/entities/ticket.dart';
import '../../domain/repositories/historial_de_tickets_repository.dart';
import 'ticket_local_data_source_drift.dart';

/// Lee «Mis tickets» (vista 38B, HU-COB-009) de las tablas `deposito`, `ticket` y `ticket_foto_local`
/// de la DB cifrada, y de `sync_meta` la última bajada del servidor.
///
/// Una fila por **depósito vivo** (con su ticket, si lo lleva; el retiro por el coordinador no lo
/// lleva) y una por cada **ticket que ningún depósito nombra** (el de un cobro con tarjeta). La más
/// nueva primero; con la misma fecha, la que se cargó después. Todo sale del teléfono: sin conexión se
/// ve igual, con los estados de la última bajada.
final class HistorialDeTicketsDrift implements HistorialDeTicketsRepository {
  const HistorialDeTicketsDrift(this._db);

  final AppDatabase _db;

  Set<ResultSetImplementation<dynamic, dynamic>> get _tablas => {
    _db.depositos,
    _db.tickets,
    _db.ticketFotosLocales,
    _db.cobranzas,
    _db.campaniaCoordinadores,
    _db.syncMetas,
  };

  @override
  Stream<HistorialDeTickets> observar() => _db
      .customSelect('SELECT 1 AS cambio_del_historial_de_tickets', readsFrom: _tablas)
      .watch()
      .asyncMap((_) => leer());

  /// El historial de ahora.
  Future<HistorialDeTickets> leer() async {
    final depositos = _db.depositos;
    final tickets = _db.tickets;
    final fotos = _db.ticketFotosLocales;
    final cobros = _db.cobranzas;

    final deDepositos = await (_db.select(depositos)..where((d) => d.deletedAt.isNull())).join([
      leftOuterJoin(tickets, tickets.id.equalsExp(depositos.ticketId) & tickets.deletedAt.isNull()),
      leftOuterJoin(fotos, fotos.ticketId.equalsExp(depositos.ticketId)),
    ]).get();

    // Los tickets que ningún depósito (vivo o de baja) nombra.
    final nombrados = _db.selectOnly(depositos)
      ..addColumns([depositos.ticketId])
      ..where(depositos.ticketId.isNotNull());
    final sueltos =
        await (_db.select(
          tickets,
        )..where((t) => t.deletedAt.isNull() & t.id.isNotInQuery(nombrados))).join([
          leftOuterJoin(fotos, fotos.ticketId.equalsExp(tickets.id)),
          // El cobro vivo que tiene este ticket ligado: sin él no hay a qué cobro rehacerle el ticket.
          leftOuterJoin(
            cobros,
            cobros.ticketId.equalsExp(tickets.id) &
                cobros.deletedAt.isNull() &
                cobros.anuladoAt.isNull(),
          ),
        ]).get();

    // Los cobros que tienen ligado un ticket suelto pero ya no están vivos (anulados o de baja): ahí sí
    // «el cobro se anuló». Sin fila acá (y sin cobro vivo) el ticket quedó sin cobro porque el cobro ya se
    // ligó a un ticket nuevo o porque nunca estuvo ligado: no se le dice a la persona que se anuló.
    final idsSueltos = [for (final fila in sueltos) fila.readTable(tickets).id];
    final conCobroAnulado = idsSueltos.isEmpty
        ? const <String>{}
        : {
            for (final c
                in await (_db.select(cobros)..where(
                      (c) =>
                          c.ticketId.isIn(idsSueltos) &
                          (c.deletedAt.isNotNull() | c.anuladoAt.isNotNull()),
                    ))
                    .get())
              if (c.ticketId != null) c.ticketId!,
          };

    final depositosDeLaLista = [
      for (final fila in deDepositos)
        (
          deposito: DepositoLocalDataSourceDrift.aDeposito(fila.readTable(depositos)),
          ticket: _ticket(fila.readTableOrNull(tickets)),
          foto: _foto(fila.readTableOrNull(fotos)),
        ),
    ];
    final ticketsSueltos = [
      for (final fila in sueltos) TicketLocalDataSourceDrift.aTicket(fila.readTable(tickets)),
    ];
    // Quién validó (R7 de «Lista acomp.», #728): se busca en la lista de coordinadores de la campaña que
    // baja para «¿Quién te acompaña?». Sin ese id en la lista (o sin lista) no hay nombre.
    final nombres = await _nombresDeQuienValido({
      for (final d in depositosDeLaLista) ...[d.deposito.validadoPor, d.ticket?.revisadoPor],
      for (final t in ticketsSueltos) t.revisadoPor,
    });

    final items = <ItemDelHistorial>[
      for (final d in depositosDeLaLista)
        ItemDelHistorial.deDeposito(
          d.deposito,
          ticket: d.ticket,
          foto: d.foto,
          nombresDeCoordinadores: nombres,
        ),
      for (final (i, fila) in sueltos.indexed)
        ItemDelHistorial.deTicket(
          ticketsSueltos[i],
          nombresDeCoordinadores: nombres,
          foto: _foto(fila.readTableOrNull(fotos)),
          cobroId: fila.readTableOrNull(cobros)?.id,
          cobroAnulado:
              fila.readTableOrNull(cobros) == null &&
              conCobroAnulado.contains(fila.readTable(tickets).id),
        ),
    ];
    // La más nueva primero; con la misma fecha, el id más alto (los ids son UUID v7: crecen con el tiempo).
    items.sort((a, b) {
      final porFecha = b.fecha.compareTo(a.fecha);
      return porFecha != 0 ? porFecha : b.id.compareTo(a.id);
    });
    final bajadoEn = (await DriftSyncMeta(_db).read()).lastPullAt;
    return HistorialDeTickets(items: items, bajadoEn: bajadoEn);
  }

  /// `usuario_id` → «nombre apellido» de los coordinadores de [ids] que el teléfono tiene en
  /// `campania_coordinador` (filas vivas). No filtra a los que `sync_fuera_del_area` marca: dejar de contar
  /// para «¿Quién te acompaña?» no cambia quién validó un ticket.
  Future<Map<String, String>> _nombresDeQuienValido(Iterable<String?> ids) async {
    final buscados = {for (final id in ids) ?id};
    if (buscados.isEmpty) return const {};
    final filas =
        await (_db.select(_db.campaniaCoordinadores)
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

  @override
  Future<Cobranza?> cobroConTarjeta(String cobroId) async {
    final fila =
        await (_db.select(_db.cobranzas)
              ..where((c) => c.id.equals(cobroId) & c.deletedAt.isNull() & c.anuladoAt.isNull()))
            .getSingleOrNull();
    return fila == null ? null : CobranzaLocalDataSourceDrift.aEntidad(fila);
  }

  static Ticket? _ticket(TicketFila? fila) =>
      fila == null ? null : TicketLocalDataSourceDrift.aTicket(fila);

  static FotoLocalDeTicket? _foto(TicketFotoLocalFila? fila) =>
      fila == null ? null : TicketLocalDataSourceDrift.aFoto(fila);
}
