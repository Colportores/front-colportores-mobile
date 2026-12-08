// La semilla del recorrido de iOS (#815, `integration_test/recorrido/semilla.dart`) corrida sin simulador:
// sobre una base de Drift en memoria y los providers reales de la app. Lo que se mira es lo que después ve
// el recorrido: que no lance, que sea idempotente, y que los lectores reales (personas para vender, precios
// de la venta, cuenta, historial de la casa, agenda, pedidos, tickets, deuda, transferencias, entregas,
// cuotas, alquiler, jornada) vean lo sembrado con los ids que usan las visitas.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/consulta_agenda_providers.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/detalle_agenda_providers.dart';
import 'package:colportores_mobile/features/auth/domain/entities/sesion.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'package:colportores_mobile/features/cuenta/presentation/providers/cuenta_providers.dart';
import 'package:colportores_mobile/features/cuenta/presentation/providers/deuda_casa_providers.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_actual_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/duplicados_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/historial_de_la_casa_providers.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:colportores_mobile/features/tickets/presentation/providers/tickets_providers.dart';
import 'package:colportores_mobile/features/transferencias/presentation/providers/transferencias_providers.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/precios_de_la_venta.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/entrega_providers.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../integration_test/recorrido/semilla.dart';
import '../../helpers/logger_mudo.dart';

const _yo = 'col-semilla-1';

class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

class _SesionFija extends SesionNotifier {
  @override
  Future<Sesion?> build() async => Sesion(
    usuarioId: _yo,
    email: 'demo@colportores.app',
    accessToken: 'jwt',
    expiraEn: DateTime.utc(2030),
  );
}

/// Lee el primer valor de un provider de streams (sin que se desarme antes de tiempo).
Future<T> _leer<T>(ProviderContainer c, StreamProvider<T> provider) async {
  final suscripcion = c.listen(provider, (_, _) {});
  try {
    return await c.read(provider.future);
  } finally {
    suscripcion.close();
    // Un provider que se desarma no se vuelve a leer en la misma vuelta: se espera a que se vaya.
    await pumpEventQueue();
  }
}

void main() {
  late AppDatabase db;
  late ProviderContainer c;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    c = ProviderContainer(
      overrides: [
        dbLocalProvider.overrideWith(() => _DbFija(db)),
        sesionProvider.overrideWith(_SesionFija.new),
        encoladorSyncProvider.overrideWithValue(EncoladorSyncEnMemoria()),
      ],
    );
    c.read(sesionProvider);
  });

  tearDown(() async {
    c.dispose();
    await db.close();
  });

  Future<void> sembrar() async {
    await c.read(sesionProvider.future);
    await sembrarEnContenedor(c);
  }

  Future<int> contar(String tabla) async =>
      (await db.customSelect('SELECT COUNT(*) AS n FROM $tabla').getSingle()).read<int>('n');

  test('no lanza y deja el colportor de la sesión en `sembrado`', () async {
    await sembrar();
    expect(sembrado.colportorId, _yo);
  });

  test('es idempotente: sembrar dos veces deja las mismas filas', () async {
    await sembrar();
    const tablas = [
      'ubicacion',
      'espacio',
      'persona',
      'espacio_persona',
      'nota',
      'visita',
      'agenda',
      'venta',
      'venta_item',
      'cobranza',
      'entrega',
      'deposito',
      'ticket',
      'pedido_casa_editora',
      'pedido_item',
      'transferencia_stock',
      'jornada',
      'precio_general',
      'producto',
      'house_status',
    ];
    final antes = {for (final t in tablas) t: await contar(t)};
    final itemsAntes = sembrado.itemDe(IdsDemo.ventaSaldo, IdsDemo.pConflicto);
    await sembrar();
    final despues = {for (final t in tablas) t: await contar(t)};
    expect(despues, antes);
    expect(sembrado.itemDe(IdsDemo.ventaSaldo, IdsDemo.pConflicto), itemsAntes);
  });

  test('las personas para vender son las cuatro de la demo, con sus vínculos', () async {
    await sembrar();
    final personas = await _leer(c, personasParaVenderProvider(_yo));
    expect(
      {for (final p in personas) p.espacioPersonaId},
      {IdsDemo.epMaria, IdsDemo.epPedro, IdsDemo.epJorge, IdsDemo.epLucia},
    );
  });

  test(
    'los precios de la venta salen completos (libros, colecciones, precio por ciudad)',
    () async {
      await sembrar();
      final precios = await c.read(
        preciosDeLaVentaProvider((colportorId: _yo, espacioPersonaId: IdsDemo.epMaria)).future,
      );
      expect(precios, isA<PreciosVigentes>());
      final ciudad = (precios as PreciosVigentes).ciudad;
      expect(ciudad.campaniaNombre, 'Campaña Primavera 2026');
      expect(ciudad.nombre, 'Montevideo');
      expect(ciudad.campaniaCiudadId, IdsDemo.campaniaCiudad);
    },
  );

  test('la cuenta tiene plata en mano y por cobrar, y la tarjeta de depositado', () async {
    await sembrar();
    final resumen = await _leer(c, resumenDeCuentaProvider(_yo));
    expect(resumen.enMano.totalCentavos, greaterThan(0));
    expect(resumen.porCobrar.totalCentavos, greaterThan(0));
    expect(resumen.depositado, isNotNull);
    final alquiler = await _leer(c, alquilerDelColportorProvider(_yo));
    expect(alquiler.campanias, isNotEmpty);
  });

  test('el historial de la casa de María tiene la visita, las ventas y los cobros', () async {
    await sembrar();
    final eventos = await _leer(c, historialDeLaCasaProvider(IdsDemo.espMataojo));
    final tipos = eventos.map((e) => e.runtimeType.toString());
    expect(tipos.where((t) => t == 'VisitaDeLaCasa'), hasLength(1));
    expect(tipos.where((t) => t == 'VentaDeLaCasa'), hasLength(3));
    expect(tipos.where((t) => t == 'CobroDeLaCasa'), hasLength(3));
  });

  test('la agenda de mañana: la entrevista de María, la entrega y las cuotas', () async {
    await sembrar();
    final hoy = DateTime.now();
    final agenda = await _leer(
      c,
      agendaLeidaProvider((colportorId: _yo, inicioDeHoy: DateTime(hoy.year, hoy.month, hoy.day))),
    );
    final ids = {for (final i in agenda) i.agenda.id};
    expect(ids, contains(IdsDemo.agendaMaria));
    // La ventana es «hoy + 7 días»: entran la 1.ª y la 2.ª cuota (la 3.ª es a los 14 días) y la entrega.
    expect(ids, containsAll([IdsDemo.citaCuota1, IdsDemo.citaCuota2]));
    expect(agenda.map((i) => i.agenda.tipo.codigo), contains('ENTREGA'));
    final detalle = await c.read(detalleDeAgendaProvider(IdsDemo.agendaMaria).future);
    expect(detalle, isNotNull);
    expect(detalle?.nota, 'Llevar el catálogo.');
  });

  test('ventas: saldo sin cobros, cobro parcial reciente, plan de cuotas y venta vieja', () async {
    await sembrar();
    final saldo = await _leer(c, saldoDeLaVentaProvider(IdsDemo.ventaSaldo));
    expect(saldo?.saldoCentavos, 300000);
    final parcial = await _leer(c, saldoDeLaVentaProvider(IdsDemo.ventaParcial));
    expect(parcial?.saldoCentavos, 450000 - 150000 - 45000);
    final pagada = await _leer(c, saldoDeLaVentaProvider(IdsDemo.ventaPagada));
    expect(pagada?.saldoCentavos ?? 0, 0);
    final vieja = await db.select(db.ventas).get();
    final fechaVieja = vieja.firstWhere((v) => v.id == IdsDemo.ventaVieja).fecha;
    expect(DateTime.now().difference(fechaVieja).inHours, greaterThan(72));
    final recientes = vieja.where((v) => v.id == IdsDemo.ventaParcial).single.fecha;
    expect(DateTime.now().difference(recientes).inHours, lessThan(72));
    expect(sembrado.itemDe(IdsDemo.ventaParcial, IdsDemo.pDeseado), isNotEmpty);
    final plan = await db.select(db.agendas).get();
    expect(
      plan.where((a) => a.tipo == 'COBRANZA' && a.ventaId == IdsDemo.ventaCuotas),
      hasLength(3),
    );
  });

  test('entregas pendientes: la de mañana y la sin fecha; las demás ya se entregaron', () async {
    await sembrar();
    final pendientes = await _leer(c, entregasPendientesProvider);
    expect({for (final p in pendientes) p.ventaId}, {IdsDemo.ventaEntrega, IdsDemo.ventaSinFecha});
    expect(
      pendientes.where((p) => p.ventaId == IdsDemo.ventaSinFecha).single.toString(),
      isNotEmpty,
    );
    expect(sembrado.entregaIdsDe(IdsDemo.ventaEntrega), isNotEmpty);
    expect(sembrado.entregaIdsDe(IdsDemo.ventaSinFecha), [IdsDemo.entregaSinFecha]);
  });

  test('pedidos: los seis estados, con el despachado para confirmar', () async {
    await sembrar();
    final pedidos = await _leer(c, pedidosProvider(_yo));
    expect(
      pedidos.map((p) => p.id),
      containsAll([
        IdsDemo.pedDespachado,
        IdsDemo.pedDespachado2,
        IdsDemo.pedAutorizar,
        IdsDemo.pedRechazado,
        IdsDemo.pedRecibido,
        IdsDemo.pedAutorizado,
      ]),
    );
    expect({for (final p in pedidos) p.estado}, hasLength(greaterThanOrEqualTo(5)));
  });

  test(
    'tickets: por validar, validado, rechazado, retiro, alquiler, en cola y el de la tarjeta',
    () async {
      await sembrar();
      final historial = await _leer(c, historialDeTicketsProvider);
      expect(historial.bajadoEn, isNotNull);
      final ids = {for (final i in historial.items) i.id};
      for (final id in [
        IdsDemo.dep1,
        IdsDemo.dep2,
        IdsDemo.dep3,
        IdsDemo.dep4,
        IdsDemo.dep5,
        IdsDemo.dep6,
      ]) {
        expect(ids, contains(id), reason: 'falta $id en el historial de tickets');
      }
      expect(ids, contains(IdsDemo.tk7));
      expect(historial.items.length, 7);
      final estados = {for (final i in historial.items) i.id: i.estado};
      expect(estados[IdsDemo.dep1], EstadoDelItem.porValidar);
      expect(estados[IdsDemo.dep2], EstadoDelItem.validado);
      expect(estados[IdsDemo.dep3], EstadoDelItem.rechazado);
      expect(estados[IdsDemo.dep6], EstadoDelItem.enCola);
    },
  );

  test(
    'deuda con la casa: total, pedidos con saldo y la variación contra hace una semana',
    () async {
      await sembrar();
      final lectura = (await c.read(deudaConLaCasaRepositoryProvider).leer(_yo)).fold(
        (f) => throw StateError('$f'),
        (l) => l,
      );
      expect(lectura, isNotNull);
      expect(lectura!.deuda.deudaTotalCentavos, 1840000);
      expect(lectura.deuda.pedidos, isNotEmpty);
      expect(lectura.deuda.variacionCentavos, 1840000 - 2100000);
    },
  );

  test('transferencias: las cuatro, con los compañeros por nombre', () async {
    await sembrar();
    final transferencias = await _leer(c, transferenciasProvider(_yo));
    expect(
      transferencias.map((t) => t.id),
      containsAll([IdsDemo.tr1, IdsDemo.tr2, IdsDemo.tr3, IdsDemo.tr4]),
    );
    final companieros = await c.read(companierosDeCampaniaProvider(_yo).future);
    final lista = companieros.getOrElse(() => throw StateError('compañeros'));
    expect(lista.por(IdsDemo.colOtro1)?.nombre, contains('Lucía'));
  });

  test('los posibles duplicados salen solo cuando se piden', () async {
    await sembrar();
    expect(await _leer(c, paresParaRevisarProvider(_yo)), isEmpty);
    await sembrarDuplicadosEn(c);
    final pares = await _leer(c, paresParaRevisarProvider(_yo));
    expect(pares, hasLength(1));
    expect(
      {pares.single.par.a.id, pares.single.par.b.id},
      {IdsDemo.ubArtigas1, IdsDemo.ubArtigas2},
    );
  });

  test('la jornada vieja: queda como la activa y las demás se cierran', () async {
    await sembrar();
    await db
        .into(db.jornadas)
        .insertOnConflictUpdate(
          JornadasCompanion.insert(
            id: 'jor-hoy',
            colportorId: _yo,
            inicio: DateTime.now().toUtc().subtract(const Duration(minutes: 30)),
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    await sembrarJornadaViejaEn(c);
    final abiertas = await (db.select(db.jornadas)..where((j) => j.fin.isNull())).get();
    expect([for (final j in abiertas) j.id], [IdsDemo.jornadaVieja]);
    final activa = await c.read(jornadaActualProvider(_yo).future);
    expect(activa?.id, IdsDemo.jornadaVieja);
    // Repetirla no duplica nada.
    await sembrarJornadaViejaEn(c);
    expect(await contar('jornada'), 3);
  });
}
