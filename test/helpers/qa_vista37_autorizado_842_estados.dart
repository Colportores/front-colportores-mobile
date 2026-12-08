// Los estados de «Mis pedidos» y «Confirmar lo recibido» desde un pedido Autorizado para el QA de #842
// (vista 37C·01 a 37C·08 y el «enviado» de 37A·05), montados a un tamaño y a una escala de texto dados.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pedidos_arnes.dart';
import 'pedidos_falsos.dart';
import 'qa_pedido_fechas_805_estados.dart' show sinConfirmar805;
import 'qa_vista37_387_estados.dart' show MontarEstado37;
import 'qa_volver_a_confirmar_813_estados.dart' show arnes813, rechazado813;

const ctaPedidos842 = Key('pedidos_boton_principal');

ArnesDePedidos arnesAutorizado842({List<Pedido>? pedidos}) {
  final p = PedidosFalsos(pedidos ?? [autorizadoDe()]);
  return ArnesDePedidos(pedidos: p, recepcion: RecepcionFalsa(p));
}

Future<void> _tocar(WidgetTester t, Finder f, [int cuadros = 8]) => tocar(t, f, cuadros: cuadros);

Future<void> _menos(WidgetTester t, String linea) =>
    tocar(t, find.byKey(Key('recibido_menos_$linea')), cuadros: 1);

/// Una lista como la de un teléfono real: un autorizado, un despachado viejo, uno por autorizar y uno recibido.
List<Pedido> listaMixta842() => [
  autorizadoDe(),
  despachadoDe(),
  pedidoDe(id: 'por', fecha: ahoraLocal.subtract(const Duration(minutes: 30))),
  pedidoDe(
    id: 'rec',
    estado: EstadoDelPedido.recibido,
    fecha: DateTime(2026, 10, 2, 12),
    montoCentavos: 3740000,
    numero: 5,
  ),
];

final estados842 = <String, MontarEstado37>{
  '37C·01 mis pedidos con el autorizado': (t, s, e) =>
      montarMisPedidos(t, arnesAutorizado842(), tamano: s, escala: e),
  '37C·01 mis pedidos mixta': (t, s, e) => montarMisPedidos(
    t,
    arnesAutorizado842(pedidos: listaMixta842()),
    tamano: s,
    escala: e,
  ),
  '37C·01 filtro Autorizados': (t, s, e) async {
    await montarMisPedidos(
      t,
      arnesAutorizado842(pedidos: listaMixta842()),
      tamano: s,
      escala: e,
    );
    await tocar(t, find.byKey(const Key('pedidos_filtro_autorizados')));
  },
  '37C·01 filtro Autorizados vacío': (t, s, e) async {
    await montarMisPedidos(
      t,
      arnesAutorizado842(pedidos: [pedidoDe(id: 'por')]),
      tamano: s,
      escala: e,
    );
    await tocar(t, find.byKey(const Key('pedidos_filtro_autorizados')));
  },
  '37C·02 detalle del autorizado': (t, s, e) =>
      montarDetalle(t, arnesAutorizado842(), 'aut-1', tamano: s, escala: e),
  '37C·02 detalle del autorizado con una línea reducida': (t, s, e) => montarDetalle(
    t,
    arnesAutorizado842(
      pedidos: [
        autorizadoDe(
          lineas: const [
            LineaDelPedido(
              id: 'aut-1-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadAutorizada: 2,
            ),
            LineaDelPedido(id: 'aut-1-l2', productoId: 'p-hijos', cantidad: 2),
            LineaDelPedido(id: 'aut-1-l3', productoId: 'p-vida', cantidad: 20),
          ],
        ),
      ],
    ),
    'aut-1',
    tamano: s,
    escala: e,
  ),
  '37C·03 todo lo que llegó': (t, s, e) =>
      montarRecibir(t, arnesAutorizado842(), 'aut-1', tamano: s, escala: e),
  '37C·04 llegó menos': (t, s, e) async {
    await montarRecibir(t, arnesAutorizado842(), 'aut-1', tamano: s, escala: e);
    await _menos(t, 'aut-1-l2');
  },
  '37C·05 hoja de confirmación': (t, s, e) async {
    await montarRecibir(t, arnesAutorizado842(), 'aut-1', tamano: s, escala: e);
    await _menos(t, 'aut-1-l2');
    await _tocar(t, find.byKey(ctaPedidos842).last);
  },
  '37C·06 recibido': (t, s, e) async {
    await montarRecibir(t, arnesAutorizado842(), 'aut-1', tamano: s, escala: e);
    await _menos(t, 'aut-1-l2');
    await _tocar(t, find.byKey(ctaPedidos842).last);
    await _tocar(t, find.byKey(const Key('recibido_hoja_confirmar')));
    await t.pumpAndSettle();
  },
  '37C·07 sin conexión': (t, s, e) => montarRecibir(
    t,
    arnesAutorizado842(),
    'aut-1',
    tamano: s,
    escala: e,
    conexion: TipoConexion.sinConexion,
  ),
  '37C·08 error al guardar': (t, s, e) async {
    final a = arnesAutorizado842();
    a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
    await montarRecibir(t, a, 'aut-1', tamano: s, escala: e);
    await _tocar(t, find.byKey(ctaPedidos842).last);
    await _tocar(t, find.byKey(const Key('recibido_hoja_confirmar')));
    await t.pumpAndSettle();
  },
  '37C·03 con una línea autorizada en cero': (t, s, e) => montarRecibir(
    t,
    arnesAutorizado842(
      pedidos: [
        autorizadoDe(
          lineas: const [
            LineaDelPedido(
              id: 'aut-1-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadAutorizada: 0,
            ),
            LineaDelPedido(id: 'aut-1-l2', productoId: 'p-hijos', cantidad: 2),
            LineaDelPedido(id: 'aut-1-l3', productoId: 'p-vida', cantidad: 20),
          ],
        ),
      ],
    ),
    'aut-1',
    tamano: s,
    escala: e,
  ),
  'rechazo del servidor «ya no está para recibir» (detalle)': (t, s, e) => montarDetalle(
    t,
    arnes813(pedido: sinConfirmar805(causa: CausaDelRechazoAlConfirmar.yaNoEstaDespachado)),
    'ped-1',
    tamano: s,
    escala: e,
  ),
  'rechazo del servidor «más de lo que te autorizaron» (volver a confirmar)': (t, s, e) =>
      montarRecibir(
        t,
        arnes813(pedido: rechazado813(causa: CausaDelRechazoAlConfirmar.masDeLoDespachado)),
        'ped-1',
        tamano: s,
        escala: e,
      ),
};
