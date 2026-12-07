// QA de accesibilidad de «Ajustar stock» desde el aviso de descuadre (#859, PR #860): las guías de Flutter (tamaño
// de toque de Android e iOS, etiqueta en cada toque y contraste del texto) en el aviso de 40C·04 y en el ajuste que
// llega con el libro elegido, solo y con el ajuste armado, a 360×640 y 412×915, a 1,0× y 2,0×, en tema claro y
// oscuro. Con la letra de prueba (Ahem): el contraste con la letra real da falsos negativos.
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
          setUp(() => temaDeLasPruebas = oscuro ? temaOscuro : temaClaro);
          tearDown(() => temaDeLasPruebas = temaClaro);

          testWidgets('el aviso de descuadre (40C·04)', (tester) async {
            await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala);
            await tester.pump(const Duration(milliseconds: 400));
            await _guias(tester);
          });

          testWidgets('el ajuste que llega con el libro elegido (40D·01)', (tester) async {
            await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala);
            await tocarEnStock(tester, find.text('Ajustar stock'));
            await tester.pump(const Duration(milliseconds: 400));
            await _guias(tester);
          });

          testWidgets('el ajuste armado (entran 5, «Conteo»)', (tester) async {
            await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala);
            await tocarEnStock(tester, find.text('Ajustar stock'));
            await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
            await tester.pump(const Duration(milliseconds: 400));
            await _guias(tester);
          });

          testWidgets('salen más de los que hay (aviso rojo)', (tester) async {
            await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala);
            await tocarEnStock(tester, find.text('Ajustar stock'));
            await armarAjuste(tester, cantidad: 1, motivo: 'Conteo', salen: true);
            await tester.pump(const Duration(milliseconds: 400));
            await _guias(tester);
          });
        });
      }
    }
  }
}
