// QA de «Finalizar jornada» (vista 21, 21J·01, 21J·02 y 21J·04; HU-JOR-003, #146): desborde con las fuentes
// reales en cada estado y tamaño, textos literales del canvas, lo que oye el lector de pantalla y casos límite
// que los tests del implementador no cubren (lo hecho no se pierde tras un error, reentrada, cifras grandes,
// reloj que avanza). Los hallazgos van con `skip` (QA #146) hasta que el implementador los arregle.
import 'dart:io';

import 'package:colportores_mobile/features/jornada/domain/entities/tendencia_de_la_jornada.dart';
import 'package:colportores_mobile/features/jornada/presentation/pages/finalizar_jornada_page.dart';
import 'package:colportores_mobile/features/jornada/presentation/pages/resumen_jornada_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_vista20_21_146_arnes.dart';
import '../helpers/qa_vista21_finalizar_146_arnes.dart';

/// Los tests que documentan un hallazgo corren con `QA_HALLAZGOS=true`; sin eso quedan en `skip`.
final _hallazgos = Platform.environment['QA_HALLAZGOS'] == 'true';

String _texto(String clave) => (find.byKey(Key(clave)).evaluate().single.widget as Text).data!;

bool _habilitado(WidgetTester tester, Finder boton) {
  final widget = tester.widget(boton);
  if (widget is ButtonStyleButton) return widget.onPressed != null;
  if (widget is IconButton) return widget.onPressed != null;
  throw StateError('no es un botón: $widget');
}

ScrollableState _scroll(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first);

void main() {
  group('7 · tamaños: sin desborde con las fuentes reales', () {
    for (final entrada in estadosFin146.entries) {
      for (final (nombreTam, tam) in [
        ('360x640', telefonoChico146),
        ('412x915', telefonoGrande146),
        ('320x568', const Size(320, 568)),
      ]) {
        for (final esc in [1.0, 2.0]) {
          testWidgets('${entrada.key} · $nombreTam · texto ×$esc', (tester) async {
            await cargarFuentes146(tester);
            await entrada.value(tester, tam, esc);
            expect(tester.takeException(), isNull);
            expect(esperadoFin146[entrada.key]!(), findsWidgets);
          });
        }
      }
    }

    testWidgets(
      'el botón que cierra queda siempre a la vista y alcanzable a 360×640 con texto ×2',
      (tester) async {
        await cargarFuentes146(tester);
        await estadosFin146['21J01_con_dos_acompanantes']!(tester, telefonoChico146, 2);
        final boton = tester.getRect(cerrar146());
        expect(boton.bottom, lessThanOrEqualTo(640));
        expect(boton.top, greaterThanOrEqualTo(0));
        expect(tester.getSize(cerrar146()).height, greaterThanOrEqualTo(48));
        // Se toca sin tener que scrollear.
        await tester.tap(cerrar146());
        await tester.pumpAndSettle();
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
      },
    );
  });

  group('1 · textos literales del canvas (21J·01, 21J·02, 21J·04)', () {
    testWidgets('21J·01: rótulo, título, Inicio, Fin, Duración, tendencia, tarjeta y botón', (
      tester,
    ) async {
      await estadosFin146['21J01_con_acompanante']!(tester, telefonoGrande146, 1);

      expect(find.text('FINALIZAR JORNADA'), findsOneWidget);
      expect(_texto('finalizar_titulo'), 'Finalizar jornada');
      for (final rotulo in ['Inicio', 'Fin', 'Duración']) {
        expect(
          find.descendant(
            of: find.byKey(const Key('finalizar_datos')),
            matching: find.text(rotulo),
          ),
          findsOneWidget,
        );
      }
      expect(_texto('finalizar_inicio'), '08:10');
      expect(_texto('finalizar_fin'), '14:35');
      expect(_texto('finalizar_duracion'), '6 h 25 min');
      expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsOneWidget);
      expect(_texto('jornada_tendencia_casas_valor'), '14');
      expect(_texto('jornada_tendencia_casas_variacion'), '▲ 3');
      expect(_texto('jornada_tendencia_ventas_valor'), '2');
      expect(_texto('jornada_tendencia_ventas_variacion'), '▼ 1');
      expect(find.text('TE ACOMPAÑA'), findsOneWidget);
      expect(find.text('Marta Pérez'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
      expect(
        find.descendant(of: cerrar146(), matching: find.text('Finalizar jornada')),
        findsOneWidget,
      );
    });

    testWidgets('21J·02: el interruptor con su subtítulo del canvas y la misma tendencia', (
      tester,
    ) async {
      await estadosFin146['21J02_sin_acompanante']!(tester, telefonoGrande146, 1);

      expect(find.text('¿Te acompañó alguien?'), findsOneWidget);
      // Decisión del 26/11 (P3): sin «o administrador», porque la lista es solo de coordinadores.
      expect(find.text('Coordinador de tu campaña'), findsOneWidget);
      expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsOneWidget);
      expect(find.byKey(const Key('finalizar_primera')), findsNothing);
    });

    testWidgets(
      '21J·04: Duración, casas y ventas, y la frase literal; sin Inicio, Fin ni tendencia',
      (tester) async {
        await estadosFin146['21J04_primera_jornada']!(tester, telefonoGrande146, 1);

        expect(_texto('finalizar_duracion'), '6 h 25 min');
        expect(_texto('finalizar_casas'), '14');
        expect(_texto('finalizar_ventas'), '2');
        expect(
          _texto('finalizar_primera'),
          'Es tu primera jornada: desde mañana te mostramos cómo vas contra la anterior.',
        );
        expect(find.byKey(const Key('finalizar_inicio')), findsNothing);
        expect(find.byKey(const Key('finalizar_fin')), findsNothing);
        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        expect(find.text('CONTRA TU JORNADA ANTERIOR'), findsNothing);
      },
    );
  });

  group('6 · accesibilidad: lo que oye el lector de pantalla', () {
    testWidgets(
      'cada fila se lee entera («Duración: 6 h 25 min»), la tendencia dice si sube o baja y el título es encabezado',
      (tester) async {
        final semantica = tester.ensureSemantics();
        await estadosFin146['21J02_sin_acompanante']!(tester, telefonoGrande146, 1);

        expect(find.bySemanticsLabel('Inicio: 08:10'), findsOneWidget);
        expect(find.bySemanticsLabel('Fin: 14:35'), findsOneWidget);
        expect(find.bySemanticsLabel('Duración: 6 h 25 min'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Casas visitadas: 14, 3 más que en tu jornada anterior'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Ventas: 2, 1 menos que en tu jornada anterior'),
          findsOneWidget,
        );
        final titulo = tester.getSemantics(find.byKey(const Key('finalizar_titulo')));
        expect(titulo.getSemanticsData().flagsCollection.isHeader, isTrue);
        semantica.dispose();
      },
    );

    testWidgets('la flecha ‹ tiene nombre («Volver») y mide al menos 48 dp', (tester) async {
      final semantica = tester.ensureSemantics();
      await estadosFin146['21J02_sin_acompanante']!(tester, telefonoChico146, 2);

      expect(find.byTooltip('Volver'), findsOneWidget);
      final datos = tester.getSemantics(atras146()).getSemanticsData();
      expect('${datos.label} ${datos.tooltip}', contains('Volver'));
      final tam = tester.getSize(atras146());
      expect(tam.width, greaterThanOrEqualTo(48));
      expect(tam.height, greaterThanOrEqualTo(48));
      semantica.dispose();
    });

    testWidgets('el aviso de error del cierre se anuncia solo (región viva) y dice qué hacer', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await estadosFin146['21J_error_al_cerrar']!(tester, telefonoGrande146, 1);

      final nodo = tester.getSemantics(find.byKey(const Key('jornada_error_fin')));
      expect(nodo.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      expect(
        find.textContaining('Probá de nuevo; si sigue pasando, avisale a tu coordinador.'),
        findsOneWidget,
      );
      semantica.dispose();
    });

    testWidgets('mientras cierra, el botón se lee «Finalizando…» y no se puede tocar', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await estadosFin146['21J_finalizando']!(tester, telefonoGrande146, 1);

      expect(find.bySemanticsLabel('Finalizando…'), findsWidgets);
      expect(_habilitado(tester, cerrar146()), isFalse);
      expect(_habilitado(tester, atras146()), isFalse);
      semantica.dispose();
    });
  });

  group('5b · casos límite del flujo', () {
    testWidgets(
      'tras un error de cierre lo hecho no se pierde: el acompañante marcado sigue ahí y el reintento cierra y lo muestra',
      (tester) async {
        final repo = repoCon146();
        final local = await montarHoyFin146(tester, repo);
        await abrirFin146(tester);
        await marcarYListoDesdeInterruptor(tester);
        expect(repo.guardadosDe('jor-1'), ['u-marta']);

        local.fallas = 1;
        await tocarCerrar146(tester);
        expect(find.byKey(const Key('jornada_error_fin')), findsOneWidget);
        expect(find.byKey(const Key('acompaniante_tarjeta_u-marta')), findsOneWidget);
        expect(_habilitado(tester, cerrar146()), isTrue);

        await tocarCerrar146(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(_texto('jornada_resumen_acompanio_quienes'), 'Marta Pérez');
        expect(local.intentos, 2);
      },
    );

    testWidgets(
      'reentrada: tras un error, volver con ‹ y abrir otra vez muestra la pantalla limpia (sin el aviso viejo) y deja cerrar',
      (tester) async {
        final local = await montarHoyFin146(tester, repoCon146());
        await abrirFin146(tester);
        local.fallas = 1;
        await tocarCerrar146(tester);
        expect(find.byKey(const Key('jornada_error_fin')), findsOneWidget);

        await tester.ensureVisible(atras146());
        await tester.tap(atras146());
        await tester.pumpAndSettle();
        expect(find.byType(FinalizarJornadaPage), findsNothing);
        expect(find.byKey(const Key('jornada_error_fin')), findsNothing);
        expect(find.text('Jornada activa'), findsOneWidget);

        await abrirFin146(tester);
        expect(find.byKey(const Key('jornada_error_fin')), findsNothing);
        expect(_habilitado(tester, cerrar146()), isTrue);
        await tocarCerrar146(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);
      },
    );

    testWidgets('doble toque en ‹: vuelve a Hoy una sola vez, sin sacar también a Hoy', (
      tester,
    ) async {
      await montarHoyFin146(tester, repoCon146());
      await abrirFin146(tester);

      await tester.tap(atras146());
      await tester.tap(atras146(), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(FinalizarJornadaPage), findsNothing);
      expect(enHoy146(), findsOneWidget);
    });

    testWidgets(
      'cifras límite: cero casas, cero ventas y «= igual» se leen y no desbordan a 360×640 ×2',
      (tester) async {
        await cargarFuentes146(tester);
        final repo = repoCon146(
          tendencia: const TendenciaDeLaJornada(
            casasVisitadas: 0,
            ventas: 0,
            casasVisitadasAntes: 0,
            ventasAntes: 0,
          ),
        );
        await montarHoyFin146(tester, repo, tamano: telefonoChico146, escala: 2);
        await abrirFin146(tester);

        expect(tester.takeException(), isNull);
        expect(_texto('jornada_tendencia_casas_valor'), '0');
        expect(_texto('jornada_tendencia_casas_variacion'), '= igual');
        expect(_texto('jornada_tendencia_ventas_variacion'), '= igual');
        await tocarCerrar146(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
      },
    );

    testWidgets(
      'cifras grandes: 12 345 casas y ▲ 9 999 no desbordan a 360×640 ×2 ni a 320×568 ×2',
      (tester) async {
        await cargarFuentes146(tester);
        for (final tam in [telefonoChico146, const Size(320, 568)]) {
          final repo = repoCon146(
            tendencia: const TendenciaDeLaJornada(
              casasVisitadas: 12345,
              ventas: 4321,
              casasVisitadasAntes: 2346,
              ventasAntes: 1,
            ),
          );
          await montarHoyFin146(tester, repo, tamano: tam, escala: 2);
          await abrirFin146(tester);
          expect(tester.takeException(), isNull, reason: '$tam');
          expect(_texto('jornada_tendencia_casas_valor'), '12345');
          expect(_texto('jornada_tendencia_casas_variacion'), '▲ 9999');
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('el reloj avanza con la pantalla abierta: «Fin» y «Duración» siguen al minuto', (
      tester,
    ) async {
      var ahora = ahora146;
      await montarHoyFin146(tester, repoCon146(), reloj: () => ahora);
      await abrirFin146(tester);
      expect(_texto('finalizar_fin'), '14:35');
      expect(_texto('finalizar_duracion'), '6 h 25 min');

      ahora = ahora.add(const Duration(minutes: 3));
      await tester.pump(const Duration(minutes: 3));
      await tester.pump();

      expect(_texto('finalizar_fin'), '14:38');
      expect(_texto('finalizar_duracion'), '6 h 28 min');
    });

    testWidgets(
      'la hoja de acompañantes abierta desde la pantalla se cierra tocando afuera sin guardar y sin cerrar la jornada',
      (tester) async {
        final repo = repoCon146();
        final local = await montarHoyFin146(tester, repo);
        await abrirFin146(tester);
        await abrirHoja146(tester);
        expect(fila146('u-marta'), findsOneWidget);

        await tester.tapAt(const Offset(20, 40));
        await tester.pumpAndSettle();

        expect(fila146('u-marta'), findsNothing);
        expect(repo.pedidos, isEmpty);
        expect(local.intentos, 0);
        expect(find.byType(FinalizarJornadaPage), findsOneWidget);
      },
    );

    testWidgets(
      'sin campaña conocida no se afirma «primera jornada» y la jornada igual se cierra',
      (tester) async {
        final local = await montarHoyFin146(
          tester,
          repoCon146(tendencia: null),
          conCampania: false,
        );
        await abrirFin146(tester);

        expect(find.byKey(const Key('finalizar_primera')), findsNothing);
        expect(find.byKey(const Key('jornada_tendencia')), findsNothing);
        await tocarCerrar146(tester);
        expect(find.byType(ResumenJornadaPage), findsOneWidget);
        expect(local.real.jornadas.single.estaAbierta, isFalse);
      },
    );
  });

  group('7 · tamaños: lo que se ve al fallar el cierre', () {
    testWidgets(
      'dado el usuario al pie de la pantalla (360×640 ×2), cuando falla el cierre, entonces el aviso se ve entero',
      // skip: QA #146 — con la pantalla scrolleada al pie el aviso de error del cierre queda arriba y se corta
      // la primera mitad del texto («No pudimos guardar el fin de tu jornada, que…»).
      skip: !_hallazgos,
      (tester) async {
        await cargarFuentes146(tester);
        final local = await montarHoyFin146(
          tester,
          repoCon146(),
          tamano: telefonoChico146,
          escala: 2,
        );
        await abrirFin146(tester);
        final posicion = _scroll(tester).position;
        posicion.jumpTo(posicion.maxScrollExtent);
        await tester.pump();

        local.fallas = 1;
        await tester.tap(cerrar146());
        await tester.pumpAndSettle();

        final aviso = tester.getRect(find.byKey(const Key('jornada_error_fin')));
        final boton = tester.getRect(cerrar146());
        expect(aviso.top, greaterThanOrEqualTo(0), reason: 'el aviso arranca fuera de la pantalla');
        expect(aviso.bottom, lessThanOrEqualTo(boton.top));
      },
    );
  });

  group('9 · revisión visual: coherencia con el canvas y las pantallas vecinas', () {
    testWidgets(
      'el botón «Finalizar jornada» ocupa el ancho de la pantalla (menos el margen de 20 dp), como en el canvas, '
      'en «Hoy» y en el cierre',
      // skip: QA #146 — el botón de la pantalla queda al ancho de su texto (el `Center` le afloja el ancho);
      // en 21J·01/02/04, en «Hoy» y en «Jornada cerrada» es de ancho completo.
      skip: !_hallazgos,
      (tester) async {
        await estadosFin146['21J02_sin_acompanante']!(tester, telefonoGrande146, 1);

        expect(tester.getSize(cerrar146()).width, closeTo(412 - 40, 1));
      },
    );
  });
}

/// Marca a Marta desde el interruptor de la pantalla y confirma con «Listo».
Future<void> marcarYListoDesdeInterruptor(WidgetTester tester) async {
  await abrirHoja146(tester);
  await marcarYListo146(tester, ['u-marta']);
}
