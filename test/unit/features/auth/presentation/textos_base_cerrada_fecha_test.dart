// Vista 13, B·08 (HU-AUTH-009, #283): la fecha del último respaldo va relativa como en el diseño
// («hoy 21:00», «ayer 21:00») y absoluta si es más vieja (decisión P4 (3) del 04/12).
import 'package:colportores_mobile/features/auth/presentation/widgets/base_cerrada_13b.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ahora = DateTime(2026, 12, 4, 10, 30);

  group('TextosBaseCerrada.fechaDelRespaldo', () {
    test('dada una fecha de hoy, entonces dice «hoy» y la hora', () {
      expect(TextosBaseCerrada.fechaDelRespaldo(DateTime(2026, 12, 4, 3, 10), ahora), 'hoy 03:10');
    });

    test('dada una fecha de ayer, entonces dice «ayer» y la hora', () {
      expect(TextosBaseCerrada.fechaDelRespaldo(DateTime(2026, 12, 3, 21), ahora), 'ayer 21:00');
    });

    test('dada una fecha de ayer a medianoche pasada, entonces sigue siendo «ayer»', () {
      expect(
        TextosBaseCerrada.fechaDelRespaldo(
          DateTime(2026, 12, 3, 0, 5),
          DateTime(2026, 12, 4, 0, 1),
        ),
        'ayer 00:05',
      );
    });

    test('dada una fecha de hace más días, entonces va absoluta', () {
      expect(
        TextosBaseCerrada.fechaDelRespaldo(DateTime(2026, 12, 2, 23, 59), ahora),
        '02/12 a las 23:59',
      );
      expect(
        TextosBaseCerrada.fechaDelRespaldo(DateTime(2026, 10, 22, 3, 10), ahora),
        '22/10 a las 03:10',
      );
    });

    test('dado el primer día del mes, entonces «ayer» es el último del mes anterior', () {
      expect(
        TextosBaseCerrada.fechaDelRespaldo(DateTime(2026, 11, 30, 21), DateTime(2026, 12, 1, 8)),
        'ayer 21:00',
      );
    });
  });

  group('TextosBaseCerrada.sePierdeDespuesDe', () {
    test('dada una fecha de hoy, entonces «de hoy a las …»', () {
      expect(
        TextosBaseCerrada.sePierdeDespuesDe(DateTime(2026, 12, 4, 3, 10), ahora),
        'Se pierde lo que cargaste después de hoy a las 03:10 y no se subió.',
      );
    });

    test('dada una fecha de ayer, entonces el literal del diseño', () {
      expect(
        TextosBaseCerrada.sePierdeDespuesDe(DateTime(2026, 12, 3, 21), ahora),
        'Se pierde lo que cargaste después de ayer a las 21:00 y no se subió.',
      );
    });

    test('dada una fecha más vieja, entonces «del 22/10 a las 03:10»', () {
      expect(
        TextosBaseCerrada.sePierdeDespuesDe(DateTime(2026, 10, 22, 3, 10), ahora),
        'Se pierde lo que cargaste después del 22/10 a las 03:10 y no se subió.',
      );
    });
  });
}
