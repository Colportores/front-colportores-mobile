import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../mapa/presentation/widgets/dialogos_modificar.dart'
    show confirmarDescartarLoEscrito;
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../../transferencias/presentation/widgets/piezas_transferencias.dart'
    show BannerDeTransferencia, TipoDeBanner;
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/mi_stock.dart';
import '../../domain/usecases/ajustar_stock_use_case.dart';
import '../providers/stock_providers.dart';
import '../textos_stock.dart';
import '../widgets/piezas_stock.dart';

/// «Ajustar mi stock» (vista 40 D, HU-STK-004, #549): la colportora carga su stock inicial o lo corrige con una
/// entrada o una salida, cuántas y un motivo de la lista («Stock inicial», «Libros dañados», «Conteo»), sin
/// texto libre (decisión de Cristian, 28/10, «Ajuste stock»). Sube por el motor como un movimiento de ajuste que
/// no se edita: un ajuste equivocado se corrige con otro.
///
/// - **Falta el motivo** (40D·01): el botón apagado dice qué falta; abajo, cómo queda antes de guardar.
/// - **Elegir el libro** (40D·03): una hoja con lo que se vende y lo que ya tiene stock.
/// - **Salen más de los que tenés** (40D·05): el aviso dice cuántos tenés y cómo seguir; el botón queda apagado.
/// - **Confirmar** (40D·06): una sola hoja, porque después no se edita.
/// - **Guardando**: el botón no admite otro toque y la pantalla no se cierra.
/// - **Sin conexión** (40D·08): se guarda en el teléfono y sube solo.
/// - **Error** (40D·09): no se guardó nada, lo elegido queda y el botón pasa a «Reintentar» con el mismo id (un
///   reintento no ajusta dos veces).
/// - **Guardado** (40D·07): vuelve a donde estaba y devuelve el aviso «Ajuste guardado. Salud y Hogar quedó en
///   10.»
///
/// Devuelve ese aviso, o `null` si cerró sin guardar.
class AjustarStockPage extends ConsumerStatefulWidget {
  const AjustarStockPage({super.key, required this.colportorId, this.productoId});

  final String colportorId;

  /// El libro ya elegido (desde su historial, «Ajustar este libro»); sin él, hay que elegirlo.
  final String? productoId;

  static Future<String?> abrir(
    BuildContext context, {
    required String colportorId,
    String? productoId,
  }) => Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => AjustarStockPage(colportorId: colportorId, productoId: productoId),
    ),
  );

  @override
  ConsumerState<AjustarStockPage> createState() => _AjustarStockPageState();
}

class _AjustarStockPageState extends ConsumerState<AjustarStockPage> {
  late final String _ajusteId;
  String? _productoId;
  var _sentido = SentidoDeAjuste.entran;
  var _cantidad = 0;
  MotivoDeAjuste? _motivo;

  /// Hay un guardado en curso: no admite otro toque, no deja salir.
  var _guardando = false;

  /// La última falla al guardar (40D·09); `null` si no hay.
  Failure? _falla;

  /// Ya confirmó lo que está en pantalla: un reintento tras una falla no vuelve a preguntar.
  var _confirmado = false;

  var _eligiendo = false;
  var _confirmando = false;
  var _cerrando = false;
  var _preguntando = false;

  /// El desplazamiento del formulario: tras una falla vuelve arriba, donde está el aviso.
  final _desplazamiento = ScrollController();

  @override
  void initState() {
    super.initState();
    _ajusteId = ref.read(generadorIdAjusteProvider)();
    _productoId = widget.productoId;
  }

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  bool get _hayAlgoEscrito => _cantidad > 0 || _motivo != null;

  /// Lo elegido cambió: la falla de antes ya no habla de esto y hay que volver a confirmar.
  void _cambio(VoidCallback f) {
    if (_guardando) return;
    setState(() {
      f();
      _falla = null;
      _confirmado = false;
    });
  }

  ProductoEnMiStock? _producto(List<ProductoEnMiStock> lista) {
    final id = _productoId;
    if (id == null) return null;
    return lista.where((p) => p.id == id).firstOrNull;
  }

  bool _excede(ProductoEnMiStock p) => _sentido == SentidoDeAjuste.salen && _cantidad > p.tengo;

  bool _sePuede(ProductoEnMiStock? p) =>
      !_guardando && p != null && _cantidad > 0 && _motivo != null && !_excede(p);

  String? _nota(ProductoEnMiStock? p) {
    if (_guardando) return null;
    if (p == null) return TextosStock.elegiElLibro;
    if (_cantidad == 0) return TextosStock.ponCuantos;
    if (_motivo == null) return TextosStock.elegiElMotivo;
    return null;
  }

  int _queda(ProductoEnMiStock p) =>
      p.tengo + (_sentido == SentidoDeAjuste.entran ? _cantidad : -_cantidad);

  Future<void> _elegirLibro(List<ProductoEnMiStock> lista) async {
    if (_eligiendo || _guardando || _cerrando) return;
    _eligiendo = true;
    try {
      final elegido = await mostrarHojaDeProductos(
        context,
        productos: lista,
        elegido: _producto(lista),
      );
      if (elegido != null && mounted) _cambio(() => _productoId = elegido.id);
    } finally {
      _eligiendo = false;
    }
  }

  Future<void> _guardar(ProductoEnMiStock p) async {
    final motivo = _motivo;
    if (!_sePuede(p) || _confirmando || _cerrando || motivo == null) return;
    if (!_confirmado) {
      _confirmando = true;
      bool si;
      try {
        si = await mostrarHojaConfirmarAjuste(
          context,
          texto: TextosStock.confirmarTexto(
            nombre: p.nombre,
            sentido: _sentido,
            cantidad: _cantidad,
            motivo: motivo,
            queda: _queda(p),
          ),
        );
      } finally {
        _confirmando = false;
      }
      if (!si || !mounted || _guardando) return;
      _confirmado = true;
    }
    setState(() {
      _guardando = true;
      _falla = null;
    });
    try {
      final resultado = await ref.read(ajustarStockUseCaseProvider)(
        AjustarStockParams(
          ajusteId: _ajusteId,
          colportorId: widget.colportorId,
          productoId: p.id,
          sentido: _sentido,
          cantidad: _cantidad,
          motivo: motivo,
          tengo: p.tengo,
        ),
      );
      if (!mounted) return;
      resultado.fold((falla) => _fallo(falla), (_) {
        _cerrando = true;
        Navigator.of(context).pop(TextosStock.ajusteGuardado(p.nombre, _queda(p)));
      });
    } on Object {
      if (mounted) _fallo(const FailureAjusteDeStockNoGuardado(causa: 'excepcion'));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// El guardado falló: el aviso va arriba de todo y, con la letra grande, el formulario es más alto que la
  /// pantalla y quien tocó el botón está abajo; se lleva el desplazamiento al aviso para que lo vea (QA #549, H1).
  void _fallo(Failure falla) {
    setState(() => _falla = falla);
    if (_desplazamiento.hasClients) _desplazamiento.jumpTo(0);
  }

  Future<void> _atras() async {
    if (_guardando || _preguntando || _cerrando) return;
    if (_hayAlgoEscrito) {
      _preguntando = true;
      bool descartar;
      try {
        descartar = await confirmarDescartarLoEscrito(context);
      } finally {
        _preguntando = false;
      }
      if (!mounted || !descartar || _guardando) return;
    }
    _cerrando = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ajustables = ref.watch(productosAjustablesProvider(widget.colportorId));
    final sinConexion = ref.watch(conexionProvider).value == TipoConexion.sinConexion;
    final lista = ajustables.value ?? const <ProductoEnMiStock>[];
    final p = _producto(lista);
    final cargandoLista = ajustables.isLoading && !ajustables.hasValue;

    final textoDelBoton = _falla != null ? TextosStock.reintentar : TextosStock.guardarAjuste;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) unawaited(_atras());
      },
      child: Scaffold(
        key: const Key('ajustar_stock_pagina'),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _desplazamiento,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    CabeceraVenta(
                      eyebrow: TextosStock.eyebrowDelLibro,
                      titulo: TextosStock.tituloAjustar,
                      cerrar: true,
                      alVolver: _guardando ? null : () => unawaited(_atras()),
                    ),
                    if (sinConexion) ...[
                      const BannerDeTransferencia(
                        key: Key('ajustar_sin_conexion'),
                        texto: TextosStock.sinConexionAjuste,
                        tipo: TipoDeBanner.sinConexion,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_falla != null) ...[
                      AvisoDeVenta(key: const Key('ajustar_error'), texto: _falla!.mensaje),
                      const SizedBox(height: 10),
                    ],
                    if (ajustables.hasError) ...[
                      AvisoDeVenta(
                        key: const Key('ajustar_lista_error'),
                        texto: const FailureMiStockNoDisponible().mensaje,
                        textoAccion: TextosStock.reintentar,
                        alAccion: () =>
                            ref.invalidate(productosAjustablesProvider(widget.colportorId)),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TarjetaDeProductoAAjustar(
                      key: const Key('ajustar_producto'),
                      elegido: p,
                      alPresionar: _guardando || cargandoLista
                          ? null
                          : () => unawaited(_elegirLibro(lista)),
                    ),
                    const SizedBox(height: 10),
                    const RotuloDeSeccion(TextosStock.entranOSalen),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (s, texto) in [
                          (SentidoDeAjuste.entran, TextosStock.entran),
                          (SentidoDeAjuste.salen, TextosStock.salen),
                        ])
                          ChipDeVenta(
                            key: Key('ajustar_sentido_${s.name}'),
                            texto: texto,
                            elegido: s == _sentido,
                            alPresionar: () => _cambio(() => _sentido = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilaDeCantidad(
                      key: const Key('ajustar_cantidad'),
                      titulo: TextosStock.cuantos,
                      precio: p == null ? null : TextosStock.tenes(p.tengo),
                      cantidad: _cantidad,
                      alCambiar: (n) => _cambio(() => _cantidad = n),
                    ),
                    const SizedBox(height: 10),
                    const RotuloDeSeccion(TextosStock.motivo),
                    const SizedBox(height: 6),
                    for (final m in MotivoDeAjuste.values)
                      Padding(
                        key: Key('ajustar_motivo_${m.name}'),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FilaElegible(
                          titulo: m.rotulo,
                          elegida: m == _motivo,
                          alPresionar: () => _cambio(() => _motivo = m),
                        ),
                      ),
                    if (p != null && _excede(p))
                      AvisoDeVenta(
                        key: const Key('ajustar_excede'),
                        texto: TextosStock.salenMasDeLosQueTenes(p.tengo, _cantidad),
                      )
                    else if (p != null)
                      _TeQueda(queda: _queda(p)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: BotonDeVenta(
                  texto: textoDelBoton,
                  textoOcupado: TextosStock.guardando,
                  ocupado: _guardando,
                  nota: _nota(p),
                  alPresionar: _sePuede(p) ? () => unawaited(_guardar(p!)) : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Te queda 10»: cómo queda el stock antes de guardar (40D·01).
class _TeQueda extends StatelessWidget {
  const _TeQueda({required this.queda});

  final int queda;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '${TextosStock.teQueda}: ${TextosStock.cantidad(queda)}',
      child: ExcludeSemantics(
        child: Container(
          key: const Key('ajustar_te_queda'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: context.colores.tarjeta,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colores.borde),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  TextosStock.teQueda,
                  style: TextStyle(fontSize: 14, color: context.colores.gris),
                ),
              ),
              Text(
                TextosStock.cantidad(queda),
                key: const Key('ajustar_te_queda_valor'),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: queda < 0 ? context.colores.error : context.colores.tinta,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
