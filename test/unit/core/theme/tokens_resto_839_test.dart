// Los tokens que suma #839 (ámbar de lo pendiente y de los avisos): cada par de color que se lee cumple
// WCAG AA en las dos paletas, la paleta clara conserva los colores de antes y catálogo, respaldo,
// auth y el resto ya no dibujan colores fijos.
import 'dart:io';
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
  group('contraste AA de los tokens de #839, en las dos paletas', () {
    for (final (nombre, tema, c) in [
      ('clara', temaClaro(), ColoresColportaje.unica),
      ('oscura', temaOscuro(), ColoresColportaje.oscura),
    ]) {
      final fondo = tema.colorScheme.surface;
      // (qué se lee, color de adelante, color de atrás, mínimo)
      final pares = <(String, Color, Color, double)>[
        ('número sobre la marca ámbar de pendientes', c.sobreAmbarFuerte, c.ambarFuerte, 4.5),
        ('texto sobre la tarjeta del aviso de pendientes', c.texto, c.tarjeta, 4.5),
        ('borde ámbar de pendientes sobre la tarjeta', c.ambarFuerte, c.tarjeta, 3.0),
        ('borde ámbar de pendientes sobre el fondo', c.ambarFuerte, fondo, 3.0),
        ('ámbar de pendientes como texto sobre la tarjeta', c.ambarFuerte, c.tarjeta, 4.5),
        ('borde ámbar de aviso sobre el fondo del aviso', c.ambarBorde, c.sobreAmbarAviso, 3.0),
        ('borde ámbar de aviso sobre la tarjeta', c.ambarBorde, c.tarjeta, 3.0),
        ('texto sobre el fondo del aviso ámbar', c.texto, c.sobreAmbarAviso, 4.5),
        ('marca del aviso ámbar de Drive', c.sobreAmbarFuerte, c.ambarDrive, 4.5),
        ('ayuda del campo de búsqueda sobre la tarjeta', c.grisEstado, c.tarjeta, 4.5),
        (
          'texto del aviso de error de mapas sobre su fondo',
          c.errorTintaMapas,
          c.errorFondoMapas,
          4.5,
        ),
        // El signo del círculo ámbar de los avisos de precios y de «enlace vencido»: en el claro es el
        // blanco cálido del canvas sobre `#A98330` (3,5:1, glifo grande y en negrita); en el oscuro, 4,5:1.
        ('signo sobre el círculo ámbar de aviso', c.sobreAmbarAviso, c.ambarBorde, 3.0),
      ];
      for (final (que, delante, atras, minimo) in pares) {
        test('$nombre: $que ≥ $minimo:1', () {
          expect(_contraste(delante, atras), greaterThanOrEqualTo(minimo));
        });
      }
    }

    test('oscura: el signo del círculo ámbar de aviso llega a 4,5:1', () {
      const c = ColoresColportaje.oscura;
      expect(_contraste(c.sobreAmbarAviso, c.ambarBorde), greaterThanOrEqualTo(4.5));
      expect(_contraste(c.sobreAmbarFuerte, c.ambarFuerte), greaterThanOrEqualTo(4.5));
    });
  });

  group('la paleta clara no cambió', () {
    test('dados los tokens de #839, cuando se lee el claro, entonces son los colores de antes', () {
      const c = ColoresColportaje.unica;
      expect(c.ambarFuerte, const Color(0xFF8A6A22));
      expect(c.sobreAmbarFuerte, const Color(0xFFFFFFFF));
      expect(c.ambarBorde, const Color(0xFFA98330));
      expect(c.sobreAmbarAviso, const Color(0xFFFFFDF6));
      expect(c.grisEstado, const Color(0xFF6B7688));
      expect(c.ambarDrive, const Color(0xFF8A6A12));
      expect(c.errorFondoMapas, const Color(0xFFFBE9E6));
      expect(c.errorTintaMapas, const Color(0xFF8A1C12));
    });

    test(
      'dados dos paletas, cuando se interpola a la mitad, entonces los tokens nuevos quedan en el medio',
      () {
        final medio = ColoresColportaje.unica.lerp(ColoresColportaje.oscura, 0.5);
        expect(
          medio.ambarFuerte,
          Color.lerp(const Color(0xFF8A6A22), const Color(0xFFE0B43C), 0.5),
        );
        final otra = ColoresColportaje.unica.copyWith(ambarBorde: const Color(0xFF00FF00));
        expect(otra.ambarBorde, const Color(0xFF00FF00));
        expect(otra.ambarFuerte, ColoresColportaje.unica.ambarFuerte);
      },
    );
  });

  group('colores fijos en catálogo, respaldo, auth y el resto', () {
    final fijo = RegExp(r'Color\(0x|Colors\.(white|black|grey|red|green|blue|amber|orange|yellow)');
    // Lo único que queda fijo, con su motivo.
    final permitidos = {
      // Tapa de las hojas (`barrierColor`): oscurece lo de atrás con cualquier tema.
      'lib/features/catalogo/presentation/widgets/hoja_detalle_combo.dart': 1,
      'lib/features/catalogo/presentation/widgets/hoja_otra_ciudad.dart': 1,
      // El aviso «Listo» es de color inverso al tema: su tilde verde claro sale de ahí.
      'lib/features/sincronizacion/presentation/pages/sincronizacion_page.dart': 1,
    };

    for (final area in [
      'catalogo',
      'respaldo',
      'auth',
      'configuracion',
      'depositos',
      'sincronizacion',
      'tiles',
      'jornada',
    ]) {
      test('dada el área $area, cuando se buscan colores fijos, entonces no queda ninguno', () {
        final encontrados = <String>[];
        final dir = Directory('lib/features/$area');
        for (final f in dir.listSync(recursive: true).whereType<File>()) {
          if (!f.path.endsWith('.dart')) continue;
          final ruta = f.path.replaceAll(r'\', '/');
          var n = 0;
          for (final linea in f.readAsLinesSync()) {
            final sinComentario = linea.split('//').first;
            if (fijo.hasMatch(sinComentario)) n++;
          }
          if (n > (permitidos[ruta] ?? 0)) encontrados.add('$ruta ($n)');
        }
        expect(encontrados, isEmpty, reason: 'Colores fijos fuera de los tokens del tema');
      });
    }
  });
}
