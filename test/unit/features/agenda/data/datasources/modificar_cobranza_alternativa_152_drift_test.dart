// HU-VIS-006 (#152): modificar una agenda con la ubicación alternativa de cobranza (la tarjeta «DÓNDE» de
// 23C·02) y verla en la hoja de la alternativa (vista 22D), contra las tablas reales (AppDatabase en
// memoria, mismos CHECK y mismas transacciones que en el dispositivo).
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/agenda/data/datasources/agenda_local_data_source.dart';
import 'package:colportores_mobile/features/agenda/data/datasources/agenda_local_data_source_drift.dart';
import 'package:colportores_mobile/features/agenda/data/repositories/consulta_agenda_repository_drift.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/cambios_de_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/motivo_rechazo_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/mapa/data/services/house_status_updater_drift.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../../helpers/campo_falsos.dart';
import '../../../../../helpers/logger_mudo.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late AgendaLocalDataSourceDrift local;

  final ahora = DateTime.utc(2026, 10, 23, 15);
  final cuando = DateTime.utc(2026, 10, 26, 15, 30);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    local = AgendaLocalDataSourceDrift(
      db,
      encolador: encolador,
      estadoDeLasCasas: HouseStatusUpdaterDrift(db, encolador: encolador),
    );
    // La casa de María (`ub-1` → `esp-1` → `ep-1`) y su trabajo, que es su alternativa de cobranza.
    await sembrarUbicacion(db, calle: 'Mataojo', numero: '2044');
    await sembrarEspacio(db);
    await sembrarVinculo(db, ubicacionCobranzaAltId: 'ub-alt');
    await sembrarUbicacion(db, id: 'ub-alt', tipo: 'NEGOCIO', calle: 'Av. Italia', numero: '2810');
  });
  tearDown(() => db.close());

  Future<String?> alternativaDe(String agendaId) async => (await (db.select(
    db.agendas,
  )..where((a) => a.id.equals(agendaId))).getSingle()).ubicacionAltId;

  CambiosDeAgenda cambios(
    String id, {
    TipoAgenda tipo = TipoAgenda.cobranza,
    bool cambiaLaAlternativa = false,
    String? ubicacionAltId,
    DateTime? fecha,
  }) => CambiosDeAgenda(
    agendaId: id,
    tipo: tipo,
    fechaProgramada: fecha ?? cuando,
    idNota: 'nota-1',
    cambiaLaAlternativa: cambiaLaAlternativa,
    ubicacionAltId: ubicacionAltId,
  );

  Matcher rechazaCon(MotivoRechazoAgenda motivo) =>
      throwsA(isA<AgendaRechazadaException>().having((e) => e.motivo, 'motivo', motivo));

  Future<void> cambiarAlternativaDeMaria(String? ubicacionId) =>
      (db.update(db.espacioPersonas)..where((v) => v.id.equals('ep-1'))).write(
        EspacioPersonasCompanion(ubicacionCobranzaAltId: Value(ubicacionId)),
      );

  group('modificar con la alternativa', () {
    test('dada una entrevista, cuando pasa a cobranza en la alternativa, entonces guarda la '
        'alternativa y la encola', () async {
      await local.agendar(agendaDe('age-1'));
      encolador.encolados.clear();

      final r = await local.modificar(
        cambios('age-1', cambiaLaAlternativa: true, ubicacionAltId: 'ub-alt'),
        ahora: ahora,
      );

      expect(r.escribio, isTrue);
      expect(await alternativaDe('age-1'), 'ub-alt');
      expect(encolador.encolados.first.payload['ubicacion_alt_id'], 'ub-alt');
      expect(encolador.encolados.first.payload['tipo'], 'COBRANZA');
    });

    test('dada una cobranza en la alternativa, cuando solo se reprograma, entonces la conserva sin '
        'volver a exigirla (aunque se haya dado de baja)', () async {
      await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza, ubicacionAlt: 'ub-alt'));
      await (db.update(
        db.ubicaciones,
      )..where((u) => u.id.equals('ub-alt'))).write(UbicacionesCompanion(deletedAt: Value(t0)));

      await local.modificar(cambios('age-1', fecha: DateTime.utc(2026, 10, 27, 12)), ahora: ahora);

      expect(await alternativaDe('age-1'), 'ub-alt');
    });

    test('dada una cobranza en la alternativa, cuando se pasa a entrevista, entonces pierde la '
        'alternativa (solo aplica a cobranza)', () async {
      await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza, ubicacionAlt: 'ub-alt'));

      await local.modificar(cambios('age-1', tipo: TipoAgenda.entrevista), ahora: ahora);

      expect(await alternativaDe('age-1'), isNull);
    });

    test(
      'dada una cobranza en la alternativa, cuando se pide cobrar en la casa, entonces la saca',
      () async {
        await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza, ubicacionAlt: 'ub-alt'));

        await local.modificar(cambios('age-1', cambiaLaAlternativa: true), ahora: ahora);

        expect(await alternativaDe('age-1'), isNull);
      },
    );

    test(
      'dada la alternativa que cambió, cuando se pide la vieja, entonces la rechaza y no toca nada',
      () async {
        await local.agendar(agendaDe('age-1'));
        await cambiarAlternativaDeMaria(null);
        encolador.encolados.clear();

        await expectLater(
          local.modificar(
            cambios('age-1', cambiaLaAlternativa: true, ubicacionAltId: 'ub-alt'),
            ahora: ahora,
          ),
          rechazaCon(MotivoRechazoAgenda.alternativaCambio),
        );

        expect(await alternativaDe('age-1'), isNull);
        expect(encolador.encolados, isEmpty);
      },
    );

    test(
      'dada la alternativa dada de baja, cuando se pide, entonces la advierte con el texto de la HU',
      () async {
        await local.agendar(agendaDe('age-1'));
        await (db.update(
          db.ubicaciones,
        )..where((u) => u.id.equals('ub-alt'))).write(UbicacionesCompanion(deletedAt: Value(t0)));

        await expectLater(
          local.modificar(
            cambios('age-1', cambiaLaAlternativa: true, ubicacionAltId: 'ub-alt'),
            ahora: ahora,
          ),
          rechazaCon(MotivoRechazoAgenda.alternativaInactiva),
        );
      },
    );

    test(
      'dada una agenda sin persona, cuando se pide una alternativa, entonces la rechaza',
      () async {
        await local.agendar(agendaDe('age-1', vinculo: null));

        await expectLater(
          local.modificar(
            cambios('age-1', cambiaLaAlternativa: true, ubicacionAltId: 'ub-alt'),
            ahora: ahora,
          ),
          rechazaCon(MotivoRechazoAgenda.alternativaSinPersona),
        );
      },
    );

    test(
      'dado el mismo pedido dos veces seguidas, cuando se repite, entonces el segundo no escribe',
      () async {
        await local.agendar(agendaDe('age-1'));
        final pedido = cambios('age-1', cambiaLaAlternativa: true, ubicacionAltId: 'ub-alt');

        final primero = await local.modificar(pedido, ahora: ahora);
        final segundo = await local.modificar(pedido, ahora: ahora);

        expect(primero.escribio, isTrue);
        expect(segundo.escribio, isFalse);
      },
    );
  });

  group('22D · la hoja de la alternativa', () {
    test(
      'dada la cobranza de María en la farmacia, cuando se lee la hoja de la farmacia, entonces la '
      'trae «de otra casa», con dónde vive la persona y su id',
      () async {
        await db
            .into(db.personas)
            .insert(
              PersonasCompanion.insert(id: 'per-1', nombre: 'María', createdAt: t0, updatedAt: t0),
            );
        await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza, ubicacionAlt: 'ub-alt'));
        final consulta = ConsultaAgendaRepositoryDrift(db);

        final deLaFarmacia = await consulta
            .observarDeLaCasa(colportorId: 'col-1', ubicacionId: 'ub-alt')
            .first;
        final deLaCasa = await consulta
            .observarDeLaCasa(colportorId: 'col-1', ubicacionId: 'ub-1')
            .first;

        expect(deLaFarmacia.single.agenda.id, 'age-1');
        expect(deLaFarmacia.single.casa?.ubicacionId, 'ub-1');
        expect(deLaFarmacia.single.alternativa?.ubicacionId, 'ub-alt');
        expect(deLaFarmacia.single.personaId, 'per-1');
        // La casa de María sigue viéndola: es suya.
        expect(deLaCasa.single.agenda.id, 'age-1');
      },
    );

    test(
      'dada una cobranza ya cumplida, cuando se lee la hoja de la farmacia, entonces no la trae',
      () async {
        await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza, ubicacionAlt: 'ub-alt'));
        await (db.update(db.agendas)..where((a) => a.id.equals('age-1'))).write(
          const AgendasCompanion(estado: Value('CANCELADA')),
        );

        final lista = await ConsultaAgendaRepositoryDrift(
          db,
        ).observarDeLaCasa(colportorId: 'col-1', ubicacionId: 'ub-alt').first;

        expect(lista, isEmpty);
      },
    );

    test(
      'dada la farmacia sin cobranzas ajenas, cuando se lee su hoja, entonces queda vacía',
      () async {
        await local.agendar(agendaDe('age-1', tipo: TipoAgenda.cobranza));

        final lista = await ConsultaAgendaRepositoryDrift(
          db,
        ).observarDeLaCasa(colportorId: 'col-1', ubicacionId: 'ub-alt').first;

        expect(lista, isEmpty);
      },
    );
  });
}
