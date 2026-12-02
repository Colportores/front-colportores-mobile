// El arranque de la app (#780, «ninguna pantalla en negro»): lo primero que se dibuja no espera nada,
// un paso indispensable que falla muestra el motivo con «Reintentar», y un arranque lento lo dice.
import 'dart:async';

import 'package:colportores_mobile/core/arranque/arranque_de_la_app.dart';
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _raiz = Directionality(
  textDirection: TextDirection.ltr,
  child: Text('la raíz de la app', key: Key('raiz')),
);

/// Una preparación que el test resuelve a mano, intento por intento.
class _Preparacion {
  final intentos = <Completer<Widget>>[];

  Future<Widget> call() {
    final intento = Completer<Widget>();
    intentos.add(intento);
    return intento.future;
  }
}

Future<void> _tamano(WidgetTester tester, Size tamano, {double escala = 1}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('el primer cuadro ya tiene contenido: la marca y «Preparando la app…»', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));

    // Sin ningún `pump` más: la preparación ni empezó a contestar.
    expect(find.byKey(const Key('arranque_marca')), findsOneWidget);
    expect(find.text(TextosArranque.preparando), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const Key('raiz')), findsNothing);
    expect(preparacion.intentos, hasLength(1));

    preparacion.intentos.single.complete(_raiz);
    await tester.pump();
    expect(find.byKey(const Key('raiz')), findsOneWidget);
    expect(find.text(TextosArranque.preparando), findsNothing);
  });

  testWidgets(
    'la marca es el símbolo de Colportores, con su aire, mientras prepara y si falla (#795)',
    (tester) async {
      final preparacion = _Preparacion();
      await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
      final simbolo = find.byType(SimboloColportores);
      expect(simbolo, findsOneWidget);
      expect(tester.getSize(simbolo), const Size(ladoDeLaMarca, ladoDeLaMarca));
      // El aire del símbolo: un cuarto de su ancho hasta el resto del contenido.
      final aire = ReglasDeMarca.zonaDeRespetoDelSimbolo(ladoDeLaMarca);
      expect(
        tester.getTopLeft(find.byType(CircularProgressIndicator)).dy -
            tester.getBottomLeft(simbolo).dy,
        greaterThanOrEqualTo(aire),
      );
      // El mismo lugar que el de la pantalla nativa: el centro exacto de la pantalla.
      expect(tester.getCenter(simbolo), tester.getCenter(find.byType(Scaffold)));

      preparacion.intentos.single.completeError(const FallaDeArranque(PasoDeArranque.sesion));
      await tester.pump();
      expect(find.byType(SimboloColportores), findsOneWidget);
      expect(find.byKey(const Key('arranque_marca')), findsOneWidget);
    },
  );

  testWidgets(
    'el símbolo queda en el centro exacto y de 128, igual que el de la pantalla nativa, en cualquier '
    'pantalla y aunque aparezca el aviso de demora (#795)',
    (tester) async {
      for (final (tam, escala) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 2.0),
        (const Size(360, 640), 1.3),
      ]) {
        await _tamano(tester, tam, escala: escala);
        final preparacion = _Preparacion();
        await tester.pumpWidget(
          ArranqueDeLaApp(
            key: ValueKey('$tam$escala'),
            preparar: preparacion.call,
            avisoDeDemora: const Duration(seconds: 1),
          ),
        );
        final simbolo = find.byKey(const Key('arranque_marca'));
        final centro = Offset(tam.width / 2, tam.height / 2);
        expect(tester.getSize(simbolo), const Size(ladoDeLaMarca, ladoDeLaMarca));
        expect(tester.getCenter(simbolo), centro, reason: '$tam al $escala: antes del aviso');

        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(const Key('arranque_demora')), findsOneWidget);
        expect(tester.getCenter(simbolo), centro, reason: '$tam al $escala: con el aviso');
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('si la preparación falla, dice qué pasó y qué hacer, con «Reintentar»', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos.single.completeError(const FallaDeArranque(PasoDeArranque.sesion));
    await tester.pump();

    expect(find.text(TextosArranque.titulo), findsOneWidget);
    expect(find.text(PasoDeArranque.sesion.motivo), findsOneWidget);
    expect(find.text(TextosArranque.queHacer), findsOneWidget);
    expect(find.widgetWithText(FilledButton, TextosArranque.reintentar), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('cada paso indispensable tiene su motivo', (tester) async {
    for (final paso in PasoDeArranque.values) {
      final preparacion = _Preparacion();
      await tester.pumpWidget(ArranqueDeLaApp(key: ValueKey(paso), preparar: preparacion.call));
      preparacion.intentos.single.completeError(FallaDeArranque(paso));
      await tester.pump();
      expect(find.text(paso.motivo), findsOneWidget, reason: paso.name);
      expect(paso.motivo.trim(), isNotEmpty);
    }
  });

  testWidgets('un error cualquiera no afirma una causa: «Algo falló al preparar la app.»', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos.single.completeError(StateError('calle Rivera 1234'));
    await tester.pump();

    expect(find.text(PasoDeArranque.otro.motivo), findsOneWidget);
    // El mensaje de la excepción no llega a la pantalla.
    expect(find.textContaining('Rivera'), findsNothing);
  });

  testWidgets('«Reintentar» vuelve a preparar y, si sale bien, abre la app', (tester) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos[0].completeError(const FallaDeArranque(PasoDeArranque.almacenamiento));
    await tester.pump();

    await tester.tap(find.byKey(const Key('arranque_reintentar')));
    await tester.pump();
    // Mientras reintenta vuelve la pantalla de preparación: no queda el error viejo ni el botón.
    expect(find.text(TextosArranque.preparando), findsOneWidget);
    expect(find.byKey(const Key('arranque_reintentar')), findsNothing);
    expect(preparacion.intentos, hasLength(2));

    preparacion.intentos[1].complete(_raiz);
    await tester.pump();
    expect(find.byKey(const Key('raiz')), findsOneWidget);
  });

  testWidgets('si el reintento también falla, el botón vuelve y nada queda «preparando»', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos[0].completeError(const FallaDeArranque(PasoDeArranque.sesion));
    await tester.pump();
    await tester.tap(find.byKey(const Key('arranque_reintentar')));
    await tester.pump();
    preparacion.intentos[1].completeError(const FallaDeArranque(PasoDeArranque.almacenamiento));
    await tester.pump();

    // El motivo es el del último intento, y se puede volver a intentar.
    expect(find.text(PasoDeArranque.almacenamiento.motivo), findsOneWidget);
    expect(find.text(PasoDeArranque.sesion.motivo), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byKey(const Key('arranque_reintentar')));
    await tester.pump();
    expect(preparacion.intentos, hasLength(3));
    preparacion.intentos[2].complete(_raiz);
    await tester.pump();
    expect(find.byKey(const Key('raiz')), findsOneWidget);
  });

  testWidgets('dos toques seguidos en «Reintentar» son un solo intento', (tester) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos[0].completeError(const FallaDeArranque(PasoDeArranque.sesion));
    await tester.pump();

    final boton = tester.widget<FilledButton>(find.byKey(const Key('arranque_reintentar')));
    boton.onPressed!();
    boton.onPressed!();
    await tester.pump();

    expect(preparacion.intentos, hasLength(2));
  });

  testWidgets('una preparación que lanza en el acto (sin Future) también muestra el error', (
    tester,
  ) async {
    await tester.pumpWidget(
      ArranqueDeLaApp(preparar: () => throw const FallaDeArranque(PasoDeArranque.sesion)),
    );
    await tester.pump();
    expect(find.text(TextosArranque.titulo), findsOneWidget);
  });

  testWidgets('si tarda más de lo normal lo dice y dice qué hacer; al terminar abre igual', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(
      ArranqueDeLaApp(preparar: preparacion.call, avisoDeDemora: const Duration(seconds: 10)),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(find.byKey(const Key('arranque_demora')), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(TextosArranque.demora), findsOneWidget);
    expect(find.text(TextosArranque.preparando), findsOneWidget);

    preparacion.intentos.single.complete(_raiz);
    await tester.pump();
    expect(find.byKey(const Key('raiz')), findsOneWidget);
  });

  testWidgets('el aviso de demora no sobrevive al error ni reaparece hasta que vuelva a tardar', (
    tester,
  ) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(
      ArranqueDeLaApp(preparar: preparacion.call, avisoDeDemora: const Duration(seconds: 10)),
    );
    await tester.pump(const Duration(seconds: 11));
    expect(find.byKey(const Key('arranque_demora')), findsOneWidget);
    preparacion.intentos[0].completeError(const FallaDeArranque(PasoDeArranque.sesion));
    await tester.pump();
    expect(find.byKey(const Key('arranque_demora')), findsNothing);

    await tester.tap(find.byKey(const Key('arranque_reintentar')));
    await tester.pump();
    expect(find.byKey(const Key('arranque_demora')), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    expect(find.byKey(const Key('arranque_demora')), findsOneWidget);

    preparacion.intentos[1].complete(_raiz);
    await tester.pump();
    // Ya abrió: el reloj de la demora no deja nada pendiente.
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(const Key('raiz')), findsOneWidget);
  });

  testWidgets('si se desmonta mientras prepara, la respuesta tardía no rompe nada', (tester) async {
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    await tester.pumpWidget(const SizedBox.shrink());
    preparacion.intentos.single.complete(_raiz);
    await tester.pump(const Duration(seconds: 30));
    expect(tester.takeException(), isNull);
  });

  group('tamaños, texto al 200 % y accesibilidad', () {
    for (final tamano in const [Size(320, 568), Size(360, 640), Size(412, 915), Size(430, 932)]) {
      for (final escala in const [1.0, 2.0]) {
        testWidgets('${tamano.width.toInt()}×${tamano.height.toInt()} con texto ×$escala', (
          tester,
        ) async {
          await _tamano(tester, tamano, escala: escala);
          final semantica = tester.ensureSemantics();
          final preparacion = _Preparacion();
          await tester.pumpWidget(
            ArranqueDeLaApp(preparar: preparacion.call, avisoDeDemora: const Duration(seconds: 1)),
          );
          // Preparando, con el aviso de demora (el estado más alto de esa pantalla).
          await tester.pump(const Duration(seconds: 2));
          expect(find.byKey(const Key('arranque_demora')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Falla, con el motivo más largo.
          preparacion.intentos.single.completeError(
            const FallaDeArranque(PasoDeArranque.almacenamiento),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byKey(const Key('arranque_reintentar')));
          await tester.pump();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          // Todo el aviso entra en la pantalla o se llega desplazando: nada queda cortado.
          expect(find.text(TextosArranque.queHacer), findsOneWidget);
          semantica.dispose();
        });
      }
    }
  });

  testWidgets('el error se anuncia entero al lector de pantalla (una sola región viva)', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    final preparacion = _Preparacion();
    await tester.pumpWidget(ArranqueDeLaApp(preparar: preparacion.call));
    preparacion.intentos.single.completeError(const FallaDeArranque(PasoDeArranque.sesion));
    await tester.pump();

    expect(
      tester.getSemantics(find.byKey(const Key('arranque_falla_aviso'))),
      isSemantics(
        isLiveRegion: true,
        label:
            '${TextosArranque.titulo}\n${PasoDeArranque.sesion.motivo}\n${TextosArranque.queHacer}',
      ),
    );
    semantica.dispose();
  });
}
