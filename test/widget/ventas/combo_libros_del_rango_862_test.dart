// Combos: el selector de libros respeta la restricción del combo (#862). Qué libros admite cada combo
// lo dirá el servidor (backend-supabase#360, el precio de VENTA exacto); acá se prueba el cableado:
// el armado de la colección solo ofrece lo que la restricción deja y no arrastra un libro que quedó
// fuera al volver a editar la colección.
import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/item_de_precio.dart';
import 'package:colportores_mobile/features/ventas/domain/services/restriccion_de_libros_del_combo.dart';
import 'package:colportores_mobile/features/ventas/presentation/formato_venta.dart'
    show TextosVenta;
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/venta_ui_falsos.dart';

final class _SoloEstos implements RestriccionDeLibrosDelCombo {
  _SoloEstos(this.nombres);
  final Set<String> nombres;

  @override
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  }) => [
    for (final l in libros)
      if (nombres.contains(l.nombre)) l,
  ];
}

EntornoDeVenta _entorno(Set<String> permitidos) =>
    EntornoDeVenta()
      ..extras.add(restriccionDeLibrosDelComboProvider.overrideWithValue(_SoloEstos(permitidos)));

Future<void> _abrirArmado(WidgetTester tester) async {
  await tocar(tester, find.text('Colección de 2 libros'));
  await tocar(tester, find.text(TextosVenta.armarLaColeccion));
  await tocar(tester, find.byKey(const Key('armar_libro_1')));
}

/// El catálogo de la vista 27 con «Colección de 2 libros» pidiendo libros de [precio] (centavos).
EntornoDeVenta _entornoConPrecio(int precio) {
  final base = catalogoDeVentas();
  return EntornoDeVenta(
    catalogo: CatalogoLocal(
      productos: base.productos,
      combos: [
        for (final c in base.combos)
          if (c.id == 'k-2')
            ComboDelCatalogo(
              id: c.id,
              nombre: c.nombre,
              librosAElegir: c.librosAElegir,
              precioDeLosLibrosAElegir: precio,
              componentes: c.componentes,
            )
          else
            c,
      ],
      generales: base.generales,
    ),
  );
}

void main() {
  testWidgets('sin restricción del servidor, ofrece todos los libros de la ciudad', (tester) async {
    await montarNuevaVenta(tester, EntornoDeVenta());
    await _abrirArmado(tester);

    for (final n in ['Salud y Hogar', 'Nuestros Hijos', 'Vida sin estrés', 'El hogar feliz']) {
      expect(find.text(n), findsOneWidget);
    }
  });

  testWidgets('con restricción, la hoja ofrece solo los libros del rango', (tester) async {
    await montarNuevaVenta(tester, _entorno({'Salud y Hogar', 'Nuestros Hijos'}));
    await _abrirArmado(tester);

    expect(find.text('Salud y Hogar'), findsOneWidget);
    expect(find.text('Nuestros Hijos'), findsOneWidget);
    expect(find.text('Vida sin estrés'), findsNothing);
    expect(find.text('El hogar feliz'), findsNothing);
  });

  testWidgets('con un solo libro en el rango, ofrece ese y se puede completar con él repetido', (
    tester,
  ) async {
    await montarNuevaVenta(tester, _entorno({'Salud y Hogar'}));
    await _abrirArmado(tester);
    expect(find.text('Nuestros Hijos'), findsNothing);
    await tocar(tester, find.text('Salud y Hogar'));
    await tocar(tester, find.text(TextosVenta.listo));
    await tocar(tester, find.byKey(const Key('armar_libro_2')));
    await tocar(tester, find.text('Salud y Hogar').last);
    await tocar(tester, find.text(TextosVenta.listo));

    await tocar(tester, find.text(TextosVenta.agregarALaVenta));
    expect(find.text('EN LA VENTA'), findsOneWidget);
  });

  testWidgets('con ningún libro en el rango, avisa y ofrece elegir otra colección', (tester) async {
    await montarNuevaVenta(tester, _entorno({}));
    await tocar(tester, find.text('Colección de 2 libros'));
    await tocar(tester, find.text(TextosVenta.armarLaColeccion));

    expect(find.byKey(const Key('armar_sin_libros')), findsOneWidget);
    expect(find.text(TextosVenta.agregarALaVenta), findsNothing);
    await tocar(tester, find.text(TextosVenta.elegirOtraColeccion));
    expect(find.text(TextosVenta.armarLaColeccion), findsOneWidget);
  });

  group('con el precio de venta que baja con el combo', () {
    testWidgets('dado el precio de un libro, la hoja ofrece solo ese y lo dice sobre la lista', (
      tester,
    ) async {
      // «Nuestros Hijos» es el único libro a \$ 2.000,01.
      await montarNuevaVenta(tester, _entornoConPrecio(200001));
      await tocar(tester, find.text('Colección de 2 libros'));
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));
      expect(find.text(TextosVenta.soloLibrosDe(r'$ 2.000,01')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('armar_libro_1')));

      expect(find.text('Nuestros Hijos'), findsOneWidget);
      expect(find.text('Salud y Hogar'), findsNothing);
      expect(find.text('El hogar feliz'), findsNothing);
    });

    testWidgets(
      'dado un precio que ningún libro tiene, avisa con ese precio y ofrece elegir otra',
      (tester) async {
        await montarNuevaVenta(tester, _entornoConPrecio(430000));
        await tocar(tester, find.text('Colección de 2 libros'));
        await tocar(tester, find.text(TextosVenta.armarLaColeccion));

        expect(find.text(TextosVenta.sinLibrosDe(r'$ 4.300')), findsOneWidget);
        expect(find.text(TextosVenta.agregarALaVenta), findsNothing);
        expect(find.text(TextosVenta.elegirOtraColeccion), findsOneWidget);
      },
    );
  });
}
