// «Agendar cobranza en la ubicación alternativa» (vista 22, grupo B, HU-VIS-006, #152): la tarjeta
// «DÓNDE» del formulario «Agendar visita» cuando el tipo es cobranza. Un grupo por artboard (22B·01 a
// 22B·05) y los casos límite: doble toque, falla a mitad del guardado, dos cambios seguidos, volver
// atrás y reentrar, y datos límite (nombre largo, textScaler 2.0, lectura que tarda o que falla).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agendar_visita.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_donde_cobrar.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_ubicacion_alternativa.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart';
import '../../helpers/ubicacion_alternativa_falsos.dart';

final _boton = find.byKey(ClavesAgendarVisita.botonAgendar);
final _tarjeta = find.byKey(ClavesDondeCobrar.tarjeta);
final _cambiar = find.byKey(ClavesDondeCobrar.cambiar);

/// Farmacia Italia, la alternativa del canvas (Av. Italia 2810, negocio, con nombre).
final _farmacia = ubicacionParaAlternativa('ub-farmacia', nombre: 'Farmacia Italia');

UbicacionAlternativaRepositorioFalso _conFarmacia() =>
    UbicacionAlternativaRepositorioFalso(inicial: UbicacionAlternativaVigente(_farmacia));

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await asentarAgendar(tester);
}

Future<void> _agendar(WidgetTester tester) => _tocar(tester, _boton);

Future<ArnesAgendar> _montar(
  WidgetTester tester, {
  UbicacionAlternativaRepositorioFalso? alternativas,
  AgendaRepositorioQueAgenda? repo,
  double escala = 1,
  TipoAgenda tipo = TipoAgenda.cobranza,
  String? espacioPersonaId = 'ep-p1',
}) => montarAgendar(
  tester,
  alternativas: alternativas ?? _conFarmacia(),
  repo: repo,
  escala: escala,
  tipo: tipo,
  espacioPersonaId: espacioPersonaId,
);

void main() {
  group('22B·01 · Cobranza con la alternativa sugerida', () {
    testWidgets('dado una alternativa vigente, cuando se abre, entonces la sugiere con «Cambiar»', (
      tester,
    ) async {
      await _montar(tester);
      expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      expect(find.text('Farmacia Italia'), findsOneWidget);
      expect(find.text('Av. Italia 2810 · su ubicación alternativa'), findsOneWidget);
      expect(_cambiar, findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
      expect(find.byKey(ClavesDondeCobrar.avisoDeBaja), findsNothing);
    });

    testWidgets('dado la sugerida, cuando se agenda, entonces guarda la alternativa y el aviso lleva '
        'su dirección (22B·05)', (tester) async {
      final a = await _montar(tester);
      await _agendar(tester);
      final agenda = a.repo.recibidas.single.agenda;
      expect(agenda.tipo, TipoAgenda.cobranza);
      expect(agenda.ubicacionAltId, 'ub-farmacia');
      // 22B·05: el recordatorio menciona la dirección alternativa y no la de la casa, ni a la persona.
      final direccion = a.recordatorios.programados.values.single.direccion;
      expect(direccion, 'Av. Italia 2810');
      expect(direccion, isNot(contains('Mataojo')));
      expect(direccion, isNot(contains('María')));
      expect(a.resultados, [true]);
    });

    testWidgets(
      'dado una alternativa sin nombre, cuando se abre, entonces el título es la dirección',
      (tester) async {
        await _montar(
          tester,
          alternativas: UbicacionAlternativaRepositorioFalso(
            inicial: UbicacionAlternativaVigente(ubicacionParaAlternativa('ub-sin-nombre')),
          ),
        );
        expect(find.text('Av. Italia 2810'), findsOneWidget);
        expect(find.text('Su ubicación alternativa'), findsOneWidget);
      },
    );

    testWidgets('dado una entrevista, cuando se abre, entonces no hay tarjeta «DÓNDE»', (
      tester,
    ) async {
      final a = await _montar(tester, tipo: TipoAgenda.entrevista);
      expect(_tarjeta, findsNothing);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
    });

    testWidgets('dado una entrevista, cuando se pasa a cobranza y se vuelve, entonces la tarjeta '
        'aparece y se va, y la entrevista no guarda alternativa', (tester) async {
      final a = await _montar(tester, tipo: TipoAgenda.entrevista);
      await _tocar(tester, find.text('Cobranza'));
      expect(_tarjeta, findsOneWidget);
      await _tocar(tester, find.text('Entrevista'));
      expect(_tarjeta, findsNothing);
      await _agendar(tester);
      final agenda = a.repo.recibidas.single.agenda;
      expect(agenda.tipo, TipoAgenda.entrevista);
      expect(agenda.ubicacionAltId, isNull);
    });

    testWidgets(
      'dado una cobranza sin persona, cuando se abre, entonces no hay tarjeta y va a la casa',
      (tester) async {
        final a = await _montar(tester, espacioPersonaId: null);
        expect(_tarjeta, findsNothing);
        await _agendar(tester);
        expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
      },
    );
  });

  group('22B·02 · Cambiar dónde', () {
    testWidgets(
      'dado la sugerida, cuando se toca «Cambiar», entonces la hoja ofrece la alternativa '
      'elegida y la casa',
      (tester) async {
        await _montar(tester);
        await _tocar(tester, _cambiar);
        expect(find.byKey(ClavesDondeCobrar.hoja), findsOneWidget);
        expect(find.text('¿Dónde le cobrás?'), findsOneWidget);
        expect(find.text('Av. Italia 2810 · alternativa'), findsOneWidget);
        expect(find.text('Su casa'), findsOneWidget);
        expect(find.text('Mataojo 2044 · Depto 3B'), findsWidgets);
        expect(find.text('Listo'), findsOneWidget);
      },
    );

    testWidgets(
      'dado la hoja, cuando se elige «Su casa» y «Listo», entonces se agenda en la casa con '
      'la dirección de la casa',
      (tester) async {
        final a = await _montar(tester);
        await _tocar(tester, _cambiar);
        await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
        expect(find.byKey(ClavesDondeCobrar.hoja), findsNothing);
        expect(find.text('Su casa'), findsOneWidget);
        // Ya la eligió ella: deja de ser «SUGERIDA».
        expect(find.text('DÓNDE'), findsOneWidget);
        expect(find.text('DÓNDE · SUGERIDA'), findsNothing);
        await _agendar(tester);
        expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
        expect(a.recordatorios.programados.values.single.direccion, 'Mataojo 2044 · Depto 3B');
      },
    );

    testWidgets('dado la hoja, cuando se cierra sin «Listo», entonces no cambia nada', (
      tester,
    ) async {
      final a = await _montar(tester);
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
      // Cierra tocando afuera: la elección no se confirma.
      await tester.tapAt(const Offset(195, 20));
      await asentarAgendar(tester);
      expect(find.byKey(ClavesDondeCobrar.hoja), findsNothing);
      expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, 'ub-farmacia');
    });

    testWidgets('dado la casa elegida, cuando se vuelve a cambiar a la alternativa, entonces '
        'se guarda la alternativa (dos cambios seguidos)', (tester) async {
      final a = await _montar(tester);
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
      await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionAlternativa));
      await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
      expect(find.text('Farmacia Italia'), findsOneWidget);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, 'ub-farmacia');
    });

    testWidgets(
      'dado un nombre larguísimo y texto 2.0, cuando se abre la hoja, entonces no desborda',
      (tester) async {
        await _montar(
          tester,
          escala: 2,
          alternativas: UbicacionAlternativaRepositorioFalso(
            inicial: UbicacionAlternativaVigente(
              ubicacionParaAlternativa('ub-larga', nombre: 'Farmacia Italia y Droguería ' * 3),
            ),
          ),
        );
        await _tocar(tester, _cambiar);
        expect(find.byKey(ClavesDondeCobrar.hojaListo), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('22B·03 · Sin alternativa: se propone la casa', () {
    testWidgets('dado una persona sin alternativa, cuando se abre, entonces propone su casa sin '
        '«Cambiar»', (tester) async {
      final a = await _montar(tester, alternativas: UbicacionAlternativaRepositorioFalso());
      expect(find.text('DÓNDE'), findsOneWidget);
      expect(find.text('Su casa'), findsOneWidget);
      expect(find.text('Mataojo 2044 · Depto 3B'), findsWidgets);
      expect(_cambiar, findsNothing);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
      expect(a.recordatorios.programados.values.single.direccion, 'Mataojo 2044 · Depto 3B');
    });
  });

  group('22B·04 · La alternativa está dada de baja', () {
    testWidgets('dado una alternativa de baja, cuando se abre, entonces avisa y propone la casa', (
      tester,
    ) async {
      final a = await _montar(
        tester,
        alternativas: UbicacionAlternativaRepositorioFalso(
          inicial: UbicacionAlternativaDeBaja('ub-farmacia', ubicacion: _farmacia),
        ),
      );
      expect(
        find.text(
          'Farmacia Italia está dada de baja. Proponemos su casa; actualizá la alternativa en su ficha.',
        ),
        findsOneWidget,
      );
      expect(find.text('Su casa'), findsOneWidget);
      expect(_cambiar, findsNothing);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
    });

    testWidgets(
      'dado una alternativa que no está en el teléfono, cuando se abre, entonces no afirma '
      'que esté de baja',
      (tester) async {
        await _montar(
          tester,
          alternativas: UbicacionAlternativaRepositorioFalso(
            inicial: const UbicacionAlternativaFaltante('ub-farmacia'),
          ),
        );
        expect(find.byKey(ClavesDondeCobrar.avisoDeBaja), findsOneWidget);
        expect(find.textContaining('dada de baja'), findsNothing);
        expect(find.textContaining('No encontramos la ubicación alternativa'), findsOneWidget);
      },
    );

    testWidgets('dado la alternativa que se da de baja con el formulario abierto, cuando llega, '
        'entonces el aviso aparece y lo que se guarda es la casa', (tester) async {
      final alternativas = _conFarmacia();
      final a = await _montar(tester, alternativas: alternativas);
      expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      alternativas.ponerEstado(UbicacionAlternativaDeBaja('ub-farmacia', ubicacion: _farmacia));
      await asentarAgendar(tester);
      expect(find.byKey(ClavesDondeCobrar.avisoDeBaja), findsOneWidget);
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
    });
  });

  group('Leyendo dónde se cobra', () {
    testWidgets(
      'dado que la lectura tarda, cuando se abre, entonces dice «Buscando…» y no deja agendar '
      'hasta que llega',
      (tester) async {
        final alternativas = UbicacionAlternativaRepositorioFalso()..sinLectura();
        final a = await _montar(tester, alternativas: alternativas);
        expect(find.byKey(ClavesDondeCobrar.cargando), findsOneWidget);
        expect(find.text('Buscando dónde se le cobra…'), findsOneWidget);
        await tester.ensureVisible(_boton);
        await tester.tap(_boton, warnIfMissed: false);
        await asentarAgendar(tester);
        expect(a.repo.recibidas, isEmpty);
        alternativas.ponerEstado(UbicacionAlternativaVigente(_farmacia));
        await asentarAgendar(tester);
        expect(find.byKey(ClavesDondeCobrar.cargando), findsNothing);
        await _agendar(tester);
        expect(a.repo.recibidas.single.agenda.ubicacionAltId, 'ub-farmacia');
      },
    );

    testWidgets(
      'dado que la lectura falla, cuando se abre, entonces avisa y «Reintentar» vuelve a leer',
      (tester) async {
        final alternativas = _conFarmacia()..errorAlObservar = StateError('x');
        await _montar(tester, alternativas: alternativas);
        expect(find.byKey(ClavesDondeCobrar.error), findsOneWidget);
        expect(
          find.text('No pudimos leer dónde se le cobra. Si agendás igual, se cobra en su casa.'),
          findsOneWidget,
        );
        alternativas.errorAlObservar = null;
        await _tocar(tester, find.byKey(ClavesDondeCobrar.reintentar));
        expect(find.byKey(ClavesDondeCobrar.error), findsNothing);
        expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      },
    );

    testWidgets('dado que la lectura falla, cuando se agenda igual, entonces se cobra en la casa', (
      tester,
    ) async {
      final a = await _montar(
        tester,
        alternativas: _conFarmacia()..errorAlObservar = StateError('x'),
      );
      await _agendar(tester);
      expect(a.repo.recibidas.single.agenda.ubicacionAltId, isNull);
    });
  });

  group('Casos límite del guardado', () {
    testWidgets(
      'dado un doble toque en «Agendar», cuando se toca dos veces, entonces se agenda una '
      'sola vez',
      (tester) async {
        final repo = AgendaRepositorioQueAgenda()..compuerta = Completer<void>();
        final a = await _montar(tester, repo: repo);
        await tester.ensureVisible(_boton);
        await tester.tap(_boton);
        await tester.pump();
        await tester.tap(_boton, warnIfMissed: false);
        await tester.pump();
        expect(repo.recibidas, hasLength(1));
        repo.compuerta!.complete();
        await asentarAgendar(tester);
        expect(repo.cuantasQuedaron, 1);
        expect(a.resultados, [true]);
      },
    );

    testWidgets('dado que el guardado falla, cuando se reintenta, entonces el botón vuelve a estar '
        'habilitado y se guarda la misma alternativa con el mismo id', (tester) async {
      final repo = AgendaRepositorioQueAgenda()..fallas.add(const FailureInesperado());
      final a = await _montar(tester, repo: repo);
      await _agendar(tester);
      expect(find.text('Reintentar'), findsWidgets);
      expect(a.resultados, isEmpty);
      await _agendar(tester);
      expect(repo.recibidas, hasLength(2));
      expect(repo.recibidas.map((r) => r.agenda.id).toSet(), hasLength(1));
      expect(repo.recibidas.map((r) => r.agenda.ubicacionAltId).toSet(), {'ub-farmacia'});
      expect(a.resultados, [true]);
    });

    testWidgets('dado que la alternativa cambió y el servidor local la rechaza, cuando se agenda, '
        'entonces dice qué pasó y qué hacer', (tester) async {
      final repo = AgendaRepositorioQueAgenda()
        ..fallas.add(
          const FailureValidacion(
            campos: {
              'ubicacionAlternativa':
                  'La ubicación alternativa de esa persona cambió. Revisala y volvé a agendar.',
            },
          ),
        );
      await _montar(tester, repo: repo);
      await _agendar(tester);
      expect(
        find.text('La ubicación alternativa de esa persona cambió. Revisala y volvé a agendar.'),
        findsOneWidget,
      );
      expect(find.descendant(of: _boton, matching: find.text('Reintentar')), findsOneWidget);
    });

    testWidgets(
      'dado que se cierra y se vuelve a abrir, cuando reentra, entonces la elección no se '
      'arrastra: vuelve la alternativa sugerida',
      (tester) async {
        await _montar(tester);
        await _tocar(tester, _cambiar);
        await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
        await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
        expect(find.text('DÓNDE'), findsOneWidget);
        await _tocar(tester, find.byKey(ClavesAgendarVisita.cerrar));
        await abrirAgendar(tester);
        expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
      },
    );

    testWidgets(
      'dado el texto al doble de tamaño, cuando se abre, entonces la tarjeta se ve entera '
      'sin desbordar',
      (tester) async {
        await _montar(tester, escala: 2);
        expect(_tarjeta, findsOneWidget);
        expect(_cambiar, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
