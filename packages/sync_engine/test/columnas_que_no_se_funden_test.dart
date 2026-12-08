// #835: dos escrituras de la misma fila que el servidor valida por separado no se funden en un solo job.
//
// La línea de un pedido sube su primera recepción (`cantidad_recibida`) y, más tarde, lo que llegó después
// (`cantidad_recibida_tarde`). Si las dos se confirman sin señal, la compactación de §2.2 las juntaba en un
// `update` que trae las dos columnas, y el servidor lo rechaza (42501). Con `columnasQueNoSeFunden` suben dos
// jobs, en el orden en que se escribieron.

import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';
import 'package:test/test.dart';

SpecRegistry _registro({bool conGrupos = true}) => SpecRegistry(
  [
    SyncSpec.push(
      'linea',
      columnasQueNoSeFunden: conGrupos
          ? [
              {'recibida'},
              {'tarde', 'tarde_en'},
            ]
          : const [],
    ),
    SyncSpec.push('pedido'),
  ],
  allEntities: {'linea', 'pedido'},
);

({SyncEngine motor, FakeSyncTransport transport, InMemoryJobStore jobs}) _armar({
  bool conGrupos = true,
}) {
  final transport = FakeSyncTransport();
  final jobs = InMemoryJobStore();
  return (
    motor: SyncEngine(
      specs: _registro(conGrupos: conGrupos),
      transport: transport,
      jobs: jobs,
      store: InMemoryLocalStore(),
    ),
    transport: transport,
    jobs: jobs,
  );
}

List<Map<String, Object?>> _subidos(FakeSyncTransport t) => [
  for (final b in t.batches)
    for (final j in b.jobs) j.payload,
];

void main() {
  test('SyncSpec.seFunden: sin grupos todo se funde; con grupos, solo dentro del mismo', () {
    final sin = SyncSpec.push('linea');
    expect(sin.seFunden({'recibida': 1}, {'tarde': 1}), isTrue);

    final con = SyncSpec.push(
      'linea',
      columnasQueNoSeFunden: [
        {'recibida'},
        {'tarde', 'tarde_en'},
      ],
    );
    expect(con.seFunden({'recibida': 1}, {'recibida': 2}), isTrue);
    expect(con.seFunden({'tarde': 1}, {'tarde_en': 'x', 'tarde': 2}), isTrue);
    expect(con.seFunden({'recibida': 1}, {'tarde': 1}), isFalse);
    expect(con.seFunden({'tarde_en': 'x'}, {'recibida': 1}), isFalse);
    // Una escritura que no toca ningún grupo se funde con cualquiera.
    expect(con.seFunden({'nota': 'a'}, {'tarde': 1}), isTrue);
    expect(con.seFunden({'recibida': 1}, {'nota': 'a'}), isTrue);
  });

  test('dos escrituras de grupos distintos suben en dos jobs, en orden', () async {
    final (:motor, :transport, :jobs) = _armar();
    transport.seed('linea', [
      {'id': 'l-1', 'sync_version': 1},
    ]);

    await motor.stage('linea', Op.update, {'id': 'l-1', 'recibida': 19}, syncVersion: 1);
    await motor.stage('pedido', Op.update, {'id': 'p-1', 'estado': 'RECIBIDO'}, syncVersion: 1);
    await motor.stage('linea', Op.update, {
      'id': 'l-1',
      'tarde': 1,
      'tarde_en': '2026-12-04T10:00:00Z',
    }, syncVersion: 1);

    expect(await jobs.listPending(), hasLength(3));
    final r = await motor.syncNow();

    expect(r.ok, isTrue, reason: '$r');
    final lineas = [
      for (final p in _subidos(transport))
        if (p['id'] == 'l-1') p,
    ];
    expect(lineas, hasLength(2));
    expect(lineas.first.keys, containsAll(['id', 'recibida']));
    expect(lineas.first.containsKey('tarde'), isFalse);
    expect(lineas.last.keys, containsAll(['id', 'tarde', 'tarde_en']));
    expect(lineas.last.containsKey('recibida'), isFalse);
  });

  test('lo del mismo grupo se sigue fundiendo: la segunda llegada reemplaza al total anterior', () async {
    final (:motor, :transport, :jobs) = _armar();
    transport.seed('linea', [
      {'id': 'l-1', 'sync_version': 1},
    ]);

    await motor.stage('linea', Op.update, {'id': 'l-1', 'recibida': 19}, syncVersion: 1);
    await motor.stage('linea', Op.update, {'id': 'l-1', 'tarde': 1}, syncVersion: 1);
    await motor.stage('linea', Op.update, {'id': 'l-1', 'tarde': 2}, syncVersion: 1);

    expect(await jobs.listPending(), hasLength(2), reason: 'la recepción y un solo «tarde» (el total)');
    expect((await motor.syncNow()).ok, isTrue);
    final lineas = [
      for (final p in _subidos(transport))
        if (p['id'] == 'l-1') p,
    ];
    expect(lineas.map((p) => p['tarde']), [null, 2]);
  });

  test('sin los grupos declarados se funden como siempre (la regla es de cada entidad)', () async {
    final (:motor, :transport, :jobs) = _armar(conGrupos: false);
    transport.seed('linea', [
      {'id': 'l-1', 'sync_version': 1},
    ]);

    await motor.stage('linea', Op.update, {'id': 'l-1', 'recibida': 19}, syncVersion: 1);
    await motor.stage('linea', Op.update, {'id': 'l-1', 'tarde': 1}, syncVersion: 1);

    expect(await jobs.listPending(), hasLength(1));
  });
}
