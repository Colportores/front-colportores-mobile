// «Posibles duplicados» en modo oscuro (#840, vista 10): la lista de pares, la hoja para compararlos
// y los avisos de «Deshacer» y de falla dibujan sus tarjetas, bordes y avisos con los tokens del tema.
// Cada estado se monta en claro (captura) y en oscuro (captura + ningún color claro fijo + contraste
// AA del texto, con la guía de Flutter).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_casa.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/ubicacion.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/posibles_duplicados_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart'
    show InsigniaEstadoCasa;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/duplicados_falsos.dart';
import '../helpers/tema_de_prueba.dart';
import '../helpers/tema_oscuro_837_arnes.dart';

typedef _Llegar = Future<void> Function(WidgetTester tester, DuplicadosEnMemoria datos);

const _parItalia = 'ub-a|ub-b';
const _parMichigan = 'ub-c|ub-d';
const _parMataojo = 'ub-e|ub-f';

/// Los tres pares del canvas 10·01: Av. Italia 1234, Michigan 1540 y Mataojo 2044.
DuplicadosEnMemoria _datosCanvas() {
  final datos = DuplicadosEnMemoria();
  final vieja = DateTime.utc(2026, 8, 1, 10);
  final nueva = DateTime.utc(2026, 8, 5, 10);
  datos
    ..agregar(ubicacionDuplicable('ub-a', creada: vieja), espacios: 2)
    ..agregar(ubicacionDuplicable('ub-b', metrosAlNorte: 12, creada: nueva))
    ..agregar(
      ubicacionDuplicable(
        'ub-c',
        metrosAlNorte: 1000,
        calle: 'Michigan',
        numero: '1540',
        creada: vieja,
      ),
    )
    ..agregar(
      ubicacionDuplicable(
        'ub-d',
        metrosAlNorte: 1003,
        calle: 'Michigan',
        numero: '1540 bis',
        creada: nueva,
      ),
    )
    ..agregar(
      ubicacionDuplicable(
        'ub-e',
        metrosAlNorte: 2000,
        calle: 'Mataojo',
        numero: '2044',
        tipo: TipoUbicacion.edificio,
        creada: vieja,
      ),
      espacios: 6,
    )
    ..agregar(
      ubicacionDuplicable(
        'ub-f',
        metrosAlNorte: 2003,
        calle: 'Mataojo',
        numero: '2044',
        creada: nueva,
      ),
    );
  datos.estados['ub-a'] = EstadoCasa.entrevistaAgendada;
  datos.estados['ub-b'] = EstadoCasa.sinVisita;
  datos.estados['ub-c'] = EstadoCasa.noContesto;
  datos.estados['ub-d'] = EstadoCasa.noContesto;
  datos.estados['ub-e'] = EstadoCasa.entrevistaHecha;
  datos.estados['ub-f'] = EstadoCasa.sinVisita;
  return datos;
}

/// Un solo par con textos largos, emoji y un edificio de muchos deptos.
DuplicadosEnMemoria _datosExtremos() {
  const calle = 'Avenida Doctor José Gervasio Artigas y Presidente Tomás Berreta 🙂';
  return DuplicadosEnMemoria()
    ..agregar(
      ubicacionDuplicable(
        'ub-a',
        calle: calle,
        numero: '12345 bis apto 1204',
        tipo: TipoUbicacion.edificio,
      ),
      espacios: 128,
    )
    ..agregar(
      ubicacionDuplicable(
        'ub-b',
        metrosAlNorte: 3,
        calle: calle,
        numero: '12345 bis apto 1204',
        creada: DateTime.utc(2026, 9, 2),
      ),
    );
}

Future<void> _asentar(WidgetTester tester, [int veces = 8]) async {
  for (var i = 0; i < veces; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _asentar(tester);
}

Finder _revisar(String clave) => find.byKey(Key('revisar_$clave'));
final _conservarYUnir = find.byKey(const Key('comparar_conservar_y_unir'));
final _sonDistintos = find.byKey(const Key('comparar_son_distintos'));

/// Monta la app con un botón «abrir» que lleva a «Posibles duplicados», y la abre.
Future<void> _montar(WidgetTester tester, DuplicadosEnMemoria datos, {bool lector = false}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(datos.cerrar);
  if (lector) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: overridesDuplicados(datos, conMapa: true),
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const Key('abrir'),
                onPressed: () =>
                    unawaited(PosiblesDuplicadosPage.abrir(context, colportorId: 'col-1')),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('abrir')));
  await _asentar(tester, 12);
}

Future<void> _nada(WidgetTester tester, DuplicadosEnMemoria datos) async {}

void main() {
  final estados = <(String, DuplicadosEnMemoria Function(), _Llegar, {bool lector})>[
    ('lista_3_pares', _datosCanvas, _nada, lector: false),
    ('cargando', () => _datosCanvas()..lecturaColgada = true, _nada, lector: false),
    ('vacio', DuplicadosEnMemoria.new, _nada, lector: false),
    (
      'error_de_lectura',
      () => _datosCanvas()..errorDeLectura = StateError('disco'),
      _nada,
      lector: false,
    ),
    ('extremos', _datosExtremos, _nada, lector: false),
    ('hoja_italia', _datosCanvas, (t, d) => _tocar(t, _revisar(_parItalia)), lector: false),
    ('hoja_michigan', _datosCanvas, (t, d) => _tocar(t, _revisar(_parMichigan)), lector: false),
    ('hoja_mataojo', _datosCanvas, (t, d) => _tocar(t, _revisar(_parMataojo)), lector: false),
    ('hoja_extremos', _datosExtremos, (t, d) => _tocar(t, _revisar('ub-a|ub-b')), lector: false),
    (
      'hoja_editar_uno',
      _datosCanvas,
      (t, d) async {
        await _tocar(t, _revisar(_parMichigan));
        await _tocar(t, find.byKey(const Key('comparar_editar_uno')));
      },
      lector: false,
    ),
    (
      'hoja_falla_al_decidir',
      () => _datosCanvas()..falloAlDecidir = const FailureInesperado(),
      (t, d) async {
        await _tocar(t, _revisar(_parMichigan));
        await _tocar(t, _sonDistintos);
      },
      lector: false,
    ),
    (
      'par_resuelto_con_deshacer',
      _datosCanvas,
      (t, d) async {
        await _tocar(t, _revisar(_parItalia));
        await _tocar(t, _conservarYUnir);
      },
      lector: false,
    ),
    (
      'par_resuelto_con_lector',
      _datosCanvas,
      (t, d) async {
        await _tocar(t, _revisar(_parItalia));
        await _tocar(t, _conservarYUnir);
      },
      lector: true,
    ),
    (
      'falla_de_union',
      () => _datosCanvas()..falloAlUnir = const FailureInesperado(),
      (t, d) async {
        await _tocar(t, _revisar(_parItalia));
        await _tocar(t, _conservarYUnir);
        await t.pump(const Duration(seconds: 8));
        await _asentar(t);
      },
      lector: false,
    ),
    (
      'falla_conservada_de_baja',
      () => _datosCanvas()..falloAlUnir = const FailureConservadaDeBaja(),
      (t, d) async {
        await _tocar(t, _revisar(_parItalia));
        await _tocar(t, _conservarYUnir);
        await t.pump(const Duration(seconds: 8));
        await _asentar(t);
      },
      lector: false,
    ),
  ];

  // Las insignias de estado de la casa son las del mapa (lib-mapa): no cambian con el tema.
  final fijoDelMapa = find.byWidgetPredicate((w) => w is InsigniaEstadoCasa);

  Future<void> llegar(
    WidgetTester tester,
    DuplicadosEnMemoria Function() datos,
    _Llegar paso,
    bool lector,
  ) async {
    final d = datos();
    await _montar(tester, d, lector: lector);
    await paso(tester, d);
  }

  for (final (nombre, datos, paso, :lector) in estados) {
    testWidgets(
      'dado el estado $nombre, cuando el teléfono está en modo claro, entonces se monta y se captura sin errores',
      (tester) async {
        await llegar(tester, datos, paso, lector);
        await capturar837(tester, 'duplicados_${nombre}_claro');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets(
      'dado el estado $nombre, cuando el teléfono está en modo oscuro, entonces usa los tokens del tema',
      (tester) async {
        usarTemaOscuroEnElTest();
        final semantica = tester.ensureSemantics();
        await llegar(tester, datos, paso, lector);
        await capturar837(tester, 'duplicados_${nombre}_oscuro');

        expect(tester.takeException(), isNull);
        expect(
          coloresClarosEnPantalla(tester, salvo: fijoDelMapa),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        semantica.dispose();
      },
    );
  }
}
