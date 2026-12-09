import '../../../catalogo/domain/entities/item_de_precio.dart';

/// Qué libros de la ciudad puede elegir quien vende para completar un combo (#862).
///
/// El rango de un combo es el **precio de venta exacto** (decisión de Cristian, 08/12, p261208-04:
/// «Pamplona» admite solo libros que se venden a 2150, «Receta/Hábitos» a 1407; no el precio de
/// compra ni «de ese precio para abajo»). Qué dato baja del servidor para saberlo lo define
/// backend-supabase#360, que todavía no está en develop: hasta entonces se usa [SinRestriccionDeLibros]
/// y esta interfaz es el único lugar que hay que reemplazar.
abstract interface class RestriccionDeLibrosDelCombo {
  /// Los [libros] que el [combo] admite, en el mismo orden. Nunca agrega uno que no venga en [libros].
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  });
}

/// Todos los libros de la ciudad: lo que se hacía antes de que el servidor diga el rango de cada combo.
final class SinRestriccionDeLibros implements RestriccionDeLibrosDelCombo {
  const SinRestriccionDeLibros();

  @override
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  }) => libros;
}
