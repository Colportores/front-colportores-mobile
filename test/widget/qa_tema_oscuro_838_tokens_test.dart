// QA #838 (PR #849): los pares de color del tema oscuro (y del claro) que las pantallas de agenda,
// notificaciones, cuenta, pedidos y transferencias dibujan, y el toast de «Notificaciones activadas».
// El contraste AA de 4,5:1 (texto) y de 3:1 (símbolos) se mide sobre los tokens, no sobre una captura.
import 'dart:math' as math;

import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/widgets/aviso_notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _razon(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

typedef _Par = (String, Color Function(ColoresColportaje c), Color Function(ColoresColportaje c));

/// Texto de un token sobre el relleno donde las pantallas lo dibujan.
final _textos = <_Par>[
  ('texto sobre tarjeta', (c) => c.texto, (c) => c.tarjeta),
  ('tinta sobre tarjeta', (c) => c.tinta, (c) => c.tarjeta),
  ('gris sobre tarjeta', (c) => c.gris, (c) => c.tarjeta),
  ('grisFuerte sobre tarjeta', (c) => c.grisFuerte, (c) => c.tarjeta),
  ('navy sobre tarjeta', (c) => c.navy, (c) => c.tarjeta),
  ('azul sobre tarjeta', (c) => c.azul, (c) => c.tarjeta),
  ('exito sobre tarjeta', (c) => c.exito, (c) => c.tarjeta),
  ('error sobre tarjeta', (c) => c.error, (c) => c.tarjeta),
  ('ambarTexto sobre tarjeta', (c) => c.ambarTexto, (c) => c.tarjeta),
  ('tinta sobre rellenoSuave', (c) => c.tinta, (c) => c.rellenoSuave),
  ('gris sobre rellenoSuave', (c) => c.gris, (c) => c.rellenoSuave),
  ('grisFuerte sobre rellenoSuave', (c) => c.grisFuerte, (c) => c.rellenoSuave),
  ('texto sobre seleccion', (c) => c.texto, (c) => c.seleccion),
  ('gris sobre seleccion', (c) => c.gris, (c) => c.seleccion),
  ('navy sobre azulFondo', (c) => c.navy, (c) => c.azulFondo),
  ('azul sobre azulFondo', (c) => c.azul, (c) => c.azulFondo),
  ('tinta sobre azulFondo', (c) => c.tinta, (c) => c.azulFondo),
  ('grisFuerte sobre azulFondo', (c) => c.grisFuerte, (c) => c.azulFondo),
  ('exito sobre exitoFondo', (c) => c.exito, (c) => c.exitoFondo),
  ('tinta sobre exitoFondo', (c) => c.tinta, (c) => c.exitoFondo),
  ('exito sobre exitoSuave', (c) => c.exito, (c) => c.exitoSuave),
  ('tinta sobre exitoSuave', (c) => c.tinta, (c) => c.exitoSuave),
  ('grisFuerte sobre exitoSuave', (c) => c.grisFuerte, (c) => c.exitoSuave),
  ('error sobre errorFondo', (c) => c.error, (c) => c.errorFondo),
  ('tinta sobre errorFondo', (c) => c.tinta, (c) => c.errorFondo),
  ('ambarTexto sobre ambarFondo', (c) => c.ambarTexto, (c) => c.ambarFondo),
  ('ambar sobre ambarFondo', (c) => c.ambar, (c) => c.ambarFondo),
  ('tinta sobre ambarFondo', (c) => c.tinta, (c) => c.ambarFondo),
  ('grisFuerte sobre ambarFondo', (c) => c.grisFuerte, (c) => c.ambarFondo),
  // Lo que se dibuja encima de un relleno de color (botones, círculos, chips llenos).
  ('sobreNavy sobre navy', (c) => c.sobreNavy, (c) => c.navy),
  ('sobreError sobre error', (c) => c.sobreError, (c) => c.error),
  ('sobreExito sobre exito', (c) => c.sobreExito, (c) => c.exito),
  ('sobreAmbarMarca sobre ambarMarca', (c) => c.sobreAmbarMarca, (c) => c.ambarMarca),
  ('sobreAvisoOscuro sobre avisoOscuro', (c) => c.sobreAvisoOscuro, (c) => c.avisoOscuro),
];

void main() {
  for (final MapEntry(key: paleta, value: c) in {
    'claro': ColoresColportaje.unica,
    'oscuro': ColoresColportaje.oscura,
  }.entries) {
    for (final (nombre, texto, fondo) in _textos) {
      testWidgets(
        'QA #838: dado el par «$nombre», cuando el tema es $paleta, entonces llega a 4,5:1',
        (tester) async {
          final r = _razon(texto(c), fondo(c));
          expect(r, greaterThanOrEqualTo(4.5), reason: '${r.toStringAsFixed(2)}:1');
        },
      );
    }
  }

  // El toast de «Notificaciones activadas.»: el glifo y el texto se ven sobre el toast en los dos temas.
  for (final oscuro in [false, true]) {
    testWidgets('QA #838: dado el toast de notificaciones activadas, cuando el tema es '
        '${oscuro ? 'oscuro' : 'claro'}, entonces el glifo y el texto se ven (3:1 y 4,5:1)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: oscuro ? temaOscuro() : temaClaro(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => avisarNotificacionesActivadas(
                  ScaffoldMessenger.of(context),
                  sinConexion: false,
                ),
                child: const Text('mostrar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mostrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final toast = find.byKey(const Key('notificaciones_activadas_aviso'));
      expect(toast, findsOneWidget);
      final tema = Theme.of(tester.element(toast));
      final fondo = tema.colorScheme.inverseSurface;
      final icono = tester.widget<Icon>(
        find.descendant(of: toast, matching: find.byIcon(Icons.check)),
      );
      final texto = tester
          .widget<Text>(
            find.descendant(of: toast, matching: find.text('Notificaciones activadas.')),
          )
          .style;
      final colorTexto =
          texto?.color ??
          tema.snackBarTheme.contentTextStyle?.color ??
          tema.colorScheme.onInverseSurface;

      expect(
        _razon(icono.color!, fondo),
        greaterThanOrEqualTo(3),
        reason: 'glifo ${icono.color} sobre $fondo',
      );
      expect(
        _razon(colorTexto, fondo),
        greaterThanOrEqualTo(4.5),
        reason: 'texto $colorTexto sobre $fondo',
      );
      if (!oscuro) expect(icono.color, const Color(0xFF9FD3AE), reason: 'el claro no cambia');
    });
  }
}
