// El nombre de quien validó (38B·03, #728, regla R7 de «Lista acomp.») contra las tablas reales: el
// `validado_por` del depósito (o el `revisado_por` del ticket) se busca en `campania_coordinador`, la
// misma lista que baja para «¿Quién te acompaña?». Sin tabla ni columna nueva.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/tickets/data/datasources/historial_de_tickets_drift.dart';
import 'package:colportores_mobile/features/tickets/data/datasources/ticket_local_data_source_drift.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../helpers/logger_mudo.dart';
import '../../../../helpers/tickets_falsos.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late TicketLocalDataSourceDrift local;
  late HistorialDeTicketsDrift historial;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    local = TicketLocalDataSourceDrift(db, encolador: EncoladorSyncEnMemoria());
    historial = HistorialDeTicketsDrift(db);
  });
  tearDown(() => db.close());

  Future<void> coordinador(
    String usuarioId, {
    String nombre = 'Marta',
    String apellido = 'Pérez',
    String campania = 'camp-1',
    DateTime? baja,
  }) => db
      .into(db.campaniaCoordinadores)
      .insert(
        CampaniaCoordinadoresCompanion.insert(
          id: 'cc-$campania-$usuarioId',
          campaniaId: campania,
          usuarioId: usuarioId,
          nombre: nombre,
          apellido: apellido,
          createdAt: ahoraTicket,
          updatedAt: ahoraTicket,
          deletedAt: Value(baja),
        ),
      );

  /// Un retiro por el coordinador validado por [validadoPor] (sin ticket del banco).
  Future<void> retiroValidado(String id, {String? validadoPor, bool validado = true}) => db
      .into(db.depositos)
      .insert(
        DepositosCompanion.insert(
          id: id,
          monto: 600000,
          fecha: DateTime.utc(2026, 10, 15, 15),
          destino: 'RETIRO_COORDINADOR',
          concepto: 'ALQUILER',
          createdAt: ahoraTicket,
          updatedAt: ahoraTicket,
          campaniaId: const Value('camp-1'),
          validadoEn: Value(validado ? DateTime.utc(2026, 10, 16, 15) : null),
          validadoPor: Value(validadoPor),
          syncVersion: const Value(3),
        ),
      );

  Future<ItemDelHistorial> item(String id) async =>
      (await historial.leer()).items.firstWhere((i) => i.id == id);

  test('el retiro validado por un coordinador de la lista dice su nombre y apellido', () async {
    await coordinador('u-marta');
    await retiroValidado('r-1', validadoPor: 'u-marta');

    final i = await item('r-1');

    expect(i.estado, EstadoDelItem.validado);
    expect(i.validadoPorNombre, 'Marta Pérez');
  });

  test('si quien validó no está en la lista no hay nombre (no se inventa)', () async {
    await coordinador('u-otra');
    await retiroValidado('r-1', validadoPor: 'u-marta');

    final i = await item('r-1');

    expect(i.estado, EstadoDelItem.validado);
    expect(i.validadoPorNombre, isNull);
  });

  test('si la lista todavía no bajó no hay nombre, y el detalle sigue diciendo la fecha', () async {
    await retiroValidado('r-1', validadoPor: 'u-marta');

    final i = await item('r-1');

    expect(i.estado, EstadoDelItem.validado);
    expect(i.validadoEn, DateTime.utc(2026, 10, 16, 15));
    expect(i.validadoPorNombre, isNull);
  });

  test('una validación sin `validado_por` (no bajó el dato) queda sin nombre', () async {
    await coordinador('u-marta');
    await retiroValidado('r-1');

    expect((await item('r-1')).validadoPorNombre, isNull);
  });

  test('un coordinador con la fila dada de baja no da nombre', () async {
    await coordinador('u-marta', baja: ahoraTicket);
    await retiroValidado('r-1', validadoPor: 'u-marta');

    expect((await item('r-1')).validadoPorNombre, isNull);
  });

  test(
    'un coordinador que dejó de contar para el acompañamiento sigue siendo quien validó',
    () async {
      await coordinador('u-marta');
      await db
          .into(db.syncFueraDelArea)
          .insert(
            SyncFueraDelAreaCompanion.insert(
              entidad: 'campania_coordinador',
              filaId: 'cc-camp-1-u-marta',
              confirmada: true,
            ),
          );
      await retiroValidado('r-1', validadoPor: 'u-marta');

      expect((await item('r-1')).validadoPorNombre, 'Marta Pérez');
    },
  );

  test('con el mismo coordinador en dos campañas el nombre sale una sola vez', () async {
    await coordinador('u-marta', campania: 'camp-1');
    await coordinador('u-marta', campania: 'camp-2');
    await retiroValidado('r-1', validadoPor: 'u-marta');

    expect((await item('r-1')).validadoPorNombre, 'Marta Pérez');
  });

  test('un perfil sin nombre ni apellido no da nombre; con uno solo, ese', () async {
    await coordinador('u-vacio', nombre: ' ', apellido: '');
    await coordinador('u-solo', nombre: 'Marta', apellido: '');
    await retiroValidado('r-1', validadoPor: 'u-vacio');
    await retiroValidado('r-2', validadoPor: 'u-solo');

    expect((await item('r-1')).validadoPorNombre, isNull);
    expect((await item('r-2')).validadoPorNombre, 'Marta');
  });

  test('un retiro que todavía no se validó no lleva nombre, aunque tenga el dato', () async {
    await coordinador('u-marta');
    await retiroValidado('r-1', validadoPor: 'u-marta', validado: false);

    final i = await item('r-1');

    expect(i.estado, isNot(EstadoDelItem.validado));
    expect(i.validadoPorNombre, isNull);
  });

  test('el ticket suelto validado (cobro con tarjeta) toma el nombre de `revisado_por`', () async {
    await coordinador('u-marta');
    await local.registrar(ticketDePrueba('t-1'), fotoLocalDePrueba('t-1'));
    await (db.update(db.tickets)..where((t) => t.id.equals('t-1'))).write(
      TicketsCompanion(
        estado: const Value('VALIDADO'),
        revisadoPor: const Value('u-marta'),
        revisadoEn: Value(DateTime.utc(2026, 10, 31, 15)),
        syncVersion: const Value(2),
      ),
    );

    final i = await item('t-1');

    expect(i.estado, EstadoDelItem.validado);
    expect(i.validadoPorNombre, 'Marta Pérez');
  });

  test('el historial se vuelve a leer cuando baja la lista de coordinadores', () async {
    await retiroValidado('r-1', validadoPor: 'u-marta');
    final lecturas = <String?>[];
    final suscripcion = historial.observar().listen(
      (h) => lecturas.add(h.items.single.validadoPorNombre),
    );
    addTearDown(suscripcion.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    await coordinador('u-marta');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(lecturas.first, isNull);
    expect(lecturas.last, 'Marta Pérez');
  });
}
