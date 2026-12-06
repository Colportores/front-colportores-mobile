// Los dos fondos de aviso que pasaron a token en #838: en la paleta clara conservan el valor de antes
// (`#F3F8EF` del aviso de éxito de «Pedir pedido» y `#FFFDF6` del aviso de advertencia de las
// notificaciones) y, en las dos paletas, lo que se lee encima cumple WCAG AA.
import 'dart:math' as math;

import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
  test('dada la paleta clara, entonces los dos fondos de aviso son los de antes', () {
    expect(ColoresColportaje.unica.exitoAviso, const Color(0xFFF3F8EF));
    expect(ColoresColportaje.unica.ambarAviso, const Color(0xFFFFFDF6));
  });

  test('dada la paleta oscura, entonces los fondos de aviso no son los claros', () {
    expect(ColoresColportaje.oscura.exitoAviso, ColoresColportaje.oscura.exitoFondo);
    expect(ColoresColportaje.oscura.ambarAviso, ColoresColportaje.oscura.ambarFondo);
  });

  for (final (nombre, tema, c) in [
    ('clara', temaClaro(), ColoresColportaje.unica),
    ('oscura', temaOscuro(), ColoresColportaje.oscura),
  ]) {
    test('en la paleta $nombre el texto y el glifo del aviso de éxito se leen (AA)', () {
      expect(_contraste(c.exito, c.exitoAviso), greaterThanOrEqualTo(4.5));
      expect(_contraste(tema.colorScheme.onSurface, c.exitoAviso), greaterThanOrEqualTo(4.5));
    });

    test('en la paleta $nombre el texto del aviso de advertencia se lee y su borde se ve (AA)', () {
      expect(_contraste(tema.colorScheme.onSurface, c.ambarAviso), greaterThanOrEqualTo(4.5));
      expect(_contraste(c.ambarBorde, c.ambarAviso), greaterThanOrEqualTo(3));
    });
  }
}
