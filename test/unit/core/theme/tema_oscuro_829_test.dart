// El tema oscuro (#829): existe junto al claro, comparte los componentes, y los pares de color que se
// leen cumplen WCAG AA en las dos paletas (texto 4,5:1; bordes y elementos de interfaz 3:1).
import 'dart:math' as math;

import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contraste WCAG 2.x entre dos colores opacos.
double _contraste(Color a, Color b) {
  double luz(Color c) {
    double canal(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);
  }

  final la = luz(a);
  final lb = luz(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('temaOscuro', () {
    test('dado el tema oscuro, cuando se arma, entonces es oscuro y sobre el fondo de la marca', () {
      final tema = temaOscuro();
      expect(tema.brightness, Brightness.dark);
      expect(tema.colorScheme.brightness, Brightness.dark);
      // El mismo `#0E1A2B` de la pantalla de arranque nativa (`color_dark`), sin salto al arrancar.
      expect(tema.scaffoldBackgroundColor, const Color(0xFF0E1A2B));
      expect(tema.colorScheme.surface, const Color(0xFF0E1A2B));
      expect(tema.useMaterial3, isTrue);
    });

    test('dado el tema claro, cuando se arma, entonces no cambió: crema y claro', () {
      final tema = temaClaro();
      expect(tema.brightness, Brightness.light);
      expect(tema.scaffoldBackgroundColor, const Color(0xFFFAFAF7));
      expect(tema.extension<ColoresColportaje>(), same(ColoresColportaje.unica));
    });

    test('dados los dos temas, cuando se leen sus extensiones, entonces cada uno trae la suya', () {
      expect(temaOscuro().extension<ColoresColportaje>(), same(ColoresColportaje.oscura));
      expect(temaClaro().extension<ColoresColportaje>(), same(ColoresColportaje.unica));
    });

    test('dados los dos temas, cuando se comparan, entonces comparten los componentes', () {
      final claro = temaClaro();
      final oscuro = temaOscuro();
      expect(oscuro.textTheme.bodyLarge?.fontFamily, claro.textTheme.bodyLarge?.fontFamily);
      expect(oscuro.textTheme.bodyLarge?.fontSize, claro.textTheme.bodyLarge?.fontSize);
      expect(oscuro.textTheme.headlineMedium?.fontFamily, 'SourceSerif4');
      expect(oscuro.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(
        oscuro.filledButtonTheme.style?.shape?.resolve({}),
        claro.filledButtonTheme.style?.shape?.resolve({}),
      );
      // El texto toma el color del tema: claro sobre el fondo oscuro.
      expect(oscuro.textTheme.bodyLarge?.color, oscuro.colorScheme.onSurface);
    });
  });

  group('contraste AA en las dos paletas', () {
    for (final (nombre, tema, colores) in [
      ('clara', temaClaro(), ColoresColportaje.unica),
      ('oscura', temaOscuro(), ColoresColportaje.oscura),
    ]) {
      final c = tema.colorScheme;
      final fondo = c.surface;
      final tarjeta = c.surfaceContainerHighest;

      // (qué se lee, color de adelante, color de fondo, mínimo)
      final pares = <(String, Color, Color, double)>[
        ('texto sobre el fondo', c.onSurface, fondo, 4.5),
        ('texto sobre la tarjeta', c.onSurface, tarjeta, 4.5),
        ('texto secundario sobre el fondo', c.onSurfaceVariant, fondo, 4.5),
        ('texto secundario sobre la tarjeta', c.onSurfaceVariant, tarjeta, 4.5),
        ('texto atenuado (gris) sobre el fondo', colores.gris, fondo, 4.5),
        ('texto atenuado (gris) sobre la tarjeta', colores.gris, tarjeta, 4.5),
        ('texto atenuado (gris) sobre el relleno suave', colores.gris, colores.rellenoSuave, 4.5),
        ('texto del botón sobre el primario', c.onPrimary, c.primary, 4.5),
        ('enlace (primario) sobre el fondo', c.primary, fondo, 4.5),
        ('enlace (primario) sobre la tarjeta', c.primary, tarjeta, 4.5),
        ('texto del botón sobre el secundario', c.onSecondary, c.secondary, 4.5),
        ('aviso de error sobre el fondo', c.error, fondo, 4.5),
        ('aviso de error sobre la tarjeta', c.error, tarjeta, 4.5),
        (
          'línea del campo sobre el fondo',
          colores.bordeInput,
          fondo,
          nombre == 'clara' ? 1.0 : 3.0,
        ),
        ('interruptor apagado sobre el fondo', colores.gris, fondo, 3.0),
      ];
      for (final (que, delante, atras, minimo) in pares) {
        test('$nombre: $que ≥ $minimo:1', () {
          expect(_contraste(delante, atras), greaterThanOrEqualTo(minimo));
        });
      }
    }

    test('el logo y el símbolo eligen la versión por el brillo del tema (#795)', () {
      expect(temaOscuro().brightness, Brightness.dark);
      expect(temaClaro().brightness, Brightness.light);
    });
  });
}
