// Arnés del QA de «combos: elegir el libro dentro del rango» (#862, PR #864, vista 27A·02/03/04/05/06):
// lleva la pantalla real de la venta a cada estado del armado de una colección con una restricción de
// libros que el test puede cambiar entre una apertura y otra. Las capturas solo se sacan con
// `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas/` (nunca se commitean).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/features/catalogo/domain/entities/item_de_precio.dart';
import 'package:colportores_mobile/features/ventas/domain/services/restriccion_de_libros_del_combo.dart';
import 'package:colportores_mobile/features/ventas/presentation/formato_venta.dart'
    show TextosVenta;
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_vista23_408_arnes.dart' show cargarFuentes408, conCapturas408;
import 'qa_vista27_venta_158_arnes.dart';
import 'venta_ui_falsos.dart';

export 'qa_vista23_408_arnes.dart' show conCapturas408, usarFuentesReales408;

/// Una restricción que el test maneja: `null` = todos los libros; si no, solo esos nombres.
final class RestriccionQa implements RestriccionDeLibrosDelCombo {
  RestriccionQa([this.nombres]);

  Set<String>? nombres;

  /// Cuántas veces se la consultó (una por apertura del armado).
  var consultas = 0;

  @override
  List<PrecioDeProducto> elegibles({
    required PrecioDeCombo combo,
    required List<PrecioDeProducto> libros,
  }) {
    consultas++;
    final solo = nombres;
    if (solo == null) return libros;
    return [
      for (final l in libros)
        if (solo.contains(l.nombre)) l,
    ];
  }
}

/// Cada estado del armado de una colección que la restricción vuelve alcanzable.
enum EstadoCombo862 {
  sinLibros('27A·02 sin libros elegibles'),
  unLibro('27A·02 un solo libro elegible'),
  unLibroCompleta('27A·04 completa con el único libro repetido'),
  variosArmado('27A·02 varios libros elegibles'),
  variosHoja('27A·03 hoja con varios libros'),
  unLibroHoja('27A·03 hoja con un solo libro'),
  hojaBusquedaSinResultado('27A·03 búsqueda sin resultado'),
  cambiarLibro('27A·06 cambiar un libro elegido'),
  edicionConLibroFuera('27A·06 editar con un libro que quedó fuera'),
  ventaConLaColeccion('27A·05 venta con la colección');

  const EstadoCombo862(this.titulo);
  final String titulo;
}

const _todos = {'Salud y Hogar', 'Nuestros Hijos', 'Vida sin estrés', 'Cocina vegetariana'};

/// Monta la venta con [restriccion] y la lleva a [estado].
Future<({EntornoDeVenta entorno, RestriccionQa restriccion})> llegarCombo862(
  WidgetTester tester,
  EstadoCombo862 estado, {
  Size tamano = chico531,
  double escala = 1,
  EntornoDeVenta? entorno,
}) async {
  await cargarFuentes408(tester);
  final r = RestriccionQa(switch (estado) {
    EstadoCombo862.sinLibros => <String>{},
    EstadoCombo862.unLibro ||
    EstadoCombo862.unLibroCompleta ||
    EstadoCombo862.unLibroHoja ||
    EstadoCombo862.hojaBusquedaSinResultado => {'Salud y Hogar'},
    EstadoCombo862.variosArmado ||
    EstadoCombo862.variosHoja ||
    EstadoCombo862.cambiarLibro ||
    EstadoCombo862.edicionConLibroFuera ||
    EstadoCombo862.ventaConLaColeccion => _todos,
  });
  // Editar con un libro que quedó fuera: el combo trae el precio (sin él no hay un precio que citar).
  final e =
      entorno ??
      (estado == EstadoCombo862.edicionConLibroFuera
          ? entornoConPrecioDeLibros(430000)
          : EntornoDeVenta());
  e.extras.add(restriccionDeLibrosDelComboProvider.overrideWithValue(r));
  await montarNuevaVenta(tester, e, tamano: tamano, escala: escala);
  Future<void> abrirArmado() async {
    await tocar(tester, find.text('Colección de 2 libros'));
    await tocar(tester, find.text(TextosVenta.armarLaColeccion));
  }

  switch (estado) {
    case EstadoCombo862.sinLibros:
    case EstadoCombo862.unLibro:
    case EstadoCombo862.variosArmado:
      await abrirArmado();
    case EstadoCombo862.unLibroCompleta:
      await abrirArmado();
      await elegirLibro531(tester, 1, 'Salud y Hogar');
      await elegirLibro531(tester, 2, 'Salud y Hogar');
    case EstadoCombo862.variosHoja:
    case EstadoCombo862.unLibroHoja:
      await abrirArmado();
      await tocar(tester, find.byKey(const Key('armar_libro_1')));
    case EstadoCombo862.hojaBusquedaSinResultado:
      await abrirArmado();
      await tocar(tester, find.byKey(const Key('armar_libro_1')));
      await escribir(tester, campo531('venta_hoja_libro_busqueda'), 'Nuestros');
    case EstadoCombo862.cambiarLibro:
      await abrirArmado();
      await elegirLibro531(tester, 1, 'Salud y Hogar');
      await tocar(tester, find.byKey(const Key('armar_libro_1')));
    case EstadoCombo862.edicionConLibroFuera:
      await armarYAgregar862(tester);
      r.nombres = {'Salud y Hogar'};
      await tocar(tester, find.text('Salud y Hogar · Nuestros Hijos'));
    case EstadoCombo862.ventaConLaColeccion:
      await armarYAgregar862(tester);
  }
  return (entorno: e, restriccion: r);
}

/// Arma «Colección de 2 libros» con Salud y Hogar y Nuestros Hijos y vuelve a la venta.
Future<void> armarYAgregar862(WidgetTester tester) async {
  await tocar(tester, find.text('Colección de 2 libros'));
  await tocar(tester, find.text(TextosVenta.armarLaColeccion));
  await elegirLibro531(tester, 1, 'Salud y Hogar');
  await elegirLibro531(tester, 2, 'Nuestros Hijos');
  await tocar(tester, find.text(TextosVenta.agregarALaVenta));
}

/// Una captura PNG de toda la pantalla en `.dart_tool/qa_capturas/` (solo con `QA_CAPTURAS=true`).
Future<void> capturar862(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/862_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
