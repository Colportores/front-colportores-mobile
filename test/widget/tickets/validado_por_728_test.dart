// El nombre del coordinador en el detalle de un ticket validado (38B·03, #728, regla R7 de «Lista
// acomp.»): «Validado por Marta Pérez el 16/10. Se acreditó al alquiler.» y la fila «Retiró · Marta
// Pérez» del canvas. Sin nombre (el id no está en la lista o la lista no bajó) queda «Validado el
// 16/10.» y la fila «Retiró» no se muestra: no se inventa.
import 'package:colportores_mobile/features/depositos/domain/entities/deposito.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/historial_tickets_arnes.dart';

Finder _texto(String t) => find.text(t, findRichText: true);

ItemDelHistorial _retiro({String? nombre, String id = 'r1'}) => itemDePrueba(
  id,
  fecha: DateTime.utc(2026, 10, 15, 15),
  pesos: 6000,
  lugar: LugarDelTicket.retiro,
  concepto: ConceptoDeDeposito.alquiler,
  estado: EstadoDelItem.validado,
  autorizacion: null,
  tarjeta: null,
  validadoEn: DateTime.utc(2026, 10, 16, 15),
  validadoPorNombre: nombre,
);

Future<void> _abrirDetalle(
  WidgetTester tester,
  List<ItemDelHistorial> items,
  String id, {
  Size tamano = const Size(390, 844),
  double escala = 1,
}) async {
  await montarHistorial(
    tester,
    HistorialControlable(inicial: historialCon(items)),
    tamano: tamano,
    escala: escala,
  );
  await tester.scrollUntilVisible(
    fila(id),
    100,
    scrollable: find
        .descendant(of: find.byKey(const Key('tickets_lista')), matching: find.byType(Scrollable))
        .first,
  );
  await tester.ensureVisible(fila(id));
  await tester.pump();
  await tester.tapAt(tester.getTopLeft(fila(id)) + const Offset(30, 30));
  await tester.pumpAndSettle();
}

void main() {
  group('38B·03 · con el nombre del coordinador', () {
    testWidgets(
      'el retiro validado dice «Validado por Marta Pérez el 16/10. Se acreditó al alquiler.» y «Retiró · Marta Pérez»',
      (tester) async {
        await _abrirDetalle(tester, [_retiro(nombre: 'Marta Pérez')], 'r1');

        expect(_texto('TICKET DEL 15/10'), findsOneWidget);
        expect(
          _texto('Validado por Marta Pérez el 16/10. Se acreditó al alquiler.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('ticket_aviso_validado')), findsOneWidget);
        expect(_texto('Retiró'), findsOneWidget);
        expect(_texto('Marta Pérez'), findsOneWidget);
        expect(find.bySemanticsLabel('Retiró: Marta Pérez'), findsOneWidget);
        expect(_texto('Fecha'), findsOneWidget);
      },
    );

    testWidgets('un depósito del banco validado dice quién, pero no tiene fila «Retiró»', (
      tester,
    ) async {
      final banco = itemDePrueba(
        'b1',
        fecha: DateTime.utc(2026, 10, 8, 15),
        pesos: 9500,
        lugar: LugarDelTicket.oficina,
        estado: EstadoDelItem.validado,
        autorizacion: null,
        tarjeta: null,
        validadoEn: DateTime.utc(2026, 10, 9, 15),
        validadoPorNombre: 'Marta Pérez',
      );
      await _abrirDetalle(tester, [banco], 'b1');

      expect(
        _texto('Validado por Marta Pérez el 09/10. Se acreditó a tu deuda con la casa editora.'),
        findsOneWidget,
      );
      expect(_texto('Retiró'), findsNothing);
    });

    testWidgets('el ticket de un cobro con tarjeta validado dice quién lo validó', (tester) async {
      final tarjeta = itemDePrueba(
        'c1',
        lugar: LugarDelTicket.cobroConTarjeta,
        concepto: null,
        estado: EstadoDelItem.validado,
        validadoEn: DateTime.utc(2026, 11, 11, 15),
        validadoPorNombre: 'Marta Pérez',
      );
      await _abrirDetalle(tester, [tarjeta], 'c1');

      expect(_texto('Validado por Marta Pérez el 11/11. Se acreditó.'), findsOneWidget);
      expect(_texto('Retiró'), findsNothing);
    });

    testWidgets('un nombre larguísimo con letra al 200 % no desborda ni oculta la fila', (
      tester,
    ) async {
      const largo = 'María de los Ángeles Fernández de Santa Cruz y Rodríguez de la Vega Inchausti';
      await _abrirDetalle(
        tester,
        [_retiro(nombre: largo)],
        'r1',
        tamano: const Size(360, 640),
        escala: 2,
      );

      expect(tester.takeException(), isNull);
      expect(_texto('Validado por $largo el 16/10. Se acreditó al alquiler.'), findsOneWidget);
      await tester.scrollUntilVisible(
        _texto('Retiró'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(_texto('Retiró'), findsOneWidget);
      expect(find.bySemanticsLabel('Retiró: $largo'), findsOneWidget);
    });

    testWidgets('el nombre también se ve al volver atrás y reabrir el detalle', (tester) async {
      await _abrirDetalle(tester, [_retiro(nombre: 'Marta Pérez')], 'r1');
      await volverAtras(tester);
      await tester.tapAt(tester.getTopLeft(fila('r1')) + const Offset(30, 30));
      await tester.pumpAndSettle();

      expect(_texto('Validado por Marta Pérez el 16/10. Se acreditó al alquiler.'), findsOneWidget);
      expect(_texto('Retiró'), findsOneWidget);
    });
  });

  group('38B·03 · sin el nombre (no se inventa)', () {
    testWidgets(
      'el id no está en la lista o la lista no bajó: «Validado el 16/10.» y sin fila «Retiró»',
      (tester) async {
        await _abrirDetalle(tester, [_retiro()], 'r1');

        expect(_texto('Validado el 16/10. Se acreditó al alquiler.'), findsOneWidget);
        expect(find.byKey(const Key('ticket_aviso_validado')), findsOneWidget);
        expect(_texto('Retiró'), findsNothing);
        expect(find.textContaining('Validado por', findRichText: true), findsNothing);
        expect(_texto('Fecha'), findsOneWidget);
      },
    );

    testWidgets('un retiro que todavía no se validó no muestra «Retiró»', (tester) async {
      final porValidar = itemDePrueba(
        'r2',
        lugar: LugarDelTicket.retiro,
        concepto: ConceptoDeDeposito.alquiler,
        estado: EstadoDelItem.porValidar,
        autorizacion: null,
        tarjeta: null,
      );
      await _abrirDetalle(tester, [porValidar], 'r2');

      expect(_texto('Retiró'), findsNothing);
      expect(find.textContaining('Validado', findRichText: true), findsNothing);
    });
  });
}
