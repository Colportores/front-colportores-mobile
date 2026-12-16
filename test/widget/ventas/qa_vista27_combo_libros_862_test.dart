// QA de «Combos: elegir el libro dentro del rango» (vista 27A·02/03/04/05/06, #862, PR #864): lo que
// la implementación no prueba. Matriz de estados × tamaños × texto 1,0/2,0 sin overflow ni texto
// cortado, la venta de punta a punta con una restricción, entradas límite del buscador, acciones
// superpuestas, navegación y reentrada. Las guías de accesibilidad están en
// `qa_vista27_combo_libros_862_guias_test.dart`.
// `--dart-define=QA_CAPTURAS=true` guarda una captura por celda en `.dart_tool/qa_capturas/`.
import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/item_de_precio.dart';
import 'package:colportores_mobile/features/ventas/presentation/formato_venta.dart'
    show TextosVenta;
import 'package:colportores_mobile/features/ventas/presentation/pages/armar_coleccion_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_combo_libros_862_arnes.dart';
import '../../helpers/qa_vista27_venta_158_arnes.dart';
import '../../helpers/tema_de_prueba.dart';
import '../../helpers/venta_ui_falsos.dart';

const _tamanos = {'360x640': chico531, '412x915': grande531};
const _escalas = [1.0, 2.0];

void main() {
  // ---------------------------------------------------------------------------------------------
  // Tamaños: cada estado, 360×640 y 412×915, texto 1,0 y 2,0, sin overflow ni texto cortado.
  // ---------------------------------------------------------------------------------------------
  group('Matriz de estados', () {
    for (final estado in EstadoCombo862.values) {
      for (final t in _tamanos.entries) {
        for (final escala in _escalas) {
          testWidgets('${estado.titulo} · ${t.key} · ×$escala', (tester) async {
            await llegarCombo862(tester, estado, tamano: t.value, escala: escala);
            expect(tester.takeException(), isNull, reason: 'overflow o error de render');
            sinTextoCortado531(tester);
            await capturar862(tester, '${estado.name}_${t.key}_x${escala.toStringAsFixed(0)}');
          });
        }
      }
    }
  });

  // ---------------------------------------------------------------------------------------------
  // Criterios del issue: solo los libros del rango, no se confirma otro.
  // ---------------------------------------------------------------------------------------------
  group('Criterios del issue', () {
    testWidgets('dado un rango con un libro, la venta se registra solo con ese libro', (
      tester,
    ) async {
      final c = await llegarCombo862(tester, EstadoCombo862.unLibroCompleta);
      await tocar(tester, find.text(TextosVenta.agregarALaVenta));
      await alPrincipio531(tester);
      await escribir(tester, campo531('venta_talonario'), '0042');
      await tocar(tester, cta531);

      final venta = c.entorno.ventas.recibidas.single;
      final componentes = venta.items.single.componentes!;
      final libros = componentes.where((x) => x.productoId.startsWith('p-libro-')).toList();
      expect(
        [for (final x in libros) (x.productoId, x.cantidad)],
        [('p-libro-0', 2)],
        reason: 'el único libro del rango, dos veces: cantidad 2',
      );
      expect(venta.items, hasLength(1), reason: 'un solo ítem, el de la colección');
    });

    testWidgets('dado un rango de dos libros, la hoja de cada lugar ofrece los dos y ninguno más', (
      tester,
    ) async {
      final e = EntornoDeVenta();
      final c = await llegarCombo862(tester, EstadoCombo862.variosArmado, entorno: e);
      c.restriccion.nombres = {'Salud y Hogar', 'Vida sin estrés'};
      await tester.binding.handlePopRoute();
      await asentar(tester);
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));
      await tocar(tester, find.byKey(const Key('armar_libro_2')));

      expect(find.text('Salud y Hogar'), findsOneWidget);
      expect(find.text('Vida sin estrés'), findsOneWidget);
      expect(find.text('Nuestros Hijos'), findsNothing);
      expect(find.text('Cocina vegetariana'), findsNothing);
    });

    testWidgets('la restricción se consulta al abrir cada armado, no una sola vez', (tester) async {
      final c = await llegarCombo862(tester, EstadoCombo862.variosArmado);
      expect(c.restriccion.consultas, 1);
      await tester.binding.handlePopRoute();
      await asentar(tester);
      c.restriccion.nombres = {'Nuestros Hijos'};
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));
      expect(c.restriccion.consultas, 2);
      await tocar(tester, find.byKey(const Key('armar_libro_1')));
      expect(find.text('Nuestros Hijos'), findsOneWidget);
      expect(find.text('Salud y Hogar'), findsNothing);
    });

    testWidgets('un pack fijo se agrega aunque la restricción no deje ningún libro', (
      tester,
    ) async {
      final e = EntornoDeVenta();
      e.extras.add(
        restriccionDeLibrosDelComboProvider.overrideWithValue(RestriccionQa(<String>{})),
      );
      await montarNuevaVenta(tester, e);
      await tocar(tester, find.text('Pack Familia'));
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));

      expect(find.byKey(const Key('armar_sin_libros')), findsNothing);
      expect(find.text('LIBROS QUE ELEGÍS'), findsNothing);
      expect(tester.widget<FilledButton>(cta531).onPressed, isNotNull);
      await tocar(tester, find.text(TextosVenta.agregarALaVenta));
      expect(find.text('EN LA VENTA'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------------------------
  // Estados: sin libros, uno, varios; avisos.
  // ---------------------------------------------------------------------------------------------
  group('Estados', () {
    testWidgets(
      'sin libros elegibles: aviso arriba, sin lugares ni nota y «Elegir otra colección»',
      (tester) async {
        await llegarCombo862(tester, EstadoCombo862.sinLibros);
        expect(find.text(TextosVenta.sinLibrosParaElegir), findsOneWidget);
        expect(find.byKey(const Key('armar_libro_1')), findsNothing);
        expect(find.text(TextosVenta.elegirDelCatalogo), findsNothing);
        expect(find.text(TextosVenta.elegiElLibro(1)), findsNothing);
        expect(find.text(TextosVenta.agregarALaVenta), findsNothing);
        expect(find.text(TextosVenta.elegirOtraColeccion), findsOneWidget);
        expect(tester.widget<FilledButton>(cta531).onPressed, isNotNull);
        await tocar(tester, find.text(TextosVenta.elegirOtraColeccion));
        expect(find.text('Colección de 2 libros'), findsWidgets);
        expect(find.text(TextosVenta.armarLaColeccion), findsOneWidget);
        expect(find.text('EN LA VENTA'), findsNothing, reason: 'no se agregó nada a la venta');
      },
    );

    testWidgets('buscar un libro fuera del rango dice «sin resultados» y no lo ofrece', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.hojaBusquedaSinResultado);
      expect(find.text(TextosVenta.sinResultados), findsOneWidget);
      expect(find.text('Nuestros Hijos'), findsNothing);
    });

    testWidgets('el rótulo «Libro N» y «Elegí el libro N para seguir.» guían lugar por lugar', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.unLibro);
      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
      await elegirLibro531(tester, 1, 'Salud y Hogar');
      expect(find.text(TextosVenta.elegiElLibro(2)), findsOneWidget);
      await elegirLibro531(tester, 2, 'Salud y Hogar');
      expect(find.textContaining('para seguir'), findsNothing);
      expect(tester.widget<FilledButton>(cta531).onPressed, isNotNull);
    });

    testWidgets('con un libro ya elegido, «Cambiar el libro 1» lo marca como elegido', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.cambiarLibro);
      expect(find.text(TextosVenta.tituloHojaLibro(1, yaElegido: true)), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------------------------
  // Entradas del buscador de la hoja.
  // ---------------------------------------------------------------------------------------------
  group('Buscador de la hoja con restricción', () {
    final entradas = {
      'vacío': '',
      'solo espacios': '      ',
      'emoji': '📚🙏',
      'caracteres de regex': r'([a-z]+)*\ .* [',
      'comillas y SQL': "'; DROP TABLE producto; --",
      'mayúsculas y tilde': 'VIDA SIN ESTRÉS',
    };
    final entradasLargas = {...entradas, 'pegado muy largo': 'salud ' * 2000};
    for (final e in entradasLargas.entries) {
      testWidgets('${e.key}: no rompe y ofrece solo libros del rango', (tester) async {
        final c = await llegarCombo862(tester, EstadoCombo862.variosHoja);
        expect(c.restriccion.nombres, isNotNull);
        await escribir(tester, campo531('venta_hoja_libro_busqueda'), e.value);
        expect(tester.takeException(), isNull);
        expect(find.text('Libro 0000'), findsNothing);
        expect(find.text('Libro 0001'), findsNothing);
      });
    }

    testWidgets('«VIDA SIN ESTRÉS» encuentra el libro sin importar mayúsculas ni tildes', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.variosHoja);
      await escribir(tester, campo531('venta_hoja_libro_busqueda'), 'VIDA SIN ESTRÉS');
      expect(find.text('Vida sin estrés'), findsOneWidget);
      expect(find.text('Salud y Hogar'), findsNothing);
    });

    testWidgets('vaciar la búsqueda vuelve a mostrar todo el rango', (tester) async {
      await llegarCombo862(tester, EstadoCombo862.variosHoja);
      await escribir(tester, campo531('venta_hoja_libro_busqueda'), 'zzz');
      expect(find.text(TextosVenta.sinResultados), findsOneWidget);
      await escribir(tester, campo531('venta_hoja_libro_busqueda'), '');
      expect(find.text('Salud y Hogar'), findsOneWidget);
      expect(find.text('Cocina vegetariana'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------------------------
  // Datos límite: muchos libros, nombres largos.
  // ---------------------------------------------------------------------------------------------
  group('Datos límite', () {
    testWidgets('con 500 libros en el rango la hoja se desplaza y se puede elegir el último', (
      tester,
    ) async {
      final e = EntornoDeVenta(catalogo: catalogoDeVentas(libros: 500));
      final c = await llegarCombo862(tester, EstadoCombo862.variosArmado, entorno: e);
      await tester.binding.handlePopRoute();
      await asentar(tester);
      c.restriccion.nombres = null;
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));
      await tocar(tester, find.byKey(const Key('armar_libro_1')));
      await escribir(tester, campo531('venta_hoja_libro_busqueda'), 'Libro 0499');
      await tocar(tester, find.text('Libro 0499').last);
      await tocar(tester, find.text(TextosVenta.listo));
      expect(tester.takeException(), isNull);
      expect(find.text('Libro 0499'), findsOneWidget);
      expect(find.text(TextosVenta.elegiElLibro(2)), findsOneWidget);
    });

    testWidgets('con nombres de 300 caracteres el armado y la hoja no desbordan a 320×568 ×2', (
      tester,
    ) async {
      final largo = 'El libro con un nombre larguísimo ' * 9;
      final libros = [
        for (var i = 0; i < 3; i++)
          PrecioDeProducto(
            id: 'l-$i',
            nombre: '$largo$i',
            centavos: 430000,
            origen: OrigenDelPrecio.general,
            categoriaDelProducto: CategoriaDeProducto.espirituales,
          ),
      ];
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: temaDeLasPruebas(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: ArmarColeccionPage(
            combo: const PrecioDeCombo(
              id: 'c',
              nombre: 'Pamplona',
              centavos: 300000,
              origen: OrigenDelPrecio.general,
              librosAElegir: 2,
            ),
            ciudad: 'Montevideo',
            base: const [],
            libros: libros,
            elegidosAlAbrir: [libros[0]],
          ),
        ),
      );
      await asentar(tester);
      expect(tester.takeException(), isNull, reason: 'armado con nombre largo');
      await tester.scrollUntilVisible(find.byKey(const Key('armar_libro_2')), 100);
      await tester.tap(find.byKey(const Key('armar_libro_2')));
      await asentar(tester);
      expect(tester.takeException(), isNull, reason: 'hoja con nombres largos');
    });
  });

  // ---------------------------------------------------------------------------------------------
  // Acciones superpuestas, navegación y reentrada.
  // ---------------------------------------------------------------------------------------------
  group('Acciones superpuestas y navegación', () {
    testWidgets('doble toque en «Agregar a la venta»: agrega una vez y la venta sigue abierta', (
      tester,
    ) async {
      final c = await llegarCombo862(tester, EstadoCombo862.unLibroCompleta);
      await tester.ensureVisible(cta531);
      await tester.pump();
      await tester.tap(cta531);
      await tester.tap(cta531, warnIfMissed: false);
      await asentar(tester);

      expect(find.byKey(const Key('armar_coleccion_pagina')), findsNothing);
      expect(find.text('EN LA VENTA'), findsOneWidget, reason: 'la pantalla de la venta sigue');
      expect(c.entorno.ventas.recibidas, isEmpty);
    });

    testWidgets('doble toque en «Listo» de la hoja: elige una vez y el armado sigue abierto', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.unLibroHoja);
      await tocar(tester, find.text('Salud y Hogar').last);
      final listo = find.text(TextosVenta.listo);
      await tester.tap(listo);
      await tester.tap(listo, warnIfMissed: false);
      await asentar(tester);

      expect(find.byKey(const Key('armar_coleccion_pagina')), findsOneWidget);
      expect(find.text('Salud y Hogar'), findsOneWidget);
    });

    testWidgets('volver desde un armado incompleto no deja nada en la venta', (tester) async {
      await llegarCombo862(tester, EstadoCombo862.unLibro);
      await elegirLibro531(tester, 1, 'Salud y Hogar');
      await tester.binding.handlePopRoute();
      await asentar(tester);

      expect(find.text('EN LA VENTA'), findsNothing);
      expect(find.text(TextosVenta.armarLaColeccion), findsOneWidget);
    });

    testWidgets('reentrar al armado después de volver arranca limpio', (tester) async {
      await llegarCombo862(tester, EstadoCombo862.unLibro);
      await elegirLibro531(tester, 1, 'Salud y Hogar');
      await tester.binding.handlePopRoute();
      await asentar(tester);
      await tocar(tester, find.text(TextosVenta.armarLaColeccion));

      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
      expect(find.text(TextosVenta.elegirDelCatalogo), findsNWidgets(2));
    });

    testWidgets('cerrar la hoja sin elegir no cambia el lugar', (tester) async {
      await llegarCombo862(tester, EstadoCombo862.variosHoja);
      await tester.tapAt(const Offset(10, 10));
      await asentar(tester);

      expect(find.byKey(const Key('armar_coleccion_pagina')), findsOneWidget);
      expect(find.text(TextosVenta.elegiElLibro(1)), findsOneWidget);
    });

    testWidgets('«Quitar de la venta» saca la colección aunque tenga un libro fuera del rango', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.edicionConLibroFuera);
      await tocar(tester, find.byKey(const Key('armar_quitar')));

      expect(find.byKey(const Key('armar_coleccion_pagina')), findsNothing);
      expect(find.text('EN LA VENTA'), findsNothing);
    });

    testWidgets('editar con un libro fuera del rango: ese lugar vuelve a «Elegir del catálogo»', (
      tester,
    ) async {
      await llegarCombo862(tester, EstadoCombo862.edicionConLibroFuera);
      expect(find.text('Salud y Hogar'), findsOneWidget);
      expect(find.text('Nuestros Hijos'), findsNothing);
      expect(find.text(TextosVenta.elegiElLibro(2)), findsOneWidget);
      expect(tester.widget<FilledButton>(cta531).onPressed, isNull);
    });
  });

  // ---------------------------------------------------------------------------------------------
  // Hallazgos (el que sigue abierto va con skip; QA_HALLAZGOS=true lo corre).
  // ---------------------------------------------------------------------------------------------
  group('Hallazgos', () {
    // Arreglado en #864 (QA P1): sin libros elegibles no hay nota de «Elegí el libro N» y el aviso
    // queda a la vista, arriba, también a 2,0× en 360×640.
    for (final t in _tamanos.entries) {
      for (final escala in _escalas) {
        testWidgets(
          'sin libros elegibles, la nota no manda a elegir y el aviso se ve · ${t.key} · ×$escala',
          (tester) async {
            await llegarCombo862(tester, EstadoCombo862.sinLibros, tamano: t.value, escala: escala);
            expect(find.text(TextosVenta.elegiElLibro(1)), findsNothing);
            final aviso = tester.getRect(find.byKey(const Key('armar_sin_libros')));
            expect(aviso.top, greaterThanOrEqualTo(0));
            expect(aviso.bottom, lessThanOrEqualTo(t.value.height));
          },
        );
      }
    }

    // Arreglado en #865 (QA P2): una colección ya armada con un libro que dejó de valer lo que pide el
    // combo no se registra: el renglón lo marca, la nota del botón dice qué hacer y no se borra nada.
    testWidgets('una colección con un libro fuera del rango no se puede registrar sin cambiarlo', (
      tester,
    ) async {
      final c = await llegarCombo862(tester, EstadoCombo862.edicionConLibroFuera);
      await tester.binding.handlePopRoute();
      await asentar(tester);
      await alPrincipio531(tester);
      await escribir(tester, campo531('venta_talonario'), '0042');

      expect(find.text(TextosVenta.libroYaNoVale(r'$ 4.300')), findsOneWidget);
      expect(find.text(TextosVenta.cambiaElLibroMarcado), findsOneWidget);
      expect(tester.widget<FilledButton>(cta531).onPressed, isNull);
      await tocar(tester, cta531);
      expect(c.entorno.ventas.recibidas, isEmpty, reason: 'no se registró nada');

      // Cambiar el libro marcado deja registrar: abrir la colección y elegir uno del rango.
      await tocar(tester, find.text('Salud y Hogar · Nuestros Hijos'));
      await elegirLibro531(tester, 2, 'Salud y Hogar');
      await tocar(tester, find.text(TextosVenta.agregarALaVenta));
      expect(find.text(TextosVenta.libroYaNoVale(r'$ 4.300')), findsNothing);
      await alPrincipio531(tester);
      await tocar(tester, cta531);
      final libros = [
        for (final x in c.entorno.ventas.recibidas.single.items.single.componentes!)
          if (x.productoId.startsWith('p-libro-')) x.productoId,
      ];
      expect(libros, isNot(contains('p-libro-1')), reason: 'Nuestros Hijos quedó fuera');
    });
  });
}
