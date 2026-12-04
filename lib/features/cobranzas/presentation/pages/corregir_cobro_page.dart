import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../mapa/presentation/widgets/dialogos_modificar.dart'
    show confirmarDescartarLoEscrito;
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../../ventas/presentation/formato_venta.dart';
import '../../../ventas/presentation/pages/cuando_cobrar_page.dart';
import '../../../ventas/presentation/widgets/piezas_venta.dart';
import '../../domain/entities/cobranza.dart';
import '../../domain/entities/cuota.dart';
import '../../domain/entities/detalle_del_cobro.dart';
import '../../domain/usecases/corregir_cobro_use_case.dart';
import '../../domain/usecases/registrar_cobro_use_case.dart';
import '../providers/cobranzas_providers.dart';
import '../textos_anular_cobro.dart';
import '../textos_cobro.dart';
import '../textos_corregir_cobro.dart';
import '../textos_medio_de_cobro.dart';
import '../widgets/piezas_anular_cobro.dart';
import '../widgets/piezas_medio_de_cobro.dart';

/// Cómo se cerró «Corregir cobro» cuando algo cambió: el detalle vuelve a leer el cobro.
enum SalidaDeCorregir {
  /// El cobro quedó corregido (30C-07).
  corregida,

  /// No se corrigió porque algo ya no es como se vio: pasaron las 72 h (30C-11), el coordinador validó el
  /// ticket (30C-10), el cobro quedó fijo o ya no está.
  recargar,
}

/// «Corregir cobro» (vista 30 C, HU-COB-006, #422 y #587, artboards 30C-02 a 30C-08, 30C-12, 30C-13 y 30C-14): la
/// colportora corrige el monto o el medio de un cobro que cargó mal, sin anularlo y volver a cargar, sin motivo
/// y también sin señal (decisiones de Cristian, 27 y 28/10, «Cobro fijo» y «Corregir off»). Se abre desde
/// [DetalleDelCobroPage] con el cobro ya leído.
///
/// - **Sin cambios** (30C-02): arriba queda a la vista lo que dice ahora el cobro; el botón está apagado y dice
///   por qué.
/// - **Cambia el monto** (30C-03): un aviso dice cómo queda el saldo de la venta y el dinero en mano. **Mayor a
///   lo que se debe** (30C-04): hasta este cobro más el saldo de la venta; el botón queda apagado.
/// - **Cambia el medio** (30C-05): los mismos campos que el cobro con tarjeta (29A) y con transferencia (29B) y
///   un aviso de cómo pasa el dinero.
/// - **Guardando** (30C-06): el botón no admite otro toque y la pantalla no se cierra.
/// - **Sin conexión** (30C-08): la corrección se guarda en el teléfono y sube sola; vale la hora del teléfono.
/// - **Error al guardar** (30C-12): el cobro sigue como estaba, lo cargado queda y el botón pasa a «Reintentar».
/// - **Cuota que vuelve a quedar parcial o vencida** (30C-13 y 30C-14): un aviso lo dice antes de guardar y, al
///   guardar, pregunta «¿Cuándo volvés a cobrar?» por cada una (decisión de Cristian, 30/11). No se reprograma
///   nada sin que ella elija.
///
/// Devuelve cómo se cerró ([SalidaDeCorregir]) o `null` si se canceló sin corregir nada.
class CorregirCobroPage extends ConsumerStatefulWidget {
  const CorregirCobroPage({super.key, required this.detalle, required this.colportorId});

  final DetalleDelCobro detalle;

  /// UUID del usuario con la sesión iniciada.
  final String colportorId;

  static Future<SalidaDeCorregir?> abrir(
    BuildContext context, {
    required DetalleDelCobro detalle,
    required String colportorId,
  }) => Navigator.of(context).push<SalidaDeCorregir>(
    MaterialPageRoute(
      builder: (_) => CorregirCobroPage(detalle: detalle, colportorId: colportorId),
    ),
  );

  @override
  ConsumerState<CorregirCobroPage> createState() => _CorregirCobroPageState();
}

class _CorregirCobroPageState extends ConsumerState<CorregirCobroPage> {
  final _monto = TextEditingController();
  final _scroll = ScrollController();
  final _claveDelAviso = GlobalKey();

  late MedioCobranza _medio;

  /// Tarjeta: `true` = crédito. Solo vale si se tocó o si el medio cambió ([_tipoTocado]).
  var _credito = false;
  var _tipoTocado = false;
  String? _marca;
  final _marcaOtra = TextEditingController();
  final _aprobacion = TextEditingController();
  final _referencia = TextEditingController();
  String? _banco;

  /// Hay un guardado en curso: no admite otro toque, no deja salir y bloquea los campos.
  var _enviando = false;

  /// La última falla al guardar (30C-12); `null` si no hay.
  Failure? _falla;

  /// Lo más que puede valer el cobro según el último rechazo (el saldo cambió desde que se abrió); `null` =
  /// el del detalle que se leyó.
  int? _maximoActualizado;

  /// Las cuotas que el monto escrito dejaría parciales o vencidas (30C-13).
  var _cuotas = const <Cuota>[];
  var _pedidoDeCuotas = 0;

  var _navegando = false;
  var _cerrando = false;
  var _preguntando = false;

  Cobranza get _cobro => widget.detalle.cobranza;

  @override
  void initState() {
    super.initState();
    final c = _cobro;
    _medio = c.medio;
    _monto.text = FormatoVenta.montoParaEditar(c.montoCentavos);
    _credito = c.tarjetaTipo == TipoTarjeta.credito;
    final marca = c.tarjetaMarca;
    if (marca != null) {
      if (TextosMedioDeCobro.marcas.contains(marca)) {
        _marca = marca;
      } else {
        _marca = TextosMedioDeCobro.marcaOtra;
        _marcaOtra.text = marca == TextosMedioDeCobro.marcaOtra ? '' : marca;
      }
    }
    _aprobacion.text = c.numeroAprobacion ?? '';
    _referencia.text = c.referenciaTransferencia ?? '';
    _banco = c.bancoOrigen;
  }

  @override
  void dispose() {
    _monto.dispose();
    _marcaOtra.dispose();
    _aprobacion.dispose();
    _referencia.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DateTime _ahora() => ref.read(relojCobroProvider)();

  // --- Lo que escribió ---------------------------------------------------------------------

  int? get _centavos => FormatoVenta.parsearMonto(_monto.text);

  bool get _montoVacio => _monto.text.trim().isEmpty;

  int get _maximo => _maximoActualizado ?? widget.detalle.saldoSinElCobroCentavos;

  /// Por qué el monto no sirve (30C-04), o `null` si sirve o todavía no escribió nada.
  String? get _errorDelMonto {
    if (_montoVacio) return null;
    final centavos = _centavos;
    if (centavos == null || centavos <= 0) return TextosCobro.montoInvalido;
    if (centavos > _maximo) {
      return TextosCorregirCobro.puedeSerHasta(FormatoVenta.monto(_maximo));
    }
    return null;
  }

  /// El tipo de tarjeta que se guardaría: lo que muestra el control si tocó el tipo o si el medio cambió; si
  /// no, el que ya tenía el cobro (que puede ser ninguno).
  TipoTarjeta? get _tipoParaGuardar {
    if (_medio != MedioCobranza.tarjeta) return null;
    if (_medio != _cobro.medio || _tipoTocado) {
      return _credito ? TipoTarjeta.credito : TipoTarjeta.debito;
    }
    return _cobro.tarjetaTipo;
  }

  /// Los datos del medio elegido, como se guardan; los de otro medio no cuentan.
  ({TipoTarjeta? tipo, String? marca, String? aprobacion, String? referencia, String? banco})
  _datosDelMedio() {
    switch (_medio) {
      case MedioCobranza.efectivo:
        return (tipo: null, marca: null, aprobacion: null, referencia: null, banco: null);
      case MedioCobranza.tarjeta:
        return (
          tipo: _tipoParaGuardar,
          marca: _marca == TextosMedioDeCobro.marcaOtra
              ? RegistrarCobroUseCase.limpiar(_marcaOtra.text) ?? TextosMedioDeCobro.marcaOtra
              : _marca,
          aprobacion: RegistrarCobroUseCase.limpiar(_aprobacion.text),
          referencia: null,
          banco: null,
        );
      case MedioCobranza.transferencia:
        return (
          tipo: null,
          marca: null,
          aprobacion: null,
          referencia: RegistrarCobroUseCase.limpiar(_referencia.text),
          banco: _banco,
        );
    }
  }

  /// Los datos del medio que ya tenía el cobro, con la misma forma que [_datosDelMedio].
  ({TipoTarjeta? tipo, String? marca, String? aprobacion, String? referencia, String? banco})
  get _datosOriginales {
    final c = _cobro;
    return (
      tipo: c.medio == MedioCobranza.tarjeta ? c.tarjetaTipo : null,
      marca: c.medio == MedioCobranza.tarjeta ? c.tarjetaMarca : null,
      aprobacion: c.medio == MedioCobranza.tarjeta ? c.numeroAprobacion : null,
      referencia: c.medio == MedioCobranza.transferencia ? c.referenciaTransferencia : null,
      banco: c.medio == MedioCobranza.transferencia ? c.bancoOrigen : null,
    );
  }

  /// Cambió el monto, el medio o algo del medio: sin eso no hay nada que guardar (30C-02).
  bool get _hayCambio {
    final centavos = _centavos;
    if (centavos == null) return false;
    return centavos != _cobro.montoCentavos ||
        _medio != _cobro.medio ||
        _datosDelMedio() != _datosOriginales;
  }

  bool get _sePuedeGuardar {
    final centavos = _centavos;
    return !_enviando &&
        !_montoVacio &&
        centavos != null &&
        centavos > 0 &&
        _errorDelMonto == null &&
        _hayCambio;
  }

  void _alEscribir(String _) {
    setState(() => _falla = null);
    _pedirLasCuotas();
  }

  void _elegirMedio(MedioCobranza medio) {
    if (_enviando || medio == _medio) return;
    setState(() {
      _medio = medio;
      _falla = null;
    });
  }

  /// Pregunta qué cuotas dejaría parciales o vencidas el monto escrito (30C-13). Solo una baja del monto puede
  /// reabrir una cuota; con otro monto el aviso se va. Un pedido más nuevo pisa a uno más viejo que llega tarde.
  void _pedirLasCuotas() {
    final centavos = _centavos;
    final n = ++_pedidoDeCuotas;
    if (centavos == null || centavos <= 0 || centavos >= _cobro.montoCentavos) {
      if (_cuotas.isNotEmpty) setState(() => _cuotas = const []);
      return;
    }
    unawaited(() async {
      try {
        final r = await ref
            .read(correccionDeCobroRepositoryProvider)
            .cuotasQueQuedanSinCubrir(
              cobranzaId: _cobro.id,
              montoCentavos: centavos,
              ahora: _ahora(),
            );
        if (!mounted || n != _pedidoDeCuotas) return;
        setState(() => _cuotas = r.getOrElse(() => const []));
      } on Object {
        // Sin la cuenta no se muestra el aviso; al guardar se pregunta igual por las cuotas que queden así.
        if (mounted && n == _pedidoDeCuotas) setState(() => _cuotas = const []);
      }
    }());
  }

  Future<void> _elegirBanco() async {
    if (_enviando || _navegando) return;
    _navegando = true;
    try {
      final elegido = await mostrarHojaBancoDeOrigen(context, actual: _banco);
      if (elegido == null || !mounted) return;
      setState(() => _banco = elegido.isEmpty ? null : elegido);
    } finally {
      _navegando = false;
    }
  }

  // --- Guardar -----------------------------------------------------------------------------

  Future<void> _guardar() async {
    final centavos = _centavos;
    if (centavos == null || !_sePuedeGuardar || _cerrando) return;
    setState(() {
      _enviando = true;
      _falla = null;
    });
    CorreccionHecha? hecha;
    try {
      final d = _datosDelMedio();
      final resultado = await ref.read(corregirCobroUseCaseProvider)(
        CorregirCobroParams(
          cobranzaId: _cobro.id,
          colportorId: widget.colportorId,
          montoCentavos: centavos,
          medio: _medio,
          tarjetaTipo: d.tipo,
          tarjetaMarca: d.marca,
          numeroAprobacion: d.aprobacion,
          referenciaTransferencia: d.referencia,
          bancoOrigen: d.banco,
        ),
      );
      if (!mounted) return;
      resultado.fold(_alFallar, (h) => hecha = h);
    } on Object {
      if (mounted) _fallo(const FailureCobroNoCorregido(causa: 'excepcion'));
    }
    final corregida = hecha;
    if (corregida == null) {
      if (mounted) setState(() => _enviando = false);
      return;
    }
    // «¿Cuándo volvés a cobrar?» por cada cuota que quedó parcial o vencida: sigue «guardando» (la pantalla no se
    // cierra ni admite otro toque) hasta que contestó todas.
    try {
      await _preguntarPorLasCuotas(corregida.cuotasPorReprogramar);
    } on Object {
      // La corrección ya quedó guardada: una falla al preguntar por las cuotas no la deshace ni la esconde.
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
        _cerrar(SalidaDeCorregir.corregida);
      }
    }
  }

  void _alFallar(Failure falla) {
    switch (falla) {
      case FailureCorreccionFueraDePlazo() ||
          FailureCorreccionConTicketValidado() ||
          FailureCorreccionDeCobroFijo() ||
          FailureCobroAusente():
        // Lo que se vio ya no es así: el detalle lo vuelve a leer y lo dice (30C-09, 30C-10, 30C-11).
        setState(() => _enviando = false);
        _cerrar(SalidaDeCorregir.recargar);
      case FailureCorreccionMayorAlSaldo(:final maximoCentavos):
        // El saldo cambió desde que se abrió: el campo lo dice con el tope de ahora.
        setState(() {
          _maximoActualizado = maximoCentavos;
          _enviando = false;
        });
      default:
        _fallo(falla);
    }
  }

  void _fallo(Failure falla) {
    setState(() {
      _falla = falla;
      _enviando = false;
    });
    // El aviso está arriba del formulario: con letra grande hay que subir para verlo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final contexto = _claveDelAviso.currentContext;
      if (contexto != null && contexto.mounted) {
        unawaited(Scrollable.ensureVisible(contexto, duration: Duration.zero));
      }
    });
  }

  /// 30C-14: por cada cuota, la pregunta; con «Mañana» u «Otro día» se mueve la cobranza de la cuota. «La que
  /// ya estaba», «Sin fecha» y atrás no cambian nada. Si no se pudo mover, lo dice y la cuota sigue como estaba.
  Future<void> _preguntarPorLasCuotas(List<Cuota> cuotas) async {
    final mensajero = ScaffoldMessenger.maybeOf(context);
    for (final cuota in cuotas) {
      if (!mounted) return;
      final reloj = ref.read(relojCobroProvider);
      final vencida = cuota.situacion(reloj().toLocal()) == SituacionDeCuota.vencida;
      final eleccion = await CuandoCobrarPage.abrir(
        context,
        numeroTalonario: widget.detalle.venta.numeroTalonario,
        persona: widget.detalle.cliente ?? '',
        saldoCentavos: cuota.faltanCentavos,
        reloj: reloj,
        eyebrow: TextosCorregirCobro.eyebrowCuando,
        subtitulo: TextosCorregirCobro.subtituloDeLaCuota(widget.detalle.cliente, cuota),
        conHoy: false,
        conFlecha: false,
        yaEstaba: vencida
            ? null
            : (fecha: cuota.fecha, detalle: TextosCorregirCobro.yaEstaba(cuota.fecha)),
      );
      // «La que ya estaba», «Sin fecha» y atrás vuelven como «Sin fecha»: no cambian nada.
      final fecha = eleccion.fecha;
      if (fecha == null || eleccion.opcion == CuandoCobrar.sinFecha) continue;
      final movida = await ref.read(reprogramarCuotaProvider)(cuota, fecha);
      if (!movida && mounted) {
        mensajero
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(TextosCorregirCobro.noSePudoReprogramar(cuota.numero))),
          );
      }
    }
  }

  // --- Salir -------------------------------------------------------------------------------

  void _cerrar(SalidaDeCorregir? salida) {
    if (_cerrando) return;
    _cerrando = true;
    Navigator.of(context).pop(salida);
  }

  /// Hay algo cambiado que se perdería al salir.
  bool get _hayLoEscrito => _hayCambio;

  Future<void> _atras() async {
    if (_enviando || _preguntando || _cerrando) return;
    if (_hayLoEscrito) {
      _preguntando = true;
      bool descartar;
      try {
        descartar = await confirmarDescartarLoEscrito(context);
      } finally {
        _preguntando = false;
      }
      if (!mounted || !descartar || _enviando) return;
    }
    _cerrar(null);
  }

  // --- Dibujo ------------------------------------------------------------------------------

  /// Los avisos de abajo (30C-03, 30C-05, 30C-13): lo que va a pasar con el saldo, con el dinero y con las
  /// cuotas si guarda como está.
  List<Widget> _avisosDeAbajo() {
    final centavos = _centavos;
    if (centavos == null || centavos <= 0 || _errorDelMonto != null) return const [];
    final d = widget.detalle;
    final diferencia = centavos - _cobro.montoCentavos;
    final cambiaElMedio = _medio != _cobro.medio;
    final saldoAntes = d.venta.saldoCentavos;
    final saldoDespues = d.saldoSinElCobroCentavos - centavos;
    final avisoDelMedio = TextosCorregirCobro.avisoDelMedio(de: _cobro.medio, a: _medio);
    return [
      if (diferencia != 0) ...[
        const SizedBox(height: 11),
        AvisoInformativo(
          clave: const Key('corregir_cobro_aviso_monto'),
          texto: cambiaElMedio
              ? TextosCorregirCobro.avisoDelSaldo(
                  saldoAntesCentavos: saldoAntes,
                  saldoDespuesCentavos: saldoDespues,
                )
              : TextosCorregirCobro.avisoDelMonto(
                  saldoAntesCentavos: saldoAntes,
                  saldoDespuesCentavos: saldoDespues,
                  diferenciaCentavos: diferencia,
                  medio: _medio,
                ),
        ),
      ],
      if (avisoDelMedio != null) ...[
        const SizedBox(height: 11),
        AvisoInformativo(clave: const Key('corregir_cobro_aviso_medio'), texto: avisoDelMedio),
      ],
      if (_cuotas.isNotEmpty) ...[
        const SizedBox(height: 11),
        AvisoDeVenta(
          key: const Key('corregir_cobro_aviso_cuotas'),
          error: false,
          texto: TextosCorregirCobro.avisoDeLasCuotas(_cuotas, _ahora()),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detalle;
    final c = d.cobranza;
    final ahora = ref.read(relojCobroProvider)();
    final sinConexion = ref.watch(conexionProvider).value == TipoConexion.sinConexion;
    final errorDelMonto = _errorDelMonto;
    final maximo = FormatoVenta.monto(_maximo);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) unawaited(_atras());
      },
      child: Scaffold(
        key: const Key('corregir_cobro_pagina'),
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    CabeceraVenta(
                      eyebrow: TextosCorregirCobro.eyebrow,
                      titulo: TextosCorregirCobro.titulo,
                      subtitulo: TextosAnularCobro.subtituloDetalle(
                        d.cliente,
                        d.venta.numeroTalonario,
                      ),
                      cerrar: true,
                      alVolver: _enviando ? null : () => unawaited(_atras()),
                    ),
                    if (_falla != null) ...[
                      KeyedSubtree(
                        key: _claveDelAviso,
                        child: const AvisoDeVenta(
                          key: Key('corregir_cobro_error'),
                          texto: TextosCorregirCobro.errorAlGuardar,
                        ),
                      ),
                      const SizedBox(height: 11),
                    ] else if (sinConexion) ...[
                      const AvisoDeVenta(
                        key: Key('corregir_cobro_sin_conexion'),
                        error: false,
                        texto: TextosCorregirCobro.sinConexion,
                      ),
                      const SizedBox(height: 11),
                    ],
                    FilasDelCobro(
                      datos: [
                        DatoDelCobro(
                          clave: 'corregir_cobro_ahora_dice',
                          envolver: true,
                          rotulo: TextosCorregirCobro.ahoraDice,
                          valor: TextosCorregirCobro.ahoraDiceValor(
                            FormatoVenta.monto(c.montoCentavos),
                            c.medio,
                            TextosAnularCobro.fechaEnLaLinea(c.fecha, ahora),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    SegmentadoDeCobro(
                      rotulo: TextosMedioDeCobro.medio,
                      etiqueta: TextosMedioDeCobro.medio,
                      opciones: const [
                        TextosMedioDeCobro.efectivo,
                        TextosMedioDeCobro.tarjeta,
                        TextosMedioDeCobro.transferencia,
                      ],
                      elegida: _medio.index,
                      alElegir: (i) => _elegirMedio(MedioCobranza.values[i]),
                      prefijoDeClave: 'corregir_medio',
                      habilitado: !_enviando,
                    ),
                    const SizedBox(height: 11),
                    CampoDeVenta(
                      key: const Key('corregir_monto'),
                      rotulo: TextosCobro.monto,
                      controlador: _monto,
                      alCambiar: _alEscribir,
                      hint: TextosCobro.montoHint,
                      ayuda: TextosCorregirCobro.ayudaDelMonto(maximo),
                      error: errorDelMonto,
                      teclado: const TextInputType.numberWithOptions(decimal: true),
                      maxLargo: 14,
                      habilitado: !_enviando,
                    ),
                    if (_medio == MedioCobranza.tarjeta) ...[
                      const SizedBox(height: 11),
                      BloqueDeTarjeta(
                        credito: _credito,
                        alElegirTipo: (credito) => setState(() {
                          _credito = credito;
                          _tipoTocado = true;
                          _falla = null;
                        }),
                        marca: _marca,
                        alElegirMarca: (marca) => setState(() {
                          _marca = marca;
                          _falla = null;
                        }),
                        marcaOtra: _marcaOtra,
                        alEscribir: () => setState(() => _falla = null),
                        aprobacion: _aprobacion,
                        habilitado: !_enviando,
                      ),
                    ],
                    if (_medio == MedioCobranza.transferencia) ...[
                      const SizedBox(height: 11),
                      BloqueDeTransferencia(
                        referencia: _referencia,
                        alEscribir: () => setState(() => _falla = null),
                        banco: _banco,
                        alElegirBanco: _enviando ? null : () => unawaited(_elegirBanco()),
                        habilitado: !_enviando,
                      ),
                    ],
                    ..._avisosDeAbajo(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: BotonDeVenta(
                  texto: _falla != null
                      ? TextosCorregirCobro.reintentar
                      : TextosCorregirCobro.guardarCorreccion,
                  textoOcupado: TextosCorregirCobro.guardando,
                  ocupado: _enviando,
                  nota: _enviando
                      ? null
                      : _montoVacio
                      ? TextosCobro.ingresaElMonto
                      : (!_hayCambio && errorDelMonto == null)
                      ? TextosCorregirCobro.cambiaElMontoOElMedio
                      : null,
                  alPresionar: _sePuedeGuardar ? () => unawaited(_guardar()) : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
