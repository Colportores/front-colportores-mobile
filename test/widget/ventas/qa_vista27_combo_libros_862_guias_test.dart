// QA de accesibilidad de «Combos: elegir el libro dentro del rango» (vista 27A·02/03/04/05/06, #862,
// PR #864): las cuatro guías de Flutter (tamaño de toque de Android e iOS, etiquetas y contraste) en
// cada estado del armado, 360×640 y 412×915, texto 1,0 y 2,0. Va aparte de
// `qa_vista27_combo_libros_862_test.dart` porque la guía de contraste da falsos negativos con las
// fuentes reales (se usa la fuente de prueba).
import 'package:colportores_mobile/features/ventas/presentation/formato_venta.dart'
    show TextosVenta;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_combo_libros_862_arnes.dart';
import '../../helpers/qa_vista27_venta_158_arnes.dart';

void main() {
  setUpAll(() => usarFuentesReales408 = false);
  tearDownAll(() => usarFuentesReales408 = true);

  const tamanos = {'360x640': chico531, '412x915': grande531};

  group('Guías de accesibilidad por estado', () {
    for (final estado in EstadoCombo862.values) {
      for (final t in tamanos.entries) {
        for (final escala in const [1.0, 2.0]) {
          testWidgets('${estado.titulo} · ${t.key} · ×$escala', (tester) async {
            final semantica = tester.ensureSemantics();
            await llegarCombo862(tester, estado, tamano: t.value, escala: escala);
            // Con la fuente de prueba (más ancha que Inter) algo puede desbordar a 2,0: el overflow
            // se mide con las fuentes reales en `qa_vista27_combo_libros_862_test.dart`.
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            semantica.dispose();
          });
        }
      }
    }
  });

  group('Semántica de lo que se anuncia', () {
    testWidgets('cada lugar de libro es un botón con nombre y dice si está por elegir', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await llegarCombo862(tester, EstadoCombo862.unLibro, tamano: grande531);
      for (final n in [1, 2]) {
        final nodo = tester.getSemantics(find.text(TextosVenta.elegirDelCatalogo).at(n - 1));
        expect(nodo.label, contains(TextosVenta.elegirDelCatalogo));
        expect(nodo.label, contains(TextosVenta.libroN(n)));
        expect(nodo.flagsCollection.isButton, isTrue);
      }
      semantica.dispose();
    });

    testWidgets('el aviso «No hay libros para elegir…» está en el árbol de semántica', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await llegarCombo862(tester, EstadoCombo862.sinLibros);
      final nodo = tester.getSemantics(find.byKey(const Key('armar_sin_libros')));
      expect(nodo.label, contains(TextosVenta.sinLibrosParaElegir));
      expect(nodo.flagsCollection.isLiveRegion, isTrue, reason: 'el lector lo anuncia');
      semantica.dispose();
    });

    testWidgets('«Agregar a la venta» apagado se anuncia como deshabilitado y con la nota', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await llegarCombo862(tester, EstadoCombo862.unLibro);
      expect(
        tester.getSemantics(cta531),
        isSemantics(isButton: true, isEnabled: false, hasEnabledState: true),
      );
      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
      semantica.dispose();
    });
  });
}
