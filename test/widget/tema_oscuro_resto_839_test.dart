// Lo que queda fuera de las áreas grandes, en modo oscuro (#839): «Mapas sin conexión» (vista 35), la
// tarjeta de tendencia de la jornada (21J) y el aviso que sale en lugar de una pantalla rota. Cada una
// se monta en claro (captura) y en oscuro (captura + ningún color claro fijo + contraste AA).
import 'package:colportores_mobile/core/arranque/guardia_de_errores.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/campania_inscripta.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/campanias_inscriptas_providers.dart';
import 'package:colportores_mobile/features/jornada/data/repositories/fakes/acompaniamiento_repository_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/domain/entities/jornada.dart';
import 'package:colportores_mobile/features/jornada/domain/entities/tendencia_de_la_jornada.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/acompaniamiento_providers.dart';
import 'package:colportores_mobile/features/jornada/presentation/widgets/tarjeta_de_tendencia.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_mapas_offline_132_arnes.dart';
import '../helpers/tema_de_prueba.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

final _inicio = DateTime(2026, 11, 20, 8, 10);

Jornada _jornada() => Jornada(
  id: 'jor-1',
  colportorId: 'col-1',
  inicio: _inicio,
  auditoria: Auditoria(createdAt: _inicio, updatedAt: _inicio, createdBy: 'col-1'),
);

/// La tarjeta de tendencia (21J·01 y 21J·02) sola, con la tendencia [t].
Future<void> _tendencia(WidgetTester tester, TendenciaDeLaJornada t) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        acompaniamientoRepositoryProvider.overrideWithValue(
          AcompaniamientoRepositoryEnMemoria(tendencia: t),
        ),
        campaniasInscriptasProvider('col-1').overrideWith(
          (ref) => Stream.value(const [
            CampaniaInscripta(
              campaniaId: 'cam-1',
              nombre: 'Verano',
              fechaInicio: '2026-11-01',
              fechaFin: '2026-11-30',
            ),
          ]),
        ),
      ],
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: TarjetaDeTendencia(colportorId: 'col-1', jornada: _jornada()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  probarClaroYOscuro839('resto', [
    for (final e in QaEstado.values)
      Pantalla839('35_${e.name}', (tester) async {
        await qaLlegar(tester, e, tamano: const Size(390, 844));
        return null;
      }),
    Pantalla839('21J_tendencia_sube', (tester) async {
      await _tendencia(
        tester,
        const TendenciaDeLaJornada(
          casasVisitadas: 30,
          ventas: 6,
          casasVisitadasAntes: 24,
          ventasAntes: 4,
        ),
      );
      return null;
    }),
    Pantalla839('21J_tendencia_baja', (tester) async {
      await _tendencia(
        tester,
        const TendenciaDeLaJornada(
          casasVisitadas: 18,
          ventas: 2,
          casasVisitadasAntes: 24,
          ventasAntes: 4,
        ),
      );
      return null;
    }),
    Pantalla839('aviso_pantalla_rota', (tester) async {
      await tester.pumpWidget(const AvisoPantallaRota());
      return null;
    }),
  ]);
}
