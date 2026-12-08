import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/mi_stock.dart';
import '../providers/stock_providers.dart';
import '../textos_stock.dart';
import '../widgets/piezas_stock.dart';
import 'ajustar_stock_page.dart';

/// «Un libro: sus movimientos» (vista 40 C·08, HU-STK-004): lo que entró y salió de un producto, el más nuevo
/// primero, con lo que todavía no subió marcado «Sin subir». El historial no se edita: un ajuste equivocado se
/// corrige con otro ajuste («Ajustar este libro»).
class MovimientosDelProductoPage extends ConsumerStatefulWidget {
  const MovimientosDelProductoPage({super.key, required this.colportorId, required this.producto});

  final String colportorId;

  /// El producto tal como estaba en «Mi stock» al tocarlo: da el título mientras la lista vuelve a leerse.
  final ProductoEnMiStock producto;

  static Future<void> abrir(
    BuildContext context, {
    required String colportorId,
    required ProductoEnMiStock producto,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MovimientosDelProductoPage(colportorId: colportorId, producto: producto),
    ),
  );

  @override
  ConsumerState<MovimientosDelProductoPage> createState() => _MovimientosDelProductoPageState();
}

class _MovimientosDelProductoPageState extends ConsumerState<MovimientosDelProductoPage> {
  var _abriendo = false;

  Future<void> _ajustar() async {
    if (_abriendo) return;
    _abriendo = true;
    try {
      final aviso = await AjustarStockPage.abrir(
        context,
        colportorId: widget.colportorId,
        productoId: widget.producto.id,
      );
      if (aviso != null && mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(aviso)));
      }
    } finally {
      _abriendo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final clave = (colportorId: widget.colportorId, productoId: widget.producto.id);
    final movimientos = ref.watch(movimientosDelProductoProvider(clave));
    // Lo que tiene ahora se lee de «Mi stock» (cambia con cada ajuste); mientras llega, lo que traía al abrir.
    final p =
        ref
            .watch(miStockProvider(widget.colportorId))
            .value
            ?.where((x) => x.id == widget.producto.id)
            .firstOrNull ??
        widget.producto;
    final ahora = ref.read(relojStockProvider)();

    final List<Widget> cuerpo;
    if (movimientos.isLoading && !movimientos.hasValue) {
      cuerpo = const [EsqueletoDeStock()];
    } else if (movimientos.hasError) {
      cuerpo = [
        AvisoDeVenta(
          key: const Key('movimientos_error'),
          texto: TextosStock.errorMovimientos,
          textoAccion: TextosStock.reintentar,
          alAccion: () => ref.invalidate(movimientosDelProductoProvider(clave)),
        ),
      ];
    } else if (movimientos.requireValue.isEmpty) {
      cuerpo = [
        Padding(
          key: const Key('movimientos_vacio'),
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            TextosStock.sinMovimientos,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: context.colores.gris),
          ),
        ),
      ];
    } else {
      cuerpo = [
        for (final m in movimientos.requireValue)
          Padding(
            key: Key('movimiento_${m.id}'),
            padding: const EdgeInsets.only(bottom: 8),
            child: FilaDeMovimiento(movimiento: m, ahora: ahora),
          ),
      ];
    }

    return Scaffold(
      key: const Key('movimientos_pagina'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  CabeceraVenta(
                    eyebrow: TextosStock.eyebrowDelLibro,
                    titulo: p.nombre,
                    subtitulo: TextosStock.subtituloDelLibro(p),
                    alVolver: () => Navigator.of(context).maybePop(),
                  ),
                  const RotuloDeSeccion(TextosStock.movimientos),
                  const SizedBox(height: 6),
                  ...cuerpo,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: BotonDeVenta(
                texto: TextosStock.ajustarEste(p),
                alPresionar: () => unawaited(_ajustar()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
