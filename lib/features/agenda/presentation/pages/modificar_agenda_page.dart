import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/instante.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../cobranzas/presentation/providers/cobranzas_providers.dart'
    show saldoDeLaVentaProvider;
import '../../../mapa/domain/entities/estado_ubicacion_alternativa.dart';
import '../../../mapa/domain/entities/persona_del_espacio.dart';
import '../../../mapa/domain/entities/ubicacion.dart';
import '../../../mapa/domain/repositories/espacio_repository.dart';
import '../../../mapa/domain/usecases/ubicacion_alternativa_use_cases.dart';
import '../../../mapa/presentation/formato_ubicaciones.dart';
import '../../../mapa/presentation/pages/elegir_ubicacion_alternativa_page.dart';
import '../../../mapa/presentation/providers/espacios_providers.dart'
    show ubicacionDeLaHojaProvider;
import '../../../mapa/presentation/providers/personas_providers.dart';
import '../../../mapa/presentation/providers/ubicacion_alternativa_providers.dart';
import '../../../mapa/presentation/textos_baja_persona.dart' show mensajeDeFallaDePersona;
import '../../../mapa/presentation/textos_personas.dart';
import '../../../mapa/presentation/widgets/piezas_alta.dart';
import '../../../mapa/presentation/widgets/piezas_persona.dart';
import '../../../notificaciones/domain/entities/preferencias_recordatorios.dart';
import '../../../notificaciones/presentation/providers/preferencias_recordatorios_providers.dart';
import '../../../ventas/presentation/formato_venta.dart' show FormatoVenta;
import '../../domain/entities/anticipacion_recordatorio.dart';
import '../../domain/entities/detalle_de_agenda.dart';
import '../../domain/entities/franja_horaria.dart';
import '../../domain/entities/tipo_agenda.dart';
import '../../domain/services/recordatorios.dart';
import '../../domain/usecases/modificar_agenda_use_case.dart';
import '../formato_agenda.dart' show FormatoAgenda;
import '../formato_agendar_visita.dart';
import '../formato_detalle_agenda.dart';
import '../providers/agenda_providers.dart';
import '../providers/detalle_agenda_providers.dart';
import '../providers/recordatorios_providers.dart';
import '../textos_agendar_visita.dart';
import '../textos_cobranza_alternativa.dart';
import '../textos_detalle_agenda.dart';
import '../widgets/piezas_agendar_visita.dart';
import '../widgets/piezas_donde_cobrar.dart';

/// Lo que devuelve [ModificarAgendaPage] al guardar: el aviso de éxito que corresponde mostrar
/// (23C·03: «Guardado. El recordatorio pasó a las 10:00.»).
typedef ModificacionGuardada = ({AgendaModificada resultado, String aviso});

/// Las claves de «Modificar agenda», para los tests.
abstract final class ClavesModificarAgenda {
  static const cerrar = Key('modificar_agenda_cerrar');
  static const titulo = Key('modificar_agenda_titulo');
  static const guardar = Key('modificar_agenda_guardar');
  static const avisoFalla = Key('modificar_agenda_aviso_falla');
  static const textoRecordatorio = Key('modificar_agenda_texto_recordatorio');
  static const avisoCasa = Key('modificar_agenda_aviso_casa');

  /// «Cancelar» del modo «desde la casa» (22C·02) y «+ Cobrar en otro lugar» (22C·04).
  static const cancelar = Key('modificar_agenda_cancelar');
  static const cobrarEnOtroLugar = Key('modificar_agenda_cobrar_en_otro_lugar');
  static const subtituloDesdeLaCasa = Key('modificar_agenda_subtitulo_desde_la_casa');
  static const avisoVincular = Key('modificar_agenda_aviso_vincular');
}

/// «Modificar agenda» (vista 23, 23C·02, 23C·03 y 23C·07, HU-VIS-003): cambiar el tipo, el día y la
/// hora, la franja y la nota de una agenda **programada**. Se abre desde el detalle con la agenda y su
/// nota ya leídas; no las vuelve a pedir.
///
/// - **Reprogramamos** (23C·02): debajo del formulario dice a qué hora quedará el recordatorio.
/// - **Hora que ya pasó**: igual que al agendar, el campo se marca y, al guardar, una hoja pide
///   confirmar («Guardar igual»; no hay recordatorio). Una agenda que ya estaba vencida y no cambia de
///   hora no vuelve a preguntar.
/// - **Guardando**: el botón no admite otro toque y la pantalla no se cierra. El id de la nota se
///   genera una vez por formulario: un doble toque o un «Reintentar» no la duplican.
/// - **Error al guardar** (23C·07): el formulario conserva lo escrito y el botón pasa a «Reintentar».
///   Si la agenda ya no se puede modificar (se cumplió o se canceló mientras tanto), el aviso dice por
///   qué.
/// - **Pasar a cobranza** (23C·02, HU-VIS-006): una cobranza de una persona muestra la tarjeta «DÓNDE»
///   de la vista 22 (la alternativa sugerida con «Cambiar», o su casa). Reprogramar una cobranza ya
///   agendada la deja donde estaba aunque la persona haya quitado o cambiado su alternativa después
///   (#145, P5); solo vuelve a la casa si esa ubicación se dio de baja (con el aviso ámbar).
/// - **Desde la casa** ([desdeLaCasa], vista 22C·02): «Cambiar» de la tarjeta de la cobranza agendada
///   abre este formulario como «Agendar cobranza»: sin tipo, franja ni nota, con «María Fernández ·
///   Venta 0038 · saldo \$ 1.200», la tarjeta «DÓNDE · SUGERIDA», el día y la hora, y «Agendar» /
///   «Cancelar». Guarda sobre la **misma** cita (la reprograma; nunca crea otra cobranza para la venta).
///   Sin alternativa (22C·04) la tarjeta propone la casa y el atajo «+ Cobrar en otro lugar» abre el
///   selector 22A·02 sin salir del formulario.
/// - **Sin conexión**: no hay estado propio. Todo es local.
///
/// Devuelve una [ModificacionGuardada], o `null` si se cerró sin guardar.
class ModificarAgendaPage extends ConsumerStatefulWidget {
  const ModificarAgendaPage({
    super.key,
    required this.detalle,
    required this.colportorId,
    this.desdeLaCasa = false,
  });

  /// La agenda que se modifica, con su nota.
  final DetalleDeAgenda detalle;

  /// UUID del usuario con la sesión iniciada.
  final String colportorId;

  /// El modo «Agendar cobranza» de la hoja de la casa (vista 22C·02).
  final bool desdeLaCasa;

  /// Abre la pantalla encima de la actual.
  static Future<ModificacionGuardada?> abrir(
    BuildContext context, {
    required DetalleDeAgenda detalle,
    required String colportorId,
    bool desdeLaCasa = false,
  }) => Navigator.of(context).push<ModificacionGuardada>(
    MaterialPageRoute(
      builder: (_) =>
          ModificarAgendaPage(detalle: detalle, colportorId: colportorId, desdeLaCasa: desdeLaCasa),
    ),
  );

  @override
  ConsumerState<ModificarAgendaPage> createState() => _ModificarAgendaPageState();
}

class _ModificarAgendaPageState extends ConsumerState<ModificarAgendaPage> {
  late final TextEditingController _nota;
  final _focoNota = FocusNode();

  late TipoAgenda _tipo;
  late DateTime _cuando;
  FranjaHoraria? _franja;

  /// La persona eligió (o sacó) la franja a mano: de ahí en más la hora no la cambia sola. Arranca en
  /// `true` si la franja guardada no es la que sugiere la hora guardada (la eligió a mano al agendar).
  var _franjaAMano = false;

  /// Marca el aviso de falla (23C·07) para traerlo a la vista cuando el guardado falla.
  final _claveAvisoFalla = GlobalKey();

  /// Hay un guardado en curso: no admite otro toque, no deja salir y bloquea los campos.
  var _enviando = false;

  /// Dónde cobrar, si la persona lo eligió con «Cambiar» en la tarjeta «DÓNDE»; `null` = lo que ya
  /// tenía la agenda (o, si pasa a cobranza, lo sugerido).
  LugarDeCobranza? _eleccionDeDonde;

  /// «+ Cobrar en otro lugar» en curso (22C·04): no admite otro toque.
  var _vinculando = false;

  /// Por qué no se pudo vincular la ubicación elegida (22C·04); `null` si no hay.
  String? _fallaAlVincular;

  /// La última falla al guardar (23C·07); `null` si no hay.
  Failure? _falla;

  /// La hora que la persona ya confirmó con «Guardar igual».
  DateTime? _horaConfirmada;

  /// El id de la nota, creado con el primer intento y repetido en los siguientes.
  String? _idNota;

  /// Las preferencias de los recordatorios; `null` hasta leerlas (se usan los valores de fábrica).
  PreferenciasRecordatorios? _preferencias;

  bool? _puedeAvisar;

  @override
  void initState() {
    super.initState();
    final agenda = widget.detalle.agenda;
    _tipo = agenda.tipo;
    _cuando = agenda.fechaProgramada.toLocal();
    _franja = FranjaHoraria.desdeCodigo(agenda.slotCodigo);
    _franjaAMano = _franja != FranjaHoraria.sugeridaPara(_cuando.hour * 60 + _cuando.minute);
    _nota = TextEditingController(text: widget.detalle.nota ?? '');
    unawaited(_leerAvisos());
  }

  @override
  void dispose() {
    _nota.dispose();
    _focoNota.dispose();
    super.dispose();
  }

  Future<void> _leerAvisos() async {
    bool puede;
    try {
      puede = await ref.read(recordatoriosProvider).puedeAvisar();
    } on Object {
      puede = false;
    }
    PreferenciasRecordatorios? preferencias;
    try {
      preferencias = await ref.read(preferenciasRecordatoriosRepositoryProvider).leer();
    } on Object {
      preferencias = null;
    }
    if (!mounted) return;
    setState(() {
      _puedeAvisar = puede;
      _preferencias = preferencias ?? _preferencias;
    });
  }

  DateTime _ahora() => ref.read(relojVisitaProvider)();

  int get _minutosDeAnticipacion => AnticipacionRecordatorio.acotar(
    _preferencias?.anticipacionMinutos ?? AnticipacionRecordatorio.porDefecto,
  );

  bool get _recordatoriosPrendidos => _preferencias?.activados ?? true;

  /// La hora elegida ya pasó (se compara al minuto: elegir el minuto en curso no es «pasada»).
  bool get _horaPasada {
    final ahora = _ahora();
    final alMinuto = DateTime(ahora.year, ahora.month, ahora.day, ahora.hour, ahora.minute);
    return _cuando.isBefore(alMinuto);
  }

  /// La hora no cambió respecto de lo guardado: una agenda vencida que solo cambia de tipo o de nota
  /// no tiene por qué volver a preguntar por la hora.
  bool get _horaIgual => instanteMs(_cuando) == widget.detalle.agenda.fechaProgramada;

  Future<void> _elegirDiaYHora() async {
    if (_enviando) return;
    final elegido = await mostrarHojaDiaYHora(context, inicial: _cuando, ahora: _ahora());
    if (elegido == null || !mounted) return;
    setState(() {
      _cuando = elegido;
      if (!_franjaAMano) _franja = FranjaHoraria.sugeridaPara(elegido.hour * 60 + elegido.minute);
    });
  }

  void _elegirFranja(FranjaHoraria f) => setState(() {
    _franjaAMano = true;
    _franja = f == _franja ? null : f;
  });

  /// Dónde se cobra, solo si es una cobranza de una persona (la alternativa es de la persona,
  /// HU-UBI-013); `null` en cualquier otro caso. Con [escuchar] (en `build`) se suscribe a lo que lee;
  /// al guardar se lee sin suscribirse: así lo que se guarda es lo que la persona está viendo.
  ///
  /// Una agenda que ya era cobranza arranca donde estaba (la alternativa que tenía, o la casa): solo
  /// una que **pasa** a cobranza recibe la alternativa como sugerida.
  DondeCobrar? _dondeCobrar({required bool escuchar}) {
    final agenda = widget.detalle.agenda;
    final vinculoId = agenda.espacioPersonaId;
    if (_tipo != TipoAgenda.cobranza || vinculoId == null) return null;
    final personasProvider = personasDelEspacioProvider(agenda.espacioId);
    final personas = escuchar ? ref.watch(personasProvider) : ref.read(personasProvider);
    final lista = personas.asData?.value;
    // «Desde la casa» (22C·02) propone la alternativa como en una agenda nueva: «SUGERIDA».
    final LugarDeCobranza? inicial = widget.desdeLaCasa || agenda.tipo != TipoAgenda.cobranza
        ? null
        : (agenda.ubicacionAltId == null ? LugarDeCobranza.casa : LugarDeCobranza.alternativa);
    final eleccion = _eleccionDeDonde ?? inicial;
    if (lista == null) {
      return personas.isLoading
          ? DondeCobrar(estado: const AsyncLoading(), eleccion: eleccion)
          : null;
    }
    final persona = lista.where((p) => p.vinculo.id == vinculoId).firstOrNull;
    if (persona == null) return null;
    final clave = (personaId: persona.persona.id, espacioId: agenda.espacioId);
    final alternativaProvider = ubicacionAlternativaProvider(clave);
    final deLaPersona = escuchar ? ref.watch(alternativaProvider) : ref.read(alternativaProvider);
    return DondeCobrar(
      estado: _estadoDeLaCita(deLaPersona, escuchar: escuchar),
      eleccion: eleccion,
    );
  }

  /// Una cobranza ya agendada en una alternativa sigue donde está (decisión P5 de #145: «las que ya
  /// agendaste no cambian»): si la alternativa de la persona hoy es otra o la quitó, la tarjeta, sus
  /// opciones y el recordatorio hablan de **la de la cita** (o de la casa), no de la de hoy. Si la cita no está en el teléfono o se dio de baja, queda lo de la persona (con el aviso
  /// de baja, que vuelve a la casa).
  AsyncValue<EstadoUbicacionAlternativa> _estadoDeLaCita(
    AsyncValue<EstadoUbicacionAlternativa> deLaPersona, {
    required bool escuchar,
  }) {
    final citaId = _citaYaEnAlternativa;
    if (citaId == null || deLaPersona.hasError) return deLaPersona;
    final hoy = deLaPersona.value;
    final otraHoy =
        hoy is SinUbicacionAlternativa ||
        (hoy is UbicacionAlternativaVigente && hoy.ubicacion.id != citaId);
    if (!otraHoy) return deLaPersona;
    final cita = escuchar
        ? ref.watch(ubicacionDeLaHojaProvider(citaId))
        : ref.read(ubicacionDeLaHojaProvider(citaId));
    if (cita.hasError) return AsyncError(cita.error!, cita.stackTrace ?? StackTrace.empty);
    if (!cita.hasValue) return const AsyncLoading();
    final ubicacion = cita.value;
    if (ubicacion == null || ubicacion.estaBorrada) return deLaPersona;
    return AsyncData(UbicacionAlternativaVigente(ubicacion));
  }

  /// El id de la alternativa donde la cita ya estaba agendada, si es una cobranza ya agendada en una
  /// (no la 22C·02, que reprograma desde la casa y propone la de hoy).
  String? get _citaYaEnAlternativa {
    final agenda = widget.detalle.agenda;
    if (widget.desdeLaCasa || agenda.tipo != TipoAgenda.cobranza || _tipo != TipoAgenda.cobranza) {
      return null;
    }
    return agenda.ubicacionAltId;
  }

  /// 22C·04: «+ Cobrar en otro lugar» abre el selector 22A·02 sin salir del formulario; lo elegido queda
  /// como la alternativa de la persona y la tarjeta pasa a «DÓNDE · SUGERIDA».
  Future<void> _cobrarEnOtroLugar() async {
    if (_vinculando || _enviando) return;
    final agenda = widget.detalle.agenda;
    final lista = ref.read(personasDelEspacioProvider(agenda.espacioId)).asData?.value;
    final persona = lista?.where((p) => p.vinculo.id == agenda.espacioPersonaId).firstOrNull;
    if (persona == null) return;
    setState(() {
      _vinculando = true;
      _fallaAlVincular = null;
    });
    try {
      final elegida = await ElegirUbicacionAlternativaPage.abrir(
        context,
        colportorId: widget.colportorId,
        espacioId: agenda.espacioId,
      );
      if (elegida == null || !mounted) return;
      Failure? falla;
      try {
        final r = await ref.read(establecerUbicacionAlternativaUseCaseProvider)(
          EstablecerUbicacionAlternativaParams(
            personaId: persona.persona.id,
            espacioId: agenda.espacioId,
            ubicacionId: elegida.id,
            colportorId: widget.colportorId,
          ),
        );
        r.fold((f) => falla = f, (_) {});
      } on Object catch (e) {
        falla = FailureInesperado(causa: e.runtimeType.toString());
      }
      if (!mounted) return;
      setState(() {
        _fallaAlVincular = falla == null
            ? null
            : mensajeDeFallaDePersona(falla!, TextosCobranzaAlternativa.noPudimosVincular);
        if (falla == null) _eleccionDeDonde = null;
      });
    } finally {
      if (mounted) setState(() => _vinculando = false);
    }
  }

  /// «María Fernández · Venta 0038 · saldo \$ 1.200» (22C·02): lo ya guardado de la venta de la cobranza.
  /// Lo que no se pudo leer se deja afuera: el resto sigue diciendo de quién es.
  String _subtituloDesdeLaCasa() {
    final agenda = widget.detalle.agenda;
    final lista = ref.watch(personasDelEspacioProvider(agenda.espacioId)).asData?.value;
    final persona = lista?.where((p) => p.vinculo.id == agenda.espacioPersonaId).firstOrNull;
    final ventaId = agenda.ventaId;
    final venta = ventaId == null ? null : ref.watch(saldoDeLaVentaProvider(ventaId)).value;
    return [
      if (persona != null) '${persona.persona.nombre} ${persona.persona.apellido}'.trim(),
      if (venta != null) TextosCobranzaAlternativa.venta(venta.numeroTalonario),
      if (venta != null) TextosCobranzaAlternativa.saldo(FormatoVenta.monto(venta.saldoCentavos)),
    ].join(' · ');
  }

  Future<void> _guardar({bool confirmoHoraPasada = false}) async {
    // El primer renglón de la defensa contra el doble toque: la bandera se levanta antes de cualquier
    // `await`, así que el segundo toque ya la ve.
    if (_enviando) return;
    if (confirmoHoraPasada) _horaConfirmada = _cuando;
    setState(() {
      _enviando = true;
      _falla = null;
    });
    Failure? falla;
    ResultadoModificar? resultado;
    try {
      final contexto = ref
          .read(contextoEspacioProvider(widget.detalle.agenda.espacioId))
          .asData
          ?.value;
      // Dónde se cobra se lee al guardar: si la alternativa cambió mientras tanto, va la de ahora. Solo
      // se toca la alternativa de la agenda si lo que se ve difiere de lo que tenía.
      final donde = _dondeCobrar(escuchar: false);
      final alternativaNueva = donde?.ubicacionAltId;
      final cambiaLaAlternativa =
          donde != null &&
          !donde.cargando &&
          !donde.fallo &&
          alternativaNueva != widget.detalle.agenda.ubicacionAltId;
      final respuesta = await ref.read(modificarAgendaUseCaseProvider)(
        ModificarAgendaParams(
          agendaId: widget.detalle.agenda.id,
          idNota: _idNota ??= ref.read(generadorIdVisitaProvider)(),
          tipo: _tipo,
          fechaProgramada: _cuando,
          franja: _franja,
          nota: _nota.text,
          // Con la alternativa, el recordatorio lleva su dirección y no la de la casa (HU-VIS-006).
          direccion: alternativaNueva != null
              ? donde!.direccionDelAviso
              : (contexto == null ? '' : _direccionDelAviso(contexto)),
          cambiaLaAlternativa: cambiaLaAlternativa,
          ubicacionAltId: cambiaLaAlternativa ? alternativaNueva : null,
          confirmoHoraPasada: confirmoHoraPasada || _horaConfirmada == _cuando,
        ),
      );
      respuesta.fold((f) => falla = f, (r) => resultado = r);
    } on Object catch (e) {
      // Nada de `e` al mensaje: puede traer lo escrito (convenciones §7.5).
      falla = FailureInesperado(causa: e.runtimeType.toString());
    }
    if (!mounted) return;
    final r = resultado;
    switch (r) {
      case AgendaModificada():
        Navigator.of(context).pop<ModificacionGuardada>((
          resultado: r,
          aviso: widget.desdeLaCasa ? _avisoDesdeLaCasa(r) : _avisoDeExito(r),
        ));
      case HoraPasadaSinConfirmarAlModificar(:final ahora):
        setState(() => _enviando = false);
        await _preguntarPorLaHoraPasada(ahora);
      case null:
        setState(() {
          _enviando = false;
          _falla = falla ?? const FailureInesperado();
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _mostrarElAvisoDeFalla());
    }
  }

  /// El aviso rojo va arriba del formulario: si la persona estaba abajo (texto grande, teclado) lo trae
  /// a la vista para que vea por qué el botón pasó a «Reintentar».
  void _mostrarElAvisoDeFalla() {
    if (!mounted) return;
    final contexto = _claveAvisoFalla.currentContext;
    if (contexto == null) return;
    unawaited(
      Scrollable.ensureVisible(
        contexto,
        duration: const Duration(milliseconds: 200),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
  }

  /// «Av. Italia 1234», con el depto si es un edificio: lo que lleva el aviso de la visita. Nunca el
  /// nombre de la persona.
  static String _direccionDelAviso(EspacioConUbicacion lugar) {
    final propia = FormatoUbicaciones.direccionPropia(lugar.ubicacion);
    if (lugar.ubicacion.tipo != TipoUbicacion.edificio) return propia;
    final depto = lugar.espacio.numeroDepto?.trim() ?? '';
    if (depto.isEmpty) return propia;
    return propia.isEmpty ? 'Depto $depto' : '$propia · Depto $depto';
  }

  Future<void> _preguntarPorLaHoraPasada(DateTime ahora) async {
    final texto = TextosDetalleAgenda.horaPasadaTexto(
      FormatoAgendarVisita.cuandoEnFrase(_cuando, ahora),
      FormatoAgendarVisita.hora(ahora),
    );
    final decision = await mostrarHojaHoraPasada(
      context,
      texto: texto,
      confirmar: TextosDetalleAgenda.guardarIgual,
    );
    if (!mounted) return;
    if (decision == true) {
      await _guardar(confirmoHoraPasada: true);
    } else if (decision == false) {
      await _elegirDiaYHora();
    }
  }

  /// 22C·03: «Cobranza agendada: jue 24/10 · 12:30 en Farmacia Italia.» (o sin lugar, si se cobra en la
  /// casa).
  String _avisoDesdeLaCasa(AgendaModificada r) {
    final cuando = FormatoAgenda.cuandoCorto(r.agenda.fechaProgramada, _ahora()).toLowerCase();
    final alternativa = r.agenda.ubicacionAltId == null
        ? null
        : _dondeCobrar(escuchar: false)?.alternativa;
    return alternativa == null
        ? TextosCobranzaAlternativa.cobranzaAgendada(cuando)
        : TextosCobranzaAlternativa.cobranzaAgendadaEn(
            cuando,
            FormatoUbicaciones.titulo(alternativa),
          );
  }

  /// Lo que dice el aviso de éxito (23C·03), según qué pasó con el recordatorio.
  String _avisoDeExito(AgendaModificada r) => switch (r.recordatorio) {
    null => TextosDetalleAgenda.guardadoSinAvisoHoraPasada,
    ResultadoRecordatorio.programado => _guardadoConHora(r),
    ResultadoRecordatorio.sinPermiso => TextosDetalleAgenda.guardadoSinPermiso,
    ResultadoRecordatorio.yaPaso => TextosDetalleAgenda.guardadoSinTiempoDeAviso(
      _minutosDeAnticipacion,
    ),
    ResultadoRecordatorio.apagados => TextosDetalleAgenda.guardadoConRecordatoriosApagados,
    ResultadoRecordatorio.noSePudo => TextosDetalleAgenda.guardadoSinAviso,
  };

  /// «Guardado. El recordatorio pasó a las 10:00.»: la hora real del aviso, no la de la visita.
  String _guardadoConHora(AgendaModificada r) {
    final visita = r.agenda.fechaProgramada.toLocal();
    final aviso = FormatoDetalleAgenda.avisoEnFrase(
      FormatoDetalleAgenda.horaDelAviso(visita, _minutosDeAnticipacion),
      visita,
    );
    final dia = aviso.dia;
    return dia == null
        ? TextosDetalleAgenda.guardado(aviso.hora)
        : TextosDetalleAgenda.guardadoOtroDia(dia, aviso.hora);
  }

  String get _textoFalla {
    final f = _falla;
    if (f is FailureValidacion) {
      final texto = f.campos['agenda'] ?? f.campos['ubicacionAlternativa'];
      if (texto != null) return texto;
    }
    return TextosDetalleAgenda.noPudimosGuardar;
  }

  /// El texto de debajo del formulario: qué pasa con el recordatorio.
  String get _textoRecordatorio {
    if (_horaPasada) return TextosDetalleAgenda.horaPasadaSinRecordatorio;
    if (_puedeAvisar == false) return '';
    if (!_recordatoriosPrendidos) return TextosDetalleAgenda.recordatoriosApagados;
    final aviso = FormatoDetalleAgenda.horaDelAviso(_cuando, _minutosDeAnticipacion);
    if (!aviso.isAfter(_ahora())) {
      return TextosDetalleAgenda.sinTiempoDeAviso(_minutosDeAnticipacion);
    }
    final frase = FormatoDetalleAgenda.avisoEnFrase(aviso, _cuando);
    final dia = frase.dia;
    return dia == null
        ? TextosDetalleAgenda.reprogramamos(frase.hora)
        : TextosDetalleAgenda.reprogramamosOtroDia(dia, frase.hora);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gris = theme.extension<ColoresColportaje>()?.gris ?? context.colores.grisFuerte;
    final agenda = widget.detalle.agenda;
    final contexto = ref.watch(contextoEspacioProvider(agenda.espacioId));
    final personas = agenda.espacioPersonaId == null
        ? null
        : ref.watch(personasDelEspacioProvider(agenda.espacioId));
    final conFalla = _falla != null;
    // El aviso lleva la dirección: mientras la casa se lee (o si no se pudo leer) no se guarda, para no
    // dejar un recordatorio sin ella. Una casa que ya no está sí deja guardar: la agenda sigue ahí.
    final esperaLaCasa = contexto.isLoading || contexto.hasError;
    final textoRecordatorio = _textoRecordatorio;
    final donde = _dondeCobrar(escuchar: true);
    // Mientras se lee dónde se cobra no se guarda: se podría reprogramar sin ver a dónde va.
    final esperaElDestino = donde?.cargando ?? false;

    return PopScope(
      // Mientras se guarda no se sale: el resultado se perdería.
      canPop: !_enviando,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: IconButton(
                    key: ClavesModificarAgenda.cerrar,
                    tooltip: TextosAgendarVisita.cerrar,
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: _enviando ? null : () => Navigator.of(context).maybePop(),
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
                        widget.desdeLaCasa
                            ? TextosCobranzaAlternativa.desdeLaCasaRotulo
                            : TextosDetalleAgenda.modificarRotulo,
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
                          widget.desdeLaCasa
                              ? TextosCobranzaAlternativa.desdeLaCasaTitulo
                              : TextosDetalleAgenda.modificarTitulo,
                          key: ClavesModificarAgenda.titulo,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      if (widget.desdeLaCasa) ...[
                        const SizedBox(height: 4),
                        Text(
                          _subtituloDesdeLaCasa(),
                          key: ClavesModificarAgenda.subtituloDesdeLaCasa,
                          style: theme.textTheme.bodyMedium?.copyWith(color: gris),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (!widget.desdeLaCasa) _tarjeta(contexto, personas),
                      if (contexto.hasError) ...[
                        const SizedBox(height: 12),
                        KeyedSubtree(
                          key: ClavesModificarAgenda.avisoCasa,
                          child: AvisoAlta(
                            color: context.colores.error,
                            glyph: '!',
                            texto: TextosDetalleAgenda.noPudimosLeerLaCasa,
                            acciones: EnlaceAlta(
                              texto: TextosAgendarVisita.reintentar,
                              alPresionar: () =>
                                  ref.invalidate(contextoEspacioProvider(agenda.espacioId)),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (!widget.desdeLaCasa)
                        SelectorTipoAgenda(
                          tipo: _tipo,
                          bloqueado: _enviando,
                          alCambiar: (t) => setState(() => _tipo = t),
                        ),
                      if (conFalla) ...[
                        const SizedBox(height: 16),
                        KeyedSubtree(
                          key: ClavesModificarAgenda.avisoFalla,
                          child: KeyedSubtree(
                            key: _claveAvisoFalla,
                            child: AvisoAlta(
                              color: context.colores.error,
                              glyph: '!',
                              texto: _textoFalla,
                            ),
                          ),
                        ),
                      ],
                      if (donde != null) ...[
                        const SizedBox(height: 16),
                        SeccionDondeCobrar(
                          donde: donde,
                          casa: _dondeVive(contexto),
                          bloqueado: _enviando,
                          alElegir: (lugar) => setState(() => _eleccionDeDonde = lugar),
                          alReintentar: _reintentarDonde,
                        ),
                        // 22C·04: sin alternativa, el atajo secundario para vincular una sin salir.
                        if (widget.desdeLaCasa && donde.leido is SinUbicacionAlternativa) ...[
                          if (_fallaAlVincular != null) ...[
                            const SizedBox(height: 8),
                            KeyedSubtree(
                              key: ClavesModificarAgenda.avisoVincular,
                              child: AvisoAlta(
                                color: context.colores.error,
                                glyph: '!',
                                texto: _fallaAlVincular!,
                              ),
                            ),
                          ],
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              key: ClavesModificarAgenda.cobrarEnOtroLugar,
                              onPressed: _vinculando || _enviando
                                  ? null
                                  : () => unawaited(_cobrarEnOtroLugar()),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                foregroundColor: context.colores.azul,
                              ),
                              child: const Text(TextosCobranzaAlternativa.cobrarEnOtroLugar),
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 16),
                      CampoDiaYHora(
                        valor: FormatoAgendarVisita.cuando(_cuando, _ahora()),
                        alTocar: _enviando ? null : () => unawaited(_elegirDiaYHora()),
                        // Una agenda vencida que no cambia de hora no se marca: no hay nada que corregir.
                        error: _horaPasada && !_horaIgual
                            ? TextosAgendarVisita.horaPasadaCorta
                            : null,
                      ),
                      const SizedBox(height: 16),
                      if (!widget.desdeLaCasa) ...[
                        ChipsFranja(
                          elegida: _franja,
                          bloqueado: _enviando,
                          alElegir: _elegirFranja,
                        ),
                        const SizedBox(height: 16),
                        CampoPersona(
                          etiqueta: TextosAgendarVisita.etiquetaNota,
                          sugerencia: TextosAgendarVisita.sugerenciaNota,
                          controlador: _nota,
                          foco: _focoNota,
                          bloqueado: _enviando,
                          limite: 500,
                          capitalizacion: TextCapitalization.sentences,
                          teclado: TextInputType.multiline,
                          accion: TextInputAction.newline,
                          renglones: 3,
                        ),
                      ],
                      if (textoRecordatorio.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          textoRecordatorio,
                          key: ClavesModificarAgenda.textoRecordatorio,
                          style: theme.textTheme.bodySmall?.copyWith(color: gris, fontSize: 12.5),
                        ),
                      ],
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
                    BotonAccionPersona(
                      key: ClavesModificarAgenda.guardar,
                      etiqueta: conFalla
                          ? TextosAgendarVisita.reintentar
                          : (widget.desdeLaCasa
                                ? TextosCobranzaAlternativa.agendar
                                : TextosDetalleAgenda.guardarCambios),
                      etiquetaEnviando: widget.desdeLaCasa
                          ? TextosCobranzaAlternativa.agendando
                          : TextosDetalleAgenda.guardando,
                      aspectoApagado: false,
                      habilitado: !esperaLaCasa && !esperaElDestino,
                      pista: esperaLaCasa
                          ? TextosDetalleAgenda.guardarEsperaLaCasa
                          : (esperaElDestino ? TextosCobranzaAlternativa.buscando : null),
                      enviando: _enviando,
                      alTocar: () => unawaited(_guardar()),
                    ),
                    if (widget.desdeLaCasa)
                      TextButton(
                        key: ClavesModificarAgenda.cancelar,
                        onPressed: _enviando ? null : () => Navigator.of(context).maybePop(),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        child: const Text(TextosCobranzaAlternativa.cancelar),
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

  /// «Mataojo 2044 · Depto 3B»: dónde vive la persona, para la opción «Su casa» de la tarjeta «DÓNDE».
  String _dondeVive(AsyncValue<EspacioConUbicacion?> contexto) {
    final lugar = contexto.asData?.value;
    return lugar == null ? '' : FormatoPersonas.dondeEstaElEspacio(lugar.espacio, lugar.ubicacion);
  }

  /// «Reintentar» de la lectura de dónde se cobra: se vuelve a leer a la persona.
  void _reintentarDonde() {
    final agenda = widget.detalle.agenda;
    final lista = ref.read(personasDelEspacioProvider(agenda.espacioId)).asData?.value;
    final persona = lista?.where((p) => p.vinculo.id == agenda.espacioPersonaId).firstOrNull;
    if (persona == null) return;
    ref.invalidate(
      ubicacionAlternativaProvider((personaId: persona.persona.id, espacioId: agenda.espacioId)),
    );
    final citaId = _citaYaEnAlternativa;
    if (citaId != null) ref.invalidate(ubicacionDeLaHojaProvider(citaId));
  }

  Widget _tarjeta(
    AsyncValue<EspacioConUbicacion?> contexto,
    AsyncValue<List<PersonaDelEspacio>>? personas,
  ) {
    final lugar = contexto.asData?.value;
    if (lugar == null) {
      return TarjetaPersonaAgendar(
        iniciales: '',
        titulo: '',
        subtitulo: '',
        cargando: contexto.isLoading,
      );
    }
    final donde = FormatoPersonas.dondeEstaElEspacio(lugar.espacio, lugar.ubicacion);
    var titulo = TextosAgendarVisita.sinPersona;
    var iniciales = '';
    final lista = personas?.asData?.value;
    final vinculoId = widget.detalle.agenda.espacioPersonaId;
    if (vinculoId != null && lista != null) {
      for (final p in lista) {
        if (p.vinculo.id == vinculoId) {
          titulo = '${p.persona.nombre} ${p.persona.apellido}'.trim();
          iniciales = FormatoAgendarVisita.iniciales(p.persona.nombre, p.persona.apellido);
          break;
        }
      }
    }
    return TarjetaPersonaAgendar(
      iniciales: iniciales,
      titulo: titulo,
      subtitulo: donde,
      cargando: vinculoId != null && personas != null && personas.isLoading,
    );
  }
}
