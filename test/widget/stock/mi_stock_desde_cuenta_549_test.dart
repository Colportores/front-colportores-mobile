// La puerta de «Mi stock» en la pestaña Cuenta (HU-STK-004, vista 40 C, #549): junto a «Hacer un pedido» y
// «Transferencias», abre la pantalla una sola vez y vuelve sin trabarse.
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/features/stock/presentation/providers/stock_providers.dart';
import 'package:colportores_mobile/features/transferencias/presentation/providers/transferencias_providers.dart'
    show ultimaBajadaDeTransferenciasProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/cuenta_arnes.dart';
import '../../helpers/mi_stock_arnes.dart';
import '../../helpers/recuperacion_arnes.dart' show ConexionControlable;

void main() {
  final puerta = find.byKey(const Key('cuenta_mi_stock'));

  Future<MiStockEnMemoria> montar(WidgetTester tester) async {
    final repo = MiStockEnMemoria();
    await montarCuenta(
      tester,
      RepositorioDeCuentaControlable(inicial: resumenDelCanvas),
      overrides: [
        miStockProvider.overrideWith((ref, id) => repo.observar(id)),
        productosAjustablesProvider.overrideWith((ref, id) => repo.observarAjustables(id)),
        relojStockProvider.overrideWithValue(() => ahoraDeMiStock),
        monitorConectividadProvider.overrideWithValue(ConexionControlable()),
        ultimaBajadaDeTransferenciasProvider.overrideWith((ref) async => null),
      ],
    );
    return repo;
  }

  testWidgets(
    'dado «Mi cuenta», cuando miro las acciones, «Mi stock» está junto a las de pedir y transferir',
    (tester) async {
      await montar(tester);
      await traerAlAlcanceDeStock(tester, puerta);

      expect(find.text('Mi stock'), findsOneWidget);
      expect(find.text('+ Hacer un pedido'), findsOneWidget);
      expect(find.text('Transferencias'), findsOneWidget);
    },
  );

  testWidgets(
    'dado «Mi stock», cuando lo toco, se abre la pantalla con mis libros y al volver la cuenta sigue',
    (tester) async {
      await montar(tester);

      await tocarEnStock(tester, puerta);

      expect(paginaMiStock, findsOneWidget);
      expect(find.text('Salud y Hogar'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      expect(paginaMiStock, findsNothing);
      expect(find.text('Mi Cuenta'), findsOneWidget);
    },
  );

  testWidgets('dado un doble toque en «Mi stock», cuando abre, se abre una sola pantalla', (
    tester,
  ) async {
    await montar(tester);
    await traerAlAlcanceDeStock(tester, puerta);

    await tester.tap(puerta);
    await tester.tap(puerta, warnIfMissed: false);
    await asentarAgendar(tester);

    expect(paginaMiStock, findsOneWidget);
    await tester.binding.handlePopRoute();
    await asentarAgendar(tester);
    expect(paginaMiStock, findsNothing);
  });
}
