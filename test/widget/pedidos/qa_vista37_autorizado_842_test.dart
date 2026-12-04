// QA de #842 (HU-STK-009, vista 37C·01 a 37C·08 y 37A·05): «Mis pedidos» y «Confirmar lo recibido» desde un
// pedido Autorizado, sin «En camino». Criterios de aceptación con el texto literal de la HU y del canvas,
// estados, casos límite (acciones superpuestas, volver atrás durante el guardado, reentrar, el pedido que
// cambia por debajo, líneas reducidas o en cero) y textos largos con las fuentes reales.
//
// Los tests que documentan un hallazgo corren solo con `--dart-define=QA_HALLAZGOS=true`.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';
import '../../helpers/qa_vista37_387_arnes.dart' show cargarFuentes37;
import '../../helpers/qa_vista37_autorizado_842_estados.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'aut-1-l1';
const _l2 = 'aut-1-l2';
const _l3 = 'aut-1-l3';

/// Todo el texto que pinta la pantalla (incluidos los `RichText`) y las etiquetas de lectura.
String _todoElTexto(WidgetTester tester) {
  final partes = <String>[
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) w.text.toPlainText(),
  ];
  void recorrer(SemanticsNode n) {
    if (n.label.isNotEmpty) partes.add(n.label);
    if (n.hint.isNotEmpty) partes.add(n.hint);
    n.visitChildren((h) {
      recorrer(h);
      return true;
    });
  }

  final raiz = tester.binding.renderViews.first.owner!.semanticsOwner?.rootSemanticsNode;
  if (raiz != null) recorrer(raiz);
  return partes.join('\n');
}

final _despacho = RegExp(r'despach|en camino|lo despachen', caseSensitive: false);

Future<void> _menos(WidgetTester tester, String linea, [int veces = 1]) async {
  for (var i = 0; i < veces; i++) {
    await tocar(tester, find.byKey(Key('recibido_menos_$linea')), cuadros: 1);
  }
}

Future<void> _abrirHoja(WidgetTester tester) => tocar(tester, find.byKey(_cta).last, cuadros: 8);

Future<void> _confirmarEnLaHoja(WidgetTester tester) async {
  await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
  await tester.pumpAndSettle();
}

Future<void> _volver(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;

void main() {
  group('Criterio 4 · ningún texto de la pantalla nombra el despacho de un pedido autorizado', () {
    final sinDespacho = {
      for (final e in estados842.entries)
        // Estos dos incluyen a propósito un `DESPACHADO` viejo, que conserva su texto.
        if (!e.key.contains('mixta') && !e.key.contains('filtro Autorizados')) e.key: e.value,
    };
    for (final MapEntry(key: nombre, value: montar) in sinDespacho.entries) {
      testWidgets('37C · $nombre', (tester) async {
        final manejador = tester.ensureSemantics();
        await montar(tester, const Size(390, 844), 1);
        await tester.pump(const Duration(milliseconds: 600));

        expect(_despacho.hasMatch(_todoElTexto(tester)), isFalse, reason: _todoElTexto(tester));
        manejador.dispose();
      });
    }

    testWidgets('el pedido autorizado, su detalle y su fila leídos en voz alta tampoco', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montarMisPedidos(tester, arnesAutorizado842());

      expect(find.bySemanticsLabel(RegExp('Autorizado, .*¿Te llegó')), findsOneWidget);
      expect(find.bySemanticsLabel(_despacho), findsNothing);
      manejador.dispose();
    });

    for (final (nombre, pedido) in [
      ('por autorizar', pedidoDe(id: 'x', numero: 1)),
      ('rechazado', pedidoDe(id: 'x', estado: EstadoDelPedido.rechazado, numero: 1)),
      ('cancelado', pedidoDe(id: 'x', estado: EstadoDelPedido.cancelado, numero: 1)),
      ('no se envió', pedidoDe(id: 'x', estado: EstadoDelPedido.noSeEnvio)),
      (
        'recibido',
        pedidoDe(id: 'x', estado: EstadoDelPedido.recibido, numero: 1, recibidoEn: ahoraLocal),
      ),
    ]) {
      testWidgets('el detalle del pedido «$nombre» tampoco nombra el despacho', (tester) async {
        await montarDetalle(tester, arnesAutorizado842(pedidos: [pedido]), 'x');
        expect(_despacho.hasMatch(_todoElTexto(tester)), isFalse, reason: _todoElTexto(tester));
      });
    }

    testWidgets('37A·05 enviado, con y sin conexión: «Te avisamos cuando lo autorice.»', (
      tester,
    ) async {
      await montarPedir(tester, ArnesDePedidos());
      await sumar(tester, 'p-salud', 4);
      await tocar(tester, find.byKey(_cta), cuadros: 4);
      await tester.pump();

      expect(_t('Tu coordinador lo tiene que autorizar'), findsOneWidget);
      expect(_t('Te avisamos cuando lo autorice.'), findsOneWidget);
      expect(_despacho.hasMatch(_todoElTexto(tester)), isFalse);
    });
  });

  group('Criterio 5 · un pedido que ya venga DESPACHADO sigue igual', () {
    testWidgets('la fila y el detalle lo muestran como hoy y se confirma', (tester) async {
      final p = PedidosFalsos([
        despachadoDe(id: 'd').copiarDespachadoEn842(DateTime(2026, 10, 18, 9)),
      ]);
      final arnes = ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
      await montarMisPedidos(tester, arnes);

      expect(_t(r'15/10 · EN CAMINO · $ 11.840'), findsOneWidget);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsOneWidget);

      await tocar(tester, find.byKey(const Key('pedido_d')), cuadros: 8);
      expect(_t('Despachado el 18/10 · 26 productos'), findsOneWidget);
      expect(_t('Confirmar lo recibido'), findsOneWidget);

      await _abrirHoja(tester);
      expect(_t('¿Qué te llegó?'), findsOneWidget);
    });
  });

  group('Criterio 1 · el recorrido completo desde «Mis pedidos»', () {
    testWidgets('filtro Autorizados → fila → detalle → cuenta → confirmar → volver: queda vacío', (
      tester,
    ) async {
      final p = PedidosFalsos([autorizadoDe()]);
      final arnes = ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p), verMiStock: (_) {});
      await montarMisPedidos(tester, arnes);

      await tocar(tester, find.byKey(const Key('pedidos_filtro_autorizados')));
      expect(find.byKey(const Key('pedido_aut-1')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('pedido_aut-1')), cuadros: 8);
      await _abrirHoja(tester);
      await _menos(tester, _l2);
      await _abrirHoja(tester);
      await _confirmarEnLaHoja(tester);
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(_t('Ver mi stock'), findsOneWidget);

      // Atrás: del recibido al detalle y del detalle a la lista, donde el filtro sigue puesto.
      await _volver(tester);
      expect(_t('Confirmar lo recibido'), findsNothing, reason: 'ya está recibido');
      await _volver(tester);
      expect(find.byKey(const Key('pedido_aut-1')), findsNothing);
      expect(_t('No hay pedidos en esta lista.'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('pedidos_filtro_recibidos')));
      expect(find.byKey(const Key('pedido_aut-1')), findsOneWidget);
    });

    testWidgets('el filtro «Autorizados» junta el autorizado y el despachado viejo, no los demás', (
      tester,
    ) async {
      await montarMisPedidos(tester, arnesAutorizado842(pedidos: listaMixta842()));
      await tocar(tester, find.byKey(const Key('pedidos_filtro_autorizados')));

      expect(find.byKey(const Key('pedido_aut-1')), findsOneWidget);
      expect(find.byKey(const Key('pedido_desp-1')), findsOneWidget);
      expect(find.byKey(const Key('pedido_por')), findsNothing);
      expect(find.byKey(const Key('pedido_rec')), findsNothing);
      await tocar(tester, find.byKey(const Key('pedidos_filtro_porAutorizar')));
      expect(find.byKey(const Key('pedido_aut-1')), findsNothing);
      expect(find.byKey(const Key('pedido_por')), findsOneWidget);
    });

    testWidgets('37C·01: la fila autorizada es un botón con nombre y acción para el lector', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montarMisPedidos(tester, arnesAutorizado842());

      final nodo = tester.getSemantics(find.byKey(const Key('pedido_aut-1')));
      expect(nodo.label, r'Autorizado, 15/10, $ 11.840, ¿Te llegó? Tocá para confirmarlo');
      expect(nodo.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(nodo.getSemanticsData().flagsCollection.isButton, isTrue);
      manejador.dispose();
    });

    testWidgets('37C·02: el detalle de un pedido autorizado sin señal igual deja confirmar', (
      tester,
    ) async {
      await montarDetalle(tester, arnesAutorizado842(), 'aut-1');
      expect(_t('Confirmar lo recibido'), findsOneWidget);
    });
  });

  group('Criterio 2 · cuenta de lo que llegó: reglas de siempre sobre lo autorizado', () {
    testWidgets('37C·05 y 37C·06 con los textos literales del canvas', (tester) async {
      final arnes = arnesAutorizado842();
      await montarRecibir(tester, arnes, 'aut-1');
      await _menos(tester, _l2);
      await _abrirHoja(tester);

      expect(_t('¿Confirmar lo recibido?'), findsOneWidget);
      expect(
        _t(
          'Se suman 25 productos a tu stock. Después no se cambia: si contaste mal, avisale a tu '
          'coordinador.',
        ),
        findsOneWidget,
      );
      expect(_t('Confirmar'), findsOneWidget);
      expect(_t('Volver'), findsWidgets);

      await _confirmarEnLaHoja(tester);
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(
        _t('Sumamos 25 a tu stock. Falta 1 de Nuestros Hijos: tu coordinador ya lo ve.'),
        findsOneWidget,
      );
      expect(_t('4 de 4'), findsOneWidget);
      expect(_t('1 de 2'), findsOneWidget);
      expect(_t('20 de 20'), findsOneWidget);
    });

    testWidgets('37C·04: lo contado de menos aparece en el renglón («Autorizaron 2 · faltan 1»)', (
      tester,
    ) async {
      await montarRecibir(tester, arnesAutorizado842(), 'aut-1');
      expect(_t('Autorizaron 2'), findsOneWidget);
      await _menos(tester, _l2);

      expect(_t('Autorizaron 2 · faltan 1'), findsOneWidget);
      expect(_t('Autorizaron 4'), findsOneWidget, reason: 'las otras líneas siguen completas');
      expect(_t('25 de 26'), findsOneWidget);
    });

    testWidgets('37C·07 sin conexión: el aviso del canvas y se puede confirmar igual', (
      tester,
    ) async {
      final arnes = arnesAutorizado842();
      await estados842['37C·07 sin conexión']!(tester, const Size(390, 844), 1);

      expect(
        _t('Sin conexión. Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
      expect(arnes.recepcion!.llamadas, 0);
    });

    testWidgets(
      '37C·08 error al guardar: el aviso del canvas, «Reintentar» a mano y lo tocado se queda',
      (tester) async {
        final arnes = arnesAutorizado842();
        arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
        await montarRecibir(tester, arnes, 'aut-1');
        await _menos(tester, _l2);
        await _abrirHoja(tester);
        await _confirmarEnLaHoja(tester);

        expect(
          _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
          findsOneWidget,
        );
        expect(_t('Reintentar'), findsOneWidget);
        expect(_cantidad(tester, _l2), '1', reason: 'lo que contó no se pierde tras el error');
        expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
      },
    );

    testWidgets('una excepción que no es una falla tampoco deja el botón en «Guardando…»', (
      tester,
    ) async {
      final arnes = arnesAutorizado842();
      arnes.recepcion!.lanzarLaProxima = true;
      await montarRecibir(tester, arnes, 'aut-1');
      await _abrirHoja(tester);
      await _confirmarEnLaHoja(tester);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
      expect(find.byKey(const Key('recibido_menos_aut-1-l1')), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_menos_aut-1-l1'))).onPressed,
        isNotNull,
        reason: 'los «–» vuelven a andar',
      );
    });

    testWidgets(
      'error, volver atrás y entrar de nuevo: sin el aviso viejo y con la cuenta limpia',
      (tester) async {
        final arnes = arnesAutorizado842();
        arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
        await montarRecibir(tester, arnes, 'aut-1');
        await _menos(tester, _l2);
        await _abrirHoja(tester);
        await _confirmarEnLaHoja(tester);
        expect(_t('Reintentar'), findsOneWidget);

        await _volver(tester);
        await tocar(tester, find.byKey(const Key('abrir_recibir')), cuadros: 8);

        expect(_t('Reintentar'), findsNothing);
        expect(find.textContaining('No pudimos guardar'), findsNothing);
        expect(_cantidad(tester, _l2), '2');
      },
    );

    testWidgets('volver atrás mientras guarda no duplica ni pierde el guardado', (tester) async {
      final arnes = arnesAutorizado842();
      final espera = Completer<void>();
      arnes.recepcion!.espera = espera;
      await montarRecibir(tester, arnes, 'aut-1');
      await _abrirHoja(tester);
      await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 2);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      espera.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(arnes.recepcion!.llamadas, 1);
      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 2, _l3: 20});
    });

    testWidgets('el pedido se recibió en otro teléfono mientras ella contaba: aviso con salida', (
      tester,
    ) async {
      final arnes = arnesAutorizado842();
      await montarRecibir(tester, arnes, 'aut-1');
      await _menos(tester, _l2);

      final actual = arnes.pedidos.pedidos.single;
      arnes.pedidos.pedidos[0] = pedidoDe(
        id: 'aut-1',
        estado: EstadoDelPedido.recibido,
        fecha: actual.fecha,
        numero: 201,
        recibidoEn: ahoraLocal,
        lineas: [
          for (final l in actual.lineas)
            LineaDelPedido(
              id: l.id,
              productoId: l.productoId,
              cantidad: l.cantidad,
              cantidadRecibida: l.cantidad,
            ),
        ],
      );
      arnes.pedidos.cambiar();
      await tester.pumpAndSettle();

      // Ya figura recibido: la pantalla muestra lo recibido y no ofrece contar de nuevo.
      expect(find.byKey(_cta), findsNothing, reason: 'no queda nada para confirmar');
      expect(find.byKey(const Key('recibido_cantidad_aut-1-l2')), findsNothing);
      expect(_t('4 de 4'), findsOneWidget);
      expect(_t('2 de 2'), findsOneWidget);
    });

    testWidgets('el coordinador lo cancela mientras ella cuenta: no deja confirmar', (
      tester,
    ) async {
      final arnes = arnesAutorizado842();
      await montarRecibir(tester, arnes, 'aut-1');

      arnes.pedidos.pedidos[0] = pedidoDe(
        id: 'aut-1',
        estado: EstadoDelPedido.cancelado,
        fecha: DateTime(2026, 10, 15, 12),
        numero: 201,
      );
      arnes.pedidos.cambiar();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recibido_ya_no')), findsOneWidget);
      expect(find.byKey(_cta), findsNothing);
    });
  });

  group('Líneas que el coordinador redujo o dejó en cero', () {
    final reducido = autorizadoDe(
      lineas: const [
        LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4, cantidadAutorizada: 2),
        LineaDelPedido(id: _l2, productoId: 'p-hijos', cantidad: 2),
        LineaDelPedido(id: _l3, productoId: 'p-vida', cantidad: 20),
      ],
    );

    testWidgets('el detalle dice lo autorizado y lo pedido; la cuenta arranca en lo autorizado', (
      tester,
    ) async {
      final arnes = arnesAutorizado842(pedidos: [reducido]);
      await montarDetalle(tester, arnes, 'aut-1');
      expect(_t('× 2 (pediste 4)'), findsOneWidget);
      expect(_t('Autorizado · 24 productos'), findsOneWidget);

      await _abrirHoja(tester);
      expect(_cantidad(tester, _l1), '2');
      expect(_t('Autorizaron 2'), findsWidgets);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l1'))).onPressed,
        isNull,
      );

      await _abrirHoja(tester);
      expect(
        _t(
          'Se suman 24 productos a tu stock. Después no se cambia: si contaste mal, avisale a tu coordinador.',
        ),
        findsOneWidget,
      );
      await _confirmarEnLaHoja(tester);
      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 2, _l2: 2, _l3: 20});
    });

    testWidgets('con una línea autorizada en 0 se confirma el resto y la línea queda en 0', (
      tester,
    ) async {
      final arnes = arnesAutorizado842(
        pedidos: [
          autorizadoDe(
            lineas: const [
              LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4, cantidadAutorizada: 0),
              LineaDelPedido(id: _l2, productoId: 'p-hijos', cantidad: 2),
              LineaDelPedido(id: _l3, productoId: 'p-vida', cantidad: 20),
            ],
          ),
        ],
      );
      await montarRecibir(tester, arnes, 'aut-1');

      expect(tester.takeException(), isNull);
      expect(_cantidad(tester, _l1), '0');
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l1'))).onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_menos_$_l1'))).onPressed,
        isNull,
      );
      expect(_t('22 de 22'), findsOneWidget);
      expect(find.textContaining('Falta'), findsNothing, reason: 'no falta nada de lo autorizado');

      await _abrirHoja(tester);
      await _confirmarEnLaHoja(tester);
      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 0, _l2: 2, _l3: 20});
    });
  });

  group('Casos límite de «Mis pedidos»', () {
    testWidgets('un autorizado que se recibe desde otro teléfono sale de la fila sin recargar', (
      tester,
    ) async {
      final arnes = arnesAutorizado842();
      await montarMisPedidos(tester, arnes);
      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsOneWidget);

      arnes.pedidos.pedidos[0] = pedidoDe(
        id: 'aut-1',
        estado: EstadoDelPedido.recibido,
        fecha: DateTime(2026, 10, 15, 12),
        numero: 201,
        recibidoEn: ahoraLocal,
      );
      arnes.pedidos.cambiar();
      await tester.pumpAndSettle();

      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsNothing);
      expect(_t('Recibido'), findsWidgets);
    });

    testWidgets('muchos pedidos autorizados: cada fila pide confirmar y la lista no desborda', (
      tester,
    ) async {
      final lista = [
        for (var i = 0; i < 40; i++)
          autorizadoDe(id: 'a$i').copiarConFecha842(DateTime(2026, 10, 1 + i % 28, 12)),
      ];
      await montarMisPedidos(
        tester,
        arnesAutorizado842(pedidos: lista),
        tamano: const Size(360, 640),
        escala: 2,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('pedido_a0')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('pedidos_filtro_autorizados')));
      expect(find.byKey(const Key('pedido_a0')), findsOneWidget);
    });

    testWidgets(
      'un pedido autorizado sin el flujo disponible no ofrece confirmar y no queda trabado',
      (tester) async {
        final p = PedidosFalsos([autorizadoDe()]);
        await montarMisPedidos(tester, ArnesDePedidos(pedidos: p));
        await tocar(tester, find.byKey(const Key('pedido_aut-1')), cuadros: 8);

        expect(_t('Autorizado · 26 productos'), findsOneWidget);
        expect(_t('Confirmar lo recibido'), findsNothing);
        expect(
          _t(
            'Cuando te lleguen, contalos y confirmá lo que recibiste. Recién ahí se suman a tu stock.',
          ),
          findsNothing,
          reason: 'sin flujo no se promete algo que no se puede hacer',
        );
      },
    );
  });

  group('Textos largos con las fuentes reales', () {
    final nombreLargo =
        'Colección completa de los mejores libros para la salud de toda la familia ' * 2;

    for (final escala in [1.0, 2.0]) {
      testWidgets(
        'cuenta de 6 líneas de 9.999 con nombres de ${nombreLargo.length} letras a 360×640 $escala×',
        (tester) async {
          await cargarFuentes37(tester);
          final arnes = ArnesDePedidos(
            armado: ArmadoFalso(nombres: {for (var i = 0; i < 6; i++) 'p$i': '$nombreLargo $i'}),
            pedidos: PedidosFalsos([
              autorizadoDe(
                lineas: [
                  for (var i = 0; i < 6; i++)
                    LineaDelPedido(id: 'aut-1-l$i', productoId: 'p$i', cantidad: 9999),
                ],
              ),
            ]),
          );
          final recepcion = RecepcionFalsa(arnes.pedidos);
          final conFlujo = ArnesDePedidos(
            armado: arnes.armado,
            pedidos: arnes.pedidos,
            recepcion: recepcion,
          );
          await montarRecibir(
            tester,
            conFlujo,
            'aut-1',
            tamano: const Size(360, 640),
            escala: escala,
          );

          expect(tester.takeException(), isNull);
          expect(_t('Autorizaron 9999'), findsWidgets);

          // La cantidad no se parte en dos renglones.
          final alto = tester.getSize(find.byKey(const Key('recibido_cantidad_aut-1-l0'))).height;
          expect(alto, lessThan(60 * escala), reason: '«9999» partido en dos renglones');
          await _abrirHoja(tester);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      '«Mis pedidos»: «15/10 · \$ 11.840» no se parte entre el signo y el monto a 360 dp',
      (tester) async {
        await cargarFuentes37(tester);
        await montarMisPedidos(tester, arnesAutorizado842(), tamano: const Size(360, 640));

        final f = find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().startsWith('15/10 ·'),
        );
        final parrafo = tester.renderObject<RenderParagraph>(f.first);
        final texto = parrafo.text.toPlainText();
        final i = texto.indexOf(r'$');
        double arriba(int desde) => parrafo
            .getBoxesForSelection(TextSelection(baseOffset: desde, extentOffset: desde + 1))
            .first
            .top;

        expect(arriba(i), arriba(i + 2), reason: '«\$» y «11.840» en renglones distintos');
      },
    );
  });

  group('Dominio', () {
    test('qué estados se confirman y cuáles cuentan como «Autorizados»', () {
      const confirman = {EstadoDelPedido.autorizado, EstadoDelPedido.despachado};
      for (final e in EstadoDelPedido.values) {
        expect(e.sePuedeConfirmarLoRecibido, confirman.contains(e), reason: '$e');
        expect(e.estaAutorizado, confirman.contains(e), reason: '$e');
      }
    });
  });
}

extension on Pedido {
  Pedido copiarDespachadoEn842(DateTime d) => Pedido(
    id: id,
    colportorId: colportorId,
    estado: estado,
    lineas: lineas,
    fecha: fecha,
    montoCentavos: montoCentavos,
    excedeLimite: excedeLimite,
    montoAutorizadoCentavos: montoAutorizadoCentavos,
    numero: numero,
    despachadoEn: d,
    auditoria: auditoria,
  );

  Pedido copiarConFecha842(DateTime f) => Pedido(
    id: id,
    colportorId: colportorId,
    estado: estado,
    lineas: lineas,
    fecha: f,
    montoCentavos: montoCentavos,
    excedeLimite: excedeLimite,
    montoAutorizadoCentavos: montoAutorizadoCentavos,
    numero: numero,
    auditoria: auditoria,
  );
}
