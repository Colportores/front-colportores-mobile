// Seguimiento de #796 (HU-STK-009, #805; decisiones del 01/12):
// - 37C·02 y 37C·06: «Despachado el 18/10 · N productos» y «Recibido <día> 14:40» con la fecha real, aunque la
//   confirmación haya subido días después (backend-supabase 0216);
// - la confirmación que el servidor rechazó (`RC001` a `RC004`, `42501`): «No se pudo confirmar» con la causa
//   y qué hacer, en «Mis pedidos», en el detalle y en Mi Cuenta. El canvas no dibuja este estado: reusa las
//   piezas de «No se envió» (#748).
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/presentation/textos_pedidos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/cuenta_arnes.dart' show montarCuenta;
import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

Pedido _rechazado({
  String id = 'ped-1',
  CausaDelRechazoAlConfirmar causa = CausaDelRechazoAlConfirmar.horaNoValida,
  List<LineaDelPedido>? lineas,
}) => pedidoDe(
  id: id,
  estado: EstadoDelPedido.noSePudoConfirmar,
  rechazoAlConfirmar: causa,
  fecha: DateTime(2026, 11, 20, 9, 30),
  numero: 200,
  recibidoEn: DateTime(2026, 11, 21, 14, 40),
  lineas:
      lineas ??
      [
        const LineaDelPedido(id: 'l1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
        const LineaDelPedido(id: 'l2', productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 1),
      ],
);

void main() {
  group('37C·02 · la fecha real de despacho', () {
    testWidgets('con despachado_en dice «Despachado el 18/10 · 26 productos», como el canvas', (
      tester,
    ) async {
      final p = pedidoDe(
        id: 'd',
        estado: EstadoDelPedido.despachado,
        fecha: DateTime(2026, 10, 15, 12),
        numero: 200,
        despachadoEn: DateTime(2026, 10, 18, 9),
        lineas: lineasDespachadas('d', [4, 2, 20]),
      );
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([p])), 'd');
      expect(_t('Despachado el 18/10 · 26 productos'), findsOneWidget);
    });

    testWidgets('sin la fecha (un pedido de antes), dice lo que sabe, sin inventarla', (
      tester,
    ) async {
      final p = pedidoDe(
        id: 'd',
        estado: EstadoDelPedido.despachado,
        numero: 200,
        lineas: lineasDespachadas('d', [4, 2, 20]),
      );
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([p])), 'd');
      expect(_t('Despachado · 26 productos'), findsOneWidget);
    });

    testWidgets('un solo producto, en singular', (tester) async {
      final p = pedidoDe(
        id: 'd',
        estado: EstadoDelPedido.despachado,
        numero: 200,
        despachadoEn: DateTime(2026, 11, 2, 9),
        lineas: lineasDespachadas('d', [1]),
      );
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([p])), 'd');
      expect(_t('Despachado el 02/11 · 1 producto'), findsOneWidget);
    });
  });

  group('37C·06 · la hora real de «Recibido»', () {
    Pedido recibido({DateTime? recibidoEn, DateTime? fecha}) => pedidoDe(
      id: 'r',
      estado: EstadoDelPedido.recibido,
      fecha: fecha ?? DateTime(2026, 10, 15, 12),
      numero: 200,
      recibidoEn: recibidoEn,
      lineas: [
        const LineaDelPedido(id: 'r-l1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
      ],
    );

    testWidgets('confirmó hoy a las 14:40: «Recibido hoy 14:40»', (tester) async {
      await montarDetalle(
        tester,
        ArnesDePedidos(
          pedidos: PedidosFalsos([recibido(recibidoEn: DateTime(2026, 11, 23, 14, 40))]),
        ),
        'r',
      );
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
    });

    testWidgets(
      'confirmó sin señal el 18/11 a las 14:40 y subió días después: dice la hora de la confirmación',
      (tester) async {
        final p = pedidoDe(
          id: 'r',
          estado: EstadoDelPedido.recibido,
          numero: 200,
          recibidoEn: DateTime(2026, 11, 18, 14, 40),
          lineas: [
            const LineaDelPedido(
              id: 'r-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
            ),
          ],
        );
        await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([p])), 'r');
        expect(_t('Recibido el 18/11 14:40'), findsOneWidget);
      },
    );

    testWidgets('si el pedido no trae esa hora, queda la de la última actualización', (
      tester,
    ) async {
      await montarDetalle(
        tester,
        ArnesDePedidos(pedidos: PedidosFalsos([recibido(fecha: DateTime(2026, 11, 23, 9, 15))])),
        'r',
      );
      expect(_t('Recibido hoy 09:15'), findsOneWidget);
    });
  });

  group('«No se pudo confirmar» · Mis pedidos', () {
    testWidgets('la tarjeta dice «No se pudo confirmar», no «Recibido», y se lee así', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montarMisPedidos(tester, ArnesDePedidos(pedidos: PedidosFalsos([_rechazado()])));
      expect(_t('No se pudo confirmar'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('pedido_ped-1'))).label,
        startsWith('No se pudo confirmar, 20/11,'),
      );
      manejador.dispose();
    });

    testWidgets('está en «Todos» y no en «Por autorizar», «En camino» ni «Recibidos»', (
      tester,
    ) async {
      await montarMisPedidos(tester, ArnesDePedidos(pedidos: PedidosFalsos([_rechazado()])));
      expect(find.byKey(const Key('pedido_ped-1')), findsOneWidget);
      for (final filtro in ['porAutorizar', 'enCamino', 'recibidos']) {
        await tocar(tester, find.byKey(Key('pedidos_filtro_$filtro')));
        expect(find.byKey(const Key('pedido_ped-1')), findsNothing, reason: filtro);
      }
    });
  });

  group('«No se pudo confirmar» · Detalle', () {
    const textos = {
      CausaDelRechazoAlConfirmar.yaNoEstaDespachado:
          'No se pudo confirmar lo recibido: para el servidor este pedido ya no está despachado (lo pueden '
          'haber cancelado o ya figura recibido). Avisale a tu coordinador.',
      CausaDelRechazoAlConfirmar.faltoContar:
          'No se pudo confirmar lo recibido: faltó contar algún producto del pedido. Avisale a tu coordinador '
          'para confirmarlo juntos.',
      CausaDelRechazoAlConfirmar.masDeLoDespachado:
          'No se pudo confirmar lo recibido: contaste más de lo que despachó la casa editora. Revisá lo que '
          'te llegó y avisale a tu coordinador.',
      CausaDelRechazoAlConfirmar.horaNoValida:
          'No se pudo confirmar lo recibido: la fecha u hora de tu teléfono no coincide con las del pedido. '
          'Revisá que estén bien y avisale a tu coordinador.',
      CausaDelRechazoAlConfirmar.noPermitido:
          'No se pudo confirmar lo recibido: el servidor no dejó confirmar este pedido (por ejemplo, porque '
          'ya estaba confirmado). Avisale a tu coordinador.',
      CausaDelRechazoAlConfirmar.otra:
          'No se pudo confirmar lo recibido: el servidor no lo aceptó. Avisale a tu coordinador.',
    };

    for (final MapEntry(key: causa, value: texto) in textos.entries) {
      testWidgets('con la causa $causa, el aviso la dice y dice qué hacer', (tester) async {
        await montarDetalle(
          tester,
          ArnesDePedidos(pedidos: PedidosFalsos([_rechazado(causa: causa)])),
          'ped-1',
        );
        expect(TextosPedidos.noSePudoConfirmar(causa), texto);
        expect(_t(texto), findsOneWidget);
        expect(texto.toLowerCase(), contains('avisale a tu coordinador'));
        // El estado en la cabecera; sin botones que descarten o repitan.
        expect(_t('No se pudo confirmar'), findsOneWidget);
        expect(find.text('Cancelar pedido'), findsNothing);
        expect(find.text('Confirmar lo recibido'), findsNothing);
        expect(find.text('Armar uno nuevo'), findsNothing);
        expect(find.byKey(const Key('pedidos_boton_principal')), findsNothing);
      });
    }

    testWidgets('sin causa el texto no afirma por qué', (tester) async {
      expect(TextosPedidos.noSePudoConfirmar(null), textos[CausaDelRechazoAlConfirmar.otra]);
    });

    testWidgets('lo que contó queda a la vista: «4 de 4» y «1 de 2»', (tester) async {
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([_rechazado()])), 'ped-1');
      expect(_t('4 de 4'), findsOneWidget);
      expect(_t('1 de 2'), findsOneWidget);
    });

    testWidgets('el aviso es de error y se lee como aviso', (tester) async {
      final manejador = tester.ensureSemantics();
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([_rechazado()])), 'ped-1');
      final aviso = tester.getSemantics(
        find
            .ancestor(
              of: _t(textos[CausaDelRechazoAlConfirmar.horaNoValida]!),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(aviso.label, contains('avisale a tu coordinador'));
      manejador.dispose();
    });

    testWidgets(
      'si el rechazo llega con el detalle abierto, pasa de «Recibido» a «No se pudo confirmar»; y si vuelve '
      'a confirmar, vuelve a «Recibido»',
      (tester) async {
        final recibido = pedidoDe(
          id: 'ped-1',
          estado: EstadoDelPedido.recibido,
          numero: 200,
          recibidoEn: DateTime(2026, 11, 23, 9, 15),
          lineas: const [
            LineaDelPedido(id: 'l1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
          ],
        );
        final arnes = ArnesDePedidos(pedidos: PedidosFalsos([recibido]));
        await montarDetalle(tester, arnes, 'ped-1');
        expect(_t('Recibido hoy 09:15'), findsOneWidget);
        expect(find.textContaining('No se pudo confirmar'), findsNothing);

        arnes.pedidos.pedidos[0] = _rechazado();
        arnes.pedidos.cambiar();
        await tester.pump();
        await tester.pump();
        expect(
          _t(TextosPedidos.noSePudoConfirmar(CausaDelRechazoAlConfirmar.horaNoValida)),
          findsOneWidget,
        );
        expect(find.textContaining('Recibido hoy'), findsNothing);

        arnes.pedidos.pedidos[0] = recibido;
        arnes.pedidos.cambiar();
        await tester.pump();
        await tester.pump();
        expect(_t('Recibido hoy 09:15'), findsOneWidget);
        expect(find.textContaining('No se pudo confirmar'), findsNothing);
      },
    );

    testWidgets('volver atrás y reentrar lo muestra igual', (tester) async {
      await montarMisPedidos(tester, ArnesDePedidos(pedidos: PedidosFalsos([_rechazado()])));
      for (var vuelta = 0; vuelta < 2; vuelta++) {
        await tocar(tester, find.byKey(const Key('pedido_ped-1')), cuadros: 8);
        expect(
          _t(TextosPedidos.noSePudoConfirmar(CausaDelRechazoAlConfirmar.horaNoValida)),
          findsOneWidget,
          reason: 'vuelta $vuelta',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pedido_ped-1')), findsOneWidget, reason: 'vuelta $vuelta');
      }
    });
  });

  group('«No se pudo confirmar» · Mi Cuenta', () {
    Future<void> montar(WidgetTester tester, List<Pedido> pedidos) async {
      final arnes = ArnesDePedidos(pedidos: PedidosFalsos(pedidos));
      await montarCuenta(tester, arnes.cuenta, overrides: arnes.overrides(conCuenta: false));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('el enlace lo cuenta aparte, en singular', (tester) async {
      await montar(tester, [_rechazado()]);
      expect(_t('1 no se pudo confirmar'), findsOneWidget);
    });

    testWidgets('con un pedido por autorizar, uno que no se envió y dos sin confirmar, dice todo', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montar(tester, [
        pedidoDe(id: 'a', numero: 1),
        pedidoDe(id: 'b', estado: EstadoDelPedido.noSeEnvio),
        _rechazado(id: 'c'),
        _rechazado(id: 'd', causa: CausaDelRechazoAlConfirmar.otra),
      ]);
      expect(_t('1 por autorizar · 1 no se envió · 2 no se pudieron confirmar'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('cuenta_mis_pedidos'))).label,
        'Mis pedidos, 1 por autorizar · 1 no se envió · 2 no se pudieron confirmar',
      );
      manejador.dispose();
    });
  });

  group('Datos límite', () {
    for (final (nombre, tamano) in [
      ('360×640', const Size(360, 640)),
      ('320×568', const Size(320, 568)),
    ]) {
      testWidgets('con el texto al 200 % a $nombre, la lista y el detalle no desbordan', (
        tester,
      ) async {
        final arnes = ArnesDePedidos(
          pedidos: PedidosFalsos([
            pedidoDe(
              id: 'r',
              estado: EstadoDelPedido.noSePudoConfirmar,
              rechazoAlConfirmar: CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
              montoCentavos: 987654321,
              numero: 5,
              lineas: [
                for (var i = 0; i < 12; i++)
                  LineaDelPedido(id: 'r-l$i', productoId: 'p$i', cantidad: 3, cantidadRecibida: 2),
              ],
            ),
          ]),
        );
        await montarMisPedidos(tester, arnes, tamano: tamano, escala: 2);
        expect(tester.takeException(), isNull);
        await tocar(tester, find.byKey(const Key('pedido_r')), cuadros: 8);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('ya no está despachado', skipOffstage: false), findsOneWidget);
      });
    }

    testWidgets('una lista larga con pedidos sin confirmar se desplaza y todos se pueden abrir', (
      tester,
    ) async {
      final muchos = [
        for (var i = 0; i < 60; i++)
          _rechazado(id: 'p$i').copiaConFecha(DateTime(2026, 9, 1).add(Duration(days: i))),
      ];
      await montarMisPedidos(tester, ArnesDePedidos(pedidos: PedidosFalsos(muchos)));
      await tester.scrollUntilVisible(
        find.byKey(const Key('pedido_p0')),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('pedidos_lista')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byKey(const Key('pedido_p0')), findsOneWidget);
    });
  });
}

extension on Pedido {
  Pedido copiaConFecha(DateTime fecha) => pedidoDe(
    id: id,
    estado: estado,
    rechazoAlConfirmar: rechazoAlConfirmar,
    fecha: fecha,
    numero: numero,
    lineas: lineas,
  );
}
