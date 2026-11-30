// «Confirmar lo recibido» de un pedido despachado (vista 37C, HU-STK-009, #790): un test por artboard (37C·01 a
// 37C·08) y los casos límite de cada flujo: doble toque, falla a mitad de guardar, dos acciones seguidas,
// volver atrás y reentrar, y datos límite (cero recibido, una línea de 999, lista larga, texto al 200 %).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/recepcion_del_pedido_repository.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'desp-1-l1'; // Salud y Hogar: 4
const _l2 = 'desp-1-l2'; // Nuestros Hijos: 2
const _l3 = 'desp-1-l3'; // Vida Feliz: 20

ArnesDePedidos _arnes({
  List<Pedido>? pedidos,
  bool conFlujo = true,
  void Function(BuildContext)? verStock,
}) {
  final p = PedidosFalsos(pedidos ?? [despachadoDe()]);
  return ArnesDePedidos(
    pedidos: p,
    recepcion: conFlujo ? RecepcionFalsa(p) : null,
    verMiStock: verStock,
  );
}

Future<void> _menos(WidgetTester tester, String linea, [int veces = 1]) async {
  for (var i = 0; i < veces; i++) {
    await tocar(tester, find.byKey(Key('recibido_menos_$linea')), cuadros: 1);
  }
}

Future<void> _abrirLaHoja(WidgetTester tester) async {
  await tocar(tester, find.byKey(_cta).last, cuadros: 8);
}

Future<void> _confirmarEnLaHoja(WidgetTester tester) async {
  await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
}

Future<void> _volver(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;

void main() {
  group('37C·01 · Mis pedidos: uno en camino', () {
    testWidgets('el pedido despachado dice qué hacer en la misma fila', (tester) async {
      await montarMisPedidos(tester, _arnes());

      expect(_t(r'15/10 · EN CAMINO · $ 11.840'), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsOneWidget);
      expect(_t('Despachado'), findsOneWidget);
    });

    testWidgets('sin el flujo disponible la fila es la de siempre: monto y cuántos productos', (
      tester,
    ) async {
      await montarMisPedidos(tester, _arnes(conFlujo: false));

      expect(_t(r'15/10 · $ 11.840'), findsOneWidget);
      expect(_t('26 productos'), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsNothing);
    });

    testWidgets('un pedido por autorizar o recibido no pide confirmar', (tester) async {
      await montarMisPedidos(
        tester,
        _arnes(
          pedidos: [
            pedidoDe(id: 'a', numero: 1),
            pedidoDe(id: 'r', estado: EstadoDelPedido.recibido, numero: 2),
          ],
        ),
      );

      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsNothing);
    });
  });

  group('37C·02 · Detalle: despachado', () {
    testWidgets('dice qué hacer, lista lo despachado y ofrece «Confirmar lo recibido»', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'desp-1');

      expect(_t('PEDIDO DEL 15/10'), findsOneWidget);
      expect(_t(r'$ 11.840'), findsOneWidget);
      expect(_t('Despachado · 26 productos'), findsOneWidget);
      expect(_t('× 4'), findsOneWidget);
      expect(_t('× 2'), findsOneWidget);
      expect(_t('× 20'), findsOneWidget);
      expect(
        _t(
          'Cuando te lleguen, contalos y confirmá lo que recibiste. Recién ahí se suman a tu stock.',
        ),
        findsOneWidget,
      );
      expect(_t('Confirmar lo recibido'), findsOneWidget);
    });

    testWidgets('sin el flujo disponible es de solo lectura: ni aviso ni botón', (tester) async {
      await montarDetalle(tester, _arnes(conFlujo: false), 'desp-1');

      expect(_t('× 20'), findsOneWidget);
      expect(_t('Confirmar lo recibido'), findsNothing);
      expect(find.byKey(_cta), findsNothing);
    });

    testWidgets('«Confirmar lo recibido» abre «¿Qué te llegó?» y un segundo toque no abre otra', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'desp-1');

      final boton = find.byKey(_cta);
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(_t('¿Qué te llegó?'), findsOneWidget);
      await _volver(tester);
      expect(_t('Confirmar lo recibido'), findsOneWidget, reason: 'una sola pantalla encima');
      expect(_t('¿Qué te llegó?'), findsNothing);
    });
  });

  group('37C·03 · Todo lo que se despachó', () {
    testWidgets('arranca con lo despachado, no deja pasarse y avisa del libro que no estaba', (
      tester,
    ) async {
      await montarRecibir(tester, _arnes(), 'desp-1');

      expect(_t('PEDIDO DEL 15/10'), findsOneWidget);
      expect(_t('¿Qué te llegó?'), findsOneWidget);
      expect(_t('Contá los libros de la caja. Si llegó menos, bajá la cantidad.'), findsOneWidget);
      expect(_cantidad(tester, _l1), '4');
      expect(_cantidad(tester, _l2), '2');
      expect(_cantidad(tester, _l3), '20');
      expect(_t('Despacharon 4'), findsOneWidget);
      expect(_t('Despacharon 2'), findsOneWidget);
      expect(_t('Despacharon 20'), findsOneWidget);
      expect(_t('Se suman a tu stock'), findsOneWidget);
      expect(_t('26 de 26'), findsOneWidget);
      expect(
        _t('¿Llegó algo que no pediste? No lo sumes acá: avisale a tu coordinador.'),
        findsOneWidget,
      );
      // El «+» queda apagado en el tope (lo despachado).
      for (final l in [_l1, _l2, _l3]) {
        expect(tester.widget<IconButton>(find.byKey(Key('recibido_mas_$l'))).onPressed, isNull);
        expect(
          tester.widget<IconButton>(find.byKey(Key('recibido_menos_$l'))).onPressed,
          isNotNull,
        );
      }
      expect(find.textContaining('Falta'), findsNothing);
      expect(find.byKey(_cta), findsOneWidget);
    });

    testWidgets('una línea que el coordinador redujo se despacha con lo autorizado', (
      tester,
    ) async {
      final reducido = despachadoDe(
        lineas: const [
          LineaDelPedido(
            id: 'desp-1-l1',
            productoId: 'p-salud',
            cantidad: 4,
            cantidadAutorizada: 3,
          ),
          LineaDelPedido(id: 'desp-1-l2', productoId: 'p-hijos', cantidad: 2),
        ],
      );
      await montarRecibir(tester, _arnes(pedidos: [reducido]), 'desp-1');

      expect(_cantidad(tester, _l1), '3');
      expect(_t('Despacharon 3'), findsOneWidget);
      expect(_t('5 de 5'), findsOneWidget);
    });
  });

  group('37C·04 · Llegó menos', () {
    testWidgets(
      'baja lo que faltó, muestra cuánto se suma y avisa que la deuda no se descuenta sola',
      (tester) async {
        await montarRecibir(tester, _arnes(), 'desp-1');

        await _menos(tester, _l2);

        expect(_cantidad(tester, _l2), '1');
        expect(_t('Despacharon 2 · faltan 1'), findsOneWidget);
        expect(_t('25 de 26'), findsOneWidget);
        expect(
          _t(
            'Falta 1 de Nuestros Hijos. Se suman 25 a tu stock. Tu coordinador ve la diferencia y arregla '
            'la deuda con la casa editora.',
          ),
          findsOneWidget,
        );
        // El «+» de esa línea se prende: se puede volver a subir hasta lo despachado.
        expect(
          tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l2'))).onPressed,
          isNotNull,
        );
      },
    );

    testWidgets('con varias líneas faltantes el aviso las nombra todas', (tester) async {
      await montarRecibir(tester, _arnes(), 'desp-1');

      await _menos(tester, _l1, 2);
      await _menos(tester, _l3, 5);

      expect(
        _t(
          'Faltan 2 de Salud y Hogar y 5 de Vida Feliz. Se suman 19 a tu stock. Tu coordinador ve la '
          'diferencia y arregla la deuda con la casa editora.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('volver a subir hasta lo despachado saca el aviso', (tester) async {
      await montarRecibir(tester, _arnes(), 'desp-1');

      await _menos(tester, _l2);
      await tocar(tester, find.byKey(const Key('recibido_mas_$_l2')), cuadros: 1);

      expect(find.textContaining('Falta'), findsNothing);
      expect(_t('26 de 26'), findsOneWidget);
    });
  });

  group('37C·05 · Confirmar', () {
    testWidgets('el botón abre la hoja con lo que se suma y que después no se cambia', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);

      await _abrirLaHoja(tester);

      expect(_t('¿Confirmar lo recibido?'), findsOneWidget);
      expect(
        _t(
          'Se suman 25 productos a tu stock. Después no se cambia: si contaste mal, ajustás tu stock '
          'desde «Mi stock».',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('recibido_hoja_confirmar')), findsOneWidget);
      expect(arnes.recepcion!.llamadas, 0, reason: 'todavía no se guardó nada');
    });

    testWidgets('«Volver» cierra la hoja sin guardar y deja el conteo como estaba', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);

      await tocar(tester, find.byKey(const Key('recibido_hoja_volver')), cuadros: 8);

      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(_cantidad(tester, _l2), '1');
      expect(arnes.recepcion!.llamadas, 0);
      expect(_t('¿Qué te llegó?'), findsOneWidget);
    });

    testWidgets('dos toques seguidos al botón abren una sola hoja', (tester) async {
      await montarRecibir(tester, _arnes(), 'desp-1');

      final boton = find.byKey(_cta);
      await tester.ensureVisible(boton);
      await tester.pump();
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recibido_hoja')), findsOneWidget);
    });
  });

  group('37C·06 · Recibido', () {
    testWidgets('confirmar guarda lo contado por línea y muestra lo que se sumó y lo que faltó', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);

      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 1);
      expect(arnes.recepcion!.confirmadas.single.pedidoId, 'desp-1');
      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 1, _l3: 20});
      expect(_t('PEDIDO DEL 15/10'), findsOneWidget);
      expect(_t(r'$ 11.840'), findsOneWidget);
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(
        _t('Sumamos 25 a tu stock. Falta 1 de Nuestros Hijos: tu coordinador ya lo ve.'),
        findsOneWidget,
      );
      expect(_t('4 de 4'), findsOneWidget);
      expect(_t('1 de 2'), findsOneWidget);
      expect(_t('20 de 20'), findsOneWidget);
      expect(find.byKey(_cta), findsNothing, reason: 'sin pantalla «Mi stock» no hay a dónde ir');
    });

    testWidgets('si llegó todo, el aviso no habla de faltantes', (tester) async {
      await montarRecibir(tester, _arnes(), 'desp-1');
      await _abrirLaHoja(tester);

      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      expect(find.textContaining('Falta'), findsNothing);
    });

    testWidgets('con destino para «Ver mi stock», el botón lo abre', (tester) async {
      var abierto = 0;
      await montarRecibir(tester, _arnes(verStock: (_) => abierto++), 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(_t('Ver mi stock'), findsOneWidget);
      await tocar(tester, find.byKey(_cta));
      expect(abierto, 1);
    });

    testWidgets('al volver al detalle, el pedido ya figura recibido con lo que llegó', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'desp-1');
      await tocar(tester, find.byKey(_cta), cuadros: 8);
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      await _volver(tester);

      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(_t('1 de 2'), findsOneWidget);
      expect(_t('Confirmar lo recibido'), findsNothing, reason: 'después no se cambia');
    });

    testWidgets('un pedido recibido que bajó del servidor sin cantidades se ve como siempre', (
      tester,
    ) async {
      await montarDetalle(
        tester,
        _arnes(
          pedidos: [pedidoDe(id: 'viejo', estado: EstadoDelPedido.recibido, numero: 9)],
        ),
        'viejo',
      );

      expect(_t('Recibido'), findsOneWidget);
      expect(_t('× 20'), findsOneWidget);
      expect(find.textContaining('Sumamos'), findsNothing);
    });

    testWidgets('si la lectura trae el pedido ya recibido (otro teléfono), muestra lo recibido', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');

      // El servidor lo recibió desde otro lado mientras la pantalla estaba abierta.
      await arnes.recepcion!.confirmar(
        RecepcionDelPedidoParaTest.completa(arnes.pedidos.pedidos.single),
        ahora: ahoraPedidos,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      expect(find.byKey(_cta), findsNothing);
    });
  });

  group('37C·07 · Sin conexión', () {
    testWidgets('avisa que lo confirmado se suma ya y sube solo; confirmar anda igual', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1', conexion: TipoConexion.sinConexion);

      expect(
        _t('Sin conexión. Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva.'),
        findsOneWidget,
      );
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 1);
      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
    });

    testWidgets('con conexión no hay aviso', (tester) async {
      await montarRecibir(tester, _arnes(), 'desp-1');

      expect(find.textContaining('Sin conexión'), findsNothing);
    });
  });

  group('37C·08 · Error al guardar', () {
    testWidgets('avisa que el stock no cambió, deja «Reintentar» y conserva lo contado', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);

      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(
        _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
        findsOneWidget,
      );
      expect(_t('Reintentar'), findsOneWidget);
      expect(_t('Guardando…'), findsNothing, reason: 'nada queda trabado en «Guardando…»');
      expect(_cantidad(tester, _l2), '1', reason: 'lo contado se conserva');
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
    });

    testWidgets('«Reintentar» vuelve a preguntar y, si sale bien, termina en «Recibido»', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 2);
      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      expect(find.textContaining('No pudimos guardar'), findsNothing);
    });

    testWidgets('una excepción al guardar también deja el botón habilitado y el aviso', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.lanzarLaProxima = true;
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);

      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(
        _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
        findsOneWidget,
      );
      expect(_t('Guardando…'), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
    });
  });

  group('Carga y errores de lectura', () {
    testWidgets('mientras lee, muestra el esqueleto', (tester) async {
      final arnes = _arnes();
      arnes.pedidos.esperaLectura = Completer<void>();
      await montarRecibir(tester, arnes, 'desp-1');

      expect(find.byKey(const Key('pedidos_esqueleto')), findsOneWidget);
      expect(find.byKey(_cta), findsNothing);
      arnes.pedidos.esperaLectura!.complete();
      await tester.pumpAndSettle();
      expect(_t('¿Qué te llegó?'), findsOneWidget);
    });

    testWidgets('si no se puede leer, avisa y «Reintentar» vuelve a leer', (tester) async {
      final arnes = _arnes();
      arnes.pedidos.fallaAlLeer = true;
      await montarRecibir(tester, arnes, 'desp-1');

      expect(_t('No pudimos traer tus pedidos.'), findsOneWidget);
      arnes.pedidos.fallaAlLeer = false;
      await tocar(tester, find.byKey(const Key('pedidos_aviso_boton')));
      await tester.pumpAndSettle();
      expect(_t('¿Qué te llegó?'), findsOneWidget);
    });

    testWidgets('un pedido que ya no está despachado dice que no hace falta confirmarlo', (
      tester,
    ) async {
      await montarRecibir(
        tester,
        _arnes(
          pedidos: [pedidoDe(id: 'desp-1', estado: EstadoDelPedido.recibido, numero: 3)],
        ),
        'desp-1',
      );

      expect(
        _t(
          'Este pedido ya no está por recibir: no hace falta confirmarlo. Volvé a Mis pedidos para verlo.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(_cta), findsNothing);
    });

    testWidgets('un pedido que no está en el teléfono lo dice', (tester) async {
      await montarRecibir(tester, _arnes(), 'otro');

      expect(_t('No encontramos este pedido.'), findsOneWidget);
    });
  });

  group('Casos límite del flujo', () {
    testWidgets('doble toque en «Confirmar» de la hoja guarda una sola vez', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);

      final confirmar = find.byKey(const Key('recibido_hoja_confirmar'));
      await tester.tap(confirmar);
      await tester.tap(confirmar, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 1);
      expect(
        _t('¿Qué te llegó?'),
        findsNothing,
        reason: 'el segundo toque no se llevó la pantalla de abajo',
      );
      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
    });

    testWidgets('mientras guarda: botón en «Guardando…», sin tocar y sin poder cambiar el conteo', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.espera = Completer<void>();
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);

      expect(_t('Guardando…'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNull);
      for (final l in [_l1, _l2, _l3]) {
        expect(tester.widget<IconButton>(find.byKey(Key('recibido_menos_$l'))).onPressed, isNull);
        expect(tester.widget<IconButton>(find.byKey(Key('recibido_mas_$l'))).onPressed, isNull);
      }
      await tester.tap(find.byKey(_cta), warnIfMissed: false);
      await tester.pump();
      expect(arnes.recepcion!.llamadas, 1);

      arnes.recepcion!.espera!.complete();
      await tester.pumpAndSettle();
      expect(arnes.recepcion!.llamadas, 1);
      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
    });

    testWidgets('volver atrás y reentrar arranca otra vez en lo despachado', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);
      expect(_cantidad(tester, _l2), '1');

      await _volver(tester);
      expect(_t('¿Qué te llegó?'), findsNothing);
      await tester.tap(find.byKey(const Key('abrir_recibir')));
      await tester.pumpAndSettle();

      expect(_cantidad(tester, _l2), '2');
      expect(find.textContaining('Falta'), findsNothing);
      expect(arnes.recepcion!.llamadas, 0);
    });

    testWidgets('volver mientras guarda no rompe nada y lo guardado queda', (tester) async {
      final arnes = _arnes();
      arnes.recepcion!.espera = Completer<void>();
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);

      await _volver(tester);
      arnes.recepcion!.espera!.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(arnes.pedidos.pedidos.single.estado, EstadoDelPedido.recibido);
    });

    testWidgets('si no llegó nada, no se puede confirmar y la pantalla dice por qué', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');

      await _menos(tester, _l1, 4);
      await _menos(tester, _l2, 2);
      await _menos(tester, _l3, 20);

      expect(_t('0 de 26'), findsOneWidget);
      expect(
        _t('Sumá lo que llegó para poder confirmarlo. Si no llegó nada, esperá.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNull);
      await tester.tap(find.byKey(_cta), warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(arnes.recepcion!.llamadas, 0);
      // El «−» se apaga en cero: no se baja de ahí.
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_menos_$_l1'))).onPressed,
        isNull,
      );
    });

    testWidgets('una línea de 999 despachados llega a 999 y se pueden bajar de a uno', (
      tester,
    ) async {
      final grande = despachadoDe(lineas: lineasDespachadas('desp-1', [999]));
      await montarRecibir(tester, _arnes(pedidos: [grande]), 'desp-1');

      expect(_cantidad(tester, _l1), '999');
      expect(_t('999 de 999'), findsOneWidget);
      await _menos(tester, _l1);
      expect(_t('998 de 999'), findsOneWidget);
    });

    testWidgets('una lista larga se recorre y el botón de abajo se alcanza', (tester) async {
      final lineas = lineasDespachadas('desp-1', List.filled(30, 3));
      final arnes = _arnes(pedidos: [despachadoDe(lineas: lineas)]);
      arnes.armado.nombres = {
        for (var i = 0; i < 30; i++) 'p-x$i': 'Libro número ${i + 1}',
        'p-salud': 'Salud y Hogar',
        'p-hijos': 'Nuestros Hijos',
        'p-vida': 'Vida Feliz',
        'p-nsalud': 'Nuestra Salud',
        'p-camino': 'El camino a Cristo',
      };
      await montarRecibir(tester, arnes, 'desp-1');

      expect(_t('90 de 90'), findsOneWidget);
      await tocar(tester, find.byKey(_cta), cuadros: 8);
      expect(find.byKey(const Key('recibido_hoja')), findsOneWidget);
      expect(
        _t(
          'Se suman 90 productos a tu stock. Después no se cambia: si contaste mal, ajustás tu stock desde «Mi stock».',
        ),
        findsOneWidget,
      );
    });

    testWidgets('un nombre de producto larguísimo no desborda a 320 dp con el texto al 200 %', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.armado.nombres = {
        'p-salud': 'Una enciclopedia ilustrada de salud y hogar en seis tomos con tapa dura',
        'p-hijos': 'Nuestros Hijos',
        'p-vida': 'Vida Feliz',
      };
      await montarRecibir(tester, arnes, 'desp-1', tamano: const Size(320, 568), escala: 2);
      // A 320 dp y al 200 % la cabecera ocupa casi toda la pantalla: el cuerpo se alcanza desplazando.
      await tester.scrollUntilVisible(find.byKey(const Key('recibido_menos_$_l2')), 300);
      await _menos(tester, _l2);

      expect(tester.takeException(), isNull);
      await _abrirLaHoja(tester);
      expect(tester.takeException(), isNull);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Sumamos 25 a tu stock.'), findsOneWidget);
    });

    testWidgets('el detalle y la lista despachados a 320 dp y texto al 200 % no desbordan', (
      tester,
    ) async {
      await montarMisPedidos(tester, _arnes(), tamano: const Size(320, 568), escala: 2);
      expect(tester.takeException(), isNull);

      await montarDetalle(tester, _arnes(), 'desp-1', tamano: const Size(320, 568), escala: 2);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Una recepción de todo lo despachado, para simular que otro teléfono confirmó el pedido.
abstract final class RecepcionDelPedidoParaTest {
  static RecepcionDelPedido completa(Pedido p) => RecepcionDelPedido(
    pedidoId: p.id,
    colportorId: p.colportorId,
    recibidoPorLinea: {for (final l in p.lineas) l.id: l.cantidadVigente},
  );
}
