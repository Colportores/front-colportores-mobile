// QA #838 (PR #849): el grupo D de la vista 24 (24D·01 a 24D·04: la fila «Tipo de aviso», la hoja para
// elegirlo, el filtro activo y «sin avisos de ese tipo») en modo oscuro. Los tests del PR recorren los
// estados de 24C pero no llegan a estos cuatro, y `fila_tipo_de_aviso.dart` y `hojas_centro_notificaciones.dart`
// son archivos que el PR cambió.
import 'package:colportores_mobile/features/notificaciones/domain/entities/tipo_notificacion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/historial_notificaciones_falsos.dart';
import '../helpers/qa_tema_oscuro_838_arnes.dart';
import '../helpers/tema_oscuro_838_arnes.dart';

final _cambiar = find.byKey(const Key('filtro_cambiar'));
final _listo = find.byKey(const Key('filtro_hoja_listo'));
final _verTodos = find.byKey(const Key('filtro_ver_todos'));

Finder _opcion(TipoNotificacion tipo) => find.byKey(Key('filtro_opcion_${tipo.codigo}'));

/// Los cuatro artboards del grupo D del canvas «24 Notificaciones».
enum _Artboard {
  fila('24D·01 fila'),
  hoja('24D·02 hoja'),
  activo('24D·03 filtro activo'),
  vacio('24D·04 sin avisos de ese tipo');

  const _Artboard(this.rotulo);
  final String rotulo;
}

Future<void> _llevarA(WidgetTester tester, _Artboard artboard, Size tamano) async {
  await abrirCentro(tester, CentroArnes(avisos: avisosDelFiltro()), tamano: tamano);
  if (artboard == _Artboard.fila) return;
  await tester.tap(_cambiar);
  await tester.pumpAndSettle();
  if (artboard == _Artboard.hoja) return;
  final tipo = artboard == _Artboard.activo
      ? TipoNotificacion.ticketValidado
      : TipoNotificacion.ticketRechazado;
  await tester.ensureVisible(_opcion(tipo));
  await tester.tap(_opcion(tipo));
  await tester.pump();
  await tester.ensureVisible(_listo);
  await tester.tap(_listo);
  await tester.pumpAndSettle();
  if (artboard == _Artboard.vacio) {
    await tester.scrollUntilVisible(
      _verTodos,
      200,
      scrollable: find.descendant(of: centroLista, matching: find.byType(Scrollable)),
    );
    await tester.pump();
  }
}

void main() {
  for (final artboard in _Artboard.values) {
    for (final tamano in [telefono838, const Size(390, 2000)]) {
      testWidgets(
        'QA #838: dado ${artboard.rotulo} en modo oscuro a ${tamano.width.toInt()}x${tamano.height.toInt()}, '
        'cuando se ve, entonces no queda nada claro fijo y el texto cumple AA',
        (tester) async {
          usarTemaOscuroEnElTest();
          final semantica = tester.ensureSemantics();
          await _llevarA(tester, artboard, tamano);
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);
          expect(coloresClarosEnPantalla(tester), isEmpty, reason: 'colores claros fijos');
          expect(islasClaras(tester), isEmpty, reason: 'rellenos claros grandes');
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          semantica.dispose();
        },
      );
    }
  }
}
