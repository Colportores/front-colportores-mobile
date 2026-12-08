// Tamaños de la vista 30 C (#422 y #587, PR #844): cada estado a 320×568, 360×640 y 412×915, con el texto al
// 100 %, 150 % y 200 %: sin desborde (ningún `RenderFlex overflowed`) y sin texto cortado. Con las fuentes reales
// y, con `--dart-define=QA_CAPTURAS=true`, una captura por estado.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_corregir_cobro_844_arnes.dart';
import '../../helpers/tema_de_prueba.dart';

void main() {
  const tamanos = [Size(320, 568), chico844, grande844];
  for (final tamano in tamanos) {
    for (final escala in const [1.0, 1.5, 2.0]) {
      for (final estado in Estado844.values) {
        testWidgets(
          '${estado.rotulo} · ${sufijo844(tamano, escala)}: sin desborde ni texto cortado',
          (tester) async {
            final l = await llegarA844(tester, estado, tamano, escala);
            expect(tester.takeException(), isNull);
            sinTextoCortado844(tester);
            if (escala != 1.5) {
              await capturar844(tester, '${estado.archivo}_${sufijo844(tamano, escala)}');
            }
            await liberar844(tester, l);
          },
        );
      }
    }
  }

  // Tema oscuro (#837): cada estado a 412×915 y 360×640 al 100 %, sin desborde ni texto cortado y con captura.
  group('tema oscuro', () {
    setUp(() => temaDeLasPruebas = temaOscuro);
    tearDown(() => temaDeLasPruebas = temaClaro);
    for (final tamano in const [chico844, grande844]) {
      for (final estado in Estado844.values) {
        testWidgets(
          'OSCURO ${estado.rotulo} · ${sufijo844(tamano, 1)}: sin desborde ni texto cortado',
          (tester) async {
            final l = await llegarA844(tester, estado, tamano, 1);
            expect(tester.takeException(), isNull);
            sinTextoCortado844(tester);
            await capturar844(tester, 'oscuro_${estado.archivo}_${sufijo844(tamano, 1)}');
            await liberar844(tester, l);
          },
        );
      }
    }
  });
}
