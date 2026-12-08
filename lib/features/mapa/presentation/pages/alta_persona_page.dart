import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../domain/entities/persona.dart';
import '../../domain/services/validador_persona.dart';
import '../../domain/usecases/registrar_persona_use_case.dart';
import '../providers/personas_providers.dart';
import '../textos_personas.dart';
import '../widgets/dialogos_modificar.dart';
import '../widgets/piezas_alta.dart';
import '../widgets/piezas_persona.dart';

/// Lo que deja un alta: la persona guardada y el vínculo que la une con su espacio (el `espacio_persona`
/// que el alta crea junto con ella). Quien necesita a la persona en un espacio, como la venta de una
/// entrevista sin nombre (#669), usa [vinculoId] sin volver a leer el espacio.
typedef AltaDePersona = ({Persona persona, String vinculoId});

/// "Nueva persona" (HU-UBI-008, vista 32A, artboards A·01 a A·06): el formulario que da de alta a un
/// cliente en un espacio. Todo se guarda en el teléfono —la persona y su nota no se sincronizan—, así
/// que no hay estado «sin conexión» ni espera de red.
///
/// - El nombre es lo único obligatorio (al menos 2 letras); el apellido, el teléfono y la primera nota
///   son opcionales.
/// - «Guardar persona» se ve apagado mientras el formulario no sirve, pero **se puede tocar**: el toque
///   muestra qué falta, lleva el foco al primer campo con problema y lo anuncia al lector de pantalla.
/// - Los ids del alta se generan una vez por formulario ([IdsAltaPersona]): un doble toque o un
///   «Reintentar» tras una falla no crean dos personas.
/// - Si guardar falla, el formulario conserva lo escrito, el botón vuelve a habilitarse y pasa a decir
///   «Reintentar» (A·06).
///
/// Devuelve la [Persona] guardada con el id de su vínculo ([AltaDePersona]), o `null` si se cerró sin
/// guardar, para que quien la abrió avise «Guardamos a Jorge en este teléfono.» (A·05).
class AltaPersonaPage extends ConsumerStatefulWidget {
  const AltaPersonaPage({
    super.key,
    required this.espacioId,
    required this.colportorId,
    this.ayuda,
    this.nombreInicial,
    this.apellidoInicial,
    this.telefonoInicial,
  });

  /// El espacio al que se agrega la persona.
  final String espacioId;

  /// UUID del usuario con la sesión iniciada (`created_by`).
  final String colportorId;

  /// Una línea bajo el título que dice para qué se pide el nombre en este paso (por ejemplo, antes de
  /// una venta). `null` = el alta de siempre, sin línea.
  final String? ayuda;

  /// Lo que el formulario trae ya escrito: el nombre, el apellido y el teléfono que la colportora puso
  /// en «Editar persona» antes de elegir «Dar de baja y crear nueva» (HU-UBI-010, #405). `null` = el
  /// campo arranca vacío, como el alta de siempre.
  final String? nombreInicial;
  final String? apellidoInicial;
  final String? telefonoInicial;

  /// Abre el alta encima de la pantalla actual. [ayuda] es la línea opcional bajo el título; los
  /// `...Inicial` son lo que ya viene escrito.
  static Future<AltaDePersona?> abrir(
    BuildContext context, {
    required String espacioId,
    required String colportorId,
    String? ayuda,
    String? nombreInicial,
    String? apellidoInicial,
    String? telefonoInicial,
  }) => Navigator.of(context).push<AltaDePersona>(
    MaterialPageRoute(
      builder: (_) => AltaPersonaPage(
        espacioId: espacioId,
        colportorId: colportorId,
        ayuda: ayuda,
        nombreInicial: nombreInicial,
        apellidoInicial: apellidoInicial,
        telefonoInicial: telefonoInicial,
      ),
    ),
  );

  /// Cuántos caracteres admite cada campo. Los topes del nombre y el apellido son los de la
  /// cuenta (HU-AUTH-001); los del teléfono y de la nota, sin tope de la HU, son un resguardo para
  /// que un pegado enorme no trabe el formulario (a confirmar).
  static const largoNombre = 60;
  static const largoTelefono = 20;

  @override
  ConsumerState<AltaPersonaPage> createState() => _AltaPersonaPageState();
}

class _AltaPersonaPageState extends ConsumerState<AltaPersonaPage> {
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _telefono = TextEditingController();
  final _nota = TextEditingController();

  final _focoNombre = FocusNode();
  final _focoApellido = FocusNode();
  final _focoTelefono = FocusNode();
  final _focoNota = FocusNode();

  /// Qué campos ya se tocaron: el error de un campo se muestra recién cuando se lo dejó o se intentó
  /// guardar, no mientras se escribe el primer carácter.
  var _nombreTocado = false;
  var _telefonoTocado = false;

  /// Hay un guardado en curso: no admite otro toque, no deja salir y bloquea los campos.
  var _enviando = false;

  /// La última falla al guardar (A·06); `null` si no hay.
  Failure? _falla;

  /// Los ids del alta, creados con el primer intento y repetidos en los siguientes.
  IdsAltaPersona? _ids;

  /// Se está preguntando si se descarta (un segundo toque en la ✕ no abre otro aviso).
  var _preguntando = false;

  /// Lo que valía [_hayCambios] en el último cuadro: el atrás del sistema se decide con eso.
  var _habiaCambios = false;

  /// Hay algo escrito que se perdería al salir (HU-UBI-011: el alta de persona pregunta como las
  /// notas, #679). Los espacios solos no cuentan.
  bool get _hayCambios =>
      [_nombre, _apellido, _telefono, _nota].any((c) => c.text.trim().isNotEmpty);

  void _alCambiarElTexto() {
    final hay = _hayCambios;
    if (hay != _habiaCambios && mounted) setState(() => _habiaCambios = hay);
  }

  /// La ✕ y el atrás del sistema: sin nada escrito cierran directo; con texto sin guardar preguntan
  /// «¿Descartar lo que escribiste?» (#679).
  Future<void> _salir() async {
    if (_enviando || _preguntando) return;
    if (!_hayCambios) {
      Navigator.of(context).pop();
      return;
    }
    _preguntando = true;
    bool descartar;
    try {
      descartar = await confirmarDescartarLoEscrito(context);
    } finally {
      _preguntando = false;
    }
    if (!mounted || !descartar || _enviando) return;
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _nombre.text = widget.nombreInicial ?? '';
    _apellido.text = widget.apellidoInicial ?? '';
    _telefono.text = widget.telefonoInicial ?? '';
    _habiaCambios = _hayCambios;
    for (final c in [_nombre, _apellido, _telefono, _nota]) {
      c.addListener(_alCambiarElTexto);
    }
    _focoNombre.addListener(() {
      if (!_focoNombre.hasFocus && !_nombreTocado) setState(() => _nombreTocado = true);
    });
    _focoTelefono.addListener(() {
      if (!_focoTelefono.hasFocus && !_telefonoTocado) setState(() => _telefonoTocado = true);
    });
  }

  @override
  void dispose() {
    for (final c in [_nombre, _apellido, _telefono, _nota]) {
      c.dispose();
    }
    for (final f in [_focoNombre, _focoApellido, _focoTelefono, _focoNota]) {
      f.dispose();
    }
    super.dispose();
  }

  ProblemaNombre? get _problemaNombre => ValidadorPersona.problemaNombre(_nombre.text);
  ProblemaTelefono? get _problemaTelefono => ValidadorPersona.problemaTelefono(_telefono.text);
  bool get _sirve => _problemaNombre == null && _problemaTelefono == null;

  String? get _errorNombre {
    final problema = _problemaNombre;
    return _nombreTocado && problema != null ? ValidadorPersona.mensajeNombre(problema) : null;
  }

  String? get _errorTelefono {
    final problema = _problemaTelefono;
    return _telefonoTocado && problema != null ? ValidadorPersona.mensajeTelefono(problema) : null;
  }

  void _anunciar(String mensaje) {
    if (!mounted) return;
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), mensaje, Directionality.of(context)),
    );
  }

  Future<void> _guardar() async {
    // El primer renglón de la defensa contra el doble toque: la bandera se levanta antes de cualquier
    // `await`, así que el segundo toque ya la ve.
    if (_enviando) return;
    if (!_sirve) {
      setState(() {
        _nombreTocado = true;
        _telefonoTocado = true;
      });
      final enNombre = _problemaNombre != null;
      (enNombre ? _focoNombre : _focoTelefono).requestFocus();
      final problema = _problemaNombre;
      _anunciar(
        problema != null
            ? ValidadorPersona.mensajeNombre(problema)
            : ValidadorPersona.mensajeTelefono(_problemaTelefono!),
      );
      return;
    }
    setState(() {
      _enviando = true;
      _falla = null;
    });
    Failure? falla;
    AltaDePersona? guardada;
    try {
      final casoDeUso = ref.read(registrarPersonaUseCaseProvider);
      final ids = _ids ??= casoDeUso.nuevosIds();
      final resultado = await casoDeUso(
        RegistrarPersonaParams(
          ids: ids,
          espacioId: widget.espacioId,
          colportorId: widget.colportorId,
          nombre: _nombre.text,
          apellido: _apellido.text,
          telefono: _telefono.text,
          nota: _nota.text,
        ),
      );
      resultado.fold((f) => falla = f, (p) => guardada = (persona: p, vinculoId: ids.vinculo));
    } on Object catch (e) {
      // Nada de `e` al mensaje: puede traer lo escrito (convenciones §7.5).
      falla = FailureInesperado(causa: e.runtimeType.toString());
    }
    if (!mounted) return;
    final exito = guardada;
    if (exito != null) {
      Navigator.of(context).pop(exito);
      return;
    }
    setState(() {
      _enviando = false;
      _falla = falla;
    });
  }

  String get _textoFalla {
    final f = _falla;
    if (f is FailureValidacion && f.campos.containsKey('espacio')) return f.campos['espacio']!;
    return TextosPersonas.noPudimosGuardar;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contexto = ref.watch(contextoEspacioProvider(widget.espacioId)).asData?.value;
    final donde = contexto == null
        ? null
        : FormatoPersonas.dondeEstaElEspacio(contexto.espacio, contexto.ubicacion);
    final conFalla = _falla != null;

    return PopScope(
      // Mientras se guarda no se sale (el resultado se perdería) y con texto sin guardar se pregunta.
      canPop: !_enviando && !_hayCambios,
      onPopInvokedWithResult: (salio, _) {
        if (!salio && !_enviando) unawaited(_salir());
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: IconButton(
                    tooltip: TextosPersonas.cerrar,
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: _enviando ? null : () => unawaited(_salir()),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        TextosPersonas.altaRotulo,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          letterSpacing: 1.6,
                          color: context.colores.grisFuerte,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Semantics(
                        header: true,
                        child: Text(
                          TextosPersonas.altaTitulo,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      if (widget.ayuda != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          widget.ayuda!,
                          key: ClavesAltaPersona.ayuda,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      if (donde != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          donde,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.extension<ColoresColportaje>()?.gris,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      AvisoPrivacidadPersona(colportorId: widget.colportorId),
                      const SizedBox(height: 20),
                      CampoPersona(
                        etiqueta: TextosPersonas.etiquetaNombre,
                        sugerencia: TextosPersonas.sugerenciaNombre,
                        controlador: _nombre,
                        foco: _focoNombre,
                        error: _errorNombre,
                        obligatorio: true,
                        bloqueado: _enviando,
                        limite: AltaPersonaPage.largoNombre,
                        capitalizacion: TextCapitalization.words,
                        accion: TextInputAction.next,
                        alCambiar: (_) => setState(() {}),
                        alEnviar: _focoApellido.requestFocus,
                      ),
                      const SizedBox(height: 16),
                      CampoPersona(
                        etiqueta: TextosPersonas.etiquetaApellido,
                        sugerencia: TextosPersonas.sugerenciaApellido,
                        controlador: _apellido,
                        foco: _focoApellido,
                        bloqueado: _enviando,
                        limite: AltaPersonaPage.largoNombre,
                        capitalizacion: TextCapitalization.words,
                        accion: TextInputAction.next,
                        alEnviar: _focoTelefono.requestFocus,
                      ),
                      const SizedBox(height: 16),
                      CampoPersona(
                        etiqueta: TextosPersonas.etiquetaTelefono,
                        sugerencia: TextosPersonas.sugerenciaTelefono,
                        controlador: _telefono,
                        foco: _focoTelefono,
                        error: _errorTelefono,
                        bloqueado: _enviando,
                        limite: AltaPersonaPage.largoTelefono,
                        teclado: TextInputType.phone,
                        accion: TextInputAction.next,
                        alCambiar: (_) => setState(() {}),
                        alEnviar: _focoNota.requestFocus,
                      ),
                      const SizedBox(height: 16),
                      CampoPersona(
                        etiqueta: TextosPersonas.etiquetaNota,
                        sugerencia: TextosPersonas.sugerenciaNota,
                        controlador: _nota,
                        foco: _focoNota,
                        bloqueado: _enviando,
                        capitalizacion: TextCapitalization.sentences,
                        teclado: TextInputType.multiline,
                        accion: TextInputAction.newline,
                        renglones: 3,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (conFalla) ...[
                      AvisoAlta(color: context.colores.error, glyph: '!', texto: _textoFalla),
                      const SizedBox(height: 12),
                    ],
                    BotonAccionPersona(
                      etiqueta: conFalla ? TextosPersonas.reintentar : TextosPersonas.guardar,
                      aspectoApagado: !_sirve,
                      enviando: _enviando,
                      alTocar: _guardar,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Las claves del alta de persona, para los tests.
abstract final class ClavesAltaPersona {
  static const ayuda = Key('alta_persona_ayuda');
}
