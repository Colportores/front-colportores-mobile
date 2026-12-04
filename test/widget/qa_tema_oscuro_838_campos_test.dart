// QA #838 (PR #849): el campo de nota de «Agendar visita» (23A) y de «Modificar agenda» (23C·02) es el
// `CampoPersona` del mapa, que se rellena con `Colors.white`. En modo oscuro el texto que escribe la
// persona toma el color claro del tema (`onSurface`) y queda blanco sobre blanco: no se lee lo que
// escribió ni la nota que ya tenía. Los tests del PR no lo ven porque no escriben nada en el campo y la
// guía de contraste de Flutter no mira el texto de un campo editable.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_vista23_408_arnes.dart'
    as agendar
    show Estado408, llegarA, usarFuentesReales408;
import '../helpers/qa_vista23_409_arnes.dart' show Estado409, llegarA409;
import '../helpers/tema_oscuro_838_arnes.dart';

double _razon(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// El color con el que se dibuja lo escrito en el campo de nota y el relleno del campo.
void _comprobarCampoDeNota(WidgetTester tester) {
  final campo = find.byWidgetPredicate((w) => w is TextField && w.decoration?.fillColor != null);
  expect(campo, findsWidgets, reason: 'el campo de nota está en pantalla');
  final textField = tester.widget<TextField>(campo.first);
  final editable = tester.widget<EditableText>(
    find.descendant(of: campo.first, matching: find.byType(EditableText)).first,
  );
  final fondo = textField.decoration?.fillColor ?? Colors.transparent;
  final texto = editable.style.color!;
  expect(
    _razon(texto, fondo),
    greaterThanOrEqualTo(4.5),
    reason: 'texto $texto sobre el relleno $fondo del campo de nota en oscuro',
  );
}

void main() {
  agendar.usarFuentesReales408 = false;

  testWidgets(
    'QA #838: dado «Agendar visita» (23A·01) en modo oscuro, cuando la persona escribe una nota, '
    'entonces lo escrito se lee sobre el campo (4,5:1)',
    (tester) async {
      usarTemaOscuroEnElTest();
      await agendar.llegarA(tester, agendar.Estado408.e01Entrevista, tamano: telefono838);
      await tester.enterText(find.byType(TextField).first, 'Pidió volver con el esposo');
      await tester.pump();
      _comprobarCampoDeNota(tester);
    },
    // QA #838: el campo de nota de «Agendar visita» es blanco con letra clara en oscuro (blanco sobre blanco).
    skip: true,
  );

  testWidgets(
    'QA #838: dado «Modificar agenda» (23C·02) en modo oscuro, cuando la agenda ya tiene una nota, '
    'entonces la nota se lee sobre el campo (4,5:1)',
    (tester) async {
      usarTemaOscuroEnElTest();
      await llegarA409(tester, Estado409.m02Modificar, tamano: telefono838);
      _comprobarCampoDeNota(tester);
    },
    // QA #838: el campo de nota de «Modificar agenda» es blanco con letra clara en oscuro (blanco sobre blanco).
    skip: true,
  );
}
