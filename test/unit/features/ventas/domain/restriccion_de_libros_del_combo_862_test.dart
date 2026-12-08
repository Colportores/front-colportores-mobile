import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/item_de_precio.dart';
import 'package:colportores_mobile/features/ventas/domain/services/restriccion_de_libros_del_combo.dart';
import 'package:test/test.dart';

PrecioDeProducto _libro(String id, int centavos) => PrecioDeProducto(
  id: id,
  nombre: 'Libro $id',
  centavos: centavos,
  origen: OrigenDelPrecio.general,
  categoriaDelProducto: CategoriaDeProducto.espirituales,
);

PrecioDeCombo _combo({int? precioDeLosLibros}) => PrecioDeCombo(
  id: 'c-1',
  nombre: 'Pamplona',
  centavos: 300000,
  origen: OrigenDelPrecio.general,
  librosAElegir: 1,
  precioDeLosLibrosAElegir: precioDeLosLibros,
);

void main() {
  const regla = RestriccionPorPrecioDeVenta();
  final libros = [
    _libro('a', 430000),
    _libro('b', 281400),
    _libro('c', 430000),
    _libro('d', 430001),
    _libro('e', 429999),
    _libro('f', 0),
  ];

  test(
    'dado un combo sin precio de libros, cuando se arma, ofrece todos los libros en su orden',
    () {
      expect(regla.elegibles(combo: _combo(), libros: libros), libros);
    },
  );

  test(
    'dado un combo de 4300, cuando se arma, deja solo los de ese precio al centavo y en su orden',
    () {
      final ids = regla
          .elegibles(combo: _combo(precioDeLosLibros: 430000), libros: libros)
          .map((l) => l.id);
      expect(ids, ['a', 'c']);
    },
  );

  test('dado un combo de 2814, cuando se arma, deja solo ese libro: no los de otro precio', () {
    final ids = regla
        .elegibles(combo: _combo(precioDeLosLibros: 281400), libros: libros)
        .map((l) => l.id);
    expect(ids, ['b']);
  });

  test('dado un precio que ningún libro tiene, cuando se arma, no queda ninguno', () {
    expect(regla.elegibles(combo: _combo(precioDeLosLibros: 99900), libros: libros), isEmpty);
  });

  test('dada una lista de libros vacía, cuando se arma, sigue vacía', () {
    expect(regla.elegibles(combo: _combo(precioDeLosLibros: 430000), libros: const []), isEmpty);
  });
}
