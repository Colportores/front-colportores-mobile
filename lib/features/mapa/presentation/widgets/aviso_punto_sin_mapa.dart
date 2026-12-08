import 'package:flutter/material.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../domain/value_objects/punto_capturado.dart';

/// Los textos de la línea que dice de dónde sale el punto cuando el mapa no se dibuja (#801).
///
/// «Registrar» y «Guardar cambios» siguen habilitados (decisión del 01/12, P2 del QA de #800: no se
/// frena el alta en la calle), pero la persona no ve el punto: la línea le dice de dónde sale, con el
/// texto que sea verdad según el origen real. Ni se inventa ni se esconde.
abstract final class TextosPuntoSinMapa {
  /// El punto es la lectura del GPS (alta: el pin cayó en el GPS y no se movió).
  static const gps = 'No vemos el mapa: el punto se guarda donde te ubica el GPS.';

  /// El punto se marcó a mano antes de que el mapa dejara de verse (alta).
  static const marcado = 'No vemos el mapa: el punto se guarda donde lo marcaste.';

  /// Edición sin mover el punto: sigue donde estaba la ubicación.
  static const quedaDondeEstaba =
      'No vemos el mapa: el punto se guarda donde ya estaba la ubicación.';

  /// Edición con el punto movido («Mover el punto»): el que se movió.
  static const movido = 'No vemos el mapa: el punto se guarda donde lo moviste.';

  /// El texto del alta según el origen de las coordenadas ([OrigenCoordenadas]).
  static String delAlta(OrigenCoordenadas origen) =>
      origen == OrigenCoordenadas.gps ? gps : marcado;

  /// El texto de la edición: [cambiado] si el punto del borrador no es el que ya estaba guardado.
  static String deLaEdicion({required bool cambiado}) => cambiado ? movido : quedaDondeEstaba;
}

abstract final class ClavesAvisoPuntoSinMapa {
  static const linea = Key('aviso_punto_sin_mapa');
}

/// La línea de las hojas de alta y de edición que dice de dónde sale el punto que se guarda cuando el
/// mapa no se dibuja. Se anuncia a los lectores de pantalla (región viva).
class AvisoPuntoSinMapa extends StatelessWidget {
  const AvisoPuntoSinMapa({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Text(
          texto,
          key: ClavesAvisoPuntoSinMapa.linea,
          style: TextStyle(fontSize: 12.5, color: context.colores.grisFuerte),
        ),
      ),
    );
  }
}
