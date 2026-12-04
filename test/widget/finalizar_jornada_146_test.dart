// «Finalizar jornada», la pantalla de antes de cerrar (vista 21, 21J·01, 21J·02 y 21J·04; HU-JOR-003, #146;
// decisión de Cristian del 30/11, «Como el dibujo»): inicio, fin y duración, la tendencia contra la jornada
// anterior y «¿Te acompañó alguien?», con el botón que cierra con los estados de 21A. Lo que se prueba va por
// artboard, estado y caso límite del flujo (doble toque, falla a mitad, dos acciones seguidas, volver y
// reentrar, datos límite y letra grande).
import 'dart:async';

import 'package:colportores_mobile/features/jornada/data/datasources/fakes/jornada_local_data_source_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/data/datasources/jornada_local_data_source.dart';
import 'package:colportores_mobile/features/jornada/data/models/jornada_model.dart';
import 'package:colportores_mobile/features/jornada/data/repositories/fakes/acompaniamiento_repository_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/domain/entities/acompaniante.dart';
import 'package:colportores_mobile/features/jornada/domain/entities/tendencia_de_la_jornada.dart';
import 'package:colportores_mobile/features/jornada/domain/services/disparador_backup.dart';
import 'package:colportores_mobile/features/jornada/presentation/pages/finalizar_jornada_page.dart';
import 'package:colportores_mobile/features/jornada/presentation/pages/resumen_jornada_page.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/acompaniamiento_providers.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_vista20_21_146_arnes.dart';

/// El almacenamiento en memoria de la app, con perillas para el cierre: espera, falla, y cuántas veces se
/// intentó.
final class _Local implements JornadaLocalDataSource {
  _Local(Iterable<JornadaModel> iniciales)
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

/// Registra los pedidos de backup: el motor real decide si hay Wi-Fi y batería.
final class _BackupFalso implements DisparadorBackup {
  @override
  Future<void> solicitar(String colportorId) async {}
}

const _casasSinTendencia = TendenciaDeLaJornada(casasVisitadas: 14, ventas: 2);

Future<_Local> _montar(
  WidgetTester tester,
  AcompaniamientoRepositoryEnMemoria repo, {
  Size tamano = telefonoGrande146,
  double escala = 1,
  bool conCampania = true,
  DateTime Function()? reloj,
  List<Override> extra = const [],
}) async {
  final local = _Local([JornadaModel.fromEntity(jornada146())]);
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

Finder _cerrar() => find.byKey(const Key('finalizar_cerrar'));
Finder _atras() => find.byKey(const Key('finalizar_atras'));
Finder _enHoy() => find.byKey(const Key('jornada_finalizar'));

String _texto(String clave) => (find.byKey(Key(clave)).evaluate().single.widget as Text).data!;

/// Toca «Finalizar jornada» en Hoy: abre la pantalla de antes de cerrar, sin cerrar nada.
Future<void> _abrirFinalizar(WidgetTester tester) async {
  await tester.ensureVisible(_enHoy());
  await tester.tap(_enHoy());
  await tester.pumpAndSettle();
}

Future<void> _tocarCerrar(WidgetTester tester) async {
  await tester.ensureVisible(_cerrar());
  await tester.tap(_cerrar());
  await tester.pumpAndSettle();
}

bool _habilitado(WidgetTester tester, Finder boton) {
  final widget = tester.widget(boton);
  if (widget is ButtonStyleButton) return widget.onPressed != null;
  if (widget is IconButton) return widget.onPressed != null;
  throw StateError('no es un botón: $widget');
}

const _fallaAlGuardar =
    'No pudimos guardar el fin de tu jornada, que sigue abierta. Probá de nuevo; si sigue pasando, '
    'avisale a tu coordinador.';

void main() {
  group('21J·01 · CERRAR CON ACOMPAÑANTE', () {
    testWidgets(
      'dado una jornada en curso con una acompañante y una anterior, cuando toco «Finalizar jornada» en Hoy, '
      'entonces veo la pantalla con ‹, Inicio, Fin, Duración, la tendencia y quién me acompaña, y todavía no se '
      'cierra nada',
      (tester) async {
        final repo = repoCon146();
        await guardarDe146(repo, ['u-marta']);
        final local = await _montar(tester, repo);

        await _abrirFinalizar(tester);

        expect(find.byType(FinalizarJornadaPage), findsOneWidget);
        expect(find.text('FINALIZAR JORNADA'), findsOneWidget);
        expect(_texto('finalizar_titulo'), 'Finalizar jornada');
        expect(_atras(), findsOneWidget);
        expect(_texto('finalizar_inicio'), '08:10');
        expect(_texto('finalizar_fin'), '14:35');
        expect(_texto('finalizar_duracion'), '6 h 25 min');
        expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsOneWidget);
        expect(_texto('jornada_tendencia_casas_variacion'), '▲ 3');
        expect(_texto('jornada_tendencia_ventas_variacion'), '▼ 1');
        expect(find.text('TE ACOMPAÑA'), findsOneWidget);
        expect(find.text('Marta Pérez'), findsOneWidget);
        expect(_cerrar(), findsOneWidget);
        expect(find.text('Finalizar jornada'), findsNWidgets(2), reason: 'el título y el botón');
        expect(local.intentos, 0, reason: 'abrir la pantalla no cierra nada');
        expect(local.real.jornadas.single.estaAbierta, isTrue);
      },
    );

    testWidgets(
      'dado la pantalla abierta, cuando toco ‹, entonces vuelvo a Hoy con la jornada en curso, y puedo volver '
      'a abrirla con lo mismo',
      (tester) async {
        final repo = repoCon146();
        await guardarDe146(repo, ['u-marta']);
        final local = await _montar(tester, repo);
        await _abrirFinalizar(tester);

        await tester.tap(_atras());
        await tester.pumpAndSettle();

        expect(find.byType(FinalizarJornadaPage), findsNothing);
        expect(find.text('Jornada activa'), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isTrue);

        await _abrirFinalizar(tester);
        expect(find.text('Marta Pérez'), findsOneWidget);
        expect(_texto('finalizar_duracion'), '6 h 25 min');
      },
    );

    testWidgets('dado la pantalla abierta, cuando uso «atrás» del sistema, entonces vuelvo a Hoy', (
      tester,
    ) async {
      await _montar(tester, repoCon146());
      await _abrirFinalizar(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(FinalizarJornadaPage), findsNothing);
      expect(find.text('Jornada activa'), findsOneWidget);
    });
  });

  group('21J·02 · CERRAR SIN ACOMPAÑANTE', () {
    testWidgets(
      'dado que nadie figura, cuando abro la pantalla, entonces veo «¿Te acompañó alguien?» apagado; lo prendo '
      'acá, elijo a Marta y cierro: el cierre dice que me acompañó (el interruptor sigue disponible hasta cerrar)',
      (tester) async {
        final repo = repoCon146();
        await _montar(tester, repo);
        await _abrirFinalizar(tester);

        expect(interruptor146(), findsOneWidget);
        expect(find.text('¿Te acompañó alguien?'), findsOneWidget);
        expect(find.text('Coordinador de tu campaña'), findsOneWidget);

        await abrirHoja146(tester);
        await marcarYListo146(tester, ['u-marta']);

        expect(find.byKey(const Key('acompaniamiento_tarjeta')), findsOneWidget);
        expect(repo.guardadosDe('jor-1'), ['u-marta']);

        await _tocarCerrar(tester);

        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(_texto('jornada_resumen_acompanio_quienes'), 'Marta Pérez');
      },
    );

    testWidgets(
      'dado que hay dos acompañantes, cuando abro la pantalla, entonces la tarjeta dice «TE ACOMPAÑAN» con una '
      'fila por persona',
      (tester) async {
        final repo = repoCon146();
        await guardarDe146(repo, ['u-marta', 'u-daniel']);
        await _montar(tester, repo);

        await _abrirFinalizar(tester);

        expect(find.text('TE ACOMPAÑAN'), findsOneWidget);
        expect(find.text('Marta Pérez'), findsOneWidget);
        expect(find.text('Daniel Ruiz'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que lo marqué en Hoy, cuando abro la pantalla, entonces la tarjeta ya está; si lo cambio acá, Hoy '
      'lo muestra al volver',
      (tester) async {
        final repo = repoCon146();
        await guardarDe146(repo, ['u-marta']);
        await _montar(tester, repo);
        await _abrirFinalizar(tester);
        expect(find.text('Marta Pérez'), findsOneWidget);

        await abrirHoja146(tester);
        await marcarYListo146(tester, ['u-daniel']);
        await tester.tap(_atras());
        await tester.pumpAndSettle();

        expect(find.text('TE ACOMPAÑAN'), findsOneWidget);
        expect(find.text('Daniel Ruiz'), findsOneWidget);
      },
    );
  });

  group('21J·04 · PRIMERA JORNADA: SIN TENDENCIA', () {
    testWidgets(
      'dado la primera jornada de la campaña, cuando abro la pantalla, entonces veo Duración, Casas visitadas '
      'y Ventas, la frase que explica la falta de tendencia, y ninguna comparación',
      (tester) async {
        final repo = repoCon146(tendencia: _casasSinTendencia);
        await _montar(tester, repo);

        await _abrirFinalizar(tester);

        expect(_texto('finalizar_duracion'), '6 h 25 min');
        expect(_texto('finalizar_casas'), '14');
        expect(_texto('finalizar_ventas'), '2');
        expect(
          _texto('finalizar_primera'),
          'Es tu primera jornada: desde mañana te mostramos cómo vas contra la anterior.',
        );
        expect(find.byKey(const Key('finalizar_inicio')), findsNothing);
        expect(find.byKey(const Key('finalizar_fin')), findsNothing);
        expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsNothing);
        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        expect(_cerrar(), findsOneWidget);
      },
    );
  });

  group('Estados de la pantalla', () {
    testWidgets(
      'cargando: mientras no se sabe cómo va contra la anterior, la pantalla ya muestra Inicio, Fin y '
      'Duración y deja cerrar; la tendencia aparece sola cuando llega',
      (tester) async {
        final tendencias = StreamController<TendenciaDeLaJornada?>();
        addTearDown(tendencias.close);
        final local = await _montar(
          tester,
          repoCon146(),
          extra: [tendenciaDeLaJornadaProvider.overrideWith((ref, clave) => tendencias.stream)],
        );

        await _abrirFinalizar(tester);

        expect(_texto('finalizar_duracion'), '6 h 25 min');
        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        expect(find.byKey(const Key('finalizar_primera')), findsNothing);
        expect(_habilitado(tester, _cerrar()), isTrue);

        tendencias.add(
          const TendenciaDeLaJornada(
            casasVisitadas: 14,
            ventas: 2,
            casasVisitadasAntes: 11,
            ventasAntes: 3,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsOneWidget);

        await _tocarCerrar(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);
      },
    );

    testWidgets(
      'vacío (sin campaña conocida): no se afirma una «primera jornada» ni una comparación; la pantalla sigue '
      'dejando cerrar y el interruptor dice «de tus campañas»',
      (tester) async {
        await _montar(tester, repoCon146(), conCampania: false);

        await _abrirFinalizar(tester);

        expect(_texto('finalizar_duracion'), '6 h 25 min');
        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        expect(find.byKey(const Key('finalizar_primera')), findsNothing);
        expect(find.text('Coordinador de tus campañas'), findsOneWidget);
        expect(_habilitado(tester, _cerrar()), isTrue);
      },
    );

    testWidgets(
      'error leyendo la tendencia: la pantalla no se rompe ni frena el cierre, solo no muestra la comparación',
      (tester) async {
        await _montar(
          tester,
          repoCon146(),
          extra: [
            tendenciaDeLaJornadaProvider.overrideWith(
              (ref, clave) => Stream.error(StateError('sin lectura')),
            ),
          ],
        );

        await _abrirFinalizar(tester);

        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        expect(_texto('finalizar_duracion'), '6 h 25 min');
        await _tocarCerrar(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
      },
    );

    testWidgets(
      'éxito y sin conexión (todo es local): al cerrar guarda el fin, muestra «JORNADA FINALIZADA» y «Volver a '
      'Hoy» lleva a Hoy sin jornada, sin dejar la pantalla de cerrar debajo',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        await _abrirFinalizar(tester);

        await _tocarCerrar(tester);

        expect(find.text('JORNADA FINALIZADA'), findsOneWidget);
        expect(find.text('Sin conexión'), findsNothing);
        expect(local.real.jornadas.single.fin, ahora146.toUtc());

        await tester.tap(find.byKey(const Key('jornada_resumen_volver')));
        await tester.pumpAndSettle();

        expect(find.byType(FinalizarJornadaPage), findsNothing);
        expect(find.byType(ResumenJornadaPage), findsNothing);
        expect(find.text('Sin jornada en curso'), findsOneWidget);
      },
    );

    testWidgets(
      'finalizando: el botón dice «Finalizando…» y no deja otro toque, y ‹ y «atrás» no sacan de la pantalla '
      'hasta que termina',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        local.demoraFinalizar = Completer<void>();
        await _abrirFinalizar(tester);

        await tester.tap(_cerrar());
        await tester.pump();

        expect(find.text('Finalizando…'), findsOneWidget);
        expect(_habilitado(tester, _cerrar()), isFalse);
        expect(_habilitado(tester, _atras()), isFalse);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(FinalizarJornadaPage), findsOneWidget);

        local.demoraFinalizar!.complete();
        await tester.pumpAndSettle();
        expect(find.text('JORNADA FINALIZADA'), findsOneWidget);
      },
    );

    testWidgets(
      'error al guardar: dice qué pasó y qué hacer, la jornada sigue abierta, el botón y ‹ vuelven a estar '
      'disponibles y el segundo intento cierra',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        local.fallas = 1;
        await _abrirFinalizar(tester);

        await _tocarCerrar(tester);

        expect(find.text(_fallaAlGuardar), findsOneWidget);
        expect(find.byType(FinalizarJornadaPage), findsOneWidget);
        expect(find.text('Finalizando…'), findsNothing);
        expect(local.real.jornadas.single.estaAbierta, isTrue);
        expect(_habilitado(tester, _cerrar()), isTrue);
        expect(_habilitado(tester, _atras()), isTrue);

        await _tocarCerrar(tester);

        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);
        expect(local.intentos, 2);
      },
    );
  });

  group('Casos límite del flujo', () {
    testWidgets(
      'doble toque y doble envío: dos toques seguidos en «Finalizar jornada» de Hoy abren una sola pantalla, y '
      'dos en el botón de cerrar hacen un solo cierre',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        local.demoraFinalizar = Completer<void>();

        await tester.ensureVisible(_enHoy());
        await tester.tap(_enHoy());
        await tester.tap(_enHoy(), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(FinalizarJornadaPage), findsOneWidget);

        await tester.tap(_cerrar());
        await tester.tap(_cerrar(), warnIfMissed: false);
        await tester.pump();
        await tester.tap(_cerrar(), warnIfMissed: false);
        local.demoraFinalizar!.complete();
        await tester.pumpAndSettle();

        expect(local.intentos, 1);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        await tester.tap(find.byKey(const Key('jornada_resumen_volver')));
        await tester.pumpAndSettle();
        expect(find.byType(ResumenJornadaPage), findsNothing);
        expect(find.text('Sin jornada en curso'), findsOneWidget);
      },
    );

    testWidgets(
      'falla a mitad de la acción y reintento mientras la primera todavía espera: ningún estado queda trabado',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        local.fallas = 2;
        await _abrirFinalizar(tester);

        await _tocarCerrar(tester);
        expect(find.text(_fallaAlGuardar), findsOneWidget);
        await _tocarCerrar(tester);
        expect(find.text(_fallaAlGuardar), findsOneWidget);
        expect(_habilitado(tester, _cerrar()), isTrue);
        expect(find.text('Finalizando…'), findsNothing);

        await _tocarCerrar(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.intentos, 3);
      },
    );

    testWidgets(
      'dos acciones seguidas: si marco acompañante y cierro antes de que termine de guardar, el acompañante se '
      'guarda igual y el cierre lo muestra',
      (tester) async {
        final repo = repoCon146()..compuerta = Completer<void>();
        final local = await _montar(tester, repo);
        await _abrirFinalizar(tester);

        await abrirHoja146(tester);
        await tester.ensureVisible(fila146('u-marta'));
        await tester.tap(fila146('u-marta'));
        await tester.pump();
        await tester.ensureVisible(listo146());
        await tester.tap(listo146());
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Guardando…'), findsOneWidget);

        await _tocarCerrar(tester);

        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);

        repo.compuerta!.complete();
        await tester.pumpAndSettle();

        expect(repo.guardadosDe('jor-1'), ['u-marta']);
        expect(_texto('jornada_resumen_acompanio_quienes'), 'Marta Pérez');
      },
    );

    testWidgets(
      'la hora de fin que elegí en Hoy se ve en «Fin» y es la que se guarda al cerrar; al volver con ‹ sigue '
      'elegida',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        await tester.tap(find.byKey(const Key('jornada_ajustar_hora_fin')));
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(const Key('hoja_hora_menos')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('hoja_hora_usar')));
        await tester.pumpAndSettle();

        await _abrirFinalizar(tester);

        expect(_texto('finalizar_fin'), '14:25');
        expect(_texto('finalizar_duracion'), '6 h 15 min');

        await tester.tap(_atras());
        await tester.pumpAndSettle();
        expect(find.text('14:25 · hace 10 min'), findsOneWidget);

        await _abrirFinalizar(tester);
        await _tocarCerrar(tester);

        expect(local.real.jornadas.single.fin, DateTime(2026, 11, 20, 14, 25).toUtc());
        await tester.tap(find.byKey(const Key('jornada_resumen_volver')));
        await tester.pumpAndSettle();
        expect(find.text('Sin jornada en curso'), findsOneWidget);
      },
    );

    testWidgets(
      'la hora elegida dejó de valer: el aviso dice qué pasó y manda a volver con ‹ a elegir otra hora de fin',
      (tester) async {
        var reloj = ahora146;
        final local = await _montar(tester, repoCon146(), reloj: () => reloj);
        await tester.tap(find.byKey(const Key('jornada_ajustar_hora_fin')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('hoja_hora_menos')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('hoja_hora_usar')));
        await tester.pumpAndSettle();
        await _abrirFinalizar(tester);
        // El reloj del teléfono avanza: la hora elegida quedó más de 30 minutos atrás.
        reloj = DateTime(2026, 11, 20, 15, 30, 10);

        await _tocarCerrar(tester);

        expect(find.byKey(const Key('jornada_error_fin')), findsOneWidget);
        expect(
          find.textContaining('Volvé con ‹, elegí otra hora de fin y probá de nuevo.'),
          findsOneWidget,
        );
        expect(local.real.jornadas.single.estaAbierta, isTrue);
        expect(_habilitado(tester, _atras()), isTrue);
      },
    );

    testWidgets(
      'la jornada ya estaba cerrada (otro teléfono): al tocar cerrar, avisa y vuelve a Hoy sin error trabado',
      (tester) async {
        final local = await _montar(tester, repoCon146());
        await _abrirFinalizar(tester);
        // Otro teléfono la cerró por su cuenta: esta pantalla todavía no se enteró.
        await local.real.finalizar(
          JornadaModel.fromEntity(jornada146(fin: DateTime(2026, 11, 20, 14, 0))),
        );

        await _tocarCerrar(tester);

        expect(find.byType(FinalizarJornadaPage), findsNothing);
        expect(find.byType(ResumenJornadaPage), findsNothing);
        expect(find.text('Esa jornada ya estaba cerrada.'), findsOneWidget);
        expect(find.text('Sin jornada en curso'), findsOneWidget);
        expect(find.byKey(const Key('jornada_error_fin')), findsNothing);
      },
    );

    testWidgets(
      'datos límite: con letra al 200 % y el teléfono chico, nada se desborda, la lista larga de acompañantes '
      'se ve entera y el botón de cerrar se alcanza y cierra',
      (tester) async {
        final repo = repoCon146(
          lista: const [
            marta146,
            daniel146,
            CoordinadorDeCampania(
              usuarioId: 'u-largo',
              nombre: 'María de los Ángeles Fernanda',
              apellido: 'Rodríguez de la Fuente Echeverría',
            ),
          ],
        );
        await guardarDe146(repo, ['u-marta', 'u-daniel', 'u-largo']);
        final local = await _montar(tester, repo, tamano: telefonoChico146, escala: 2);

        await _abrirFinalizar(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('TE ACOMPAÑAN'), findsOneWidget);
        expect(find.textContaining('Rodríguez de la Fuente'), findsOneWidget);
        expect(_texto('finalizar_duracion'), '6 h 25 min');

        await _tocarCerrar(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);
      },
    );

    testWidgets('datos límite: la jornada recién empezada dice «menos de 1 min» y deja cerrar', (
      tester,
    ) async {
      // Jornada abierta hace segundos: el reloj marca el mismo minuto del inicio.
      final recien = jornada146();
      final reloj = recien.inicio.toLocal().add(const Duration(seconds: 20));
      final abierta = _Local([JornadaModel.fromEntity(recien)]);
      await montarHoy146(
        tester,
        repoCon146(),
        local: abierta,
        reloj: () => reloj,
        extra: [disparadorBackupProvider.overrideWithValue(_BackupFalso())],
      );

      await _abrirFinalizar(tester);

      expect(_texto('finalizar_duracion'), 'menos de 1 min');
      expect(_habilitado(tester, _cerrar()), isTrue);
      expect(abierta.intentos, 0);
    });
  });
}
