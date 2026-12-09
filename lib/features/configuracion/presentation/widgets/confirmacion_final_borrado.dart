import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/presentation/mensaje_para.dart';
import '../../../auth/domain/entities/resumen_datos_locales.dart';
import '../../../auth/domain/services/frase_borrado.dart';
import '../../../auth/domain/usecases/verificar_password_borrado_use_case.dart';
import '../../../auth/presentation/providers/borrado_providers.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../flujo_borrado.dart';
import '../pages/borrar_datos_locales_page.dart' show TextosBorrado;
import '../providers/nombre_cuenta_provider.dart';

/// Segunda parte de «Borrar datos locales» (vista 19, artboards 05, 05b y 09): confirmación final a
/// pantalla completa, sin la barra inferior. Pide la frase `BORRAR-DATOS-<NOMBRE>-<APELLIDO>` y
/// **siempre** la contraseña (se valida en el teléfono, sin red). Con la frase que no coincide, el
/// botón queda apagado; el error de la contraseña y el de la frase pueden verse a la vez (05b).
///
/// En «Eliminar mi cuenta» (HU-AUTH-013) la frase es `ELIMINAR-CUENTA-<NOMBRE>-<APELLIDO>` y, como
/// la baja la da el servidor, **sin conexión no sigue**: el botón queda apagado y el aviso dice por
/// qué.
///
/// Con backup en Drive, también elige si se borra. Sin conexión esa opción queda deshabilitada
/// ("requiere conexión") y el resto sigue: los datos se borran igual.
///
/// Con la copia de la llave caída (HU-AUTH-009, «Copia llave») la contraseña no se puede validar en
/// el teléfono: la valida el servidor. Sin conexión no sigue (vista 13, 13C·07; HU-AUTH-010, «Edge
/// -sin conexión y con la copia de la llave caída»): en lugar del aviso de «Sin conexión…» (que ahí
/// sería falso) dice «Necesitás conexión para borrar los datos locales.», el botón queda apagado y
/// «Reintentar» vuelve a mirar la conexión sin gastar un intento.
class ConfirmacionFinalBorrado extends ConsumerStatefulWidget {
  const ConfirmacionFinalBorrado({
    super.key,
    required this.resumen,
    required this.onCancelar,
    required this.onConfirmado,
    this.flujo = FlujoBorrado.datosLocales,
  });

  final FlujoBorrado flujo;

  final ResumenDatosLocales resumen;

  /// "Cancelar": no se borra nada y se vuelve a Configuración.
  final VoidCallback onCancelar;

  /// Frase y contraseña correctas: pasa a borrar, con la elección del backup en Drive y la
  /// contraseña que se acaba de confirmar (la baja la usa para renovar una sesión revocada).
  final void Function({required bool incluirBackupDrive, required String password}) onConfirmado;

  @override
  ConsumerState<ConfirmacionFinalBorrado> createState() => _ConfirmacionFinalBorradoState();
}

class _ConfirmacionFinalBorradoState extends ConsumerState<ConfirmacionFinalBorrado> {
  final _frase = TextEditingController();
  final _password = TextEditingController();
  final _focoFrase = FocusNode();

  RequisitosBorrado? _requisitos;
  Failure? _falloRequisitos;
  bool _incluirDrive = false;
  bool _mostrarPassword = false;
  bool _verificando = false;
  bool _sinConexion = false;

  /// El servidor no se alcanzó al validar la contraseña con la copia de la llave caída, aunque el
  /// monitor decía que había conexión: se muestra lo mismo que sin conexión (13C·07).
  bool _servidorSinConexion = false;

  String? _errorPassword;
  Failure? _falloGeneral;

  /// Fin de la espera por intentos agotados, mientras corre.
  DateTime? _bloqueadoHasta;
  Timer? _finDeEspera;
  StreamSubscription<TipoConexion>? _escuchaConexion;

  @override
  void initState() {
    super.initState();
    _focoFrase.addListener(() => setState(() {}));
    unawaited(_cargarRequisitos());
    unawaited(_escucharConexion());
  }

  @override
  void dispose() {
    _finDeEspera?.cancel();
    unawaited(_escuchaConexion?.cancel());
    _frase.dispose();
    _password.dispose();
    _focoFrase.dispose();
    super.dispose();
  }

  Future<void> _escucharConexion() async {
    final monitor = ref.read(monitorConectividadProvider);
    try {
      final actual = await monitor.actual();
      if (!mounted) return;
      _fijarConexion(actual);
      _escuchaConexion = monitor.cambios.listen((c) {
        if (mounted) _fijarConexion(c);
      });
    } on Object {
      // Sin saber, se asume conexión: borrar el backup solo falla con un aviso, nunca en silencio.
    }
  }

  void _fijarConexion(TipoConexion tipo) => setState(() {
    _sinConexion = tipo == TipoConexion.sinConexion;
    // Volvió la conexión: se puede volver a probar con el servidor.
    if (!_sinConexion) _servidorSinConexion = false;
    // Lo elegido ya no se puede hacer: vuelve a la opción que no pierde nada.
    if (_sinConexion) _incluirDrive = false;
  });

  Future<void> _cargarRequisitos() async {
    setState(() => _falloRequisitos = null);
    final r = await ref.read(verificarPasswordBorradoUseCaseProvider).requisitos();
    if (!mounted) return;
    r.fold((falla) => setState(() => _falloRequisitos = falla), (requisitos) {
      setState(() => _requisitos = requisitos);
      _programarFinDeEspera(requisitos.estadoIntentos.bloqueadoHasta);
      // Entra con la espera en curso (cerró la app o salió y volvió): lo dice desde el principio.
      if (_enEspera) setState(() => _errorPassword = _textoEspera);
    });
  }

  void _programarFinDeEspera(DateTime? hasta) {
    _finDeEspera?.cancel();
    _bloqueadoHasta = hasta;
    if (hasta == null) return;
    final falta = hasta.difference(ref.read(relojBorradoProvider)());
    if (falta <= Duration.zero) {
      _bloqueadoHasta = null;
      return;
    }
    _finDeEspera = Timer(falta, () {
      if (!mounted) return;
      setState(() {
        _bloqueadoHasta = null;
        _errorPassword = null;
      });
    });
  }

  /// 13C·07: con la copia de la llave caída, sin conexión no se puede validar la contraseña.
  bool get _faltaConexionParaValidar =>
      !widget.flujo.esBaja &&
      (_requisitos?.copiaDeLaLlaveCaida ?? false) &&
      (_sinConexion || _servidorSinConexion);

  /// «Reintentar» de 13C·07: vuelve a mirar la conexión y los requisitos (la copia pudo haberse
  /// rehecho mientras tanto). No prueba la contraseña: no gasta un intento.
  Future<void> _reintentarConexion() async {
    setState(() => _servidorSinConexion = false);
    try {
      final actual = await ref.read(monitorConectividadProvider).actual();
      if (mounted) _fijarConexion(actual);
    } on Object {
      // Sin saber, se asume conexión: la confirmación lo vuelve a decir si sigue sin red.
    }
    if (mounted) await _cargarRequisitos();
  }

  bool get _enEspera {
    final hasta = _bloqueadoHasta;
    return hasta != null && ref.read(relojBorradoProvider)().isBefore(hasta);
  }

  String get _textoEspera {
    final hasta = _bloqueadoHasta!;
    final falta = hasta.difference(ref.read(relojBorradoProvider)());
    final minutos = (falta.inSeconds / 60).ceil().clamp(1, 5);
    return minutos == 1
        ? 'Demasiados intentos. Probá nuevamente en 1 minuto.'
        : 'Demasiados intentos. Probá nuevamente en $minutos minutos.';
  }

  Future<void> _confirmar(String esperada) async {
    // Doble toque: mientras Argon2id corre (1 a 2 s) no se entra de nuevo.
    if (_verificando) return;
    // El «Listo» del teclado también llega acá: sin conexión no se da de baja nada, ni se borra con
    // la copia de la llave caída (13C·07).
    if (widget.flujo.esBaja && _sinConexion) return;
    if (_faltaConexionParaValidar) return;
    final requisitos = _requisitos;
    if (requisitos == null) return;

    // El botón ya está apagado con la frase mal; esto cubre el «Listo» del teclado. No se gasta un
    // intento de contraseña con la frase mal.
    if (!FraseBorrado.coincide(_frase.text, esperada)) {
      setState(() => _falloGeneral = null);
      return;
    }
    setState(() {
      _errorPassword = null;
      _falloGeneral = null;
      _verificando = true;
    });
    final r = await ref.read(verificarPasswordBorradoUseCaseProvider)(
      VerificarPasswordBorradoParams(password: _password.text),
    );
    if (!mounted) return;
    if (r.isRight()) {
      // Sigue "verificando" hasta que la pantalla cambia: ningún segundo toque entra.
      widget.onConfirmado(incluirBackupDrive: _incluirDrive, password: _password.text);
      return;
    }
    final falla = r.swap().getOrElse(() => const FailureInesperado());
    setState(() {
      _verificando = false;
      switch (falla) {
        case FailureBorradoBloqueado(:final hasta):
          _password.clear();
          _programarFinDeEspera(hasta);
          _errorPassword = _textoEspera;
        case FailurePasswordBorradoIncorrecta(:final intentosRestantes):
          _password.clear();
          _errorPassword = TextosBorrado.passwordIncorrecta(intentosRestantes);
        case FailureValidacion(:final campos):
          _errorPassword = campos['password'] ?? TextosBorrado.ingresaPassword;
        // Solo con la copia de la llave caída: el servidor no se alcanzó (13C·07). No se gastó el
        // intento y la contraseña queda escrita.
        case FailureSinConexion():
          _servidorSinConexion = true;
        default:
          _falloGeneral = falla;
      }
    });
  }

  /// El error de la frase (05b): se muestra cuando lo escrito ya no puede llegar a ser la frase, o
  /// cuando tiene su largo, o cuando se sale del campo con la frase a medias. Mientras se tipea
  /// bien no se marca error.
  String? _errorFrase(String esperada) {
    final escrito = _frase.text.trim().toUpperCase();
    if (escrito.isEmpty || FraseBorrado.coincide(escrito, esperada)) return null;
    final puedeSerla = esperada.toUpperCase().startsWith(escrito);
    final completo = escrito.length >= esperada.length;
    if (puedeSerla && !completo && _focoFrase.hasFocus) return null;
    return TextosBorrado.fraseNoCoincide;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final esperada = FraseBorrado.para(
      ref.watch(nombreCuentaProvider),
      prefijo: widget.flujo.prefijoFrase,
    );
    final requisitos = _requisitos;

    final Widget cuerpo;
    if (_falloRequisitos != null) {
      cuerpo = _Aviso(
        key: const Key('borrar_datos_error_requisitos'),
        anuncia: true,
        icono: Icons.error_outline,
        texto: _falloRequisitos!.mensaje,
        accion: OutlinedButton(
          key: const Key('borrar_datos_reintentar_requisitos'),
          onPressed: _cargarRequisitos,
          child: const Text('Reintentar'),
        ),
      );
    } else if (requisitos == null) {
      cuerpo = const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator(key: Key('borrar_datos_requisitos'))),
      );
    } else if (esperada == null) {
      cuerpo = const _Aviso(
        key: Key('borrar_datos_sin_frase'),
        icono: Icons.info_outline,
        texto: TextosBorrado.sinFrase,
      );
    } else {
      cuerpo = _formulario(theme, esperada);
    }

    return Column(
      key: const Key('borrar_datos_confirmacion'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.flujo.subtituloConfirmacion, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        cuerpo,
        const SizedBox(height: 12),
        TextButton(
          key: const Key('borrar_datos_cancelar'),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _verificando ? null : widget.onCancelar,
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  Widget _formulario(ThemeData theme, String esperada) {
    final coincide = _frase.text.isNotEmpty && FraseBorrado.coincide(_frase.text, esperada);
    final enEspera = _enEspera;
    final errorFrase = _errorFrase(esperada);
    // Eliminar la cuenta la da el servidor: sin conexión no sigue. Borrar los datos locales sí, salvo
    // con la copia de la llave caída (13C·07).
    final faltaConexion = _faltaConexionParaValidar;
    final bloqueadoPorRed = (widget.flujo.esBaja && _sinConexion) || faltaConexion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.resumen.hayBackupEnDrive) ...[
          Text('TU BACKUP EN DRIVE', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          _Opcion(
            key: const Key('borrar_datos_conservar_drive'),
            texto: TextosBorrado.conservarDrive,
            seleccionada: !_incluirDrive,
            onTap: _verificando ? null : () => setState(() => _incluirDrive = false),
          ),
          _Opcion(
            key: const Key('borrar_datos_incluir_drive'),
            texto: _sinConexion
                ? '${TextosBorrado.borrarDrive} · requiere conexión'
                : TextosBorrado.borrarDrive,
            seleccionada: _incluirDrive,
            bloqueada: _sinConexion,
            onTap: _verificando || _sinConexion ? null : () => setState(() => _incluirDrive = true),
          ),
          const SizedBox(height: 16),
        ],
        Text('Escribí ${esperada.toUpperCase()}', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        Semantics(
          label: 'Escribí ${esperada.toUpperCase()}',
          textField: true,
          child: TextField(
            key: const Key('borrar_datos_frase'),
            controller: _frase,
            focusNode: _focoFrase,
            enabled: !_verificando,
            // Hay que escribirla, no pegarla: sin menú de selección ni de portapapeles.
            enableInteractiveSelection: false,
            contextMenuBuilder: (context, editableTextState) => const SizedBox.shrink(),
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(esperada.length + 20)],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              errorText: errorFrase,
              errorMaxLines: 3,
              constraints: const BoxConstraints(minHeight: 48),
              helperText: coincide ? '✓ Coincide' : null,
              helperStyle: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('TU CONTRASEÑA', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        Semantics(
          label: 'Tu contraseña',
          textField: true,
          child: TextField(
            key: const Key('borrar_datos_password'),
            controller: _password,
            enabled: !_verificando && !enEspera,
            obscureText: !_mostrarPassword,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _errorPassword = enEspera ? _errorPassword : null),
            onSubmitted: (_) => _confirmar(esperada),
            decoration: InputDecoration(
              errorText: _errorPassword,
              errorMaxLines: 3,
              constraints: const BoxConstraints(minHeight: 48),
              suffixIcon: IconButton(
                key: const Key('borrar_datos_mostrar_password'),
                tooltip: _mostrarPassword ? 'Ocultar contraseña' : 'Mostrar contraseña',
                onPressed: () => setState(() => _mostrarPassword = !_mostrarPassword),
                icon: Icon(_mostrarPassword ? Icons.visibility_off : Icons.visibility),
              ),
            ),
          ),
        ),
        if (faltaConexion) ...[
          const SizedBox(height: 12),
          _Aviso(
            key: const Key('borrar_datos_sin_conexion_copia_caida'),
            anuncia: true,
            icono: Icons.cloud_off_outlined,
            texto: mensajePara(
              const FailureSinConexion(),
              accion: TextosBorrado.accionBorrarDatosLocales,
            ),
            detalle: TextosBorrado.sinConexionCopiaCaidaDetalle,
            accion: OutlinedButton(
              key: const Key('borrar_datos_reintentar_conexion'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _verificando ? null : () => unawaited(_reintentarConexion()),
              child: const Text('Reintentar'),
            ),
          ),
        ] else if (_sinConexion) ...[
          const SizedBox(height: 12),
          _Aviso(
            key: const Key('borrar_datos_sin_conexion'),
            anuncia: true,
            icono: Icons.cloud_off_outlined,
            texto: widget.flujo.esBaja ? FlujoBorrado.sinConexionBaja : TextosBorrado.sinConexion,
          ),
        ],
        if (_falloGeneral != null) ...[
          const SizedBox(height: 12),
          _Aviso(
            key: const Key('borrar_datos_error_confirmacion'),
            anuncia: true,
            icono: Icons.error_outline,
            texto: _falloGeneral!.mensaje,
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('borrar_datos_confirmar'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: _verificando || enEspera || !coincide || bloqueadoPorRed
              ? null
              : () => _confirmar(esperada),
          child: _verificando
              ? SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    key: const Key('borrar_datos_verificando'),
                    strokeWidth: 2.5,
                    color: theme.colorScheme.onError,
                    semanticsLabel: 'Verificando',
                  ),
                )
              : Text(widget.flujo.confirmarFinal),
        ),
      ],
    );
  }
}

/// Opción excluyente (se evita `RadioListTile` por el cambio de API de `RadioGroup`; la semántica
/// es la misma). [bloqueada] la muestra con candado y sin poder elegirla.
class _Opcion extends StatelessWidget {
  const _Opcion({
    super.key,
    required this.texto,
    required this.seleccionada,
    required this.onTap,
    this.bloqueada = false,
  });

  final String texto;
  final bool seleccionada;
  final bool bloqueada;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: seleccionada,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      selected: seleccionada,
      enabled: onTap != null,
      leading: Icon(
        bloqueada
            ? Icons.lock_outline
            : seleccionada
            ? Icons.radio_button_checked
            : Icons.radio_button_unchecked,
      ),
      title: Text(texto),
      onTap: onTap,
    ),
  );
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    super.key,
    required this.icono,
    required this.texto,
    this.detalle,
    this.accion,
    this.anuncia = false,
  });

  final IconData icono;
  final String texto;

  /// Un texto de apoyo debajo del aviso (fuera de la región viva: se anuncia solo el aviso).
  final String? detalle;
  final Widget? accion;

  /// El aviso aparece tras una acción del usuario (reintentar, confirmar, cortarse la conexión):
  /// el lector de pantalla lo anuncia sin que tenga que ir a buscarlo.
  final bool anuncia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fila = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icono, size: 20)),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: theme.textTheme.bodyMedium)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        anuncia ? Semantics(liveRegion: true, child: fila) : fila,
        if (detalle != null) ...[
          const SizedBox(height: 8),
          Text(detalle!, style: theme.textTheme.bodyMedium),
        ],
        if (accion != null) ...[const SizedBox(height: 12), accion!],
      ],
    );
  }
}
