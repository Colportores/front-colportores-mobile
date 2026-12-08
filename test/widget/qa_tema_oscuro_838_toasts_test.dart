// #838 (PR #849): los avisos «toast» de los artboards de agenda, mapa, notificaciones y transferencias
// (23A·05, 23C·03, 23C·05, 22C·03, 24A·04, 24A·05, 40B·04) con el tema oscuro puesto. El toast es el
// `SnackBar` de Material con el `inverseSurface` del tema (decisión del orquestador del 04/12, P1 del
// implementador, opción a: no cambia de diseño); lo que se mide acá es que el texto y el cuerpo se ven
// en oscuro y en claro con los textos reales de cada artboard.
import 'dart:math' as math;

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/agenda/presentation/textos_cancelar_agenda.dart';
import 'package:colportores_mobile/features/transferencias/presentation/textos_transferencias.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _razon(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

final _toasts = <String, String>{
  '23A·05 agendada': 'Agendada. La casa queda como «Entrevista agendada».',
  '23A·05 sin recordatorio':
      'Agendada, pero no pudimos programar el recordatorio. Revisá la visita en tu agenda.',
  '23C·03 modificada': 'Guardado. El recordatorio pasó a las 15:00.',
  '23C·05 cancelada': TextosCancelarAgenda.cancelada,
  '23C·05 cancelada con recordatorio': TextosCancelarAgenda.canceladaConRecordatorio,
  '22C·03 cobranza agendada': 'Cobranza agendada: mañana a las 10:00.',
  '24A·05 activadas sin conexión':
      'Activadas. Los recordatorios ya funcionan; los avisos de tu coordinador empiezan a llegar '
      'cuando haya conexión.',
  '24A·04 activadas': 'Notificaciones activadas.',
  '40B·04 cancelada': TextosTransferencias.transferenciaCancelada,
};

void main() {
  for (final oscuro in [false, true]) {
    for (final MapEntry(key: artboard, value: texto) in _toasts.entries) {
      testWidgets('dado el toast de $artboard, cuando el tema es ${oscuro ? 'oscuro' : 'claro'}, '
          'entonces el texto se lee (4,5:1) y pasa la guía de contraste', (tester) async {
        final semantica = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            theme: oscuro ? temaOscuro() : temaClaro(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto))),
                  child: const Text('mostrar'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('mostrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text(texto), findsOneWidget);
        final tema = Theme.of(tester.element(find.text(texto)));
        final cuerpo = tester.widget<Material>(
          find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first,
        );
        final fondo = cuerpo.color ?? tema.colorScheme.inverseSurface;
        final colorTexto =
            tester.widget<Text>(find.text(texto)).style?.color ??
            tema.snackBarTheme.contentTextStyle?.color ??
            tema.colorScheme.onInverseSurface;
        expect(
          _razon(colorTexto, fondo),
          greaterThanOrEqualTo(4.5),
          reason: '${_razon(colorTexto, fondo).toStringAsFixed(2)}:1',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      });
    }
  }
}
