// «Mis pedidos» y «Confirmar lo recibido» desde un pedido Autorizado, sin «En camino» (HU-STK-009, #842,
// docs-organizacion#249): el pedido usa tres estados (Por autorizar, Autorizado, Recibido) y la colportora
// confirma lo recibido sin esperar un despacho. Un pedido que ya venga `DESPACHADO` sigue igual.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'aut-1-l1'; // Salud y Hogar: 4
const _l2 = 'aut-1-l2'; // Nuestros Hijos: 2
const _l3 = 'aut-1-l3'; // Vida Feliz: 20

ArnesDePedidos _arnes({List<Pedido>? pedidos, bool conFlujo = true}) {
  final p = PedidosFalsos(pedidos ?? [autorizadoDe()]);
  return ArnesDePedidos(pedidos: p, recepcion: conFlujo ? RecepcionFalsa(p) : null);
}

Future<void> _menos(WidgetTester tester, String linea, [int veces = 1]) async {
  for (var i = 0; i < veces; i++) {
    await tocar(tester, find.byKey(Key('recibido_menos_$linea')), cuadros: 1);
  }
}

Future<void> _confirmar(WidgetTester tester) async {
  await tocar(tester, find.byKey(_cta).last, cuadros: 8);
  await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
  await tester.pumpAndSettle();
}

void main() {
  group('37C·01 · Mis pedidos: uno autorizado', () {
    testWidgets('la fila ofrece confirmar lo recibido, sin «EN CAMINO» ni nombrar el despacho', (
      tester,
    ) async {
      await montarMisPedidos(tester, _arnes());

      expect(_t(r'15/10 · $ 11.840'), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsOneWidget);
      expect(_t('Autorizado'), findsWidgets);
      expect(find.textContaining('EN CAMINO'), findsNothing);
      expect(find.textContaining('espach'), findsNothing);
    });

    testWidgets(
      'los filtros son Todos, Por autorizar, Autorizados y Recibidos: no hay «En camino»',
      (tester) async {
        await montarMisPedidos(tester, _arnes());

        for (final f in ['Todos', 'Por autorizar', 'Autorizados', 'Recibidos']) {
          expect(_t(f), findsOneWidget, reason: f);
        }
        expect(find.text('En camino'), findsNothing);
        expect(find.byKey(const Key('pedidos_filtro_autorizados')), findsOneWidget);
        expect(find.byKey(const Key('pedidos_filtro_enCamino')), findsNothing);
      },
    );

    testWidgets('«Autorizados» deja el autorizado y el despachado viejo, no el por autorizar', (
      tester,
    ) async {
      final lista = [
        autorizadoDe(),
        despachadoDe(),
        pedidoDe(id: 'por', fecha: DateTime(2026, 11, 1)),
        pedidoDe(id: 'rec', estado: EstadoDelPedido.recibido, fecha: DateTime(2026, 11, 2)),
      ];
      await montarMisPedidos(tester, _arnes(pedidos: lista));

      await tocar(tester, find.byKey(const Key('pedidos_filtro_autorizados')));
      expect(find.byKey(const Key('pedido_aut-1')), findsOneWidget);
      expect(find.byKey(const Key('pedido_desp-1')), findsOneWidget);
      expect(find.byKey(const Key('pedido_por')), findsNothing);
      expect(find.byKey(const Key('pedido_rec')), findsNothing);
    });

    testWidgets('un pedido que ya venga despachado se sigue mostrando con «EN CAMINO»', (
      tester,
    ) async {
      await montarMisPedidos(tester, _arnes(pedidos: [despachadoDe()]));

      expect(_t(r'15/10 · EN CAMINO · $ 11.840'), findsOneWidget);
      expect(_t('Despachado'), findsOneWidget);
    });

    testWidgets('sin el flujo disponible la fila autorizada es de solo lectura', (tester) async {
      await montarMisPedidos(tester, _arnes(conFlujo: false));

      expect(_t('26 productos'), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsNothing);
    });

    testWidgets('el pedido que cargó el coordinador y bajó autorizado se ve y se confirma igual', (
      tester,
    ) async {
      final deCoordinador = autorizadoDe(id: 'coord-1');
      await montarMisPedidos(tester, _arnes(pedidos: [deCoordinador]));

      expect(find.byKey(const Key('pedido_coord-1')), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsOneWidget);
    });
  });

  group('37C·02 · Detalle del autorizado', () {
    testWidgets('dice «Autorizado · 26 productos», explica qué hacer y ofrece confirmar', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'aut-1');

      expect(_t('PEDIDO DEL 15/10'), findsOneWidget);
      expect(_t('Autorizado · 26 productos'), findsOneWidget);
      expect(
        _t(
          'Cuando te lleguen, contalos y confirmá lo que recibiste. Recién ahí se suman a tu stock.',
        ),
        findsOneWidget,
      );
      expect(_t('Confirmar lo recibido'), findsOneWidget);
      expect(find.textContaining('espach'), findsNothing);
    });

    testWidgets('un por autorizar no ofrece confirmar', (tester) async {
      await montarDetalle(tester, _arnes(pedidos: [pedidoDe(id: 'aut-1')]), 'aut-1');

      expect(_t('Confirmar lo recibido'), findsNothing);
      expect(find.byKey(_cta), findsNothing);
    });

    testWidgets('«Confirmar lo recibido» abre la cuenta y un segundo toque no abre otra', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'aut-1');

      final boton = find.byKey(_cta);
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(_t('¿Qué te llegó?'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_t('Confirmar lo recibido'), findsOneWidget, reason: 'una sola pantalla encima');
    });
  });

  group('37C·03 a 37C·08 · Confirmar desde el autorizado', () {
    testWidgets('arranca con lo autorizado y el renglón no nombra el despacho', (tester) async {
      await montarRecibir(tester, _arnes(), 'aut-1');

      expect(_cantidad(tester, _l1), '4');
      expect(_cantidad(tester, _l2), '2');
      expect(_cantidad(tester, _l3), '20');
      expect(_t('Autorizaron 4'), findsOneWidget);
      expect(_t('26 de 26'), findsOneWidget);
      expect(find.textContaining('espach'), findsNothing);
      for (final l in [_l1, _l2, _l3]) {
        expect(tester.widget<IconButton>(find.byKey(Key('recibido_mas_$l'))).onPressed, isNull);
      }
    });

    testWidgets('si llegó todo, queda recibido con todo sumado', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'aut-1');

      await _confirmar(tester);

      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 2, _l3: 20});
      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      expect(find.textContaining('Falta'), findsNothing);
    });

    testWidgets('si llegó menos, suma lo contado y avisa lo que faltó', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'aut-1');
      await _menos(tester, _l2);
      expect(_t('Autorizaron 2 · faltan 1'), findsOneWidget);

      await _confirmar(tester);

      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 1, _l3: 20});
      expect(
        _t('Sumamos 25 a tu stock. Falta 1 de Nuestros Hijos: tu coordinador ya lo ve.'),
        findsOneWidget,
      );
    });

    testWidgets('con todo en cero no se confirma: el botón no abre la hoja', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'aut-1');
      await _menos(tester, _l1, 4);
      await _menos(tester, _l2, 2);
      await _menos(tester, _l3, 20);

      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNull);
      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(arnes.recepcion!.llamadas, 0);
    });

    testWidgets('dos toques seguidos a «Confirmar» guardan una sola vez', (tester) async {
      final arnes = _arnes();
      final espera = Completer<void>();
      arnes.recepcion!.espera = espera;
      await montarRecibir(tester, arnes, 'aut-1');
      await tocar(tester, find.byKey(_cta).last, cuadros: 8);

      final confirmar = find.byKey(const Key('recibido_hoja_confirmar'));
      await tester.tap(confirmar);
      await tester.tap(confirmar, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
      espera.complete();
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 1);
    });

    testWidgets(
      'si falla a mitad de guardar, el botón vuelve a quedar usable y se puede reintentar',
      (tester) async {
        final arnes = _arnes();
        arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
        await montarRecibir(tester, arnes, 'aut-1');

        await _confirmar(tester);
        expect(arnes.recepcion!.llamadas, 1);
        expect(find.byKey(const Key('recibido_hoja')), findsNothing);
        expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);

        await _confirmar(tester);
        expect(arnes.recepcion!.llamadas, 2);
        expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      },
    );

    testWidgets('a 320 dp con el texto al 200 % la cuenta se lee sin desbordar', (tester) async {
      await montarRecibir(
        tester,
        _arnes(
          pedidos: [
            autorizadoDe(
              lineas: [
                for (var i = 1; i <= 12; i++)
                  LineaDelPedido(id: 'aut-1-l$i', productoId: 'p-salud', cantidad: 999),
              ],
            ),
          ],
        ),
        'aut-1',
        tamano: const Size(320, 640),
        escala: 2,
      );

      expect(tester.takeException(), isNull);
      expect(_t('Autorizaron 999'), findsWidgets);
    });

    testWidgets('volver atrás y entrar de nuevo deja el conteo desde lo autorizado', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'aut-1');
      await tocar(tester, find.byKey(_cta), cuadros: 8);
      await _menos(tester, _l2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tocar(tester, find.byKey(_cta), cuadros: 8);

      expect(_cantidad(tester, _l2), '2');
    });
  });
}

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;
