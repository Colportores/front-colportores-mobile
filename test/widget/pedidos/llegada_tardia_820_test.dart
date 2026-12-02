// «Falta llegar: N» y confirmar lo que llegó después (vista 37C reusada, HU-STK-009, #820, decisión de
// Cristian del 02/12, «Llegó tarde»): el detalle del pedido recibido con diferencia en espera o descontada, la
// pantalla de contar solo esa diferencia y sus casos límite (doble toque, falla a mitad, dos confirmaciones
// seguidas, volver y reentrar, texto al 200 %, sin conexión).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/llegada_tardia_del_pedido_repository.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _l1 = 'rec-1-l1';
const _l2 = 'rec-1-l2';
const _l3 = 'rec-1-l3';
const _confirmarDelDetalle = Key('pedido_confirmar_lo_que_llego');
const _hojaConfirmar = Key('recibido_hoja_confirmar');

ArnesDePedidos _arnes([Pedido? pedido, bool cableado = true]) {
  final pedidos = PedidosFalsos([pedido ?? recibidoConFaltaDe()]);
  return ArnesDePedidos(
    pedidos: pedidos,
    llegadaTardia: cableado ? LlegadaTardiaFalsa(pedidos) : null,
  );
}

Future<void> _confirmarDesdeLaHoja(WidgetTester tester) async {
  await tocar(tester, find.text('Confirmar lo que llegó').last, cuadros: 8);
  await tocar(tester, find.byKey(_hojaConfirmar), cuadros: 8);
  await tester.pumpAndSettle();
}

void main() {
  group('el detalle del pedido recibido', () {
    testWidgets('dice «Falta llegar: N» y ofrece confirmar lo que llegó', (tester) async {
      await montarDetalle(tester, _arnes(), 'rec-1');

      expect(_t('Falta llegar: 2'), findsOneWidget);
      // Cada línea con algo por llegar lo dice; la que llegó entera, no.
      expect(find.byKey(const Key('pedido_recibido_p-hijos')), findsOneWidget);
      expect(_t('1 de 2 · Falta llegar: 1'), findsOneWidget);
      expect(_t('4 de 4'), findsOneWidget);
      expect(find.byKey(_confirmarDelDetalle), findsOneWidget);
    });

    testWidgets('sin que el teléfono sepa confirmarlo, el pedido queda de solo lectura', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(null, false), 'rec-1');

      expect(_t('Falta llegar: 2'), findsOneWidget);
      expect(find.byKey(_confirmarDelDetalle), findsNothing);
    });

    testWidgets('un recibido al que no le falta nada no dice ni ofrece nada', (tester) async {
      await montarDetalle(tester, _arnes(recibidoConFaltaDe(faltan: const [0, 0, 0])), 'rec-1');

      expect(find.byKey(const Key('pedido_falta_llegar')), findsNothing);
      expect(find.byKey(_confirmarDelDetalle), findsNothing);
    });

    testWidgets('el botón abre la pantalla de contar solo lo que faltaba', (tester) async {
      await montarDetalle(tester, _arnes(), 'rec-1');
      await tocar(tester, find.byKey(_confirmarDelDetalle), cuadros: 8);

      expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
      // Solo las dos líneas con algo por llegar, arrancando en lo que faltaba.
      expect(find.byKey(const Key('recibido_cantidad_$_l1')), findsNothing);
      expect(find.byKey(const Key('recibido_cantidad_$_l2')), findsOneWidget);
      expect(find.byKey(const Key('recibido_cantidad_$_l3')), findsOneWidget);
      expect(_t('Faltaba llegar 1'), findsNWidgets(2));
      expect(_t('2 de 2'), findsOneWidget);
    });
  });

  group('contar lo que llegó', () {
    testWidgets('llegó todo lo que faltaba: se suma, el pedido queda sin nada por llegar', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'rec-1');

      expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
      await _confirmarDesdeLaHoja(tester);

      final llegada = arnes.llegadaTardia!.confirmadas.single;
      expect(llegada.llegoPorLinea, {_l2: 1, _l3: 1});
      expect(_t('Sumamos 2 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
    });

    testWidgets('puede ser parcial: llega 1 de 2 y el aviso dice lo que sigue faltando', (
      tester,
    ) async {
      final pedido = recibidoConFaltaDe(faltan: const [0, 2, 0]);
      final arnes = _arnes(pedido);
      await montarRecibir(tester, arnes, 'rec-1');

      expect(_t('2 de 2'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l2')));
      expect(_t('1 de 2'), findsOneWidget);
      expect(find.byKey(const Key('recibido_sigue_faltando')), findsOneWidget);
      expect(find.textContaining('Sigue faltando 1 de Nuestros Hijos'), findsOneWidget);
      await _confirmarDesdeLaHoja(tester);

      expect(arnes.llegadaTardia!.confirmadas.single.llegoPorLinea, {_l2: 1});
      expect(_t('Sumamos 1 a tu stock. Todavía falta llegar: 1.'), findsOneWidget);
    });

    testWidgets('con todo en cero no se confirma: el botón queda apagado con la nota', (
      tester,
    ) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'rec-1');

      await tocar(tester, find.byKey(const Key('recibido_menos_$_l2')));
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')));

      expect(find.byKey(const Key('recibido_nada_llego')), findsOneWidget);
      await tocar(tester, find.text('Confirmar lo que llegó').last, cuadros: 8);
      expect(find.byKey(_hojaConfirmar), findsNothing);
      expect(arnes.llegadaTardia!.llamadas, 0);
    });

    testWidgets('no se cuenta más de lo que faltaba', (tester) async {
      await montarRecibir(tester, _arnes(), 'rec-1');

      final mas = tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l2')));
      expect(mas.onPressed, isNull);
    });

    testWidgets('un segundo toque en «Confirmar» no confirma dos veces', (tester) async {
      final arnes = _arnes();
      arnes.llegadaTardia!.espera = Completer<void>();
      await montarRecibir(tester, arnes, 'rec-1');

      await tocar(tester, find.text('Confirmar lo que llegó').last, cuadros: 8);
      await tocar(tester, find.byKey(_hojaConfirmar), cuadros: 4);
      // Guardando: el botón del pie está ocupado y no hay otra hoja que abrir.
      expect(_t('Guardando…'), findsOneWidget);
      await tester.tap(find.text('Guardando…'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(_hojaConfirmar), findsNothing);

      arnes.llegadaTardia!.espera!.complete();
      await tester.pumpAndSettle();
      expect(arnes.llegadaTardia!.llamadas, 1);
    });

    testWidgets('si falla a mitad, el botón vuelve a habilitarse con el mismo conteo', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.llegadaTardia!.fallas.add(const FailureRecepcionNoGuardada());
      await montarRecibir(tester, arnes, 'rec-1');

      await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')));
      await _confirmarDesdeLaHoja(tester);

      expect(find.textContaining('Tu stock no cambió'), findsOneWidget);
      expect(_t('Guardando…'), findsNothing);
      expect(find.byKey(const Key('recibido_cantidad_$_l3')), findsOneWidget);
      expect(_t('0'), findsOneWidget);
      // Reintentar guarda lo mismo.
      await tocar(tester, find.text('Reintentar').last, cuadros: 8);
      await tocar(tester, find.byKey(_hojaConfirmar), cuadros: 8);
      await tester.pumpAndSettle();
      expect(arnes.llegadaTardia!.confirmadas.length, 2);
      expect(arnes.llegadaTardia!.confirmadas.last.llegoPorLinea, {_l2: 1, _l3: 0});
    });

    testWidgets('una excepción del guardado tampoco deja el botón trabado', (tester) async {
      final pedidos = PedidosFalsos([recibidoConFaltaDe()]);
      final repo = _QueLanza(pedidos);
      final arnes = ArnesDePedidos(pedidos: pedidos, llegadaTardia: repo);
      await montarRecibir(tester, arnes, 'rec-1');

      await _confirmarDesdeLaHoja(tester);

      expect(find.textContaining('Tu stock no cambió'), findsOneWidget);
      expect(_t('Guardando…'), findsNothing);
    });

    testWidgets('sin conexión avisa que se suma ya y sube cuando vuelva', (tester) async {
      await montarRecibir(tester, _arnes(), 'rec-1', conexion: TipoConexion.sinConexion);

      expect(find.textContaining('Sin conexión.'), findsOneWidget);
      expect(find.byKey(const Key('recibido_cantidad_$_l2')), findsOneWidget);
    });

    testWidgets('dos confirmaciones seguidas: la segunda solo por lo que todavía faltaba', (
      tester,
    ) async {
      final pedido = recibidoConFaltaDe(faltan: const [0, 2, 0]);
      final arnes = _arnes(pedido);
      await montarRecibir(tester, arnes, 'rec-1');
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l2')));
      await _confirmarDesdeLaHoja(tester);
      expect(_t('Sumamos 1 a tu stock. Todavía falta llegar: 1.'), findsOneWidget);

      // Vuelve atrás y reentra: ahora solo falta 1.
      await tocar(tester, find.byKey(const Key('pedidos_volver')));
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const Key('abrir_recibir')), cuadros: 8);
      await tester.pumpAndSettle();
      expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
      expect(_t('1 de 1'), findsOneWidget);
      await _confirmarDesdeLaHoja(tester);

      expect(arnes.llegadaTardia!.confirmadas.map((c) => c.llegoPorLinea), [
        {_l2: 1},
        {_l2: 1},
      ]);
      expect(_t('Sumamos 1 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
    });

    testWidgets('no vuelve atrás: confirmado, la pantalla ya no deja contar', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'rec-1');
      await _confirmarDesdeLaHoja(tester);

      expect(find.byKey(const Key('recibido_mas_$_l2')), findsNothing);
      expect(find.byKey(const Key('recibido_menos_$_l2')), findsNothing);
    });

    testWidgets('reentrar sin confirmar vuelve a empezar de lo que faltaba', (tester) async {
      final arnes = _arnes();
      await montarRecibir(tester, arnes, 'rec-1');
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')));
      expect(_t('0'), findsOneWidget);

      await tocar(tester, find.byKey(const Key('pedidos_volver')));
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const Key('abrir_recibir')), cuadros: 8);
      await tester.pumpAndSettle();

      expect(arnes.llegadaTardia!.llamadas, 0);
      expect(_t('2 de 2'), findsOneWidget);
    });

    testWidgets('si mientras cuenta baja que ya llegó todo, confirmar no manda nada', (
      tester,
    ) async {
      final pedidos = PedidosFalsos([recibidoConFaltaDe()]);
      final arnes = ArnesDePedidos(pedidos: pedidos, llegadaTardia: LlegadaTardiaFalsa(pedidos));
      await montarRecibir(tester, arnes, 'rec-1');
      await tocar(tester, find.text('Confirmar lo que llegó').last, cuadros: 8);
      pedidos.pedidos[0] = recibidoConFaltaDe(faltan: const [0, 0, 0]);
      pedidos.cambiar();
      await tester.pump(const Duration(milliseconds: 50));
      await tocar(tester, find.byKey(_hojaConfirmar), cuadros: 8);
      await tester.pumpAndSettle();

      expect(arnes.llegadaTardia!.llamadas, 0);
    });

    testWidgets('lista larga y textos largos al 200 % se leen sin cortarse', (tester) async {
      const cantidades = [30, 12, 8, 5, 40, 3];
      const nombres = {
        'p-salud': 'Un título larguísimo de un libro de salud y hogar para toda la familia',
        'p-hijos': 'Nuestros Hijos',
        'p-vida': 'Vida Feliz',
        'p-nsalud': 'Nuestra Salud',
        'p-camino': 'El camino a Cristo',
      };
      final pedido = pedidoDe(
        id: 'rec-1',
        estado: EstadoDelPedido.recibido,
        numero: 201,
        lineas: [
          for (var i = 0; i < cantidades.length; i++)
            LineaDelPedido(
              id: 'rec-1-l${i + 1}',
              productoId: const [
                'p-salud',
                'p-hijos',
                'p-vida',
                'p-nsalud',
                'p-camino',
                'p-salud',
              ][i],
              cantidad: cantidades[i],
              cantidadRecibida: cantidades[i] - 1,
              faltaLlegar: 1,
            ),
        ],
      );
      final pedidos = PedidosFalsos([pedido]);
      final arnes = ArnesDePedidos(
        armado: ArmadoFalso(nombres: nombres),
        pedidos: pedidos,
        llegadaTardia: LlegadaTardiaFalsa(pedidos),
      );
      await montarRecibir(tester, arnes, 'rec-1', escala: 2);

      expect(tester.takeException(), isNull);
      expect(find.text('Confirmar lo que llegó'), findsOneWidget);
    });
  });
}

/// Un repositorio que lanza una excepción que no es una [Failure].
base class _QueLanza extends LlegadaTardiaFalsa {
  _QueLanza(super.pedidos);

  @override
  Future<Either<Failure, Pedido>> confirmar(
    LlegadaTardiaDelPedido llegada, {
    required DateTime ahora,
  }) async => throw StateError('se cayó');
}
