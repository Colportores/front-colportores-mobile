import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/presentation/hoja_inferior.dart';
import '../../../catalogo/presentation/formato_precios.dart';
import '../../../cuenta/presentation/widgets/piezas_cuenta.dart' show ColoresCuenta;
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../domain/entities/pedido.dart';
import '../../domain/usecases/confirmar_lo_que_llego_despues_use_case.dart';
import '../../domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import '../providers/pedidos_providers.dart';
import '../textos_pedidos.dart';
import '../widgets/piezas_pedidos.dart';

/// Confirmar lo recibido de un pedido despachado (vista 37C, HU-STK-009, #790): la colportora cuenta lo que
/// llegó en la caja (arranca en lo despachado, no pasa de ahí), ve cuánto se suma a su stock, confirma y ve
/// lo que quedó.
///
/// Estados del canvas: todo lo despachado (37C·03), llegó menos (37C·04: el aviso dice que la deuda no se
/// descuenta sola), la hoja de confirmar (37C·05), recibido (37C·06), sin conexión (37C·07) y error al guardar
/// (37C·08, «Reintentar»). El de cargando es el esqueleto de «Mis pedidos».
///
/// **Volver a confirmar** (#812): si el servidor rechazó la confirmación por algo que la colportora corrige
/// (`RC003`, contó de más; `RC004`, la hora de su teléfono), el detalle abre esta misma pantalla. El conteo
/// arranca de lo que ella había contado (no de lo despachado), con un aviso de qué revisar; confirmar encola
/// una confirmación nueva y la rechazada no se descarta. Las líneas que el servidor ya aceptó quedan fijas
/// (no se cambian después de confirmadas): con `RC004` solo se vuelve a mandar la hora, y con `RC003` se
/// corrigen únicamente las líneas rechazadas.
///
/// **Llegó tarde** (#820, decisión de Cristian, 02/12): en un pedido ya recibido al que le falta llegar algo
/// (la coordinadora dejó la diferencia en espera o la descontó) la misma pantalla cuenta lo que llegó, solo de
/// esas líneas y de 0 a lo que faltaba. Mismas reglas que la primera vez: anda sin conexión, no vuelve atrás y
/// con todo en cero no se confirma. Puede ser parcial: lo que sigue faltando queda como estaba. Solo se ofrece
/// cuando el teléfono sabe confirmarlo (`confirmarLoQueLlegoDespuesUseCaseProvider`).
///
/// Un libro que no estaba en el pedido no se suma acá: lo resuelve el coordinador (decisión de Cristian,
/// 30/11), y la pantalla lo dice. La deuda de lo que no llegó tampoco se descuenta sola (ídem).
///
/// Confirmar guarda en el teléfono y sube solo; si falla, el botón vuelve a habilitarse con el mismo conteo y
/// nada queda trabado en «Guardando…». Un segundo toque mientras guarda no hace nada.
class ConfirmarRecibidoPage extends ConsumerStatefulWidget {
  const ConfirmarRecibidoPage({super.key, required this.colportorId, required this.pedidoId});

  final String colportorId;
  final String pedidoId;

  static Future<void> abrir(
    BuildContext context, {
    required String colportorId,
    required String pedidoId,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ConfirmarRecibidoPage(colportorId: colportorId, pedidoId: pedidoId),
    ),
  );

  @override
  ConsumerState<ConfirmarRecibidoPage> createState() => _ConfirmarRecibidoPageState();
}

class _ConfirmarRecibidoPageState extends ConsumerState<ConfirmarRecibidoPage> {
  /// `id de la línea → unidades contadas`; lo que no se tocó vale lo despachado.
  final _contado = <String, int>{};
  var _guardando = false;
  var _hojaAbierta = false;
  Failure? _falla;

  /// El scroll de la pantalla: al fallar el guardado se lleva hasta el aviso (37C·08).
  final _controlador = ScrollController();
  final _claveDelAviso = GlobalKey();

  /// El pedido que devolvió confirmar: con él se dibuja 37C·06 sin esperar a que la lectura se refresque.
  Pedido? _recibido;

  /// Lo que se sumó al confirmar lo que llegó tarde (#820); `null` = fue la primera recepción.
  int? _sumadasAhora;

  /// Lo contado de una línea: lo que tocó; si no, lo despachado, o, al volver a confirmar (#812), lo que había
  /// contado la vez anterior. Nunca pasa de lo despachado.
  int _de(Pedido p, LineaDelPedido l) {
    // Lo que el servidor ya aceptó de una línea no se cambia: queda como estaba (#812).
    if (l.cantidadFirme) return l.cantidadRecibida ?? l.cantidadVigente;
    final inicial = p.sePuedeVolverAConfirmar
        ? (l.cantidadRecibida ?? l.cantidadVigente)
        : l.cantidadVigente;
    return (_contado[l.id] ?? inicial).clamp(0, l.cantidadVigente);
  }

  Map<String, int> _contadoDe(Pedido p) => {for (final l in p.lineas) l.id: _de(p, l)};

  /// Lo contado de una línea a la que le faltaba llegar algo (#820): lo que tocó o, si no, todo lo que faltaba.
  int _deTarde(LineaDelPedido l) => (_contado[l.id] ?? l.faltaLlegar).clamp(0, l.faltaLlegar);

  Map<String, int> _llegoDe(Pedido p) => {for (final l in p.lineasPorLlegar) l.id: _deTarde(l)};

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  /// Muestra el aviso de que no se pudo guardar: aparece arriba de la lista y la pantalla estaba abajo (con el
  /// botón), así que se lleva la vista hasta él. Sin esto la colportora toca «Confirmar», la hoja se cierra y
  /// no ve ni el error ni cómo reintentar (QA #796).
  void _mostrarLaFalla(Failure falla) {
    setState(() => _falla = falla);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final aviso = _claveDelAviso.currentContext;
      if (!mounted || aviso == null) return;
      // Sin animación: es una falla, no un adorno, y el lector de pantalla ya la anuncia.
      unawaited(Scrollable.ensureVisible(aviso, alignment: 0.1));
    });
  }

  Future<void> _preguntar(Pedido pedido, {bool tarde = false}) async {
    // La guarda es un campo: un segundo toque no abre otra hoja encima aunque llegue antes de redibujar.
    if (_guardando || _hojaAbierta) return;
    _hojaAbierta = true;
    final unidades = (tarde ? _llegoDe(pedido) : _contadoDe(pedido)).values.fold(
      0,
      (a, b) => a + b,
    );
    bool? confirmo;
    try {
      confirmo = await mostrarHojaInferior<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (_) => _HojaDeConfirmar(unidades: unidades),
      );
    } finally {
      _hojaAbierta = false;
    }
    if (confirmo != true || !mounted) return;
    await (tarde ? _guardarLoQueLlego(pedido) : _guardar(pedido));
  }

  /// Lo que llegó tarde (#820): igual que [_guardar], contra el pedido de ahora y sin dejar nada trabado.
  Future<void> _guardarLoQueLlego(Pedido pedido) async {
    if (_guardando) return;
    final confirmar = ref.read(confirmarLoQueLlegoDespuesUseCaseProvider);
    if (confirmar == null) {
      _mostrarLaFalla(const FailureRecepcionNoGuardada());
      return;
    }
    _guardando = true;
    setState(() => _falla = null);
    try {
      final actual = [
        for (final p in ref.read(pedidosProvider(widget.colportorId)).value ?? const <Pedido>[])
          if (p.id == pedido.id) p,
      ];
      final vigente = actual.isEmpty ? pedido : actual.first;
      final llego = _llegoDe(vigente);
      final resultado = await confirmar(
        ConfirmarLlegadaTardiaParams(pedido: vigente, llegoPorLinea: llego),
      );
      if (!mounted) return;
      resultado.fold(_mostrarLaFalla, (p) {
        setState(() {
          _sumadasAhora = llego.values.fold<int>(0, (a, b) => a + b);
          _recibido = p;
        });
      });
    } on Object {
      if (mounted) _mostrarLaFalla(const FailureRecepcionNoGuardada());
    } finally {
      _guardando = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _guardar(Pedido pedido) async {
    if (_guardando) return;
    final confirmar = ref.read(confirmarRecepcionDelPedidoUseCaseProvider);
    if (confirmar == null) {
      _mostrarLaFalla(const FailureRecepcionNoGuardada());
      return;
    }
    _guardando = true;
    setState(() => _falla = null);
    try {
      // El pedido de ahora, no el de cuando se tocó el botón: si bajó un cambio mientras la hoja estaba
      // abierta (una línea reducida, un estado nuevo), se valida contra eso.
      final actual = [
        for (final p in ref.read(pedidosProvider(widget.colportorId)).value ?? const <Pedido>[])
          if (p.id == pedido.id) p,
      ];
      final vigente = actual.isEmpty ? pedido : actual.first;
      final resultado = await confirmar(
        ConfirmarRecepcionParams(pedido: vigente, recibidoPorLinea: _contadoDe(vigente)),
      );
      if (!mounted) return;
      resultado.fold(_mostrarLaFalla, (p) => setState(() => _recibido = p));
    } on Object {
      if (mounted) _mostrarLaFalla(const FailureRecepcionNoGuardada());
    } finally {
      _guardando = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pedidos = ref.watch(pedidosProvider(widget.colportorId));
    final nombres = ref.watch(nombresDeProductosPedidoProvider).value ?? const <String, String>{};
    final sinRed = ref.watch(conexionProvider).value == TipoConexion.sinConexion;
    final ahora = ref.read(relojPedidoProvider)();

    Pedido? pedido;
    for (final p in pedidos.value ?? const <Pedido>[]) {
      if (p.id == widget.pedidoId) pedido = p;
    }
    // Recién confirmado: manda lo que devolvió confirmar; después, lo que lee la base.
    final recibido = _recibido ?? (pedido?.unidadesRecibidas != null ? pedido : null);
    // Un pedido ya recibido al que le falta llegar algo y el teléfono sabe confirmarlo (#820).
    final llegoTarde =
        _recibido == null &&
        pedido != null &&
        pedido.sePuedeConfirmarLoQueLlego &&
        ref.watch(confirmarLoQueLlegoDespuesUseCaseProvider) != null;

    String eyebrow = TextosPedidos.eyebrowMis;
    String titulo = TextosPedidos.tituloMis;
    String? subtitulo;
    final Widget cuerpo;
    Widget? pie;
    if (llegoTarde) {
      final p = pedido;
      eyebrow = TextosPedidos.eyebrowDetalle(p, ahora);
      titulo = TextosPedidos.tituloLlego;
      subtitulo = TextosPedidos.subtituloLlego;
      final llego = _llegoDe(p);
      final sumadas = llego.values.fold(0, (a, b) => a + b);
      final total = p.faltaLlegar;
      final faltantes = [
        for (final l in p.lineasPorLlegar)
          if (llego[l.id]! < l.faltaLlegar)
            (
              cuantas: l.faltaLlegar - llego[l.id]!,
              producto: nombres[l.productoId] ?? TextosPedidos.productoSinNombre,
            ),
      ];
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (sinRed)
              const AvisoDePedido(
                clase: ClaseDeAviso.sinConexion,
                texto: TextosPedidos.sinConexionRecibir,
              ),
            // El servidor no aceptó lo que se confirmó antes (#823): se dice qué pasó y se cuenta de nuevo.
            if (p.rechazoDeLaLlegada != null)
              AvisoDePedido(
                key: const Key('recibido_llegada_rechazada'),
                clase: ClaseDeAviso.error,
                texto: TextosPedidos.noSePudoConfirmarLoQueLlego(p.rechazoDeLaLlegada),
              ),
            if (_falla != null)
              KeyedSubtree(
                key: _claveDelAviso,
                child: AvisoDePedido(clase: ClaseDeAviso.error, texto: _falla!.mensaje),
              ),
            for (final l in p.lineasPorLlegar)
              FilaDeRecibido(
                lineaId: l.id,
                nombre: nombres[l.productoId] ?? TextosPedidos.productoSinNombre,
                despachado: l.faltaLlegar,
                recibido: llego[l.id]!,
                detalle: TextosPedidos.faltabaLlegar(l.faltaLlegar, llego[l.id]!),
                habilitada: !_guardando,
                alCambiar: (n) => setState(() => _contado[l.id] = n),
              ),
            CuadroDeDatos(
              hijos: [
                FilaDeDato(
                  key: const Key('recibido_total'),
                  rotulo: TextosPedidos.seSumanAlStock,
                  valor: TextosPedidos.deTotal(sumadas, total),
                  enfasis: true,
                ),
              ],
            ),
            if (faltantes.isNotEmpty)
              AvisoDePedido(
                key: const Key('recibido_sigue_faltando'),
                clase: ClaseDeAviso.limite,
                texto: TextosPedidos.sigueFaltando(faltantes, sumadas),
              ),
          ],
        ),
      );
      pie = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (sumadas == 0)
            const Text(
              TextosPedidos.nadaLlego,
              key: Key('recibido_nada_llego'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, color: ColoresCuenta.gris),
            ),
          BotonDePedido(
            texto: _guardando
                ? TextosPedidos.guardando
                : _falla != null
                ? TextosPedidos.reintentar
                : TextosPedidos.confirmarLoQueLlego,
            ocupado: _guardando,
            alTocar: sumadas == 0 ? null : () => unawaited(_preguntar(p, tarde: true)),
          ),
        ],
      );
    } else if (recibido != null && recibido.estado == EstadoDelPedido.recibido) {
      eyebrow = TextosPedidos.eyebrowDetalle(recibido, ahora);
      titulo = FormatoPrecios.monto(recibido.montoVigenteCentavos);
      subtitulo = TextosPedidos.subtituloDetalle(recibido, ahora);
      cuerpo = ResumenDeLoRecibido(pedido: recibido, nombres: nombres, sumadasAhora: _sumadasAhora);
      final verStock = ref.read(verMiStockDesdeLosPedidosProvider);
      if (verStock != null) {
        pie = BotonDePedido(texto: TextosPedidos.verMiStock, alTocar: () => verStock(context));
      }
    } else if (pedidos.isLoading && !pedidos.hasValue) {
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
      cuerpo = const _Nota(
        clave: Key('recibido_no_encontrado'),
        texto: TextosPedidos.pedidoNoEncontrado,
      );
    } else if (!pedido.sePuedeConfirmar) {
      cuerpo = const _Nota(clave: Key('recibido_ya_no'), texto: TextosPedidos.yaNoSePuedeConfirmar);
    } else {
      eyebrow = TextosPedidos.eyebrowDetalle(pedido, ahora);
      titulo = TextosPedidos.tituloRecibir;
      subtitulo = TextosPedidos.subtituloRecibir;
      final contado = _contadoDe(pedido);
      final sumadas = contado.values.fold(0, (a, b) => a + b);
      final total = pedido.lineas.fold(0, (a, l) => a + l.cantidadVigente);
      final faltantes = [
        for (final l in pedido.lineas)
          if (contado[l.id]! < l.cantidadVigente)
            (
              cuantas: l.cantidadVigente - contado[l.id]!,
              producto: nombres[l.productoId] ?? TextosPedidos.productoSinNombre,
            ),
      ];
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (sinRed)
              const AvisoDePedido(
                clase: ClaseDeAviso.sinConexion,
                texto: TextosPedidos.sinConexionRecibir,
              ),
            if (pedido.sePuedeVolverAConfirmar)
              AvisoDePedido(
                clase: ClaseDeAviso.info,
                texto: TextosPedidos.avisoVolverAConfirmar(pedido.rechazoAlConfirmar),
              ),
            if (_falla != null)
              KeyedSubtree(
                key: _claveDelAviso,
                child: AvisoDePedido(clase: ClaseDeAviso.error, texto: _falla!.mensaje),
              ),
            for (final l in pedido.lineas)
              FilaDeRecibido(
                lineaId: l.id,
                nombre: nombres[l.productoId] ?? TextosPedidos.productoSinNombre,
                despachado: l.cantidadVigente,
                recibido: contado[l.id]!,
                habilitada: !_guardando && !l.cantidadFirme,
                alCambiar: (n) => setState(() => _contado[l.id] = n),
              ),
            CuadroDeDatos(
              hijos: [
                FilaDeDato(
                  key: const Key('recibido_total'),
                  rotulo: TextosPedidos.seSumanAlStock,
                  valor: TextosPedidos.deTotal(sumadas, total),
                  enfasis: true,
                ),
              ],
            ),
            if (faltantes.isNotEmpty)
              AvisoDePedido(
                clase: ClaseDeAviso.limite,
                texto: TextosPedidos.faltante(faltantes, sumadas),
              ),
            const Text(
              TextosPedidos.avisoNoPedido,
              key: Key('recibido_aviso_no_pedido'),
              style: TextStyle(fontSize: 13, height: 1.45, color: ColoresCuenta.gris),
            ),
          ],
        ),
      );
      pie = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (sumadas == 0)
            const Text(
              TextosPedidos.nadaLlego,
              key: Key('recibido_nada_llego'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, color: ColoresCuenta.gris),
            ),
          BotonDePedido(
            texto: _guardando
                ? TextosPedidos.guardando
                : _falla != null
                ? TextosPedidos.reintentar
                : TextosPedidos.confirmarLoRecibido,
            ocupado: _guardando,
            alTocar: sumadas == 0 ? null : () => unawaited(_preguntar(pedido!)),
          ),
        ],
      );
    }

    return PaginaDePedidos(
      clave: const Key('pedido_recibir'),
      encabezado: CabeceraDePedidos(
        eyebrow: eyebrow,
        titulo: titulo,
        subtitulo: subtitulo,
        glifo: recibido != null && !llegoTarde ? '‹' : '✕',
        alVolver: () => Navigator.of(context).maybePop(),
      ),
      cuerpo: cuerpo,
      pie: pie,
      controlador: _controlador,
    );
  }
}

class _Nota extends StatelessWidget {
  const _Nota({required this.clave, required this.texto});

  final Key clave;
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: Text(
      texto,
      key: clave,
      style: const TextStyle(fontSize: 14, height: 1.45, color: ColoresCuenta.gris),
    ),
  );
}

/// La hoja de «¿Confirmar lo recibido?» (37C·05): lo que se suma y que después no se cambia.
class _HojaDeConfirmar extends StatefulWidget {
  const _HojaDeConfirmar({required this.unidades});

  final int unidades;

  @override
  State<_HojaDeConfirmar> createState() => _HojaDeConfirmarState();
}

class _HojaDeConfirmarState extends State<_HojaDeConfirmar> {
  /// Ya se respondió: un segundo toque mientras la hoja se cierra no vuelve a cerrar (se llevaría la pantalla
  /// de abajo).
  var _respondida = false;

  void _responder(bool confirmo) {
    if (_respondida) return;
    _respondida = true;
    Navigator.of(context).pop(confirmo);
  }

  @override
  Widget build(BuildContext context) {
    final unidades = widget.unidades;
    return SingleChildScrollView(
      key: const Key('recibido_hoja'),
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Semantics(
            header: true,
            child: const Text(
              TextosPedidos.confirmarTitulo,
              style: TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            TextosPedidos.confirmarTexto(unidades),
            key: const Key('recibido_hoja_texto'),
            style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF2A3A52)),
          ),
          FilledButton(
            key: const Key('recibido_hoja_confirmar'),
            onPressed: () => _responder(true),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: ColoresCuenta.navy,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text(TextosPedidos.confirmar),
          ),
          OutlinedButton(
            key: const Key('recibido_hoja_volver'),
            onPressed: () => _responder(false),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: const Color(0xFF2A3A52),
              side: const BorderSide(color: Color(0xFFCFD6E1), width: 1.5),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text(TextosPedidos.volver),
          ),
        ],
      ),
    );
  }
}
