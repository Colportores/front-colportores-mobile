// QA de accesibilidad de la vista 40 C y D (#549): las guías de Flutter (tamaño de toque de Android e iOS,
// etiqueta en cada toque y contraste del texto) en los 17 artboards, a 360×640 y 412×915, a 1,0× y 2,0×, en
// tema claro y oscuro. Con la letra de prueba (Ahem): el contraste con la letra real da falsos negativos.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista40_549_arnes.dart';
import '../../helpers/tema_de_prueba.dart';

const _tamanos = <({String nombre, Size tamano})>[
  (nombre: '360x640', tamano: telefonoChico858),
  (nombre: '412x915', tamano: telefonoGrande858),
];

Future<void> _guias(WidgetTester tester) async {
  final handle = tester.ensureSemantics();
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  handle.dispose();
}

void main() {
  usarFuentesReales = false;

  for (final oscuro in [false, true]) {
    for (final t in _tamanos) {
      for (final escala in [1.0, 2.0]) {
        group('Guías · ${oscuro ? 'tema oscuro' : 'tema claro'} · ${t.nombre} · ${escala}x', () {
          for (final id in estados858) {
            // Con la letra de prueba (Ahem, un ancho de 1 em por carácter) la hoja de libros que el armado de
            // 40D·07 abre desborda 2 px a 360×640 y 2,0×; con la letra real no (lo cubre la matriz del otro
            // archivo, 40D·03 y 40D·07 a ese tamaño).
            final ahemDesborda = id == '40D·07' && escala == 2.0 && t.tamano == telefonoChico858;
            testWidgets(id, skip: ahemDesborda, (tester) async {
              temaDeLasPruebas = oscuro ? temaOscuro : temaClaro;
              addTearDown(() => temaDeLasPruebas = temaClaro);
              await montarEstado858(tester, id, tamano: t.tamano, escala: escala);
              await tester.pump(const Duration(milliseconds: 400));
              await _guias(tester);
            });
          }
        });
      }
    }
  }

  group('Lector de pantalla', () {
    testWidgets('cada fila de «Mi stock» se anuncia con nombre, cuánto tiene y su estado', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·04', tamano: telefonoGrande858);
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp(r'Nuestros Hijos\. Tenés −3\..*Revisar')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp(r'Salud y Hogar\. Tenés 6')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('el aviso de error al guardar se anuncia solo (región viva)', (tester) async {
      await montarEstado858(tester, '40D·09');
      final handle = tester.ensureSemantics();
      final nodo = tester.getSemantics(find.byKey(const Key('ajustar_error')).first);
      expect(nodo.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
    });

    testWidgets('«Te queda» se lee como una sola frase', (tester) async {
      await montarEstado858(tester, '40D·02');
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Te queda: 10'), findsOneWidget);
      handle.dispose();
    });
  });
}
