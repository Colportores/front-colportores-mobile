import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../agenda/domain/entities/tipo_agenda.dart';
import '../../../agenda/presentation/flujo_agendar_visita.dart';
import '../../../auth/presentation/widgets/aviso_modulo_bloqueado.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../../ventas/presentation/widgets/fila_sumar_un_libro.dart';
import '../../domain/entities/estado_ubicacion_alternativa.dart';
import '../../domain/entities/ficha_de_persona.dart';
import '../../domain/entities/ubicacion.dart';
import '../../domain/services/filtro_de_historial.dart';
import '../../domain/usecases/ficha_persona_use_cases.dart';
import '../../domain/usecases/restaurar_espacio_use_case.dart';
import '../../domain/usecases/ubicacion_alternativa_use_cases.dart';
import '../formato_espacios.dart';
import '../formato_ubicaciones.dart';
import '../providers/baja_persona_providers.dart';
import '../providers/espacios_providers.dart';
import '../providers/ficha_persona_providers.dart';
import '../providers/hoja_casa_providers.dart';
import '../providers/personas_providers.dart';
import '../providers/ubicacion_alternativa_providers.dart';
import '../textos_baja_persona.dart';
import '../textos_ficha_persona.dart';
import '../textos_notas.dart';
import '../textos_personas.dart';
import '../textos_ubicacion_alternativa.dart';
import '../widgets/hoja_baja_persona.dart';
import '../widgets/hoja_quitar_alternativa.dart';
import '../widgets/piezas_alta.dart';
import '../widgets/piezas_ficha_persona.dart';
import '../widgets/piezas_notas.dart';
import '../widgets/piezas_ubicacion_alternativa.dart';
import '../widgets/proxima_visita_de_la_ficha.dart';
import 'elegir_ubicacion_alternativa_page.dart';
import 'nota_persona_form_page.dart';
import 'notas_de_persona_page.dart';

/// La ficha de una persona (HU-UBI-009, vista 32B): su teléfono (enmascarado hasta tocar «Ver», con
/// «Llamar»), lo que compró, recibió y pagó, la última nota y el historial por fecha. Se abre desde la
/// pestaña Personas de la hoja de la casa, con la persona y el espacio ya resueltos, y al terminar
/// vuelve a ella.
///
/// - Cargando (32B·06), error al leer con «Reintentar» (32B·07) y sin historial (32B·05) son estados
///   propios. Sin conexión es igual que con: todo es local.
/// - **Solo lectura** con la persona de baja (32B·04, «Reactivar») o su depto de baja (32B·08,
///   «Reactivar el depto»; decisión de Cristian del 23/10): se ve todo el historial y las notas, y no se
///   agrega ni se cambia nada. «Llamar» no escribe nada, así que sigue.
/// - El teléfono se vuelve a ocultar al salir: no se guarda.
/// - Más de 100 movimientos: se muestran de a 100 con «Ver más».
/// - «MOSTRAR» (32B·03) filtra el historial por estado: «Todo», «Con saldo» o «Entrega pendiente». No
///   se guarda: al reentrar vuelve a «Todo».
/// - «PRÓXIMA VISITA» (23A·05) muestra la visita agendada que viene y ofrece «+ Agendar»: abre «Agendar
///   visita» con la casa y la persona puestas y, al guardar, vuelve acá con la tarjeta.
/// - Bajo la cuenta, las acciones rápidas de HU-VEN-005 (32B·01): «+ Agendar cobranza» abre «Agendar
///   visita» de cobranza con la casa y la persona puestas, y «Registrar entrega» abre la pantalla de
///   entregas pendientes (`registrarEntregaDesdeLaFichaProvider`; sin destino no se dibuja). No están
///   con la persona de baja o el depto de baja (32B·04 y 32B·08), ni en la ficha vacía (32B·05) ni
///   sin ventas. Con una de las dos abriéndose, la otra queda apagada.
/// - La tarjeta de una entrega pendiente del historial ofrece «Entregar» (32B·01): el mismo destino, ya en
///   la venta de esa tarjeta. Sin destino o en solo lectura no se ofrece.
/// - Al final, «COBRANZA» (vista 22A, HU-UBI-013): dónde se le cobra. Sin alternativa ofrece «Elegir»
///   (22A·01, el selector 22A·02 a 22A·05); con ella dice «SE COBRA ACÁ» con «Quitar» (22A·06, 22A·07);
///   dada de baja avisa y pide elegir otra (22A·08); si no se pudo guardar, avisa con «Reintentar»
///   (22A·09). Todo es local: sin conexión funciona igual (22A·10). La persona o el depto de baja
///   (32B·04 y 32B·08) la ven, pero no la cambian.
class FichaPersonaPage extends ConsumerStatefulWidget {
  const FichaPersonaPage({
    super.key,
    required this.personaId,
    required this.espacioId,
    required this.colportorId,
    this.nombre,
    this.nombreCompleto,
  });

  final String personaId;

  /// El espacio desde el que se abrió (en un edificio, el depto).
  final String espacioId;

  /// UUID del usuario con la sesión iniciada (`created_by` de las notas nuevas).
  final String colportorId;

  /// El nombre de pila que quien la abre ya tenía (la fila de la pestaña Personas): mientras la ficha
  /// no se leyó dice «Cargando la ficha de María» y, si no se puede leer, 32B·07 («No pudimos leer los
  /// datos de María en tu teléfono.»). `null` = «de la persona».
  final String? nombre;

  /// El nombre que la fila mostraba («María Fernández»): es el título de 32B·06 y 32B·07 mientras la
  /// ficha no se leyó (el canvas lo dibuja arriba, a 26 pt). `null` = sin título.
  final String? nombreCompleto;

  /// De a cuántos movimientos se muestra el historial.
  static const pagina = 100;

  static Future<void> abrir(
    BuildContext context, {
    required String personaId,
    required String espacioId,
    required String colportorId,
    String? nombre,
    String? nombreCompleto,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => FichaPersonaPage(
        personaId: personaId,
        espacioId: espacioId,
        colportorId: colportorId,
        nombre: nombre,
        nombreCompleto: nombreCompleto,
      ),
    ),
  );

  @override
  ConsumerState<FichaPersonaPage> createState() => _FichaPersonaPageState();
}

enum _OpcionDelMenu { editar, baja }

class _FichaPersonaPageState extends ConsumerState<FichaPersonaPage> {
  /// «Ver» (32B·02): el teléfono entero hasta salir de la ficha. No se guarda.
  var _telefonoVisible = false;

  /// Cuántos movimientos se muestran.
  var _mostrar = FichaPersonaPage.pagina;

  /// El filtro por estado del historial (32B·03).
  var _filtro = FiltroDeHistorial.todo;

  /// Ya se está abriendo algo (el marcador, las notas, la baja, la edición): un segundo toque no abre
  /// otra cosa encima.
  var _abriendo = false;

  var _reactivandoPersona = false;
  var _reactivandoDepto = false;

  /// Se está escribiendo la ubicación alternativa (22A·02 → 22A·06): la tarjeta dice «Guardando…».
  var _guardandoAlternativa = false;

  /// Por qué no se pudo guardar la alternativa (22A·09) y, si tiene sentido repetirlo, cuál era la
  /// ubicación elegida. Se limpia al guardar, al quitar o al elegir otra.
  ({String texto, Ubicacion? reintentar, String nombre})? _fallaAlternativa;

  ClaveDeFicha get _clave => (personaId: widget.personaId, espacioId: widget.espacioId);

  ClaveAlternativa get _claveAlternativa =>
      (personaId: widget.personaId, espacioId: widget.espacioId);

  void _reintentar() => ref.invalidate(fichaDePersonaProvider(_clave));

  void _avisar(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: MediaQuery.accessibleNavigationOf(context),
          behavior: SnackBarBehavior.floating,
          backgroundColor: context.colores.avisoOscuro,
          content: Text(texto, style: TextStyle(color: context.colores.sobreAvisoOscuro)),
        ),
      );
  }

  /// Corre [accion] si no hay otra cosa abriéndose. El guard se suelta pase lo que pase.
  Future<void> _unaAlaVez(Future<void> Function() accion) async {
    if (_abriendo) return;
    setState(() => _abriendo = true);
    try {
      await accion();
    } on Object {
      if (mounted) _avisar(TextosFicha.noPudimosAbrir);
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  Future<void> _llamar(FichaDePersona ficha) => _unaAlaVez(() async {
    final resultado = await ref.read(llamarAPersonaUseCaseProvider)(
      personaId: ficha.persona.id,
      telefono: ficha.persona.telefono,
    );
    if (!mounted) return;
    if (resultado == ResultadoDeLlamada.noSePudoAbrir) {
      _avisar(TextosFicha.noPudimosAbrirElTelefono);
    }
  });

  Future<void> _nuevaNota() => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    // Un aviso viejo taparía el botón de abajo del formulario.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final guardada = await NotaPersonaFormPage.abrir(
      context,
      personaId: widget.personaId,
      colportorId: widget.colportorId,
    );
    if (!mounted || guardada == null) return;
    mostrarAvisoDeNota(
      ScaffoldMessenger.of(context),
      mediaQuery: MediaQuery.of(context),
      texto: TextosNotas.guardada,
    );
  });

  Future<void> _verNotas() => _unaAlaVez(
    () => NotasDePersonaPage.abrir(
      context,
      personaId: widget.personaId,
      colportorId: widget.colportorId,
    ),
  );

  Future<void> _editar() => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    final editar = ref.read(editarPersonaDesdeLaFichaProvider);
    if (editar == null) return;
    await editar((personaId: widget.personaId, espacioId: widget.espacioId));
  });

  /// «Agendar visita» con la casa y la persona ya puestas, del [tipo] que se pida. Al guardar vuelve acá
  /// con el aviso «Agendada…».
  Future<void> _abrirAgenda({TipoAgenda? tipo}) => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    // El vínculo de la persona con este depto: la agenda cuelga de él.
    final personas = await ref
        .read(personaRepositoryProvider)
        .observarDelEspacio(widget.espacioId)
        .first;
    final vinculo = personas.where((p) => p.persona.id == widget.personaId).firstOrNull?.vinculo;
    if (!mounted) return;
    if (vinculo == null || widget.colportorId.trim().isEmpty) {
      _avisar(TextosFicha.noPudimosAbrir);
      return;
    }
    await FlujoAgendarVisita.abrir(
      context,
      espacioId: widget.espacioId,
      espacioPersonaId: vinculo.id,
      colportorId: widget.colportorId,
      tipo: tipo ?? TipoAgenda.entrevista,
    );
  });

  /// «+ Agendar» de «PRÓXIMA VISITA» (23A·05): «Agendar visita» con la casa y la persona ya puestas.
  Future<void> _agendar() => _abrirAgenda();

  /// «+ Agendar cobranza» (32B·01, HU-VEN-005): «Agendar visita» de cobranza con la casa y la persona ya
  /// puestas.
  Future<void> _agendarCobranza() => _abrirAgenda(tipo: TipoAgenda.cobranza);

  /// «Registrar entrega» (32B·01, HU-VEN-005): la pantalla de entregas pendientes de esta persona. Al
  /// volver, la ficha, que lee en vivo, ya muestra lo entregado.
  Future<void> _registrarEntrega() => _unaAlaVez(() async {
    final destino = ref.read(registrarEntregaDesdeLaFichaProvider);
    if (destino == null) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    await destino((
      personaId: widget.personaId,
      espacioId: widget.espacioId,
      ventaId: null,
      fechaPrevista: null,
    ));
  });

  /// «Entregar» en la tarjeta de una entrega pendiente (32B·01, HU-VEN-005): el mismo destino que
  /// «Registrar entrega», ya en la venta de esa tarjeta. Sin la venta (no se conoce) llega sin ella y el
  /// destino pregunta «¿Qué venta?».
  Future<void> _entregarPendiente(EntregaEnFicha entrega) => _unaAlaVez(() async {
    final destino = ref.read(registrarEntregaDesdeLaFichaProvider);
    if (destino == null) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    await destino((
      personaId: widget.personaId,
      espacioId: widget.espacioId,
      ventaId: entrega.ventaId,
      // La fecha de la tarjeta: si la venta tiene dos entregas (una por cita), se abre esta.
      fechaPrevista: entrega.pendiente ? entrega.fecha : null,
    ));
  });

  /// Un cobro del historial: el detalle del cobro (vista 30 B). Al volver, la ficha ya se actualizó sola
  /// (lee de la base).
  Future<void> _verElCobro(String cobranzaId) => _unaAlaVez(() async {
    final ver = ref.read(verCobroDesdeLaFichaProvider);
    if (ver == null) return;
    await ver(cobranzaId);
  });

  Future<void> _darDeBaja(FichaDePersona ficha) => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    await mostrarHojaBajaPersona(context, persona: ficha.persona);
  });

  /// Tocar una venta del historial abre su devolución (vista 31, HU-VEN-004). Al volver, la ficha, que
  /// lee en vivo, ya muestra el saldo nuevo.
  Future<void> _devolver(String ventaId) => _unaAlaVez(() async {
    final destino = ref.read(devolverVentaDesdeLaFichaProvider);
    if (destino == null) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    await destino((ventaId: ventaId, personaId: widget.personaId, espacioId: widget.espacioId));
  });

  /// «Sumar un libro» (42B·09A, «Venta crece»): el libro nuevo va a la venta abierta de la persona,
  /// sin otro talonario. Al volver, la ficha, que lee en vivo, ya muestra el total y el saldo nuevos.
  Future<void> _sumarUnLibro(FichaDePersona ficha) => _unaAlaVez(() async {
    final destino = ref.read(sumarUnLibroDesdeLaCasaProvider);
    final lugar = ficha.lugar;
    if (destino == null || lugar == null) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    await destino((
      ubicacionId: lugar.ubicacion.id,
      espacioId: widget.espacioId,
      personaId: widget.personaId,
    ));
  });

  Future<void> _registrarVisita(FichaDePersona ficha) => _unaAlaVez(() async {
    final destino = ref.read(registrarVisitaDesdeLaCasaProvider);
    final lugar = ficha.lugar;
    if (destino == null || lugar == null) return;
    await destino((ubicacionId: lugar.ubicacion.id, espacioId: widget.espacioId, agendaId: null));
  });

  /// «Elegir» (22A·01) y «Elegir otra» (22A·08): abre el selector y, con la ubicación elegida, la guarda.
  /// Un solo flujo a la vez: mientras el selector o la escritura siguen, nada más se abre.
  Future<void> _elegirAlternativa() => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    final ficha = ref.read(fichaDePersonaProvider(_clave)).asData?.value;
    if (ficha == null || widget.colportorId.trim().isEmpty) {
      _avisar(TextosFicha.noPudimosAbrir);
      return;
    }
    // Un aviso viejo taparía el botón de abajo del selector.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final vigente = switch (ref.read(ubicacionAlternativaProvider(_claveAlternativa)).value) {
      UbicacionAlternativaVigente(:final ubicacion) => ubicacion.id,
      _ => null,
    };
    final elegida = await ElegirUbicacionAlternativaPage.abrir(
      context,
      colportorId: widget.colportorId,
      espacioId: widget.espacioId,
      ubicacionActualId: vigente,
    );
    if (!mounted || elegida == null) return;
    await _guardarAlternativa(elegida, FormatoBajaPersona.nombreDePila(ficha.persona));
  });

  /// «Reintentar» (22A·09): vuelve a guardar la misma ubicación.
  Future<void> _reintentarAlternativa(Ubicacion ubicacion, String nombre) => _unaAlaVez(() async {
    if (frenaPorCuentaRestringida(context, ref)) return;
    await _guardarAlternativa(ubicacion, nombre);
  });

  /// Escribe la alternativa. Pase lo que pase, «Guardando…» se suelta: si falla, el aviso rojo y la
  /// tarjeta vuelve a ofrecer «Elegir»; si sale, el aviso de que quedó (o de que quedó en el teléfono,
  /// sin conexión).
  Future<void> _guardarAlternativa(Ubicacion ubicacion, String nombre) async {
    setState(() {
      _guardandoAlternativa = true;
      _fallaAlternativa = null;
    });
    Failure? falla;
    var guardada = false;
    try {
      final r = await ref.read(establecerUbicacionAlternativaUseCaseProvider)(
        EstablecerUbicacionAlternativaParams(
          personaId: widget.personaId,
          espacioId: widget.espacioId,
          ubicacionId: ubicacion.id,
          colportorId: widget.colportorId,
        ),
      );
      r.fold((f) => falla = f, (_) => guardada = true);
    } on Object catch (causa) {
      falla = FailureInesperado(causa: causa.runtimeType.toString());
    } finally {
      if (mounted) setState(() => _guardandoAlternativa = false);
    }
    if (!mounted) return;
    if (guardada) {
      final sinConexion = await _sinConexion();
      if (!mounted) return;
      _avisar(
        sinConexion
            ? TextosUbicacionAlternativa.guardadoEnElTelefono
            : TextosUbicacionAlternativa.vinculada(nombre, FormatoUbicaciones.titulo(ubicacion)),
      );
      return;
    }
    // Una validación dice ella misma qué pasó («Esa ubicación ya no está en tu teléfono. Elegí otra.») y
    // repetir lo mismo no sirve: se vuelve a elegir. Cualquier otra falla es el aviso del canvas.
    final explicada = switch (falla) {
      FailureValidacion(:final campos) when campos.isNotEmpty => campos.values.first,
      _ => null,
    };
    setState(
      () => _fallaAlternativa = (
        texto: explicada ?? TextosUbicacionAlternativa.noPudimosGuardar,
        reintentar: explicada == null ? ubicacion : null,
        nombre: nombre,
      ),
    );
  }

  /// Sin conexión (22A·10): el vínculo igual quedó en el teléfono y sube al volver la red. Si no se
  /// puede saber, no se afirma nada.
  Future<bool> _sinConexion() async {
    try {
      return await ref.read(monitorConectividadProvider).actual() == TipoConexion.sinConexion;
    } on Object {
      return false;
    }
  }

  /// «Quitar» (22A·06): la hoja de confirmación (22A·07); al quitarse, la ficha, que lee en vivo, vuelve
  /// a ofrecer «Elegir».
  Future<void> _quitarAlternativa(FichaDePersona ficha, EstadoUbicacionAlternativa estado) =>
      _unaAlaVez(() async {
        if (frenaPorCuentaRestringida(context, ref)) return;
        final nombre = FormatoBajaPersona.nombreDePila(ficha.persona);
        final ubicacion = switch (estado) {
          UbicacionAlternativaVigente(:final ubicacion) => ubicacion,
          UbicacionAlternativaDeBaja(:final ubicacion) => ubicacion,
          _ => null,
        };
        final lugar = ficha.lugar;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        final quitada = await mostrarHojaQuitarAlternativa(
          context,
          personaId: widget.personaId,
          espacioId: widget.espacioId,
          nombre: nombre,
          titulo: ubicacion == null
              ? TextosUbicacionAlternativa.quitarTituloSinNombre
              : TextosUbicacionAlternativa.quitarTitulo(FormatoUbicaciones.titulo(ubicacion)),
          cuerpo: TextosUbicacionAlternativa.quitarCuerpo(
            nombre,
            lugar == null
                ? null
                : FormatoPersonas.dondeEstaElEspacio(lugar.espacio, lugar.ubicacion),
          ),
        );
        if (quitada != true || !mounted) return;
        setState(() => _fallaAlternativa = null);
        _avisar(TextosUbicacionAlternativa.quitada(nombre));
      });

  /// «COBRANZA» (22A): dónde se le cobra a la persona, al día.
  Widget _seccionCobranza(FichaDePersona ficha) {
    final lectura = ref.watch(ubicacionAlternativaProvider(_claveAlternativa));
    final falla = _fallaAlternativa;
    final reintentar = falla?.reintentar;
    return SeccionCobranzaAlternativa(
      nombre: FormatoBajaPersona.nombreDePila(ficha.persona),
      lectura: lectura,
      soloLectura: ficha.soloLectura,
      guardando: _guardandoAlternativa,
      alElegir: _abriendo || _guardandoAlternativa ? null : () => unawaited(_elegirAlternativa()),
      alQuitar: () {
        final estado = lectura.value;
        if (estado == null || _abriendo || _guardandoAlternativa) return;
        unawaited(_quitarAlternativa(ficha, estado));
      },
      alReintentarLectura: () => ref.invalidate(ubicacionAlternativaProvider(_claveAlternativa)),
      falla: falla == null
          ? null
          : FallaAlternativa(
              texto: falla.texto,
              reintentar: reintentar == null || _abriendo
                  ? null
                  : () => unawaited(_reintentarAlternativa(reintentar, falla.nombre)),
            ),
    );
  }

  /// «Reactivar» (32B·04): la persona vuelve a estar activa y la ficha, que lee en vivo, deja de ser de
  /// solo lectura. Si falla, el botón vuelve a quedar tocable y el aviso dice qué hacer.
  Future<void> _reactivarPersona(FichaDePersona ficha) async {
    if (_reactivandoPersona) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    final nombre = FormatoBajaPersona.nombreDePila(ficha.persona);
    setState(() => _reactivandoPersona = true);
    var salio = false;
    try {
      final r = await ref.read(reactivarPersonaUseCaseProvider)(ficha.persona.id);
      r.fold((falla) {
        if (mounted) {
          _avisar(mensajeDeFallaDePersona(falla, TextosFicha.noPudimosReactivar(nombre)));
        }
      }, (_) => salio = true);
    } on Object {
      if (mounted) _avisar(TextosFicha.noPudimosReactivar(nombre));
    } finally {
      if (mounted) setState(() => _reactivandoPersona = false);
    }
    if (salio && mounted) _avisar(TextosBajaPersona.activaDeNuevo(nombre));
  }

  /// «Reactivar el depto» (32B·08): el depto vuelve con todo lo suyo y la ficha deja de ser de solo
  /// lectura. Los mismos avisos que al reactivarlo desde la hoja de la ubicación.
  Future<void> _reactivarDepto(FichaDePersona ficha) async {
    final lugar = ficha.lugar;
    if (_reactivandoDepto || lugar == null) return;
    if (frenaPorCuentaRestringida(context, ref)) return;
    setState(() => _reactivandoDepto = true);
    Failure? falla;
    var salio = false;
    try {
      final r = await ref.read(restaurarEspacioUseCaseProvider)(
        RestaurarEspacioParams(id: lugar.espacio.id),
      );
      falla = r.fold<Failure?>((f) => f, (_) => null);
      salio = r.isRight();
    } on Object catch (causa) {
      falla = FailureInesperado(causa: causa);
    } finally {
      if (mounted) setState(() => _reactivandoDepto = false);
    }
    if (!mounted) return;
    if (salio) {
      _avisar(TextosEspacios.reactivado(lugar.espacio, lugar.ubicacion.tipo));
      return;
    }
    _avisar(switch (falla) {
      FailureValidacion(:final campos) when campos.containsKey('numeroDepto') =>
        TextosEspacios.reactivarRepetido(lugar.espacio, lugar.ubicacion.tipo),
      FailureValidacion(:final campos) when campos.containsKey('ubicacionId') =>
        TextosEspacios.ubicacionDeBaja,
      _ => TextosEspacios.noPudimosReactivar,
    });
  }

  @override
  Widget build(BuildContext context) {
    final lectura = ref.watch(fichaDePersonaProvider(_clave));
    final ficha = lectura.asData?.value;
    final ahora = ref.watch(relojPersonaProvider)();
    final editar = ref.watch(editarPersonaDesdeLaFichaProvider);
    final verCobro = ref.watch(verCobroDesdeLaFichaProvider);

    final Widget cuerpo;
    if (lectura.hasError && ficha == null) {
      cuerpo = _Mensaje(
        clave: ClavesFicha.error,
        texto: TextosFicha.noPudimosLeer(widget.nombre),
        titulo: widget.nombreCompleto,
        alReintentar: _reintentar,
      );
    } else if (lectura.hasValue && ficha == null) {
      cuerpo = const _Mensaje(texto: TextosFicha.personaNoEncontrada);
    } else if (ficha == null) {
      cuerpo = SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_tituloSinLeer(widget.nombreCompleto) case final titulo?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: _TituloDeLaPersona(titulo),
              ),
            CargandoFicha(nombre: widget.nombre),
          ],
        ),
      );
    } else {
      cuerpo = _CuerpoDeLaFicha(
        ficha: ficha,
        colportorId: widget.colportorId,
        ahora: ahora,
        telefonoVisible: _telefonoVisible,
        mostrar: _mostrar,
        filtro: _filtro,
        reactivandoPersona: _reactivandoPersona,
        reactivandoDepto: _reactivandoDepto,
        puedeRegistrarVisita: ref.watch(registrarVisitaDesdeLaCasaProvider) != null,
        alVerTelefono: () => setState(() => _telefonoVisible = true),
        alLlamar: _abriendo ? null : () => _llamar(ficha),
        alAgregarTelefono: editar == null || ficha.soloLectura ? null : _editar,
        alNuevaNota: _nuevaNota,
        alVerNotas: _verNotas,
        alVerMas: () => setState(() => _mostrar += FichaPersonaPage.pagina),
        alElegirFiltro: (f) => setState(() {
          _filtro = f;
          _mostrar = FichaPersonaPage.pagina;
        }),
        alDevolver: ref.watch(devolverVentaDesdeLaFichaProvider) == null || ficha.soloLectura
            ? null
            : _devolver,
        alRegistrarVisita: () => _registrarVisita(ficha),
        alAgendar: _abriendo ? null : _agendar,
        alSumarUnLibro: ref.watch(sumarUnLibroDesdeLaCasaProvider) == null
            ? null
            : () => _sumarUnLibro(ficha),
        conEntrega: ref.watch(registrarEntregaDesdeLaFichaProvider) != null,
        ocupado: _abriendo,
        alAgendarCobranza: _agendarCobranza,
        alRegistrarEntrega: _registrarEntrega,
        alEntregar: _entregarPendiente,
        alReactivarPersona: () => _reactivarPersona(ficha),
        alReactivarDepto: () => _reactivarDepto(ficha),
        seccionCobranza: _seccionCobranza(ficha),
        alVerElCobro: verCobro == null ? null : (id) => unawaited(_verElCobro(id)),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Cabecera(
              alVolver: () => Navigator.of(context).maybePop(),
              // Sin la ficha, o en solo lectura, no hay nada que cambiar desde acá.
              alElegir: ficha == null || ficha.soloLectura ? null : _elegir,
              conEditar: editar != null,
              ficha: ficha,
            ),
            Expanded(child: cuerpo),
          ],
        ),
      ),
    );
  }

  void _elegir(_OpcionDelMenu opcion) {
    final ficha = ref.read(fichaDePersonaProvider(_clave)).asData?.value;
    if (ficha == null) return;
    switch (opcion) {
      case _OpcionDelMenu.editar:
        unawaited(_editar());
      case _OpcionDelMenu.baja:
        unawaited(_darDeBaja(ficha));
    }
  }
}

/// La fila de arriba: atrás, «PERSONA» y el menú «⋯».
class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.alVolver,
    required this.alElegir,
    required this.conEditar,
    required this.ficha,
  });

  final VoidCallback alVolver;

  /// `null`: sin menú (todavía no hay ficha, o es de solo lectura).
  final ValueChanged<_OpcionDelMenu>? alElegir;
  final bool conEditar;
  final FichaDePersona? ficha;

  @override
  Widget build(BuildContext context) {
    final navy = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 6, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: TextosFicha.volver,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: alVolver,
            icon: const Icon(Icons.chevron_left, size: 28),
          ),
          Expanded(
            child: Text(
              TextosFicha.rotulo,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                letterSpacing: 2,
                fontWeight: FontWeight.w500,
                color: navy,
              ),
            ),
          ),
          if (alElegir != null)
            PopupMenuButton<_OpcionDelMenu>(
              key: ClavesFicha.menu,
              tooltip: TextosFicha.masOpciones,
              icon: const Icon(Icons.more_horiz),
              iconSize: 28,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onSelected: alElegir,
              itemBuilder: (_) => [
                if (conEditar)
                  const PopupMenuItem(
                    key: ClavesFicha.opcionEditar,
                    value: _OpcionDelMenu.editar,
                    child: Text(TextosFicha.editarPersona),
                  ),
                const PopupMenuItem(
                  key: ClavesFicha.opcionBaja,
                  value: _OpcionDelMenu.baja,
                  child: Text(TextosFicha.darDeBaja),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Un estado que no es la ficha (error al leer, persona que no está): el mensaje, centrado y
/// desplazable.
class _Mensaje extends StatelessWidget {
  const _Mensaje({required this.texto, this.titulo, this.alReintentar, this.clave});

  final String texto;

  /// El nombre de la persona, arriba del mensaje (32B·07); `null` = sin título.
  final String? titulo;
  final VoidCallback? alReintentar;
  final Key? clave;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      key: clave,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (_tituloSinLeer(titulo) case final t?) _TituloDeLaPersona(t),
          if (alReintentar == null)
            // Región viva: «La persona ya no está…» se anuncia al lector cuando la pantalla la muestra
            // (QA #141).
            Semantics(
              liveRegion: true,
              child: Text(texto, style: Theme.of(context).textTheme.bodyLarge),
            )
          else
            AvisoAlta(
              color: context.colores.error,
              glyph: '!',
              texto: texto,
              acciones: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: alReintentar,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: context.colores.azul,
                  ),
                  child: const Text(TextosFicha.reintentar),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// El título que se puede dibujar sin haber leído la ficha: el nombre que pasó quien la abrió, o `null`.
String? _tituloSinLeer(String? nombreCompleto) {
  final titulo = nombreCompleto?.trim() ?? '';
  return titulo.isEmpty ? null : titulo;
}

/// El nombre de la persona como título (32B·06 y 32B·07, antes de leer la ficha): el mismo estilo que el
/// de la ficha leída.
class _TituloDeLaPersona extends StatelessWidget {
  const _TituloDeLaPersona(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(texto, style: Theme.of(context).textTheme.headlineMedium),
    );
  }
}

class _CuerpoDeLaFicha extends StatelessWidget {
  const _CuerpoDeLaFicha({
    required this.ficha,
    required this.colportorId,
    required this.ahora,
    required this.telefonoVisible,
    required this.mostrar,
    required this.filtro,
    required this.reactivandoPersona,
    required this.reactivandoDepto,
    required this.puedeRegistrarVisita,
    required this.alVerTelefono,
    required this.alLlamar,
    required this.alAgregarTelefono,
    required this.alNuevaNota,
    required this.alVerNotas,
    required this.alVerMas,
    required this.alElegirFiltro,
    required this.alDevolver,
    required this.alRegistrarVisita,
    required this.alAgendar,
    required this.alSumarUnLibro,
    required this.conEntrega,
    required this.ocupado,
    required this.alAgendarCobranza,
    required this.alRegistrarEntrega,
    required this.alEntregar,
    required this.alReactivarPersona,
    required this.alReactivarDepto,
    required this.seccionCobranza,
    this.alVerElCobro,
  });

  /// «COBRANZA» (22A): dónde se le cobra, al final de la ficha.
  final Widget seccionCobranza;

  final FichaDePersona ficha;
  final String colportorId;
  final DateTime ahora;
  final bool telefonoVisible;
  final int mostrar;
  final FiltroDeHistorial filtro;
  final bool reactivandoPersona;
  final bool reactivandoDepto;
  final bool puedeRegistrarVisita;
  final VoidCallback alVerTelefono;
  final VoidCallback? alLlamar;
  final VoidCallback? alAgregarTelefono;
  final VoidCallback alNuevaNota;
  final VoidCallback alVerNotas;
  final VoidCallback alVerMas;
  final ValueChanged<FiltroDeHistorial> alElegirFiltro;

  /// `null`: las ventas no se tocan (ficha de solo lectura, sin destino o ya abriéndose algo).
  final ValueChanged<String>? alDevolver;
  final VoidCallback alRegistrarVisita;

  /// «+ Agendar» de «PRÓXIMA VISITA» (23A·05); `null` = apagado (ya se está abriendo algo).
  final VoidCallback? alAgendar;

  /// «Sumar un libro» (42B·09A); `null` = no se ofrece (sin destino).
  final VoidCallback? alSumarUnLibro;

  /// Hay a dónde llevar «Registrar entrega»; sin destino el botón no se dibuja.
  final bool conEntrega;

  /// Ya se está abriendo algo: las acciones rápidas quedan apagadas.
  final bool ocupado;
  final VoidCallback alAgendarCobranza;

  /// «Entregar» de una entrega pendiente del historial (32B·01).
  final ValueChanged<EntregaEnFicha> alEntregar;
  final VoidCallback alRegistrarEntrega;
  final VoidCallback alReactivarPersona;
  final VoidCallback alReactivarDepto;

  /// Abre el detalle del cobro tocado del historial; `null` = sin destino.
  final ValueChanged<String>? alVerElCobro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final persona = ficha.persona;
    final nombreCompleto = FormatoPersonas.nombreCompleto(persona);
    final lugar = ficha.lugar;
    final subtitulo = lugar == null
        ? null
        : FormatoPersonas.dondeEstaElEspacio(lugar.espacio, lugar.ubicacion);
    final soloLectura = ficha.soloLectura;
    final historial = ficha.historial;
    final vacia = historial.isEmpty && ficha.resumen == null;
    final opciones = FiltroDeHistorialDeFicha.disponibles(ficha.resumen);
    // Si la opción elegida dejó de estar (la cuenta se dejó de saber), vale «Todo».
    final filtro = opciones.contains(this.filtro) ? this.filtro : FiltroDeHistorial.todo;
    final filtrado = FiltroDeHistorialDeFicha.aplicar(historial, filtro, resumen: ficha.resumen);
    final visibles = filtrado.length <= mostrar ? filtrado : filtrado.sublist(0, mostrar);
    final faltan = filtrado.length - visibles.length;
    final notas = ficha.notas;
    // 32B·05: la persona sin nada que mostrar ve solo el aviso de que todavía no hay visitas ni ventas.
    final mostrarNotas = notas.total > 0 || !vacia;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Semantics(
          header: true,
          child: Text(
            nombreCompleto.isEmpty ? TextosFicha.rotulo : nombreCompleto,
            style: theme.textTheme.headlineMedium,
          ),
        ),
        if (subtitulo != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitulo, style: theme.textTheme.bodyMedium),
          ),
        const SizedBox(height: 14),
        if (soloLectura) ...[
          _AvisoSoloLectura(
            ficha: ficha,
            ahora: ahora,
            reactivandoPersona: reactivandoPersona,
            reactivandoDepto: reactivandoDepto,
            alReactivarPersona: alReactivarPersona,
            alReactivarDepto: alReactivarDepto,
          ),
          const SizedBox(height: 10),
        ],
        TarjetaTelefono(
          telefono: persona.telefono,
          visible: telefonoVisible,
          alVer: alVerTelefono,
          alLlamar: alLlamar,
          alAgregar: alAgregarTelefono,
        ),
        if (vacia)
          FichaSinHistorial(
            nombre: FormatoBajaPersona.nombreDePila(persona),
            alRegistrarVisita: soloLectura || !puedeRegistrarVisita || lugar == null
                ? null
                : alRegistrarVisita,
          )
        else ...[
          const SizedBox(height: 8),
          // Sin ventas no hay cuenta que sumar: lo dice la HU («Sin movimientos aún»), sin inventar un $ 0.
          if (ficha.resumen case final cuenta?) ...[
            TarjetaCuenta(cuenta: cuenta),
            // 32B·01: agendar la cobranza y registrar la entrega sin salir de la ficha. Con la persona o
            // el depto de baja (32B·04 y 32B·08) la ficha es de solo lectura y no se ofrecen. Cada acción
            // aparece solo si hay algo que hacer (decisión del 30/10, regla R4): «Agendar cobranza» con
            // saldo y «Registrar entrega» con entregas pendientes; sin ninguna, no hay bloque.
            if (!soloLectura &&
                lugar != null &&
                (cuenta.tieneSaldo || (conEntrega && cuenta.entregasPendientes > 0))) ...[
              const SizedBox(height: 10),
              AccionesRapidasDeLaFicha(
                conCobranza: cuenta.tieneSaldo,
                conEntrega: conEntrega && cuenta.entregasPendientes > 0,
                ocupado: ocupado,
                alAgendarCobranza: alAgendarCobranza,
                alRegistrarEntrega: alRegistrarEntrega,
              ),
            ],
            // 42B·09A: la fila va debajo de la persona también en su ficha, solo si tiene una venta
            // abierta (la fila lo decide). En solo lectura no se ofrece.
            if (!soloLectura && lugar != null)
              FilaSumarUnLibro(
                personaId: persona.id,
                nombre: persona.nombre,
                alTocar: alSumarUnLibro,
                ocupada: ocupado,
                separacion: 10,
              ),
          ] else
            const SinMovimientosDeCuenta(),
        ],
        // 23A·05: la visita que viene. La ficha vacía (32B·05) no ofrece agendar: solo muestra una visita
        // que ya exista.
        ProximaVisitaDeLaFicha(
          personaId: persona.id,
          colportorId: colportorId,
          ahora: ahora,
          soloLectura: soloLectura,
          alAgendar: lugar == null ? null : alAgendar,
          mostrarSinVisita: !vacia,
        ),
        if (mostrarNotas) ...[
          const SizedBox(height: 14),
          _SeccionDeNotas(
            notas: notas,
            ahora: ahora,
            soloLectura: soloLectura,
            alNuevaNota: alNuevaNota,
            alVerNotas: alVerNotas,
          ),
        ],
        if (historial.isNotEmpty) ...[
          const SizedBox(height: 14),
          FiltroDelHistorial(opciones: opciones, elegido: filtro, alElegir: alElegirFiltro),
          const SizedBox(height: 14),
          const RotuloDeSeccion(texto: TextosFicha.historial),
          const SizedBox(height: 6),
          if (filtrado.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                TextosFicha.sinResultadosDelFiltro(filtro),
                key: ClavesFicha.sinResultados,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          Column(
            key: ClavesFicha.historial,
            children: [
              for (final m in visibles)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilaDeHistorial(
                    movimiento: m,
                    ahora: ahora,
                    alTocar: m is VentaEnFicha && alDevolver != null
                        ? () => alDevolver!(m.id)
                        : m is CobroEnFicha && alVerElCobro != null
                        ? () => alVerElCobro!(m.id)
                        : null,
                    // «Entregar» solo con destino y sin solo lectura (32B·04 y 32B·08: no se registra
                    // nada); la entrega pendiente que no se puede entregar queda como tarjeta sin toque.
                    alEntregar: m is EntregaEnFicha && m.pendiente && conEntrega && !soloLectura
                        ? () => alEntregar(m)
                        : null,
                    ocupado: ocupado,
                  ),
                ),
            ],
          ),
          if (faltan > 0)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                key: ClavesFicha.verMas,
                onPressed: alVerMas,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: context.colores.azul,
                  textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(TextosFicha.verMas(faltan)),
              ),
            ),
        ],
        // 22A: la ubicación alternativa va debajo del historial (nota del canvas 32B·01).
        const SizedBox(height: 18),
        seccionCobranza,
      ],
    );
  }
}

/// «NOTAS · SOLO EN TU TELÉFONO» con «+ Nota» (o «Ver (2)» en solo lectura) y la última nota.
class _SeccionDeNotas extends StatelessWidget {
  const _SeccionDeNotas({
    required this.notas,
    required this.ahora,
    required this.soloLectura,
    required this.alNuevaNota,
    required this.alVerNotas,
  });

  final NotasDeLaFicha notas;
  final DateTime ahora;
  final bool soloLectura;
  final VoidCallback alNuevaNota;
  final VoidCallback alVerNotas;

  @override
  Widget build(BuildContext context) {
    final ultima = notas.ultima;
    return Column(
      key: ClavesFicha.notas,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RotuloDeSeccion(
          texto: TextosFicha.notasRotulo,
          accion: soloLectura ? TextosFicha.verNotas(notas.total) : TextosFicha.masNota,
          alAccion: soloLectura ? (notas.total == 0 ? null : alVerNotas) : alNuevaNota,
          claveAccion: ClavesFicha.botonNota,
        ),
        if (ultima == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(TextosFicha.sinNotas, style: Theme.of(context).textTheme.bodyMedium),
          )
        else
          TarjetaUltimaNota(
            rotulo: FormatoFicha.rotuloDeLaNota(ultima, notas.total, ahora),
            texto: FormatoFicha.vistaPrevia(ultima.texto),
            alTocar: alVerNotas,
          ),
      ],
    );
  }
}

/// El aviso de solo lectura (32B·04 y 32B·08) con su «Reactivar» o «Reactivar el depto». El del depto
/// solo se ofrece si el depto es lo que está de baja y su ubicación sigue activa: si la ubicación
/// también está de baja, el depto no puede volver solo.
class _AvisoSoloLectura extends StatelessWidget {
  const _AvisoSoloLectura({
    required this.ficha,
    required this.ahora,
    required this.reactivandoPersona,
    required this.reactivandoDepto,
    required this.alReactivarPersona,
    required this.alReactivarDepto,
  });

  final FichaDePersona ficha;
  final DateTime ahora;
  final bool reactivandoPersona;
  final bool reactivandoDepto;
  final VoidCallback alReactivarPersona;
  final VoidCallback alReactivarDepto;

  @override
  Widget build(BuildContext context) {
    final lugar = ficha.lugar;
    final String? etiqueta;
    final bool ocupado;
    final VoidCallback? alTocar;
    final Key clave;
    if (ficha.personaDeBaja) {
      etiqueta = TextosFicha.reactivar;
      ocupado = reactivandoPersona;
      alTocar = alReactivarPersona;
      clave = ClavesFicha.botonReactivar;
    } else if (lugar != null && lugar.espacio.estaBorrada && !lugar.ubicacion.estaBorrada) {
      etiqueta = TextosFicha.reactivarDepto;
      ocupado = reactivandoDepto;
      alTocar = alReactivarDepto;
      clave = ClavesFicha.botonReactivarDepto;
    } else {
      etiqueta = null;
      ocupado = false;
      alTocar = null;
      clave = ClavesFicha.aviso;
    }
    return KeyedSubtree(
      key: ClavesFicha.aviso,
      child: AvisoAlta(
        color: context.colores.ambarBorde,
        colorInsignia: context.colores.ambarTexto,
        glyph: '!',
        texto: TextosFicha.avisoSoloLectura(
          ficha.contexto,
          ahora,
          ubicacionDeBaja: lugar?.ubicacion.estaBorrada ?? false,
        ),
        acciones: etiqueta == null
            ? null
            : Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: clave,
                  onPressed: ocupado ? null : alTocar,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: context.colores.azul,
                    textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(ocupado ? TextosFicha.reactivando : etiqueta),
                ),
              ),
      ),
    );
  }
}
