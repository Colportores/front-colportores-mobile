// Vista 22, grupos C y D (HU-VIS-006, #152): la hoja de una ubicación muestra la cobranza de alguien que
// vive en otra casa y paga ahí, su alternativa («De otra casa», dónde vive, «$ Cobrar»; 22D·01), y la
// tarjeta de la cobranza recién agendada dice dónde se va a cobrar («En Farmacia Italia · …»; 22C·01).
// Casos límite: doble toque en «$ Cobrar», falla a mitad del cobro, dos filas, persona de baja, sin
// destino de cobro, volver y reentrar, y texto 2.0.
import 'dart:async';

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/item_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/consulta_agenda_providers.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/ubicacion.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/cobranza_recien_agendada_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/hoja_casa_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_casa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/visitas_agendadas_de_la_casa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agenda_items_falsos.dart';
import '../../helpers/deptos_falsos.dart';
import '../../helpers/hoja_casa_falsos.dart';
import '../../helpers/lista_ubicaciones_falsos.dart' show ahoraLista;

/// Jueves 8/10/2026 (la hoja se monta el martes 6/10).
final _jueves = DateTime(2026, 10, 8, 12, 30);

const _farmacia = DireccionDeAgenda(
  ubicacionId: 'ub-farmacia',
  tipo: TipoUbicacion.negocio,
  calle: 'Av. Italia',
  numero: '2810',
  nombre: 'Farmacia Italia',
);

/// La cobranza de María, que vive en Mataojo 2044 · Depto 3B y paga en la farmacia.
ItemAgenda _deMaria({
  String id = 'cob',
  String? personaId = 'per-maria',
  DateTime? cuando,
  DireccionDeAgenda alternativa = _farmacia,
}) => itemAgenda(
  id,
  cuando ?? _jueves,
  tipo: TipoAgenda.cobranza,
  nombre: 'María',
  apellido: 'Fernández',
  calle: 'Mataojo',
  numero: '2044',
  tipoUbicacion: TipoUbicacion.edificio,
  numeroDepto: '3B',
  ubicacionId: 'ub-casa-maria',
  ubicacionAltId: alternativa.ubicacionId,
  alternativa: alternativa,
  personaId: personaId,
);

final class _ConCobranza extends CobranzaRecienAgendadaNotifier {
  _ConCobranza(this.inicial);

  final CobranzaRecienAgendada inicial;

  @override
  CobranzaRecienAgendada? build() => inicial;
}

final class _Montaje {
  final cobros = <ContextoDeCobro>[];
  final detalles = <String>[];
  final cambios = <String>[];
  var cierres = 0;
}

Future<_Montaje> _montarHoja(
  WidgetTester tester,
  ConsultaAgendaFalsa repo, {
  String ubicacionId = 'ub-farmacia',
  bool conCobro = true,
  FutureOr<Object?> Function(ContextoDeCobro)? cobrar,
  CobranzaRecienAgendada? recien,
  FutureOr<Object?> Function(String agendaId)? cambiar,
  double escala = 1,
}) async {
  final m = _Montaje();
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final overrides = <Override>[
    if (recien != null) cobranzaRecienAgendadaProvider.overrideWith(() => _ConCobranza(recien)),
    // Un negocio muestra sus deptos (C·09): las cobranzas de otras casas van arriba de la lista.
    ...overridesDeptos(),
    ...overridesHojaCasa(
      agendas: repo,
      cobrar: conCobro
          ? (c) async {
              m.cobros.add(c);
              await cobrar?.call(c);
            }
          : null,
    ),
    cambiarCobranzaDeLaCasaProvider.overrideWithValue(
      cambiar == null
          ? null
          : (id) async {
              m.cambios.add(id);
              return cambiar(id);
            },
    ),
    abrirDetalleDeAgendaProvider.overrideWithValue((id) async {
      m.detalles.add(id);
      return null;
    }),
  ];
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        theme: temaClaro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: HojaCasa(
              item: itemDeLaHoja(
                id: ubicacionId,
                calle: 'Av. Italia',
                numero: '2810',
                tipo: ubicacionId == 'ub-farmacia' ? TipoUbicacion.negocio : TipoUbicacion.casa,
              ),
              ahora: ahoraLista,
              alCerrar: () => m.cierres += 1,
              colportorId: 'col-1',
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return m;
}

Finder _fila(String id) => find.byKey(ClavesVisitasAgendadas.fila(id));
Finder _etiqueta(String id) => find.byKey(ClavesVisitasAgendadas.deOtraCasa(id));
Finder _cobrar(String id) => find.byKey(ClavesVisitasAgendadas.cobrarDeOtraCasa(id));

void main() {
  group('22D·01 · La hoja de la alternativa dice que es de otra casa', () {
    testWidgets(
      'dada la cobranza de María en la farmacia, cuando se abre su hoja, entonces la lista con '
      'la etiqueta, dónde vive y «\$ Cobrar»',
      (tester) async {
        await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]));

        expect(_fila('cob'), findsOneWidget);
        expect(find.text('JUE 08/10 · 12:30'), findsOneWidget);
        expect(find.text('Cobranza'), findsOneWidget);
        expect(find.text('María Fernández · Vive en Mataojo 2044 · Depto 3B'), findsOneWidget);
        expect(_etiqueta('cob'), findsOneWidget);
        expect(find.text('De otra casa'), findsOneWidget);
        expect(_cobrar('cob'), findsOneWidget);
      },
    );

    testWidgets(
      'dada la misma cobranza, cuando se abre la hoja de la casa de María, entonces no lleva '
      'la etiqueta (es de ahí)',
      (tester) async {
        await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]), ubicacionId: 'ub-casa-maria');

        expect(_fila('cob'), findsOneWidget);
        expect(_etiqueta('cob'), findsNothing);
        expect(_cobrar('cob'), findsNothing);
      },
    );

    testWidgets('dado «\$ Cobrar», cuando se toca, entonces abre el cobro de María en SU casa', (
      tester,
    ) async {
      final m = await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]));

      await tester.tap(_cobrar('cob'));
      await tester.pump();
      await tester.pump();

      expect(m.cobros, hasLength(1));
      expect(m.cobros.single.ubicacionId, 'ub-casa-maria');
      expect(m.cobros.single.espacioId, 'esp-cob');
      expect(m.cobros.single.personaId, 'per-maria');
    });

    testWidgets(
      'dado un doble toque en «\$ Cobrar», cuando el cobro sigue abierto, entonces se abre '
      'una sola vez',
      (tester) async {
        final espera = Completer<Object?>();
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          cobrar: (_) => espera.future,
        );

        await tester.tap(_cobrar('cob'));
        await tester.pump();
        await tester.tap(_cobrar('cob'), warnIfMissed: false);
        await tester.pump();
        expect(m.cobros, hasLength(1));

        espera.complete(false);
        await tester.pump();
        await tester.pump();
      },
    );

    testWidgets(
      'dado que el cobro falla a mitad, cuando se vuelve a tocar, entonces avisa y «\$ Cobrar» '
      'vuelve a poder tocarse',
      (tester) async {
        var intento = 0;
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          cobrar: (_) {
            intento += 1;
            if (intento == 1) throw StateError('sin datos');
            return false;
          },
        );

        await tester.tap(_cobrar('cob'));
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('No pudimos abrir'), findsOneWidget);

        await tester.tap(_cobrar('cob'));
        await tester.pump();
        await tester.pump();
        expect(m.cobros, hasLength(2));
      },
    );

    testWidgets(
      'dadas dos cobranzas de otras casas, cuando se abre la hoja, entonces cada fila abre el '
      'cobro de su persona',
      (tester) async {
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([
            _deMaria(id: 'uno'),
            _deMaria(
              id: 'dos',
              personaId: 'per-pedro',
              cuando: _jueves.add(const Duration(days: 1)),
            ),
          ]),
        );

        await tester.tap(_cobrar('dos'));
        await tester.pump();
        await tester.pump();
        await tester.tap(_cobrar('uno'));
        await tester.pump();
        await tester.pump();

        expect(m.cobros.map((c) => c.personaId), ['per-pedro', 'per-maria']);
      },
    );

    testWidgets(
      'dada una persona dada de baja, cuando se abre la hoja, entonces la etiqueta sigue pero '
      'no hay «\$ Cobrar»',
      (tester) async {
        await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria(personaId: null)]));

        expect(_etiqueta('cob'), findsOneWidget);
        expect(_cobrar('cob'), findsNothing);
      },
    );

    testWidgets('dada una hoja sin destino de cobro, cuando se abre, entonces no hay «\$ Cobrar»', (
      tester,
    ) async {
      await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]), conCobro: false);

      expect(_etiqueta('cob'), findsOneWidget);
      expect(_cobrar('cob'), findsNothing);
    });

    testWidgets(
      'dada la fila, cuando se la toca fuera de «\$ Cobrar», entonces abre el detalle de la '
      'cita',
      (tester) async {
        final m = await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]));

        await tester.tap(find.text('Cobranza'));
        await tester.pump();
        await tester.pump();

        expect(m.detalles, ['cob']);
      },
    );

    testWidgets('dado el texto al doble de tamaño, cuando se abre la hoja, entonces no desborda', (
      tester,
    ) async {
      await _montarHoja(tester, ConsultaAgendaFalsa([_deMaria()]), escala: 2);

      expect(_cobrar('cob'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dada una lista larga de cobranzas ajenas, cuando se abre la hoja, entonces todas '
        'llevan la etiqueta', (tester) async {
      await _montarHoja(
        tester,
        ConsultaAgendaFalsa([
          for (var i = 0; i < 12; i++)
            _deMaria(
              id: 'c$i',
              cuando: _jueves.add(Duration(hours: i)),
            ),
        ]),
      );

      expect(find.text('De otra casa'), findsNWidgets(12));
    });
  });

  group('22C·01 · La tarjeta de la cobranza dice dónde se va a cobrar', () {
    testWidgets(
      'dada una cobranza con alternativa, cuando la agendó recién, entonces dice «En Farmacia '
      'Italia · Av. Italia 2810»',
      (tester) async {
        await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
        );

        expect(find.byKey(ClavesVisitasAgendadas.tarjetaCobranza), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(ClavesVisitasAgendadas.tarjetaCobranza),
            matching: find.text('En Farmacia Italia · Av. Italia 2810'),
          ),
          findsOneWidget,
        );
        expect(find.text('Agendada al registrar la venta'), findsNothing);
        expect(find.byKey(ClavesVisitasAgendadas.cambiar), findsOneWidget);
      },
    );

    testWidgets(
      'dado «Cambiar», cuando «Agendar cobranza» guarda, entonces la hoja se cierra y el mapa queda libre '
      '(22C·03)',
      (tester) async {
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
          cambiar: (_) => true,
        );

        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar));
        await tester.pump();
        await tester.pump();

        expect(m.cambios, ['cob']);
        expect(m.detalles, isEmpty);
        expect(m.cierres, 1);
      },
    );

    testWidgets(
      'dado «Cambiar», cuando se cancela «Agendar cobranza», entonces la hoja sigue abierta y «Cambiar» '
      'vuelve a poder tocarse',
      (tester) async {
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
          cambiar: (_) => false,
        );

        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar));
        await tester.pump();
        await tester.pump();
        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar));
        await tester.pump();
        await tester.pump();

        expect(m.cambios, ['cob', 'cob']);
        expect(m.cierres, 0);
      },
    );

    testWidgets(
      'dado un doble toque en «Cambiar», cuando el formulario sigue abierto, entonces se abre una sola '
      'vez',
      (tester) async {
        final espera = Completer<Object?>();
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
          cambiar: (_) => espera.future,
        );

        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar));
        await tester.pump();
        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar), warnIfMissed: false);
        await tester.pump();
        expect(m.cambios, hasLength(1));

        espera.complete(false);
        await tester.pump();
        await tester.pump();
      },
    );

    testWidgets(
      'dado que la cita ya no está, cuando se toca «Cambiar», entonces avisa y la hoja sigue',
      (tester) async {
        final m = await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
          cambiar: (_) => throw StateError('ya no está'),
        );

        await tester.tap(find.byKey(ClavesVisitasAgendadas.cambiar));
        await tester.pump();
        await tester.pump();

        expect(m.cierres, 0);
        expect(find.byType(SnackBar), findsOneWidget);
      },
    );

    testWidgets(
      'dada una cobranza sin alternativa, cuando la agendó recién, entonces sigue diciendo '
      '«Agendada al registrar la venta»',
      (tester) async {
        final sinAlternativa = itemAgenda(
          'cob',
          _jueves,
          tipo: TipoAgenda.cobranza,
          nombre: 'María',
          ubicacionId: 'ub-casa-maria',
        );
        await _montarHoja(
          tester,
          ConsultaAgendaFalsa([sinAlternativa]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
        );

        expect(find.text('Agendada al registrar la venta'), findsOneWidget);
      },
    );

    testWidgets(
      'dada una alternativa sin nombre, cuando se la dice, entonces es solo la dirección',
      (tester) async {
        await _montarHoja(
          tester,
          ConsultaAgendaFalsa([
            _deMaria(
              alternativa: const DireccionDeAgenda(
                ubicacionId: 'ub-farmacia',
                tipo: TipoUbicacion.negocio,
                calle: 'Av. Italia',
                numero: '2810',
              ),
            ),
          ]),
          ubicacionId: 'ub-casa-maria',
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
        );

        expect(find.text('En Av. Italia 2810'), findsOneWidget);
      },
    );

    testWidgets(
      'dado el texto al doble de tamaño, cuando se dice dónde se cobra, entonces no desborda',
      (tester) async {
        await _montarHoja(
          tester,
          ConsultaAgendaFalsa([_deMaria()]),
          ubicacionId: 'ub-casa-maria',
          escala: 2,
          recien: (ubicacionId: 'ub-casa-maria', agendaId: 'cob', persona: 'María'),
        );

        expect(tester.takeException(), isNull);
      },
    );
  });
}
