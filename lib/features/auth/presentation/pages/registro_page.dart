import 'dart:async';

import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/presentation/mensaje_para.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../domain/entities/politica_password.dart';
import '../../domain/entities/resultado_registro.dart';
import '../../domain/entities/terminos_de_uso.dart';
import '../../domain/usecases/bloqueo_reenvio_verificacion_use_cases.dart';
import '../providers/abridor_de_pagina_providers.dart';
import '../providers/auth_providers.dart';
import '../providers/sesion_notifier.dart';
import '../widgets/banner_error_con_accion.dart';
import '../widgets/texto_error_anunciado.dart';
import 'recuperacion_password_page.dart';
import 'verificacion_email_page.dart';

/// Pantalla de registro de cuenta (HU-AUTH-001), diseño "Login Colportor".
///
/// Un solo paso: sin barra de progreso ni código de equipo (unirse a una campaña es otra HU).
/// Sin lógica de negocio propia: valida por [Failure] que devuelve [SesionNotifier.registrar] y
/// muestra los mensajes por campo o un banner general, igual que [LoginPage]. Todo lo visual sale
/// de `Theme.of(context)`.
///
/// Si el registro queda pendiente de verificar el email (HU-AUTH-002), reemplaza esta pantalla por
/// [VerificacionEmailPage] (con el email y la contraseña recién tipeados) en vez de volver al
/// login — esa pantalla es la que ahora ofrece esperar, reenviar o revisar el enlace.
class RegistroPage extends ConsumerStatefulWidget {
  const RegistroPage({super.key, @visibleForTesting this.ahora = DateTime.now});

  /// Reloj del envío del correo del alta (la espera de 60 s para reenviar cuenta desde ahí); se
  /// inyecta solo en tests.
  final DateTime Function() ahora;

  @override
  ConsumerState<RegistroPage> createState() => _RegistroPageState();
}

/// Topes de largo de los campos (decisión del 02/10, #265), sin contador a la vista. Nombre y
/// apellido: 60. Correo: 254 (RFC 5321). La contraseña se cuenta en bytes, no en caracteres, y no
/// se recorta: ver [PoliticaPassword.largoMaximoBytes]. La cédula no lleva tope.
const _largoMaximoNombre = 60;
const _largoMaximoCorreo = 254;

class _RegistroPageState extends ConsumerState<RegistroPage> {
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _cedula = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  // Un foco por campo con error posible: al enviar con errores la pantalla baja hasta el primero y
  // lo enfoca (en 360x640 los de abajo quedan fuera de la vista).
  final _focoNombre = FocusNode();
  final _focoApellido = FocusNode();
  final _focoCedula = FocusNode();
  final _focoEmail = FocusNode();
  final _focoPassword = FocusNode();
  final _focoTerminos = FocusNode();
  final _focoTradeOff = FocusNode();
  final _claveErrorGeneral = GlobalKey();

  late final TapGestureRecognizer _terminosRecognizer;

  Map<String, String> _erroresCampo = const {};
  String? _errorGeneral;
  bool _enviando = false;
  bool _aceptaTerminos = false;
  bool _aceptaTradeOffE2E = false;

  /// `true` mientras se abre la página de los términos: un segundo toque no abre otra.
  bool _abriendoTerminos = false;

  /// `true` mientras la contraseña tipeada pasa los 72 bytes que acepta Supabase Auth: el campo lo
  /// dice y «Continuar» queda deshabilitado (nunca se recorta lo que escribió).
  bool _passwordDemasiadoLarga = false;

  /// `true` cuando el error general es "email ya registrado" (HU-AUTH-001): habilita los accesos
  /// directos a login y a recuperar contraseña que exige el criterio de aceptación.
  bool _emailYaRegistrado = false;

  /// `true` cuando el error general es el fallo intermitente del backend (5xx, issue #90,
  /// "Edge - fallo intermitente del backend"): cambia el banner simple por
  /// [BannerErrorConAccion] con el botón "Reintentar".
  bool _errorEsReintentable = false;

  @override
  void initState() {
    super.initState();
    _terminosRecognizer = TapGestureRecognizer()..onTap = _abrirTerminos;
    _password.addListener(_alCambiarPassword);
  }

  void _alCambiarPassword() {
    final excede = PoliticaPassword.excedeLargoMaximo(_password.text);
    if (excede != _passwordDemasiadoLarga) setState(() => _passwordDemasiadoLarga = excede);
  }

  @override
  void dispose() {
    _nombre.dispose();
    _apellido.dispose();
    _cedula.dispose();
    _email.dispose();
    _password.dispose();
    for (final foco in [
      _focoNombre,
      _focoApellido,
      _focoCedula,
      _focoEmail,
      _focoPassword,
      _focoTerminos,
      _focoTradeOff,
    ]) {
      foco.dispose();
    }
    _terminosRecognizer.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    // Doble tap: "Continuar" y "Reintentar" comparten este guardián.
    if (_enviando || _passwordDemasiadoLarga) return;
    setState(() {
      _enviando = true;
      _erroresCampo = const {};
      _errorGeneral = null;
      _emailYaRegistrado = false;
      _errorEsReintentable = false;
    });

    final email = _email.text;
    final password = _password.text;
    // Se leen antes del `await`: si la persona sale de la pantalla con el alta en vuelo, `ref` ya no
    // se puede usar, pero el correo del alta salió igual y hay que guardarlo.
    final registrarEnvio = ref.read(registrarEnvioVerificacionUseCaseProvider);
    final ahora = widget.ahora;

    final resultado = await ref
        .read(sesionProvider.notifier)
        .registrar(
          nombre: _nombre.text,
          apellido: _apellido.text,
          cedula: _cedula.text,
          email: email,
          password: password,
          aceptaTerminos: _aceptaTerminos,
          aceptaTradeOffE2E: _aceptaTradeOffE2E,
        );

    // El correo del alta es el primer envío: de acá cuentan los 60 s para reenviar (HU-AUTH-002,
    // #325). Se guarda en el teléfono aunque la persona ya haya salido de esta pantalla (alta en
    // vuelo): si no, al iniciar sesión después podría pedir otro reenvío sin esperar, y el servidor
    // la bloquearía una hora.
    final DateTime? envioDelAlta;
    if (resultado case Right(
      value: ResultadoRegistro(requiereVerificacion: true, email: final correo),
    )) {
      envioDelAlta = ahora();
      unawaited(
        registrarEnvio(RegistrarEnvioVerificacionParams(correo: correo, ahora: envioDelAlta)),
      );
    } else {
      envioDelAlta = null;
    }

    if (!mounted) return;

    resultado.fold(
      (failure) {
        setState(() {
          _enviando = false;
          switch (failure) {
            case FailureValidacion(:final campos):
              _erroresCampo = campos;
            case FailureSinConexion():
              // Mensaje propio del registro (HU-AUTH-001, "Error - sin conectividad"), armado con
              // el helper común (#94). Se descarta la contraseña tipeada "por seguridad" (el
              // criterio de aceptación lo pide explícitamente); el resto del formulario se
              // conserva.
              _errorGeneral = mensajePara(failure, accion: 'registrarte por primera vez');
              _password.clear();
            case FailureEmailYaRegistrado(:final mensaje):
              _errorGeneral = mensaje;
              _emailYaRegistrado = true;
            case FailureServidor(:final status) when status != null && status >= 500:
              // Mensaje propio del registro (HU-AUTH-001, "Edge - fallo intermitente del
              // backend"): no el genérico de FailureServidor. El registro del NetworkFailure
              // (status, sin PII) lo hace el repositorio (issue #90).
              _errorGeneral = BannerErrorConAccion.servicioNoDisponible;
              _errorEsReintentable = true;
            case FailureServidor():
              // Un código del servidor sin traducción (`signup_disabled`, `validation_failed`…) no
              // llega a la pantalla: dice qué pasa y qué hacer (#542). El 429 conserva su texto.
              _errorGeneral = mensajeDeServidor(failure, noPudimos: 'No pudimos crear tu cuenta.');
            case Failure(:final mensaje):
              _errorGeneral = mensaje;
          }
        });
        // Con el error ya dibujado: baja hasta el primer campo que falló y lo enfoca.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _irAlPrimerError();
        });
      },
      (r) {
        if (r.requiereVerificacion) {
          // La pantalla arranca como en 12-A02, con la espera de 60 s desde el alta. r.email es el
          // normalizado por el use case (trim + minúsculas), no lo que haya tecleado el usuario.
          unawaited(
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => VerificacionEmailPage(
                  email: r.email,
                  password: password,
                  envioDelAlta: envioDelAlta,
                ),
              ),
            ),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cuenta creada')));
        Navigator.of(context).popUntil((route) => route.isFirst);
      },
    );
  }

  /// Lleva la pantalla al primer campo con error, en el orden en que se ven, y lo enfoca. Sin
  /// errores por campo, baja al aviso general.
  void _irAlPrimerError() {
    final focos = <String, FocusNode>{
      'nombre': _focoNombre,
      'apellido': _focoApellido,
      'cedula': _focoCedula,
      'email': _focoEmail,
      'password': _focoPassword,
      'aceptaTerminos': _focoTerminos,
      'aceptaTradeOffE2E': _focoTradeOff,
    };
    for (final MapEntry(key: campo, value: foco) in focos.entries) {
      if (!_erroresCampo.containsKey(campo)) continue;
      _bajarHasta(foco.context);
      foco.requestFocus();
      return;
    }
    _bajarHasta(_claveErrorGeneral.currentContext);
  }

  void _bajarHasta(BuildContext? contexto) {
    if (contexto == null || !contexto.mounted) return;
    unawaited(
      Scrollable.ensureVisible(
        contexto,
        alignment: 0.2,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      ),
    );
  }

  /// «términos de uso»: abre en el navegador la página de la versión vigente (decisión «Términos»,
  /// 07/10). Sin conexión avisa y no abre; si la apertura falla (sin navegador, rechazo del sistema
  /// o una excepción de la plataforma) también avisa. En todos los casos el toque queda libre para
  /// reintentar.
  Future<void> _abrirTerminos() async {
    if (_abriendoTerminos) return;
    _abriendoTerminos = true;
    // Un aviso de un intento anterior no queda a la vista mientras se abre la página.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      final conexion = await _conexionDeAhora();
      if (!mounted) return;
      if (conexion == TipoConexion.sinConexion) {
        _avisarTerminos(TerminosDeUso.avisoSinConexion);
        return;
      }
      var abierta = false;
      try {
        abierta = await ref.read(abridorDePaginaProvider).abrir(TerminosDeUso.direccion);
      } on Object {
        abierta = false;
      }
      if (!mounted) return;
      if (!abierta) _avisarTerminosSinNavegador();
    } finally {
      _abriendoTerminos = false;
    }
  }

  /// La conexión de ahora, o `null` si no se pudo leer: no se afirma que falta y se intenta abrir
  /// (el navegador dice lo suyo si de verdad no hay red).
  Future<TipoConexion?> _conexionDeAhora() async {
    try {
      return await ref.read(monitorConectividadProvider).actual();
    } on Object {
      return null;
    }
  }

  /// El aviso de «no se pudo abrir»: la dirección se puede seleccionar y trae «Copiar dirección»
  /// (decisión del 23/11, regla R6: el gesto a mano). El botón va dentro del contenido, debajo del
  /// texto: a 200 % una acción al costado dejaría la dirección en una columna angosta. Con lector de
  /// pantalla o con foco de teclado el aviso no se cierra solo (AA): se cierra con la «x» o al copiar.
  void _avisarTerminosSinNavegador() {
    final mensajero = ScaffoldMessenger.of(context);
    final colores = Theme.of(context).colorScheme;
    final sinCierreAutomatico =
        MediaQuery.accessibleNavigationOf(context) ||
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    mensajero
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          persist: sinCierreAutomatico,
          showCloseIcon: sinCierreAutomatico,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(TerminosDeUso.avisoNoSeAbrio),
              TextButton(
                key: const Key('registro_terminos_copiar'),
                style: TextButton.styleFrom(foregroundColor: colores.inversePrimary),
                onPressed: () {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: TerminosDeUso.direccion.toString())),
                  );
                  mensajero
                    ..hideCurrentSnackBar()
                    ..showSnackBar(const SnackBar(content: Text(TerminosDeUso.avisoCopiada)));
                },
                child: const Text(TerminosDeUso.accionCopiar),
              ),
            ],
          ),
        ),
      );
  }

  void _avisarTerminos(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const paddingHorizontal = 30.0;
    final errorTerminos = _erroresCampo['aceptaTerminos'];
    final errorTradeOffE2E = _erroresCampo['aceptaTradeOffE2E'];

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: paddingHorizontal, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const Key('registro_atras'),
                            tooltip: 'Volver',
                            onPressed: () => Navigator.of(context).pop(),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            alignment: Alignment.centerLeft,
                            // El glifo es decoración: el nombre del botón es el tooltip.
                            icon: ExcludeSemantics(
                              child: Text(
                                '‹',
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontSize: 26,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'DATOS PERSONALES',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Creá tu cuenta',
                        style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _CampoRegistro(
                              fieldKey: const Key('registro_nombre'),
                              focusNode: _focoNombre,
                              maxLength: _largoMaximoNombre,
                              etiqueta: 'NOMBRE',
                              nombreAccesible: 'Nombre',
                              textoAyuda: 'Lucía',
                              controller: _nombre,
                              autofillHints: const [AutofillHints.givenName],
                              textInputAction: TextInputAction.next,
                              errorText: _erroresCampo['nombre'],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _CampoRegistro(
                              fieldKey: const Key('registro_apellido'),
                              focusNode: _focoApellido,
                              maxLength: _largoMaximoNombre,
                              etiqueta: 'APELLIDO',
                              nombreAccesible: 'Apellido',
                              textoAyuda: 'Silva',
                              controller: _apellido,
                              autofillHints: const [AutofillHints.familyName],
                              textInputAction: TextInputAction.next,
                              errorText: _erroresCampo['apellido'],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _CampoRegistro(
                        fieldKey: const Key('registro_cedula'),
                        focusNode: _focoCedula,
                        etiqueta: 'CÉDULA O DOCUMENTO',
                        nombreAccesible: 'Cédula o documento',
                        textoAyuda: '4.812.309-2 o AB12345',
                        controller: _cedula,
                        keyboardType: TextInputType.text,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.next,
                        errorText: _erroresCampo['cedula'],
                      ),
                      const SizedBox(height: 14),
                      _CampoRegistro(
                        fieldKey: const Key('registro_email'),
                        focusNode: _focoEmail,
                        maxLength: _largoMaximoCorreo,
                        etiqueta: 'CORREO',
                        nombreAccesible: 'Correo',
                        textoAyuda: 'lucia.silva@correo.com',
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        errorText: _erroresCampo['email'],
                      ),
                      const SizedBox(height: 14),
                      _CampoRegistro(
                        fieldKey: const Key('registro_password'),
                        focusNode: _focoPassword,
                        etiqueta: 'CONTRASEÑA',
                        nombreAccesible: 'Contraseña',
                        textoAyuda: 'Mínimo 8 caracteres',
                        controller: _password,
                        esContrasena: true,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _enviando ? null : _enviar(),
                        errorText: _passwordDemasiadoLarga
                            ? PoliticaPassword.demasiadoLarga
                            : _erroresCampo['password'],
                        textoAyudaInferior: 'Usá al menos una mayúscula y un número.',
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Sin achicar: el área de toque tiene que ser de 48x48 (#115). Con
                          // `semanticLabel` propio (no se excluye el texto de al lado, como en el
                          // otro checkbox de acá abajo: tiene el link tappeable a "términos de
                          // uso", que se perdería si se lo excluyera de la semántica).
                          Checkbox(
                            key: const Key('registro_terminos'),
                            focusNode: _focoTerminos,
                            value: _aceptaTerminos,
                            semanticLabel:
                                'Acepto los términos de uso y el tratamiento de los datos de '
                                'clientes según la política de la asociación.',
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            onChanged: (valor) => setState(() => _aceptaTerminos = valor ?? false),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: theme.colorScheme.onSurface,
                                ),
                                children: [
                                  const TextSpan(text: 'Acepto los '),
                                  TextSpan(
                                    text: 'términos de uso',
                                    recognizer: _terminosRecognizer,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      decoration: TextDecoration.underline,
                                      color: theme.colorScheme.secondary,
                                    ),
                                  ),
                                  const TextSpan(
                                    text:
                                        ' y el tratamiento de los datos de clientes según la '
                                        'política de la asociación.',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (errorTerminos != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, left: 32),
                          child: TextoErrorAnunciado(
                            errorTerminos,
                            textoKey: const Key('registro_terminos_error'),
                            style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 12),
                      // Trade-off E2E (R-AU05, HU-AUTH-001, issue #85): mismos componentes que la
                      // casilla de términos de arriba, sin diseño nuevo (decisión de Cristian,
                      // 23/09). Sin link tappeable: es una única oración, no hay documento aparte.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Sin achicar: el área de toque tiene que ser de 48x48 (#115).
                          Checkbox(
                            key: const Key('registro_trade_off'),
                            focusNode: _focoTradeOff,
                            value: _aceptaTradeOffE2E,
                            semanticLabel:
                                'Entiendo que mi contraseña protege la copia de seguridad de mis '
                                'datos: si la olvido y pierdo el teléfono, los datos de mis '
                                'clientes no se pueden recuperar.',
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            onChanged: (valor) =>
                                setState(() => _aceptaTradeOffE2E = valor ?? false),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            // La etiqueta ya la lleva el checkbox para el lector de pantalla.
                            child: ExcludeSemantics(
                              child: Text(
                                'Entiendo que mi contraseña protege la copia de seguridad de mis '
                                'datos: si la olvido y pierdo el teléfono, los datos de mis '
                                'clientes no se pueden recuperar.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (errorTradeOffE2E != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, left: 32),
                          child: TextoErrorAnunciado(
                            errorTradeOffE2E,
                            textoKey: const Key('registro_trade_off_error'),
                            style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
                          ),
                        ),
                      if (_errorGeneral != null) ...[
                        SizedBox(key: _claveErrorGeneral, height: 12),
                        if (_errorEsReintentable)
                          BannerErrorConAccion(
                            mensaje: _errorGeneral!,
                            mensajeKey: const Key('registro_error_general'),
                            textoAccion: 'Reintentar',
                            // Con la contraseña pasada de los 72 bytes `_enviar` no hace nada: el botón
                            // se apaga igual que «Continuar».
                            onAccion: _enviando || _passwordDemasiadoLarga ? null : _enviar,
                          )
                        else ...[
                          TextoErrorAnunciado(
                            _errorGeneral!,
                            textoKey: const Key('registro_error_general'),
                          ),
                          if (_emailYaRegistrado)
                            Wrap(
                              spacing: 4,
                              children: [
                                TextButton(
                                  key: const Key('registro_email_duplicado_ir_a_login'),
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('Iniciar sesión'),
                                ),
                                TextButton(
                                  key: const Key('registro_email_duplicado_ir_a_recuperar'),
                                  onPressed: () => Navigator.of(context).push<void>(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const RecuperacionPasswordPage(),
                                    ),
                                  ),
                                  child: const Text('Recuperar contraseña'),
                                ),
                              ],
                            ),
                        ],
                      ],
                      const SizedBox(height: 4),
                      FilledButton(
                        key: const Key('registro_continuar'),
                        onPressed: _enviando || _passwordDemasiadoLarga ? null : _enviar,
                        child: _enviando
                            // El spinner reemplaza al texto: sin esto el botón queda sin nombre.
                            ? Semantics(
                                label: 'Creando tu cuenta…',
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                ),
                              )
                            : const Text('Continuar'),
                      ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      Center(
                        child: TextButton(
                          key: const Key('registro_ir_a_login'),
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            '¿Ya tenés cuenta? Entrar',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.secondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Campo de formulario: label fijo arriba + input del tema. Igual estructura que `_CampoLogin`
/// en `login_page.dart`, más un texto de ayuda opcional debajo (usado por CONTRASEÑA).
class _CampoRegistro extends StatefulWidget {
  const _CampoRegistro({
    required this.etiqueta,
    required this.nombreAccesible,
    required this.textoAyuda,
    required this.controller,
    this.fieldKey,
    this.esContrasena = false,
    this.errorText,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.textoAyudaInferior,
    this.focusNode,
    this.maxLength,
  });

  final String etiqueta;

  /// El nombre del campo para el lector de pantalla: el rótulo de arriba es un texto aparte y el campo
  /// no lleva etiqueta propia (#877).
  final String nombreAccesible;
  final String textoAyuda;
  final TextEditingController controller;
  final Key? fieldKey;
  final bool esContrasena;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enableSuggestions;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// Hint debajo del input (p.ej. la regla de contraseña). Se oculta si hay [errorText]: el
  /// propio `InputDecoration` prioriza el error sobre el helper.
  final String? textoAyudaInferior;

  final FocusNode? focusNode;

  /// Tope de caracteres visibles, sin contador a la vista; `null` es sin tope.
  final int? maxLength;

  @override
  State<_CampoRegistro> createState() => _CampoRegistroState();
}

class _CampoRegistroState extends State<_CampoRegistro> {
  bool _mostrarTexto = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.etiqueta, style: theme.textTheme.labelMedium?.copyWith(color: colores.gris)),
        const SizedBox(height: 6),
        Semantics(
          label: widget.nombreAccesible,
          textField: true,
          child: TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            focusNode: widget.focusNode,
            maxLength: widget.maxLength,
            obscureText: widget.esContrasena && !_mostrarTexto,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.textCapitalization,
            autocorrect: widget.autocorrect,
            enableSuggestions: widget.enableSuggestions,
            autofillHints: widget.autofillHints,
            textInputAction: widget.textInputAction,
            onSubmitted: widget.onSubmitted,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: widget.textoAyuda,
              // Una sola línea: con dos, el alto del campo supera al que calcula el IntrinsicHeight de la
              // pantalla y el formulario se desborda con texto grande. El ejemplo largo se corta con «…».
              hintMaxLines: 1,
              errorText: widget.errorText,
              counterText: '',
              // Con el texto grande el aviso del campo no se corta con puntos suspensivos (WCAG 1.4.4):
              // el del email incompleto (#700) mide 7 renglones a 320 dp de ancho y texto al 300 %; 8
              // deja uno de margen.
              errorMaxLines: 8,
              helperText: widget.textoAyudaInferior,
              helperStyle: TextStyle(color: colores.gris, fontSize: 11),
              helperMaxLines: 2,
              // Área de toque mínima de 48 (accesibilidad, #115): en el tema claro el campo queda
              // en 41.
              constraints: const BoxConstraints(minHeight: 48),
              suffixIcon: widget.esContrasena
                  ? IconButton(
                      tooltip: _mostrarTexto ? 'Ocultar contraseña' : 'Mostrar contraseña',
                      icon: Icon(
                        _mostrarTexto ? Icons.visibility_off : Icons.visibility,
                        color: colores.placeholder,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _mostrarTexto = !_mostrarTexto),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}
