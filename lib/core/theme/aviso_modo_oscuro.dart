import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'colores_colportaje.dart';

/// Los textos del aviso del modo oscuro (#829). La frase la dio Cristian (03/12, «Modo oscuro»); el
/// nombre de la ✕ para el lector de pantalla es propuesta del carril, con el criterio de los avisos de
/// la app (qué pasa y cómo cerrarlo).
abstract final class TextosModoOscuro {
  static const aviso =
      'Modo oscuro en desarrollo: algunas partes pueden no verse como corresponde.';
  static const cerrar = 'Cerrar el aviso del modo oscuro';
}

/// El oro del manual de marca para fondo oscuro (`#E0B43C`, 9,0:1 contra `#0E1A2B`): la marca del
/// aviso, que es de información y no de error.
const _oroSobreOscuro = Color(0xFFE0B43C);

/// Pone arriba de toda la app, mientras el tema es oscuro, el aviso «Modo oscuro en desarrollo» (#829),
/// y deja el resto de la pantalla debajo: el aviso empuja el contenido, no lo tapa, así que nunca
/// esconde un botón ni el trabajo de la persona. La ✕ lo cierra hasta que se abra la app de nuevo; si el
/// teléfono vuelve al modo claro, desaparece solo.
///
/// Va en `MaterialApp.builder`, así que no es parte de ninguna pantalla y se ve en todas. La estructura
/// de widgets es siempre la misma (con o sin aviso): cambiar de modo con la app abierta no desmonta el
/// navegador ni pierde lo que la persona estaba haciendo.
class AvisoModoOscuroHost extends StatefulWidget {
  const AvisoModoOscuroHost({required this.child, super.key});

  final Widget child;

  @override
  State<AvisoModoOscuroHost> createState() => _AvisoModoOscuroHostState();
}

class _AvisoModoOscuroHostState extends State<AvisoModoOscuroHost> {
  var _cerrado = false;

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final visible = oscuro && !_cerrado;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Los íconos de la barra de estado se ven contra el fondo de cada tema (claros sobre el oscuro).
      // Solo los íconos: los colores de las barras del sistema siguen siendo los de la plataforma.
      value: SystemUiOverlayStyle(
        statusBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
        statusBarBrightness: oscuro ? Brightness.dark : Brightness.light,
      ),
      // De abajo hacia arriba: primero la app y después el aviso, que así se pinta último. En el orden
      // de arriba hacia abajo el navegador (que bloquea la semántica de lo pintado antes) dejaba al
      // aviso fuera del lector de pantalla. A la vista queda igual: el aviso arriba.
      child: Column(
        verticalDirection: VerticalDirection.up,
        children: [
          Expanded(
            // El aviso ya ocupa la zona de la barra de estado: lo de abajo no la descuenta otra vez.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: visible,
              child: widget.child,
            ),
          ),
          if (visible)
            _AvisoModoOscuro(key: const Key('aviso_modo_oscuro'), alCerrar: _cerrar)
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }

  void _cerrar() => setState(() => _cerrado = true);
}

class _AvisoModoOscuro extends StatelessWidget {
  const _AvisoModoOscuro({required this.alCerrar, super.key});

  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>() ?? ColoresColportaje.oscura;
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colores.bordeInput)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
            child: Row(
              spacing: 12,
              children: [
                const ExcludeSemantics(
                  child: Icon(Icons.info_outline, size: 20, color: _oroSobreOscuro),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    // Un nodo propio: el lector de pantalla lo lee entero y aparte de lo de abajo.
                    child: Semantics(
                      container: true,
                      child: Text(
                        TextosModoOscuro.aviso,
                        key: const Key('aviso_modo_oscuro_texto'),
                        style: theme.textTheme.bodyMedium?.copyWith(height: 1.3),
                      ),
                    ),
                  ),
                ),
                // Sin `tooltip`: este aviso va en `MaterialApp.builder`, arriba del `Navigator`, y ahí no hay
                // `Overlay` donde dibujarlo. El nombre para el lector de pantalla va en el ícono.
                IconButton(
                  key: const Key('aviso_modo_oscuro_cerrar'),
                  onPressed: alCerrar,
                  icon: const Icon(Icons.close, size: 20, semanticLabel: TextosModoOscuro.cerrar),
                  // Objetivo táctil de 48, el mínimo de los controles de la app.
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
