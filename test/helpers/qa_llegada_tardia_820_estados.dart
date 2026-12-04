// Los estados de #820 («Falta llegar: N» y confirmar lo que llegó después, «Llegó tarde») para el QA: el detalle
// del pedido recibido con y sin el flujo, «¿Qué te llegó ahora?» (conteo, parcial, en cero, hoja, guardando,
// error, sin conexión) y el recibido de después (todo / parcial). El canvas 37 no dibuja «Llegó tarde» (decisión
// del orquestador, mapa §2): se compara con 37B·03 y 37C·03 a 37C·08. Los usan las guías de accesibilidad y las
// capturas.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pedidos_arnes.dart';
import 'pedidos_falsos.dart';

typedef MontarEstado820 = Future<void> Function(WidgetTester t, Size tamano, double escala);

const telefonoChico820 = Size(360, 640);
const telefonoGrande820 = Size(412, 915);

const confirmarDelDetalle820 = Key('pedido_confirmar_lo_que_llego');
const hojaConfirmar820 = Key('recibido_hoja_confirmar');

/// El caso de la HU: «confirmé 25 de los 26 libros»: 6 de Nuestros Hijos (llegaron 5, falta 1) y 20 de Vida Feliz
/// (llegaron los 20).
Pedido veintiseisLibros820({int faltaHijos = 1}) => _pedido(
  lineas: [
    LineaDelPedido(
      id: 'rec-1-l1',
      productoId: 'p-hijos',
      cantidad: 6,
      cantidadRecibida: 6 - faltaHijos,
      faltaLlegar: faltaHijos,
    ),
    const LineaDelPedido(id: 'rec-1-l2', productoId: 'p-vida', cantidad: 20, cantidadRecibida: 20),
  ],
);

/// «Falta llegar: 2» de Nuestros Hijos (llegaron 2 de 4).
Pedido faltanDosHijos820() => _pedido(
  lineas: const [
    LineaDelPedido(
      id: 'rec-1-l1',
      productoId: 'p-hijos',
      cantidad: 4,
      cantidadRecibida: 2,
      faltaLlegar: 2,
    ),
    LineaDelPedido(id: 'rec-1-l2', productoId: 'p-vida', cantidad: 20, cantidadRecibida: 20),
  ],
);

/// [n] líneas, todas con algo por llegar, con nombres largos (los datos límite: «muchos» y «textos largos»).
Pedido muchasLineas820({int n = 8, int falta = 999}) => _pedido(
  lineas: [
    for (var i = 1; i <= n; i++)
      LineaDelPedido(
        id: 'rec-1-l$i',
        productoId: 'p-largo-$i',
        cantidad: falta + 1,
        cantidadRecibida: 1,
        faltaLlegar: falta,
      ),
  ],
);

Map<String, String> nombresLargos820(int n) => {
  for (var i = 1; i <= n; i++)
    'p-largo-$i':
        'Un título larguísimo de un libro de salud y hogar para toda la familia, tomo número $i',
};

Pedido _pedido({required List<LineaDelPedido> lineas}) => pedidoDe(
  id: 'rec-1',
  estado: EstadoDelPedido.recibido,
  fecha: DateTime(2026, 10, 15, 12),
  montoAutorizadoCentavos: 1184000,
  numero: 201,
  recibidoEn: DateTime(2026, 11, 20, 14, 40),
  lineas: lineas,
);

ArnesDePedidos arnes820({Pedido? pedido, bool conFlujo = true, Map<String, String>? nombres}) {
  final p = PedidosFalsos([pedido ?? veintiseisLibros820()]);
  return ArnesDePedidos(
    armado: nombres == null ? null : ArmadoFalso(nombres: nombres),
    pedidos: p,
    llegadaTardia: conFlujo ? LlegadaTardiaFalsa(p) : null,
  );
}

/// Baja hasta [f] (la lista es perezosa: con el texto al 200 % lo de abajo todavía no está construido) y lo toca.
Future<void> tocarBajando820(WidgetTester t, Finder f, {int cuadros = 3}) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
  }
  await tocar(t, f.evaluate().length > 1 ? f.last : f, cuadros: cuadros);
}

Future<void> menos820(WidgetTester t, String lineaId) =>
    tocarBajando820(t, find.byKey(Key('recibido_menos_$lineaId')));

/// Toca «Confirmar lo que llegó» del pie y, en la hoja, «Confirmar».
Future<void> confirmar820(WidgetTester t) async {
  await tocarBajando820(t, find.text('Confirmar lo que llegó'), cuadros: 8);
  await tocar(t, find.byKey(hojaConfirmar820), cuadros: 8);
  await t.pumpAndSettle();
}

/// Desde el detalle, abre «¿Qué te llegó ahora?».
Future<void> abrirConteo820(WidgetTester t) async {
  await tocar(t, find.byKey(confirmarDelDetalle820), cuadros: 8);
  await t.pumpAndSettle();
}

Future<void> volver820(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

/// Cada estado, con el nombre que lleva en la prueba y en la captura.
final Map<String, MontarEstado820> estados820 = {
  '820 detalle con Falta llegar': (t, s, e) =>
      montarDetalle(t, arnes820(), 'rec-1', tamano: s, escala: e),
  '820 detalle sin el flujo (solo lectura)': (t, s, e) =>
      montarDetalle(t, arnes820(conFlujo: false), 'rec-1', tamano: s, escala: e),
  '820 detalle muchas líneas': (t, s, e) => montarDetalle(
    t,
    arnes820(pedido: muchasLineas820(), nombres: nombresLargos820(8)),
    'rec-1',
    tamano: s,
    escala: e,
  ),
  '820 conteo': (t, s, e) => montarRecibir(t, arnes820(), 'rec-1', tamano: s, escala: e),
  '820 conteo parcial': (t, s, e) async {
    await montarRecibir(
      t,
      arnes820(pedido: faltanDosHijos820()),
      'rec-1',
      tamano: s,
      escala: e,
    );
    await menos820(t, 'rec-1-l1');
  },
  '820 conteo en cero': (t, s, e) async {
    await montarRecibir(t, arnes820(), 'rec-1', tamano: s, escala: e);
    await menos820(t, 'rec-1-l1');
  },
  '820 conteo muchas líneas': (t, s, e) => montarRecibir(
    t,
    arnes820(pedido: muchasLineas820(), nombres: nombresLargos820(8)),
    'rec-1',
    tamano: s,
    escala: e,
  ),
  '820 hoja de confirmar': (t, s, e) async {
    await montarRecibir(t, arnes820(), 'rec-1', tamano: s, escala: e);
    await tocarBajando820(t, find.text('Confirmar lo que llegó'), cuadros: 8);
  },
  '820 guardando': (t, s, e) async {
    final a = arnes820()..llegadaTardia!.espera = Completer<void>();
    addTearDown(() {
      if (!a.llegadaTardia!.espera!.isCompleted) a.llegadaTardia!.espera!.complete();
    });
    await montarRecibir(t, a, 'rec-1', tamano: s, escala: e);
    await tocarBajando820(t, find.text('Confirmar lo que llegó'), cuadros: 8);
    await tocar(t, find.byKey(hojaConfirmar820), cuadros: 4);
  },
  '820 error al guardar': (t, s, e) async {
    final a = arnes820();
    a.llegadaTardia!.fallas.add(const FailureRecepcionNoGuardada());
    await montarRecibir(t, a, 'rec-1', tamano: s, escala: e);
    await confirmar820(t);
  },
  '820 sin conexión': (t, s, e) => montarRecibir(
    t,
    arnes820(),
    'rec-1',
    tamano: s,
    escala: e,
    conexion: TipoConexion.sinConexion,
  ),
  '820 recibido: ya llegó todo': (t, s, e) async {
    await montarRecibir(t, arnes820(), 'rec-1', tamano: s, escala: e);
    await confirmar820(t);
  },
  '820 recibido: sigue faltando': (t, s, e) async {
    await montarRecibir(
      t,
      arnes820(pedido: faltanDosHijos820()),
      'rec-1',
      tamano: s,
      escala: e,
    );
    await menos820(t, 'rec-1-l1');
    await confirmar820(t);
  },
  '820 detalle después de confirmar una parte': (t, s, e) async {
    await montarDetalle(
      t,
      arnes820(pedido: faltanDosHijos820()),
      'rec-1',
      tamano: s,
      escala: e,
    );
    await abrirConteo820(t);
    await menos820(t, 'rec-1-l1');
    await confirmar820(t);
    await volver820(t);
  },
};
