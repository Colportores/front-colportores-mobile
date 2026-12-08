import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../pedidos/presentation/pages/pedir_pedido_page.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../../transferencias/presentation/pages/pedir_transferencia_page.dart';
import '../../../transferencias/presentation/pages/transferencias_page.dart';
import '../../../transferencias/presentation/providers/transferencias_providers.dart'
    show ultimaBajadaDeTransferenciasProvider;
import '../../../transferencias/presentation/widgets/piezas_transferencias.dart'
    show BannerDeTransferencia, TipoDeBanner;
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/mi_stock.dart';
import '../providers/stock_providers.dart';
import '../textos_stock.dart';
import '../widgets/piezas_stock.dart';
import 'ajustar_stock_page.dart';
import 'movimientos_del_producto_page.dart';

/// «Mi stock» (vista 40 C, HU-STK-004 y HU-STK-007, #549): lo que la colportora tiene de cada producto **ahora**,
/// por pestañas (libros, revistas, misioneros), con lo que debe entregar y el último pedido.
///
/// Todo sale del teléfono, así que sin conexión se ve igual (40C·03). Lo que ya entregó y el servidor todavía no
/// descontó se descuenta al leer ([MiStockLocalDataSource]); si da menos que cero, el producto queda marcado
/// «Revisar» con el número en rojo y el aviso pide contar y ajustar (40C·04). Sin nada cargado (40C·05) la
/// acción principal es cargarlo. Mientras se lee, tres bloques grises (40C·06); si no se puede leer, el error con
/// «Reintentar» (40C·07), nunca «todavía no cargaste tu stock». Una fila abre el historial del libro (40C·08) y
/// «Ajustar» abre 40D.
class MiStockPage extends ConsumerStatefulWidget {
  const MiStockPage({super.key, required this.colportorId});

  /// UUID del colportor con la sesión iniciada.
  final String colportorId;

  static Future<void> abrir(BuildContext context, {required String colportorId}) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => MiStockPage(colportorId: colportorId)));

  @override
  ConsumerState<MiStockPage> createState() => _MiStockPageState();
}

class _MiStockPageState extends ConsumerState<MiStockPage> {
  CategoriaDelStock? _categoria;

  /// Ya se está abriendo otra pantalla: un segundo toque no abre otra encima.
  var _abriendo = false;

  Future<void> _abrir(Future<void> Function() abrir) async {
    if (_abriendo) return;
    _abriendo = true;
    try {
      await abrir();
    } finally {
      _abriendo = false;
    }
  }

  void _avisar(String? mensaje) {
    if (mensaje == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  /// Abre «Ajustar mi stock». Con [productoId] (el único libro en descuadre, 40C·04) el ajuste llega con ese libro
  /// ya elegido, como desde su historial (40D·01); sin él, hay que elegirlo en 40D·03.
  Future<void> _ajustar({String? productoId}) => _abrir(() async {
    final aviso = await AjustarStockPage.abrir(
      context,
      colportorId: widget.colportorId,
      productoId: productoId,
    );
    _avisar(aviso);
  });

  Future<void> _verMovimientos(ProductoEnMiStock p) => _abrir(() async {
    await MovimientosDelProductoPage.abrir(context, colportorId: widget.colportorId, producto: p);
  });

  Future<void> _hacerUnPedido() =>
      _abrir(() async => PedirPedidoPage.abrir(context, colportorId: widget.colportorId));

  Future<void> _pedirTransferencia() => _abrir(() async {
    final verLista = await PedirTransferenciaPage.abrir(context, colportorId: widget.colportorId);
    if (verLista == true && mounted) {
      await TransferenciasPage.abrir(context, colportorId: widget.colportorId);
    }
  });

  @override
  Widget build(BuildContext context) {
    final id = widget.colportorId;
    final stock = ref.watch(miStockProvider(id));
    final sinConexion = ref.watch(conexionProvider).value == TipoConexion.sinConexion;
    final ahora = ref.read(relojStockProvider)();

    final productos = stock.value;
    final List<Widget> cuerpo;
    var sinNada = false;
    if (stock.isLoading && !stock.hasValue) {
      cuerpo = const [EsqueletoDeStock()];
    } else if (stock.hasError) {
      final falla = stock.error;
      cuerpo = [
        AvisoDeVenta(
          key: const Key('mi_stock_error'),
          texto: falla is Failure ? falla.mensaje : const FailureMiStockNoDisponible().mensaje,
          textoAccion: TextosStock.reintentar,
          alAccion: () => ref.invalidate(miStockProvider(id)),
        ),
      ];
    } else if (productos!.isEmpty) {
      sinNada = true;
      cuerpo = [
        if (sinConexion) ..._avisoSinConexion(),
        const HeroDeStock(
          key: Key('mi_stock_vacio'),
          glifo: '▤',
          titulo: TextosStock.sinStockTitulo,
          texto: TextosStock.sinStockTexto,
        ),
      ];
    } else {
      final categorias = [
        for (final c in CategoriaDelStock.values)
          if (productos.any((p) => p.categoria == c)) c,
      ];
      final actual = categorias.contains(_categoria) ? _categoria! : categorias.first;
      final visibles = [
        for (final p in productos)
          if (p.categoria == actual) p,
      ];
      final descuadres = [
        for (final p in productos)
          if (p.descuadre) p,
      ];
      cuerpo = [
        if (sinConexion) ..._avisoSinConexion(),
        if (descuadres.isNotEmpty) ...[
          AvisoDeVenta(
            key: const Key('mi_stock_descuadre'),
            error: false,
            texto: descuadres.length == 1
                ? TextosStock.descuadreDe(descuadres.single)
                : TextosStock.descuadreDeVarios(descuadres.length),
            textoAccion: TextosStock.ajustarStock,
            // Con un solo libro en descuadre, «Ajustar stock» llega con ese libro ya elegido; con varios, hay que
            // elegir cuál (40D·03).
            alAccion: () => unawaited(
              _ajustar(productoId: descuadres.length == 1 ? descuadres.single.id : null),
            ),
          ),
          const SizedBox(height: 9),
        ],
        Wrap(
          spacing: 8,
          children: [
            for (final c in categorias)
              ChipDeVenta(
                key: Key('mi_stock_chip_${c.name}'),
                texto: TextosStock.chip(c, productos.where((p) => p.categoria == c).length),
                elegido: c == actual,
                alPresionar: () => setState(() => _categoria = c),
              ),
          ],
        ),
        const SizedBox(height: 9),
        for (final p in visibles)
          Padding(
            key: Key('mi_stock_fila_${p.id}'),
            padding: const EdgeInsets.only(bottom: 9),
            child: TarjetaDeProductoEnStock(
              producto: p,
              alPresionar: () => unawaited(_verMovimientos(p)),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          TextosStock.actualizado(ref.watch(ultimaBajadaDeTransferenciasProvider).value, ahora),
          key: const Key('mi_stock_actualizado'),
          style: TextStyle(fontSize: 12.5, color: context.colores.gris),
        ),
      ];
    }

    final conAjustar = !sinNada;
    return Scaffold(
      key: const Key('mi_stock_pagina'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  CabeceraDeStock(
                    eyebrow: TextosStock.eyebrow,
                    titulo: TextosStock.titulo,
                    alVolver: () => Navigator.of(context).maybePop(),
                    textoAccion: conAjustar ? TextosStock.ajustar : null,
                    alAccion: conAjustar ? () => unawaited(_ajustar()) : null,
                  ),
                  ...cuerpo,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BotonDeVenta(
                    texto: sinNada ? TextosStock.cargarMiStock : TextosStock.hacerUnPedido,
                    alPresionar: () => unawaited(sinNada ? _ajustar() : _hacerUnPedido()),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    key: const Key('mi_stock_secundaria'),
                    onPressed: () => unawaited(sinNada ? _hacerUnPedido() : _pedirTransferencia()),
                    style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: Text(
                      sinNada ? TextosStock.hacerUnPedido : TextosStock.pedirTransferencia,
                      style: TextStyle(fontWeight: FontWeight.w600, color: context.colores.azul),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _avisoSinConexion() => const [
    BannerDeTransferencia(
      key: Key('mi_stock_sin_conexion'),
      texto: TextosStock.sinConexion,
      tipo: TipoDeBanner.sinConexion,
    ),
    SizedBox(height: 9),
  ];
}
