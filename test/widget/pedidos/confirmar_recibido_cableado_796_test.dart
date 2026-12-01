// El flujo de «Confirmar lo recibido» cableado (vista 37C, HU-STK-009, #796): lo que cambia en la pantalla al
// dejar de ser un seam. Sin base abierta el flujo no se ofrece; al confirmar se valida contra el pedido de
// ahora (no el de cuando se tocó el botón); y el resumen de un recibido con lo contado a medias cuenta la línea
// sin contar como cero, igual que la fila.
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'desp-1-l1';

void main() {
  testWidgets(
    'sin base abierta el flujo no se ofrece: el pedido despachado queda de solo lectura',
    (tester) async {
      final p = PedidosFalsos([despachadoDe()]);
      await montarMisPedidos(tester, ArnesDePedidos(pedidos: p));

      expect(_t('¿Te llegó? Tocá para confirmarlo'), findsNothing);
      final contenedor = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      expect(contenedor.read(recepcionDelPedidoRepositoryProvider), isNull);
      expect(contenedor.read(confirmarRecepcionDelPedidoUseCaseProvider), isNull);
    },
  );

  testWidgets(
    'si una línea se reduce mientras la hoja está abierta, se confirma contra lo de ahora',
    (tester) async {
      final pedidos = PedidosFalsos([despachadoDe()]);
      final arnes = ArnesDePedidos(pedidos: pedidos, recepcion: RecepcionFalsa(pedidos));
      await montarRecibir(tester, arnes, 'desp-1');

      await tocar(tester, find.byKey(_cta).last, cuadros: 8);
      expect(_t('¿Confirmar lo recibido?'), findsOneWidget);
      // Baja del servidor: la coordinadora había autorizado 3 de la primera línea.
      pedidos.pedidos[0] = despachadoDe(
        lineas: [
          const LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4, cantidadAutorizada: 3),
          ...despachadoDe().lineas.skip(1),
        ],
      );
      pedidos.cambiar();
      await tester.pump(const Duration(milliseconds: 50));
      await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
      await tester.pumpAndSettle();

      final recibido = arnes.recepcion!.confirmadas.single.recibidoPorLinea;
      expect(recibido[_l1], 3, reason: 'no se manda más de lo que se despachó ahora');
      expect(_t('Sumamos 25 a tu stock.'), findsOneWidget);
    },
  );

  testWidgets(
    'un recibido con lo contado solo de algunas líneas dice «0 de N» y el aviso nombra la que falta',
    (tester) async {
      final recibido = pedidoDe(
        id: 'rec-1',
        estado: EstadoDelPedido.recibido,
        numero: 5,
        lineas: const [
          LineaDelPedido(id: 'a', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
          LineaDelPedido(id: 'b', productoId: 'p-hijos', cantidad: 2),
        ],
      );
      expect(recibido.lineasConFaltante.map((l) => l.id), ['b']);
      await montarDetalle(tester, ArnesDePedidos(pedidos: PedidosFalsos([recibido])), 'rec-1');

      expect(find.textContaining('Falta 2 de Nuestros Hijos'), findsOneWidget);
      expect(_t('0 de 2'), findsOneWidget);
    },
  );

  test('un pedido sin nada recibido no tiene faltantes', () {
    expect(despachadoDe().lineasConFaltante, isEmpty);
  });
}
