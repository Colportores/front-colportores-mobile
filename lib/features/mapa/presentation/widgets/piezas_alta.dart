import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/colores_colportaje.dart';

/// Colores de las vistas 03 y 04 (alta de ubicación) que el tema no cubre: estados del GPS y
/// avisos. Los demás salen de `Theme.of(context)`.
abstract final class ColoresAlta {
  static const verde = Color(0xFF1F6E3A);
  static const verdeFondo = Color(0xFFE3F0E6);
  static const ambar = Color(0xFF7A5A12);
  static const ambarBorde = Color(0xFFA98330);
  static const azul = Color(0xFF13407A);
  static const azulFondo = Color(0xFFE6EEF8);
  static const gris = Color(0xFF4A5A72);
  static const grisBorde = Color(0xFFCFD6E1);
  static const grisFondo = Color(0xFFE3E7EE);
  static const tinta = Color(0xFF2A3A52);
  static const rojo = Color(0xFFA8312A);
  static const fondoMapa = Color(0xFFF6F5F0);
  static const puntoGps = Color(0xFF2F6FD1);
}

/// Un círculo con un glyph adentro: el «!», «✓» o «✕» de los avisos y del chip del GPS.
class InsigniaCirculo extends StatelessWidget {
  const InsigniaCirculo({super.key, required this.color, required this.glyph, this.tamano = 22});

  final Color color;
  final String glyph;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(
          glyph,
          style: TextStyle(
            // Blanco sobre un relleno oscuro (el rojo, verde y azul del claro) y el color del fondo del
            // tema sobre uno claro (los del oscuro, #837): el glifo se lee con las dos paletas.
            color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                ? Colors.white
                : context.colores.sobreNavy,
            fontSize: tamano * .55,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// El cuadro de aviso de las vistas 03 y 04: borde de color, insignia y texto, con acciones
/// opcionales abajo. Se anuncia a los lectores de pantalla.
class AvisoAlta extends StatelessWidget {
  const AvisoAlta({
    super.key,
    required this.color,
    required this.glyph,
    required this.texto,
    this.acciones,
    this.colorInsignia,
    this.alturaMaxima,
    this.conRegionViva = true,
  });

  final Color color;

  /// Si no se pasa, la insignia usa [color].
  final Color? colorInsignia;
  final String glyph;
  final String texto;
  final Widget? acciones;

  /// Lo más alto que puede ser el cuadro entero (borde incluido). Si el texto no entra, se desplaza
  /// él solo (la insignia y el texto); el borde y las [acciones] quedan siempre enteros a la vista.
  /// `null`: el cuadro crece lo que haga falta.
  ///
  /// Para el lector de pantalla el texto no se desplaza: el cuadro lo dice entero, de una vez, como
  /// región viva, y las [acciones] siguen siendo botones aparte.
  final double? alturaMaxima;

  /// `false`: el cuadro no abre su propia región viva (ni dice el texto por etiqueta): quien lo usa
  /// pone una más afuera, para que otro cuadro con el mismo texto (por ejemplo la forma compacta de
  /// `PosiblesDuplicadosPage`) comparta el nodo y el lector no repita el aviso al pasar de uno a otro.
  /// Solo con [alturaMaxima]: el texto queda fuera de la semántica y lo dice esa región.
  final bool conRegionViva;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tope = alturaMaxima;
    assert(
      conRegionViva || tope != null,
      'sin región viva propia el texto lo dice quien lo envuelve',
    );
    final cabecera = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InsigniaCirculo(color: colorInsignia ?? color, glyph: glyph),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45))),
      ],
    );
    final cuadro = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: context.colores.tarjeta,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tope == null)
            cabecera
          else
            // `primary: false`: la lista de abajo es la que usa el controlador principal. Sin semántica
            // propia: un desplazamiento separaría el texto de la región viva (que lo dice por la
            // etiqueta del cuadro, abajo) y el lector tendría que recorrerlo por partes.
            Flexible(
              child: ExcludeSemantics(
                child: SingleChildScrollView(primary: false, child: cabecera),
              ),
            ),
          if (acciones != null) ...[const SizedBox(height: 12), acciones!],
        ],
      ),
    );
    final acotado = tope == null
        ? cuadro
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: tope),
            child: cuadro,
          );
    if (!conRegionViva) return acotado;
    return Semantics(
      liveRegion: true,
      container: true,
      label: tope == null ? null : texto,
      child: acotado,
    );
  }
}

/// Botón de texto del color de enlace de la app, con el alto mínimo de un objetivo táctil.
class EnlaceAlta extends StatelessWidget {
  const EnlaceAlta({super.key, required this.texto, required this.alPresionar});

  final String texto;
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: alPresionar,
      style: TextButton.styleFrom(
        foregroundColor: context.colores.azul,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(texto),
    );
  }
}

/// El pin de la nueva ubicación: una gota navy con el pico abajo. Con [colocado] en `false` (todavía
/// sin punto) es una gota blanca con borde punteado (vista 03, artboard «Sin GPS o permiso denegado»).
class PinAlta extends StatelessWidget {
  const PinAlta({super.key, this.colocado = true, this.etiqueta = 'Punto de la nueva ubicación'});

  final bool colocado;

  /// Lo que dice el lector de pantalla del pin.
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    final navy = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: etiqueta,
      child: SizedBox(
        width: 36,
        height: 36 + 8,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Transform.rotate(
              angle: -0.7853981633974483,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colocado ? navy : context.colores.tarjeta,
                  border: colocado ? Border.all(color: context.colores.tarjeta, width: 3) : null,
                  borderRadius: _radioGota,
                  boxShadow: const [
                    BoxShadow(color: Color(0x4D000000), blurRadius: 10, offset: Offset(0, 4)),
                  ],
                ),
                child: colocado
                    ? null
                    : CustomPaint(painter: BordePunteadoGota(color: context.colores.grisFuerte)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _radioGota = BorderRadius.only(
  topLeft: Radius.circular(18),
  topRight: Radius.circular(18),
  bottomRight: Radius.circular(18),
);

/// El borde punteado de la gota del pin sin colocar: 3 px, trazos de 6 con huecos de 4.
class BordePunteadoGota extends CustomPainter {
  const BordePunteadoGota({required this.color});

  final Color color;

  static const _grosor = 3.0;
  static const _trazo = 6.0;
  static const _hueco = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final borde = _radioGota.toRRect(Offset.zero & size).deflate(_grosor / 2);
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _grosor;
    for (final tramo in (Path()..addRRect(borde)).computeMetrics()) {
      for (var d = 0.0; d < tramo.length; d += _trazo + _hueco) {
        canvas.drawPath(tramo.extractPath(d, math.min(d + _trazo, tramo.length)), pincel);
      }
    }
  }

  @override
  bool shouldRepaint(BordePunteadoGota anterior) => anterior.color != color;
}

/// Un botón redondo y blanco que flota sobre el mapa («Cerrar», «Volver a mi ubicación»), con el
/// lado que se pida (nunca menos de un objetivo táctil de 48 dp).
class BotonRedondoMapa extends StatelessWidget {
  const BotonRedondoMapa({
    super.key,
    required this.tamano,
    required this.icono,
    required this.etiqueta,
    required this.alPresionar,
  });

  final double tamano;
  final IconData icono;
  final String etiqueta;
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colores.tarjeta,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: etiqueta,
        onPressed: alPresionar,
        icon: Icon(icono, color: Theme.of(context).colorScheme.primary),
        constraints: BoxConstraints.tightFor(width: tamano, height: tamano),
        padding: EdgeInsets.zero,
      ),
    );
  }
}
