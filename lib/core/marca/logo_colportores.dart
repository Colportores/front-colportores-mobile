import 'dart:async';

import 'package:flutter/material.dart';

/// Dónde están las piezas de la marca (`assets/marca/`, de `docs-organizacion/disenio-vistas/marca/`,
/// #795). Son PNG transparentes de la marca aprobada (logotipo 02g, 30/11): se usan tal cual, sin
/// recolorear, y cada una tiene su versión para fondo claro y para fondo oscuro.
abstract final class AssetsDeMarca {
  static const logoClaro = 'assets/marca/logo-claro.png';
  static const logoOscuro = 'assets/marca/logo-oscuro.png';
  static const simboloClaro = 'assets/marca/simbolo-claro.png';
  static const simboloOscuro = 'assets/marca/simbolo-oscuro.png';

  static const todos = [logoClaro, logoOscuro, simboloClaro, simboloOscuro];
}

/// Las reglas de uso del manual de marca (`manual-de-marca.md`, §6 y §7).
abstract final class ReglasDeMarca {
  /// Alto mínimo del logo y del símbolo en pantalla: por debajo el libro del símbolo se empasta.
  static const altoMinimo = 24.0;

  /// Ancho del logo sobre su alto: 1024 × 213 px. Con las dos medidas fijas no hay salto de diseño
  /// cuando la imagen termina de cargar.
  static const proporcionDelLogo = 1024 / 213;

  /// La «x» del nombre sobre el alto del logo (10,6 px de 24).
  static const xSobreAltoDelLogo = 10.6 / 24;

  /// Zona de respeto del logo: 1x libre alrededor (la altura de la «x» del nombre). Es el aire que le
  /// dejan al logo los elementos de al lado, no un margen que la imagen se agregue sola.
  static double zonaDeRespetoDelLogo(double alto) => alto * xSobreAltoDelLogo;

  /// Zona de respeto del símbolo solo: un cuarto de su ancho a cada lado.
  static double zonaDeRespetoDelSimbolo(double lado) => lado / 4;
}

/// ¿Se pinta la versión para fondo oscuro? Sale del tema vigente ([ThemeData.brightness]), no del
/// sistema: la pantalla sobre la que va el logo es la que decide qué versión tiene contraste. Hoy la
/// app tiene un solo tema (claro); si se le suma uno oscuro, el logo cambia solo.
bool _sobreOscuro(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

/// El logo de Colportores (el nombre con el pin): en el inicio de sesión, el encabezado y las
/// pantallas de acceso. Sin deformarlo: siempre con su proporción, y nunca por debajo de 24 de alto.
class LogoColportores extends StatelessWidget {
  const LogoColportores({super.key, this.alto = 36})
    : assert(
        alto >= ReglasDeMarca.altoMinimo,
        'el logo no baja de 24 de alto (manual de marca §7)',
      );

  /// El alto, en puntos lógicos; el ancho sale de la proporción del logo.
  final double alto;

  /// El nombre que lee el lector de pantalla.
  static const nombre = 'Colportores';

  @override
  Widget build(BuildContext context) {
    final asset = _sobreOscuro(context) ? AssetsDeMarca.logoOscuro : AssetsDeMarca.logoClaro;
    return _PiezaDeMarca(
      asset: asset,
      ancho: alto * ReglasDeMarca.proporcionDelLogo,
      alto: alto,
      nombre: nombre,
    );
  }
}

/// El símbolo (el pin con el libro y la cinta), para donde el nombre no entra o ya está escrito al
/// lado: la pantalla de arranque, un avatar, una marca de agua.
class SimboloColportores extends StatelessWidget {
  const SimboloColportores({super.key, this.lado = 96})
    : assert(
        lado >= ReglasDeMarca.altoMinimo,
        'el símbolo no baja de 24 de alto (manual de marca §7)',
      );

  /// El lado del cuadro que lo contiene, en puntos lógicos.
  final double lado;

  @override
  Widget build(BuildContext context) {
    final asset = _sobreOscuro(context) ? AssetsDeMarca.simboloOscuro : AssetsDeMarca.simboloClaro;
    return _PiezaDeMarca(asset: asset, ancho: lado, alto: lado, nombre: LogoColportores.nombre);
  }
}

class _PiezaDeMarca extends StatelessWidget {
  const _PiezaDeMarca({
    required this.asset,
    required this.ancho,
    required this.alto,
    required this.nombre,
  });

  final String asset;
  final double ancho;
  final double alto;
  final String nombre;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: nombre,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: ancho,
        height: alto,
        child: Image.asset(
          asset,
          width: ancho,
          height: alto,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          // Al cambiar de versión (tema) la anterior se queda hasta que la nueva está lista: sin
          // parpadeo ni hueco.
          gaplessPlayback: true,
          // Sin la imagen (no debería pasar: es un asset del paquete) no se rompe la pantalla.
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// Deja la marca ya decodificada en la caché de imágenes antes del primer cuadro (#795): la pantalla
/// de arranque nativa muestra el símbolo y el primer cuadro de Flutter lo vuelve a mostrar en el
/// mismo lugar; si la imagen tardara un par de cuadros en decodificarse habría un instante sin él.
///
/// Espera lo mínimo: tope de [tope] y nunca lanza. Mientras espera sigue a la vista la pantalla de
/// arranque del sistema, con el mismo fondo y el mismo símbolo, así que no hay pantalla en negro.
abstract final class PrecargaDeMarca {
  static const tope = Duration(milliseconds: 400);

  static Future<void> cargar({Duration limite = tope}) async {
    try {
      await Future.wait(AssetsDeMarca.todos.map(_cargarUna)).timeout(limite);
    } on Object {
      // Es una mejora del primer cuadro, no un requisito: sin ella las imágenes cargan al usarlas.
    }
  }

  static Future<void> _cargarUna(String asset) {
    final listo = Completer<void>();
    final flujo = AssetImage(asset).resolve(ImageConfiguration.empty);
    late final ImageStreamListener oyente;
    oyente = ImageStreamListener(
      (_, _) {
        if (!listo.isCompleted) listo.complete();
        flujo.removeListener(oyente);
      },
      onError: (_, _) {
        if (!listo.isCompleted) listo.complete();
        flujo.removeListener(oyente);
      },
    );
    flujo.addListener(oyente);
    return listo.future;
  }
}
