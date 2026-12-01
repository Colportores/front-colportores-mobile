// QA de #783 (PR #793, «Avisos antes»: guardar el cambio hecho antes de la primera sincronización y aplicarlo cuando
// baje la fila): la base real (Drift en memoria) con el origen de datos de los avisos, la entrega del delta y el
// backup E2E. Lo que el implementador prueba con el motor entero se deja; acá van los bordes que él no recorre.
import 'dart:convert';

import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/drift_snapshot.dart';
import 'package:colportores_mobile/features/notificaciones/data/datasources/preferencias_de_avisos_local_data_source_drift.dart';
import 'package:colportores_mobile/features/notificaciones/data/repositories/avisos_del_servidor_repository_impl.dart';
import 'package:colportores_mobile/features/notificaciones/data/services/avisos_pendientes_al_bajar.dart';
import 'package:colportores_mobile/features/notificaciones/domain/entities/avisos_del_servidor.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/logger_mudo.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria cola;
  late PreferenciasDeAvisosLocalDataSourceDrift local;
  late AvisosDelServidorLocal avisos;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    cola = EncoladorSyncEnMemoria();
    local = PreferenciasDeAvisosLocalDataSourceDrift(
      db,
      encolador: cola,
      usuarioId: () => 'col-1',
      ahora: () => DateTime.utc(2026, 11, 30, 18),
    );
    avisos = AvisosDelServidorLocal(local);
  });
  tearDown(() => db.close());

  Future<void> bajaLaFila(String json, {int version = 3}) => db.customStatement(
    'INSERT INTO preferencia_de_avisos (id, notif_preferences, created_at, updated_at, sync_version) '
    "VALUES ('col-1', '$json', 1, 1, $version)",
  );

  Future<List<(String, String)>> aLaEspera() async => [
    for (final f in await db.select(db.preferenciasDeAvisosPendientes).get()) (f.clave, f.valor),
  ];

  group('cambios a la espera: casos límite del origen de datos', () {
    test(
      'apagar y volver a prender: el último valor queda y, al bajar, pisa el del servidor',
      () async {
        await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
        await avisos.guardar((await avisos.leer()).copyWith(tickets: true));
        expect(await aLaEspera(), [('tickets', 'true')]);

        await bajaLaFila('{"tickets":false,"pedidos":false}');
        expect(await local.aplicarPendientes(), isTrue);

        final enviado = cola.encolados.single.payload['notif_preferences']! as Map;
        expect(enviado['tickets'], isTrue, reason: 'lo último que dejó Diego');
        expect(enviado['pedidos'], isFalse, reason: 'lo que no tocó se conserva');
        expect(await aLaEspera(), isEmpty);
      },
    );

    test(
      'varias claves a la vez (cinco interruptores y las dos horas): todas esperan y todas suben',
      () async {
        await avisos.guardar(
          (await avisos.leer()).copyWith(
            pedidos: false,
            tickets: false,
            cuotas: false,
            asignaciones: false,
            agenda: false,
            horaCuota: const HoraDelAviso(6, 5),
            horaAgenda: const HoraDelAviso(23, 59),
          ),
        );
        expect(await aLaEspera(), hasLength(7));

        await bajaLaFila('{}', version: 9);
        await local.aplicarPendientes();

        final enviado = cola.encolados.single.payload['notif_preferences']! as Map;
        expect(enviado, {
          'pedidos': false,
          'tickets': false,
          'cuotas': false,
          'asignaciones': false,
          'agenda': false,
          'hora_cuota': '06:05',
          'hora_agenda': '23:59',
        });
        expect(cola.encolados.single.payload['sync_version'], 9);
      },
    );

    test('repetir lo mismo no ensucia: guardar sin cambios no deja nada a la espera', () async {
      await avisos.guardar(await avisos.leer());

      expect(await aLaEspera(), isEmpty);
      expect(cola.encolados, isEmpty);
    });

    test(
      'la fila ya bajó pero lo pendiente todavía no se aplicó: guardar otro interruptor no lo pierde',
      () async {
        await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
        await bajaLaFila('{"cuotas":false}');

        // Lo que ve la persona ya es la suma; un cambio nuevo parte de ahí.
        final visto = await avisos.leer();
        expect((visto.tickets, visto.cuotas), (false, false));
        await avisos.guardar(visto.copyWith(pedidos: false));

        final fila = await db.select(db.preferenciasDeAvisos).getSingle();
        expect(fila.notifPreferences!['tickets'], isFalse);
        expect(fila.notifPreferences!['cuotas'], isFalse);
        expect(fila.notifPreferences!['pedidos'], isFalse);
        expect(await aLaEspera(), isEmpty);
        expect(cola.encolados, hasLength(1));
      },
    );

    test(
      'la fila bajada está borrada en el servidor: nada se aplica y lo pendiente espera',
      () async {
        await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
        await db.customStatement(
          'INSERT INTO preferencia_de_avisos (id, notif_preferences, created_at, updated_at, deleted_at, sync_version) '
          "VALUES ('col-1', '{}', 1, 1, 5, 3)",
        );

        expect(await local.aplicarPendientes(), isFalse);
        expect(await aLaEspera(), [('tickets', 'false')]);
        expect(cola.encolados, isEmpty);
      },
    );

    test(
      'la fila bajó con notif_preferences en NULL: se aplica igual sobre los valores de siempre',
      () async {
        await avisos.guardar((await avisos.leer()).copyWith(asignaciones: false));
        await db.customStatement(
          'INSERT INTO preferencia_de_avisos (id, notif_preferences, created_at, updated_at, sync_version) '
          "VALUES ('col-1', NULL, 1, 1, 2)",
        );

        expect(await local.aplicarPendientes(), isTrue);
        expect(cola.encolados.single.payload['notif_preferences'], {'asignaciones': false});
      },
    );

    test('aplicar dos veces seguidas no sube dos veces', () async {
      await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
      await bajaLaFila('{}');

      await local.aplicarPendientes();
      expect(await local.aplicarPendientes(), isFalse);

      expect(cola.encolados, hasLength(1));
    });

    test(
      'un valor pegado que no es de la clave (texto muy largo, emoji) no se guarda ni sube',
      () async {
        final largo = jsonEncode('x' * 5000);
        await db.customStatement(
          'INSERT INTO preferencia_de_avisos_pendiente (clave, valor, updated_at) VALUES '
          "('hora_cuota', '$largo', 1), ('hora_agenda', '\"🔔\"', 1), ('agenda', '1', 1)",
        );
        await bajaLaFila('{}');

        await AvisosPendientesAlBajar(db, encolador: cola).call(const {});

        expect(cola.encolados, isEmpty);
        expect(await aLaEspera(), isEmpty);
      },
    );
  });

  group('privacidad', () {
    test(
      'lo que queda a la espera son solo claves conocidas y booleanos u horas, sin texto libre',
      () async {
        await avisos.guardar(
          const AvisosDelServidor(
            tickets: false,
            horaCuota: HoraDelAviso(8, 0),
            otras: {'nombre': 'Diego Pérez', 'telefono': '099123456'},
          ),
        );

        for (final (clave, valor) in await aLaEspera()) {
          expect(AvisosDelServidor.esCambioValido(clave, jsonDecode(valor)), isTrue);
        }
        final crudo = (await aLaEspera()).map((e) => '${e.$1}=${e.$2}').join(' ');
        expect(crudo, isNot(contains('Diego')));
        expect(crudo, isNot(contains('099')));
      },
    );

    test('toString de la fila pendiente no suelta nada que no sea la clave y el valor', () async {
      await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
      final fila = (await db.select(db.preferenciasDeAvisosPendientes).get()).single;

      expect(fila.toString(), isNot(contains('col-1')));
    });
  });

  group('backup E2E con cambios a la espera', () {
    late DriftSnapshot snapshot;
    late DateTime reloj;

    setUp(() {
      reloj = DateTime.utc(2026, 11, 30, 20);
      snapshot = DriftSnapshot(db, tablas: entidadesDelBackup, clock: () => reloj);
    });

    Future<AppDatabase> otroTelefono() async {
      final otro = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
      addTearDown(otro.close);
      return otro;
    }

    test('lo que espera viaja en la copia y vuelve en otro teléfono', () async {
      await avisos.guardar(
        (await avisos.leer()).copyWith(tickets: false, horaCuota: const HoraDelAviso(7, 30)),
      );
      final copia = await snapshot.export();

      final otro = await otroTelefono();
      await DriftSnapshot(otro, tablas: entidadesDelBackup).restore([copia]);

      final filas = await otro.select(otro.preferenciasDeAvisosPendientes).get();
      expect(
        {for (final f in filas) f.clave: f.valor},
        {'tickets': 'false', 'hora_cuota': '"07:30"'},
      );
    });

    test(
      'lo que ya se aplicó después de la copia completa no resucita al restaurar la cadena completa + incremental',
      () async {
        // 20:00 copia completa con el cambio todavía a la espera.
        await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
        final completa = await snapshot.export();

        // 20:30 baja la fila y se aplica: la tabla queda vacía. Diego después vuelve a prender «Tickets».
        reloj = DateTime.utc(2026, 11, 30, 20, 30);
        await bajaLaFila('{}');
        await local.aplicarPendientes();
        await avisos.guardar((await avisos.leer()).copyWith(tickets: true));
        expect(await aLaEspera(), isEmpty);
        final incremental = await snapshot.export(since: DateTime.utc(2026, 11, 30, 20));

        // El teléfono se pierde; el nuevo restaura la cadena y después baja la fila del servidor (tickets: true).
        final otro = await otroTelefono();
        await DriftSnapshot(otro, tablas: entidadesDelBackup).restore([completa, incremental]);

        final resucitadas = await otro.select(otro.preferenciasDeAvisosPendientes).get();
        expect(
          resucitadas,
          isEmpty,
          reason:
              'el cambio viejo (tickets apagado) ya subió y Diego lo corrigió después; si queda en la tabla, el próximo delta '
              'lo vuelve a aplicar encima de la fila del servidor y apaga «Tickets» sin que él lo pida',
        );
      },
    );
  });

  group('la entrega del delta', () {
    test(
      'un delta sin filas también aplica lo pendiente si la fila ya bajó (decisión del 30/11)',
      () async {
        await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
        await bajaLaFila('{}');
        final store = DriftLocalStore(
          db,
          entidades: entidadesQueEscribeElMotor,
          despuesDeAplicar: AvisosPendientesAlBajar(db, encolador: cola).call,
        );

        await store.applyDelta(const {}, scope: 'mirror', watermark: null);

        expect(await aLaEspera(), isEmpty);
        expect(cola.encolados, hasLength(1));
        expect((cola.encolados.single.payload['notif_preferences']! as Map)['tickets'], isFalse);
        expect((await avisos.leer()).tickets, isFalse);

        // Correrlo otra vez no hace nada: no sube dos veces.
        await store.applyDelta(const {}, scope: 'mirror', watermark: null);
        expect(cola.encolados, hasLength(1));
      },
    );

    test('un delta sin filas y sin la fila todavía deja lo pendiente esperando', () async {
      await avisos.guardar((await avisos.leer()).copyWith(tickets: false));
      final store = DriftLocalStore(
        db,
        entidades: entidadesQueEscribeElMotor,
        despuesDeAplicar: AvisosPendientesAlBajar(db, encolador: cola).call,
      );

      await store.applyDelta(const {}, scope: 'mirror', watermark: null);

      expect(await aLaEspera(), [('tickets', 'false')]);
      expect(cola.encolados, isEmpty);
    });
  });
}
