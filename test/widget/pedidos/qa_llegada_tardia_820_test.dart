// QA de #820 («Falta llegar: N» y confirmar lo que llegó después, HU-STK-009, decisión de Cristian del 02/12,
// «Llegó tarde»): los escenarios literales de la HU de punta a punta desde el detalle del pedido, y los casos
// límite que no cubre `llegada_tardia_820_test.dart` (acciones superpuestas, volver mientras guarda, el pedido
// que cambia debajo, datos límite y recorridos de ida y vuelta). El flujo no se ofrece todavía en la app real
// (el provider vale `null` hasta #823): acá se prueba con el repositorio falso del arnés.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';
import '../../helpers/qa_llegada_tardia_820_estados.dart';
import '../../helpers/qa_vista37_387_arnes.dart' show verHallazgos37;

Finder _t(String texto) => find.text(texto, findRichText: true);

/// Todo el texto que se ve, para mirar qué le queda a la persona delante.
String _visible() => [
  for (final w in find.byType(Text).evaluate().map((e) => e.widget as Text))
    w.data ?? w.textSpan?.toPlainText() ?? '',
].join(' | ');

void main() {
  group('HU-STK-009 · escenarios literales de «Llegó tarde» (desde el detalle del pedido)', () {
    testWidgets(
      'Llegó lo que faltaba, sin conexión: «Falta llegar: 1» → confirma → suma 1 y ya no falta nada',
      (tester) async {
        final arnes = arnes820();
        await montarDetalle(tester, arnes, 'rec-1');
        // Dado: el pedido muestra «Falta llegar: 1».
        expect(_t('Falta llegar: 1'), findsWidgets);
        expect(find.byKey(const Key('pedido_falta_llegar')), findsOneWidget);

        // Cuando: una semana después llega y, sin señal, confirma que llegó.
        await abrirConteo820(tester);
        expect(find.textContaining('Sin conexión.'), findsNothing); // con wifi no avisa
        await confirmar820(tester);

        // Entonces: el stock suma 1 y el pedido ya no muestra lo que falta llegar.
        expect(_t('Sumamos 1 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
        expect(arnes.llegadaTardia!.confirmadas.single.unidades, 1);
        await volver820(tester);
        expect(find.byKey(const Key('pedido_falta_llegar')), findsNothing);
        expect(_t('Falta llegar: 1'), findsNothing);
        expect(find.byKey(confirmarDelDetalle820), findsNothing);
      },
    );

    testWidgets('lo mismo pero sin señal de verdad: avisa que se suma ya y sube cuando vuelva', (
      tester,
    ) async {
      final arnes = arnes820();
      await montarRecibir(tester, arnes, 'rec-1', conexion: TipoConexion.sinConexion);
      expect(
        find.text(
          'Sin conexión. Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await confirmar820(tester);
      expect(_t('Sumamos 1 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
      expect(arnes.llegadaTardia!.llamadas, 1);
    });

    testWidgets(
      'Llega una parte: «Falta llegar: 2» de Nuestros Hijos → llega 1 → suma 1 y sigue «Falta llegar: 1»',
      (tester) async {
        final arnes = arnes820(pedido: faltanDosHijos820());
        await montarDetalle(tester, arnes, 'rec-1');
        expect(_t('Falta llegar: 2'), findsWidgets);

        await abrirConteo820(tester);
        await menos820(tester, 'rec-1-l1');
        await confirmar820(tester);

        expect(arnes.llegadaTardia!.confirmadas.single.llegoPorLinea, {'rec-1-l1': 1});
        expect(_t('Sumamos 1 a tu stock. Todavía falta llegar: 1.'), findsOneWidget);
        await volver820(tester);
        expect(_t('Falta llegar: 1'), findsWidgets);
        expect(find.byKey(confirmarDelDetalle820), findsOneWidget);
      },
    );

    testWidgets(
      'La segunda recepción no vuelve atrás: al reabrir no se puede cambiar lo confirmado',
      (tester) async {
        final arnes = arnes820(pedido: faltanDosHijos820());
        await montarDetalle(tester, arnes, 'rec-1');
        await abrirConteo820(tester);
        await menos820(tester, 'rec-1-l1');
        await confirmar820(tester);
        await volver820(tester);

        // Reabre: solo cuenta lo que sigue faltando (1); lo ya confirmado no se ofrece ni se puede bajar.
        await abrirConteo820(tester);
        expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
        expect(_t('1 de 1'), findsOneWidget);
        expect(find.byKey(const Key('recibido_cantidad_rec-1-l2')), findsNothing);
        final mas = tester.widget<IconButton>(find.byKey(const Key('recibido_mas_rec-1-l1')));
        expect(mas.onPressed, isNull); // no pasa de lo que falta
      },
    );
  });

  group('casos límite', () {
    testWidgets('doble toque en «Confirmar» de la hoja: una sola confirmación', (tester) async {
      final arnes = arnes820();
      arnes.llegadaTardia!.espera = Completer<void>();
      await montarRecibir(tester, arnes, 'rec-1');
      await tocarBajando820(tester, find.text('Confirmar lo que llegó'), cuadros: 8);
      final boton = find.byKey(hojaConfirmar820);
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 200));
      arnes.llegadaTardia!.espera!.complete();
      await tester.pumpAndSettle();
      expect(arnes.llegadaTardia!.llamadas, 1);
    });

    testWidgets('falla, cambia el conteo y reintenta: manda el conteo nuevo, una sola vez más', (
      tester,
    ) async {
      final arnes = arnes820(pedido: faltanDosHijos820());
      arnes.llegadaTardia!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'rec-1');
      await confirmar820(tester);
      expect(find.textContaining('Tu stock no cambió'), findsOneWidget);
      // Nada quedó trabado: el botón vuelve a ser «Reintentar» y los «+/−» andan.
      expect(_t('Reintentar'), findsOneWidget);
      await menos820(tester, 'rec-1-l1');
      await tocarBajando820(tester, find.text('Reintentar'), cuadros: 8);
      await tocar(tester, find.byKey(hojaConfirmar820), cuadros: 8);
      await tester.pumpAndSettle();
      expect(arnes.llegadaTardia!.confirmadas.map((c) => c.llegoPorLinea), [
        {'rec-1-l1': 2},
        {'rec-1-l1': 1},
      ]);
      expect(_t('Sumamos 1 a tu stock. Todavía falta llegar: 1.'), findsOneWidget);
    });

    testWidgets('el aviso de error se anuncia al lector (liveRegion) o toma el foco', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      final arnes = arnes820();
      arnes.llegadaTardia!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'rec-1');
      await confirmar820(tester);
      final aviso = find.textContaining('Tu stock no cambió');
      expect(aviso, findsOneWidget);
      final semantica = tester.getSemantics(aviso).getSemanticsData();
      expect(semantica.flagsCollection.isLiveRegion, isTrue);
      manejador.dispose();
    });

    testWidgets('volver atrás mientras guarda no rompe nada cuando termina', (tester) async {
      final arnes = arnes820();
      arnes.llegadaTardia!.espera = Completer<void>();
      await montarRecibir(tester, arnes, 'rec-1');
      await tocarBajando820(tester, find.text('Confirmar lo que llegó'), cuadros: 8);
      await tocar(tester, find.byKey(hojaConfirmar820), cuadros: 4);
      await volver820(tester);
      arnes.llegadaTardia!.espera!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Se guardó una vez; reentrar muestra el pedido tal como quedó (sin nada por llegar: no hay qué contar).
      expect(arnes.llegadaTardia!.llamadas, 1);
    });

    testWidgets(
      'el pedido se cierra solo (ya llegó todo) mientras la hoja está abierta: no dice que sumó',
      (tester) async {
        final pedidos = PedidosFalsos([veintiseisLibros820()]);
        final arnes = ArnesDePedidos(pedidos: pedidos, llegadaTardia: LlegadaTardiaFalsa(pedidos));
        await montarRecibir(tester, arnes, 'rec-1');
        await tocarBajando820(tester, find.text('Confirmar lo que llegó'), cuadros: 8);
        pedidos.pedidos[0] = veintiseisLibros820(faltaHijos: 0);
        pedidos.cambiar();
        await tester.pump(const Duration(milliseconds: 50));
        await tocar(tester, find.byKey(hojaConfirmar820), cuadros: 8);
        await tester.pumpAndSettle();

        expect(arnes.llegadaTardia!.llamadas, 0);
        // Nunca le dice «Sumamos 26 a tu stock» (eso fue la primera recepción) ni la deja sin explicación.
        expect(_visible().contains('Sumamos 26'), isFalse, reason: _visible());
        expect(find.textContaining('Tu stock no cambió'), findsNothing, reason: _visible());
      },
      skip: !verHallazgos37,
    ); // skip: QA #820: pedido ya cerrado debajo de la hoja → «Sumamos 26 a tu stock.» (primera recepción)

    testWidgets('datos límite: 999 por llegar en 8 líneas con nombres largos y texto al 200 %', (
      tester,
    ) async {
      final arnes = arnes820(pedido: muchasLineas820(), nombres: nombresLargos820(8));
      await montarRecibir(tester, arnes, 'rec-1', tamano: telefonoChico820, escala: 2);
      expect(tester.takeException(), isNull);
      // La última línea se alcanza desplazando y el botón sigue a mano.
      await tester.scrollUntilVisible(
        find.byKey(const Key('recibido_cantidad_rec-1-l8')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Confirmar lo que llegó'), findsOneWidget);
      expect(_t('Faltaba llegar 999'), findsWidgets);
    });

    testWidgets('una sola línea con 1 por llegar (el mínimo): se confirma y cierra el pedido', (
      tester,
    ) async {
      final pedido = _unaLinea();
      final arnes = arnes820(pedido: pedido);
      await montarRecibir(tester, arnes, 'rec-1');
      expect(_t('1 de 1'), findsOneWidget);
      await confirmar820(tester);
      expect(_t('Sumamos 1 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
    });
  });

  group('accesibilidad de la pantalla de contar', () {
    testWidgets('cada fila dice producto y cuánto llegó; los «+/−» tienen nombre y 48×48', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montarRecibir(tester, arnes820(pedido: faltanDosHijos820()), 'rec-1');
      expect(find.bySemanticsLabel('Nuestros Hijos: llegaron 2 de 2'), findsOneWidget);
      expect(find.byTooltip('Quitar uno de Nuestros Hijos recibido'), findsOneWidget);
      expect(find.byTooltip('Sumar uno de Nuestros Hijos recibido'), findsOneWidget);
      final menos = tester.getSize(find.byKey(const Key('recibido_menos_rec-1-l1')));
      expect(menos.width, greaterThanOrEqualTo(48));
      expect(menos.height, greaterThanOrEqualTo(48));
      manejador.dispose();
    });

    testWidgets(
      'la fila le dice al lector que cuenta «lo que faltaba», no el pedido entero',
      (tester) async {
        final manejador = tester.ensureSemantics();
        await montarRecibir(tester, arnes820(pedido: faltanDosHijos820()), 'rec-1');
        // La etiqueta es la de 37C («llegaron 2 de 2»): sin «faltaba», un lector entiende que el pedido era de 2.
        final fila = find.bySemanticsLabel(RegExp('Nuestros Hijos: llegaron'));
        expect(fila, findsOneWidget);
        final texto = tester.getSemantics(fila).label;
        expect(texto.toLowerCase().contains('falt'), isTrue, reason: texto);
        manejador.dispose();
      },
      skip: !verHallazgos37,
    ); // skip: QA #820: la etiqueta de la fila no dice «faltaba» (lector de pantalla)
  });
}

Pedido _unaLinea() => pedidoDe(
  id: 'rec-1',
  estado: EstadoDelPedido.recibido,
  fecha: DateTime(2026, 10, 15, 12),
  montoAutorizadoCentavos: 1184000,
  numero: 201,
  recibidoEn: DateTime(2026, 11, 20, 14, 40),
  lineas: const [
    LineaDelPedido(
      id: 'rec-1-l1',
      productoId: 'p-hijos',
      cantidad: 2,
      cantidadRecibida: 1,
      faltaLlegar: 1,
    ),
  ],
);
