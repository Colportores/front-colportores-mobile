// Arnés de las pantallas de la vista 40 C y D (HU-STK-004, #549): «Mi stock», el historial de un libro y «Ajustar
// mi stock» con un repositorio en memoria, la conexión a mano y un inicio que abre cada pantalla.
import 'dart:async';

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/ajuste_de_stock.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/stock/domain/repositories/mi_stock_repository.dart';
import 'package:colportores_mobile/features/stock/presentation/pages/ajustar_stock_page.dart';
import 'package:colportores_mobile/features/stock/presentation/pages/mi_stock_page.dart';
import 'package:colportores_mobile/features/stock/presentation/pages/movimientos_del_producto_page.dart';
import 'package:colportores_mobile/features/stock/presentation/providers/stock_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:colportores_mobile/features/transferencias/presentation/providers/transferencias_providers.dart'
    show ultimaBajadaDeTransferenciasProvider;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'agendar_visita_arnes.dart' show asentarAgendar;
import 'recuperacion_arnes.dart' show ConexionControlable;
import 'tema_de_prueba.dart';

/// El «ahora» del canvas: jueves 03/12/2026, 14:40 en Montevideo (17:40 UTC).
final ahoraDeMiStock = DateTime.utc(2026, 12, 3, 17, 40);

/// Un producto de «Mi stock» con lo que el canvas dibuja.
ProductoEnMiStock productoDeStock(
  String id,
  String nombre,
  int tengo, {
  CategoriaDelStock categoria = CategoriaDelStock.libros,
  bool esBonificable = false,
  int? delServidor,
  int entregadoSinSubir = 0,
  int porEntregar = 0,
  DateTime? ultimoPedido,
  AjusteDeHoy? ajusteDeHoy,
}) => ProductoEnMiStock(
  id: id,
  nombre: nombre,
  categoria: categoria,
  esBonificable: esBonificable,
  tengo: tengo,
  delServidor: delServidor ?? tengo,
  entregadoSinSubir: entregadoSinSubir,
  porEntregar: porEntregar,
  ultimoPedido: ultimoPedido,
  ajusteDeHoy: ajusteDeHoy,
);

/// Los cuatro libros y los dos misioneros y revistas de 40C·01 y 40C·02.
List<ProductoEnMiStock> productosDelCanvasDeStock() => [
  productoDeStock(
    'p-1',
    'Salud y Hogar',
    6,
    esBonificable: true,
    porEntregar: 2,
    ultimoPedido: DateTime.utc(2026, 10, 15, 15),
  ),
  productoDeStock('p-2', 'Nuestros Hijos', 2, esBonificable: true),
  productoDeStock(
    'p-3',
    'El Deseado de Todas las Gentes',
    4,
    ultimoPedido: DateTime.utc(2026, 10, 15, 15),
  ),
  productoDeStock('p-4', 'Vida Sana · 3 tomos', 3, ultimoPedido: DateTime.utc(2026, 10, 15, 15)),
  productoDeStock('r-1', 'Revista Señales', 5, categoria: CategoriaDelStock.revistas),
  productoDeStock('r-2', 'Revista Vida', 1, categoria: CategoriaDelStock.revistas),
  productoDeStock('m-1', 'La Gran Esperanza', 12, categoria: CategoriaDelStock.misioneros),
];

/// Un movimiento del historial.
MovimientoDeStock movimientoDeStock(
  String id,
  ClaseDeMovimiento clase,
  DateTime cuando,
  int unidades, {
  String? contraparte,
  String? talonario,
  int? numeroDePedido,
  MotivoDeAjuste? motivo,
  bool loCargoElla = false,
  bool sinSubir = false,
  bool rechazado = false,
}) => MovimientoDeStock(
  id: id,
  clase: clase,
  cuando: cuando,
  unidades: unidades,
  contraparte: contraparte,
  talonario: talonario,
  numeroDePedido: numeroDePedido,
  motivo: motivo,
  loCargoElla: loCargoElla,
  sinSubir: sinSubir,
  rechazado: rechazado,
);

/// El stock del teléfono en memoria: lo que las pantallas leen y los ajustes que guardan.
class MiStockEnMemoria implements MiStockRepository {
  MiStockEnMemoria({List<ProductoEnMiStock>? productos, this._ajustables})
    : productos = productos ?? productosDelCanvasDeStock();

  List<ProductoEnMiStock> productos;
  List<ProductoEnMiStock>? _ajustables;
  final movimientos = <String, List<MovimientoDeStock>>{};

  /// Lo que lee `observar` si no es `null`: el error de lectura.
  Failure? falloAlLeer;

  /// Mientras no se complete, la lectura queda «cargando».
  Completer<void>? lecturaPendiente;

  /// Lo que devuelve `ajustar` si no es `null`.
  Failure? falloAlAjustar;

  /// Mientras no se complete, `ajustar` no termina (un guardado en vuelo).
  Completer<void>? ajusteDemorado;

  /// Un ajuste que termina con una excepción en vez de un `Either` (la red de seguridad de la pantalla).
  bool ajustarLanza = false;

  final ajustes = <AjusteDeStock>[];
  var intentos = 0;
  final _avisos = StreamController<void>.broadcast();

  List<ProductoEnMiStock> get ajustables => _ajustables ?? productos;

  set ajustables(List<ProductoEnMiStock> v) => _ajustables = v;

  /// Cambia lo que hay y avisa a quien está mirando.
  void cambiar(void Function() f) {
    f();
    _avisos.add(null);
  }

  Stream<T> _flujo<T>(T Function() leer) async* {
    final falla = falloAlLeer;
    if (falla != null) throw falla;
    final pendiente = lecturaPendiente;
    if (pendiente != null) await pendiente.future;
    yield leer();
    await for (final _ in _avisos.stream) {
      yield leer();
    }
  }

  @override
  Stream<List<ProductoEnMiStock>> observar(String colportorId) => _flujo(() => List.of(productos));

  @override
  Stream<List<ProductoEnMiStock>> observarAjustables(String colportorId) =>
      _flujo(() => List.of(ajustables));

  @override
  Stream<List<MovimientoDeStock>> observarMovimientos(String colportorId, String productoId) =>
      _flujo(() => List.of(movimientos[productoId] ?? const []));

  @override
  Future<Either<Failure, AjusteGuardado>> ajustar(AjusteDeStock ajuste) async {
    intentos++;
    await ajusteDemorado?.future;
    if (ajustarLanza) throw StateError('se rompió');
    final falla = falloAlAjustar;
    if (falla != null) return Left(falla);
    if (ajustes.any((a) => a.id == ajuste.id)) {
      return Right(AjusteGuardado(ajuste: ajuste, yaEstaba: true));
    }
    ajustes.add(ajuste);
    cambiar(() {
      // El producto sin stock cargado todavía no está en «Mi stock»: sale de lo que se puede ajustar.
      final base = [
        ...productos,
        ...ajustables,
      ].where((p) => p.id == ajuste.productoId).firstOrNull;
      if (base == null) return;
      final nuevo = ProductoEnMiStock(
        id: base.id,
        nombre: base.nombre,
        categoria: base.categoria,
        esBonificable: base.esBonificable,
        tengo: base.tengo + ajuste.conSigno,
        delServidor: base.delServidor,
        ajusteDeHoy: AjusteDeHoy(
          sentido: ajuste.sentido,
          cantidad: ajuste.cantidad,
          motivo: ajuste.motivo,
        ),
      );
      productos = [
        for (final p in productos)
          if (p.id != base.id) p,
        nuevo,
      ]..sort((a, b) => a.id.compareTo(b.id));
    });
    return Right(AjusteGuardado(ajuste: ajuste));
  }
}

class ArnesMiStock {
  ArnesMiStock({required this.repo, required this.conexion, required this.ahora});

  final MiStockEnMemoria repo;
  final ConexionControlable conexion;

  /// El reloj de las pantallas; se mueve cambiando este campo.
  DateTime ahora;

  /// Lo que devolvió cada vez que `AjustarStockPage.abrir` terminó.
  final ajustar = <String?>[];

  /// Para numerar los ids de los ajustes: «ajuste-1», «ajuste-2»…
  var siguienteId = 0;
}

/// Monta un inicio con botones («abrir mi stock», «abrir ajustar», «abrir libro», «abrir movimientos») y, si
/// [abrir] es uno de ellos, lo toca.
Future<ArnesMiStock> montarMiStock(
  WidgetTester tester, {
  MiStockEnMemoria? repo,
  String colportor = 'juan',
  String productoId = 'p-1',
  DateTime? ahora,
  DateTime? ultimaBajada,
  bool sinConexion = false,
  double escala = 1,
  Size tamano = const Size(390, 844),
  String? abrir,
}) async {
  final arnes = ArnesMiStock(
    repo: repo ?? MiStockEnMemoria(),
    conexion: ConexionControlable()
      ..tipo = sinConexion ? TipoConexion.sinConexion : TipoConexion.wifi,
    ahora: ahora ?? ahoraDeMiStock,
  );
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        miStockRepositoryProvider.overrideWithValue(arnes.repo),
        miStockProvider.overrideWith((ref, id) => arnes.repo.observar(id)),
        productosAjustablesProvider.overrideWith((ref, id) => arnes.repo.observarAjustables(id)),
        movimientosDelProductoProvider.overrideWith(
          (ref, clave) => arnes.repo.observarMovimientos(clave.colportorId, clave.productoId),
        ),
        ultimaBajadaDeTransferenciasProvider.overrideWith(
          (ref) async => ultimaBajada ?? DateTime.utc(2026, 12, 3, 17, 30),
        ),
        monitorConectividadProvider.overrideWithValue(arnes.conexion),
        relojStockProvider.overrideWithValue(() => arnes.ahora),
        generadorIdAjusteProvider.overrideWithValue(() => 'ajuste-${++arnes.siguienteId}'),
      ],
      child: MaterialApp(
        theme: temaDeLasPruebas(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => MiStockPage.abrir(context, colportorId: colportor),
                    child: const Text('abrir mi stock'),
                  ),
                  TextButton(
                    onPressed: () async {
                      arnes.ajustar.add(
                        await AjustarStockPage.abrir(context, colportorId: colportor),
                      );
                    },
                    child: const Text('abrir ajustar'),
                  ),
                  TextButton(
                    onPressed: () async {
                      arnes.ajustar.add(
                        await AjustarStockPage.abrir(
                          context,
                          colportorId: colportor,
                          productoId: productoId,
                        ),
                      );
                    },
                    child: const Text('abrir ajustar libro'),
                  ),
                  TextButton(
                    onPressed: () => MovimientosDelProductoPage.abrir(
                      context,
                      colportorId: colportor,
                      producto: arnes.repo.productos.firstWhere(
                        (p) => p.id == productoId,
                        orElse: () => productoDeStock(productoId, 'Libro', 0),
                      ),
                    ),
                    child: const Text('abrir movimientos'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (abrir != null) await abrirPantallaDeStock(tester, abrir);
  return arnes;
}

/// Toca el botón de arranque [cual] y deja correr la apertura.
Future<void> abrirPantallaDeStock(WidgetTester tester, String cual) async {
  await tester.tap(find.text('abrir $cual'));
  await asentarAgendar(tester);
}

final paginaMiStock = find.byKey(const Key('mi_stock_pagina'));
final paginaMovimientos = find.byKey(const Key('movimientos_pagina'));
final paginaAjustar = find.byKey(const Key('ajustar_stock_pagina'));
final botonPrincipalDeStock = find.byKey(const Key('venta_cta'));
final tarjetaDelLibro = find.byKey(const Key('ajustar_producto'));
final confirmarSi = find.byKey(const Key('ajustar_confirmar_si'));
final confirmarNo = find.byKey(const Key('ajustar_confirmar_no'));
final hojaListo = find.byKey(const Key('ajustar_hoja_listo'));

FilledButton elBotonDeStock(WidgetTester tester) =>
    tester.widget<FilledButton>(botonPrincipalDeStock);

/// Trae [f] a la vista: la lista es perezosa y con letra grande el widget puede no estar armado.
Future<void> traerAlAlcanceDeStock(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    final lista = find.byType(Scrollable).first;
    // Lo que no está armado puede estar arriba o abajo: primero al tope y de ahí hacia abajo.
    await tester.drag(lista, const Offset(0, 5000), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 300, scrollable: lista, maxScrolls: 400);
    }
  }
  await tester.ensureVisible(f.first);
  await tester.pump();
}

Future<void> tocarEnStock(WidgetTester tester, Finder f) async {
  await traerAlAlcanceDeStock(tester, f);
  await tester.tap(f.first);
  await asentarAgendar(tester);
}

/// Abre la hoja de libros y elige a [nombre] con «Listo».
Future<void> elegirLibro(WidgetTester tester, String nombre) async {
  await tocarEnStock(tester, tarjetaDelLibro);
  await tocarEnStock(tester, find.text(nombre));
  await tocarEnStock(tester, hojaListo);
}

/// Sube la cantidad del ajuste en [veces] con el «+» de su fila.
Future<void> sumarCantidad(WidgetTester tester, [int veces = 1]) async {
  final fila = find.byKey(const Key('ajustar_cantidad'));
  await traerAlAlcanceDeStock(tester, fila);
  final mas = find.descendant(of: fila, matching: find.byIcon(Icons.add_circle_outline));
  await tester.ensureVisible(mas);
  await tester.pump();
  for (var i = 0; i < veces; i++) {
    await tester.tap(mas);
    await tester.pump();
  }
}

/// Baja la cantidad del ajuste en [veces] con el «−» de su fila.
Future<void> restarCantidad(WidgetTester tester, [int veces = 1]) async {
  final fila = find.byKey(const Key('ajustar_cantidad'));
  await traerAlAlcanceDeStock(tester, fila);
  final menos = find.descendant(of: fila, matching: find.byIcon(Icons.remove_circle_outline));
  await tester.ensureVisible(menos);
  await tester.pump();
  for (var i = 0; i < veces; i++) {
    await tester.tap(menos);
    await tester.pump();
  }
}

/// El ajuste del canvas de 40D·02, listo para guardar: [libro], [cantidad] entran por [motivo].
Future<void> armarAjuste(
  WidgetTester tester, {
  String? libro,
  int cantidad = 10,
  String motivo = 'Stock inicial',
  bool salen = false,
}) async {
  if (libro != null) await elegirLibro(tester, libro);
  if (salen) await tocarEnStock(tester, find.byKey(const Key('ajustar_sentido_salen')));
  await sumarCantidad(tester, cantidad);
  await tocarEnStock(tester, find.text(motivo));
}

/// Un [AjusteDeStock] cualquiera, para sembrar.
AjusteDeStock ajusteDeEjemplo({String id = 'a-1'}) => AjusteDeStock(
  id: id,
  colportorId: 'juan',
  productoId: 'p-1',
  sentido: SentidoDeAjuste.entran,
  cantidad: 1,
  motivo: MotivoDeAjuste.conteo,
  auditoria: Auditoria(createdAt: ahoraDeMiStock, updatedAt: ahoraDeMiStock),
);
