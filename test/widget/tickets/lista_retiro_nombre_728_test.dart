// «Mis tickets» (38B·01) y los pagos del alquiler (38C·03) dicen quién retiró (#728, decisión del
// orquestador 07/12, P1 opción b): «Alquiler · retiró Marta Pérez» y «Retiró Marta Pérez», solo cuando
// el nombre está a mano. Sin nombre queda como antes: no se inventa.
import 'package:colportores_mobile/features/cuenta/domain/entities/alquiler.dart';
import 'package:colportores_mobile/features/cuenta/presentation/textos_alquiler.dart';
import 'package:colportores_mobile/features/depositos/domain/entities/deposito.dart';
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:colportores_mobile/features/tickets/presentation/textos_tickets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alquiler_arnes.dart';
import '../../helpers/historial_tickets_arnes.dart';

Finder _texto(String t) => find.text(t, findRichText: true);

ItemDelHistorial _retiro({
  String? nombre,
  EstadoDelItem estado = EstadoDelItem.validado,
  String id = 'r1',
  ConceptoDeDeposito concepto = ConceptoDeDeposito.alquiler,
}) => itemDePrueba(
  id,
  fecha: DateTime.utc(2026, 10, 15, 15),
  pesos: 6000,
  lugar: LugarDelTicket.retiro,
  concepto: concepto,
  estado: estado,
  autorizacion: null,
  tarjeta: null,
  validadoEn: estado == EstadoDelItem.validado ? DateTime.utc(2026, 10, 16, 15) : null,
  validadoPorNombre: nombre,
);

void main() {
  group('38B·01 · la fila del retiro en «Mis tickets»', () {
    test(
      'dado un retiro validado con nombre, el subtítulo dice «Alquiler · retiró Marta Pérez»',
      () {
        expect(
          TextosTickets.subtitulo(_retiro(nombre: 'Marta Pérez')),
          'Alquiler · retiró Marta Pérez',
        );
      },
    );

    test('dado un retiro validado sin nombre, el subtítulo queda como antes', () {
      expect(TextosTickets.subtitulo(_retiro()), 'Alquiler');
    });

    test('dado un retiro de la casa editora con nombre, también dice quién retiró', () {
      expect(
        TextosTickets.subtitulo(
          _retiro(nombre: 'Marta Pérez', concepto: ConceptoDeDeposito.casaEditora),
        ),
        'Casa editora · retiró Marta Pérez',
      );
    });

    test('dado un depósito de banco validado con nombre, el subtítulo no dice «retiró»', () {
      final banco = itemDePrueba(
        'b1',
        lugar: LugarDelTicket.oficina,
        estado: EstadoDelItem.validado,
        autorizacion: null,
        tarjeta: null,
        validadoEn: DateTime.utc(2026, 10, 9, 15),
        validadoPorNombre: 'Marta Pérez',
      );
      expect(TextosTickets.subtitulo(banco), 'Casa editora');
    });

    test('dado un retiro rechazado, el lector de pantalla no dice «retiró»', () {
      final rechazado = _retiro(estado: EstadoDelItem.rechazado);
      expect(
        TextosTickets.hablada(rechazado, DateTime.utc(2026, 11, 22)),
        isNot(contains('retiró')),
      );
    });

    test('la fila hablada incluye el nombre', () {
      expect(
        TextosTickets.hablada(_retiro(nombre: 'Marta Pérez'), DateTime.utc(2026, 11, 22)),
        contains('retiró Marta Pérez'),
      );
    });

    testWidgets('la lista muestra «Alquiler · retiró Marta Pérez» en la fila del retiro', (
      tester,
    ) async {
      await montarHistorial(
        tester,
        HistorialControlable(inicial: historialCon([_retiro(nombre: 'Marta Pérez')])),
      );

      expect(_texto('Alquiler · retiró Marta Pérez'), findsOneWidget);
    });

    testWidgets('sin nombre la fila queda «Alquiler», sin «retiró»', (tester) async {
      await montarHistorial(tester, HistorialControlable(inicial: historialCon([_retiro()])));

      expect(_texto('Alquiler'), findsWidgets);
      expect(find.textContaining('retiró', findRichText: true), findsNothing);
    });

    testWidgets('un nombre larguísimo a 360×640 al 200 % no desborda la fila', (tester) async {
      const largo = 'María de los Ángeles Fernández de la Cruz Sánchez Villanueva';
      await montarHistorial(
        tester,
        HistorialControlable(inicial: historialCon([_retiro(nombre: largo)])),
        tamano: const Size(360, 640),
        escala: 2,
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('retiró $largo', findRichText: true), findsOneWidget);
    });

    testWidgets('cuando baja el nombre, la fila lo muestra sola', (tester) async {
      final repo = HistorialControlable(inicial: historialCon([_retiro()]));
      await montarHistorial(tester, repo);
      expect(find.textContaining('retiró', findRichText: true), findsNothing);

      repo.emitir(historialCon([_retiro(nombre: 'Marta Pérez')]));
      await tester.pumpAndSettle();

      expect(_texto('Alquiler · retiró Marta Pérez'), findsOneWidget);
    });
  });

  group('38C·03 · el pago del alquiler', () {
    test('dado un retiro validado con nombre, la explicación dice quién retiró', () {
      expect(
        FormatoAlquiler.explicacion(pagoDe(6000, retiroNombre: 'Marta Pérez')),
        'Retiró Marta Pérez · se acreditó al alquiler',
      );
    });

    test('dado un retiro validado sin nombre, queda «Se acreditó al alquiler»', () {
      expect(FormatoAlquiler.explicacion(pagoDe(6000)), 'Se acreditó al alquiler');
    });

    testWidgets('la tarjeta del pago muestra el nombre y el lector de pantalla lo lee', (
      tester,
    ) async {
      await montarAlquiler(
        tester,
        RepositorioDeAlquilerControlable(
          inicial: alquilerCon([
            campaniaCon(pagos: [pagoDe(6000, retiroNombre: 'Marta Pérez')]),
          ]),
        ),
      );

      expect(_texto('Retiró Marta Pérez · se acreditó al alquiler'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Retiró Marta Pérez · se acreditó al alquiler')),
        findsOneWidget,
      );
    });

    testWidgets('sin nombre la tarjeta no dice «Retiró»', (tester) async {
      await montarAlquiler(
        tester,
        RepositorioDeAlquilerControlable(
          inicial: alquilerCon([
            campaniaCon(pagos: [pagoDe(6000)]),
          ]),
        ),
      );

      expect(_texto('Se acreditó al alquiler'), findsOneWidget);
      expect(find.textContaining('Retiró', findRichText: true), findsNothing);
    });

    testWidgets('un nombre larguísimo a 360×640 al 200 % no desborda la tarjeta', (tester) async {
      await montarAlquiler(
        tester,
        RepositorioDeAlquilerControlable(
          inicial: alquilerCon([
            campaniaCon(
              pagos: [
                pagoDe(
                  6000,
                  retiroNombre: 'María de los Ángeles Fernández de la Cruz Sánchez Villanueva',
                ),
              ],
            ),
          ]),
        ),
        tamano: const Size(360, 640),
        escala: 2,
      );

      expect(tester.takeException(), isNull);
    });

    test('un pago por validar nunca lleva el nombre', () {
      expect(
        FormatoAlquiler.explicacion(
          pagoDe(6000, estado: EstadoDePagoDeAlquiler.porValidar, retiroNombre: 'Marta Pérez'),
        ),
        'Espera la validación de tu coordinador',
      );
    });
  });
}
