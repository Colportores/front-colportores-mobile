// Corregir el monto o el medio de un cobro contra las tablas reales (HU-COB-006, vista 30 C, #422 y #587):
// AppDatabase en memoria, mismo esquema y mismos CHECK que en el dispositivo, con el servicio real de
// `house_status`. «Cobro fijo» (27/10), «Corregir off» (28/10) y la decisión del 30/11: no se reprograma una
// cuota sin que ella elija.
import 'dart:convert';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/cobranzas/data/datasources/cobranza_correcciones_table.dart';
import 'package:colportores_mobile/features/cobranzas/data/datasources/cobranza_local_data_source_drift.dart';
import 'package:colportores_mobile/features/cobranzas/data/datasources/cuotas_local_data_source_drift.dart';
import 'package:colportores_mobile/features/cobranzas/data/models/cobranza_model.dart';
import 'package:colportores_mobile/features/cobranzas/data/repositories/correccion_de_cobro_repository_impl.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cuota.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/detalle_del_cobro.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/pedido_de_plan.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'package:colportores_mobile/features/mapa/data/datasources/audit_log_table.dart';
import 'package:colportores_mobile/features/mapa/data/services/house_status_updater_drift.dart';
import 'package:colportores_mobile/features/ventas/data/datasources/venta_local_data_source_drift.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:test/test.dart';

import '../../../../helpers/campo_falsos.dart';
import '../../../../helpers/logger_mudo.dart';
import '../../../../helpers/venta_falsos.dart';

Cobranza cobroDe(
  String id,
  int monto, {
  DateTime? fecha,
  MedioCobranza? medio,
  String venta = 'v-1',
}) => Cobranza(
  id: id,
  ventaId: venta,
  montoCentavos: monto,
  medio: medio ?? MedioCobranza.efectivo,
  fecha: fecha ?? t0,
  auditoria: Auditoria(createdAt: fecha ?? t0, updatedAt: fecha ?? t0, createdBy: 'col-1'),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EncoladorSyncEnMemoria encolador;
  late CobranzaLocalDataSourceDrift local;
  late CuotasLocalDataSourceDrift cuotas;

  // Corrige una hora después del cobro, salvo que el test diga otra cosa.
  final hora = t0.add(const Duration(hours: 1));

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    encolador = EncoladorSyncEnMemoria();
    final casas = HouseStatusUpdaterDrift(db, encolador: encolador);
    local = CobranzaLocalDataSourceDrift(db, encolador: encolador, estadoDeLasCasas: casas);
    cuotas = CuotasLocalDataSourceDrift(db, encolador: encolador, estadoDeLasCasas: casas);
    await sembrarCasa(db);
    await db
        .into(db.personas)
        .insert(
          PersonasCompanion.insert(
            id: 'per-1',
            nombre: 'María',
            apellido: const Value('Fernández'),
            createdAt: t0,
            updatedAt: t0,
          ),
        );
    await VentaLocalDataSourceDrift(
      db,
      encolador: encolador,
      estadoDeLasCasas: casas,
    ).registrar(ventaDe('v-1', monto: 150000), [itemDe('i-1', 'v-1', cantidad: 1, precio: 150000)]);
    await local.registrar(cobroDe('c-1', 60000));
    encolador.encolados.clear();
  });
  tearDown(() => db.close());

  Future<CobranzaFila> fila([String id = 'c-1']) =>
      (db.select(db.cobranzas)..where((c) => c.id.equals(id))).getSingle();
  Future<List<AuditLogFila>> auditoria() => db.select(db.auditLogLocal).get();
  Future<CorreccionDeCobroFila?> correccion([String id = 'c-1']) =>
      (db.select(db.correccionesDeCobro)..where((c) => c.cobranzaId.equals(id))).getSingleOrNull();

  Future<CorreccionHecha> corregir({
    String id = 'c-1',
    int monto = 100000,
    MedioCobranza medio = MedioCobranza.efectivo,
    String colportor = 'col-1',
    DateTime? ahora,
    TipoTarjeta? tipo,
    String? marca,
    String? aprobacion,
    String? referencia,
    String? banco,
  }) => local.corregir(
    cobranzaId: id,
    colportorId: colportor,
    ahora: ahora ?? hora,
    montoCentavos: monto,
    medio: medio,
    tarjetaTipo: tipo,
    tarjetaMarca: marca,
    numeroAprobacion: aprobacion,
    referenciaTransferencia: referencia,
    bancoOrigen: banco,
  );

  /// Un trabajo de la cola del cobro, como lo deja el motor.
  Future<void> jobDeLaCola(
    String id, {
    required String estado,
    required Map<String, Object?> payload,
    String code = '',
    String op = 'update',
    String pk = 'c-1',
  }) async {
    await db.customStatement(
      'INSERT INTO sync_queue (id, client_op_id, entity, op, payload, row_pk, created_at, state, code, message) '
      "VALUES (?, ?, 'cobranza', ?, ?, ?, ?, ?, ?, '')",
      [id, 'op-$id', op, jsonEncode(payload), pk, 1758700000000, estado, code],
    );
    // Un `customStatement` no despierta los `Stream` de Drift: el motor escribe por Drift y sí avisa.
    db.markTablesUpdated({db.syncQueue});
  }

  group('corregir el monto', () {
    test(
      'cambia el monto con la hora del teléfono en `corregido_at` y el saldo se mueve',
      () async {
        expect((await local.ventaConSaldo('v-1'))!.saldoCentavos, 90000);

        final r = await corregir(monto: 100000);

        expect(r.yaEstaba, isFalse);
        final f = await fila();
        expect(f.monto, 100000);
        expect(f.medio, 'EFECTIVO');
        expect(f.corregidoAt, hora);
        expect(f.updatedAt, hora);
        expect(f.anuladoAt, isNull, reason: 'corregir no es anular');
        expect(f.deletedAt, isNull);
        expect(r.detalle.cobranza.corregidoAt, hora);
        expect(r.detalle.venta.saldoCentavos, 50000);
        expect((await local.ventaConSaldo('v-1'))!.saldoCentavos, 50000);
      },
    );

    test('baja el monto y el saldo de la venta sube', () async {
      final r = await corregir(monto: 20000);

      expect(r.detalle.venta.saldoCentavos, 130000);
    });

    test('encola el cobro entero como update, con `corregido_at` y sin motivo', () async {
      await corregir(monto: 100000);

      final c = encolador.encolados.single;
      expect([c.entidad, c.operacion.name], ['cobranza', 'update']);
      expect(c.payload['id'], 'c-1');
      expect(c.payload['monto'], 100000);
      expect(c.payload['corregido_at'], hora.toIso8601String());
      expect(c.payload['anulado_at'], isNull);
      expect(c.payload['motivo_anulacion'], isNull);
    });

    test('deja el evento en el audit_log local, sin monto ni motivo', () async {
      await corregir(monto: 100000);

      final log = (await auditoria()).single;
      expect(log.evento, EventoAuditoriaLocal.cobroCorregido);
      expect(log.uuid, 'c-1');
      expect(log.motivo, isNull);
      expect(log.creadoEn, hora);
      expect('${log.evento}${log.uuid}', isNot(contains('1000')));
    });

    test('recalcula el color de la casa en la misma transacción', () async {
      await db.delete(db.houseStatuses).go();

      await corregir(monto: 100000);

      expect(await db.select(db.houseStatuses).get(), hasLength(1));
    });

    test('guarda cómo estaba el cobro para decir «Antes decía…»', () async {
      final r = await corregir(monto: 100000);

      final c = (await correccion())!;
      expect(c.estado, EstadoCorreccionLocal.aplicada);
      expect(c.corregidaEn, hora);
      expect(c.antes, isNot(contains('Fernández')));
      final antes = r.detalle.antes!;
      expect(antes.montoCentavos, 60000);
      expect(antes.medio, MedioCobranza.efectivo);
      expect(antes.corregidoAt, isNull);
    });

    test('el monto máximo es este cobro más el saldo de la venta, inclusive', () async {
      await expectLater(
        corregir(monto: 150001),
        throwsA(
          isA<CorreccionMayorAlSaldoException>().having((e) => e.maximoCentavos, 'máximo', 150000),
        ),
      );
      expect((await fila()).monto, 60000);
      expect(encolador.encolados, isEmpty);

      final r = await corregir(monto: 150000);

      expect(r.detalle.venta.saldoCentavos, 0);
    });

    test('con otro cobro en la venta, el máximo cuenta solo lo que falta cobrar', () async {
      await local.registrar(cobroDe('c-2', 30000));

      await expectLater(corregir(monto: 120001), throwsA(isA<CorreccionMayorAlSaldoException>()));
      final r = await corregir(monto: 120000);

      expect(r.detalle.venta.saldoCentavos, 0);
    });
  });

  group('corregir el medio', () {
    test('de efectivo a tarjeta guarda los datos de la tarjeta y sube el cobro entero', () async {
      final r = await corregir(
        monto: 60000,
        medio: MedioCobranza.tarjeta,
        tipo: TipoTarjeta.debito,
        marca: 'Visa',
        aprobacion: '4471',
      );

      final f = await fila();
      expect(
        [f.monto, f.medio, f.tarjetaTipo, f.tarjetaMarca, f.numeroAprobacion],
        [60000, 'TARJETA', 'DEBITO', 'Visa', '4471'],
      );
      expect(r.detalle.cobranza.medio, MedioCobranza.tarjeta);
      final p = encolador.encolados.single.payload;
      expect(
        [p['medio'], p['tarjeta_tipo'], p['tarjeta_marca'], p['numero_aprobacion']],
        ['TARJETA', 'DEBITO', 'Visa', '4471'],
      );
      expect(p['referencia_transferencia'], isNull);
    });

    test(
      'de tarjeta a efectivo descarta los datos de la tarjeta (el servidor los rechazaría)',
      () async {
        await corregir(
          monto: 60000,
          medio: MedioCobranza.tarjeta,
          tipo: TipoTarjeta.credito,
          marca: 'OCA',
          aprobacion: '1',
        );
        encolador.encolados.clear();

        await corregir(monto: 60000, ahora: hora.add(const Duration(minutes: 5)));

        final f = await fila();
        expect(
          [f.medio, f.tarjetaTipo, f.tarjetaMarca, f.numeroAprobacion],
          ['EFECTIVO', null, null, null],
        );
      },
    );

    test('de tarjeta a transferencia deja solo los datos de la transferencia', () async {
      await corregir(monto: 60000, medio: MedioCobranza.tarjeta, tipo: TipoTarjeta.debito);

      await corregir(
        monto: 60000,
        medio: MedioCobranza.transferencia,
        tipo: TipoTarjeta.debito,
        marca: 'Visa',
        referencia: '88213',
        banco: 'BROU',
        ahora: hora.add(const Duration(minutes: 5)),
      );

      final f = await fila();
      expect(
        [f.medio, f.tarjetaTipo, f.tarjetaMarca, f.referenciaTransferencia, f.bancoOrigen],
        ['TRANSFERENCIA', null, null, '88213', 'BROU'],
      );
    });

    test('el ticket ligado al cobro no se toca: una corrección nunca pierde un ticket', () async {
      await db.customStatement(
        'INSERT INTO ticket (id, tipo, estado, created_at, updated_at) '
        "VALUES ('t-1', 'COBRO_TARJETA', 'PENDIENTE', 1, 1)",
      );
      await db.customStatement("UPDATE cobranza SET ticket_id = 't-1' WHERE id = 'c-1'");

      await corregir(monto: 60000, medio: MedioCobranza.transferencia, referencia: '1');

      expect((await fila()).ticketId, 't-1');
    });
  });

  group('un doble toque o un reintento', () {
    test('con lo mismo que ya tiene no escribe ni encola nada y dice lo mismo', () async {
      await corregir(monto: 100000);
      encolador.encolados.clear();
      final antes = await fila();

      final r = await corregir(monto: 100000, ahora: hora.add(const Duration(hours: 2)));

      expect(r.yaEstaba, isTrue);
      expect(await fila(), antes);
      expect(encolador.encolados, isEmpty);
      expect(await auditoria(), hasLength(1));
    });

    test('se acepta aunque la ventana ya haya pasado', () async {
      await corregir(monto: 100000);

      final r = await corregir(monto: 100000, ahora: t0.add(const Duration(days: 10)));

      expect(r.yaEstaba, isTrue);
    });

    test('dos correcciones seguidas dejan la última y no se pisan', () async {
      await corregir(monto: 100000);
      await corregir(monto: 90000, ahora: hora.add(const Duration(minutes: 1)));

      final f = await fila();
      expect(f.monto, 90000);
      expect(f.corregidoAt, hora.add(const Duration(minutes: 1)));
      expect(encolador.encolados, hasLength(2));
      expect((await local.ventaConSaldo('v-1'))!.saldoCentavos, 60000);
    });
  });

  group('cuándo no se corrige', () {
    test('la ventana es de 72 h desde el cobro, inclusive', () async {
      final r = await corregir(ahora: t0.add(const Duration(hours: 72)));

      expect(r.detalle.cobranza.corregidoAt, t0.add(const Duration(hours: 72)));
    });

    test('pasadas las 72 h no cambia nada: ni fila, ni cola, ni audit_log, ni «antes»', () async {
      await expectLater(
        corregir(ahora: t0.add(const Duration(hours: 72, seconds: 1))),
        throwsA(isA<CorreccionFueraDePlazoException>()),
      );

      final f = await fila();
      expect([f.monto, f.corregidoAt], [60000, null]);
      expect(encolador.encolados, isEmpty);
      expect(await auditoria(), isEmpty);
      expect(await correccion(), isNull);
    });

    test('la ventana corre desde la fecha del cobro, no desde cuando se cargó', () async {
      await local.registrar(cobroDe('c-2', 1000, fecha: t0.add(const Duration(hours: 1))));
      encolador.encolados.clear();

      await expectLater(
        corregir(id: 'c-2', ahora: t0.add(const Duration(hours: 73, minutes: 1))),
        throwsA(isA<CorreccionFueraDePlazoException>()),
      );
    });

    test('con el ticket validado por el coordinador queda fijo (30C-10)', () async {
      await db.customStatement(
        'INSERT INTO ticket (id, tipo, estado, created_at, updated_at) '
        "VALUES ('t-1', 'COBRO_TARJETA', 'VALIDADO', 1, 1)",
      );
      await db.customStatement("UPDATE cobranza SET ticket_id = 't-1' WHERE id = 'c-1'");

      await expectLater(corregir(), throwsA(isA<CorreccionConTicketValidadoException>()));

      expect((await fila()).monto, 60000);
      expect(encolador.encolados, isEmpty);
    });

    test('con el ticket por validar todavía se corrige', () async {
      await db.customStatement(
        'INSERT INTO ticket (id, tipo, estado, created_at, updated_at) '
        "VALUES ('t-1', 'COBRO_TARJETA', 'PENDIENTE', 1, 1)",
      );
      await db.customStatement("UPDATE cobranza SET ticket_id = 't-1' WHERE id = 'c-1'");

      final r = await corregir();

      expect(r.detalle.cobranza.corregidoAt, hora);
    });

    test('un cobro anulado ya quedó fijo', () async {
      await local.anular(
        cobranzaId: 'c-1',
        motivo: MotivoDeAnulacion.montoEquivocado,
        colportorId: 'col-1',
        ahora: hora,
      );
      encolador.encolados.clear();

      await expectLater(corregir(), throwsA(isA<CobroFijoException>()));

      expect(encolador.encolados, isEmpty);
    });

    test('un cobro que no está, uno dado de baja o uno de otra cuenta no se corrigen', () async {
      await expectLater(corregir(id: 'nada'), throwsA(isA<CobroAusenteException>()));
      await expectLater(corregir(colportor: 'col-2'), throwsA(isA<CobroAusenteException>()));
      await db.customStatement('UPDATE cobranza SET deleted_at = 1 WHERE id = ?', ['c-1']);
      await expectLater(corregir(), throwsA(isA<CobroAusenteException>()));

      expect(encolador.encolados, isEmpty);
    });

    test(
      'si el encolado falla se revierte todo: el cobro sigue como estaba y sin «antes»',
      () async {
        encolador.fallarCon = StateError('cola');

        await expectLater(corregir(), throwsA(isA<StateError>()));

        final f = await fila();
        expect([f.monto, f.corregidoAt], [60000, null]);
        expect(await auditoria(), isEmpty);
        expect(await correccion(), isNull);
        expect((await local.ventaConSaldo('v-1'))!.saldoCentavos, 90000);
        encolador.fallarCon = null;
        await corregir();
        expect((await fila()).monto, 100000);
      },
    );
  });

  group('«antes» mientras el servidor no confirma', () {
    test(
      'una segunda corrección sin confirmar la primera conserva lo que tiene el servidor',
      () async {
        await jobDeLaCola(
          'q-1',
          estado: 'PENDING',
          payload: {'corregido_at': hora.toIso8601String()},
        );
        await corregir(monto: 100000);
        await jobDeLaCola(
          'q-2',
          estado: 'PENDING',
          payload: {'corregido_at': hora.toIso8601String()},
        );

        await corregir(monto: 90000, ahora: hora.add(const Duration(minutes: 1)));

        final c = (await correccion())!;
        expect((jsonDecode(c.antes) as Map<String, Object?>)['monto'], 60000);
        expect(c.corregidaEn, hora.add(const Duration(minutes: 1)));
      },
    );

    test('con la anterior ya confirmada, la nueva guarda lo que dejó esa', () async {
      await corregir(monto: 100000);
      await jobDeLaCola('q-1', estado: 'DONE', payload: {'corregido_at': hora.toIso8601String()});

      await corregir(monto: 90000, ahora: hora.add(const Duration(minutes: 1)));

      expect((jsonDecode((await correccion())!.antes) as Map<String, Object?>)['monto'], 100000);
    });
  });

  group('detalle', () {
    test('un cobro corregido trae cómo estaba; uno sin corregir, no', () async {
      expect((await local.detalle('c-1'))!.antes, isNull);

      await corregir(monto: 100000, medio: MedioCobranza.tarjeta, tipo: TipoTarjeta.credito);

      final d = (await local.detalle('c-1'))!;
      expect(d.antes!.montoCentavos, 60000);
      expect(d.antes!.medio, MedioCobranza.efectivo);
      expect(d.cobranza.tarjetaTipo, TipoTarjeta.credito);
      expect(d.rechazoDeLaCorreccion, isNull);
      expect(d.saldoSinElCobroCentavos, 150000);
    });
  });

  group('con un plan de cuotas', () {
    // Venta de $ 2.500; plan de tres cuotas armado el 23/10; el cobro es del 24/10.
    final armado = DateTime.utc(2026, 10, 23, 14);
    final cobro = DateTime.utc(2026, 10, 24, 12);
    final unaHoraDespues = cobro.add(const Duration(hours: 1));

    Future<void> armarElPlan({List<DateTime>? fechas}) async {
      await VentaLocalDataSourceDrift(
        db,
        encolador: encolador,
        estadoDeLasCasas: HouseStatusUpdaterDrift(db, encolador: encolador),
      ).registrar(ventaDe('v-2', monto: 250000, talonario: 'T-2'), [
        itemDe('i-2', 'v-2', cantidad: 1, precio: 250000),
      ]);
      final f = fechas ?? [for (var i = 0; i < 3; i++) DateTime(2026, 10, 26 + 7 * i, 10)];
      await cuotas.crearPlan(
        NuevoPlanDeCuotas(
          ventaId: 'v-2',
          colportorId: 'col-1',
          ahora: armado,
          cuotas: [
            for (var i = 0; i < 3; i++)
              NuevaCuota(
                agendaId: 'q-${i + 1}',
                fecha: f[i],
                montoCentavos: const [83300, 83300, 83400][i],
              ),
          ],
        ),
      );
      await local.registrar(cobroDe('p-1', 83300, fecha: cobro, venta: 'v-2'));
      encolador.encolados.clear();
    }

    Future<List<String>> estados() async => [
      for (final f in await (db.select(db.agendas)..orderBy([(a) => OrderingTerm.asc(a.id)])).get())
        f.estado,
    ];

    test(
      'bajar el monto reabre la cuota que cubría, que queda parcial, y pregunta por ella',
      () async {
        await armarElPlan();
        expect(await estados(), ['CUMPLIDA', 'PROGRAMADA', 'PROGRAMADA']);

        final r = await corregir(id: 'p-1', monto: 40000, ahora: unaHoraDespues);

        expect(await estados(), ['PROGRAMADA', 'PROGRAMADA', 'PROGRAMADA']);
        expect(r.cuotasPorReprogramar, hasLength(1));
        final q = r.cuotasPorReprogramar.single;
        expect([q.numero, q.pagadoCentavos, q.faltanCentavos], [1, 40000, 43300]);
        expect(q.situacion(unaHoraDespues), SituacionDeCuota.parcial);
        expect(encolador.encolados.map((c) => '${c.entidad}:${c.operacion.name}'), [
          'cobranza:update',
          'agenda:update',
        ]);
        expect(r.detalle.venta.saldoCentavos, 250000 - 40000);
      },
    );

    test('no reprograma nada solo: la cuota conserva su fecha y su monto', () async {
      await armarElPlan();
      final fechaAntes = (await cuotas.leerPlan('v-2'))!.cuotas.first.fecha;

      await corregir(id: 'p-1', monto: 40000, ahora: unaHoraDespues);

      final plan = (await cuotas.leerPlan('v-2'))!;
      expect(plan.cuotas.first.fecha, fechaAntes);
      expect(plan.cuotas.first.montoCentavos, 83300);
    });

    test(
      'la cuenta de antes de guardar dice lo mismo que lo que pasa al guardar (30C-13)',
      () async {
        await armarElPlan();

        final previa = await local.cuotasQueQuedanSinCubrir(
          cobranzaId: 'p-1',
          montoCentavos: 40000,
          ahora: unaHoraDespues,
        );
        expect(await estados(), [
          'CUMPLIDA',
          'PROGRAMADA',
          'PROGRAMADA',
        ], reason: 'no escribió nada');
        final r = await corregir(id: 'p-1', monto: 40000, ahora: unaHoraDespues);

        expect(previa.map((c) => c.agendaId), ['q-1']);
        expect(previa.single.faltanCentavos, 43300);
        expect(r.cuotasPorReprogramar.map((c) => c.agendaId), ['q-1']);
        expect(encolador.encolados, isNotEmpty);
      },
    );

    test('subir el monto no reabre nada ni pregunta nada', () async {
      await armarElPlan();

      final previa = await local.cuotasQueQuedanSinCubrir(
        cobranzaId: 'p-1',
        montoCentavos: 90000,
        ahora: unaHoraDespues,
      );
      final r = await corregir(id: 'p-1', monto: 90000, ahora: unaHoraDespues);

      expect(previa, isEmpty);
      expect(r.cuotasPorReprogramar, isEmpty);
      expect(await estados(), ['CUMPLIDA', 'PROGRAMADA', 'PROGRAMADA']);
    });

    test('subir el monto cierra la cuota que ahora cubre, y sube', () async {
      await armarElPlan();
      await corregir(id: 'p-1', monto: 40000, ahora: unaHoraDespues);
      encolador.encolados.clear();

      await corregir(
        id: 'p-1',
        monto: 83300,
        ahora: unaHoraDespues.add(const Duration(minutes: 5)),
      );

      expect(await estados(), ['CUMPLIDA', 'PROGRAMADA', 'PROGRAMADA']);
      expect(encolador.encolados.map((c) => c.entidad), ['cobranza', 'agenda']);
    });

    test('una cuota que vuelve vencida también se pregunta, sin «La que ya estaba»', () async {
      await armarElPlan(
        fechas: [DateTime(2026, 10, 24, 10), DateTime(2026, 10, 31, 10), DateTime(2026, 11, 7, 10)],
      );
      // Se corrige el 26/10 (dentro de las 72 h del cobro del 24/10 a mediodía): la primera cuota ya venció.
      final ahora = DateTime.utc(2026, 10, 26, 15);

      final r = await corregir(id: 'p-1', monto: 40000, ahora: ahora);

      expect(r.cuotasPorReprogramar, hasLength(1));
      expect(r.cuotasPorReprogramar.single.situacion(ahora), SituacionDeCuota.vencida);
    });

    test(
      'una cuota que vuelve agendada, sin nada pagado y a tiempo, no necesita decisión',
      () async {
        await armarElPlan();
        // Una cuota reabierta sin nada pagado y con su día por delante no necesita decisión.
        final plan = (await cuotas.leerPlan('v-2'))!;
        final sinPagar = [
          Cuota(
            agendaId: 'x',
            numero: 2,
            fecha: DateTime(2030, 1, 1),
            montoCentavos: 100,
            estado: plan.cuotas.first.estado,
          ),
        ];
        expect(CuotasLocalDataSourceDrift.porReprogramar(sinPagar, {'x'}, unaHoraDespues), isEmpty);
      },
    );

    test('una venta sin plan no pregunta nada', () async {
      final previa = await local.cuotasQueQuedanSinCubrir(
        cobranzaId: 'c-1',
        montoCentavos: 10000,
        ahora: hora,
      );
      final r = await corregir(monto: 10000);

      expect(previa, isEmpty);
      expect(r.cuotasPorReprogramar, isEmpty);
    });
  });

  group('el servidor rechaza la corrección (30C-09)', () {
    Future<void> rechazar({String codigo = 'CB007', DateTime? corregidoAt}) => jobDeLaCola(
      'q-1',
      estado: 'INVALID',
      code: codigo,
      payload: {'corregido_at': (corregidoAt ?? hora).toIso8601String(), 'anulado_at': null},
    );

    test('el cobro vuelve a como estaba, queda fijo y dice el código', () async {
      await corregir(monto: 100000, medio: MedioCobranza.tarjeta, tipo: TipoTarjeta.debito);
      encolador.encolados.clear();
      await rechazar();

      final hechas = await local.deshacerCorreccionesRechazadas(
        ahora: hora.add(const Duration(minutes: 3)),
      );

      expect(hechas, ['c-1']);
      final f = await fila();
      expect([f.monto, f.medio, f.tarjetaTipo, f.corregidoAt], [60000, 'EFECTIVO', null, null]);
      expect(f.updatedAt, hora.add(const Duration(minutes: 3)));
      expect((await local.ventaConSaldo('v-1'))!.saldoCentavos, 90000);
      final c = (await correccion())!;
      expect([c.estado, c.codigoRechazo], [EstadoCorreccionLocal.rechazada, 'CB007']);
      expect(encolador.encolados, isEmpty, reason: 'el servidor nunca aplicó la corrección');
      final d = (await local.detalle('c-1'))!;
      expect(d.rechazoDeLaCorreccion, 'CB007');
      expect(d.correccionRechazada, isTrue);
      expect(d.antes, isNull);
      expect(
        (await auditoria()).map((a) => a.evento),
        contains(EventoAuditoriaLocal.cobroCorreccionRechazada),
      );
    });

    test('llamarla de nuevo no hace nada de más', () async {
      await corregir(monto: 100000);
      await rechazar();
      await local.deshacerCorreccionesRechazadas(ahora: hora);
      final antes = await fila();

      final otra = await local.deshacerCorreccionesRechazadas(
        ahora: hora.add(const Duration(minutes: 9)),
      );

      expect(otra, isEmpty);
      expect(await fila(), antes);
    });

    test('un cobro cuya corrección rechazó el servidor ya no se corrige', () async {
      await corregir(monto: 100000);
      await rechazar();
      await local.deshacerCorreccionesRechazadas(ahora: hora);

      await expectLater(
        corregir(monto: 70000, ahora: hora.add(const Duration(minutes: 5))),
        throwsA(isA<CobroFijoException>()),
      );
    });

    test(
      'si el pull ya trajo la fila del servidor, manda el servidor y solo se marca el rechazo',
      () async {
        await corregir(monto: 100000);
        // La fila bajó del servidor con otra corrección (otro `corregido_at`).
        await db.customStatement(
          'UPDATE cobranza SET monto = 80000, corregido_at = ? WHERE id = ?',
          [hora.add(const Duration(hours: 1)).millisecondsSinceEpoch, 'c-1'],
        );
        await rechazar();

        await local.deshacerCorreccionesRechazadas(ahora: hora.add(const Duration(hours: 2)));

        expect((await fila()).monto, 80000);
        expect((await correccion())!.estado, EstadoCorreccionLocal.rechazada);
      },
    );

    test('un rechazo que no es de una corrección (una anulación) no toca el cobro', () async {
      await corregir(monto: 100000);
      await jobDeLaCola(
        'q-9',
        estado: 'INVALID',
        code: 'CB009',
        payload: {'corregido_at': hora.toIso8601String(), 'anulado_at': hora.toIso8601String()},
      );

      final hechas = await local.deshacerCorreccionesRechazadas(ahora: hora);

      expect(hechas, isEmpty);
      expect((await fila()).monto, 100000);
      expect((await correccion())!.estado, EstadoCorreccionLocal.aplicada);
    });

    test('vuelve también las cuotas: la que la corrección había cerrado se reabre', () async {
      // Un plan armado después del primer cobro: solo cuenta lo que se cobra desde entonces.
      await cuotas.crearPlan(
        NuevoPlanDeCuotas(
          ventaId: 'v-1',
          colportorId: 'col-1',
          ahora: t0.add(const Duration(minutes: 30)),
          cuotas: [
            NuevaCuota(agendaId: 'q-1', fecha: DateTime(2026, 11, 2, 10), montoCentavos: 70000),
            NuevaCuota(agendaId: 'q-2', fecha: DateTime(2026, 11, 9, 10), montoCentavos: 20000),
          ],
        ),
      );
      final corrigio = t0.add(const Duration(minutes: 50));
      await local.registrar(cobroDe('c-3', 10000, fecha: t0.add(const Duration(minutes: 35))));
      await corregir(id: 'c-3', monto: 70000, ahora: corrigio);
      Future<List<String>> estados() async => [
        for (final f in await (db.select(
          db.agendas,
        )..orderBy([(a) => OrderingTerm.asc(a.id)])).get())
          f.estado,
      ];
      expect(await estados(), ['CUMPLIDA', 'PROGRAMADA']);
      await jobDeLaCola(
        'q-7',
        estado: 'INVALID',
        code: 'CB009',
        pk: 'c-3',
        payload: {'corregido_at': corrigio.toIso8601String(), 'anulado_at': null},
      );

      await local.deshacerCorreccionesRechazadas(ahora: t0.add(const Duration(minutes: 60)));

      expect((await fila('c-3')).monto, 10000);
      expect(await estados(), ['PROGRAMADA', 'PROGRAMADA']);
    });
  });

  group('el disparo con la app abierta', () {
    test('un trabajo que vuelve INVALID devuelve el cobro a como estaba, solo', () async {
      await corregir(monto: 100000);
      final contenedor = ProviderContainer(
        overrides: [
          dbLocalProvider.overrideWithValue(db),
          cobranzaLocalProvider.overrideWithValue(local),
          relojCobroProvider.overrideWithValue(() => hora.add(const Duration(minutes: 3))),
        ],
      );
      addTearDown(contenedor.dispose);
      contenedor.listen(correccionesRechazadasProvider, (_, _) {});

      await jobDeLaCola(
        'q-1',
        estado: 'INVALID',
        code: 'CB007',
        payload: {'corregido_at': hora.toIso8601String(), 'anulado_at': null},
      );
      for (var i = 0; i < 150; i++) {
        if ((await correccion())!.estado == EstadoCorreccionLocal.rechazada) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect((await correccion())!.estado, EstadoCorreccionLocal.rechazada);
      expect((await fila()).monto, 60000);
    });

    test(
      'la cuenta de lo que hay para deshacer sube con el rechazo y baja al deshacerlo',
      () async {
        await corregir(monto: 100000);
        final cuentas = <int>[];
        final suscripcion = local.observarCorreccionesPorDeshacer().listen(cuentas.add);
        addTearDown(suscripcion.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        await jobDeLaCola(
          'q-1',
          estado: 'INVALID',
          code: 'CB009',
          payload: {'corregido_at': hora.toIso8601String(), 'anulado_at': null},
        );
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await local.deshacerCorreccionesRechazadas(ahora: hora);
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(cuentas, [0, 1, 0]);
      },
    );
  });

  group('repositorio', () {
    test('traduce cada rechazo a su falla y nunca lanza', () async {
      final repo = CorreccionDeCobroRepositoryImpl(local, logger: loggerMudo());
      Future<String> codigo({
        String id = 'c-1',
        int monto = 100000,
        DateTime? ahora,
        String colportor = 'col-1',
      }) async => (await repo.corregir(
        cobranzaId: id,
        colportorId: colportor,
        ahora: ahora ?? hora,
        montoCentavos: monto,
        medio: MedioCobranza.efectivo,
      )).fold((f) => f.codigo, (_) => 'ok');

      expect(
        await codigo(ahora: t0.add(const Duration(days: 5))),
        'COBRO_CORRECCION_FUERA_DE_PLAZO',
      );
      expect(await codigo(id: 'nada'), 'COBRO_AUSENTE');
      expect(await codigo(monto: 999999), 'COBRO_CORRECCION_MAYOR_AL_SALDO');
      encolador.fallarCon = StateError('cola');
      expect(await codigo(), 'COBRO_NO_CORREGIDO');
      encolador.fallarCon = null;
      expect(await codigo(), 'ok');
      await local.anular(
        cobranzaId: 'c-1',
        motivo: MotivoDeAnulacion.otro,
        colportorId: 'col-1',
        ahora: hora,
        justificacion: 'x',
      );
      expect(await codigo(monto: 90000), 'COBRO_FIJO');
    });

    test('con el ticket validado dice COBRO_CORRECCION_TICKET_VALIDADO', () async {
      final repo = CorreccionDeCobroRepositoryImpl(local, logger: loggerMudo());
      await db.customStatement(
        'INSERT INTO ticket (id, tipo, estado, created_at, updated_at) '
        "VALUES ('t-1', 'COBRO_TARJETA', 'VALIDADO', 1, 1)",
      );
      await db.customStatement("UPDATE cobranza SET ticket_id = 't-1' WHERE id = 'c-1'");

      final r = await repo.corregir(
        cobranzaId: 'c-1',
        colportorId: 'col-1',
        ahora: hora,
        montoCentavos: 100000,
        medio: MedioCobranza.efectivo,
      );

      expect(r.fold((f) => f.codigo, (_) => 'ok'), 'COBRO_CORRECCION_TICKET_VALIDADO');
    });
  });

  group('modelo', () {
    test('un cobro sin corregir sube `corregido_at` vacío y uno corregido sube la hora', () {
      final sin = CobranzaModel.toJson(cobroDe('c-1', 100));
      final con = CobranzaModel.toJson(
        Cobranza(
          id: 'c-1',
          ventaId: 'v-1',
          montoCentavos: 100,
          medio: MedioCobranza.efectivo,
          fecha: t0,
          corregidoAt: t0,
          auditoria: Auditoria(createdAt: t0, updatedAt: t0),
        ),
      );

      expect(sin['corregido_at'], isNull);
      expect(con['corregido_at'], t0.toIso8601String());
      expect(sin.keys, contains('corregido_at'));
    });
  });
}
