// QA #840 / PR #848: el mapa en modo oscuro, en lo que los tests del PR no montan. Con cobertura de
// líneas sobre los dos tests del PR, ninguno ejecuta la hoja de baja de la ubicación (vista 09, `hoja_baja`)
// ni los avisos de dos respuestas de `dialogos_modificar` (07·04, «¿Descartar lo que escribiste?»,
// reactivar y mover más de 100 m). Acá se abren con el tema oscuro: ningún color de la paleta clara
// dibujado, contraste AA del texto (guía de Flutter) y sin overflow, a 1,0× y a 2,0× del texto.
import 'dart:async';

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/pendientes_ubicacion.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/ubicacion.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/baja_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/dialogos_modificar.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_baja.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/baja_ubicacion_falsos.dart';
import '../helpers/modificar_ubicacion_falsos.dart';
import '../helpers/tema_oscuro_837_arnes.dart';

final _hoy = DateTime.utc(2026, 10, 9, 15);

class _Anfitrion extends StatelessWidget {
  const _Anfitrion({required this.ubicacion});

  final Ubicacion ubicacion;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () =>
            unawaited(mostrarHojaBaja(context, ubicacion: ubicacion, ofreceIrALaCobranza: true)),
        child: const Text('abrir'),
      ),
    ),
  );
}

Future<void> _asentar(WidgetTester tester, [int veces = 10]) async {
  for (var i = 0; i < veces; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _montarBaja(
  WidgetTester tester, {
  PendientesFalso? pendientes,
  double escala = 1,
  Size tamano = const Size(390, 844),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final u = ubicacionGuardada();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ubicacionRepositoryProvider.overrideWithValue(RepoEdicionFalso(u)),
        relojAltaUbicacionProvider.overrideWithValue(() => _hoy),
        consultorPendientesUbicacionProvider.overrideWithValue(pendientes ?? PendientesFalso()),
      ],
      child: MaterialApp(
        theme: temaOscuro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: _Anfitrion(ubicacion: u),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await _asentar(tester);
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await _asentar(tester);
}

typedef _Llegar = Future<void> Function(WidgetTester tester, double escala);

Future<void> _abrirAviso(
  WidgetTester tester,
  double escala,
  void Function(BuildContext) abrir,
) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaOscuro(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(onPressed: () => abrir(context), child: const Text('abrir')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await _asentar(tester);
}

void main() {
  final estados = <(String, _Llegar)>[
    ('baja_formulario', (t, e) => _montarBaja(t, escala: e)),
    (
      'baja_otro_con_campo',
      (t, e) async {
        await _montarBaja(t, escala: e);
        await _tocar(t, find.text('Otro'));
      },
    ),
    (
      'baja_motivo_elegido',
      (t, e) async {
        await _montarBaja(t, escala: e);
        await _tocar(t, find.text('Ya no existe'));
      },
    ),
    (
      'baja_error_de_revision',
      (t, e) => _montarBaja(
        t,
        escala: e,
        pendientes: PendientesFalso()..lanza = StateError('sin lectura'),
      ),
    ),
    (
      'baja_con_ventas_bloqueada',
      (t, e) => _montarBaja(
        t,
        escala: e,
        pendientes: PendientesFalso(const PendientesUbicacion(tieneVentas: true)),
      ),
    ),
    (
      'baja_segunda_confirmacion',
      (t, e) async {
        await _montarBaja(
          t,
          escala: e,
          pendientes: PendientesFalso(
            const PendientesUbicacion(entrevistasAgendadas: ['ag-1', 'ag-2']),
          ),
        );
        await _tocar(t, find.text('Ya no existe'));
        await _tocar(t, find.widgetWithText(FilledButton, 'Dar de baja'));
      },
    ),
    (
      'aviso_descartar_lo_escrito',
      (t, e) => _abrirAviso(t, e, (c) => unawaited(confirmarDescartarLoEscrito(c))),
    ),
    (
      'aviso_descartar_cambios',
      (t, e) => _abrirAviso(
        t,
        e,
        (c) => unawaited(confirmarDescartarCambios(c, const ['La dirección', 'El nombre'])),
      ),
    ),
    (
      'aviso_confirmar_modificacion',
      (t, e) => _abrirAviso(
        t,
        e,
        (c) => unawaited(
          confirmarModificacion(c, texto: 'Vas a mover la ubicación más de 100 metros.'),
        ),
      ),
    ),
  ];

  for (final escala in [1.0, 2.0]) {
    for (final (nombre, llegar) in estados) {
      testWidgets(
        'dado $nombre en modo oscuro al ${(escala * 100).round()} % del texto, cuando se abre, '
        'entonces usa los tokens del tema, tiene contraste AA y no desborda',
        (tester) async {
          final semantica = tester.ensureSemantics();
          await llegar(tester, escala);
          await capturar837(tester, 'qa840_${nombre}_x${escala.toStringAsFixed(0)}');

          expect(tester.takeException(), isNull, reason: 'overflow o error al dibujar');
          expect(
            coloresClarosEnPantalla(tester),
            isEmpty,
            reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          semantica.dispose();
        },
      );
    }
  }
}
