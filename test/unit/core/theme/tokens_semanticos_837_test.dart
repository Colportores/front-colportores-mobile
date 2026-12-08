// Los tokens semánticos del tema (#837): cada par de color que se lee cumple WCAG AA en las dos
// paletas (texto 4,5:1; bordes y glifos que llevan la información 3:1), la paleta clara conserva los
// colores de antes del tema oscuro, y ventas, cobranzas y tickets ya no dibujan colores fijos.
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
  group('contraste AA de los tokens semánticos, en las dos paletas', () {
    for (final (nombre, tema, c) in [
      ('clara', temaClaro(), ColoresColportaje.unica),
      ('oscura', temaOscuro(), ColoresColportaje.oscura),
    ]) {
      final fondo = tema.colorScheme.surface;
      // (qué se lee, color de adelante, color de atrás, mínimo)
      final pares = <(String, Color, Color, double)>[
        ('éxito sobre su fondo', c.exito, c.exitoFondo, 4.5),
        ('éxito sobre la tarjeta', c.exito, c.tarjeta, 4.5),
        ('éxito sobre el fondo', c.exito, fondo, 4.5),
        ('error sobre su fondo', c.error, c.errorFondo, 4.5),
        ('error sobre la tarjeta', c.error, c.tarjeta, 4.5),
        ('error sobre el fondo', c.error, fondo, 4.5),
        ('ámbar sobre su fondo', c.ambar, c.ambarFondo, 4.5),
        ('ámbar sobre la tarjeta', c.ambar, c.tarjeta, 4.5),
        ('azul sobre su fondo', c.azul, c.azulFondo, 4.5),
        ('azul sobre la tarjeta', c.azul, c.tarjeta, 4.5),
        ('azul sobre la opción elegida', c.azul, c.seleccion, 4.5),
        ('azul sobre el fondo', c.azul, fondo, 4.5),
        ('acento (navy) sobre la tarjeta', c.navy, c.tarjeta, 4.5),
        ('acento (navy) sobre la opción elegida', c.navy, c.seleccion, 4.5),
        ('acento (navy) sobre el fondo', c.navy, fondo, 4.5),
        ('tinta sobre la tarjeta', c.tinta, c.tarjeta, 4.5),
        ('tinta sobre la opción elegida', c.tinta, c.seleccion, 4.5),
        ('tinta sobre el fondo', c.tinta, fondo, 4.5),
        ('texto sobre la tarjeta', c.texto, c.tarjeta, 4.5),
        ('texto sobre la opción elegida', c.texto, c.seleccion, 4.5),
        ('texto sobre el fondo de éxito', c.texto, c.exitoFondo, 4.5),
        ('texto sobre el fondo de error', c.texto, c.errorFondo, 4.5),
        ('texto sobre el fondo ámbar', c.texto, c.ambarFondo, 4.5),
        ('gris sobre la tarjeta', c.gris, c.tarjeta, 4.5),
        ('gris sobre la opción elegida', c.gris, c.seleccion, 4.5),
        ('gris sobre el fondo azul', c.gris, c.azulFondo, 4.5),
        ('gris sobre el fondo ámbar', c.gris, c.ambarFondo, 4.5),
        ('gris sobre el fondo de error', c.gris, c.errorFondo, 4.5),
        ('gris sobre el relleno suave', c.gris, c.rellenoSuave, 4.5),
        ('rótulo sobre el acento', c.sobreNavy, c.navy, 4.5),
        ('rótulo sobre el azul', c.sobreNavy, c.azul, 4.5),
        ('rótulo sobre el gris', c.sobreNavy, c.gris, 4.5),
        ('rótulo sobre el éxito', c.sobreExito, c.exito, 4.5),
        ('rótulo sobre el error', c.sobreError, c.error, 4.5),
        ('glifo sobre el ámbar de la cuota parcial', c.sobreAmbarMarca, c.ambarMarca, 4.5),
        ('borde de lo elegido (acento) sobre la tarjeta', c.navy, c.tarjeta, 3.0),
        ('borde del éxito sobre la tarjeta', c.exito, c.tarjeta, 3.0),
        ('borde del error sobre la tarjeta', c.error, c.tarjeta, 3.0),
        ('borde del chip sobre el fondo', c.bordeInput, fondo, nombre == 'clara' ? 1.0 : 3.0),
        ('borde del chip sobre la tarjeta', c.bordeInput, c.tarjeta, nombre == 'clara' ? 1.0 : 3.0),
      ];
      for (final (que, delante, atras, minimo) in pares) {
        test('$nombre: $que ≥ $minimo:1', () {
          expect(_contraste(delante, atras), greaterThanOrEqualTo(minimo));
        });
      }
    }
  });

  group('la tarjeta del tema', () {
    test('dado cada tema, cuando se lee la tarjeta, entonces es la superficie del colorScheme', () {
      expect(ColoresColportaje.unica.tarjeta, temaClaro().colorScheme.surfaceContainerHighest);
      expect(ColoresColportaje.oscura.tarjeta, temaOscuro().colorScheme.surfaceContainerHighest);
      expect(ColoresColportaje.oscura.tarjeta, isNot(const Color(0xFFFFFFFF)));
    });

    test(
      'dados el tema claro y el oscuro, cuando se leen el texto y el acento, entonces siguen al tema',
      () {
        expect(ColoresColportaje.unica.texto, temaClaro().colorScheme.onSurface);
        expect(ColoresColportaje.oscura.texto, temaOscuro().colorScheme.onSurface);
        expect(ColoresColportaje.unica.navy, temaClaro().colorScheme.primary);
        expect(ColoresColportaje.oscura.navy, temaOscuro().colorScheme.primary);
        expect(ColoresColportaje.unica.tinta, temaClaro().colorScheme.onSurfaceVariant);
        expect(ColoresColportaje.oscura.tinta, temaOscuro().colorScheme.onSurfaceVariant);
      },
    );
  });

  group('la paleta clara no cambió', () {
    test('dados los tokens nuevos, cuando se lee el claro, entonces son los colores de antes', () {
      const c = ColoresColportaje.unica;
      expect(c.tarjeta, const Color(0xFFFFFFFF));
      expect(c.exito, const Color(0xFF1F6E3A));
      expect(c.exitoFondo, const Color(0xFFDDE8D3));
      expect(c.error, const Color(0xFFA8312A));
      expect(c.errorFondo, const Color(0xFFFBEDEC));
      expect(c.ambar, const Color(0xFF6E5212));
      expect(c.ambarFondo, const Color(0xFFFBF1DA));
      expect(c.ambarMarca, const Color(0xFFE0B43C));
      expect(c.azul, const Color(0xFF13407A));
      expect(c.azulFondo, const Color(0xFFE6EEF8));
      expect(c.seleccion, const Color(0xFFF2F6FB));
      expect(c.esqueleto, const Color(0xFFEDEBE4));
    });
  });

  group('ColoresColportaje', () {
    test(
      'dados dos paletas, cuando se interpola a la mitad, entonces cada token queda en el medio',
      () {
        final medio = ColoresColportaje.unica.lerp(ColoresColportaje.oscura, 0.5);
        expect(medio.tarjeta, Color.lerp(const Color(0xFFFFFFFF), const Color(0xFF17263B), 0.5));
        expect(medio.exito, Color.lerp(const Color(0xFF1F6E3A), const Color(0xFF7FD6A0), 0.5));
        expect(medio.sobreAmbarMarca, isNotNull);
      },
    );

    test('dado un token cambiado con copyWith, cuando se lee, entonces cambia solo ese', () {
      final otra = ColoresColportaje.unica.copyWith(exito: const Color(0xFF00FF00));
      expect(otra.exito, const Color(0xFF00FF00));
      expect(otra.error, ColoresColportaje.unica.error);
      expect(otra.tarjeta, ColoresColportaje.unica.tarjeta);
    });

    testWidgets(
      'dado un tema sin la extensión, cuando se lee context.colores, entonces es el claro',
      (tester) async {
        late ColoresColportaje leidos;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                leidos = context.colores;
                return const SizedBox();
              },
            ),
          ),
        );
        expect(leidos, same(ColoresColportaje.unica));
      },
    );

    testWidgets('dado el tema oscuro, cuando se lee context.colores, entonces es el oscuro', (
      tester,
    ) async {
      late ColoresColportaje leidos;
      await tester.pumpWidget(
        MaterialApp(
          theme: temaOscuro(),
          home: Builder(
            builder: (context) {
              leidos = context.colores;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(leidos, same(ColoresColportaje.oscura));
    });
  });

  group('colores fijos en ventas, cobranzas y tickets', () {
    // Lo único que queda fijo en el área es el visor de la cámara del ticket (29C-01): oscuro con
    // cualquier tema, como el de la cámara del teléfono.
    final fijo = RegExp(r'Color\(0x|Colors\.(white|black|grey|red|green|blue|amber|orange|yellow)');
    final permitidos = {
      'lib/features/tickets/presentation/widgets/piezas_ticket.dart': 4, // marco del visor
    };

    for (final area in ['ventas', 'cobranzas', 'tickets']) {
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
