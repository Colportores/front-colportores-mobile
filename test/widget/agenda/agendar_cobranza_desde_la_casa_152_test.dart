// «Agendar cobranza» desde la casa (vista 22, grupo C, HU-VIS-006, #152): «Cambiar» de la tarjeta de la
// cobranza agendada abre el formulario con la persona y la venta ya puestas, sobre la MISMA cita (22C·02);
// al guardar deja el aviso con el lugar (22C·03); sin alternativa, el atajo «+ Cobrar en otro lugar»
// vincula una sin salir (22C·04). Casos límite: «Cancelar», doble toque, falla a mitad, la cita que
// ya no está, venta sin leer y texto 2.0.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/detalle_de_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/detalle_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/modificar_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agendar_visita.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_donde_cobrar.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_ubicacion_alternativa.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/detalle_agenda_arnes.dart';
import '../../helpers/ubicacion_alternativa_falsos.dart';

final _guardar = find.byKey(ClavesModificarAgenda.guardar);
final _cancelar = find.byKey(ClavesModificarAgenda.cancelar);
final _atajo = find.byKey(ClavesModificarAgenda.cobrarEnOtroLugar);

final _farmacia = ubicacionParaAlternativa('ub-farmacia', nombre: 'Farmacia Italia');

UbicacionAlternativaRepositorioFalso _conFarmacia() =>
    UbicacionAlternativaRepositorioFalso(inicial: UbicacionAlternativaVigente(_farmacia));

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await asentarDetalle(tester);
}

Future<ArnesDetalle> _montar(
  WidgetTester tester, {
  UbicacionAlternativaRepositorioFalso? alternativas,
  AgendaRepositorioDetalle? repo,
  double escala = 1,
  DetalleDeAgenda? detalle,
}) async {
  final arnes = await montarDetalle(
    tester,
    detalle: detalle ?? DetalleDeAgenda(agenda: agendaDelDetalle(tipo: TipoAgenda.cobranza)),
    repo: repo,
    alternativas: alternativas ?? _conFarmacia(),
    escala: escala,
    cambiarCobranza: true,
    abrir: false,
  );
  await tester.tap(find.text('abrir detalle'));
  await asentarDetalle(tester);
  return arnes;
}

void main() {
  group('22C·02 · Agendar cobranza desde la casa', () {
    testWidgets(
      'dado «Cambiar», cuando se abre, entonces dibuja el formulario del canvas, sin tipo ni '
      'persona',
      (tester) async {
        await _montar(tester);
        expect(find.text('AGENDAR COBRANZA'), findsOneWidget);
        expect(find.text('Agendar cobranza'), findsOneWidget);
        expect(find.byKey(ClavesModificarAgenda.subtituloDesdeLaCasa), findsOneWidget);
        expect(find.text('María Fernández'), findsOneWidget);
        // Ni selector de tipo, ni franjas, ni nota: la persona y la venta vienen de la casa.
        expect(find.text('TIPO'), findsNothing);
        expect(find.text('FRANJA SUGERIDA'), findsNothing);
        expect(find.text('NOTA (OPCIONAL)'), findsNothing);
        expect(find.text('DÍA Y HORA'), findsOneWidget);
        expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
        expect(find.text('Farmacia Italia'), findsOneWidget);
        expect(find.descendant(of: _guardar, matching: find.text('Agendar')), findsOneWidget);
        expect(_cancelar, findsOneWidget);
      },
    );

    testWidgets(
      'dado «Agendar», cuando se guarda, entonces reprograma la MISMA cita en la alternativa '
      'y avisa dónde (22C·03)',
      (tester) async {
        final a = await _montar(tester);
        await _tocar(tester, _guardar);

        final cambios = a.repo.recibidos.single;
        expect(cambios.agendaId, 'ag-1');
        expect(cambios.tipo, TipoAgenda.cobranza);
        expect(cambios.cambiaLaAlternativa, isTrue);
        expect(cambios.ubicacionAltId, 'ub-farmacia');
        expect(a.cambiadas, [true]);
        // Una sola cita: lo guardado es la misma agenda.
        expect(a.repo.detalle!.agenda.id, 'ag-1');
        expect(
          find.text('Cobranza agendada: sáb 24/10 · 14:30 en Farmacia Italia.'),
          findsOneWidget,
        );
        expect(find.text('AGENDAR COBRANZA'), findsNothing);
      },
    );

    testWidgets('dado «Cancelar», cuando se toca, entonces vuelve sin guardar nada ni avisar', (
      tester,
    ) async {
      final a = await _montar(tester);
      await _tocar(tester, _cancelar);

      expect(a.repo.recibidos, isEmpty);
      expect(a.cambiadas, [false]);
      expect(find.textContaining('Cobranza agendada'), findsNothing);
    });

    testWidgets(
      'dado «Cambiar» de la tarjeta DÓNDE, cuando se elige la casa, entonces se agenda en '
      'la casa y el aviso no nombra un lugar',
      (tester) async {
        final a = await _montar(tester);
        await _tocar(tester, find.byKey(ClavesDondeCobrar.cambiar));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
        await _tocar(tester, _guardar);

        expect(a.repo.recibidos.single.ubicacionAltId, isNull);
        expect(find.text('Cobranza agendada: sáb 24/10 · 14:30.'), findsOneWidget);
      },
    );

    testWidgets(
      'dado un doble toque en «Agendar», cuando se toca dos veces, entonces se guarda una '
      'sola vez',
      (tester) async {
        final repo = AgendaRepositorioDetalle(
          DetalleDeAgenda(agenda: agendaDelDetalle(tipo: TipoAgenda.cobranza)),
        )..compuerta = Completer<void>();
        await _montar(tester, repo: repo);
        await tester.tap(_guardar);
        await tester.pump();
        await tester.tap(_guardar, warnIfMissed: false);
        await tester.pump();
        expect(repo.recibidos, hasLength(1));
        repo.compuerta!.complete();
        await asentarDetalle(tester);
      },
    );

    testWidgets(
      'dado que el guardado falla, cuando se reintenta, entonces «Agendar» vuelve a poder '
      'tocarse y no queda trabado',
      (tester) async {
        final repo = AgendaRepositorioDetalle(
          DetalleDeAgenda(agenda: agendaDelDetalle(tipo: TipoAgenda.cobranza)),
        )..fallas.add(const FailureInesperado());
        final a = await _montar(tester, repo: repo);
        await _tocar(tester, _guardar);
        expect(find.descendant(of: _guardar, matching: find.text('Reintentar')), findsOneWidget);
        expect(a.cambiadas, isEmpty);
        await _tocar(tester, _guardar);
        expect(repo.recibidos, hasLength(2));
        expect(a.cambiadas, [true]);
      },
    );

    testWidgets(
      'dado que la cita ya no está, cuando se toca «Cambiar», entonces lanza para que la hoja '
      'avise y no abre nada',
      (tester) async {
        final repo = AgendaRepositorioDetalle(null);
        final a = await montarDetalle(
          tester,
          repo: repo,
          alternativas: _conFarmacia(),
          cambiarCobranza: true,
          abrir: false,
        );
        await tester.tap(find.text('abrir detalle'));
        await asentarDetalle(tester);

        expect(a.erroresAlCambiar, hasLength(1));
        expect(find.text('AGENDAR COBRANZA'), findsNothing);
      },
    );

    testWidgets(
      'dado volver a entrar, cuando se cancela y se reabre, entonces el formulario empieza de '
      'nuevo con la sugerida',
      (tester) async {
        await _montar(tester);
        await _tocar(tester, find.byKey(ClavesDondeCobrar.cambiar));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
        await _tocar(tester, _cancelar);
        await tester.tap(find.text('abrir detalle'));
        await asentarDetalle(tester);
        expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      },
    );

    testWidgets(
      'dado el texto al doble de tamaño, cuando se abre, entonces no desborda y los botones '
      'se alcanzan',
      (tester) async {
        await _montar(tester, escala: 2);
        await tester.ensureVisible(_cancelar);
        expect(_cancelar, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('22C·04 · Sin alternativa: el atajo', () {
    testWidgets(
      'dado una persona sin alternativa, cuando se abre, entonces propone la casa y ofrece '
      '«+ Cobrar en otro lugar»',
      (tester) async {
        await _montar(tester, alternativas: UbicacionAlternativaRepositorioFalso());
        expect(find.text('Su casa'), findsOneWidget);
        expect(find.byKey(ClavesDondeCobrar.cambiar), findsNothing);
        expect(find.text('+ Cobrar en otro lugar'), findsOneWidget);
      },
    );

    testWidgets('dado una alternativa vigente, cuando se abre, entonces no ofrece el atajo', (
      tester,
    ) async {
      await _montar(tester);
      expect(_atajo, findsNothing);
    });

    testWidgets('dado el atajo, cuando se toca, entonces abre el selector 22A·02 sin salir del '
        'formulario', (tester) async {
      final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [_farmacia]);
      await _montar(tester, alternativas: alternativas);
      await _tocar(tester, _atajo);
      expect(find.text('¿Dónde le cobrás?'), findsOneWidget);
      expect(find.text('COBRAR EN OTRO LUGAR'), findsOneWidget);
      // Cerrar el selector sin elegir deja el formulario como estaba.
      await tester.tap(find.byTooltip('Cerrar'));
      await asentarDetalle(tester);
      expect(find.text('AGENDAR COBRANZA'), findsOneWidget);
      expect(alternativas.establecidas, isEmpty);
    });

    testWidgets('dado el selector, cuando se elige una ubicación, entonces se vincula y la tarjeta '
        'pasa a «DÓNDE · SUGERIDA»', (tester) async {
      final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [_farmacia]);
      final a = await _montar(tester, alternativas: alternativas);
      await _tocar(tester, _atajo);
      await _tocar(tester, find.text('Farmacia Italia'));

      expect(alternativas.establecidas, ['ub-farmacia']);
      expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      expect(_atajo, findsNothing);
      await _tocar(tester, _guardar);
      expect(a.repo.recibidos.single.ubicacionAltId, 'ub-farmacia');
      expect(find.text('Cobranza agendada: sáb 24/10 · 14:30 en Farmacia Italia.'), findsOneWidget);
    });

    testWidgets(
      'dado que vincular falla, cuando se elige, entonces avisa, el atajo sigue y se puede '
      'volver a intentar',
      (tester) async {
        final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [_farmacia])
          ..resultadosEstablecer.add(const FailureInesperado());
        await _montar(tester, alternativas: alternativas);
        await _tocar(tester, _atajo);
        await _tocar(tester, find.text('Farmacia Italia'));

        expect(find.byKey(ClavesModificarAgenda.avisoVincular), findsOneWidget);
        expect(_atajo, findsOneWidget);
        await _tocar(tester, _atajo);
        await _tocar(tester, find.text('Farmacia Italia'));
        expect(alternativas.establecidas, ['ub-farmacia', 'ub-farmacia']);
        expect(find.byKey(ClavesModificarAgenda.avisoVincular), findsNothing);
      },
    );

    testWidgets('dado un doble toque en el atajo, cuando se toca dos veces, entonces abre un solo '
        'selector', (tester) async {
      final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [_farmacia]);
      await _montar(tester, alternativas: alternativas);
      await tester.ensureVisible(_atajo);
      await tester.tap(_atajo);
      await tester.tap(_atajo, warnIfMissed: false);
      await asentarDetalle(tester);
      expect(find.text('COBRAR EN OTRO LUGAR'), findsOneWidget);
    });
  });

  group('Fuera del modo «desde la casa»', () {
    testWidgets(
      'dado «Modificar» de siempre, cuando se abre, entonces sigue con el tipo, la franja y la '
      'nota',
      (tester) async {
        await montarDetalle(
          tester,
          detalle: DetalleDeAgenda(agenda: agendaDelDetalle()),
          alternativas: _conFarmacia(),
        );
        await _tocar(tester, find.byKey(ClavesDetalleAgenda.modificar));
        expect(find.text('TIPO'), findsOneWidget);
        expect(find.text('FRANJA SUGERIDA'), findsOneWidget);
        expect(find.byKey(ClavesAgendarVisita.campoDiaYHora), findsOneWidget);
        expect(_cancelar, findsNothing);
        expect(_atajo, findsNothing);
      },
    );
  });
}
