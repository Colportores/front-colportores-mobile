import 'dart:async';

import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../domain/entities/politica_password.dart';
import '../../domain/usecases/confirmar_recuperacion_password_use_case.dart';
import '../providers/contrasena_temporal_providers.dart';
import '../providers/password_para_db_local.dart';
import '../providers/sesion_notifier.dart';

/// Textos de la vista 43 «Cambiá tu contraseña» (docs-organizacion#260/#261, aprobada por
/// Cristian), literales de sus artboards.
abstract final class TextosContrasenaTemporal {
  static const rotulo = 'PRIMER ACCESO';
  static const titulo = 'Cambiá tu contraseña';
  static const explicacion =
      'Entraste con una contraseña temporal. Elegí una tuya para seguir: la temporal deja de '
      'servir.';
  static const cerrarSesion = 'Cerrar sesión';

  /// Requisitos (los del registro y la vista 15, más el de la temporal).
  static const reqLargo = 'Al menos 8 caracteres';
  static const reqMayuscula = 'Una mayúscula';
  static const reqNumero = 'Un número';
  static const reqDistinta = 'Distinta de la temporal';

  /// A·02.
  static const listaParaGuardar =
      'Desde ahora entrás con esta contraseña, en este teléfono y en cualquier otro.';

  /// A·04.
  static const noCoinciden = 'Las contraseñas no coinciden. Escribila igual en los dos campos.';

  /// A·05.
  static const igualATemporal = 'Esa es la contraseña temporal. Elegí una distinta para seguir.';

  /// A·06.
  static const guardandoDetalle =
      'Estamos protegiendo tus datos con la contraseña nueva. Puede tardar unos segundos: no cierres '
      'la app.';
  static const guardar = 'Guardar contraseña';
  static const guardando = 'Guardando…';

  /// A·07.
  static const sinConexionTitulo = 'Necesitás conexión para cambiar la contraseña';
  static const sinConexionDetalle =
      'Conectate a internet (datos o wifi) y tocá «Guardar contraseña». No perdés lo que '
      'escribiste.';

  /// A·08.
  static const error =
      'No pudimos guardar la contraseña. Probá de nuevo en unos minutos; si sigue, avisale a tu '
      'coordinador.';

  /// La sesión ya no sirve (venció o la cerraron desde otro lado): sin artboard, «para confirmar».
  static const sesionVencida =
      'Tu sesión se cerró. Tocá «Cerrar sesión» y volvé a entrar con la contraseña temporal.';

  /// A·09: la franja verde sobre la pantalla que sigue.
  static const exito =
      'Listo, ya tenés tu contraseña. Desde ahora entrás con ella; la temporal ya no sirve.';
  static const datosConservados = 'Tus datos guardados en este teléfono se conservan.';

  /// A·10.
  static const atras =
      'Para seguir, elegí tu contraseña nueva. Si ahora no podés, tocá «Cerrar sesión».';

  /// A·11.
  static const hojaTitulo = '¿Cerrar sesión?';
  static const hojaDetalle =
      'Vas a volver al login. Cuando entres de nuevo te vamos a pedir lo mismo: cambiar la '
      'contraseña temporal.';
  static const hojaSeguir = 'Seguir y cambiarla';

  /// Antes de la pantalla: el servidor todavía no dijo si hace falta cambiarla y el teléfono no lo
  /// sabe (decisión del orquestador, 09/12, en #870: ante la duda no se entra).
  static const verificando = 'Verificando tu cuenta…';
  static const sinRespuesta =
      'No pudimos revisar tu cuenta. Revisá tu conexión y tocá «Reintentar».';
  static const reintentar = 'Reintentar';
}

/// El texto con que el servidor rechaza una contraseña repetida (`same_password`), traducido por
/// `RecuperacionPasswordRepositoryImpl`.
const _textoRepetidaDelServidor = 'Tiene que ser distinta de la anterior.';

/// Vista 43: pantalla obligatoria tras el login cuando la cuenta tiene una contraseña temporal
/// (#861, `usuario.debe_cambiar_contrasena`). Va antes que cualquier otra pantalla, no tiene atrás
/// (el del sistema muestra el aviso de A·10) y vuelve al reabrir la app mientras el servidor (o la
/// copia del teléfono, sin conexión) diga que falta. La única salida es «Cerrar sesión» (A·11).
///
/// Al guardar, `CambiarContrasenaTemporalUseCase` fija la contraseña y re-envuelve la DEK con
/// Argon2id: la base cifrada del teléfono sigue abriéndose. Sin pantalla de éxito: entra directo a
/// lo que sigue, con la franja verde de A·09.
class CambiarContrasenaTemporalPage extends ConsumerStatefulWidget {
  const CambiarContrasenaTemporalPage({
    super.key,
    required this.usuarioId,
    this.paso = PasoContrasenaTemporal.cambiar,
  });

  final String usuarioId;

  /// [PasoContrasenaTemporal.verificando] o [PasoContrasenaTemporal.sinRespuesta] muestran
  /// «Verificando tu cuenta…» en lugar del formulario.
  final PasoContrasenaTemporal paso;

  /// Cada cuánto se vuelve a preguntar solo mientras el servidor no contesta.
  static const reintentoAutomatico = Duration(seconds: 10);

  @override
  ConsumerState<CambiarContrasenaTemporalPage> createState() =>
      _CambiarContrasenaTemporalPageState();
}

class _CambiarContrasenaTemporalPageState extends ConsumerState<CambiarContrasenaTemporalPage> {
  final _nueva = TextEditingController();
  final _repetida = TextEditingController();
  final _focoNueva = FocusNode();
  final _focoRepetida = FocusNode();
  final _scroll = ScrollController();

  /// La contraseña con que entró (la temporal), si sigue en memoria: «Distinta de la temporal» se
  /// comprueba contra ella. Nunca va a disco ni a un log.
  String? _temporal;

  /// Lo que el servidor rechazó por repetido (A·05): mientras el campo diga eso, el requisito sale
  /// con ✕.
  String? _rechazadaPorRepetida;

  bool _guardando = false;
  bool _saliendo = false;
  bool _repetidaTocada = false;
  bool _sinConexionAlGuardar = false;
  bool _sesionVencida = false;
  String? _errorGeneral;
  Map<String, String> _erroresCampo = const {};

  @override
  void initState() {
    super.initState();
    _temporal = ref.read(passwordParaDbLocalProvider).actual;
    _focoRepetida.addListener(() {
      if (!_focoRepetida.hasFocus && _repetida.text.isNotEmpty && !_repetidaTocada && mounted) {
        setState(() => _repetidaTocada = true);
      }
    });
  }

  @override
  void dispose() {
    _nueva.dispose();
    _repetida.dispose();
    _focoNueva.dispose();
    _focoRepetida.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _cumpleLargo => PoliticaPassword.cumpleLargo(_nueva.text);
  bool get _cumpleMayuscula => PoliticaPassword.tieneMayuscula(_nueva.text);
  bool get _cumpleNumero => PoliticaPassword.tieneNumero(_nueva.text);
  bool get _esLaTemporal =>
      _nueva.text.isNotEmpty && (_nueva.text == _temporal || _nueva.text == _rechazadaPorRepetida);
  bool get _cumple => PoliticaPassword.validar(_nueva.text) == null && !_esLaTemporal;
  bool get _demasiadoLarga => PoliticaPassword.excedeLargoMaximo(_nueva.text);
  bool get _coinciden => _repetida.text.isNotEmpty && _repetida.text == _nueva.text;
  bool get _puedeGuardar => !_guardando && _cumple && _coinciden;

  void _alCambiar() => setState(() {
    _erroresCampo = const {};
    _errorGeneral = null;
    _sesionVencida = false;
  });

  void _enviarDesdeTeclado() {
    if (_guardando) return;
    if (_puedeGuardar) {
      unawaited(_guardar());
      return;
    }
    setState(() {
      _repetidaTocada = true;
      if (_nueva.text.isEmpty) {
        _erroresCampo = const {'password': 'Escribí la contraseña nueva.'};
      } else if (_demasiadoLarga || _esLaTemporal) {
        // El campo o el requisito ya lo dicen.
      } else if (!_cumple) {
        _erroresCampo = const {'password': 'Todavía no cumple los requisitos de abajo.'};
      } else if (_repetida.text.isEmpty) {
        _erroresCampo = const {
          'repetida': 'Repetí la contraseña para confirmar que está bien escrita.',
        };
      }
    });
  }

  Future<void> _guardar() async {
    // `_guardando` corta el segundo toque aunque llegue antes del próximo cuadro.
    if (!_puedeGuardar) return;
    final nueva = _nueva.text;
    setState(() {
      _guardando = true;
      _erroresCampo = const {};
      _errorGeneral = null;
      _sinConexionAlGuardar = false;
      _sesionVencida = false;
    });
    FocusScope.of(context).unfocus();

    final Failure? falla;
    var conBaseLocal = false;
    try {
      final resultado = await ref.read(cambiarContrasenaTemporalUseCaseProvider)(
        ConfirmarRecuperacionPasswordParams(nueva: nueva, repetida: _repetida.text),
      );
      falla = resultado.fold((f) => f, (_) => null);
      if (resultado case Right(value: final bool reenvuelta)) conBaseLocal = reenvuelta;
    } on Object {
      // Un fallo que nadie tradujo: el botón vuelve a habilitarse y el aviso dice qué hacer.
      if (mounted) {
        setState(() {
          _guardando = false;
          _errorGeneral = TextosContrasenaTemporal.error;
        });
      }
      return;
    }
    if (!mounted) return;

    if (falla == null) {
      _entrar(nueva, conBaseLocal: conBaseLocal);
      return;
    }
    setState(() {
      _guardando = false;
      switch (falla) {
        case FailureValidacion(:final campos) when campos['password'] == _textoRepetidaDelServidor:
          _rechazadaPorRepetida = nueva;
        case FailureValidacion(:final campos):
          _erroresCampo = campos;
        case FailureSinConexion():
          _sinConexionAlGuardar = true;
        case FailureEnlaceRecuperacionVencido():
          _sesionVencida = true;
        case FailureServidor(status: 429, :final mensaje):
          _errorGeneral = mensaje;
        default:
          _errorGeneral = TextosContrasenaTemporal.error;
      }
    });
    // El campo vuelve a habilitarse en el próximo cuadro: recién ahí puede tomar el foco.
    if (_rechazadaPorRepetida == nueva) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focoNueva.requestFocus();
      });
    }
  }

  /// A·09: entra directo a lo que sigue, con la franja verde. La preparación de la base que todavía
  /// no terminó (o un reintento) envuelve con la contraseña nueva.
  void _entrar(String nueva, {required bool conBaseLocal}) {
    // La raíz la saca en este mismo cuadro; el formulario no queda en «Guardando…» si no.
    setState(() => _guardando = false);
    final enMemoria = ref.read(passwordParaDbLocalProvider);
    if (enMemoria.actual != null) enMemoria.recordar(nueva);
    ref.read(franjaContrasenaCambiadaProvider.notifier).mostrar(conBaseLocal: conBaseLocal);
    ref.read(contrasenaTemporalProvider(widget.usuarioId).notifier).cambiada();
  }

  /// A·10: el atrás del sistema no sale; dice qué hacer.
  void _alIntentarSalir() {
    final mensajero = ScaffoldMessenger.of(context);
    mensajero.hideCurrentSnackBar();
    mensajero.showSnackBar(
      const SnackBar(
        key: Key('contrasena_temporal_atras'),
        content: Text(TextosContrasenaTemporal.atras),
        duration: Duration(seconds: 4),
      ),
    );
  }

  /// A·11: confirma antes de cerrar la sesión. El principal es quedarse.
  Future<void> _pedirCerrarSesion() async {
    if (_guardando || _saliendo) return;
    final cerrar = await mostrarHojaInferior<bool>(
      context: context,
      isScrollControlled: true,
      builder: (hoja) => const _HojaCerrarSesion(),
    );
    if (cerrar != true || !mounted) return;
    setState(() => _saliendo = true);
    try {
      await ref.read(sesionProvider.notifier).cerrarSesion(conservarCorreo: true);
    } finally {
      if (mounted) setState(() => _saliendo = false);
    }
  }

  /// Vuelve a preguntarle al servidor si hace falta cambiarla.
  void _reintentar() => ref.invalidate(contrasenaTemporalProvider(widget.usuarioId));

  @override
  Widget build(BuildContext context) {
    if (widget.paso != PasoContrasenaTemporal.cambiar) {
      return _VerificandoCuenta(
        sinRespuesta: widget.paso == PasoContrasenaTemporal.sinRespuesta,
        saliendo: _saliendo,
        alReintentar: _reintentar,
        alCerrarSesion: _pedirCerrarSesion,
      );
    }
    final theme = Theme.of(context);
    // A·07: con la pantalla abierta sin conexión el aviso se ve desde el principio, y se va solo
    // cuando vuelve (también el que dejó un intento de guardar).
    ref.listen(conexionProvider, (anterior, actual) {
      if (_sinConexionAlGuardar &&
          actual.value != null &&
          actual.value != TipoConexion.sinConexion) {
        setState(() => _sinConexionAlGuardar = false);
      }
    });
    final sinConexion =
        ref.watch(conexionProvider).value == TipoConexion.sinConexion || _sinConexionAlGuardar;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio && !_guardando) _alIntentarSalir();
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(30, 8, 30, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _arriba(theme),
                    _abajo(theme, sinConexion: sinConexion),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _arriba(ThemeData theme) {
    final colores = theme.extension<ColoresColportaje>()!;
    final nuevaVacia = _nueva.text.isEmpty;
    final debil = !nuevaVacia && !_cumple;
    final noCoinciden = _repetidaTocada && _repetida.text.isNotEmpty && !_coinciden;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('contrasena_temporal_cerrar_sesion'),
              onPressed: _guardando || _saliendo ? null : _pedirCerrarSesion,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text(TextosContrasenaTemporal.cerrarSesion),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            TextosContrasenaTemporal.rotulo,
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 8),
          Semantics(
            header: true,
            child: Text(
              TextosContrasenaTemporal.titulo,
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
            ),
          ),
          const SizedBox(height: 12),
          Text(TextosContrasenaTemporal.explicacion, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 22),
          Opacity(
            opacity: _guardando ? .95 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CampoPassword(
                  etiqueta: _cumple
                      ? 'CONTRASEÑA NUEVA · ✓ CUMPLE LOS REQUISITOS'
                      : 'CONTRASEÑA NUEVA',
                  colorEtiqueta: _cumple
                      ? colores.exito
                      : debil
                      ? theme.colorScheme.error
                      : colores.gris,
                  nombreAccesible: 'Contraseña nueva',
                  campoKey: const Key('contrasena_temporal_nueva'),
                  controller: _nueva,
                  foco: _focoNueva,
                  errorText: _demasiadoLarga
                      ? PoliticaPassword.demasiadoLarga
                      : _erroresCampo['password'],
                  habilitado: !_guardando,
                  accionTeclado: TextInputAction.next,
                  alCambiar: _alCambiar,
                ),
                if (!_guardando) ...[
                  const SizedBox(height: 12),
                  _Requisitos(
                    vacia: nuevaVacia,
                    largo: _cumpleLargo,
                    faltan: PoliticaPassword.largoMinimo - PoliticaPassword.largo(_nueva.text),
                    mayuscula: _cumpleMayuscula,
                    numero: _cumpleNumero,
                    distinta: !_esLaTemporal,
                  ),
                ],
                const SizedBox(height: 22),
                _CampoPassword(
                  etiqueta: _coinciden ? 'REPETIR CONTRASEÑA · ✓ COINCIDEN' : 'REPETIR CONTRASEÑA',
                  colorEtiqueta: _coinciden ? colores.exito : colores.gris,
                  nombreAccesible: 'Repetir contraseña',
                  campoKey: const Key('contrasena_temporal_repetida'),
                  controller: _repetida,
                  foco: _focoRepetida,
                  errorText:
                      _erroresCampo['repetida'] ??
                      (noCoinciden ? TextosContrasenaTemporal.noCoinciden : null),
                  habilitado: !_guardando,
                  accionTeclado: TextInputAction.done,
                  alEnviar: (_) => _enviarDesdeTeclado(),
                  alCambiar: _alCambiar,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _abajo(ThemeData theme, {required bool sinConexion}) {
    final colores = theme.extension<ColoresColportaje>()!;
    final alerta = _alerta(theme, colores);
    final aviso = _guardando
        ? _Aviso(
            avisoKey: const Key('contrasena_temporal_guardando_detalle'),
            mensaje: TextosContrasenaTemporal.guardandoDetalle,
            borde: colores.borde,
            icono: Icon(Icons.lock_outline, color: colores.tarjeta, size: 13),
            fondoIcono: colores.tinta,
          )
        : sinConexion
        ? _Aviso(
            avisoKey: const Key('contrasena_temporal_sin_conexion'),
            titulo: TextosContrasenaTemporal.sinConexionTitulo,
            mensaje: TextosContrasenaTemporal.sinConexionDetalle,
            borde: colores.gris,
            icono: Icon(Icons.close, color: colores.tarjeta, size: 14),
            fondoIcono: colores.tinta,
          )
        : alerta ??
              (_puedeGuardar
                  ? _Aviso(
                      avisoKey: const Key('contrasena_temporal_lista'),
                      mensaje: TextosContrasenaTemporal.listaParaGuardar,
                      borde: colores.borde,
                      icono: Icon(Icons.login, color: colores.tarjeta, size: 13),
                      fondoIcono: colores.tinta,
                      anunciar: false,
                    )
                  : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        ?aviso,
        const SizedBox(height: 12),
        _botonGuardar(theme, colores),
      ],
    );
  }

  /// A·05, A·08 o la sesión vencida.
  Widget? _alerta(ThemeData theme, ColoresColportaje colores) {
    // A·05: la reconozca la app (la del login) o la rechace el servidor (same_password).
    final mensaje = _esLaTemporal
        ? TextosContrasenaTemporal.igualATemporal
        : _sesionVencida
        ? TextosContrasenaTemporal.sesionVencida
        : _errorGeneral;
    if (mensaje == null) return null;
    return _Aviso(
      avisoKey: const Key('contrasena_temporal_error'),
      mensaje: mensaje,
      borde: theme.colorScheme.error,
      icono: Text(
        '!',
        style: TextStyle(
          color: theme.colorScheme.onError,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      fondoIcono: theme.colorScheme.error,
    );
  }

  ButtonStyle? _estiloTextoGrande(BuildContext context) {
    if (!_textoGrande(context)) return null;
    return FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  Widget _botonGuardar(ThemeData theme, ColoresColportaje colores) {
    final scheme = theme.colorScheme;
    return FilledButton(
      key: const Key('contrasena_temporal_guardar'),
      onPressed: _puedeGuardar ? _guardar : null,
      style: FilledButton.styleFrom(
        disabledBackgroundColor: _guardando ? scheme.primary : colores.borde,
        disabledForegroundColor: _guardando ? scheme.onPrimary : colores.gris,
      ).merge(_estiloTextoGrande(context)),
      child: _guardando
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    key: const Key('contrasena_temporal_guardando'),
                    strokeWidth: 2,
                    color: scheme.onPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    TextosContrasenaTemporal.guardando,
                    style: TextStyle(color: scheme.onPrimary),
                  ),
                ),
              ],
            )
          : const Text(TextosContrasenaTemporal.guardar),
    );
  }
}

/// «Verificando tu cuenta…» (y «No pudimos revisar tu cuenta…» si el servidor no contesta), con
/// «Reintentar» y «Cerrar sesión». Sin respuesta, vuelve a preguntar sola cada
/// [CambiarContrasenaTemporalPage.reintentoAutomatico].
class _VerificandoCuenta extends StatefulWidget {
  const _VerificandoCuenta({
    required this.sinRespuesta,
    required this.saliendo,
    required this.alReintentar,
    required this.alCerrarSesion,
  });

  final bool sinRespuesta;
  final bool saliendo;
  final VoidCallback alReintentar;
  final Future<void> Function() alCerrarSesion;

  @override
  State<_VerificandoCuenta> createState() => _VerificandoCuentaState();
}

class _VerificandoCuentaState extends State<_VerificandoCuenta> {
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _programar();
  }

  @override
  void didUpdateWidget(_VerificandoCuenta anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.sinRespuesta != widget.sinRespuesta) _programar();
  }

  void _programar() {
    _reloj?.cancel();
    _reloj = widget.sinRespuesta
        ? Timer(CambiarContrasenaTemporalPage.reintentoAutomatico, widget.alReintentar)
        : null;
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(30, 8, 30, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('contrasena_temporal_cerrar_sesion'),
                    onPressed: widget.saliendo ? null : widget.alCerrarSesion,
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: const Text(TextosContrasenaTemporal.cerrarSesion),
                  ),
                ),
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    TextosContrasenaTemporal.verificando,
                    key: const Key('contrasena_temporal_verificando'),
                    style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                  ),
                ),
                if (widget.sinRespuesta) ...[
                  const SizedBox(height: 16),
                  _Aviso(
                    avisoKey: const Key('contrasena_temporal_sin_respuesta'),
                    mensaje: TextosContrasenaTemporal.sinRespuesta,
                    borde: theme.colorScheme.error,
                    icono: Text(
                      '!',
                      style: TextStyle(
                        color: theme.colorScheme.onError,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    fondoIcono: theme.colorScheme.error,
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('contrasena_temporal_reintentar'),
                  onPressed: widget.alReintentar,
                  child: const Text(TextosContrasenaTemporal.reintentar),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A·11: «¿Cerrar sesión?». Devuelve `true` si eligió cerrar.
class _HojaCerrarSesion extends StatelessWidget {
  const _HojaCerrarSesion();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(TextosContrasenaTemporal.hojaTitulo, style: theme.textTheme.titleLarge),
            ),
            Text(TextosContrasenaTemporal.hojaDetalle, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 4),
            FilledButton(
              key: const Key('contrasena_temporal_hoja_seguir'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(TextosContrasenaTemporal.hojaSeguir),
            ),
            OutlinedButton(
              key: const Key('contrasena_temporal_hoja_cerrar'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(TextosContrasenaTemporal.cerrarSesion),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso con borde (lista para guardar, guardando, sin conexión, error), anunciado al aparecer.
class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.avisoKey,
    required this.mensaje,
    required this.borde,
    required this.icono,
    required this.fondoIcono,
    this.titulo,
    this.anunciar = true,
  });

  final Key avisoKey;
  final String? titulo;
  final String mensaje;
  final Color borde;
  final Widget icono;
  final Color fondoIcono;
  final bool anunciar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: anunciar,
      child: Container(
        key: avisoKey,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.colores.tarjeta,
          border: Border.all(color: borde, width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            ExcludeSemantics(
              child: CircleAvatar(radius: 11, backgroundColor: fondoIcono, child: icono),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  if (titulo case final t?)
                    Text(
                      t,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  Text(mensaje, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La política de contraseña como lista que se tilda al escribir (como la vista 15), más
/// «Distinta de la temporal».
class _Requisitos extends StatelessWidget {
  const _Requisitos({
    required this.vacia,
    required this.largo,
    required this.faltan,
    required this.mayuscula,
    required this.numero,
    required this.distinta,
  });

  final bool vacia;
  final bool largo;
  final int faltan;
  final bool mayuscula;
  final bool numero;
  final bool distinta;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        _Requisito(
          requisitoKey: const Key('contrasena_temporal_req_largo'),
          texto: TextosContrasenaTemporal.reqLargo,
          extra: largo ? null : '· faltan $faltan',
          cumple: largo,
          neutro: vacia,
        ),
        _Requisito(
          requisitoKey: const Key('contrasena_temporal_req_mayuscula'),
          texto: TextosContrasenaTemporal.reqMayuscula,
          cumple: mayuscula,
          neutro: vacia,
        ),
        _Requisito(
          requisitoKey: const Key('contrasena_temporal_req_numero'),
          texto: TextosContrasenaTemporal.reqNumero,
          cumple: numero,
          neutro: vacia,
        ),
        _Requisito(
          requisitoKey: const Key('contrasena_temporal_req_distinta'),
          texto: TextosContrasenaTemporal.reqDistinta,
          cumple: distinta,
          neutro: vacia,
        ),
      ],
    );
  }
}

class _Requisito extends StatelessWidget {
  const _Requisito({
    required this.requisitoKey,
    required this.texto,
    required this.cumple,
    required this.neutro,
    this.extra,
  });

  final Key requisitoKey;
  final String texto;
  final String? extra;
  final bool cumple;
  final bool neutro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;
    final (marca, color) = cumple && !neutro
        ? ('✓', colores.exito)
        : neutro
        ? ('○', colores.gris)
        : ('✕', theme.colorScheme.error);
    return Semantics(
      key: requisitoKey,
      label:
          '$texto${extra == null ? '' : ', ${extra!.replaceAll('· ', '')}'}: '
          '${cumple && !neutro ? 'cumple' : 'no cumple'}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            marca,
            style: theme.textTheme.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: texto,
                children: [
                  if (extra != null)
                    TextSpan(
                      text: ' $extra',
                      style: TextStyle(color: colores.gris),
                    ),
                ],
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Texto a partir de ~143 %: los botones píldora y el «Mostrar contraseña» como texto no entran.
bool _textoGrande(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) > 20;

/// Campo de contraseña con «Mostrar contraseña» / «Ocultar contraseña» (como la vista 15).
class _CampoPassword extends StatefulWidget {
  const _CampoPassword({
    required this.etiqueta,
    required this.nombreAccesible,
    required this.colorEtiqueta,
    required this.campoKey,
    required this.controller,
    required this.foco,
    required this.accionTeclado,
    required this.alCambiar,
    this.habilitado = true,
    this.errorText,
    this.alEnviar,
  });

  final String etiqueta;

  /// El nombre del campo para el lector de pantalla («Contraseña nueva», «Repetir contraseña»).
  final String nombreAccesible;
  final Color colorEtiqueta;
  final Key campoKey;
  final TextEditingController controller;
  final FocusNode foco;
  final TextInputAction accionTeclado;
  final VoidCallback alCambiar;
  final bool habilitado;
  final String? errorText;
  final ValueChanged<String>? alEnviar;

  @override
  State<_CampoPassword> createState() => _CampoPasswordState();
}

class _CampoPasswordState extends State<_CampoPassword> {
  bool _mostrar = false;

  void _alternar() => setState(() => _mostrar = !_mostrar);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final etiquetaMostrar = _mostrar ? 'Ocultar contraseña' : 'Mostrar contraseña';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.etiqueta,
          style: theme.textTheme.labelMedium?.copyWith(color: widget.colorEtiqueta),
        ),
        const SizedBox(height: 6),
        // El rótulo de arriba es un texto aparte: el campo lleva su propio nombre para el lector.
        Semantics(
          label: widget.nombreAccesible,
          textField: true,
          child: TextField(
            key: widget.campoKey,
            controller: widget.controller,
            focusNode: widget.foco,
            enabled: widget.habilitado,
            obscureText: !_mostrar,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: widget.accionTeclado,
            onChanged: (_) => widget.alCambiar(),
            onSubmitted: widget.alEnviar,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              errorText: widget.errorText,
              errorMaxLines: 6,
              constraints: const BoxConstraints(minHeight: 48),
              suffixIcon: _textoGrande(context)
                  ? IconButton(
                      tooltip: etiquetaMostrar,
                      onPressed: widget.habilitado ? _alternar : null,
                      icon: Icon(_mostrar ? Icons.visibility_off : Icons.visibility),
                    )
                  : TextButton(
                      onPressed: widget.habilitado ? _alternar : null,
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      child: Text(etiquetaMostrar),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
