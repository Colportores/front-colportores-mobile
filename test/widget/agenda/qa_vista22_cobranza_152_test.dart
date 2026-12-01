// QA de #152 (HU-VIS-006, vista 22 grupos B, C y D): lo que los tests del implementador no miran. Con el
// lector de pantalla, «$ Cobrar» de la hoja de la alternativa (22D·01); los textos largos; los textos
// literales de la HU y del canvas; y los casos límite de volver y reentrar.
// Un test con `skip` documenta un hallazgo: el implementador lo saca al arreglarlo.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/modificar_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agendar_visita.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_donde_cobrar.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_ubicacion_alternativa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/visitas_agendadas_de_la_casa.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show AgendaRepositorioQueAgenda, montarAgendar;
import '../../helpers/qa_vista22_cobranza_152_arnes.dart';
import '../../helpers/ubicacion_alternativa_falsos.dart';

/// `--dart-define=QA_HALLAZGOS=true` corre los tests que documentan un hallazgo (hoy fallan).
const _hallazgos = bool.fromEnvironment('QA_HALLAZGOS');

void main() {
  group('22D·01 · «\$ Cobrar» con el lector de pantalla', () {
    testWidgets(
      'dada la hoja de la farmacia con la cobranza de María, cuando el lector recorre la fila, '
      'entonces «\$ Cobrar» es un botón alcanzable con su nombre',
      (tester) async {
        final semantica = tester.ensureSemantics();
        await montarHoja152(tester, [cobranzaDeMaria152()], tamano: const Size(412, 915));
        // La fila entera es un nodo con `excludeSemantics`: sin un nodo propio para el botón, un lector de
        // pantalla abre el detalle de la cita pero no puede cobrar (la acción que dibuja el canvas).
        final cobrar = find.byKey(ClavesVisitasAgendadas.cobrarDeOtraCasa('cob'));
        expect(cobrar, findsOneWidget);
        final nodos = find.semantics.byAction(SemanticsAction.tap).evaluate().where((n) {
          final d = n.getSemanticsData();
          return d.label.contains('Cobrar');
        });
        expect(nodos, isNotEmpty);
        semantica.dispose();
      },
      // skip: QA #152: «\$ Cobrar» (22D·01) queda fuera de la semántica (la fila tiene excludeSemantics): con lector no se puede cobrar.
      skip: !_hallazgos,
    );
  });

  group('22D·01 · La fila con «\$ Cobrar» con texto grande', () {
    testWidgets(
      'dada la cobranza de otra casa a 412×915 y texto 2,0, cuando se abre la hoja, entonces el '
      'texto de la fila se lee en renglones y no letra por letra',
      (tester) async {
        await montarHoja152(
          tester,
          [cobranzaDeMaria152()],
          tamano: const Size(412, 915),
          escala: 2,
        );
        // «Cobranza» (una palabra) no puede partirse en más de un renglón: la píldora «\$ Cobrar» le deja
        // una columna de un par de letras de ancho y la fila crece cientos de dp.
        final fila = find.byKey(ClavesVisitasAgendadas.fila('cob'));
        expect(tester.getSize(find.text('Cobranza')).height, lessThan(60));
        expect(tester.getSize(fila).height, lessThan(450));
      },
      // skip: QA #152: a texto 2,0 la fila de «\$ Cobrar» (22D·01) deja el texto en una columna de 2 letras y mide ~1000 dp.
      skip: !_hallazgos,
    );
  });

  group('Textos literales', () {
    testWidgets(
      'dado el rechazo «alternativa inactiva» del guardado, cuando se agenda, entonces el aviso '
      'dice el texto de la HU y el botón pasa a «Reintentar»',
      (tester) async {
        final repo = AgendaRepositorioQueAgenda()
          ..fallas.add(
            const FailureValidacion(
              campos: {
                'ubicacionAlternativa':
                    'La ubicación alternativa ya no está activa. Elegí otra o actualizá.',
              },
            ),
          );
        await montarAgendar(
          tester,
          alternativas: conFarmacia152(),
          repo: repo,
          tipo: TipoAgenda.cobranza,
        );
        await tocar152(tester, find.byKey(ClavesAgendarVisita.botonAgendar));
        expect(
          find.text('La ubicación alternativa ya no está activa. Elegí otra o actualizá.'),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ClavesAgendarVisita.botonAgendar),
            matching: find.text('Reintentar'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'dado el canvas 22B·04, cuando la alternativa está de baja, entonces el aviso es el del '
      'canvas con el nombre y la tarjeta propone la casa sin «Cambiar»',
      (tester) async {
        await montarAgendar(
          tester,
          alternativas: UbicacionAlternativaRepositorioFalso(
            inicial: UbicacionAlternativaDeBaja('ub-farmacia', ubicacion: farmaciaDeBaja152),
          ),
          tipo: TipoAgenda.cobranza,
        );
        expect(
          find.text(
            'Farmacia Italia está dada de baja. Proponemos su casa; actualizá la alternativa en '
            'su ficha.',
          ),
          findsOneWidget,
        );
        expect(find.text('Su casa'), findsOneWidget);
        expect(find.byKey(ClavesDondeCobrar.cambiar), findsNothing);
      },
    );
  });

  group('Datos límite', () {
    final larga = ubicacionParaAlternativa(
      'ub-larga',
      nombre: 'Farmacia y Perfumería Italia de la Costa Sociedad Anónima Sucursal Centro',
      calle: 'Avenida Doctor Luis Alberto de Herrera y Cuareim',
      numero: '2810 bis apto 4',
    );
    for (final tamano in tamanos152) {
      for (final escala in escalas152) {
        testWidgets(
          'dado un nombre y una calle largos, cuando se abre la tarjeta y la hoja, entonces no '
          'desborda · ${tamano.width.toInt()}×${tamano.height.toInt()} · texto $escala',
          (tester) async {
            await agendarCobranza152(
              tester,
              tamano,
              escala,
              alternativas: UbicacionAlternativaRepositorioFalso(
                inicial: UbicacionAlternativaVigente(larga),
              ),
            );
            expect(tester.takeException(), isNull);
            await tocar152(tester, find.byKey(ClavesDondeCobrar.cambiar));
            expect(find.byKey(ClavesDondeCobrar.hoja), findsOneWidget);
            await tester.pump(const Duration(milliseconds: 600));
            expect(tester.takeException(), isNull);
            // «Listo» se alcanza aunque el texto sea grande.
            await tester.ensureVisible(find.byKey(ClavesDondeCobrar.hojaListo));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Volver y reentrar', () {
    testWidgets(
      'dado «Agendar cobranza» con la casa elegida, cuando falla el guardado y se reintenta, '
      'entonces lo elegido no se pierde y se guarda en la casa',
      (tester) async {
        final a = await agendarCobranza152(tester, const Size(390, 844), 1);
        a.repo.fallas.add(const FailureInesperado());
        await tocar152(tester, find.byKey(ClavesDondeCobrar.cambiar));
        await tocar152(tester, find.byKey(ClavesDondeCobrar.opcionCasa));
        await tocar152(tester, find.byKey(ClavesDondeCobrar.hojaListo));
        await tocar152(tester, find.byKey(ClavesAgendarVisita.botonAgendar));
        expect(
          find.descendant(
            of: find.byKey(ClavesAgendarVisita.botonAgendar),
            matching: find.text('Reintentar'),
          ),
          findsOneWidget,
        );
        expect(find.text('Su casa'), findsWidgets);
        await tocar152(tester, find.byKey(ClavesAgendarVisita.botonAgendar));
        expect(a.repo.recibidas, hasLength(2));
        expect(a.repo.recibidas.last.agenda.ubicacionAltId, isNull);
        expect(a.repo.cuantasQuedaron, 1);
      },
    );

    testWidgets(
      'dado «+ Cobrar en otro lugar» y el selector abierto, cuando se vuelve atrás con «Cancelar» '
      'bloqueado por el vínculo en curso, entonces «Agendar» no se pisa con un segundo vínculo',
      (tester) async {
        final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [farmacia152])
          ..compuertaEstablecer = Completer<void>();
        await abrirDesdeLaCasa152(tester, const Size(390, 844), 1, alternativas: alternativas);
        await tocar152(tester, find.byKey(ClavesModificarAgenda.cobrarEnOtroLugar));
        await tocar152(tester, find.text('Farmacia Italia'));
        // El vínculo sigue en curso: el atajo no admite otro toque y no se pierde nada.
        final atajo = tester.widget<TextButton>(
          find.byKey(ClavesModificarAgenda.cobrarEnOtroLugar),
        );
        expect(atajo.onPressed, isNull);
        alternativas.compuertaEstablecer!.complete();
        await asentarDetalle(tester);
        expect(alternativas.establecidas, ['ub-farmacia']);
      },
    );
  });
}
