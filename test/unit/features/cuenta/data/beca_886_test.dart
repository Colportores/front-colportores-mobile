// La beca del colportor en el teléfono (HU-BEC-003, #886; backend-supabase 0231 y 0232), con el código
// real de los dos lados de la frontera: el motor baja el delta de un servidor falso, lo que baja entra
// por `DriftLocalStore` a las tablas de la app (la inscripción y, aparte, `beca_inscripcion`) y el
// repositorio arma la beca leyendo solo el teléfono.
//
// Las filas de `campania_colportor` llevan las claves calculadas que suma `sync.expresion_json`.
import 'package:colportores_mobile/catalogo.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/datos/drift_job_store.dart';
import 'package:colportores_mobile/datos/drift_local_store.dart';
import 'package:colportores_mobile/datos/drift_sync_meta.dart';
import 'package:colportores_mobile/features/cuenta/data/datasources/beca_local_data_source_drift.dart';
import 'package:colportores_mobile/features/cuenta/data/repositories/beca_repository_impl.dart';
import 'package:colportores_mobile/features/cuenta/domain/entities/beca.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';

import '../../../../helpers/logger_mudo.dart';

Map<String, Object?> _auditoria(int version) => {
  'created_at': '2026-09-01T10:00:00+00:00',
  'updated_at': '2026-09-01T10:00:00+00:00',
  'created_by': null,
  'deleted_at': null,
  'sync_version': version,
};

Map<String, Object?> _campania(String id, {String inicio = '2026-09-01', int version = 1}) => {
  'id': id,
  'nombre': 'Campaña $id',
  'fecha_inicio': inicio,
  'fecha_fin': '2026-12-31',
  'tipo': 'VERANO',
  ..._auditoria(version),
  'xmin_w': '1',
};

/// Marca para «la clave no viene»: un servidor anterior a esa migración.
const _sinClave = Object();

/// Una inscripción como la arma `sync.pull`: las columnas de la tabla y las calculadas de la beca.
Map<String, Object?> _inscripcion(
  String campania, {
  String usuario = 'col-1',
  int version = 1,
  String? tipoBeca = 'MEDIA',
  int? meta = 180000,
  Object? compra = 132000,
  Object? faltantes = 18,
  Object? deLaCompra = 50,
  Object? alcanzada,
  bool baja = false,
}) => {
  'id': 'cc-$campania-$usuario',
  'campania_id': campania,
  'usuario_id': usuario,
  'zona_id': null,
  'meta_libros': 68,
  'tipo_beca': tipoBeca,
  'meta_monto_ces': meta,
  'tramos_afuera': <Object>[],
  ..._auditoria(version),
  if (baja) 'deleted_at': '2026-11-01T10:00:00+00:00',
  'xmin_w': '1',
  if (compra != _sinClave) 'compra_ces': compra,
  if (compra != _sinClave) 'libros_faltantes': faltantes,
  if (compra != _sinClave) 'libros_de_la_compra': deLaCompra,
  if (compra != _sinClave) 'beca_alcanzada_tipo': alcanzada,
};

Map<String, Object?> _combo(int valor, {int version = 1}) => {
  'id': 'pg-combo',
  'clave': 'valor_combo_beca',
  'valor': valor,
  ..._auditoria(version),
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeSyncTransport servidor;
  late FakeConnectivityPort red;
  late SyncEngine motor;
  late BecaLocalDataSourceDrift fuente;
  late BecaRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    servidor = FakeSyncTransport();
    red = FakeConnectivityPort();
    motor = SyncEngine(
      specs: registroDeLaApp(db.allTables.map((t) => t.actualTableName)),
      transport: servidor,
      jobs: DriftJobStore(db),
      store: DriftLocalStore(db, entidades: entidadesQueEscribeElMotor),
      meta: DriftSyncMeta(db),
      connectivity: red,
    );
    fuente = BecaLocalDataSourceDrift(db);
    repo = BecaRepositoryImpl(fuente, logger: loggerMudo());
  });
  tearDown(() async {
    await motor.dispose();
    await red.dispose();
    await db.close();
  });

  Future<void> bajar(List<Map<String, Object?>> inscripciones) async {
    servidor.seed('campania_colportor', inscripciones);
    await motor.syncNow();
  }

  Future<void> bajarCampanias(List<Map<String, Object?>> campanias) async {
    servidor.seed('campania', campanias);
    await motor.syncNow();
  }

  Future<SituacionDeBeca> situacion() async =>
      (await fuente.leer('col-1')).campanias.single.situacion;

  Future<List<String>> filasDeBeca() async => [
    for (final b in await db.select(db.becasDeInscripcion).get()) b.inscripcionId,
  ];

  group('el pull llena la beca y la actualiza', () {
    setUp(() async => bajarCampanias([_campania('a')]));

    test(
      'dado una colportora con media beca, cuando sincroniza, queda la beca en el teléfono como la '
      'calculó el servidor',
      () async {
        await bajar([_inscripcion('a')]);
        servidor.seed('parametro_global', [_combo(2640)]);
        await motor.syncNow();

        final becas = await fuente.leer('col-1');

        expect(becas.campanias, const [
          BecaDeCampania(
            campaniaId: 'a',
            campania: 'Campaña a',
            situacion: Beca(
              tipo: TipoDeBeca.media,
              metaMontoCentavos: 180000,
              compraCentavos: 132000,
              librosFaltantes: 18,
              librosDeLaCompra: 50,
            ),
          ),
        ]);
        expect(becas.valorDelComboCentavos, 2640);
        expect(becas.bajadoEn, isNotNull, reason: '«Al día hasta…» (33E·07)');
      },
    );

    test(
      'dado la beca ya bajada, cuando una segunda bajada la cambia, el teléfono la actualiza sin '
      'duplicar la fila',
      () async {
        await bajar([_inscripcion('a')]);

        await bajar([
          _inscripcion(
            'a',
            version: 2,
            tipoBeca: 'COMPLETA',
            meta: 360000,
            compra: 190080,
            faltantes: 64,
            deLaCompra: 72,
            alcanzada: 'MEDIA',
          ),
        ]);

        expect(
          await situacion(),
          const Beca(
            tipo: TipoDeBeca.completa,
            metaMontoCentavos: 360000,
            compraCentavos: 190080,
            librosFaltantes: 64,
            librosDeLaCompra: 72,
            tipoAlcanzado: TipoDeBeca.media,
          ),
        );
        expect(await filasDeBeca(), ['cc-a-col-1']);
        expect(
          (await db.select(db.campaniasColportor).get()).single.syncVersion,
          2,
          reason: 'la inscripción sigue siendo la misma fila',
        );
      },
    );

    test(
      'dado que alcanzó la beca y se la quitaron, queda sin tipo, con el logro y los libros de la '
      'compra',
      () async {
        await bajar([
          _inscripcion(
            'a',
            tipoBeca: null,
            meta: null,
            compra: 185000,
            faltantes: null,
            deLaCompra: 70,
            alcanzada: 'MEDIA',
          ),
        ]);

        expect(
          await situacion(),
          const Beca(compraCentavos: 185000, librosDeLaCompra: 70, tipoAlcanzado: TipoDeBeca.media),
        );
      },
    );

    test('dado que no tiene beca asignada, es una beca sin tipo (no «sin datos»)', () async {
      await bajar([
        _inscripcion(
          'a',
          tipoBeca: null,
          meta: null,
          compra: 40000,
          faltantes: null,
          deLaCompra: 15,
        ),
      ]);

      expect(await situacion(), const Beca(compraCentavos: 40000, librosDeLaCompra: 15));
    });

    test('dado una campaña permanente (el servidor manda todo en null), no hay becas', () async {
      await bajar([
        _inscripcion(
          'a',
          tipoBeca: null,
          meta: null,
          compra: null,
          faltantes: null,
          deLaCompra: null,
        ),
      ]);

      expect(await situacion(), const CampaniaSinBecas());
    });

    test('dado que la beca todavía no bajó, es «sin datos» y no «sin beca asignada»', () async {
      await bajar([_inscripcion('a', compra: _sinClave)]);

      expect(await situacion(), const BecaSinDatos());
      expect(await filasDeBeca(), isEmpty);
    });

    test(
      'dado una beca guardada, cuando baja la inscripción sin las claves calculadas, no la borra',
      () async {
        await bajar([_inscripcion('a')]);

        await bajar([_inscripcion('a', version: 2, compra: _sinClave)]);

        expect((await situacion() as Beca).compraCentavos, 132000);
      },
    );

    test('dado un tipo que esta versión no conoce, es «sin datos» y no «sin beca»', () async {
      await bajar([_inscripcion('a', tipoBeca: 'OTRA')]);

      expect(await situacion(), const BecaSinDatos());
    });
  });

  group('qué campañas cuentan', () {
    test('dado varias inscripciones, van las vigentes propias, la más nueva primero', () async {
      await bajarCampanias([
        _campania('vieja', inicio: '2026-01-01'),
        _campania('nueva', inicio: '2026-09-01'),
        _campania('dada-de-baja', inicio: '2026-10-01'),
      ]);
      await bajar([
        _inscripcion('vieja'),
        _inscripcion('nueva'),
        _inscripcion('dada-de-baja', baja: true),
        _inscripcion('nueva', usuario: 'col-2', version: 2),
      ]);

      final becas = await fuente.leer('col-1');

      expect([for (final b in becas.campanias) b.campaniaId], ['nueva', 'vieja']);
    });

    test(
      'dado que nunca sincronizó, no hay campañas ni fecha de bajada ni valor del combo',
      () async {
        final becas = await fuente.leer('col-1');

        expect(becas, const BecasDelColportor(campanias: []));
      },
    );
  });

  group('lo que mira la card se pone al día solo', () {
    test('dado la card abierta, cuando el pull baja la beca, emite de nuevo', () async {
      await bajarCampanias([_campania('a')]);
      await bajar([_inscripcion('a', compra: _sinClave)]);
      final emisiones = <SituacionDeBeca>[];
      final sub = repo.observar('col-1').listen((b) => emisiones.add(b.campanias.single.situacion));
      addTearDown(sub.cancel);
      await pumpEventQueue();

      await bajar([_inscripcion('a', version: 2)]);
      await pumpEventQueue();

      expect(emisiones.first, const BecaSinDatos());
      expect(emisiones.last, isA<Beca>());
    });

    test('dado que la base no se puede leer, el Stream falla y no dice «sin beca»', () async {
      await db.customStatement('DROP TABLE beca_inscripcion');

      await expectLater(repo.observar('col-1'), emitsError(const FailureBecaNoDisponible()));
    });
  });

  group('solo de bajada', () {
    test('dado la tabla de la beca, el motor no la sube ni va al backup', () async {
      final spec = specsDeLaApp.singleWhere((s) => s.entity == 'beca_inscripcion');

      expect(spec.policy, SyncPolicy.local);
      expect(entidadesQueEscribeElMotor, isNot(contains('beca_inscripcion')));
      expect(entidadesDelBackup, isNot(contains('beca_inscripcion')), reason: 'el pull la rehace');
    });

    test('dado una bajada de la beca, no queda nada en la cola para subir', () async {
      await bajarCampanias([_campania('a')]);
      await bajar([_inscripcion('a')]);

      expect(await db.select(db.syncQueue).get(), isEmpty);
      expect(servidor.jobsReceived, 0);
    });
  });
}
