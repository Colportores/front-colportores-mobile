import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/dispositivo/abridor_ajustes_sistema.dart';
import '../../../../core/dispositivo/ajustes_en_esta_plataforma.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../catalogo/presentation/formato_precios.dart';
import '../../domain/entities/pedido.dart';
import '../../domain/usecases/cancelar_pedido_use_case.dart';
import '../providers/pedidos_providers.dart';
import '../textos_pedidos.dart';
import '../widgets/piezas_pedidos.dart';
import 'confirmar_recibido_page.dart';
import 'pedir_pedido_page.dart';

/// El detalle de un pedido (vista 37B·02 y 37B·03, HU-STK-009): cuánto vale, en qué estado está y qué lleva.
/// Se lee de la base del teléfono, así que se ve sin conexión.
///
/// - **Por autorizar**: «Cancelar pedido» (la colportora lo puede cancelar mientras no esté autorizado; no
///   vuelve atrás, así que se confirma) y, si pasaba el límite, el aviso de que su coordinador lo tiene en
///   cuenta.
/// - **No autorizado**: el motivo de su coordinador y «Armar uno nuevo».
/// - **No se envió** (#748): el servidor rechazó el pedido al sincronizar; la causa, qué hacer y «Armar uno
///   nuevo». No se cancela (no llegó) ni se borra.
/// - **No se pudo confirmar** (#805): el servidor rechazó la confirmación de lo recibido; la causa, qué hacer
///   y lo que se contó. Si es algo que la colportora corrige (`RC003`, contó de más, o `RC004`, la hora de su
///   teléfono; #812) ofrece «Volver a confirmar»: reabre el conteo y encola una confirmación nueva, y la
///   rechazada no se descarta. Con el resto de los códigos, «Avisale a tu coordinador» y sin botón.
/// - **Despachado** (37C·02, #790): con el flujo de recibir disponible, el aviso de qué hacer y «Confirmar lo
///   recibido»; sin él, solo lectura.
/// - **Recibido** con lo confirmado (37C·06): lo que se sumó al stock y, por línea, recibido de despachado.
///   Con una diferencia que todavía no llegó (#820; en espera, descontada o, desde #830, sin que la coordinadora
///   haya decidido: el teléfono no depende de esa decisión): «Falta llegar: N» y, si el teléfono sabe
///   confirmarlo, «Confirmar lo que llegó» (la misma pantalla, solo por esa diferencia). Si el servidor no
///   aceptó lo que llegó (#823, p. ej. `RC005` de un servidor viejo: la coordinadora todavía no decidió), el
///   aviso dice qué pasó y la línea queda como la tiene el servidor, para volver a confirmarla.
/// - Autorizado, despachado, recibido y cancelado: solo lectura (el canvas no los dibuja; con lo autorizado
///   cuando el coordinador redujo una línea).
///
/// Cancelar guarda la cancelación en el teléfono y la sube sola; si falla, el botón vuelve a habilitarse y el
/// pedido sigue como estaba.
class DetalleDePedidoPage extends ConsumerStatefulWidget {
  const DetalleDePedidoPage({super.key, required this.colportorId, required this.pedidoId});

  final String colportorId;
  final String pedidoId;

  static Future<void> abrir(
    BuildContext context, {
    required String colportorId,
    required String pedidoId,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => DetalleDePedidoPage(colportorId: colportorId, pedidoId: pedidoId),
    ),
  );

  @override
  ConsumerState<DetalleDePedidoPage> createState() => _DetalleDePedidoPageState();
}

class _DetalleDePedidoPageState extends ConsumerState<DetalleDePedidoPage> {
  var _cancelando = false;
  Failure? _falla;

  /// Ya se está abriendo «¿Qué te llegó?»: un segundo toque antes de que termine no abre otra encima.
  var _abriendoRecibir = false;

  Future<void> _confirmarLoRecibido() async {
    if (_abriendoRecibir) return;
    _abriendoRecibir = true;
    try {
      await ConfirmarRecibidoPage.abrir(
        context,
        colportorId: widget.colportorId,
        pedidoId: widget.pedidoId,
      );
    } finally {
      _abriendoRecibir = false;
    }
  }

  /// Ya se están abriendo los ajustes de fecha y hora: un segundo toque no abre otra vez.
  var _abriendoAjustesDeHora = false;

  /// «Abrir ajustes de fecha y hora» (#812, `RC004`): si la plataforma no pudo abrirlos, un aviso dice cómo
  /// llegar a mano. Nunca deja el botón trabado.
  Future<void> _abrirAjustesDeFechaYHora() async {
    if (_abriendoAjustesDeHora) return;
    _abriendoAjustesDeHora = true;
    setState(() {});
    final mensajero = ScaffoldMessenger.maybeOf(context);
    var abierta = false;
    try {
      abierta = await ref.read(abridorAjustesSistemaProvider).abrirFechaYHora();
    } on Object {
      abierta = false;
    } finally {
      _abriendoAjustesDeHora = false;
      if (mounted) setState(() {});
    }
    if (!abierta) {
      mensajero?.showSnackBar(
        const SnackBar(content: Text(TextosPedidos.noPudimosAbrirAjustesDeFechaYHora)),
      );
    }
  }

  Future<void> _cancelar() async {
    if (_cancelando) return;
    final confirmo = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text(TextosPedidos.cancelarTitulo),
        content: const Text(TextosPedidos.cancelarTexto),
        actions: [
          TextButton(
            key: const Key('pedido_no_cancelar'),
            onPressed: () => Navigator.of(contexto).pop(false),
            child: const Text(TextosPedidos.noCancelar),
          ),
          TextButton(
            key: const Key('pedido_si_cancelar'),
            onPressed: () => Navigator.of(contexto).pop(true),
            child: const Text(TextosPedidos.cancelarConfirmar),
          ),
        ],
      ),
    );
    if (confirmo != true || !mounted || _cancelando) return;
    final cancelar = ref.read(cancelarPedidoUseCaseProvider);
    // La guarda es un campo: corta el segundo toque aunque llegue antes de que se redibuje.
    _cancelando = true;
    setState(() => _falla = null);
    try {
      final resultado = await cancelar(
        CancelarPedidoParams(pedidoId: widget.pedidoId, colportorId: widget.colportorId),
      );
      if (!mounted) return;
      // Si salió bien, el pedido cancelado llega por la lectura de la base.
      resultado.fold((falla) => setState(() => _falla = falla), (_) {});
    } on Object {
      if (mounted) setState(() => _falla = const FailurePedidoNoCancelado());
    } finally {
      _cancelando = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pedidos = ref.watch(pedidosProvider(widget.colportorId));
    final nombres = ref.watch(nombresDeProductosPedidoProvider).value ?? const <String, String>{};
    final ahora = ref.read(relojPedidoProvider)();

    Pedido? pedido;
    for (final p in pedidos.value ?? const <Pedido>[]) {
      if (p.id == widget.pedidoId) pedido = p;
    }

    final Widget cuerpo;
    Widget? pie;
    String eyebrow = TextosPedidos.eyebrowMis;
    String titulo = TextosPedidos.tituloMis;
    String? subtitulo;
    if (pedidos.isLoading && !pedidos.hasValue) {
      cuerpo = const EsqueletoDePedidos();
    } else if (pedidos.hasError) {
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: AvisoDePedido(
          clase: ClaseDeAviso.error,
          texto: TextosPedidos.errorTraer,
          textoDelBoton: TextosPedidos.reintentar,
          alTocarElBoton: () => ref.invalidate(pedidosProvider(widget.colportorId)),
        ),
      );
    } else if (pedido == null) {
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Text(
          TextosPedidos.pedidoNoEncontrado,
          key: const Key('pedido_no_encontrado'),
          style: TextStyle(fontSize: 14, height: 1.45, color: context.colores.gris),
        ),
      );
    } else {
      eyebrow = TextosPedidos.eyebrowDetalle(pedido, ahora);
      titulo = FormatoPrecios.monto(pedido.montoVigenteCentavos);
      subtitulo = TextosPedidos.subtituloDetalle(pedido, ahora);
      // El flujo de «Confirmar lo recibido» solo se ofrece si el teléfono sabe confirmarlo (#790).
      final sePuedeRecibir =
          pedido.estado.sePuedeConfirmarLoRecibido &&
          ref.watch(recepcionDelPedidoRepositoryProvider) != null;
      // «Volver a confirmar» (#812): el rechazo es de los que ella corrige y el teléfono sabe confirmar.
      final sePuedeVolverAConfirmar =
          pedido.sePuedeVolverAConfirmar && ref.watch(recepcionDelPedidoRepositoryProvider) != null;
      final recibido =
          pedido.estado == EstadoDelPedido.recibido && pedido.unidadesRecibidas != null;
      final verStock = ref.watch(verMiStockDesdeLosPedidosProvider);
      // «Confirmar lo que llegó» (#820): el pedido recibido al que le falta llegar algo y el teléfono sabe
      // confirmarlo.
      final sePuedeConfirmarLoQueLlego =
          pedido.sePuedeConfirmarLoQueLlego &&
          ref.watch(confirmarLoQueLlegoDespuesUseCaseProvider) != null;
      cuerpo = recibido
          ? Column(
              spacing: 10,
              children: [
                if (_falla != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AvisoDePedido(clase: ClaseDeAviso.error, texto: _falla!.mensaje),
                  ),
                // Lo que llegó tarde y el servidor no aceptó (#823): la línea sigue como la tiene el servidor.
                if (pedido.rechazoDeLaLlegada != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AvisoDePedido(
                      key: const Key('pedido_llegada_rechazada'),
                      clase: ClaseDeAviso.error,
                      texto: TextosPedidos.noSePudoConfirmarLoQueLlego(pedido.rechazoDeLaLlegada),
                    ),
                  ),
                ResumenDeLoRecibido(pedido: pedido, nombres: nombres),
              ],
            )
          : _Cuerpo(
              pedido: pedido,
              nombres: nombres,
              falla: _falla,
              avisoDeRecibir: sePuedeRecibir,
              conBotonDeReconfirmar: sePuedeVolverAConfirmar,
              rutaDeFechaYHora: ref.watch(puedeAbrirAjustesDelSistemaProvider)
                  ? null
                  : RutasDeAjustesEnIos.fechaYHora,
              alAbrirAjustesDeFechaYHora:
                  sePuedeVolverAConfirmar &&
                      pedido.rechazoAlConfirmar == CausaDelRechazoAlConfirmar.horaNoValida &&
                      ref.watch(puedeAbrirAjustesDelSistemaProvider)
                  ? () => unawaited(_abrirAjustesDeFechaYHora())
                  : null,
              abriendoAjustesDeFechaYHora: _abriendoAjustesDeHora,
            );
      pie = switch (pedido.estado) {
        EstadoDelPedido.autorizado ||
        EstadoDelPedido.despachado when sePuedeRecibir => BotonDePedido(
          texto: TextosPedidos.confirmarLoRecibido,
          alTocar: () => unawaited(_confirmarLoRecibido()),
        ),
        EstadoDelPedido.noSePudoConfirmar when sePuedeVolverAConfirmar => BotonDePedido(
          texto: TextosPedidos.volverAConfirmar,
          alTocar: () => unawaited(_confirmarLoRecibido()),
        ),
        EstadoDelPedido.recibido when recibido && sePuedeConfirmarLoQueLlego => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            BotonDePedido(
              key: const Key('pedido_confirmar_lo_que_llego'),
              texto: TextosPedidos.confirmarLoQueLlego,
              alTocar: () => unawaited(_confirmarLoRecibido()),
            ),
            if (verStock != null)
              BotonDePedido(
                texto: TextosPedidos.verMiStock,
                secundario: true,
                alTocar: () => verStock(context),
              ),
          ],
        ),
        EstadoDelPedido.recibido when recibido && verStock != null => BotonDePedido(
          texto: TextosPedidos.verMiStock,
          alTocar: () => verStock(context),
        ),
        EstadoDelPedido.porAutorizar => BotonDePedido(
          texto: _cancelando ? TextosPedidos.cancelando : TextosPedidos.cancelarPedido,
          ocupado: _cancelando,
          secundario: true,
          peligro: true,
          alTocar: () => unawaited(_cancelar()),
        ),
        EstadoDelPedido.rechazado || EstadoDelPedido.noSeEnvio => BotonDePedido(
          texto: TextosPedidos.armarUnoNuevo,
          alTocar: () => unawaited(PedirPedidoPage.abrir(context, colportorId: widget.colportorId)),
        ),
        _ => null,
      };
    }

    return PaginaDePedidos(
      clave: const Key('pedido_detalle'),
      encabezado: CabeceraDePedidos(
        eyebrow: eyebrow,
        titulo: titulo,
        subtitulo: subtitulo,
        glifo: '‹',
        alVolver: () => Navigator.of(context).maybePop(),
      ),
      cuerpo: cuerpo,
      pie: pie,
    );
  }
}

class _Cuerpo extends StatelessWidget {
  const _Cuerpo({
    required this.pedido,
    required this.nombres,
    required this.falla,
    this.avisoDeRecibir = false,
    this.conBotonDeReconfirmar = false,
    this.rutaDeFechaYHora,
    this.alAbrirAjustesDeFechaYHora,
    this.abriendoAjustesDeFechaYHora = false,
  });

  final Pedido pedido;
  final Map<String, String> nombres;
  final Failure? falla;

  /// Autorizado (o despachado, datos viejos) y con el flujo de recibir disponible: el aviso que dice qué hacer (37C·02).
  final bool avisoDeRecibir;

  /// «No se pudo confirmar» con «Volver a confirmar» en el pie (#812): el aviso manda a tocarlo.
  final bool conBotonDeReconfirmar;

  /// Dónde está la fecha y la hora en iOS, que no deja abrir esa pantalla: va en el texto. `null` en Android.
  final String? rutaDeFechaYHora;

  /// «Abrir ajustes de fecha y hora» (Android, `RC004`, #812); `null` = sin el botón.
  final VoidCallback? alAbrirAjustesDeFechaYHora;
  final bool abriendoAjustesDeFechaYHora;

  @override
  Widget build(BuildContext context) {
    final lineas = pedido.lineas;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (falla != null) AvisoDePedido(clase: ClaseDeAviso.error, texto: falla!.mensaje),
          if (pedido.estado == EstadoDelPedido.rechazado)
            AvisoDePedido(
              clase: ClaseDeAviso.error,
              texto: TextosPedidos.noAutorizado(pedido.motivoRechazo),
            ),
          if (pedido.estado == EstadoDelPedido.noSeEnvio)
            AvisoDePedido(
              clase: ClaseDeAviso.error,
              texto: TextosPedidos.noSeEnvio(pedido.rechazoAlEnviar),
            ),
          if (pedido.estado == EstadoDelPedido.noSePudoConfirmar)
            AvisoDePedido(
              clase: ClaseDeAviso.error,
              texto: TextosPedidos.noSePudoConfirmar(
                pedido.rechazoAlConfirmar,
                conBoton: conBotonDeReconfirmar,
                rutaDeFechaYHora: rutaDeFechaYHora,
              ),
            ),
          if (pedido.estado == EstadoDelPedido.noSePudoConfirmar &&
              alAbrirAjustesDeFechaYHora != null)
            BotonDePedido(
              key: const Key('pedido_abrir_ajustes_hora'),
              texto: TextosPedidos.abrirAjustesDeFechaYHora,
              ocupado: abriendoAjustesDeFechaYHora,
              secundario: true,
              alTocar: alAbrirAjustesDeFechaYHora,
            ),
          if (pedido.estado == EstadoDelPedido.cancelado)
            const AvisoDePedido(
              clase: ClaseDeAviso.sinConexion,
              texto: TextosPedidos.pedidoCancelado,
            ),
          if (lineas.isNotEmpty)
            CuadroDeDatos(
              hijos: [
                for (final l in lineas)
                  FilaDeDato(
                    key: Key('pedido_linea_${l.productoId}'),
                    rotulo: nombres[l.productoId] ?? TextosPedidos.productoSinNombre,
                    valor:
                        // Lo que contó queda a la vista: la confirmación no se aceptó, pero no se perdió.
                        pedido.estado == EstadoDelPedido.noSePudoConfirmar &&
                            l.cantidadRecibida != null
                        ? TextosPedidos.deTotal(l.cantidadRecibida!, l.cantidadVigente)
                        : l.cantidadAutorizada != null && l.cantidadAutorizada != l.cantidad
                        ? TextosPedidos.lineaAutorizada(l.cantidad, l.cantidadAutorizada!)
                        : TextosPedidos.linea(l.cantidad),
                    mono: false,
                  ),
              ],
            ),
          if (avisoDeRecibir)
            const AvisoDePedido(clase: ClaseDeAviso.info, texto: TextosPedidos.avisoPorRecibir),
          // Solo mientras sigue en juego: un pedido ya decidido no necesita el aviso.
          if (pedido.excedeLimite && pedido.estado == EstadoDelPedido.porAutorizar)
            const AvisoDePedido(clase: ClaseDeAviso.limite, texto: TextosPedidos.excedioElLimite),
        ],
      ),
    );
  }
}
