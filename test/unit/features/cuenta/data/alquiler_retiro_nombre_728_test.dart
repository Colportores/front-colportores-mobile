// El nombre de quien retiró en los pagos del alquiler (38C·03, #728) contra la base real: el
// `validado_por` del depósito (o el `revisado_por` del ticket) se busca en `campania_coordinador`.
// Solo el retiro validado lleva nombre; sin el id en la lista no se inventa.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/features/cuenta/data/datasources/alquiler_local_data_source_drift.dart';
import 'package:colportores_mobile/features/cuenta/domain/entities/alquiler.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:test/test.dart';

import '../../../../helpers/logger_mudo.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late AlquilerLocalDataSourceDrift fuente;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    fuente = AlquilerLocalDataSourceDrift(db);
    await db.customStatement(
      'INSERT INTO campania (id, nombre, fecha_inicio, alquiler_monto, created_at, updated_at) '
      "VALUES ('c-1', 'Primavera', '2026-09-01', 1850000, 1, 1)",
    );
    await db.customStatement(
      'INSERT INTO campania_colportor (id, campania_id, usuario_id, created_at, updated_at) '
      "VALUES ('cc-1', 'c-1', 'col-1', 1, 1)",
    );
  });
  tearDown(() => db.close());

  Future<void> coordinador(
    String usuarioId, {
    String nombre = 'Marta',
    String apellido = 'Pérez',
    bool baja = false,
  }) => db.customStatement(
    'INSERT INTO campania_coordinador (id, campania_id, usuario_id, nombre, apellido, created_at, '
    "updated_at, deleted_at) VALUES ('co-$usuarioId', 'c-1', '$usuarioId', '$nombre', '$apellido', 1, 1, "
    '${baja ? 9 : 'NULL'})',
  );

  var n = 0;
  Future<void> pago({
    String destino = 'RETIRO_COORDINADOR',
    bool validado = true,
    String? validadoPor,
    bool rechazado = false,
  }) {
    n++;
    return db.customStatement(
      'INSERT INTO deposito (id, monto, fecha, destino, concepto, campania_id, validado_en, validado_por, '
      'rechazado_en, ticket_id, created_at, updated_at) '
      "VALUES ('d-$n', 600000, ${DateTime.utc(2026, 10, 15, 12).millisecondsSinceEpoch}, '$destino', "
      "'ALQUILER', 'c-1', ${validado ? 5 : 'NULL'}, "
      "${validadoPor == null ? 'NULL' : "'$validadoPor'"}, ${rechazado ? 6 : 'NULL'}, "
      "${destino == 'RETIRO_COORDINADOR' ? 'NULL' : "'t-$n'"}, 1, 1)",
    );
  }

  Future<List<PagoDeAlquiler>> pagos() async => (await fuente.leer('col-1')).campanias.single.pagos;

  test('dado un retiro validado por un coordinador de la lista, el pago dice su nombre', () async {
    await coordinador('u-marta');
    await pago(validadoPor: 'u-marta');

    expect((await pagos()).single.retiroNombre, 'Marta Pérez');
  });

  test('dado un coordinador que no está en la lista, no hay nombre', () async {
    await coordinador('u-otra');
    await pago(validadoPor: 'u-marta');

    expect((await pagos()).single.retiroNombre, isNull);
  });

  test('dado que la lista todavía no bajó, no hay nombre', () async {
    await pago(validadoPor: 'u-marta');

    expect((await pagos()).single.retiroNombre, isNull);
  });

  test(
    'dado un coordinador dado de baja de la campaña, no hay nombre (P2: no se trae lo que no se tiene)',
    () async {
      await coordinador('u-marta', baja: true);
      await pago(validadoPor: 'u-marta');

      expect((await pagos()).single.retiroNombre, isNull);
    },
  );

  test('dado un depósito de oficina validado, no lleva nombre de retiro', () async {
    await coordinador('u-marta');
    await pago(destino: 'OFICINA', validadoPor: 'u-marta');

    expect((await pagos()).single.retiroNombre, isNull);
  });

  test('dado un retiro por validar o rechazado, no lleva nombre', () async {
    await coordinador('u-marta');
    await pago(validado: false, validadoPor: 'u-marta');
    await pago(rechazado: true, validadoPor: 'u-marta');

    final lista = await pagos();
    expect(lista, hasLength(2));
    expect(lista.map((p) => p.retiroNombre), everyElement(isNull));
  });

  test('dado un perfil sin nombre ni apellido, no hay nombre', () async {
    await coordinador('u-marta', nombre: '', apellido: '');
    await pago(validadoPor: 'u-marta');

    expect((await pagos()).single.retiroNombre, isNull);
  });

  test(
    'cuando baja la lista de coordinadores, el flujo del alquiler emite con el nombre',
    () async {
      await pago(validadoPor: 'u-marta');
      final emisiones = <String?>[];
      final sub = fuente
          .observar('col-1')
          .listen((a) => emisiones.add(a.campanias.single.pagos.single.retiroNombre));
      await pumpEventQueue();
      await coordinador('u-marta');
      // Un `customStatement` no despierta los `Stream` de Drift: lo avisa la réplica real al bajar.
      db.markTablesUpdated({db.campaniaCoordinadores});
      await pumpEventQueue();
      await sub.cancel();

      expect(emisiones.first, isNull);
      expect(emisiones.last, 'Marta Pérez');
    },
  );
}
