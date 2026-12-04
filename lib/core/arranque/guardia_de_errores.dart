import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../logging/app_logger.dart';

/// Los tres lugares por donde un error sin atrapar se escapa en Flutter (#780): el framework
/// (`FlutterError.onError`: build, layout, dibujo, gestos), el motor (`PlatformDispatcher.onError`:
/// lo asincrónico que nadie esperó, los canales nativos) y la zona de `main()` (`runZonedGuarded`).
/// Ninguno cierra la app: se registran sin datos de nadie (solo el tipo y la pila) y la app sigue.
///
/// Además, fuera de debug, una pantalla cuyo `build` lanza no queda como el recuadro gris vacío de
/// Flutter: muestra [AvisoPantallaRota], que dice qué pasó y qué hacer.
abstract final class GuardiaDeErrores {
  /// Se llama una vez, dentro de la zona de `main()`, antes de `runApp`.
  static void instalar({AppLogger? log, bool? reemplazarPantallaDeError}) {
    final registro = log ?? AppLogger.instance;
    final anterior = FlutterError.onError;
    FlutterError.onError = (detalles) {
      // En debug, además, el volcado de siempre en la consola (con el árbol de widgets).
      if (kDebugMode) anterior?.call(detalles);
      registrar(registro, 'FLUTTER', detalles.exception, detalles.stack, lugar: detalles.library);
    };
    PlatformDispatcher.instance.onError = (error, pila) {
      registrar(registro, 'PLATAFORMA', error, pila);
      // `true`: está atendido; el motor no lo trata como fatal.
      return true;
    };
    if (reemplazarPantallaDeError ?? !kDebugMode) {
      ErrorWidget.builder = (_) => const AvisoPantallaRota();
    }
  }

  /// El `onError` de `runZonedGuarded`.
  static void alErrorDeZona(Object error, StackTrace pila) =>
      registrar(AppLogger.instance, 'ZONA', error, pila);

  /// Deja el error en el log sin su mensaje (puede traer textos de la pantalla): el tipo y la pila.
  @visibleForTesting
  static void registrar(
    AppLogger log,
    String origen,
    Object error,
    StackTrace? pila, {
    String? lugar,
  }) {
    log.error(
      LogModulo.db,
      'ERROR_SIN_ATRAPAR',
      'error sin atrapar; la app sigue',
      {'origen': origen, 'tipo': error.runtimeType.toString(), 'lugar': ?lugar},
      null,
      pila,
    );
  }
}

/// Lo que se ve en lugar de un widget cuyo `build` lanzó (release y profile): un aviso que guía, no
/// un recuadro gris. No depende de `Theme`, `MediaQuery` ni `Directionality`: puede caer en cualquier
/// lugar del árbol, incluso fuera de `MaterialApp`.
class AvisoPantallaRota extends StatelessWidget {
  const AvisoPantallaRota({super.key});

  static const texto =
      'No pudimos mostrar esta parte de la app. Volvé atrás y entrá de nuevo. Si sigue igual, '
      'cerrá la app y volvé a abrirla.';

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFFFAFAF7),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                height: 1.4,
                color: Color(0xFF0E1A2B),
                decoration: TextDecoration.none,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
