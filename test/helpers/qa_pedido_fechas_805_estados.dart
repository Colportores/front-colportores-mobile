// Los estados de #805 para el QA (37C·02 con fecha real, 37C·06 con hora real y «No se pudo confirmar», que el
// canvas 37 no dibuja: se compara con las piezas vecinas, 37B·01 y 37B·03, y con «No se envió» de #748). Los
// usan las guías de accesibilidad y las capturas.
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cuenta_arnes.dart' show montarCuenta;
import 'pedidos_arnes.dart';
import 'pedidos_falsos.dart';

typedef MontarEstado805 = Future<void> Function(WidgetTester t, Size tamano, double escala);

const telefonoChico805 = Size(360, 640);
const telefonoGrande805 = Size(412, 915);

Pedido sinConfirmar805({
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
        const LineaDelPedido(id: 'l3', productoId: 'p-vida', cantidad: 20, cantidadRecibida: 20),
      ],
);

Pedido _despachado805() => pedidoDe(
  id: 'd',
  estado: EstadoDelPedido.despachado,
  fecha: DateTime(2026, 10, 15, 12),
  numero: 200,
  despachadoEn: DateTime(2026, 10, 18, 9),
  lineas: lineasDespachadas('d', [4, 2, 20]),
);

Pedido _recibido805({DateTime? recibidoEn}) => pedidoDe(
  id: 'r',
  estado: EstadoDelPedido.recibido,
  fecha: DateTime(2026, 10, 15, 12),
  numero: 200,
  recibidoEn: recibidoEn ?? DateTime(2026, 11, 23, 8, 15),
  lineas: const [
    LineaDelPedido(id: 'r1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
    LineaDelPedido(id: 'r2', productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 1),
    LineaDelPedido(id: 'r3', productoId: 'p-vida', cantidad: 20, cantidadRecibida: 20),
  ],
);

Future<void> _cuenta(WidgetTester t, List<Pedido> pedidos, Size s, double e) async {
  final arnes = ArnesDePedidos(pedidos: PedidosFalsos(pedidos));
  await montarCuenta(
    t,
    arnes.cuenta,
    tamano: s,
    escala: e,
    overrides: arnes.overrides(conCuenta: false),
  );
  await t.pump();
  await t.pump();
  final fila = find.byKey(const Key('cuenta_mis_pedidos'));
  await t.ensureVisible(fila);
  await t.pump();
}

/// Cada estado de #805, con el nombre que lleva en la prueba y en la captura.
final Map<String, MontarEstado805> estados805 = {
  '805 lista mezclada': (t, s, e) => montarMisPedidos(
    t,
    ArnesDePedidos(
      pedidos: PedidosFalsos([
        sinConfirmar805(),
        _despachado805(),
        _recibido805(),
        pedidoDe(id: 'a', numero: 5, fecha: DateTime(2026, 11, 22, 9)),
      ]),
    ),
    tamano: s,
    escala: e,
  ),
  '805 lista solo sin confirmar': (t, s, e) => montarMisPedidos(
    t,
    ArnesDePedidos(pedidos: PedidosFalsos([sinConfirmar805()])),
    tamano: s,
    escala: e,
  ),
  '805 detalle despachado con fecha': (t, s, e) => montarDetalle(
    t,
    ArnesDePedidos(pedidos: PedidosFalsos([_despachado805()])),
    'd',
    tamano: s,
    escala: e,
  ),
  '805 detalle recibido con hora': (t, s, e) => montarDetalle(
    t,
    ArnesDePedidos(pedidos: PedidosFalsos([_recibido805()]), verMiStock: (_) {}),
    'r',
    tamano: s,
    escala: e,
  ),
  '805 detalle recibido otro día': (t, s, e) => montarDetalle(
    t,
    ArnesDePedidos(
      pedidos: PedidosFalsos([_recibido805(recibidoEn: DateTime(2026, 10, 18, 14, 40))]),
      verMiStock: (_) {},
    ),
    'r',
    tamano: s,
    escala: e,
  ),
  for (final causa in CausaDelRechazoAlConfirmar.values)
    '805 detalle sin confirmar ${causa.name}': (t, s, e) => montarDetalle(
      t,
      ArnesDePedidos(pedidos: PedidosFalsos([sinConfirmar805(causa: causa)])),
      'ped-1',
      tamano: s,
      escala: e,
    ),
  '805 detalle sin confirmar diez líneas': (t, s, e) => montarDetalle(
    t,
    ArnesDePedidos(
      pedidos: PedidosFalsos([
        sinConfirmar805(
          causa: CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
          lineas: [
            for (var i = 0; i < 10; i++)
              LineaDelPedido(
                id: 'l$i',
                productoId: i < 3 ? ['p-salud', 'p-hijos', 'p-vida'][i] : 'p-extra-$i',
                cantidad: 100 + i,
                cantidadRecibida: 99 + i,
              ),
          ],
        ),
      ]),
    ),
    'ped-1',
    tamano: s,
    escala: e,
  ),
  '805 Mi Cuenta con uno sin confirmar': (t, s, e) => _cuenta(t, [sinConfirmar805()], s, e),
  '805 Mi Cuenta con los tres avisos': (t, s, e) => _cuenta(
    t,
    [
      pedidoDe(id: 'a'),
      sinConfirmar805(id: 'b'),
      sinConfirmar805(id: 'c'),
      pedidoDe(
        id: 'd',
        estado: EstadoDelPedido.noSeEnvio,
        rechazoAlEnviar: CausaDelRechazoAlEnviar.otra,
      ),
    ],
    s,
    e,
  ),
};
