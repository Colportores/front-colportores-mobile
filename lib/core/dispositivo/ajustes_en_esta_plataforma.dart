import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../error/failure.dart' show MotivoSinGps;

/// Si la app puede abrir por sí sola las pantallas de Ajustes del sistema (seguridad, almacenamiento,
/// redes). En Android sí. En iOS no: una app solo puede abrir SUS ajustes (permisos), nunca las
/// pantallas del sistema, y el botón no haría nada (#789, seguimiento de #780).
///
/// Quien lo lee no muestra el botón en iOS y le dice a la persona dónde está el ajuste con
/// [RutasDeAjustesEnIos]. Los ajustes de la propia app (permiso de cámara, de ubicación o de
/// notificaciones) siguen con su botón en las dos plataformas: iOS los abre sin problema.
///
/// Los tests lo reemplazan para ejercitar iOS sin cambiar la plataforma.
final puedeAbrirAjustesDelSistemaProvider = Provider<bool>(
  (ref) => defaultTargetPlatform != TargetPlatform.iOS,
);

/// Dónde está cada ajuste en iOS, con el mismo «Abrí Ajustes › …» en todas las pantallas. Se usan en
/// lugar del botón «Abrir ajustes» que iOS no deja hacer funcionar.
///
/// Propuesta de texto (mapa §2: texto/aviso): los nombres de los menús son los de iOS en español.
abstract final class RutasDeAjustesEnIos {
  /// El código del teléfono: sin él no hay bloqueo de pantalla (vista 13, paso 1).
  static const seguridad = 'Abrí Ajustes › Face ID y código (o Touch ID y código)';

  /// Lo que ocupa cada app, para liberar espacio (vista 13, sin espacio).
  static const almacenamiento = 'Abrí Ajustes › General › Almacenamiento del iPhone';

  /// «Celular (o Datos móviles)»: el menú se llama de una u otra forma según el iPhone (decisión del
  /// orquestador, 30/11, P1 del pendiente de #789). Sirve para ver las calles del mapa sin descargarlo
  /// (vista 06, sin conexión).
  static const datosMoviles = 'Abrí Ajustes › Celular (o Datos móviles)';

  /// La Localización del sistema apagada: sin ella no hay GPS para ninguna app. Reemplaza al botón
  /// «Activar GPS», que en iOS no tiene a dónde llevar (#801, P3 del QA de #800, decisión del
  /// orquestador del 01/12: nunca un callejón sin salida).
  static const localizacion =
      'Abrí Ajustes › Privacidad y seguridad › Localización y activá Localización.';

  /// La hora del teléfono, cuando el servidor no acepta la confirmación de lo recibido por una hora que no
  /// es creíble (`RC004`, #812). Sin ese ajuste en automático, una hora mal vuelve a ser rechazada.
  static const fechaYHora = 'Abrí Ajustes › General › Fecha y hora';
}

/// Si «Activar GPS» tiene algo para hacer. En iOS, con la Localización del sistema apagada
/// ([MotivoSinGps.servicioApagado]) no: la app no puede abrir esa pantalla y el botón no haría nada, así
/// que no se ofrece y el aviso dice dónde está el ajuste ([RutasDeAjustesEnIos.localizacion]). Con el
/// permiso de la app denegado sí: los ajustes propios de la app iOS los abre sin problema.
bool seOfreceActivarElGps(MotivoSinGps? motivo, {required bool puedeAbrirAjustes}) =>
    puedeAbrirAjustes || motivo != MotivoSinGps.servicioApagado;
