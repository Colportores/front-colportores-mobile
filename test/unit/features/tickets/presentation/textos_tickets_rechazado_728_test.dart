import 'package:colportores_mobile/features/tickets/presentation/textos_tickets.dart';
import 'package:test/test.dart';

void main() {
  group('TextosTickets.rechazado (#728)', () {
    test('con motivo y con cobro vivo, el texto de siempre', () {
      expect(
        TextosTickets.rechazado('La foto no se lee'),
        'Tu coordinador lo rechazó: «La foto no se lee». No se acreditó.',
      );
    });

    test('sin motivo y sin cobro: dice solo lo que se sabe, sin decir que el cobro se anuló', () {
      final texto = TextosTickets.rechazado(null, sinCobro: true);

      expect(texto, 'Tu coordinador lo rechazó. No se acreditó. ${TextosTickets.ticketSinCobro}');
      expect(texto, isNot(contains('se anuló')));
    });

    test('con motivo y sin cobro, el mismo texto neutro', () {
      final texto = TextosTickets.rechazado('No se lee', sinCobro: true);

      expect(texto, endsWith(TextosTickets.ticketSinCobro));
      expect(texto, isNot(contains('se anuló')));
    });

    test('solo con el cobro anulado se dice que se anuló', () {
      expect(
        TextosTickets.rechazado(null, sinCobro: true, cobroAnulado: true),
        'Tu coordinador lo rechazó. No se acreditó. '
        '${TextosTickets.cobroAnuladoSinNadaQueCargar}',
      );
    });

    test('los dos avisos guían: dicen qué pasa y que no hay nada que volver a cargar', () {
      for (final aviso in [
        TextosTickets.ticketSinCobro,
        TextosTickets.cobroAnuladoSinNadaQueCargar,
      ]) {
        expect(aviso, contains('no hay nada que volver a cargar'));
      }
    });
  });
}
