// Las notas al cambiar el tipo de la ubicación (HU-UBI-004 y HU-UBI-007, #784, decisión de Cristian
// 30/11 «Notas y tipo»: moverlas si hay un solo depto) contra las tablas reales: AppDatabase en
// memoria, del caso de uso al repositorio y a Drift, con el encolado dentro de la transacción.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/mapa/data/datasources/nota_ubicacion_local_data_source_drift.dart';
import 'package:colportores_mobile/features/mapa/data/datasources/notas_borradas_local_data_source_drift.dart';
import 'package:colportores_mobile/features/mapa/data/datasources/notas_table.dart';
import 'package:colportores_mobile/features/mapa/data/datasources/ubicacion_local_data_source.dart'
    show UbicacionConEspaciosException;
import 'package:colportores_mobile/features/mapa/data/datasources/ubicacion_local_data_source_drift.dart';
import 'package:colportores_mobile/features/mapa/data/models/ubicacion_model.dart';
import 'package:colportores_mobile/features/mapa/data/repositories/ubicacion_repository_impl.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/ubicacion.dart';
import 'package:colportores_mobile/features/mapa/domain/usecases/modificar_ubicacion_use_case.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../../helpers/logger_mudo.dart';
import '../../../../../helpers/zonas_falsas.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 1, 13, 45, 10, 123);
  final t1 = DateTime.utc(2026, 11, 30, 8, 0, 0, 500);
  final tBorrada = DateTime.utc(2026, 11, 10, 9, 30);
  const italia = Coordenadas(lat: -34.891, lon: -56.125);

  UbicacionModel ubicacion(String id, TipoUbicacion tipo, {DateTime? updatedAt}) => UbicacionModel(
    id: id,
    tipo: tipo,
    calle: 'Av. Italia',
    numero: id == 'ub-1' ? '1234' : '999',
    lat: italia.lat,
    lon: italia.lon,
    ciudadId: 'mvd',
    zonaId: 'zona-9',
    auditoria: Auditoria(
      createdAt: t0,
      updatedAt: updatedAt ?? t0,
      createdBy: 'col-1',
      syncVersion: 4,
    ),
  );

  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late UbicacionLocalDataSourceDrift local;
  late UbicacionRepositoryImpl repositorio;
  late ModificarUbicacionUseCase modificar;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    local = UbicacionLocalDataSourceDrift(db, encolador: encolador);
    repositorio = UbicacionRepositoryImpl(local, logger: loggerMudo());
    modificar = ModificarUbicacionUseCase(
      repositorio,
      generarId: () => 'esp-nuevo',
      ubicador: ubicadorSinZonas(),
      ahora: () => t1,
    );
  });

  tearDown(() => db.close());

  Future<void> sembrar(
    TipoUbicacion tipo, {
    List<String> deptos = const [],
    List<String> deptosDeBaja = const [],
    String id = 'ub-1',
  }) async {
    await local.insertar(ubicacion(id, tipo));
    for (final e in [...deptos, ...deptosDeBaja]) {
      await db
          .into(db.espacios)
          .insert(
            EspaciosCompanion.insert(
              id: e,
              ubicacionId: id,
              numeroDepto: Value(e == 'e-1' || e == 'e-2' ? null : e),
              createdAt: t0,
              updatedAt: t0,
              createdBy: const Value('col-1'),
              deletedAt: Value(deptosDeBaja.contains(e) ? t0 : null),
            ),
          );
    }
  }

  Future<void> nota(String id, String tipo, String duenio, {DateTime? borrada}) => db
      .into(db.notas)
      .insert(
        NotasCompanion.insert(
          id: id,
          targetType: tipo,
          targetId: duenio,
          texto: 'texto de $id',
          createdAt: t0,
          updatedAt: borrada ?? t0,
          createdBy: const Value('col-1'),
          deletedAt: Value(borrada),
        ),
      );

  Future<(String, String)> duenio(String id) async {
    final n = await (db.select(db.notas)..where((x) => x.id.equals(id))).getSingle();
    return (n.targetType, n.targetId);
  }

  const lugar = TipoObjetivoNota.ubicacion;
  const depto = TipoObjetivoNota.espacio;

  ModificarUbicacionParams params(TipoUbicacion tipo, {DateTime? base}) => ModificarUbicacionParams(
    id: 'ub-1',
    colportorId: 'col-1',
    tipo: tipo,
    coordenadas: italia,
    baseUpdatedAt: base ?? t0,
    ciudadId: 'mvd',
    calle: 'Av. Italia',
    numero: '1234',
  );

  Future<void> ok(ModificarUbicacionParams p) async {
    final r = await modificar(p);
    expect(r.isRight(), isTrue, reason: '$r');
  }

  group('de casa a edificio o a negocio', () {
    test('dado una casa con su único espacio y notas del lugar (vivas y borrada), cuando pasa a '
        'EDIFICIO, pasan a ese depto en la misma transacción, con su fecha de borrado', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-viva', lugar, 'ub-1');
      await nota('n-borrada', lugar, 'ub-1', borrada: tBorrada);
      await nota('n-otra-casa', lugar, 'ub-otra');
      encolador.encolados.clear();

      await ok(params(TipoUbicacion.edificio));

      expect(await duenio('n-viva'), (depto, 'e-1'));
      expect(await duenio('n-borrada'), (depto, 'e-1'));
      expect(await duenio('n-otra-casa'), (lugar, 'ub-otra'), reason: 'las de otro lugar, no');
      final borrada = await (db.select(
        db.notas,
      )..where((n) => n.id.equals('n-borrada'))).getSingle();
      expect(borrada.deletedAt, tBorrada, reason: 'sigue en «Ver borradas» con su fecha');
      expect(borrada.createdAt, t0);
      expect(
        encolador.encolados.map((c) => c.entidad),
        ['ubicacion'],
        reason: 'las notas son solo del teléfono: ninguna operación nueva en el motor',
      );
    });

    test('dado una casa con notas, cuando pasa a NEGOCIO, también pasan al depto', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-1', lugar, 'ub-1');

      await ok(params(TipoUbicacion.negocio));

      expect(await duenio('n-1'), (depto, 'e-1'));
    });

    test('dado una casa con un espacio vivo y otro dado de baja, cuando pasa a EDIFICIO, cuenta '
        'solo el vivo y las notas pasan a él', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1'], deptosDeBaja: ['viejo']);
      await nota('n-1', lugar, 'ub-1');

      await ok(params(TipoUbicacion.edificio));

      expect(await duenio('n-1'), (depto, 'e-1'));
    });

    test('dado una casa con dos espacios, cuando pasa a EDIFICIO, no hay a cuál mandarlas: se '
        'quedan en el lugar y nada se borra', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1', 'e-2']);
      await nota('n-1', lugar, 'ub-1');
      await nota('n-2', lugar, 'ub-1', borrada: tBorrada);

      await ok(params(TipoUbicacion.edificio));

      expect(await duenio('n-1'), (lugar, 'ub-1'));
      expect(await duenio('n-2'), (lugar, 'ub-1'));
      expect(await db.select(db.notas).get(), hasLength(2));
    });

    test('dado una casa sin ningún espacio, cuando pasa a EDIFICIO, las notas se quedan en el '
        'lugar', () async {
      await sembrar(TipoUbicacion.casa);
      await nota('n-1', lugar, 'ub-1');

      await ok(params(TipoUbicacion.edificio));

      expect(await duenio('n-1'), (lugar, 'ub-1'));
    });

    test('dado un cambio de tipo que no sale de casa (edificio a negocio), cuando guarda, no '
        'mueve ninguna nota', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['e-1']);
      await nota('n-lugar', lugar, 'ub-1');
      await nota('n-depto', depto, 'e-1');

      await ok(params(TipoUbicacion.negocio));

      expect(await duenio('n-lugar'), (lugar, 'ub-1'));
      expect(await duenio('n-depto'), (depto, 'e-1'));
    });

    test('dado que el cambio no es de tipo (solo la calle), cuando guarda, las notas no se '
        'tocan', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-1', lugar, 'ub-1');

      await ok(
        ModificarUbicacionParams(
          id: 'ub-1',
          colportorId: 'col-1',
          tipo: TipoUbicacion.casa,
          coordenadas: italia,
          baseUpdatedAt: t0,
          ciudadId: 'mvd',
          calle: 'Av. Brasil',
          numero: '1234',
        ),
      );

      expect(await duenio('n-1'), (lugar, 'ub-1'));
    });
  });

  group('de edificio o negocio a casa', () {
    test('dado un edificio con un solo depto (3B) y notas del depto (vivas y borrada), cuando '
        'pasa a CASA, pasan al lugar con su fecha de borrado', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['3B']);
      await nota('n-viva', depto, '3B');
      await nota('n-borrada', depto, '3B', borrada: tBorrada);
      await nota('n-de-otro-depto', depto, 'otro');
      encolador.encolados.clear();

      await ok(params(TipoUbicacion.casa));

      expect(await duenio('n-viva'), (lugar, 'ub-1'));
      expect(await duenio('n-borrada'), (lugar, 'ub-1'));
      expect(await duenio('n-de-otro-depto'), (depto, 'otro'));
      final borrada = await (db.select(
        db.notas,
      )..where((n) => n.id.equals('n-borrada'))).getSingle();
      expect(borrada.deletedAt, tBorrada);
      expect(encolador.encolados.map((c) => c.entidad), ['ubicacion', 'espacio']);
    });

    test('dado un negocio con un solo depto sin número, cuando pasa a CASA, las notas del depto '
        'pasan al lugar', () async {
      await sembrar(TipoUbicacion.negocio, deptos: ['e-1']);
      await nota('n-1', depto, 'e-1');

      await ok(params(TipoUbicacion.casa));

      expect(await duenio('n-1'), (lugar, 'ub-1'));
    });

    test('dado un edificio con un depto vivo y otro de baja, cuando pasa a CASA, pasan las del '
        'vivo y las del de baja se quedan donde están', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['3B'], deptosDeBaja: ['2A']);
      await nota('n-vivo', depto, '3B');
      await nota('n-baja', depto, '2A');

      await ok(params(TipoUbicacion.casa));

      expect(await duenio('n-vivo'), (lugar, 'ub-1'));
      expect(await duenio('n-baja'), (depto, '2A'));
    });

    test('dado un edificio con dos deptos, cuando intenta pasar a CASA, se bloquea y ninguna nota '
        'se mueve', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['3B', '4C']);
      await nota('n-1', depto, '3B');
      await nota('n-2', lugar, 'ub-1');

      final r = await modificar(params(TipoUbicacion.casa));

      expect(r.swap().getOrElse(() => throw StateError('era un Right')), isA<Failure>());
      expect(await duenio('n-1'), (depto, '3B'));
      expect(await duenio('n-2'), (lugar, 'ub-1'));
    });

    test('dado un edificio sin ningún depto, cuando pasa a CASA y recibe su espacio nuevo, las '
        'notas del lugar siguen en el lugar', () async {
      await sembrar(TipoUbicacion.edificio);
      await nota('n-1', lugar, 'ub-1');

      await ok(params(TipoUbicacion.casa));

      expect(await duenio('n-1'), (lugar, 'ub-1'));
      expect((await db.select(db.espacios).get()).single.id, 'esp-nuevo');
    });

    test('dado un edificio con un depto, cuando pasa a casa y vuelve a edificio, las notas hacen '
        'el viaje de ida y vuelta y cada una queda con su dueño', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['3B']);
      await nota('n-lugar', lugar, 'ub-1');
      await nota('n-depto', depto, '3B');

      await ok(params(TipoUbicacion.casa));
      expect(await duenio('n-lugar'), (lugar, 'ub-1'));
      expect(await duenio('n-depto'), (lugar, 'ub-1'));

      final u = (await local.obtener('ub-1'))!;
      await ok(params(TipoUbicacion.edificio, base: u.auditoria.updatedAt));
      // Las dos del lugar van al único depto: ya no se pueden distinguir, pero ninguna se perdió.
      expect(await duenio('n-lugar'), (depto, '3B'));
      expect(await duenio('n-depto'), (depto, '3B'));
      expect(await db.select(db.notas).get(), hasLength(2));
    });
  });

  group('casos límite', () {
    test('dado que el encolado de la ubicación falla, cuando guarda, no queda a medias: el tipo y '
        'las notas siguen como estaban', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-1', lugar, 'ub-1');
      encolador
        ..fallarCon = StateError('motor apagado')
        ..fallarDespuesDe = encolador.encolados.length;

      final r = await modificar(params(TipoUbicacion.edificio));

      expect(r.isLeft(), isTrue);
      expect((await local.obtener('ub-1'))!.tipo, TipoUbicacion.casa);
      expect(await duenio('n-1'), (lugar, 'ub-1'));
    });

    test('dado un doble toque en «Guardar», cuando el segundo llega con la base vieja, no vuelve '
        'a mover nada: el cambio se aplica una sola vez', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-1', lugar, 'ub-1');

      await ok(params(TipoUbicacion.edificio));
      final segundo = await modificar(params(TipoUbicacion.edificio));

      expect(segundo.isRight(), isTrue, reason: 'idempotente: la fila ya tiene lo pedido');
      expect(await duenio('n-1'), (depto, 'e-1'));
      expect(await db.select(db.notas).get(), hasLength(1));
    });

    test('dado un espacio que aparece entre que se contó y que se escribe, cuando el edificio pasa '
        'a casa, el repositorio lo bloquea y las notas no se mueven', () async {
      await sembrar(TipoUbicacion.edificio, deptos: ['3B', '4C']);
      await nota('n-1', depto, '3B');

      await expectLater(
        local.actualizar(
          ubicacion('ub-1', TipoUbicacion.casa, updatedAt: t1),
          baseUpdatedAt: t0,
          reduceAUnEspacio: true,
        ),
        throwsA(isA<UbicacionConEspaciosException>()),
      );
      expect(await duenio('n-1'), (depto, '3B'));
    });

    test('dado una nota borrada que pasó al depto, cuando se mira «Ver borradas» del nuevo dueño, '
        'está con su fecha; y la limpieza de los 90 días la cuenta desde el borrado, no desde '
        'el cambio de tipo', () async {
      await sembrar(TipoUbicacion.casa, deptos: ['e-1']);
      await nota('n-borrada', lugar, 'ub-1', borrada: tBorrada);
      await ok(params(TipoUbicacion.edificio));

      final deptos = NotaUbicacionLocalDataSourceDrift(db, objetivo: TipoObjetivoNota.espacio);
      final delDepto = await deptos.observar('e-1').first;
      expect(delDepto.map((n) => n.id), ['n-borrada']);
      expect(delDepto.single.auditoria.deletedAt, tBorrada);

      final limpieza = NotasBorradasLocalDataSourceDrift(db);
      expect(await limpieza.purgarVencidas(ahora: tBorrada.add(const Duration(days: 89))), 0);
      expect(await db.select(db.notas).get(), hasLength(1));
      expect(await limpieza.purgarVencidas(ahora: tBorrada.add(const Duration(days: 91))), 1);
    });
  });
}
