import 'package:flutter/material.dart';

import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/mi_stock.dart';
import '../textos_stock.dart';

// Las piezas de la vista 40 C y D (HU-STK-004, #549). Todas crecen con el texto (`textScaler` 2.0): nada tiene
// alto fijo salvo el mínimo táctil.

const _estiloRotuloMono = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, letterSpacing: 1);

/// El encabezado de «Mi stock»: volver, «MI CUENTA», el título y, a la derecha, una acción («Ajustar»).
class CabeceraDeStock extends StatelessWidget {
  const CabeceraDeStock({
    super.key,
    required this.eyebrow,
    required this.titulo,
    this.subtitulo,
    this.alVolver,
    this.cerrar = false,
    this.textoAccion,
    this.alAccion,
  });

  final String eyebrow;
  final String titulo;
  final String? subtitulo;
  final VoidCallback? alVolver;

  /// «✕» en vez de «‹»: la pantalla abre y cierra el flujo entero.
  final bool cerrar;

  /// La acción de la derecha («Ajustar»); sin ella, el encabezado de siempre.
  final String? textoAccion;
  final VoidCallback? alAccion;

  @override
  Widget build(BuildContext context) {
    if (textoAccion == null || alAccion == null) {
      return CabeceraVenta(
        eyebrow: eyebrow,
        titulo: titulo,
        subtitulo: subtitulo,
        alVolver: alVolver,
        cerrar: cerrar,
      );
    }
    final boton = TextButton(
      key: const Key('mi_stock_ajustar'),
      onPressed: alAccion,
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      child: Text(
        textoAccion!,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.colores.azul),
      ),
    );
    final cabecera = CabeceraVenta(
      eyebrow: eyebrow,
      titulo: titulo,
      subtitulo: subtitulo,
      alVolver: alVolver,
      cerrar: cerrar,
    );
    // Con la letra grande la acción no cabe al lado del título: baja a su propio renglón.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cabecera,
          Align(
            alignment: Alignment.centerRight,
            child: Padding(padding: const EdgeInsets.only(right: 12), child: boton),
          ),
        ],
      );
    }
    return Stack(
      children: [
        cabecera,
        Positioned(top: 6, right: 12, child: boton),
      ],
    );
  }
}

/// Un producto en «Mi stock» (40C·01 a 40C·04): de qué es, su nombre, lo que dice debajo y, a la derecha, lo
/// que tiene, grande. «Revisar» y «Sin subir» van con texto, no solo con color; el número negativo lleva el
/// signo.
class TarjetaDeProductoEnStock extends StatelessWidget {
  const TarjetaDeProductoEnStock({super.key, required this.producto, required this.alPresionar});

  final ProductoEnMiStock producto;
  final VoidCallback alPresionar;

  @override
  Widget build(BuildContext context) {
    final p = producto;
    final etiqueta = TextosStock.etiqueta(p);
    final detalle = TextosStock.detalle(p);
    final (fondoGlifo, tintaGlifo) = p.descuadre
        ? (context.colores.errorFondo, context.colores.error)
        : p.categoria == CategoriaDelStock.misioneros
        ? (context.colores.ambarFondo, context.colores.ambar)
        : (context.colores.azulFondo, context.colores.navy);
    final (fondoEtiqueta, tintaEtiqueta) = p.descuadre
        ? (context.colores.errorFondo, context.colores.error)
        : (context.colores.rellenoSuave, context.colores.tinta);
    return Semantics(
      button: true,
      label: [p.nombre, TextosStock.tenes(p.tengo), ?TextosStock.lecturaDeLaFila(p)].join('. '),
      onTap: alPresionar,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: alPresionar,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            decoration: BoxDecoration(
              color: context.colores.tarjeta,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: p.descuadre ? context.colores.error : context.colores.borde,
                width: p.descuadre ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fondoGlifo,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    TextosStock.glifo(p),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tintaGlifo),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        TextosStock.deQueEs(p),
                        style: _estiloRotuloMono.copyWith(color: context.colores.gris),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.nombre,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                      ),
                      if (detalle != null)
                        Text(detalle, style: TextStyle(fontSize: 12, color: context.colores.gris)),
                      if (etiqueta != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: fondoEtiqueta,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              etiqueta,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: tintaEtiqueta,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Text(
                    TextosStock.cantidad(p.tengo),
                    key: Key('mi_stock_cantidad_${p.id}'),
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: p.descuadre ? context.colores.error : context.colores.tinta,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un renglón del historial de un libro (40C·08): cuándo y de qué clase, qué fue, lo que dice debajo y cuánto
/// entró o salió (con signo y color).
class FilaDeMovimiento extends StatelessWidget {
  const FilaDeMovimiento({super.key, required this.movimiento, required this.ahora});

  final MovimientoDeStock movimiento;
  final DateTime ahora;

  static String _glifo(ClaseDeMovimiento c) => switch (c) {
    ClaseDeMovimiento.entrega ||
    ClaseDeMovimiento.entregaAnulada ||
    ClaseDeMovimiento.entregaCorregida => '↓',
    ClaseDeMovimiento.transferenciaQueSale || ClaseDeMovimiento.transferenciaQueEntra => '⇄',
    ClaseDeMovimiento.ajuste => '±',
    ClaseDeMovimiento.pedidoRecibido => '↑',
    ClaseDeMovimiento.devolucion || ClaseDeMovimiento.devolucionAnulada => '↩',
    ClaseDeMovimiento.misionero || ClaseDeMovimiento.misioneroAnulado => '✦',
    ClaseDeMovimiento.otro => '·',
  };

  @override
  Widget build(BuildContext context) {
    final m = movimiento;
    final arriba = TextosStock.lineaDeArriba(m, ahora);
    final titulo = TextosStock.tituloDelMovimiento(m);
    final detalle = TextosStock.detalleDelMovimiento(m);
    final entra = m.unidades > 0;
    return Semantics(
      container: true,
      label: [arriba, titulo, ?detalle, TextosStock.conSigno(m.unidades)].join('. '),
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: BoxDecoration(
            color: context.colores.tarjeta,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colores.borde),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: entra ? context.colores.exitoFondo : context.colores.errorFondo,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _glifo(m.clase),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: entra ? context.colores.exito : context.colores.error,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(arriba, style: _estiloRotuloMono.copyWith(color: context.colores.gris)),
                    const SizedBox(height: 2),
                    Text(
                      titulo,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    if (detalle != null)
                      Text(detalle, style: TextStyle(fontSize: 12, color: context.colores.gris)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  TextosStock.conSigno(m.unidades),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: entra ? context.colores.exito : context.colores.error,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El esqueleto de «Mi stock» mientras se lee (40C·06): una fila de chips y tres tarjetas.
class EsqueletoDeStock extends StatelessWidget {
  const EsqueletoDeStock({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bloque(double alto) => Container(
      height: alto,
      decoration: BoxDecoration(
        color: context.colores.esqueleto,
        borderRadius: BorderRadius.circular(14),
      ),
    );
    return Semantics(
      liveRegion: true,
      label: TextosStock.cargando,
      child: ExcludeSemantics(
        child: Column(
          key: const Key('mi_stock_cargando'),
          children: [
            bloque(40),
            const SizedBox(height: 9),
            bloque(64),
            const SizedBox(height: 9),
            bloque(64),
            const SizedBox(height: 9),
            bloque(64),
          ],
        ),
      ),
    );
  }
}

/// La pantalla sin nada que mostrar (`hero` del canvas): un glifo, un título y qué hacer.
class HeroDeStock extends StatelessWidget {
  const HeroDeStock({super.key, required this.glifo, required this.titulo, required this.texto});

  final String glifo;
  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: context.colores.rellenoSuave, shape: BoxShape.circle),
            child: Text(
              glifo,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: context.colores.azul,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, height: 1.4, color: context.colores.gris),
          ),
        ],
      ),
    );
  }
}

/// El lugar donde se elige el libro a ajustar (40D·01 a 40D·03): vacío con borde punteado («Elegir libro») o
/// con el libro elegido, lo que tiene y «Cambiar».
class TarjetaDeProductoAAjustar extends StatelessWidget {
  const TarjetaDeProductoAAjustar({super.key, required this.elegido, required this.alPresionar});

  final ProductoEnMiStock? elegido;
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    final e = elegido;
    final contenido = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: context.colores.tarjeta,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: e == null ? context.colores.bordeInput : context.colores.borde,
          width: e == null ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: e == null ? context.colores.rellenoSuave : context.colores.azulFondo,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              e == null ? '+' : '▤',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.colores.azul,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (e != null)
                  Text(
                    TextosStock.deQueEs(e),
                    style: _estiloRotuloMono.copyWith(color: context.colores.gris),
                  ),
                Text(
                  e?.nombre ?? TextosStock.elegirLibro,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: e == null ? context.colores.azul : context.colores.tinta,
                  ),
                ),
                Text(
                  e == null ? TextosStock.deTuStock : TextosStock.tenes(e.tengo),
                  style: TextStyle(fontSize: 12, color: context.colores.gris),
                ),
              ],
            ),
          ),
          if (e != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                TextosStock.cambiar,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colores.azul,
                ),
              ),
            ),
        ],
      ),
    );
    return Semantics(
      button: true,
      label: e == null
          ? TextosStock.elegirLibro
          : '${e.nombre}. ${TextosStock.tenes(e.tengo)}. ${TextosStock.cambiar}',
      onTap: alPresionar,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: alPresionar,
          borderRadius: BorderRadius.circular(14),
          child: contenido,
        ),
      ),
    );
  }
}

const _formaHoja = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
);

/// La hoja «¿Qué libro ajustás?» (40D·03). Devuelve el elegido con «Listo», o `null` si se cerró sin elegir.
Future<ProductoEnMiStock?> mostrarHojaDeProductos(
  BuildContext context, {
  required List<ProductoEnMiStock> productos,
  required ProductoEnMiStock? elegido,
}) => mostrarHojaInferior<ProductoEnMiStock>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.colores.tarjeta,
  shape: _formaHoja,
  builder: (_) => HojaDeProductos(productos: productos, elegido: elegido),
);

class HojaDeProductos extends StatefulWidget {
  const HojaDeProductos({super.key, required this.productos, required this.elegido});

  final List<ProductoEnMiStock> productos;
  final ProductoEnMiStock? elegido;

  @override
  State<HojaDeProductos> createState() => _HojaDeProductosState();
}

class _HojaDeProductosState extends State<HojaDeProductos> {
  late String? _elegidoId = widget.elegido?.id;
  var _respondio = false;

  void _listo() {
    if (_respondio) return;
    _respondio = true;
    final id = _elegidoId;
    final elegido = id == null
        ? null
        : widget.productos.where((p) => p.id == id).firstOrNull ?? widget.elegido;
    Navigator.of(context).pop(elegido);
  }

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                TextosStock.queLibroAjustas,
                key: const Key('ajustar_hoja_titulo'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 12),
            if (widget.productos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  TextosStock.sinCatalogo,
                  key: const Key('ajustar_hoja_vacia'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: context.colores.gris),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: alto * .5),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in widget.productos)
                      Padding(
                        key: Key('ajustar_hoja_producto_${p.id}'),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FilaElegible(
                          titulo: p.nombre,
                          detalle: TextosStock.tenesEnLaHoja(p),
                          elegida: p.id == _elegidoId,
                          alPresionar: () => setState(() => _elegidoId = p.id),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('ajustar_hoja_listo'),
              onPressed: _listo,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: context.colores.navy,
                foregroundColor: context.colores.sobreNavy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                TextosStock.listo,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La hoja «¿Guardar el ajuste?» (40D·06): una sola confirmación porque el ajuste no se puede editar. Devuelve
/// `true` con «Guardar ajuste» y `false` con «Volver» o al cerrarla sin elegir. Un segundo toque no vuelve a
/// contestar.
Future<bool> mostrarHojaConfirmarAjuste(BuildContext context, {required String texto}) async {
  final si = await mostrarHojaInferior<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colores.tarjeta,
    shape: _formaHoja,
    builder: (_) => HojaConfirmarAjuste(texto: texto),
  );
  return si ?? false;
}

class HojaConfirmarAjuste extends StatefulWidget {
  const HojaConfirmarAjuste({super.key, required this.texto});

  final String texto;

  @override
  State<HojaConfirmarAjuste> createState() => _HojaConfirmarAjusteState();
}

class _HojaConfirmarAjusteState extends State<HojaConfirmarAjuste> {
  var _respondio = false;

  void _responder(bool si) {
    if (_respondio) return;
    _respondio = true;
    Navigator.of(context).pop(si);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                TextosStock.confirmarTitulo,
                key: const Key('ajustar_confirmar_titulo'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.texto,
              key: const Key('ajustar_confirmar_texto'),
              style: TextStyle(fontSize: 14, height: 1.4, color: context.colores.tinta),
            ),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('ajustar_confirmar_si'),
              onPressed: () => _responder(true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: context.colores.navy,
                foregroundColor: context.colores.sobreNavy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                TextosStock.guardarAjuste,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              key: const Key('ajustar_confirmar_no'),
              onPressed: () => _responder(false),
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(
                TextosStock.volver,
                style: TextStyle(fontWeight: FontWeight.w600, color: context.colores.azul),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
