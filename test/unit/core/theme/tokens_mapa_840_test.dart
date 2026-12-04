// Los tokens del tema que suma el mapa (#840): cada par de color que se lee cumple WCAG AA en las dos
// paletas, la paleta clara conserva los colores de antes del tema oscuro, y el área del mapa ya no
// dibuja colores claros fijos fuera de lo que va sobre la cartografía.
import 'dart:io';
import 'dart:math' as math;

import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_con_deshacer.dart'
    show ColoresAvisoDeshacer;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_alta.dart'
    show ColoresAlta;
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
  group('contraste AA de los tokens del mapa, en las dos paletas', () {
    for (final (nombre, tema, c) in [
      ('clara', temaClaro(), ColoresColportaje.unica),
      ('oscura', temaOscuro(), ColoresColportaje.oscura),
    ]) {
      final fondo = tema.colorScheme.surface;
      // (qué se lee, color de adelante, color de atrás, mínimo)
      final pares = <(String, Color, Color, double)>[
        ('texto ámbar sobre la tarjeta', c.ambarTexto, c.tarjeta, 4.5),
        ('texto ámbar sobre el fondo', c.ambarTexto, fondo, 4.5),
        ('texto ámbar sobre su fondo', c.ambarTexto, c.ambarFondo, 4.5),
        ('gris fuerte sobre la tarjeta', c.grisFuerte, c.tarjeta, 4.5),
        ('gris fuerte sobre el fondo', c.grisFuerte, fondo, 4.5),
        ('gris fuerte sobre el borde suave', c.grisFuerte, c.borde, 4.5),
        ('gris fuerte sobre la opción elegida', c.grisFuerte, c.seleccion, 4.5),
        ('éxito sobre su fondo suave', c.exito, c.exitoSuave, 4.5),
        ('texto sobre el fondo suave de éxito', c.texto, c.exitoSuave, 4.5),
        ('tinta sobre el fondo suave de éxito', c.tinta, c.exitoSuave, 4.5),
        ('borde ámbar sobre la tarjeta', c.ambarBorde, c.tarjeta, 3.0),
        ('borde ámbar sobre el fondo', c.ambarBorde, fondo, 3.0),
        ('texto del aviso oscuro', c.sobreAvisoOscuro, c.avisoOscuro, 4.5),
        (
          'acción «Deshacer» sobre el aviso oscuro',
          ColoresAvisoDeshacer.accion,
          c.avisoOscuro,
          4.5,
        ),
        ('tilde sobre el aviso oscuro', ColoresAvisoDeshacer.tilde, c.avisoOscuro, 4.5),
        ('«!» de falla sobre el aviso oscuro', ColoresAvisoDeshacer.falla, c.avisoOscuro, 4.5),
        // El aviso flota sobre el fondo y sobre la tarjeta: se tiene que distinguir de los dos.
        ('el aviso oscuro contra el fondo', c.avisoOscuro, fondo, nombre == 'clara' ? 4.5 : 1.5),
        (
          'el aviso oscuro contra la tarjeta',
          c.avisoOscuro,
          c.tarjeta,
          nombre == 'clara' ? 4.5 : 1.3,
        ),
      ];
      for (final (que, delante, atras, minimo) in pares) {
        test('$nombre: $que ≥ $minimo:1', () {
          expect(_contraste(delante, atras), greaterThanOrEqualTo(minimo));
        });
      }
    }
  });

  group('la paleta clara del mapa no cambió', () {
    test('dados los tokens nuevos, cuando se lee el claro, entonces son los colores de antes', () {
      const c = ColoresColportaje.unica;
      expect(c.ambarBorde, ColoresAlta.ambarBorde);
      expect(c.ambarTexto, ColoresAlta.ambar);
      expect(c.grisFuerte, ColoresAlta.gris);
      expect(c.exitoSuave, ColoresAlta.verdeFondo);
      expect(c.avisoOscuro, ColoresAvisoDeshacer.fondo);
      expect(c.sobreAvisoOscuro, ColoresAvisoDeshacer.texto);
    });

    test(
      'dados los colores de las constantes del alta, cuando se leen los tokens, entonces coinciden',
      () {
        const c = ColoresColportaje.unica;
        expect(c.exito, ColoresAlta.verde);
        expect(c.error, ColoresAlta.rojo);
        expect(c.azul, ColoresAlta.azul);
        expect(c.azulFondo, ColoresAlta.azulFondo);
        expect(c.tinta, ColoresAlta.tinta);
        expect(c.bordeInput, ColoresAlta.grisBorde);
        expect(c.borde, ColoresAlta.grisFondo);
      },
    );
  });

  group('ColoresColportaje (tokens del mapa)', () {
    test(
      'dadas dos paletas, cuando se interpola a la mitad, entonces cada token queda en el medio',
      () {
        final medio = ColoresColportaje.unica.lerp(ColoresColportaje.oscura, 0.5);
        expect(
          medio.avisoOscuro,
          Color.lerp(const Color(0xFF0E1A2B), const Color(0xFF2F4468), 0.5),
        );
        expect(medio.ambarBorde, Color.lerp(const Color(0xFFA98330), const Color(0xFFE0B43C), 0.5));
        expect(medio.grisFuerte, isNotNull);
        expect(medio.ambarTexto, isNotNull);
        expect(medio.exitoSuave, isNotNull);
        expect(medio.sobreAvisoOscuro, isNotNull);
      },
    );

    test(
      'dado un token del mapa cambiado con copyWith, cuando se lee, entonces cambia solo ese',
      () {
        final otra = ColoresColportaje.unica.copyWith(grisFuerte: const Color(0xFF00FF00));
        expect(otra.grisFuerte, const Color(0xFF00FF00));
        expect(otra.ambarTexto, ColoresColportaje.unica.ambarTexto);
        expect(otra.avisoOscuro, ColoresColportaje.unica.avisoOscuro);
      },
    );
  });

  test(
    'dada el área del mapa, cuando se buscan colores fijos, entonces solo queda lo de la cartografía',
    () {
      // Lo que queda fijo, y por qué:
      //  - `mapa_base/*`: lo que el estilo del mapa dibuja (marcadores, grupos, zonas, el fondo liso): la
      //    cartografía sigue clara hasta la decisión «Mapa oscuro».
      //  - las constantes `ColoresAlta`, `ColoresLista`, `ColoresMapa` y `ColoresAvisoDeshacer`: los valores
      //    del tema claro que otras pantallas (la agenda, #838) y los tests todavía leen.
      //  - sombras, velos y telones (`Color(0x…)` con transparencia): se ven con los dos temas.
      //  - la leyenda de «Referencias», el aro de «fuera del área» y la línea de «Antes»: muestras y
      //    trazos de lo que el mapa dibuja.
      final fijo = RegExp(
        r'Color\(0x|Colors\.(white|black|grey|red|green|blue|amber|orange|yellow)',
      );
      final permitidos = {
        'lib/features/mapa/presentation/mapa_base/estilo_mapa.dart': 1,
        'lib/features/mapa/presentation/mapa_base/mapa_base.dart': 1,
        'lib/features/mapa/presentation/mapa_base/marcador_cercano.dart': 2,
        'lib/features/mapa/presentation/mapa_base/marcador_estado.dart': 5,
        'lib/features/mapa/presentation/mapa_base/modelo_mapa_base.dart': 8,
        'lib/features/mapa/presentation/widgets/alta_sobre_el_mapa.dart': 2, // velo y sombra
        'lib/features/mapa/presentation/widgets/aviso_con_deshacer.dart': 5, // ColoresAvisoDeshacer
        'lib/features/mapa/presentation/widgets/hoja_filtros_lista.dart': 1, // telón de la hoja
        'lib/features/mapa/presentation/widgets/hoja_mapa_ubicaciones.dart': 2, // sombras
        'lib/features/mapa/presentation/widgets/hoja_ubicacion.dart': 1, // telón de la hoja
        'lib/features/mapa/presentation/widgets/mapa_modificar.dart':
            2, // sombra y línea de «Antes»
        'lib/features/mapa/presentation/widgets/medida_hoja.dart': 1, // sombra
        'lib/features/mapa/presentation/widgets/pestanas_hoja_casa.dart': 1, // sombra
        'lib/features/mapa/presentation/widgets/piezas_alta.dart':
            15, // ColoresAlta, sombra del pin
        'lib/features/mapa/presentation/widgets/piezas_fuera_del_area.dart': 1, // aro sobre el mapa
        'lib/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart': 11, // ColoresLista
        'lib/features/mapa/presentation/widgets/piezas_mapa_ubicaciones.dart': 10, // leyenda y cono
      };
      final encontrados = <String>[];
      for (final f in Directory('lib/features/mapa').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final ruta = f.path.replaceAll(r'\', '/');
        var n = 0;
        for (final linea in f.readAsLinesSync()) {
          if (fijo.hasMatch(linea.split('//').first)) n++;
        }
        if (n > (permitidos[ruta] ?? 0)) encontrados.add('$ruta ($n)');
      }
      expect(encontrados, isEmpty, reason: 'Colores fijos fuera de los tokens del tema');
    },
  );
}
