import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../../tickets/presentation/flujo_ticket_de_tarjeta.dart';
import '../../../tickets/presentation/providers/tickets_providers.dart'
    show fotoDelTicketDisponibleProvider;
import '../../../tickets/presentation/textos_ticket.dart';
import '../../../ventas/presentation/formato_venta.dart';
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/cobranza.dart';
import '../../domain/entities/detalle_del_cobro.dart';
import '../providers/cobranzas_providers.dart';
import '../textos_anular_cobro.dart';
import '../textos_cobro.dart';
import '../textos_corregir_cobro.dart';
import '../widgets/piezas_anular_cobro.dart';
import '../widgets/piezas_cobro.dart';
import 'anular_cobro_page.dart';
import 'corregir_cobro_page.dart';

/// «Detalle del cobro» (vista 30 B y 30 C, HU-COB-006, artboards 30B-01, 30B-05, 30C-01, 30C-07, 30C-09,
/// 30C-10 y 30C-11): lo que se cobró, hasta cuándo se puede corregir o anular y, si hace falta, «Corregir
/// monto o medio» y «Anular cobro». Se abre desde un cobro del historial (la ficha de la persona o la hoja de
/// la casa) con el id del cobro; la vista 39 no vuelve a pedir nada. Al terminar o cancelar vuelve a donde
/// estaba; cancelar no cambia nada.
///
/// - **Detalle** (30C-01): fecha, medio y estado, con «Corregir monto o medio» (lo más común: se equivocó al
///   cargar) y «Anular cobro» debajo, en rojo, y «Podés corregirlo o anularlo hasta …» (72 h desde el cobro,
///   el mismo plazo para las dos cosas).
/// - **Corregido** (30C-07): un aviso dice cuándo se corrigió y cómo decía antes; se puede volver a corregir
///   dentro del mismo plazo.
/// - **Corrección rechazada** (30C-09): el servidor no aplicó la corrección porque el cobro ya estaba fijo: el
///   cobro sigue como estaba, no tiene botones y dice a quién hablarle (Cristian, 30/11: un cobro fijo no se
///   corrige en ningún lado; el coordinador solo lo puede anular desde el panel).
/// - **Anulado** (30B-05): el estado dice «Anulado · motivo», el resumen muestra el saldo que volvió y no
///   hay botón. Recién anulado, un aviso lo dice; al volver a entrar, el cobro sigue anulado.
/// - **Pasaron las 72 h** (30C-11): ya no se puede corregir ni anular, ni siquiera por el coordinador
///   (decisión de Cristian, 23/10, «Anular 72 h»).
/// - **Ticket validado** (30C-10): con el ticket de la tarjeta validado por el coordinador, la colportora no
///   corrige ni anula sola: le habla a él (decisiones de Cristian, 23/10 y 27/10, «Cobro fijo»). Lo dice
///   [ticketValidadoDelCobroProvider], con el ticket local del cobro (HU-COB-007, #426).
/// - **Falta el ticket** (HU-COB-007, decisión P4 de #169): un cobro con tarjeta vivo y sin ticket
///   (`cobranza.ticket_id` vacío) lleva la marca «Falta el ticket» con «Sacar foto del ticket», que abre
///   `FlujoTicketDeTarjeta` con ese cobro. Al volver se lee de nuevo el cobro: con el ticket guardado la
///   marca desaparece; si se cerró la cámara sin sacar nada, sigue.
/// - Además lee el cobro: cargando, ya no está y error de lectura con «Reintentar».
///
/// Devuelve `true` si en esta visita se anuló el cobro y `false` si no.
class DetalleDelCobroPage extends ConsumerStatefulWidget {
  const DetalleDelCobroPage({super.key, required this.cobranzaId, required this.colportorId});

  final String cobranzaId;

  /// UUID del usuario con la sesión iniciada.
  final String colportorId;

  /// Abre la pantalla encima de la actual. `true` si se anuló el cobro.
  static Future<bool> abrir(
    BuildContext context, {
    required String cobranzaId,
    required String colportorId,
  }) async {
    final anulo = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DetalleDelCobroPage(cobranzaId: cobranzaId, colportorId: colportorId),
      ),
    );
    return anulo ?? false;
  }

  @override
  ConsumerState<DetalleDelCobroPage> createState() => _DetalleDelCobroPageState();
}

enum _Lectura { cargando, lista, ausente, conError }

class _DetalleDelCobroPageState extends ConsumerState<DetalleDelCobroPage> {
  var _lectura = _Lectura.cargando;
  DetalleDelCobro? _detalle;

  /// Se anuló en esta visita: el aviso de 30B-05 se muestra una vez.
  var _recienAnulado = false;

  /// Se anuló en esta visita (lo que devuelve la pantalla).
  var _anulo = false;

  /// Hay una pantalla abierta desde acá: no admite otra encima.
  var _navegando = false;

  /// La pantalla se está cerrando: un segundo toque no vuelve a hacer `pop`.
  var _cerrando = false;

  @override
  void initState() {
    super.initState();
    unawaited(_leer());
  }

  DateTime _ahora() => ref.read(relojCobroProvider)();

  Future<void> _leer({bool mostrarCarga = true}) async {
    if (mostrarCarga) setState(() => _lectura = _Lectura.cargando);
    try {
      final leido = await ref.read(anulacionDeCobroRepositoryProvider).detalle(widget.cobranzaId);
      if (!mounted) return;
      leido.fold(
        (_) => setState(() => _lectura = _Lectura.conError),
        (detalle) => setState(() {
          _detalle = detalle;
          _lectura = detalle == null ? _Lectura.ausente : _Lectura.lista;
        }),
      );
    } on Object {
      if (mounted) setState(() => _lectura = _Lectura.conError);
    }
  }

  void _cerrar() {
    if (_cerrando) return;
    _cerrando = true;
    Navigator.of(context).pop(_anulo);
  }

  /// «Sacar foto del ticket» de la marca «Falta el ticket»: abre la foto del ticket (vista 29 C) con
  /// este cobro y, al volver, lee el cobro de nuevo para que la marca refleje si quedó el ticket.
  Future<void> _sacarFotoDelTicket(Cobranza cobro) async {
    if (_navegando || _cerrando) return;
    _navegando = true;
    try {
      await FlujoTicketDeTarjeta.abrir(context, cobro: cobro, colportorId: widget.colportorId);
      if (!mounted) return;
      await _leer(mostrarCarga: false);
    } finally {
      _navegando = false;
    }
  }

  Future<void> _corregir(DetalleDelCobro detalle) async {
    if (_navegando || _cerrando) return;
    if (!detalle.dentroDelPlazo(_ahora())) {
      // Pasaron las 72 h mientras tenía la pantalla abierta: se redibuja como 30C-11.
      setState(() {});
      return;
    }
    _navegando = true;
    try {
      final salida = await CorregirCobroPage.abrir(
        context,
        detalle: detalle,
        colportorId: widget.colportorId,
      );
      if (salida == null || !mounted) return;
      await _leer(mostrarCarga: false);
    } finally {
      _navegando = false;
    }
  }

  Future<void> _anular(DetalleDelCobro detalle) async {
    if (_navegando || _cerrando) return;
    if (!detalle.dentroDelPlazo(_ahora())) {
      // Pasaron las 72 h mientras tenía la pantalla abierta: se redibuja como 30B-06.
      setState(() {});
      return;
    }
    _navegando = true;
    try {
      final salida = await AnularCobroPage.abrir(
        context,
        detalle: detalle,
        colportorId: widget.colportorId,
      );
      if (salida == null || !mounted) return;
      if (salida == SalidaDeAnular.anulada) _anulo = true;
      await _leer(mostrarCarga: false);
      if (mounted) setState(() => _recienAnulado = salida == SalidaDeAnular.anulada);
    } finally {
      _navegando = false;
    }
  }

  // --- Dibujo -----------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final detalle = _detalle;
    final cuerpo = switch (_lectura) {
      _Lectura.cargando => _marco(
        cabecera: _cabecera(),
        hijos: const [EsqueletoDelCobro(etiqueta: TextosAnularCobro.cargando)],
      ),
      _Lectura.ausente => _marco(
        cabecera: _cabecera(),
        hijos: const [
          AvisoDeVenta(key: Key('detalle_cobro_ausente'), texto: TextosAnularCobro.sinElCobro),
        ],
        cta: BotonDeVenta(texto: TextosAnularCobro.volver, alPresionar: _cerrar),
      ),
      _Lectura.conError => _marco(
        cabecera: _cabecera(),
        hijos: [
          AvisoDeVenta(
            key: const Key('detalle_cobro_error_lectura'),
            texto: TextosAnularCobro.errorDeLectura,
            textoAccion: TextosAnularCobro.reintentar,
            alAccion: () => unawaited(_leer()),
          ),
        ],
      ),
      _Lectura.lista when detalle != null => _detalleListo(detalle),
      _ => _marco(
        cabecera: _cabecera(),
        hijos: const [EsqueletoDelCobro(etiqueta: TextosAnularCobro.cargando)],
      ),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _cerrar();
      },
      child: cuerpo,
    );
  }

  Widget _cabecera([DetalleDelCobro? d]) => CabeceraVenta(
    eyebrow: TextosAnularCobro.eyebrowDetalle,
    titulo: d == null
        ? TextosAnularCobro.tituloGenerico
        : TextosAnularCobro.titulo(FormatoVenta.monto(d.cobranza.montoCentavos), d.cobranza.medio),
    subtitulo: d == null
        ? null
        : TextosAnularCobro.subtituloDetalle(d.cliente, d.venta.numeroTalonario),
    alVolver: _cerrar,
  );

  Widget _marco({required Widget cabecera, required List<Widget> hijos, Widget? cta}) {
    return Scaffold(
      key: const Key('detalle_cobro_pagina'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [cabecera, ...hijos],
              ),
            ),
            if (cta != null) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: cta),
          ],
        ),
      ),
    );
  }

  Widget _detalleListo(DetalleDelCobro d) {
    final c = d.cobranza;
    final ahora = _ahora();
    final anulado = c.estaAnulado;
    final enPlazo = d.dentroDelPlazo(ahora);
    final rechazada = d.correccionRechazada;
    final ticketValidado =
        !anulado && (ref.watch(ticketValidadoDelCobroProvider(c.id)).asData?.value ?? false);
    // Corregir y anular van juntos (30C-01): mismo plazo, mismo ticket sin validar y un cobro que no quedó fijo.
    final sePuedeActuar = !anulado && enPlazo && !ticketValidado && !rechazada;
    final faltaElTicket = !anulado && c.medio == MedioCobranza.tarjeta && c.ticketId == null;
    final camara = faltaElTicket && ref.watch(fotoDelTicketDisponibleProvider);
    // Con letra muy grande, «Corregir», «Anular» y la nota del plazo pegados al pie le quitan la pantalla a lo de
    // arriba (la marca «Falta el ticket» y su acción): la nota pasa a la lista, debajo del detalle.
    final notaEnLaLista = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final notaDelPlazo = Padding(
      padding: EdgeInsets.only(top: notaEnLaLista ? 12 : 8),
      child: Text(
        TextosAnularCobro.hastaCuando(d.puedeAnularseHasta),
        key: const Key('detalle_cobro_plazo'),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, color: context.colores.gris),
      ),
    );
    return _marco(
      cabecera: _cabecera(d),
      hijos: [
        if (_recienAnulado && anulado) ...[
          AvisoDeCobroHecho(
            texto: TextosAnularCobro.anulado(FormatoVenta.monto(d.venta.saldoCentavos)),
          ),
          const SizedBox(height: 10),
        ],
        if (rechazada) ...[
          AvisoDeVenta(
            key: const Key('detalle_cobro_correccion_rechazada'),
            texto: TextosCorregirCobro.correccionRechazada(
              d.rechazoDeLaCorreccion!,
              FormatoVenta.monto(c.montoCentavos),
              c.medio,
            ),
          ),
          const SizedBox(height: 10),
        ] else if (!anulado && c.fueCorregido) ...[
          AvisoDeCobroHecho(texto: TextosCorregirCobro.corregido(d, ahora)),
          const SizedBox(height: 10),
        ],
        if (ticketValidado) ...[
          const AvisoInformativo(
            clave: Key('detalle_cobro_ticket_validado'),
            texto: TextosCorregirCobro.ticketValidado,
          ),
          const SizedBox(height: 10),
        ],
        if (faltaElTicket) ...[
          AvisoDeVenta(
            key: const Key('detalle_cobro_falta_ticket'),
            error: false,
            texto: TextosAnularCobro.faltaElTicket,
            textoAccion: camara ? TextosTicket.sacarFotoDelTicket : null,
            alAccion: camara ? () => unawaited(_sacarFotoDelTicket(c)) : null,
          ),
          const SizedBox(height: 10),
        ],
        FilasDelCobro(
          datos: [
            DatoDelCobro(
              clave: 'detalle_cobro_fecha',
              rotulo: TextosAnularCobro.fecha,
              valor: TextosAnularCobro.fechaDelCobro(c.fecha, ahora),
            ),
            DatoDelCobro(
              clave: 'detalle_cobro_medio',
              rotulo: TextosAnularCobro.medio,
              valor: TextosAnularCobro.medioDelCobro(c),
            ),
            DatoDelCobro(
              clave: 'detalle_cobro_estado',
              rotulo: TextosAnularCobro.estado,
              valor: anulado
                  ? TextosAnularCobro.estadoAnulado(c.motivoAnulacion)
                  : TextosAnularCobro.registrado,
              rojo: anulado,
            ),
          ],
        ),
        if (sePuedeActuar && notaEnLaLista) notaDelPlazo,
        if (anulado) ...[
          const SizedBox(height: 12),
          ResumenDeLaVenta(
            titulo: TextosCobro.ventaDel(
              d.venta.numeroTalonario,
              FormatoAnulacion.aMontevideo(d.venta.fecha),
            ),
            totalCentavos: d.venta.montoTotalCentavos,
            cobradoCentavos: d.venta.cobradoCentavos,
            saldoCentavos: d.venta.saldoCentavos,
          ),
        ],
        if (!anulado && !enPlazo) ...[
          const SizedBox(height: 12),
          const AvisoInformativo(texto: TextosAnularCobro.fueraDePlazo),
        ],
      ],
      cta: sePuedeActuar
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BotonDeVenta(
                  key: const Key('detalle_cobro_corregir'),
                  texto: TextosCorregirCobro.corregirMontoOMedio,
                  alPresionar: () => unawaited(_corregir(d)),
                ),
                const SizedBox(height: 8),
                BotonAnularCobro(alPresionar: () => unawaited(_anular(d))),
                if (!notaEnLaLista) notaDelPlazo,
              ],
            )
          : null,
    );
  }
}
