import '../../../catalogo/domain/entities/item_de_precio.dart';

/// Qué libros de la ciudad puede elegir quien vende para completar un combo (#862).
///
/// El rango de un combo es el **precio de venta exacto** (decisión de Cristian, 08/12, p261208-04:
/// «Pamplona» admite solo libros que se venden a 2150, «Receta/Hábitos» a 1407; no el precio de
/// compra ni «de ese precio para abajo»). Lo dice `coleccion.precio_de_los_libros_a_elegir`
/// (backend-supabase 0226, #360), que baja con el resto de la colección.
abstract interface class RestriccionDeLibrosDelCombo {
  /// Los [libros] que el [combo] admite, en el mismo orden. Nunca agrega uno que no venga en [libros].
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  });
}

/// La regla del servidor: sin precio en el combo no restringe (todos los libros de la ciudad, como
/// siempre); con precio, solo los libros cuyo precio de venta vigente en la ciudad es igual, al
/// centavo (`PrecioDeProducto.centavos` ya es el precio de venta de la ciudad o el general, nunca el de
/// compra).
final class RestriccionPorPrecioDeVenta implements RestriccionDeLibrosDelCombo {
  const RestriccionPorPrecioDeVenta();

  @override
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  }) {
    final precio = combo.precioDeLosLibrosAElegir;
    if (precio == null) return libros;
    return [
      for (final l in libros)
        if (l.centavos == precio) l,
    ];
  }
}
