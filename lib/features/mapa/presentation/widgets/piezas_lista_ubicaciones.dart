import 'package:colportores_mapa/colportores_mapa.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../domain/entities/estado_casa.dart';
import '../../domain/entities/lista_ubicaciones.dart';
import '../../domain/entities/ubicacion.dart';
import '../formato_lista_ubicaciones.dart';
import '../formato_ubicaciones.dart';
import '../mapa_base/marcador_estado.dart';
import 'piezas_fuera_del_area.dart';

/// Los colores de la lista (vista 05) que el tema no cubre. Los demás salen de `Theme.of(context)`.
abstract final class ColoresLista {
  static const grisEstado = Color(0xFF6B7688);
  static const ambar = Color(0xFFE0B43C);
  static const tinta = Color(0xFF0E1A2B);
  static const verde = Color(0xFF1F6E3A);
  static const azul = Color(0xFF13407A);

  static const rojo = Color(0xFFA8312A);
  static const azulFondo = Color(0xFFE6EEF8);
  static const grisBorde = Color(0xFFCFD6E1);
  static const filaBaja = Color(0xFFF3F1EA);
  static const grisTexto = Color(0xFF2A3A52);
  static const chevron = Color(0xFF90A0B7);
}

/// √2, para el período de las franjas a 135° de «Entrega y pago».
const _raiz2 = 1.4142135623730951;

/// `true` si el texto está agrandado lo suficiente para que la fila apile la distancia debajo.
bool textoGrande(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13;

/// La insignia del estado de la casa: círculo para los de la visita y cuadrado redondeado para los
/// de la venta (canvas, «Círculo: estados de la visita. Cuadrado: estados de la venta»). Con un
/// rótulo para el lector de pantalla; el glifo no crece con el texto: el significado lo lleva el
/// rótulo y la segunda línea de la fila.
class InsigniaEstadoCasa extends StatelessWidget {
  const InsigniaEstadoCasa({super.key, required this.estado, this.tamano = 30});

  final EstadoCasa estado;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final esGrande = tamano >= 26;
    final glifo = FormatoListaUbicaciones.glifo(estado);
    // Los colores y la forma son los del mapa: los tokens de lib-mapa (#673).
    final token = VarianteMarcador.de(estado).token;
    final forma = token.forma == FormaDeMarcador.cuadrado
        ? BorderRadius.circular(esGrande ? 8 : 5)
        : BorderRadius.circular(tamano);
    final fondo = Color(token.relleno);
    final tinta = Color(token.tinta);
    final borde = token.borde == null ? null : Border.all(color: Color(token.borde!), width: 2.5);
    final franjas = token.franjas;
    // Franjas a 135° (canvas, «Entrega y pago»): 4 px del relleno y 3 de la clara, del token.
    final periodo = franjas == null ? 0.0 : franjas.anchoOscura + franjas.anchoClara;
    final degradado = franjas == null
        ? null
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment(
              -1 + 2 * (periodo / _raiz2) / tamano,
              -1 + 2 * (periodo / _raiz2) / tamano,
            ),
            tileMode: TileMode.repeated,
            colors: [fondo, fondo, Color(franjas.clara), Color(franjas.clara)],
            stops: [0, franjas.anchoOscura / periodo, franjas.anchoOscura / periodo, 1],
          );
    return Semantics(
      image: true,
      label: FormatoListaUbicaciones.estado(estado),
      child: ExcludeSemantics(
        child: Container(
          width: tamano,
          height: tamano,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: degradado == null ? fondo : null,
            gradient: degradado,
            border: borde,
            borderRadius: forma,
          ),
          child: glifo.isEmpty
              ? null
              : Text(
                  glifo,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: tinta,
                    fontSize: esGrande ? 15 : 10,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Lo que va en el lugar de la insignia cuando todavía no se sabe el estado de la casa (no hay
/// `house_status` local): un círculo neutro con el ícono del tipo. No dice «Sin visita»: no se sabe.
class InsigniaTipoUbicacion extends StatelessWidget {
  const InsigniaTipoUbicacion({super.key, required this.tipo});

  final TipoUbicacion tipo;

  @override
  Widget build(BuildContext context) {
    final icono = switch (tipo) {
      TipoUbicacion.casa => Icons.home_outlined,
      TipoUbicacion.negocio => Icons.storefront_outlined,
      TipoUbicacion.edificio => Icons.apartment_outlined,
    };
    return ExcludeSemantics(
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: context.colores.azulFondo,
          border: Border.all(color: context.colores.bordeInput, width: 1.5),
        ),
        child: Icon(icono, size: 17, color: context.colores.tinta),
      ),
    );
  }
}

/// El círculo punteado de una ubicación dada de baja (canvas: «un círculo punteado en lugar del
/// ícono»).
class InsigniaBaja extends StatelessWidget {
  const InsigniaBaja({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 30,
        height: 30,
        child: CustomPaint(painter: _CirculoPunteado(color: context.colores.gris)),
      ),
    );
  }
}

class _CirculoPunteado extends CustomPainter {
  const _CirculoPunteado({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const grosor = 1.5;
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor;
    final ruta = Path()..addOval((Offset.zero & size).deflate(grosor / 2));
    for (final tramo in ruta.computeMetrics()) {
      for (var d = 0.0; d < tramo.length; d += 6) {
        canvas.drawPath(
          tramo.extractPath(d, d + 3.5 > tramo.length ? tramo.length : d + 3.5),
          pincel,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CirculoPunteado viejo) => viejo.color != color;
}

/// Una fila de la lista (canvas, 05B): la insignia del estado, la dirección, la segunda línea y a
/// la derecha la distancia o la última actualización. Una baja lleva «BAJA», el círculo punteado y
/// fondo tostado, sin flecha; solo se toca si la pantalla ofrece [alReactivar] (vista 09·03). Con
/// [seleccionada] (la hoja de «Reactivar» abierta sobre ella) va resaltada: fondo azul claro y barra
/// azul de 3 px a la izquierda.
class FilaUbicacionLista extends StatelessWidget {
  const FilaUbicacionLista({
    super.key,
    required this.item,
    required this.lista,
    required this.ahora,
    this.alTocar,
    this.alReactivar,
    this.conFlecha = true,
    this.seleccionada = false,
    this.fueraDelArea = false,
  });

  final ItemListaUbicacion item;
  final ListaUbicaciones lista;
  final DateTime ahora;

  /// La «›» de «se abre». El mapa (vista 06) usa la fila para elegir la ubicación, no para ir a otra
  /// pantalla: se toca igual, sin flecha.
  final bool conFlecha;

  /// `null`: la fila no se puede tocar (todavía no hay a dónde ir, o es una baja).
  final VoidCallback? alTocar;

  /// Qué pasa al tocar una **baja**: abre «Reactivar» (vista 09·03), su única acción. `null`: la baja
  /// no se puede tocar (el mapa, vista 06, la lista sin elegirla).
  final VoidCallback? alReactivar;

  /// La baja sobre la que está abierta la hoja de «Reactivar» (canvas 09·03): se ve cuál se está por
  /// reactivar.
  final bool seleccionada;

  /// La casa quedó fuera del área del colportor (#713): lleva la etiqueta «FUERA DE TU ÁREA» (el mapa
  /// la marca con el aro ámbar).
  final bool fueraDelArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    final esBaja = item.esBaja;
    final reactivable = esBaja && alReactivar != null;
    final alPresionar = reactivable ? alReactivar : alTocar;
    final tocable = reactivable || (item.esInteractiva && alTocar != null);
    final apilada = textoGrande(context);
    final derecha = FormatoListaUbicaciones.derecha(item, lista, ahora);

    final textoDerecha = Text(
      derecha,
      style: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 12,
        color: esBaja ? colores.gris : context.colores.tinta,
      ),
    );

    final cuerpo = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (esBaja)
          const InsigniaBaja()
        else if (item.estado != null)
          InsigniaEstadoCasa(estado: item.estado!)
        else
          InsigniaTipoUbicacion(tipo: item.ubicacion.tipo),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    FormatoUbicaciones.direccion(item.ubicacion),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: esBaja ? context.colores.tinta : null,
                    ),
                  ),
                  if (esBaja) const _EtiquetaBaja(),
                  if (fueraDelArea) const EtiquetaFueraDelArea(),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                FormatoListaUbicaciones.meta(item, ahora),
                // El motivo de una baja es texto libre (hasta 4 renglones pegados): la fila no crece
                // con él. Entero se lee en la hoja de reactivar. La unión no tiene hoja donde leerla y
                // su texto es fijo («Unida a otra ubicación»): se muestra entera.
                maxLines: esBaja && !item.esBajaPorUnion ? 2 : null,
                overflow: esBaja && !item.esBajaPorUnion ? TextOverflow.ellipsis : null,
                style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: colores.gris),
              ),
              if (apilada) ...[const SizedBox(height: 3), textoDerecha],
            ],
          ),
        ),
        if (!apilada) ...[const SizedBox(width: 12), textoDerecha],
        // En el canvas la «›» quiere decir «se abre»: sin destino (o en una baja) no se muestra.
        if (tocable && !esBaja && conFlecha) ...[
          const SizedBox(width: 12),
          ExcludeSemantics(
            child: Text('›', style: TextStyle(color: context.colores.placeholder, fontSize: 18)),
          ),
        ],
      ],
    );

    // La barra azul de la fila seleccionada ocupa 3 px: el relleno de la izquierda baja otro tanto y
    // el contenido no se corre.
    const barra = 3.0;
    final fila = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsets.fromLTRB(seleccionada ? 20 - barra : 20, 8, 20, 8),
      decoration: BoxDecoration(
        color: seleccionada
            ? context.colores.azulFondo
            : (esBaja ? context.colores.rellenoSuave : context.colores.tarjeta),
        border: Border(
          left: seleccionada
              ? BorderSide(color: context.colores.azul, width: barra)
              : BorderSide.none,
          bottom: BorderSide(color: colores.borde),
        ),
      ),
      child: cuerpo,
    );

    return Semantics(
      container: true,
      button: tocable,
      selected: seleccionada,
      enabled: !esBaja || reactivable,
      label: FormatoListaUbicaciones.etiquetaFila(item, lista, ahora, fueraDelArea: fueraDelArea),
      hint: reactivable ? 'Tocá para reactivar' : null,
      onTap: tocable ? alPresionar : null,
      child: ExcludeSemantics(
        child: tocable ? InkWell(onTap: alPresionar, child: fila) : fila,
      ),
    );
  }
}

class _EtiquetaBaja extends StatelessWidget {
  const _EtiquetaBaja();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.colores.gris,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'BAJA',
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 10,
          letterSpacing: 1,
          fontWeight: FontWeight.w500,
          color: context.colores.sobreNavy,
        ),
      ),
    );
  }
}

/// El botón «☷ Filtros» con el número de filtros activos.
class BotonFiltrosLista extends StatelessWidget {
  const BotonFiltrosLista({super.key, required this.cantidad, required this.alPresionar});

  final int cantidad;
  final VoidCallback alPresionar;

  @override
  Widget build(BuildContext context) {
    final navy = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: cantidad == 0 ? 'Filtros' : 'Filtros, $cantidad activos',
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: navy, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: alPresionar,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '☷ Filtros',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: navy,
                      ),
                    ),
                    if (cantidad > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: navy,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$cantidad',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11.5,
                            color: context.colores.sobreNavy,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un filtro activo, como chip con «✕»: un toque lo quita (canvas: «Quitar filtro»). El chip mide
/// 36 de alto y el área táctil 48.
class ChipFiltroLista extends StatelessWidget {
  const ChipFiltroLista({super.key, required this.texto, required this.alQuitar});

  final String texto;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final navy = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: '$texto. Quitar filtro',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: alQuitar,
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: context.colores.azulFondo,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      texto,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: navy,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text('✕', style: TextStyle(fontSize: 12, color: navy)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
