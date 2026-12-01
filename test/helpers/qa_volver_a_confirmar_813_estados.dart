// Los estados de #813/#812 («Volver a confirmar») para el QA: el detalle con y sin botón, «¿Qué te llegó?»
// reabierto (conteo, hoja, guardando, error, sin conexión, recibido) y el detalle de después. El canvas 37 no
// dibuja «No se pudo confirmar» ni la vuelta: se compara con 37B·03, 37C·03/05/06/07/08 y con «No se envió»
// (#748). Los usan las guías de accesibilidad y las capturas.
import 'dart:async';

import 'package:colportores_mobile/core/dispositivo/abridor_ajustes_sistema.dart';
import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pedidos_arnes.dart';
import 'pedidos_falsos.dart';
import 'qa_pedido_fechas_805_estados.dart' show sinConfirmar805;

typedef MontarEstado813 = Future<void> Function(WidgetTester t, Size tamano, double escala);

const telefonoChico813 = Size(360, 640);
const telefonoGrande813 = Size(412, 915);

const ctaPedidos813 = Key('pedidos_boton_principal');

/// El pedido rechazado: `ped-1`, líneas `l1` (4, contó 4), `l2` (2, contó 1) y `l3` (20, contó 20). Como lo lee
/// la base: con `RC004` el servidor aceptó todas las líneas (quedan firmes) y con `RC003` solo `l3`, la que
/// pasó de lo despachado, no.
Pedido rechazado813({
  CausaDelRechazoAlConfirmar causa = CausaDelRechazoAlConfirmar.horaNoValida,
  int lineas = 3,
}) {
  final conRechazadas = causa == CausaDelRechazoAlConfirmar.masDeLoDespachado;
  if (lineas != 3) {
    return sinConfirmar805(
      causa: causa,
      lineas: [
        for (var i = 0; i < lineas; i++)
          LineaDelPedido(
            id: 'l$i',
            productoId: 'p-largo-$i',
            cantidad: 999,
            cantidadRecibida: 998,
            cantidadFirme: !conRechazadas || i != lineas - 1,
          ),
      ],
    );
  }
  return sinConfirmar805(
    causa: causa,
    lineas: [
      const LineaDelPedido(
        id: 'l1',
        productoId: 'p-salud',
        cantidad: 4,
        cantidadRecibida: 4,
        cantidadFirme: true,
      ),
      const LineaDelPedido(
        id: 'l2',
        productoId: 'p-hijos',
        cantidad: 2,
        cantidadRecibida: 1,
        cantidadFirme: true,
      ),
      LineaDelPedido(
        id: 'l3',
        productoId: 'p-vida',
        cantidad: 20,
        cantidadRecibida: conRechazadas ? 25 : 20,
        cantidadFirme: !conRechazadas,
      ),
    ],
  );
}

/// El abridor de ajustes del sistema, que el test maneja: cuántas veces abrió fecha y hora, si puede y si espera.
class AjustesQA813 implements AbridorAjustesSistema {
  var fechaYHoraAbiertos = 0;
  var abre = true;
  Completer<void>? espera;

  @override
  Future<bool> abrirFechaYHora() async {
    fechaYHoraAbiertos++;
    await espera?.future;
    return abre;
  }

  @override
  Future<bool> abrirSeguridad() async => true;

  @override
  Future<bool> abrirAlmacenamiento() async => true;

  @override
  Future<bool> abrirRed() async => true;
}

ArnesDePedidos arnes813({
  Pedido? pedido,
  bool conFlujo = true,
  AjustesQA813? ajustes,
  bool ios = false,
}) {
  final p = PedidosFalsos([pedido ?? rechazado813()]);
  return ArnesDePedidos(
    pedidos: p,
    recepcion: conFlujo ? RecepcionFalsa(p) : null,
    extras: [
      abridorAjustesSistemaProvider.overrideWithValue(ajustes ?? AjustesQA813()),
      puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios),
    ],
  );
}

/// Abre «¿Qué te llegó?» desde el detalle, con el botón «Volver a confirmar».
Future<void> abrirConteo813(WidgetTester t) async {
  await t.ensureVisible(find.byKey(ctaPedidos813));
  await t.pump();
  await t.tap(find.byKey(ctaPedidos813));
  await t.pumpAndSettle();
}

/// Toca «Confirmar lo recibido» y, en la hoja, «Confirmar».
Future<void> confirmar813(WidgetTester t) async {
  await tocar(t, find.byKey(ctaPedidos813).last, cuadros: 8);
  await tocar(t, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
  await t.pumpAndSettle();
}

Future<void> volver813(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

/// Cada estado, con el nombre que lleva en la prueba y en la captura.
final Map<String, MontarEstado813> estados813 = {
  for (final causa in [
    CausaDelRechazoAlConfirmar.masDeLoDespachado,
    CausaDelRechazoAlConfirmar.horaNoValida,
  ])
    '813 detalle ${causa.name} con botón': (t, s, e) => montarDetalle(
      t,
      arnes813(pedido: rechazado813(causa: causa)),
      'ped-1',
      tamano: s,
      escala: e,
    ),
  '813 detalle RC004 en iOS (la ruta va en el texto)': (t, s, e) =>
      montarDetalle(t, arnes813(ios: true), 'ped-1', tamano: s, escala: e),
  '813 detalle RC004 abriendo los ajustes': (t, s, e) async {
    final aj = AjustesQA813()..espera = Completer<void>();
    await montarDetalle(
      t,
      arnes813(ajustes: aj),
      'ped-1',
      tamano: s,
      escala: e,
    );
    await tocar(t, find.byKey(const Key('pedido_abrir_ajustes_hora')), cuadros: 2);
  },
  '813 detalle RC004 no pudo abrir los ajustes': (t, s, e) async {
    final aj = AjustesQA813()..abre = false;
    await montarDetalle(
      t,
      arnes813(ajustes: aj),
      'ped-1',
      tamano: s,
      escala: e,
    );
    await tocar(t, find.byKey(const Key('pedido_abrir_ajustes_hora')), cuadros: 8);
  },
  '813 detalle sin botón (otro código)': (t, s, e) => montarDetalle(
    t,
    arnes813(pedido: rechazado813(causa: CausaDelRechazoAlConfirmar.yaNoEstaDespachado)),
    'ped-1',
    tamano: s,
    escala: e,
  ),
  '813 detalle sin flujo de confirmar': (t, s, e) =>
      montarDetalle(t, arnes813(conFlujo: false), 'ped-1', tamano: s, escala: e),
  '813 detalle doce líneas de 999': (t, s, e) => montarDetalle(
    t,
    arnes813(pedido: rechazado813(lineas: 12)),
    'ped-1',
    tamano: s,
    escala: e,
  ),
  '813 conteo RC004': (t, s, e) async {
    await montarDetalle(t, arnes813(), 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
  },
  '813 conteo RC003 contó de más': (t, s, e) async {
    final p = rechazado813(causa: CausaDelRechazoAlConfirmar.masDeLoDespachado);
    await montarDetalle(
      t,
      arnes813(pedido: p),
      'ped-1',
      tamano: s,
      escala: e,
    );
    await abrirConteo813(t);
  },
  '813 conteo doce líneas de 999': (t, s, e) async {
    await montarDetalle(
      t,
      arnes813(pedido: rechazado813(lineas: 12)),
      'ped-1',
      tamano: s,
      escala: e,
    );
    await abrirConteo813(t);
  },
  '813 conteo sin conexión': (t, s, e) async {
    await montarRecibir(
      t,
      arnes813(),
      'ped-1',
      tamano: s,
      escala: e,
      conexion: TipoConexion.sinConexion,
    );
  },
  '813 conteo hoja de confirmar': (t, s, e) async {
    await montarDetalle(t, arnes813(), 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
    await tocar(t, find.byKey(ctaPedidos813).last, cuadros: 8);
  },
  '813 conteo guardando': (t, s, e) async {
    final a = arnes813();
    a.recepcion!.espera = Completer<void>();
    await montarDetalle(t, a, 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
    await tocar(t, find.byKey(ctaPedidos813).last, cuadros: 8);
    await tocar(t, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
  },
  '813 conteo error al guardar': (t, s, e) async {
    final a = arnes813();
    a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
    await montarDetalle(t, a, 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
    await confirmar813(t);
  },
  '813 recibido tras volver a confirmar': (t, s, e) async {
    await montarDetalle(t, arnes813(), 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
    await confirmar813(t);
  },
  '813 detalle de después': (t, s, e) async {
    await montarDetalle(t, arnes813(), 'ped-1', tamano: s, escala: e);
    await abrirConteo813(t);
    await confirmar813(t);
    await volver813(t);
  },
};
