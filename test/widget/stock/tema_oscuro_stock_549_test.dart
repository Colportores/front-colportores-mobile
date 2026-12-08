// «Mi stock» y «Ajustar mi stock» en modo oscuro (vista 40 C y D, #549): las tarjetas, los avisos, las hojas y
// los botones se dibujan con los tokens del tema, no con la paleta clara. Se recorren los estados del canvas.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mi_stock_arnes.dart';
import '../../helpers/tema_oscuro_839_arnes.dart';

MiStockEnMemoria _conDescuadre() => MiStockEnMemoria(
  productos: [
    productoDeStock('p-1', 'Salud y Hogar', 6, esBonificable: true, delServidor: 9),
    productoDeStock(
      'p-2',
      'Nuestros Hijos',
      -3,
      esBonificable: true,
      delServidor: 2,
      entregadoSinSubir: 5,
    ),
    productoDeStock(
      'p-3',
      'El Deseado de Todas las Gentes',
      4,
      ajusteDeHoy: const AjusteDeHoy(
        sentido: SentidoDeAjuste.entran,
        cantidad: 10,
        motivo: MotivoDeAjuste.stockInicial,
      ),
    ),
  ],
);

Pantalla839 _pantalla(
  String nombre,
  Future<void> Function(WidgetTester) montar, {
  bool contraste = true,
}) => Pantalla839(nombre, (tester) async {
  await montar(tester);
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return null;
}, contraste: contraste);

void main() {
  probarClaroYOscuro839('stock', [
    _pantalla('40C·01 Mi stock', (t) async {
      await montarMiStock(t, abrir: 'mi stock');
    }),
    _pantalla('40C·03 Sin conexión', (t) async {
      await montarMiStock(
        t,
        repo: MiStockEnMemoria(
          productos: [
            productoDeStock('p-1', 'Salud y Hogar', 6, esBonificable: true, delServidor: 9),
          ],
        ),
        sinConexion: true,
        abrir: 'mi stock',
      );
    }),
    _pantalla('40C·04 Descuadre', (t) async {
      await montarMiStock(t, repo: _conDescuadre(), abrir: 'mi stock');
    }),
    _pantalla('40C·05 Todavía no cargaste', (t) async {
      await montarMiStock(
        t,
        repo: MiStockEnMemoria(productos: []),
        abrir: 'mi stock',
      );
    }),
    _pantalla('40C·06 Cargando', (t) async {
      await montarMiStock(
        t,
        repo: MiStockEnMemoria()..lecturaPendiente = Completer<void>(),
        abrir: 'mi stock',
      );
    }, contraste: false),
    _pantalla('40C·07 Error', (t) async {
      await montarMiStock(
        t,
        repo: MiStockEnMemoria()..falloAlLeer = const FailureMiStockNoDisponible(),
        abrir: 'mi stock',
      );
    }),
    _pantalla('40C·08 Historial', (t) async {
      final repo = MiStockEnMemoria()
        ..movimientos['p-1'] = [
          movimientoDeStock(
            'm-0',
            ClaseDeMovimiento.entrega,
            DateTime.utc(2026, 12, 3, 17, 10),
            -3,
            talonario: '0042',
            sinSubir: true,
          ),
          movimientoDeStock(
            'm-3',
            ClaseDeMovimiento.pedidoRecibido,
            DateTime.utc(2026, 10, 15, 15),
            10,
            numeroDePedido: 139,
          ),
        ];
      await montarMiStock(t, repo: repo, abrir: 'movimientos');
    }),
    _pantalla('40D·01 Ajustar', (t) async {
      await montarMiStock(t, abrir: 'ajustar libro');
      await sumarCantidad(t, 4);
    }),
    _pantalla('40D·05 Salen más de los que tenés', (t) async {
      await montarMiStock(t, abrir: 'ajustar libro');
      await armarAjuste(t, cantidad: 8, motivo: 'Conteo', salen: true);
    }),
    _pantalla('40D·03 Elegir el libro', (t) async {
      await montarMiStock(t, abrir: 'ajustar');
      await tocarEnStock(t, tarjetaDelLibro);
    }),
    _pantalla('40D·06 Confirmar', (t) async {
      await montarMiStock(t, abrir: 'ajustar libro');
      await armarAjuste(t, cantidad: 10);
      await tocarEnStock(t, botonPrincipalDeStock);
    }),
    _pantalla('40D·08 Sin conexión', (t) async {
      await montarMiStock(t, sinConexion: true, abrir: 'ajustar libro');
    }),
    _pantalla('40D·09 Error al guardar', (t) async {
      await montarMiStock(
        t,
        repo: MiStockEnMemoria()..falloAlAjustar = const FailureAjusteDeStockNoGuardado(),
        abrir: 'ajustar libro',
      );
      await armarAjuste(t);
      await tocarEnStock(t, botonPrincipalDeStock);
      await tocarEnStock(t, confirmarSi);
    }),
  ]);
}
