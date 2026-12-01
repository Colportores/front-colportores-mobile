// Arnés de los tests de QA de «Finalizar jornada» (vista 21, 21J·01, 21J·02 y 21J·04; HU-JOR-003, #146): «Hoy»
// con la jornada en curso, el botón que abre la pantalla y los estados armados a un paso. Cada estado es una
// función `Future<void> Function(WidgetTester, Size, double)`, igual que en el arnés de las vistas 20 y 21.
import 'dart:async';

import 'package:colportores_mobile/features/jornada/data/datasources/fakes/jornada_local_data_source_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/data/datasources/jornada_local_data_source.dart';
import 'package:colportores_mobile/features/jornada/data/models/jornada_model.dart';
import 'package:colportores_mobile/features/jornada/data/repositories/fakes/acompaniamiento_repository_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/domain/entities/tendencia_de_la_jornada.dart';
import 'package:colportores_mobile/features/jornada/domain/services/disparador_backup.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'qa_vista20_21_146_arnes.dart';

/// El almacenamiento en memoria de la app con perillas para el cierre: espera, falla y cuántas veces llegó.
final class LocalCierre146 implements JornadaLocalDataSource {
  LocalCierre146(Iterable<JornadaModel> iniciales)
    : real = JornadaLocalDataSourceEnMemoria(iniciales: iniciales);

  final JornadaLocalDataSourceEnMemoria real;

  /// Si no es `null`, el cierre espera a que se complete (estado «Finalizando…»).
  Completer<void>? demoraFinalizar;

  /// Cuántos cierres fallan antes de volver a andar.
  int fallas = 0;

  /// Cuántas veces llegó un pedido de cierre.
  int intentos = 0;

  @override
  Future<JornadaModel?> obtenerActiva(String colportorId) => real.obtenerActiva(colportorId);

  @override
  Future<void> insertar(JornadaModel jornada) => real.insertar(jornada);

  @override
  Future<void> finalizar(JornadaModel jornada) async {
    intentos++;
    if (demoraFinalizar case final demora?) await demora.future;
    if (fallas > 0) {
      fallas--;
      throw StateError('disco lleno');
    }
    return real.finalizar(jornada);
  }

  @override
  Future<JornadaModel?> siguienteA({required String colportorId, required DateTime inicio}) =>
      real.siguienteA(colportorId: colportorId, inicio: inicio);
}

final class _BackupFalso implements DisparadorBackup {
  @override
  Future<void> solicitar(String colportorId) async {}
}

Finder cerrar146() => find.byKey(const Key('finalizar_cerrar'));
Finder atras146() => find.byKey(const Key('finalizar_atras'));
Finder enHoy146() => find.byKey(const Key('jornada_finalizar'));

/// «Hoy» con la jornada en curso, sin abrir nada todavía.
Future<LocalCierre146> montarHoyFin146(
  WidgetTester tester,
  AcompaniamientoRepositoryEnMemoria repo, {
  Size tamano = telefonoGrande146,
  double escala = 1,
  bool conCampania = true,
  List<Override> extra = const [],
  DateTime Function()? reloj,
}) async {
  final local = LocalCierre146([JornadaModel.fromEntity(jornada146())]);
  await montarHoy146(
    tester,
    repo,
    tamano: tamano,
    escala: Escala146(escala),
    conCampania: conCampania,
    local: local,
    reloj: reloj,
    extra: [disparadorBackupProvider.overrideWithValue(_BackupFalso()), ...extra],
  );
  return local;
}

/// Toca «Finalizar jornada» en Hoy: abre la pantalla de antes de cerrar, sin cerrar nada.
Future<void> abrirFin146(WidgetTester tester) async {
  await tester.ensureVisible(enHoy146());
  await tester.tap(enHoy146());
  await tester.pumpAndSettle();
}

/// Toca el botón que cierra de la pantalla «Finalizar jornada».
Future<void> tocarCerrar146(WidgetTester tester) async {
  await tester.ensureVisible(cerrar146());
  await tester.tap(cerrar146());
  await tester.pumpAndSettle();
}

const tendenciaConAnterior146 = TendenciaDeLaJornada(
  casasVisitadas: 14,
  ventas: 2,
  casasVisitadasAntes: 11,
  ventasAntes: 3,
);

/// Los estados de «Finalizar jornada»: nombre → cómo llegar.
final Map<String, Future<void> Function(WidgetTester, Size, double)> estadosFin146 = {
  '21J01_con_acompanante': (t, tam, esc) async {
    final repo = repoCon146();
    await guardarDe146(repo, ['u-marta']);
    await montarHoyFin146(t, repo, tamano: tam, escala: esc);
    await abrirFin146(t);
  },
  '21J01_con_dos_acompanantes': (t, tam, esc) async {
    final repo = repoCon146();
    await guardarDe146(repo, ['u-marta', 'u-daniel']);
    await montarHoyFin146(t, repo, tamano: tam, escala: esc);
    await abrirFin146(t);
  },
  '21J02_sin_acompanante': (t, tam, esc) async {
    await montarHoyFin146(t, repoCon146(), tamano: tam, escala: esc);
    await abrirFin146(t);
  },
  '21J04_primera_jornada': (t, tam, esc) async {
    final repo = repoCon146(tendencia: const TendenciaDeLaJornada(casasVisitadas: 14, ventas: 2));
    await montarHoyFin146(t, repo, tamano: tam, escala: esc);
    await abrirFin146(t);
  },
  '21J_hoja_acompaniantes': (t, tam, esc) async {
    await montarHoyFin146(t, repoCon146(), tamano: tam, escala: esc);
    await abrirFin146(t);
    await abrirHoja146(t);
  },
  '21J_finalizando': (t, tam, esc) async {
    final local = await montarHoyFin146(t, repoCon146(), tamano: tam, escala: esc);
    await abrirFin146(t);
    local.demoraFinalizar = Completer<void>();
    await t.ensureVisible(cerrar146());
    await t.tap(cerrar146());
    await t.pump(const Duration(milliseconds: 300));
  },
  '21J_error_al_cerrar': (t, tam, esc) async {
    final local = await montarHoyFin146(t, repoCon146(), tamano: tam, escala: esc);
    await abrirFin146(t);
    local.fallas = 1;
    await tocarCerrar146(t);
  },
  '21J_sin_campania': (t, tam, esc) async {
    await montarHoyFin146(
      t,
      repoCon146(tendencia: null),
      tamano: tam,
      escala: esc,
      conCampania: false,
    );
    await abrirFin146(t);
  },
};

/// Lo que tiene que haber en pantalla para decir que se llegó a cada estado de [estadosFin146].
final Map<String, Finder Function()> esperadoFin146 = {
  '21J01_con_acompanante': () => find.byKey(const Key('acompaniante_tarjeta_u-marta')),
  '21J01_con_dos_acompanantes': () => find.byKey(const Key('acompaniante_tarjeta_u-daniel')),
  '21J02_sin_acompanante': () => interruptor146(),
  '21J04_primera_jornada': () => find.byKey(const Key('finalizar_primera')),
  '21J_hoja_acompaniantes': () => fila146('u-marta'),
  '21J_finalizando': () => find.text('Finalizando…'),
  '21J_error_al_cerrar': () => find.byKey(const Key('jornada_error_fin')),
  '21J_sin_campania': () => find.byKey(const Key('finalizar_duracion')),
};
