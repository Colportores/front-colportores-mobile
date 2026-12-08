// Los estados nuevos que trae #823 (cableado de «Llegó tarde») para las guías de accesibilidad y las capturas:
// la fila de «Mis pedidos» con «Falta llegar: N», el detalle con el aviso de cada rechazo del servidor y la
// pantalla de contar con el aviso.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/detalle_de_pedido_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/mis_pedidos_page.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_test/flutter_test.dart';

import 'qa_llegada_tardia_823_arnes.dart';

typedef Siembra823 = Future<void> Function(AppDatabase db, Mundo823 m);

class Estado823 {
  const Estado823(this.pantalla, {this.sembrar, this.preparar});

  final Widget pantalla;
  final Siembra823? sembrar;

  /// Lo que hace la persona antes de mirar (abrir la pantalla de contar).
  final Future<void> Function(WidgetTester tester)? preparar;
}

Siembra823 _conRechazo(String codigo) => (db, m) async {
  await sembrarPedido823(db);
  await m.encolarRechazado(linea3, 2, codigo);
};

Future<void> _abrirContar(WidgetTester tester) =>
    tocar823(tester, find.byKey(confirmarDelDetalle823));

const _detalle = DetalleDePedidoPage(colportorId: 'col-1', pedidoId: 'ped-1');

final estados823 = <String, Estado823>{
  'Mis pedidos con Falta llegar': const Estado823(MisPedidosPage(colportorId: 'col-1')),
  'Mis pedidos con Falta llegar y otros': Estado823(
    const MisPedidosPage(colportorId: 'col-1'),
    sembrar: (db, m) async {
      await sembrarPedido823(db);
      await sembrarPedido823(
        db,
        id: 'ped-2',
        numero: 232,
        fecha: DateTime.utc(2026, 10, 20),
        lineas: const [('ped-2-l1', 'p-salud', 4, 4, 0)],
      );
      await sembrarPedido823(
        db,
        id: 'ped-3',
        numero: 233,
        estado: 'DESPACHADO',
        fecha: DateTime.utc(2026, 10, 25),
        lineas: const [('ped-3-l1', 'p-vida', 40, null, null)],
      );
    },
  ),
  'Detalle recibido con Falta llegar': const Estado823(_detalle),
  'Detalle con rechazo RC005': Estado823(_detalle, sembrar: _conRechazo('RC005')),
  'Detalle con rechazo RC003': Estado823(_detalle, sembrar: _conRechazo('RC003')),
  'Detalle con rechazo RC004': Estado823(_detalle, sembrar: _conRechazo('RC004')),
  'Detalle con rechazo 42501': Estado823(_detalle, sembrar: _conRechazo('42501')),
  'Detalle con rechazo otro': Estado823(_detalle, sembrar: _conRechazo('XX999')),
  'Contar con rechazo RC005': Estado823(
    _detalle,
    sembrar: _conRechazo('RC005'),
    preparar: _abrirContar,
  ),
};
