// Arnés de QA de la vista 40 C y D («Mi stock» y «Ajustar mi stock», HU-STK-004, #549): arma cada artboard
// (40C·01 a 40C·08, 40D·01 a 40D·09) sobre el arnés del implementador, a un tamaño y una escala dados.
// Las capturas solo se sacan con `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas/858_*.png`.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'agendar_visita_arnes.dart' show asentarAgendar;
import 'mi_stock_arnes.dart';
import 'qa_agenda_148_arnes.dart' show cargarFuentes;

export 'mi_stock_arnes.dart';
export 'qa_agenda_148_arnes.dart' show cargarFuentes, usarFuentesReales;

const conCapturas858 = bool.fromEnvironment('QA_CAPTURAS');
const conHallazgos858 = bool.fromEnvironment('QA_HALLAZGOS');

const telefonoChico858 = Size(360, 640);
const telefonoGrande858 = Size(412, 915);

/// Los artboards de 40 C y D, con el id del canvas.
const estados858 = <String>[
  '40C·01',
  '40C·02',
  '40C·03',
  '40C·04',
  '40C·05',
  '40C·06',
  '40C·07',
  '40C·08',
  '40D·01',
  '40D·02',
  '40D·03',
  '40D·04',
  '40D·05',
  '40D·06',
  '40D·07',
  '40D·08',
  '40D·09',
];

/// El stock de los artboards: lo que el canvas dibuja, con «Nuestros Hijos» en descuadre si [descuadre].
MiStockEnMemoria repo858({
  bool descuadre = false,
  bool sinSubir = false,
  List<ProductoEnMiStock>? productos,
  List<ProductoEnMiStock>? ajustables,
}) {
  final base =
      productos ??
      [
        productoDeStock(
          'p-1',
          'Salud y Hogar',
          6,
          esBonificable: true,
          porEntregar: 2,
          ultimoPedido: DateTime.utc(2026, 10, 15, 15),
          delServidor: sinSubir ? 9 : null,
          entregadoSinSubir: sinSubir ? 3 : 0,
        ),
        productoDeStock(
          'p-2',
          'Nuestros Hijos',
          descuadre ? -3 : 2,
          esBonificable: true,
          delServidor: descuadre ? 2 : null,
          entregadoSinSubir: descuadre ? 5 : 0,
        ),
        productoDeStock(
          'p-3',
          'El Deseado de Todas las Gentes',
          4,
          ultimoPedido: DateTime.utc(2026, 10, 15, 15),
        ),
        productoDeStock(
          'p-4',
          'Vida Sana · 3 tomos',
          3,
          ultimoPedido: DateTime.utc(2026, 10, 15, 15),
        ),
        productoDeStock('r-1', 'Revista Señales', 5, categoria: CategoriaDelStock.revistas),
        productoDeStock('r-2', 'Revista Vida', 1, categoria: CategoriaDelStock.revistas),
        productoDeStock('m-1', 'La Gran Esperanza', 12, categoria: CategoriaDelStock.misioneros),
      ];
  return MiStockEnMemoria(productos: base, ajustables: ajustables)
    ..movimientos['p-1'] = [
      movimientoDeStock(
        'm-a',
        ClaseDeMovimiento.entrega,
        DateTime.utc(2026, 12, 3, 17, 10),
        -3,
        talonario: '0042',
        sinSubir: true,
      ),
      movimientoDeStock(
        'm-b',
        ClaseDeMovimiento.transferenciaQueSale,
        DateTime.utc(2026, 10, 22, 15),
        -2,
        contraparte: 'Ana Pereira',
      ),
      movimientoDeStock(
        'm-c',
        ClaseDeMovimiento.ajuste,
        DateTime.utc(2026, 10, 20, 15),
        -1,
        motivo: MotivoDeAjuste.conteo,
        loCargoElla: true,
      ),
      movimientoDeStock(
        'm-d',
        ClaseDeMovimiento.pedidoRecibido,
        DateTime.utc(2026, 10, 15, 15),
        10,
        numeroDePedido: 139,
      ),
    ];
}

/// Una colportora con «Salud y Hogar» sin stock cargado (0) para el caso de «tengo 10».
MiStockEnMemoria repoSinCargar858() => MiStockEnMemoria(
  productos: const [],
  ajustables: [
    productoDeStock('p-1', 'Salud y Hogar', 0, esBonificable: true),
    productoDeStock('p-2', 'Nuestros Hijos', 0, esBonificable: true),
  ],
);

/// Arma el artboard [id] y lo deja listo para mirar. Devuelve el arnés.
Future<ArnesMiStock> montarEstado858(
  WidgetTester tester,
  String id, {
  Size tamano = telefonoChico858,
  double escala = 1,
  MiStockEnMemoria? repo,
}) async {
  await cargarFuentes(tester);
  switch (id) {
    case '40C·01':
      return montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
    case '40C·02':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
      await tocarEnStock(tester, find.byKey(const Key('mi_stock_chip_misioneros')));
      return a;
    case '40C·03':
      return montarMiStock(
        tester,
        repo: repo ?? repo858(sinSubir: true),
        sinConexion: true,
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
    case '40C·04':
      return montarMiStock(
        tester,
        repo: repo ?? repo858(descuadre: true),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
    case '40C·05':
      return montarMiStock(
        tester,
        repo: repo ?? MiStockEnMemoria(productos: const []),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
    case '40C·06':
      final r = repo ?? repo858()
        ..lecturaPendiente = Completer<void>();
      final a = await montarMiStock(tester, repo: r, tamano: tamano, escala: escala);
      await tester.tap(find.text('abrir mi stock'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      return a;
    case '40C·07':
      return montarMiStock(
        tester,
        repo: (repo ?? repo858())..falloAlLeer = const FailureMiStockNoDisponible(),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
    case '40C·08':
      return montarMiStock(
        tester,
        repo: repo ?? repo858(sinSubir: true),
        tamano: tamano,
        escala: escala,
        abrir: 'movimientos',
      );
    case '40D·01':
      return montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
    case '40D·02':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repoSinCargar858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester);
      return a;
    case '40D·03':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await tocarEnStock(tester, tarjetaDelLibro);
      return a;
    case '40D·04':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester, cantidad: 2, motivo: 'Libros dañados', salen: true);
      return a;
    case '40D·05':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repo858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester, cantidad: 8, motivo: 'Conteo', salen: true);
      return a;
    case '40D·06':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repoSinCargar858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester);
      await tocarEnStock(tester, botonPrincipalDeStock);
      return a;
    case '40D·07':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repoSinCargar858(),
        tamano: tamano,
        escala: escala,
        abrir: 'mi stock',
      );
      await tocarEnStock(tester, botonPrincipalDeStock);
      await armarAjuste(tester, libro: 'Salud y Hogar');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      return a;
    case '40D·08':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repoSinCargar858(),
        sinConexion: true,
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester);
      return a;
    case '40D·09':
      final a = await montarMiStock(
        tester,
        repo: repo ?? repoSinCargar858(),
        tamano: tamano,
        escala: escala,
        abrir: 'ajustar libro',
      );
      await armarAjuste(tester);
      a.repo.falloAlAjustar = const FailureAjusteDeStockNoGuardado(causa: 'qa');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 20);
      return a;
  }
  throw ArgumentError('artboard desconocido: $id');
}

/// Una captura PNG de lo que se ve (hojas y avisos incluidos) en `.dart_tool/qa_capturas/858_<nombre>.png`.
Future<void> capturar858(WidgetTester tester, String nombre) async {
  if (!conCapturas858) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    final limpio = nombre.replaceAll('·', '-');
    File('${dir.path}/858_$limpio.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

/// Baja hasta el final del primer scroll (lo perezoso se arma) para que un desborde escondido aparezca.
Future<void> recorrerHastaElFinal858(WidgetTester tester) async {
  final lista = find.byType(Scrollable);
  if (lista.evaluate().isEmpty) return;
  for (var i = 0; i < 12; i++) {
    await tester.drag(lista.first, const Offset(0, -400), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
  }
}
