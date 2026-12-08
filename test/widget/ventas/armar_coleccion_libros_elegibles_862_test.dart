// «Armar la colección» con los libros que se pueden elegir (#862): la página arma la colección solo
// con los libros que recibe en `libros`. Qué libros son los del rango de precio del combo lo decide
// el backend (backend-supabase#360); acá se prueba lo que la pantalla hace con la lista que le llega:
// ninguno, uno solo, varios, y un libro de antes que ya no está en la lista.
import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/item_de_precio.dart';
import 'package:colportores_mobile/features/ventas/presentation/formato_venta.dart'
    show TextosVenta;
import 'package:colportores_mobile/features/ventas/presentation/pages/armar_coleccion_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/widgets/piezas_venta.dart'
    show BotonDeVenta;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/tema_de_prueba.dart';

PrecioDeProducto _libro(String id, String nombre) => PrecioDeProducto(
  id: id,
  nombre: nombre,
  centavos: 215000,
  origen: OrigenDelPrecio.general,
  categoriaDelProducto: CategoriaDeProducto.espirituales,
);

PrecioDeCombo _combo({int libros = 1, int? precio}) => PrecioDeCombo(
  id: 'c-pamplona',
  nombre: 'Pamplona',
  centavos: 300000,
  origen: OrigenDelPrecio.general,
  librosAElegir: libros,
  precioDeLosLibrosAElegir: precio,
);

final _a = _libro('l-a', 'Libro A');
final _b = _libro('l-b', 'Libro B');
final _c = _libro('l-c', 'Libro C');

Future<void> _montar(
  WidgetTester tester, {
  required List<PrecioDeProducto> libros,
  List<PrecioDeProducto> alAbrir = const [],
  int cuantos = 1,
  int? precio,
  Size tamano = const Size(390, 844),
  double escala = 1,
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaDeLasPruebas(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                await Navigator.of(context).push<ColeccionArmada>(
                  MaterialPageRoute(
                    builder: (_) => ArmarColeccionPage(
                      combo: _combo(libros: cuantos, precio: precio),
                      ciudad: 'Montevideo',
                      base: const [],
                      libros: libros,
                      elegidosAlAbrir: alAbrir,
                    ),
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

bool _agregarHabilitado(WidgetTester tester) =>
    tester.widget<BotonDeVenta>(find.byType(BotonDeVenta)).alPresionar != null;

Future<void> _elegir(WidgetTester tester, int lugar, String nombre) async {
  await tester.tap(find.byKey(Key('armar_libro_$lugar')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(nombre).last);
  await tester.pump();
  await tester.tap(find.text(TextosVenta.listo));
  await tester.pumpAndSettle();
}

void main() {
  group('Libros que se pueden elegir (#862)', () {
    testWidgets('dado que no hay ninguno, avisa, no abre nada que elegir y no deja confirmar', (
      tester,
    ) async {
      await _montar(tester, libros: const []);

      expect(find.byKey(const Key('armar_sin_libros')), findsOneWidget);
      expect(find.text(TextosVenta.sinLibrosParaElegir), findsOneWidget);
      expect(_agregarHabilitado(tester), isFalse);

      await tester.tap(find.byKey(const Key('armar_libro_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('venta_hoja_libro_vacia')), findsOneWidget);
      expect(find.text(TextosVenta.listo), findsOneWidget);
      expect(
        tester.widget<BotonDeVenta>(find.byType(BotonDeVenta).last).alPresionar,
        isNull,
        reason: '«Listo» sigue apagado sin un libro elegido',
      );
    });

    testWidgets('dado un solo libro, la hoja ofrece solo ese y con él se completa', (tester) async {
      await _montar(tester, libros: [_a]);

      expect(find.byKey(const Key('armar_sin_libros')), findsNothing);
      await tester.tap(find.byKey(const Key('armar_libro_1')));
      await tester.pumpAndSettle();
      expect(find.text('Libro A'), findsOneWidget);
      expect(find.text('Libro B'), findsNothing);
      await tester.tap(find.text('Libro A'));
      await tester.pump();
      await tester.tap(find.text(TextosVenta.listo));
      await tester.pumpAndSettle();

      expect(find.text('Libro A'), findsOneWidget);
      expect(_agregarHabilitado(tester), isTrue);
    });

    testWidgets('dados varios libros, ofrece todos y solo ellos, y pide cada lugar en orden', (
      tester,
    ) async {
      await _montar(tester, libros: [_a, _b, _c], cuantos: 2);

      expect(_agregarHabilitado(tester), isFalse);
      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
      await tester.tap(find.byKey(const Key('armar_libro_1')));
      await tester.pumpAndSettle();
      for (final n in ['Libro A', 'Libro B', 'Libro C']) {
        expect(find.text(n), findsOneWidget);
      }
      await tester.tap(find.text('Libro B'));
      await tester.pump();
      await tester.tap(find.text(TextosVenta.listo));
      await tester.pumpAndSettle();
      expect(find.text(TextosVenta.elegiElLibro(2)), findsOneWidget);

      await _elegir(tester, 2, 'Libro B');
      expect(_agregarHabilitado(tester), isTrue, reason: 'se puede repetir el mismo libro');
    });

    testWidgets('dado un libro de antes que ya no está entre los elegibles, no lo arrastra', (
      tester,
    ) async {
      await _montar(tester, libros: [_a, _b], alAbrir: [_c]);

      expect(find.text('Libro C'), findsNothing);
      expect(_agregarHabilitado(tester), isFalse);
      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
      expect(find.text(TextosVenta.elegirDelCatalogo), findsOneWidget);
    });

    testWidgets('dados dos libros de antes y uno fuera de la lista, queda por elegir solo ese', (
      tester,
    ) async {
      await _montar(tester, libros: [_a, _b], alAbrir: [_a, _c], cuantos: 2);

      expect(find.text('Libro A'), findsOneWidget);
      expect(find.text('Libro C'), findsNothing);
      expect(_agregarHabilitado(tester), isFalse);
      expect(find.text(TextosVenta.elegiElLibro(2)), findsOneWidget);
      await _elegir(tester, 2, 'Libro B');
      expect(_agregarHabilitado(tester), isTrue);
    });

    testWidgets('dados los libros de antes dentro de la lista, la colección abre completa', (
      tester,
    ) async {
      await _montar(tester, libros: [_a, _b], alAbrir: [_b], cuantos: 1);

      expect(find.text('Libro B'), findsOneWidget);
      expect(_agregarHabilitado(tester), isTrue);
    });

    testWidgets('con texto al 200 % y 320 dp no desborda en ninguno de los estados', (
      tester,
    ) async {
      for (final libros in [
        <PrecioDeProducto>[],
        [_a],
        [_a, _b, _c],
      ]) {
        await _montar(tester, libros: libros, cuantos: 2, tamano: const Size(320, 568), escala: 2);
        expect(tester.takeException(), isNull, reason: '${libros.length} libros');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('doble toque en un lugar abre una sola hoja', (tester) async {
      await _montar(tester, libros: [_a, _b]);

      final lugar = find.byKey(const Key('armar_libro_1'));
      await tester.tap(lugar);
      await tester.tap(lugar, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('venta_hoja_libro_titulo')), findsOneWidget);
    });
  });

  group('Combo con el precio de venta de sus libros (#862)', () {
    testWidgets('dado un combo de \$ 2.150 y libros, dice que solo van los de ese precio', (
      tester,
    ) async {
      await _montar(tester, libros: [_a, _b], precio: 215000);

      expect(find.text(TextosVenta.soloLibrosDe(r'$ 2.150')), findsOneWidget);
      expect(find.byKey(const Key('armar_sin_libros')), findsNothing);
    });

    testWidgets('dado un combo sin precio de libros, no muestra esa línea', (tester) async {
      await _montar(tester, libros: [_a, _b]);

      expect(find.byKey(const Key('armar_solo_libros_de')), findsNothing);
    });

    testWidgets('dado un combo de \$ 2.150 sin libros a ese precio, lo dice y guía a quien vende', (
      tester,
    ) async {
      await _montar(tester, libros: const [], precio: 215000);

      expect(find.text(TextosVenta.sinLibrosDe(r'$ 2.150')), findsOneWidget);
      expect(find.byKey(const Key('armar_solo_libros_de')), findsNothing);
      expect(_agregarHabilitado(tester), isFalse);
      await tester.tap(find.byKey(const Key('armar_libro_1')));
      await tester.pumpAndSettle();
      expect(find.text(TextosVenta.sinLibrosDe(r'$ 2.150')), findsNWidgets(2));
    });

    testWidgets('con el rótulo y texto al 200 % a 320 dp no desborda', (tester) async {
      await _montar(tester, libros: [_a], precio: 215000, tamano: const Size(320, 568), escala: 2);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _montar(
        tester,
        libros: const [],
        precio: 215000,
        tamano: const Size(320, 568),
        escala: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
