// QA de «Confirmar lo recibido» (vista 37C, HU-STK-009, #790): lo que no cubre el test del implementador.
// Accesibilidad por estado (tamaños de toque, etiquetas, contraste, aviso anunciado), tamaños 360x640 y
// 412x915, texto al 200 %, y los casos límite del flujo (cambiar el conteo después de una falla, cerrar la
// hoja por fuera, línea reducida a cero, lista larga con la falla).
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

const _chico = Size(360, 640);
const _grande = Size(412, 915);

ArnesDePedidos _arnes({List<Pedido>? pedidos}) {
  final p = PedidosFalsos(pedidos ?? [despachadoDe()]);
  return ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
}

Future<void> _menos(WidgetTester tester, String linea, [int veces = 1]) async {
  for (var i = 0; i < veces; i++) {
    await tocar(tester, find.byKey(Key('recibido_menos_$linea')), cuadros: 1);
  }
}

Future<void> _abrirLaHoja(WidgetTester tester) => tocar(tester, find.byKey(_cta).last, cuadros: 8);

Future<void> _confirmarEnLaHoja(WidgetTester tester) =>
    tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;

/// Cada pantalla y estado del canvas 37C a un tamaño y una escala de texto dados.
final _estados = <String, Future<void> Function(WidgetTester, Size, double)>{
  '37C·01 mis pedidos': (t, s, e) => montarMisPedidos(t, _arnes(), tamano: s, escala: e),
  '37C·02 detalle despachado': (t, s, e) =>
      montarDetalle(t, _arnes(), 'desp-1', tamano: s, escala: e),
  '37C·03 todo lo despachado': (t, s, e) =>
      montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e),
  '37C·04 llegó menos': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await _menos(t, _l2);
  },
  '37C·05 hoja de confirmar': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await _menos(t, _l2);
    await _abrirLaHoja(t);
  },
  '37C·06 recibido': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await _menos(t, _l2);
    await _abrirLaHoja(t);
    await _confirmarEnLaHoja(t);
    await t.pumpAndSettle();
  },
  '37C·07 sin conexión': (t, s, e) => montarRecibir(
    t,
    _arnes(),
    'desp-1',
    tamano: s,
    escala: e,
    conexion: TipoConexion.sinConexion,
  ),
  '37C·08 error al guardar': (t, s, e) async {
    final arnes = _arnes();
    arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
    await montarRecibir(t, arnes, 'desp-1', tamano: s, escala: e);
    await _abrirLaHoja(t);
    await _confirmarEnLaHoja(t);
    await t.pumpAndSettle();
  },
  'nada recibido (botón apagado)': (t, s, e) async {
    await montarRecibir(t, _arnes(), 'desp-1', tamano: s, escala: e);
    await _menos(t, _l1, 4);
    await _menos(t, _l2, 2);
    await _menos(t, _l3, 20);
  },
};

/// Ningún texto se sale de la pantalla por los costados.
void sinTextoFueraDeLosCostados(WidgetTester tester, double ancho) {
  for (final e in find.byType(RichText).evaluate()) {
    final render = e.renderObject;
    if (render is! RenderBox || !render.attached || !render.hasSize) continue;
    final r = render.localToGlobal(Offset.zero) & render.size;
    expect(r.left, greaterThanOrEqualTo(-0.5), reason: 'texto cortado a la izquierda');
    expect(r.right, lessThanOrEqualTo(ancho + 0.5), reason: 'texto cortado a la derecha');
  }
}

void main() {
  group('Accesibilidad: tamaños de toque, etiquetas y contraste en cada estado', () {
    for (final tamano in [_chico, _grande]) {
      for (final e in _estados.entries) {
        testWidgets('${e.key} a ${tamano.width.toInt()}x${tamano.height.toInt()}', (tester) async {
          final handle = tester.ensureSemantics();
          await e.value(tester, tamano, 1);

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      }
    }
  });

  group('Tamaños: sin overflow ni texto cortado, a 360x640 con el texto al 200 %', () {
    for (final e in _estados.entries) {
      testWidgets(e.key, (tester) async {
        await e.value(tester, _chico, 2);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'RenderFlex overflowed u otro error');
        sinTextoFueraDeLosCostados(tester, _chico.width);
      });
    }

    testWidgets('la hoja de confirmar al 200 % se desplaza y «Confirmar» se alcanza', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1', tamano: _chico, escala: 2);
      await tester.scrollUntilVisible(find.byKey(_cta), 300);
      await _abrirLaHoja(tester);

      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(arnes.recepcion!.llamadas, 1);
    });
  });

  group('Avisos y lector de pantalla', () {
    testWidgets('el aviso de error al guardar se anuncia (liveRegion) y dice qué hacer', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _estados['37C·08 error al guardar']!(tester, const Size(390, 844), 1);

      final aviso = find.byKey(const Key('pedidos_aviso_texto'));
      expect(aviso, findsOneWidget);
      final anunciado = tester
          .widgetList<Semantics>(find.ancestor(of: aviso, matching: find.byType(Semantics)))
          .any((s) => s.properties.liveRegion == true);
      expect(anunciado, isTrue, reason: 'un lector tiene que anunciar el error');
      expect(_t('Reintentar'), findsOneWidget, reason: 'la acción a mano');
      handle.dispose();
    });

    testWidgets(
      'cada línea se lee con el nombre y cuántos llegaron, y los botones tienen etiqueta',
      (tester) async {
        final handle = tester.ensureSemantics();
        await montarRecibir(tester, _arnes(), 'desp-1');
        await _menos(tester, _l2);

        expect(find.bySemanticsLabel('Nuestros Hijos: llegaron 1 de 2'), findsOneWidget);
        expect(find.byTooltip('Quitar uno de Nuestros Hijos recibido'), findsOneWidget);
        expect(find.byTooltip('Sumar uno de Nuestros Hijos recibido'), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets('la hoja de confirmar tiene un título de encabezado', (tester) async {
      final handle = tester.ensureSemantics();
      await _estados['37C·05 hoja de confirmar']!(tester, const Size(390, 844), 1);

      expect(find.bySemanticsLabel('¿Confirmar lo recibido?'), findsWidgets);
      handle.dispose();
    });
  });

  group('Casos límite del flujo', () {
    testWidgets('tras una falla, cambiar el conteo y reintentar guarda el conteo nuevo', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();
      expect(_t('Reintentar'), findsOneWidget);

      await _menos(tester, _l3, 3);
      await _abrirLaHoja(tester);
      expect(
        _t(
          'Se suman 23 productos a tu stock. Después no se cambia: si contaste mal, avisale a tu coordinador.',
        ),
        findsOneWidget,
      );
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 2);
      expect(arnes.recepcion!.confirmadas.last.recibidoPorLinea[_l3], 17);
      expect(arnes.recepcion!.confirmadas.last.recibidoPorLinea[_l2], 2);
      expect(find.textContaining('Sumamos 23 a tu stock.'), findsOneWidget);
      expect(find.textContaining('No pudimos guardar'), findsNothing);
    });

    testWidgets('dos fallas seguidas: el aviso es uno solo y el botón sigue habilitado', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.fallas
        ..add(const FailureRecepcionNoGuardada())
        ..add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      for (var i = 0; i < 2; i++) {
        await _abrirLaHoja(tester);
        await _confirmarEnLaHoja(tester);
        await tester.pumpAndSettle();
      }

      expect(arnes.recepcion!.llamadas, 2);
      expect(find.textContaining('No pudimos guardar'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
      expect(_t('Guardando…'), findsNothing);
    });

    testWidgets('cerrar la hoja por fuera (tocar el fondo) no guarda y deja el conteo', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);

      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(arnes.recepcion!.llamadas, 0);
      expect(_cantidad(tester, _l2), '1');
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
    });

    testWidgets('el botón «atrás» del sistema cierra la hoja sin guardar ni salir de la pantalla', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recibido_hoja')), findsNothing);
      expect(_t('¿Qué te llegó?'), findsOneWidget);
      expect(arnes.recepcion!.llamadas, 0);
    });

    testWidgets(
      'una línea que el coordinador redujo a cero no se puede tocar y el resto se confirma',
      (tester) async {
        final lineas = [
          const LineaDelPedido(
            id: 'desp-1-l1',
            productoId: 'p-salud',
            cantidad: 4,
            cantidadAutorizada: 0,
          ),
          const LineaDelPedido(id: 'desp-1-l2', productoId: 'p-hijos', cantidad: 2),
        ];
        final arnes = _arnes(pedidos: [despachadoDe(lineas: lineas)]);
        await montarRecibir(tester, arnes, 'desp-1');

        expect(_cantidad(tester, _l1), '0');
        expect(
          tester.widget<IconButton>(find.byKey(const Key('recibido_menos_$_l1'))).onPressed,
          isNull,
        );
        expect(
          tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l1'))).onPressed,
          isNull,
        );
        expect(_t('2 de 2'), findsOneWidget);
        await _abrirLaHoja(tester);
        await _confirmarEnLaHoja(tester);
        await tester.pumpAndSettle();
        expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 0, _l2: 2});
      },
    );

    testWidgets('una línea de 999 al 200 % a 360x640 no desborda y se confirma', (tester) async {
      final lineas = [
        const LineaDelPedido(id: 'desp-1-l1', productoId: 'p-salud', cantidad: 999),
        const LineaDelPedido(id: 'desp-1-l2', productoId: 'p-hijos', cantidad: 2),
      ];
      final arnes = _arnes(pedidos: [despachadoDe(lineas: lineas)]);
      await montarRecibir(tester, arnes, 'desp-1', tamano: _chico, escala: 2);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'RenderFlex overflowed');
      sinTextoFueraDeLosCostados(tester, _chico.width);
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();
      expect(arnes.recepcion!.llamadas, 1);
    });

    testWidgets(
      'un pedido sin líneas no se puede confirmar: botón apagado y la nota dice por qué',
      (tester) async {
        final arnes = _arnes(pedidos: [despachadoDe(lineas: const [])]);
        await montarRecibir(tester, arnes, 'desp-1');

        expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNull);
        expect(find.byKey(const Key('recibido_nada_llego')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('reentrar tras una falla arranca limpio: sin aviso viejo y con lo despachado', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      await _menos(tester, _l3, 5);
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos guardar'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('abrir_recibir')));
      await tester.pumpAndSettle();

      expect(find.textContaining('No pudimos guardar'), findsNothing);
      expect(_cantidad(tester, _l3), '20');
      expect(_t('Confirmar lo recibido'), findsOneWidget);
    });

    testWidgets('el aviso de error queda a la vista aunque la lista sea larga y se haya bajado', (
      tester,
    ) async {
      final lineas = lineasDespachadas('desp-1', List.filled(30, 3));
      final arnes = _arnes(pedidos: [despachadoDe(lineas: lineas)]);
      arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'desp-1');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
      await tester.pumpAndSettle();

      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      await tester.pumpAndSettle();

      final aviso = find.byKey(const Key('pedidos_aviso_texto'));
      expect(aviso, findsOneWidget);
      final y = tester.getRect(aviso).bottom;
      expect(y, greaterThan(0), reason: 'el aviso de error quedó arriba, fuera de la pantalla');
      // skip: QA #790 — con la lista larga y bajada, el aviso de error al guardar queda arriba, fuera de
      // la pantalla; solo se ve que el botón dice «Reintentar» (el lector sí lo anuncia, es liveRegion).
    }, skip: true);

    testWidgets('mientras guarda, volver y confirmar de nuevo no duplica el guardado', (
      tester,
    ) async {
      final arnes = _arnes();
      final espera = Completer<void>();
      arnes.recepcion!.espera = espera;
      await montarRecibir(tester, arnes, 'desp-1');
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);

      await tester.tap(find.byKey(_cta), warnIfMissed: false);
      await tester.pump();
      espera.complete();
      await tester.pumpAndSettle();

      expect(arnes.recepcion!.llamadas, 1);
    });
  });

  group('Privacidad', () {
    test('lo que se confirma no vuelca ids ni cantidades en toString', () {
      final recepcion = RecepcionDelPedido(
        pedidoId: 'ped-secreto',
        colportorId: 'col-secreto',
        recibidoPorLinea: const {'linea-secreta': 3},
      );
      final texto = '$recepcion ${const FailureRecepcionNoGuardada(causa: 'StateError')}';

      expect(texto, isNot(contains('secreto')));
      expect(texto, isNot(contains('linea-secreta')));
    });
  });
}
