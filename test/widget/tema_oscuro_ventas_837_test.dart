// Ventas en modo oscuro (#837): nueva venta, entregar ahora y otro día, entregas pendientes, «Así
// quedó la venta» y devolución dibujan sus tarjetas, bordes, chips y avisos con los tokens del tema.
// Cada pantalla se monta en claro (captura) y en oscuro (captura + ningún color claro fijo +
// contraste AA del texto, con la guía de Flutter).
import 'dart:async';

import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/agenda_providers.dart';
import 'package:colportores_mobile/features/inicio/presentation/widgets/barra_pestanas_inicio.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/personas_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_hoja_casa.dart'
    show FilaPersonaDeLaCasa;
import 'package:colportores_mobile/features/ventas/domain/entities/devolucion.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/venta_abierta.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/venta_para_devolver.dart';
import 'package:colportores_mobile/features/ventas/domain/repositories/devolucion_repository.dart';
import 'package:colportores_mobile/features/ventas/presentation/flujo_cuando_cobrar.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/asi_quedo_la_venta_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/devolucion_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/elegir_persona_para_vender_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/entregar_otro_dia_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/entregas_pendientes_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/devolucion_providers.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:colportores_mobile/features/ventas/presentation/widgets/hoja_a_que_venta.dart';
import 'package:colportores_mobile/features/ventas/presentation/widgets/hoja_que_entrega.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/agendar_visita_arnes.dart';
import '../helpers/entrega_diferida_ui_falsos.dart';
import '../helpers/entrega_falsos.dart';
import '../helpers/notificaciones_arnes.dart' show Telefono;
import '../helpers/persona_falsos.dart';
import '../helpers/personas_para_vender_falsos.dart';
import '../helpers/qa_vista27_entrega_435_arnes.dart';
import '../helpers/qa_vista27_venta_158_arnes.dart';
import '../helpers/qa_vista31_devolucion_161_arnes.dart';
import '../helpers/tema_de_prueba.dart';
import '../helpers/tema_oscuro_837_arnes.dart';
import '../helpers/venta_ui_falsos.dart';

typedef _Montar = Future<void> Function(WidgetTester tester);

final _fechaDeLaVenta = DateTime.utc(2026, 10, 13, 18, 20);

/// Un repositorio de devolución que contesta siempre con la venta del canvas 31.
class _RepoDeLaDevolucion implements DevolucionRepository {
  @override
  Future<Either<Failure, VentaParaDevolver?>> ventaParaDevolver(String ventaId) async => Right(
    VentaParaDevolver(
      ventaId: 'v-1',
      numeroTalonario: '0042',
      fecha: _fechaDeLaVenta,
      montoTotalCentavos: 450000,
      cobradoCentavos: 100000,
      renglones: const [
        RenglonDeLaVenta(
          ventaItemId: 'i-salud',
          titulo: 'Salud y Hogar',
          productoId: 'p-salud',
          cantidad: 1,
          precioUnitarioCentavos: 260000,
          unidadesDevueltas: 0,
        ),
        RenglonDeLaVenta(
          ventaItemId: 'i-hijos',
          titulo: 'Nuestros Hijos',
          productoId: 'p-hijos',
          cantidad: 1,
          precioUnitarioCentavos: 190000,
          unidadesDevueltas: 0,
        ),
      ],
    ),
  );

  @override
  Future<Either<Failure, DevolucionRegistrada>> registrar(PedidoDeDevolucion pedido) =>
      Completer<Either<Failure, DevolucionRegistrada>>().future;
}

Future<void> _montarDevolucion(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        devolucionRepositoryProvider.overrideWithValue(_RepoDeLaDevolucion()),
        generadorIdDevolucionProvider.overrideWithValue(() => 'd-1'),
        relojDevolucionProvider.overrideWithValue(
          () => _fechaDeLaVenta.add(const Duration(hours: 24)),
        ),
        personasDelEspacioProvider.overrideWith(
          (ref, espacioId) =>
              Stream.value([clienteDePersonas('per-1', 'María', apellido: 'Fernández')]),
        ),
      ],
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('abrir'),
                onPressed: () => DevolucionPage.abrir(
                  context,
                  ventaId: 'v-1',
                  colportorId: 'col-1',
                  espacioId: 'esp-1',
                  personaId: null,
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('abrir')));
  await asentar(tester);
}

Future<void> _montarAsiQuedo(
  WidgetTester tester, {
  required CobranzaDeLaVenta cobranza,
  int cobrado = 0,
  int saldo = 300000,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaDeLasPruebas(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => AsiQuedoLaVentaPage.abrir(
              context,
              AsiQuedoLaVentaPage(
                numeroTalonario: '0039',
                persona: 'Pedro Gómez',
                direccion: 'Grecia 3307',
                descripcion: 'Colección de 1 libro',
                totalCentavos: 300000,
                entrega: EntregaDelCierre.completa,
                cobradoCentavos: cobrado,
                saldoCentavos: saldo,
                cobranza: cobranza,
                alCambiar: (a) async => a,
                alPonerFecha: () async => cobranza,
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Agenda _cita() => Agenda(
  id: 'ag-1',
  espacioId: 'esp-1',
  espacioPersonaId: 'ep-1',
  tipo: TipoAgenda.cobranza,
  fechaProgramada: DateTime.utc(2026, 10, 26, 15, 30),
  colportorId: 'col-1',
  auditoria: Auditoria(
    createdAt: DateTime.utc(2026, 10, 23),
    updatedAt: DateTime.utc(2026, 10, 23),
    createdBy: 'col-1',
  ),
);

EntornoDeEntrega _entornoConPendientes() {
  final e = EntornoDeEntrega();
  e.entregas.emitirPendientes([
    pendienteDe('v-1', fecha: DateTime(2026, 10, 21, 16, 30), lineas: [lineaDe('e-1', 'p-hijos')]),
    pendienteDe(
      'v-2',
      fecha: DateTime(2026, 10, 31, 9),
      vinculo: 'ep-2',
      talonario: '0043',
      lineas: [lineaDe('e-2', 'p-salud'), lineaDe('e-3', 'p-hijos')],
    ),
    pendienteDe('v-3', vinculo: 'ep-3', talonario: '0044', lineas: [lineaDe('e-4', 'p-salud')]),
  ]);
  e.entregas.respuestaDeCumplir = cumplidaCon();
  e.entregas.respuestaDeDiferir = diferidaPara(DateTime(2026, 10, 29, 8, 30));
  return e;
}

/// Abre una hoja inferior desde un botón y la deja a la vista.
Future<void> _montarHoja(WidgetTester tester, Future<void> Function(BuildContext) abrir) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(onPressed: () => abrir(context), child: const Text('abrir')),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

VentaAbierta _ventaAbierta(String id, String talonario, int monto, int cobrado) => VentaAbierta(
  ventaId: id,
  espacioPersonaId: 'ep-1',
  numeroTalonario: talonario,
  fecha: DateTime.utc(2026, 11, 10),
  montoTotalCentavos: monto,
  cobradoCentavos: cobrado,
  descripcion: 'Vida Feliz × 2',
);

/// «¿A quién le vendés?» (la lista de personas con casa).
Future<void> _montarElegirPersona(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final entorno = EntornoDeVenta();
  var n = 0;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...entorno.overrides,
        lectorDePersonasParaVenderProvider.overrideWithValue(
          LectorDePersonasParaVenderFalso([
            personaParaVender('1', nombre: 'Ana', apellido: 'Zapata'),
            personaParaVender(
              '2',
              nombre: 'Beatriz',
              apellido: 'Álvarez',
              calle: 'Av. Italia',
              numero: '1234',
              depto: '101',
            ),
          ]),
        ),
        agendaRepositoryProvider.overrideWithValue(AgendaRepositorioQueAgenda()),
        generadorIdVisitaProvider.overrideWithValue(() => 'id-${++n}'),
        relojVisitaProvider.overrideWithValue(() => DateTime(2026, 10, 28, 14, 35)),
        ...Telefono().overrides,
      ],
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('abrir_elegir'),
              onPressed: () => Navigator.of(
                context,
              ).push(ElegirPersonaParaVenderPage.ruta(colportorId: 'col-1')),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('abrir_elegir')));
  await asentar(tester);
}

void main() {
  usarFuentesReales408 = false;
  usarFuentesReales161 = false;
  const tamano = Size(390, 844);

  final pantallas = <(String, _Montar)>[
    // Todos los estados de la venta (27A), de entregar y marcar entregado (27C) y de la devolución (31).
    for (final e in Estado531.values)
      (
        'venta_${e.name}',
        (t) async {
          await llegar531(t, e, tamano: tamano);
        },
      ),
    for (final e in Estado435.values)
      (
        'entrega_${e.name}',
        (t) async {
          await montar435(t, e, tamano: tamano);
        },
      ),
    for (final e in Estado161.values)
      (
        'devolucion_${e.name}',
        (t) async {
          await llegar161(t, e, tamano: tamano);
        },
      ),
    (
      'nueva_venta',
      (t) async {
        await montarNuevaVenta(t, EntornoDeVenta());
      },
    ),
    (
      'nueva_venta_con_libros',
      (t) async {
        await montarNuevaVenta(t, EntornoDeVenta());
        await tocar(t, find.text('Libros'));
        for (var i = 0; i < 2; i++) {
          await tocar(t, find.byTooltip('Uno más de Salud y Hogar'));
        }
      },
    ),
    (
      'entregar_ahora',
      (t) async {
        await montarEntrega(t, EntornoDeEntrega(), ventaConColeccion());
      },
    ),
    (
      'entregar_otro_dia',
      (t) async {
        await montarPantalla(
          t,
          EntornoDeEntrega(),
          () => EntregarOtroDiaPage.ruta(
            guardada: ventaConColeccion(),
            nombreDelCliente: 'María Fernández',
          ),
        );
      },
    ),
    (
      'entregas_pendientes',
      (t) async {
        await montarPantalla<PestanaInicio>(
          t,
          _entornoConPendientes(),
          () => EntregasPendientesPage.ruta(colportorId: 'col-1'),
        );
      },
    ),
    ('asi_quedo_sin_fecha', (t) => _montarAsiQuedo(t, cobranza: const CobranzaSinFecha())),
    (
      'asi_quedo_con_fecha',
      (t) async {
        await _montarAsiQuedo(
          t,
          cobranza: CobranzaAgendada(_cita()),
          cobrado: 220000,
          saldo: 80000,
        );
      },
    ),
    ('devolucion', _montarDevolucion),
    ('elegir_persona_para_vender', _montarElegirPersona),
    (
      'hoja_a_que_venta',
      (t) async {
        await _montarHoja(
          t,
          (c) => mostrarHojaAQueVenta(
            c,
            subtitulo: 'Ana Gómez',
            ventas: [
              _ventaAbierta('v-1', '0038', 120000, 40000),
              _ventaAbierta('v-2', '0039', 90000, 0),
            ],
          ),
        );
      },
    ),
    (
      'hoja_que_entrega',
      (t) async {
        await _montarHoja(
          t,
          (c) => mostrarHojaQueEntrega(
            c,
            pendientes: [
              pendienteDe(
                'v-1',
                fecha: DateTime(2026, 10, 21, 16, 30),
                lineas: [lineaDe('e-1', 'p-hijos')],
              ),
              pendienteDe(
                'v-3',
                vinculo: 'ep-3',
                talonario: '0044',
                lineas: [lineaDe('e-4', 'p-salud')],
              ),
            ],
          ),
        );
      },
    ),
  ];

  for (final (nombre, montar) in pantallas) {
    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo claro, entonces se ve como antes',
      (tester) async {
        await montar(tester);
        await capturar837(tester, '${nombre}_claro');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo oscuro, entonces usa los tokens del tema',
      (tester) async {
        usarTemaOscuroEnElTest();
        final semantica = tester.ensureSemantics();
        await montar(tester);
        await capturar837(tester, '${nombre}_oscuro');

        expect(tester.takeException(), isNull);
        // Las filas de personas son de la hoja de la casa del mapa (#840): ahí siguen con sus colores.
        final salvo = nombre == 'elegir_persona_para_vender'
            ? find.byType(FilaPersonaDeLaCasa)
            : null;
        expect(
          coloresClarosEnPantalla(tester, salvo: salvo),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );
  }
}
