// «Modificar agenda» con la tarjeta «DÓNDE» de la vista 22 (23C·02, HU-VIS-006, #152): pasar una agenda a
// cobranza propone la alternativa de la persona; reprogramar una cobranza ya agendada en la alternativa
// la deja donde estaba. Casos límite: sin tocar nada, doble toque, falla a mitad, alternativa dada de
// baja, lectura que tarda y texto 2.0.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/detalle_de_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/detalle_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/modificar_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agendar_visita.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_donde_cobrar.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_ubicacion_alternativa.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/detalle_agenda_arnes.dart';
import '../../helpers/modificar_ubicacion_falsos.dart';
import '../../helpers/ubicacion_alternativa_falsos.dart';

final _guardar = find.byKey(ClavesModificarAgenda.guardar);
final _tarjeta = find.byKey(ClavesDondeCobrar.tarjeta);
final _cambiar = find.byKey(ClavesDondeCobrar.cambiar);

final _farmacia = ubicacionParaAlternativa('ub-farmacia', nombre: 'Farmacia Italia');
final _oficina = ubicacionParaAlternativa(
  'ub-oficina',
  nombre: 'Oficina Central',
  calle: 'Mercedes',
  numero: '1200',
);

UbicacionAlternativaRepositorioFalso _conFarmacia() =>
    UbicacionAlternativaRepositorioFalso(inicial: UbicacionAlternativaVigente(_farmacia));

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await asentarDetalle(tester);
}

/// Abre «Modificar» desde el detalle.
Future<void> _modificar(WidgetTester tester) =>
    _tocar(tester, find.byKey(ClavesDetalleAgenda.modificar));

Future<ArnesDetalle> _montar(
  WidgetTester tester, {
  TipoAgenda tipo = TipoAgenda.entrevista,
  String? ubicacionAltId,
  UbicacionAlternativaRepositorioFalso? alternativas,
  AgendaRepositorioDetalle? repo,
  double escala = 1,
  RepoEdicionFalso? ubicaciones,
}) async {
  final arnes = await montarDetalle(
    tester,
    detalle: DetalleDeAgenda(
      agenda: agendaDelDetalle(tipo: tipo, ubicacionAltId: ubicacionAltId),
    ),
    repo: repo,
    alternativas: alternativas ?? _conFarmacia(),
    escala: escala,
    extras: [if (ubicaciones != null) ubicacionRepositoryProvider.overrideWithValue(ubicaciones)],
  );
  await _modificar(tester);
  return arnes;
}

void main() {
  group('23C·02 · Pasar a cobranza', () {
    testWidgets(
      'dado una entrevista, cuando se la pasa a cobranza, entonces propone la alternativa '
      '(«SUGERIDA») y la guarda',
      (tester) async {
        final a = await _montar(tester);
        expect(_tarjeta, findsNothing);
        await _tocar(tester, find.text('Cobranza'));
        expect(find.text('DÓNDE · SUGERIDA'), findsOneWidget);
        expect(find.text('Farmacia Italia'), findsOneWidget);
        await _tocar(tester, _guardar);
        final cambios = a.repo.recibidos.single;
        expect(cambios.tipo, TipoAgenda.cobranza);
        expect(cambios.cambiaLaAlternativa, isTrue);
        expect(cambios.ubicacionAltId, 'ub-farmacia');
        // El recordatorio reprogramado lleva la dirección de la alternativa, no la de la casa.
        expect(a.recordatorios.programados.values.single.direccion, 'Av. Italia 2810');
      },
    );

    testWidgets('dado la alternativa sugerida, cuando se elige «Su casa», entonces guarda la casa', (
      tester,
    ) async {
      final a = await _montar(tester);
      await _tocar(tester, find.text('Cobranza'));
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
      await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
      await _tocar(tester, _guardar);
      final cambios = a.repo.recibidos.single;
      // La entrevista no tenía alternativa y se pidió la casa: nada que cambiar en la alternativa.
      expect(cambios.cambiaLaAlternativa, isFalse);
      expect(cambios.ubicacionAltId, isNull);
    });

    testWidgets(
      'dado una entrevista sin tocar el tipo, cuando se guarda, entonces no manda alternativa',
      (tester) async {
        final a = await _montar(tester);
        await _tocar(tester, _guardar);
        final cambios = a.repo.recibidos.single;
        expect(cambios.tipo, TipoAgenda.entrevista);
        expect(cambios.cambiaLaAlternativa, isFalse);
        expect(cambios.ubicacionAltId, isNull);
      },
    );

    testWidgets(
      'dado una persona sin alternativa, cuando se pasa a cobranza, entonces propone la casa '
      'sin «Cambiar»',
      (tester) async {
        final a = await _montar(tester, alternativas: UbicacionAlternativaRepositorioFalso());
        await _tocar(tester, find.text('Cobranza'));
        expect(find.text('Su casa'), findsOneWidget);
        expect(_cambiar, findsNothing);
        await _tocar(tester, _guardar);
        expect(a.repo.recibidos.single.cambiaLaAlternativa, isFalse);
      },
    );
  });

  group('Reprogramar una cobranza ya agendada', () {
    testWidgets('dado una cobranza en la alternativa, cuando se abre, entonces la muestra como '
        '«DÓNDE» (no sugerida) y reprogramar la conserva', (tester) async {
      final a = await _montar(tester, tipo: TipoAgenda.cobranza, ubicacionAltId: 'ub-farmacia');
      expect(find.text('DÓNDE'), findsOneWidget);
      expect(find.text('Farmacia Italia'), findsOneWidget);
      await _tocar(tester, _guardar);
      final cambios = a.repo.recibidos.single;
      expect(cambios.cambiaLaAlternativa, isFalse);
      expect(a.repo.detalle!.agenda.ubicacionAltId, 'ub-farmacia');
    });

    testWidgets('dado una cobranza en la casa y la persona con alternativa, cuando se reprograma, '
        'entonces sigue en la casa (la sugerida es solo para agendas nuevas)', (tester) async {
      final a = await _montar(tester, tipo: TipoAgenda.cobranza);
      expect(find.text('Su casa'), findsOneWidget);
      await _tocar(tester, _guardar);
      expect(a.repo.recibidos.single.cambiaLaAlternativa, isFalse);
      expect(a.repo.detalle!.agenda.ubicacionAltId, isNull);
    });

    testWidgets('dado una cobranza en la casa, cuando se la cambia a la alternativa, entonces la '
        'guarda', (tester) async {
      final a = await _montar(tester, tipo: TipoAgenda.cobranza);
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionAlternativa));
      await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
      await _tocar(tester, _guardar);
      final cambios = a.repo.recibidos.single;
      expect(cambios.cambiaLaAlternativa, isTrue);
      expect(cambios.ubicacionAltId, 'ub-farmacia');
      expect(a.repo.detalle!.agenda.ubicacionAltId, 'ub-farmacia');
    });

    testWidgets(
      'dado una cobranza en la alternativa, cuando se la pasa a entrevista, entonces pierde '
      'la alternativa',
      (tester) async {
        final a = await _montar(tester, tipo: TipoAgenda.cobranza, ubicacionAltId: 'ub-farmacia');
        await _tocar(tester, find.text('Entrevista'));
        expect(_tarjeta, findsNothing);
        await _tocar(tester, _guardar);
        expect(a.repo.recibidos.single.tipo, TipoAgenda.entrevista);
        expect(a.repo.detalle!.agenda.ubicacionAltId, isNull);
      },
    );

    // P5 de #145: lo ya agendado no cambia cuando la persona quita o cambia su alternativa después.
    for (final (nombre, alternativas) in [
      ('quitó', null),
      ('cambió a otra', UbicacionAlternativaVigente(_oficina)),
    ]) {
      testWidgets(
        'dado una cobranza en la farmacia y una persona que $nombre su alternativa, cuando '
        'se reprograma sin tocar «DÓNDE», entonces la cita sigue en la farmacia',
        (tester) async {
          final a = await _montar(
            tester,
            tipo: TipoAgenda.cobranza,
            ubicacionAltId: 'ub-farmacia',
            alternativas: UbicacionAlternativaRepositorioFalso(
              inicial: alternativas ?? const SinUbicacionAlternativa(),
            ),
            ubicaciones: RepoEdicionFalso(_farmacia),
          );
          expect(find.text('DÓNDE'), findsOneWidget);
          expect(find.text('Farmacia Italia'), findsOneWidget);
          expect(find.text('Oficina Central'), findsNothing);
          await _tocar(tester, _guardar);
          final cambios = a.repo.recibidos.single;
          expect(cambios.cambiaLaAlternativa, isFalse);
          expect(a.repo.detalle!.agenda.ubicacionAltId, 'ub-farmacia');
          // El recordatorio lleva la dirección de la cita, no la de la casa.
          expect(a.recordatorios.programados.values.single.direccion, 'Av. Italia 2810');
        },
      );
    }

    testWidgets('dado una cobranza en la farmacia y una persona sin alternativa, cuando se elige '
        '«Su casa», entonces la cita pasa a la casa', (tester) async {
      final a = await _montar(
        tester,
        tipo: TipoAgenda.cobranza,
        ubicacionAltId: 'ub-farmacia',
        alternativas: UbicacionAlternativaRepositorioFalso(),
        ubicaciones: RepoEdicionFalso(_farmacia),
      );
      await _tocar(tester, _cambiar);
      await _tocar(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
      await _tocar(tester, find.byKey(ClavesDondeCobrar.hojaListo));
      await _tocar(tester, _guardar);
      expect(a.repo.recibidos.single.cambiaLaAlternativa, isTrue);
      expect(a.repo.detalle!.agenda.ubicacionAltId, isNull);
    });

    testWidgets(
      'dado una cobranza en la farmacia y una persona sin alternativa, cuando no se puede '
      'leer la farmacia, entonces «Reintentar» la vuelve a leer y la cita no se mueve',
      (tester) async {
        final ubicaciones = RepoEdicionFalso(_farmacia)..lanzaAlLeer = StateError('sin lectura');
        final a = await _montar(
          tester,
          tipo: TipoAgenda.cobranza,
          ubicacionAltId: 'ub-farmacia',
          alternativas: UbicacionAlternativaRepositorioFalso(),
          ubicaciones: ubicaciones,
        );
        expect(find.byKey(ClavesDondeCobrar.error), findsOneWidget);
        ubicaciones.lanzaAlLeer = null;
        await _tocar(tester, find.byKey(ClavesDondeCobrar.reintentar));
        expect(find.text('Farmacia Italia'), findsOneWidget);
        await _tocar(tester, _guardar);
        expect(a.repo.recibidos.single.cambiaLaAlternativa, isFalse);
        expect(a.repo.detalle!.agenda.ubicacionAltId, 'ub-farmacia');
      },
    );

    testWidgets('dado una cobranza en una alternativa que se dio de baja, cuando se abre, entonces '
        'avisa y al guardar vuelve a la casa', (tester) async {
      final a = await _montar(
        tester,
        tipo: TipoAgenda.cobranza,
        ubicacionAltId: 'ub-farmacia',
        alternativas: UbicacionAlternativaRepositorioFalso(
          inicial: UbicacionAlternativaDeBaja('ub-farmacia', ubicacion: _farmacia),
        ),
      );
      expect(find.byKey(ClavesDondeCobrar.avisoDeBaja), findsOneWidget);
      await _tocar(tester, _guardar);
      final cambios = a.repo.recibidos.single;
      expect(cambios.cambiaLaAlternativa, isTrue);
      expect(cambios.ubicacionAltId, isNull);
      expect(a.repo.detalle!.agenda.ubicacionAltId, isNull);
    });
  });

  group('Casos límite', () {
    testWidgets(
      'dado que la lectura tarda, cuando se abre, entonces no deja guardar hasta que llega',
      (tester) async {
        final alternativas = UbicacionAlternativaRepositorioFalso()..sinLectura();
        final a = await _montar(
          tester,
          tipo: TipoAgenda.cobranza,
          ubicacionAltId: 'ub-farmacia',
          alternativas: alternativas,
        );
        expect(find.byKey(ClavesDondeCobrar.cargando), findsOneWidget);
        await tester.ensureVisible(_guardar);
        await tester.tap(_guardar, warnIfMissed: false);
        await asentarDetalle(tester);
        expect(a.repo.recibidos, isEmpty);
        alternativas.ponerEstado(UbicacionAlternativaVigente(_farmacia));
        await asentarDetalle(tester);
        await _tocar(tester, _guardar);
        expect(a.repo.recibidos, hasLength(1));
      },
    );

    testWidgets(
      'dado que la lectura falla, cuando se guarda igual, entonces la agenda conserva lo que '
      'tenía',
      (tester) async {
        final a = await _montar(
          tester,
          tipo: TipoAgenda.cobranza,
          ubicacionAltId: 'ub-farmacia',
          alternativas: _conFarmacia()..errorAlObservar = StateError('x'),
        );
        expect(find.byKey(ClavesDondeCobrar.error), findsOneWidget);
        await _tocar(tester, _guardar);
        expect(a.repo.recibidos.single.cambiaLaAlternativa, isFalse);
        expect(a.repo.detalle!.agenda.ubicacionAltId, 'ub-farmacia');
      },
    );

    testWidgets('dado un doble toque en «Guardar cambios», cuando se toca dos veces, entonces se '
        'guarda una sola vez', (tester) async {
      final repo = AgendaRepositorioDetalle(DetalleDeAgenda(agenda: agendaDelDetalle()))
        ..compuerta = Completer<void>();
      await _montar(tester, repo: repo);
      await _tocar(tester, find.text('Cobranza'));
      await tester.ensureVisible(_guardar);
      await tester.tap(_guardar);
      await tester.pump();
      await tester.tap(_guardar, warnIfMissed: false);
      await tester.pump();
      expect(repo.recibidos, hasLength(1));
      repo.compuerta!.complete();
      await asentarDetalle(tester);
    });

    testWidgets(
      'dado que el guardado falla a mitad, cuando se reintenta, entonces el botón vuelve a '
      'estar habilitado y se manda lo mismo',
      (tester) async {
        final repo = AgendaRepositorioDetalle(DetalleDeAgenda(agenda: agendaDelDetalle()))
          ..fallas.add(const FailureInesperado());
        await _montar(tester, repo: repo);
        await _tocar(tester, find.text('Cobranza'));
        await _tocar(tester, _guardar);
        expect(find.descendant(of: _guardar, matching: find.text('Reintentar')), findsOneWidget);
        await _tocar(tester, _guardar);
        expect(repo.recibidos, hasLength(2));
        expect(repo.recibidos.map((c) => c.ubicacionAltId).toSet(), {'ub-farmacia'});
        expect(repo.recibidos.map((c) => c.idNota).toSet(), hasLength(1));
      },
    );

    testWidgets(
      'dado el texto al doble de tamaño, cuando se pasa a cobranza, entonces la tarjeta no '
      'desborda',
      (tester) async {
        await _montar(tester, escala: 2);
        await _tocar(tester, find.text('Cobranza'));
        expect(_tarjeta, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dado que se sale sin guardar y se vuelve a entrar, cuando reentra, entonces vuelve '
      'lo guardado',
      (tester) async {
        await _montar(tester);
        await _tocar(tester, find.text('Cobranza'));
        expect(_tarjeta, findsOneWidget);
        await _tocar(tester, find.byKey(ClavesModificarAgenda.cerrar));
        await _modificar(tester);
        expect(_tarjeta, findsNothing);
        expect(find.byKey(ClavesAgendarVisita.campoDiaYHora), findsOneWidget);
      },
    );
  });
}
