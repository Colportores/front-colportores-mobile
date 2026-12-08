// Arnés del QA de «Validado por» y «Retiró» (38B·03, #728): el detalle de un ticket validado con el
// nombre de quien lo validó, a los tamaños de la matriz, con las fuentes reales y capturas.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/depositos/domain/entities/deposito.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:colportores_mobile/features/tickets/domain/repositories/historial_de_tickets_repository.dart';
import 'package:colportores_mobile/features/tickets/presentation/pages/historial_de_tickets_page.dart';
import 'package:colportores_mobile/features/tickets/presentation/providers/tickets_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_vista33_deposito_443_arnes.dart' show cargarFuentes443;
import 'qa_vista38_388_arnes.dart';

export 'qa_vista33_deposito_443_arnes.dart' show cargarFuentes443;
export 'qa_vista38_388_arnes.dart';

/// Los detalles validados con nombre a los que una persona puede llegar.
enum Validado728 {
  /// El canvas 38B·03: retiro por el coordinador, alquiler, «Marta Pérez».
  retiro,

  /// Depósito del banco validado por un coordinador (sin fila «Retiró»).
  banco,

  /// Ticket de un cobro con tarjeta validado.
  tarjeta,

  /// El retiro con un nombre y apellido largos (con espacios).
  nombreLargo,

  /// El retiro con un nombre sin ningún espacio para cortar.
  nombreSinEspacios,

  /// El retiro sin el nombre (el id no está en la lista): «Validado el 16/10.»
  sinNombre,
}

const nombreLargo728 =
    'María de los Ángeles Fernández de Santa Cruz y Rodríguez de la Vega Inchausti';
final nombreSinEspacios728 = 'Ñ' * 48;

ItemDelHistorial itemValidado728(Validado728 e) {
  final validadoEn = DateTime.utc(2026, 10, 16, 15);
  switch (e) {
    case Validado728.retiro:
    case Validado728.nombreLargo:
    case Validado728.nombreSinEspacios:
    case Validado728.sinNombre:
      return itemDePrueba(
        'v1',
        fecha: DateTime.utc(2026, 10, 15, 15),
        pesos: 6000,
        lugar: LugarDelTicket.retiro,
        concepto: ConceptoDeDeposito.alquiler,
        estado: EstadoDelItem.validado,
        autorizacion: null,
        tarjeta: null,
        validadoEn: validadoEn,
        validadoPorNombre: switch (e) {
          Validado728.retiro => 'Marta Pérez',
          Validado728.nombreLargo => nombreLargo728,
          Validado728.nombreSinEspacios => nombreSinEspacios728,
          _ => null,
        },
      );
    case Validado728.banco:
      return itemDePrueba(
        'v1',
        fecha: DateTime.utc(2026, 10, 8, 15),
        pesos: 9500,
        lugar: LugarDelTicket.oficina,
        estado: EstadoDelItem.validado,
        autorizacion: null,
        tarjeta: null,
        validadoEn: DateTime.utc(2026, 10, 9, 15),
        validadoPorNombre: 'Marta Pérez',
      );
    case Validado728.tarjeta:
      return itemDePrueba(
        'v1',
        lugar: LugarDelTicket.cobroConTarjeta,
        concepto: null,
        estado: EstadoDelItem.validado,
        validadoEn: validadoEn,
        validadoPorNombre: 'Marta Pérez',
      );
  }
}

/// Abre el detalle de [e] desde la lista, con las fuentes reales.
Future<HistorialControlable> llegarA728(
  WidgetTester tester,
  Validado728 e, {
  Size tamano = t360x640,
  double escala = 1,
}) async {
  await cargarFuentes443(tester);
  final repo = HistorialControlable(inicial: historialCon([itemValidado728(e)]));
  await montarHistorial(tester, repo, tamano: tamano, escala: escala);
  await tester.ensureVisible(fila('v1'));
  await tester.pump();
  await tester.tapAt(tester.getTopLeft(fila('v1')) + const Offset(30, 30));
  await tester.pumpAndSettle();
  return repo;
}

/// Monta «Mis tickets» (con un botón que la abre) sobre un [repo] cualquiera, p. ej. el de Drift.
Future<void> montarConRepo728(
  WidgetTester tester,
  HistorialDeTicketsRepository repo, {
  Size tamano = t360x640,
}) async {
  await cargarFuentes443(tester);
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final a = ArnesDeDeposito();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...a.overrides,
        historialDeTicketsRepositoryProvider.overrideWithValue(repo),
        visorDeFotosDeTicketProvider.overrideWithValue(VisorGuionado()),
      ],
      child: MaterialApp(
        theme: temaClaro(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('abrir_historial'),
                onPressed: () => HistorialDeTicketsPage.abrir(context, colportorId: 'col-1'),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
