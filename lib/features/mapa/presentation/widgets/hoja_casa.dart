import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../agenda/domain/entities/item_agenda.dart' show ItemAgenda;
import '../../../agenda/presentation/formato_agenda.dart' show TextosAgenda;
import '../../../auth/presentation/widgets/aviso_modulo_bloqueado.dart'
    show frenaPorCuentaRestringida;
import '../../../inicio/presentation/providers/navegacion_inicio_provider.dart';
import '../../../ventas/presentation/providers/ventas_providers.dart' show ventasAbiertasDeProvider;
import '../../../ventas/presentation/textos_venta_que_crece.dart';
import '../../../ventas/presentation/widgets/fila_sumar_un_libro.dart';
import '../../domain/entities/contexto_de_la_casa.dart';
import '../../domain/entities/eleccion_de_cita.dart';
import '../../domain/entities/espacio.dart';
import '../../domain/entities/lista_ubicaciones.dart';
import '../../domain/entities/persona.dart';
import '../../domain/entities/ubicacion.dart' show TipoUbicacion;
import '../../domain/services/agrupador_espacios.dart';
import '../../domain/services/cercania_de_la_casa.dart';
import '../formato_espacios.dart' show TextosEspacios;
import '../formato_hoja_casa.dart';
import '../formato_mapa_ubicaciones.dart';
import '../formato_ubicaciones.dart';
import '../pages/alta_persona_page.dart';
import '../pages/modificar_ubicacion_page.dart'
    show UbicacionBajaRealizada, UbicacionExistenteElegida;
import '../providers/espacios_providers.dart';
import '../providers/hoja_casa_providers.dart';
import '../textos_personas.dart' show FormatoPersonas, TextosPersonas;
import '../textos_registrar_visita.dart';
import 'bajas_de_personas.dart';
import 'deptos_de_la_casa.dart';
import 'estados_hoja_casa.dart';
import 'fila_nota_del_depto.dart';
import 'hoja_con_quien.dart' show mostrarHojaConQuienParaProgramar;
import 'hoja_depto.dart' show SalidaHojaDepto, VerDeptoElegido, mostrarHojaDepto;
import 'hoja_ubicacion.dart' show abridorEdicionUbicacionProvider;
import 'pestanas_hoja_casa.dart';
import 'piezas_alta.dart' show AvisoAlta, ColoresAlta;
import 'piezas_fuera_del_area.dart' show EtiquetaFueraDelArea;
import 'piezas_hoja_casa.dart';
import 'piezas_lista_ubicaciones.dart' show ColoresLista;
import 'piezas_mapa_ubicaciones.dart' show ClavesMapaUbicaciones;
import 'visitas_agendadas_de_la_casa.dart';

/// La hoja de la casa (vista 39, C·01 «Tocar una casa: resumen»): la dirección, una línea con el tipo,
/// el estado y la distancia, la persona de la casa, la nota más reciente del lugar y un solo botón,
/// «Registrar visita». Es lo que se ve al tocar una ubicación en el mapa o en la Lista.
///
/// Compone los estados del grupo E (#448):
/// - **E·01** mientras lee la casa: tres esqueletos y el subtítulo vacío ([CargandoHojaCasa]).
/// - **E·02** si no la puede leer: «No pudimos leer esta casa en tu teléfono.» con «Reintentar».
///   El teléfono no necesita conexión para esta hoja (todo es local): **E·03** «sin conexión» se ve
///   igual que el resumen, sin aviso.
/// - **E·04** si la casa está dada de baja: el aviso con «Reactivar» (si [alReactivar] lo permite) y
///   lo que había, solo para ver; no se registra nada. Con la baja va **solo** ese aviso, no el de
///   lejos (decisión del 23/10).
/// - **E·05** si el colportor está a 100 m o más ([CercaniaDeLaCasa]): un aviso informativo; no frena
///   ni pide confirmar.
///
/// **Hoja arriba** ([arriba], C·02): con la hoja subida a la mitad, en vez del resumen se ve
/// «Registrar visita» arriba, las pestañas Personas, Historial y Notas, y el contenido de la elegida.
/// Personas lista a todas las personas del lugar con «+ Agregar persona» (abre el alta corta, 32A, con
/// el espacio puesto) y, si [fichaDePersonaDesdeLaCasaProvider] tiene destino, tocar una abre su
/// ficha (32B); al volver la hoja sigue donde estaba. Si el lugar tiene personas dadas de baja, debajo
/// va «Mostrar bajas» (32D·04, HU-UBI-011): las bajas en gris con la fecha y el saldo si se conoce y
/// «Reactivar» (32D·05), con las mismas piezas que la ficha del depto (`bajas_de_personas.dart`); el
/// aviso de la reactivación va dentro de la hoja. Con la casa de baja se ven y no se reactivan
/// (#679). Historial y Notas llegan con sus issues (#446 y
/// #447) por [pestanaHistorialDeLaCasaProvider] y [pestanaNotasDeLaCasaProvider]: mientras no estén,
/// la pestaña no se ofrece. Un edificio o un negocio sin depto elegido muestra sus deptos (C·09) a
/// cualquier altura.
///
/// **Visitas agendadas** (23B·10, #491): entre la nota y «Registrar visita» —lo mismo en la hoja
/// arriba, antes de las pestañas— va la lista de las visitas `PROGRAMADA` de la casa
/// ([VisitasAgendadasDeLaCasa]); si no se puede leer, el aviso con «Reintentar»
/// ([AvisoErrorVisitasAgendadas]) va arriba de la persona, bajo el subtítulo;
/// tocar una abre su detalle. Debajo de «Registrar visita», «+ Agendar»
/// ([programarEntrevistaDesdeLaCasaProvider]): abre «Agendar visita» con la casa y su espacio ya
/// puestos y pregunta con quién es la cita como «Programar entrevista» (una persona, va con ella;
/// varias, el selector de R·02; ninguna, «Sin persona»). En un edificio sin depto elegido se dibuja y,
/// al tocarlo, avisa que el depto se elige antes (decisiones del 29/10, #491). Sin destino no se
/// dibuja. Con la casa de baja no hay ni lista ni «+ Agendar» (la agenda de una casa de baja está
/// oculta).
///
/// Los dos botones dependen de pantallas que se enganchan por [registrarVisitaDesdeLaCasaProvider] y
/// [cobrarDesdeLaCasaProvider]: sin destino no se dibujan (HU-UBI-003: «los botones no se muestran
/// mientras no tengan a dónde llevar»).
///
/// Una sola acción a la vez: «Registrar visita» y «$ Cobrar» comparten la guarda, así que un doble
/// toque, o dos botones seguidos, abren una sola vez; si la acción falla la hoja avisa y los botones
/// vuelven a poder tocarse.
///
/// **Edificio y negocio: todo es por depto** (vista 39, N·04 a N·07, C·09 y C·10; un negocio es como un
/// edificio en toda la app, decisión de Cristian del 09/11, «Negocio mapa»): la hoja muestra sus deptos
/// ([DeptosDeLaCasa]), cada uno con el color y el símbolo de su estado, y «+ Agregar depto», que abre el
/// alta del depto de la vista 11 (N·05) y vuelve a la lista. Tocar un depto lo abre como una casa
/// (C·10): «‹  Grecia 3313 · Depto 3B», con «Registrar visita», sus personas, sus visitas agendadas,
/// «+ Agendar» y, con la hoja arriba, las mismas pestañas que una casa. Un edificio **recién
/// registrado** ([HojaCasa.recienRegistrada]) arranca sumando deptos (N·04) y, con «Seguir», eligiendo
/// uno (N·06): ahí tocar un depto abre directamente «¿Qué pasó?» para ese depto (N·07). El atrás va de a
/// un paso (de C·10 a la lista, de N·06 a N·04) y recién después cierra la hoja.
///
/// **Tras guardar, vuelve al mapa** (decisión de Cristian, 05/11, «Tras guardar»): cuando una acción de
/// la hoja se guarda —el resultado de la visita, el fin de la entrevista, una venta, un cobro, una
/// agenda— la hoja se cierra y queda el mapa libre, con la casa a la vista y su color nuevo
/// (`NavegacionInicioNotifier.volverAlMapa`). Para seguir con la misma casa, se la vuelve a tocar.
class HojaCasa extends ConsumerStatefulWidget {
  const HojaCasa({
    super.key,
    required this.item,
    required this.ahora,
    required this.alCerrar,
    this.alReactivar,
    this.arriba = false,
    this.colportorId,
    this.alAbrirOtra,
    this.recienRegistrada = false,
    this.atras,
    this.fueraDelArea = false,
  });

  final ItemListaUbicacion item;
  final DateTime ahora;

  /// La ✕ de la hoja.
  final VoidCallback alCerrar;

  /// «Reactivar» de E·04; `null` = el aviso va sin acción (la baja por unión de duplicados no se
  /// reactiva, HU-UBI-005).
  final FutureOr<void> Function()? alReactivar;

  /// La hoja está subida (a la mitad): se ve el contenido con pestañas (C·02) y no el resumen (C·01).
  final bool arriba;

  /// UUID del colportor con la sesión iniciada (`created_by` de las altas). Sin él no se ofrece
  /// «+ Agregar persona».
  final String? colportorId;

  /// «Abrir la existente» del aviso de duplicado de «Editar casa» (decisión del 05/11, #652): el
  /// anfitrión (el mapa o la Lista) reemplaza esta hoja por la de esa otra ubicación (él sabe cómo
  /// cerrar la suya antes de abrir la otra). Sin él, la hoja solo se cierra.
  final ValueChanged<String>? alAbrirOtra;

  /// La ubicación se acaba de registrar desde el mapa (vista 41, «Registrar»): un edificio arranca
  /// sumando sus deptos (N·04) y, con «Seguir», eligiendo uno (N·06). Un negocio sigue el alta de
  /// siempre (HU-UBI-007) y abre sus deptos como uno que ya estaba (C·09).
  final bool recienRegistrada;

  /// Dónde deja la hoja su atrás de a un paso (de C·10 a C·09, de N·06 a N·04), cuando quien la monta
  /// ya maneja el atrás del teléfono (el mapa, que con él cierra la hoja): `null` en el valor = el atrás
  /// cierra la hoja. Sin esto, la hoja lo maneja con su propio `PopScope` (la hoja modal de la Lista).
  final ValueNotifier<VoidCallback?>? atras;

  /// La casa quedó fuera del área del colportor (#713, R-UB12): bajo la cabecera va la etiqueta
  /// «FUERA DE TU ÁREA». La casa se usa igual (no se borra nada).
  final bool fueraDelArea;

  @override
  ConsumerState<HojaCasa> createState() => _HojaCasaState();
}

class _HojaCasaState extends ConsumerState<HojaCasa> with BajasDePersonasDelEspacio {
  /// Hay una acción abierta. Es un campo y no solo estado de la UI: la guarda tiene que cortar el
  /// segundo toque aunque llegue antes de que se vuelva a dibujar. La comparten los botones y las filas
  /// de «Visitas agendadas»: un solo destino abierto a la vez (QA #491).
  final _guarda = GuardaDeDestino();

  /// Qué falló en la última acción, para decirlo en la hoja; `null` si nada falló.
  String? _falla;

  /// La pestaña elegida de la hoja arriba.
  PestanaHojaCasa _pestana = PestanaHojaCasa.personas;

  /// «Guardamos a Jorge en este teléfono.» después de un alta (32A·05); `null` si no hay.
  String? _guardada;

  /// Para llevar a la vista el aviso de una falla si la hoja estaba desplazada.
  final _claveFalla = GlobalKey();

  /// El depto elegido en la lista de deptos (C·09): la hoja lo muestra como una casa (C·10).
  Espacio? _depto;

  /// El edificio recién registrado ya pasó de sumar deptos (N·04) a elegir uno (N·06).
  bool _eligiendo = false;

  /// Lo último que la hoja dejó en [HojaCasa.atras] (al irse, lo saca solo si sigue siendo suyo).
  VoidCallback? _atrasDejado;

  final _desplazamiento = ScrollController();

  @override
  void dispose() {
    final atras = widget.atras;
    if (atras != null && identical(atras.value, _atrasDejado)) atras.value = null;
    _desplazamiento.dispose();
    super.dispose();
  }

  /// Un edificio o un negocio: la hoja muestra sus deptos y cada depto es como una casa. Una casa con
  /// más de un espacio activo (un pull que llegó antes de que la unión la pasara a edificio) también:
  /// la app no elige por el colportor (P1 de `452-qa-261111-1635`, regla del 25/10 en #452). No cambia
  /// nada de lo guardado.
  bool get _conDeptos => switch (widget.item.ubicacion.tipo) {
    TipoUbicacion.edificio || TipoUbicacion.negocio => true,
    TipoUbicacion.casa => _casaConVariosEspacios,
  };

  /// La casa tiene más de un espacio activo (mientras no se sabe, no).
  bool get _casaConVariosEspacios =>
      (ref.watch(espaciosDeUbicacionProvider(widget.item.ubicacion.id)).value?.length ?? 0) > 1;

  /// En qué paso está la lista de deptos.
  PasoDeptos get _paso {
    if (!widget.recienRegistrada || widget.item.ubicacion.tipo != TipoUbicacion.edificio) {
      return PasoDeptos.existente;
    }
    return _eligiendo ? PasoDeptos.eligiendo : PasoDeptos.agregando;
  }

  /// El paso para atrás que tiene la hoja, o `null` si el atrás la cierra.
  VoidCallback? get _pasoAtras {
    if (_depto != null) return _volverALosDeptos;
    if (_paso == PasoDeptos.eligiendo) return () => _cambiarDePaso(() => _eligiendo = false);
    return null;
  }

  /// Cambia lo que muestra la hoja (otro depto, otro paso): sin el aviso ni la persona guardada de antes,
  /// en la pestaña Personas y desde arriba.
  void _cambiarDePaso(VoidCallback cambio) {
    setState(() {
      cambio();
      _falla = null;
      _guardada = null;
      _pestana = PestanaHojaCasa.personas;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _desplazamiento.hasClients) _desplazamiento.jumpTo(0);
    });
  }

  /// La «‹» de C·10 y el atrás del teléfono: de vuelta a la lista de deptos.
  void _volverALosDeptos() => _cambiarDePaso(() => _depto = null);

  Future<void> _correr(FutureOr<void> Function() accion, String textoSiFalla) async {
    if (_guarda.ocupada) return;
    _guarda.ocupada = true;
    setState(() {
      _falla = null;
      _guardada = null;
    });
    try {
      await accion();
    } on Object {
      // El detalle del error puede llevar datos de la casa: se avisa en la hoja y no se loguea.
      if (mounted) _falla = textoSiFalla;
    } finally {
      _guarda.ocupada = false;
      if (mounted) {
        setState(() {});
        if (_falla != null) _mostrarLaFalla();
      }
    }
  }

  /// «Reactivamos a María.» (32D·05): dentro de la hoja, como «Guardamos a Jorge…» (un `SnackBar`
  /// quedaría tapado por la hoja modal de la Lista).
  @override
  void avisarReactivada(String texto) => setState(() {
    _falla = null;
    _guardada = texto;
  });

  @override
  void avisarFallaAlReactivar(String texto) {
    setState(() {
      _guardada = null;
      _falla = texto;
    });
    _mostrarLaFalla();
  }

  /// La acción se guardó: el mapa queda libre y la hoja se cierra (ver el comentario de la clase). Es
  /// el shell quien lleva la pestaña Mapa a la vista, también si esta hoja es la modal de la Lista.
  void _volverAlMapa() {
    ref.read(navegacionInicioProvider.notifier).volverAlMapa(widget.item.ubicacion.id);
    widget.alCerrar();
  }

  /// La hoja se desplaza: si el aviso de la falla quedó fuera de la vista, se lo trae.
  void _mostrarLaFalla() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final contexto = _claveFalla.currentContext;
      if (!mounted || contexto == null) return;
      unawaited(Scrollable.ensureVisible(contexto, duration: const Duration(milliseconds: 150)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final direccion = FormatoUbicaciones.direccion(widget.item.ubicacion);
    final depto = _depto;
    final (cabecera, cuerpo) = _conDeptos && depto == null
        ? _deptos(direccion)
        : _casa(direccion, depto);
    final hoja = SingleChildScrollView(
      controller: _desplazamiento,
      child: Semantics(
        container: true,
        // Cada pieza (el título, la ✕, la persona, la nota, los botones) es su propio nodo: sin esto
        // el lector de pantalla las leería como una sola cosa y «Registrar visita» no sería un botón.
        explicitChildNodes: true,
        liveRegion: true,
        label: TextosMapaUbicaciones.vistaPrevia,
        child: Padding(
          key: ClavesMapaUbicaciones.vistaPrevia,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              cabecera,
              if (widget.fueraDelArea) ...[
                const SizedBox(height: 6),
                const Align(alignment: Alignment.centerLeft, child: EtiquetaFueraDelArea()),
              ],
              const SizedBox(height: 10),
              cuerpo,
            ],
          ),
        ),
      ),
    );
    final pasoAtras = _pasoAtras;
    final atras = widget.atras;
    if (atras != null) {
      // Lo lee quien maneja el atrás del teléfono (el mapa) cuando lo tocan: nadie escucha el cambio.
      _atrasDejado = pasoAtras;
      atras.value = pasoAtras;
      return hoja;
    }
    return PopScope(
      canPop: pasoAtras == null,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _pasoAtras?.call();
      },
      child: hoja,
    );
  }

  /// La hoja de una casa (C·01 y C·02) o, con [depto], la de un depto como una casa (C·10).
  (Widget, Widget) _casa(String direccion, Espacio? depto) {
    final item = widget.item;
    final ubicacion = item.ubicacion;
    final clave = (ubicacionId: ubicacion.id, tipo: ubicacion.tipo, espacioId: depto?.id);
    final contexto = ref.watch(contextoDeLaCasaProvider(clave));
    final cuerpo = contexto.when(
      skipLoadingOnReload: true,
      skipError: true,
      data: (datos) => widget.arriba && datos.espacioId != null
          ? _Arriba(
              item: item,
              contexto: datos,
              ocupado: _guarda.ocupada,
              guarda: _guarda,
              falla: _falla,
              claveFalla: _claveFalla,
              guardada: _guardada,
              pestana: _pestana,
              colportorId: widget.colportorId,
              alReactivar: widget.alReactivar,
              ahora: widget.ahora,
              agendasDelEspacio: depto?.id,
              alRegistrarVisita: _registrarVisita(datos.espacioId),
              alAgendar: _agendar(datos),
              alCobrar: _cobrar(datos),
              alCobrarDeOtraCasa: _cobrarDeOtraCasa(),
              alVolverAlMapa: _volverAlMapa,
              alAbrirFicha: _abrirFicha(datos),
              alAgregarPersona: _agregarPersona(datos),
              bajas: _bajas(datos.espacioId!),
              alElegirPestana: (pestana) => setState(() {
                _pestana = pestana;
                _guardada = null;
              }),
            )
          : depto != null && datos.espacioId != null
          ? _ResumenDelDepto(
              item: item,
              contexto: datos,
              ocupado: _guarda.ocupada,
              guarda: _guarda,
              falla: _falla,
              claveFalla: _claveFalla,
              guardada: _guardada,
              alReactivar: widget.alReactivar,
              ahora: widget.ahora,
              colportorId: widget.colportorId,
              alRegistrarVisita: _registrarVisita(datos.espacioId),
              alAgendar: _agendar(datos),
              alCobrar: _cobrar(datos),
              alCobrarDeOtraCasa: _cobrarDeOtraCasa(),
              alVolverAlMapa: _volverAlMapa,
              alSumar: _sumarUnLibro(datos),
              alAbrirFicha: _abrirFicha(datos),
              alAgregarPersona: _agregarPersona(datos),
              bajas: _bajas(datos.espacioId!),
              agendasDelEspacio: depto.id,
            )
          : _Resumen(
              item: item,
              contexto: datos,
              ocupado: _guarda.ocupada,
              guarda: _guarda,
              falla: _falla,
              claveFalla: _claveFalla,
              alReactivar: widget.alReactivar,
              ahora: widget.ahora,
              colportorId: widget.colportorId,
              alRegistrarVisita: _registrarVisita(datos.espacioId),
              alAgendar: _agendar(datos),
              alCobrar: _cobrar(datos),
              alCobrarDeOtraCasa: _cobrarDeOtraCasa(),
              alVolverAlMapa: _volverAlMapa,
              alSumar: _sumarUnLibro(datos),
            ),
      error: (_, _) => AvisoHojaCasa.errorAlLeer(
        alReintentar: () => ref.invalidate(contextoDeLaCasaProvider(clave)),
        lugar: depto != null
            ? TextosEstadosHojaCasa.esteDepto
            : TextosEstadosHojaCasa.esteLugar(ubicacion.tipo),
      ),
      loading: () => const CargandoHojaCasa(),
    );
    // Con el contexto sin llegar (cargando o error) el subtítulo va vacío (canvas, E·01 y E·02); una
    // casa de baja ya sabe qué decir.
    final leido = contexto.asData?.value;
    final String subtitulo;
    if (leido == null) {
      subtitulo = '';
    } else if (depto != null) {
      // C·10: «Cobranza pendiente · piso 3», el estado del depto y no el del edificio.
      final resumen = ref.watch(resumenDeLosDeptosProvider(_claveResumen)).value?[depto.id];
      subtitulo = FormatoDeptosDeLaCasa.subtituloDelDepto(depto, resumen, widget.ahora);
    } else {
      subtitulo = FormatoHojaCasa.subtitulo(
        item,
        widget.ahora,
        // Solo se sabe en una casa con su espacio leído.
        sinSaldo:
            leido.espacioId != null &&
            leido.personas.every((p) => leido.saldoDe(p.persona.id) == null),
      );
    }
    final cabecera = _Cabecera(
      direccion: depto == null ? direccion : FormatoDeptosDeLaCasa.tituloDelDepto(direccion, depto),
      subtitulo: subtitulo,
      alCerrar: widget.alCerrar,
      tipo: ubicacion.tipo,
      // En el depto (C·10) el título es el depto: el edificio se edita desde su lista (C·09).
      alEditar: depto == null ? _editarCasa() : null,
      alVolver: depto == null ? null : _volverALosDeptos,
    );
    return (cabecera, cuerpo);
  }

  ClaveResumenDeLosDeptos get _claveResumen =>
      (ubicacionId: widget.item.ubicacion.id, colportorId: widget.colportorId);

  /// La hoja de un edificio o un negocio con sus deptos (C·09) o, recién registrado, sumándolos (N·04)
  /// y eligiendo uno (N·06).
  (Widget, Widget) _deptos(String direccion) {
    final item = widget.item;
    final ubicacion = item.ubicacion;
    final espacios = ref.watch(espaciosDeUbicacionProvider(ubicacion.id));
    final resumenes = ref.watch(resumenDeLosDeptosProvider(_claveResumen));
    final paso = _paso;
    final distancia = item.distanciaMetros;
    final lejos = !item.esBaja && CercaniaDeLaCasa.estaLejos(distancia);
    final cuerpo = espacios.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      data: (todos) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (item.esBaja)
            AvisoHojaCasa.dadaDeBaja(alReactivar: widget.alReactivar, tipo: ubicacion.tipo),
          if (lejos && distancia != null) AvisoHojaCasa.lejos(metros: distancia),
          if (_falla != null)
            AvisoAlta(key: _claveFalla, color: ColoresAlta.rojo, glyph: '!', texto: _falla!),
          // Las cobranzas de otra casa que se cobran en esta ubicación (su alternativa, vista 22D·01): no
          // son de ningún depto, así que se ven acá, en la lista, y no solo al abrir uno.
          if (widget.colportorId != null && !item.esBaja && paso == PasoDeptos.existente)
            VisitasAgendadasDeLaCasa(
              colportorId: widget.colportorId!,
              ubicacionId: ubicacion.id,
              ahora: widget.ahora,
              guarda: _guarda,
              soloDeOtrasCasas: true,
              alCobrarDeOtraCasa: _cobrarDeOtraCasa(),
            ),
          DeptosDeLaCasa(
            espacios: [for (final grupo in AgrupadorEspacios.porPiso(todos)) ...grupo.espacios],
            resumenes: resumenes.hasError ? null : resumenes.value,
            paso: paso,
            ahora: widget.ahora,
            ocupado: _guarda.ocupada,
            alElegir: _elegirDepto(),
            alAgregar: _agregarDepto(),
            alSeguir: paso == PasoDeptos.agregando
                ? () => _cambiarDePaso(() => _eligiendo = true)
                : null,
            // «Volver» de N·04 cierra la hoja como la ✕ (P1 de `452-impl-261111-1400`).
            alVolver: paso == PasoDeptos.agregando ? widget.alCerrar : null,
          ),
        ],
      ),
      error: (_, _) => ErrorDeptosDeLaCasa(
        alReintentar: () => ref.invalidate(espaciosDeUbicacionProvider(ubicacion.id)),
      ),
      loading: () => const CargandoHojaCasa(),
    );
    final cabecera = _Cabecera(
      direccion: paso == PasoDeptos.agregando
          ? TextosDeptosDeLaCasa.edificioEn(direccion)
          : direccion,
      // N·04 no lleva línea abajo (el canvas pone ahí «Sumá los deptos…», que va en el cuerpo); con los
      // deptos sin leer, vacía (E·01 y E·02).
      subtitulo: paso == PasoDeptos.agregando || !espacios.hasValue
          ? ''
          : FormatoDeptosDeLaCasa.subtitulo(
              item,
              cantidad: espacios.value?.length,
              recienRegistrado: paso != PasoDeptos.existente,
            ),
      alCerrar: widget.alCerrar,
      tipo: ubicacion.tipo,
      alEditar: _editarCasa(),
    );
    return (cabecera, cuerpo);
  }

  /// Las bajas de personas del espacio [espacioId] (32D·04), con la casa de baja solo para ver.
  List<Widget> _bajas(String espacioId) => [
    for (final pieza in piezasDeBajas(
      espacioId: espacioId,
      // Con la casa de baja las bajas se ven y no se reactivan.
      puedeReactivar: !widget.item.esBaja,
      ahora: widget.ahora,
      // La hoja ya trae su aire a los costados.
      margen: 0,
    ))
      pieza(),
  ];

  /// Tocar un depto: en un edificio que ya estaba (C·09) lo abre como una casa (C·10); recién
  /// registrado (N·04 y N·06) abre «¿Qué pasó?» para ese depto (N·07), como «Registrar visita» (sin
  /// destino, o con la casa de baja, no se toca).
  ValueChanged<Espacio>? _elegirDepto() {
    if (_paso == PasoDeptos.existente) {
      return (espacio) {
        // Una acción a la vez: con otra abierta, el toque no cambia la hoja de abajo.
        if (_guarda.ocupada) return;
        _cambiarDePaso(() => _depto = espacio);
      };
    }
    if (ref.watch(registrarVisitaDesdeLaCasaProvider) == null || widget.item.esBaja) return null;
    return (espacio) => _registrarVisita(espacio.id)?.call();
  }

  /// «+ Agregar depto» (N·04, N·06 y C·09): el alta del depto de la vista 11 (N·05) con la ubicación
  /// puesta; al volver, la lista se vuelve a leer. Con «Ver depto 2A ›» del número repetido (11·03), en
  /// un edificio que ya estaba se abre ese depto (C·10); recién registrado, el depto ya está a la vista
  /// en la lista. `null` si no se ofrece: la casa de baja o sin saber quién es el colportor. Con la
  /// cuenta restringida no se abre.
  VoidCallback? _agregarDepto() {
    final colportorId = widget.colportorId;
    if (colportorId == null || widget.item.esBaja) return null;
    // Una casa con varios espacios se muestra como un edificio, pero no se le suman deptos: eso cambiaría
    // lo guardado (P1 de `452-qa-261111-1635`).
    if (widget.item.ubicacion.tipo == TipoUbicacion.casa) return null;
    return () => _correr(() async {
      if (frenaPorCuentaRestringida(context, ref)) return;
      final ubicacionId = widget.item.ubicacion.id;
      SalidaHojaDepto? salida;
      try {
        salida = await mostrarHojaDepto(
          context,
          ubicacion: widget.item.ubicacion,
          colportorId: colportorId,
        );
      } finally {
        // «Agregar y cargar otro» suma deptos sin cerrar: se vuelve a leer siempre.
        if (mounted) ref.invalidate(espaciosDeUbicacionProvider(ubicacionId));
      }
      if (!mounted || _paso != PasoDeptos.existente) return;
      if (salida case VerDeptoElegido(:final espacioId)) {
        final todos = await ref.read(espaciosDeUbicacionProvider(ubicacionId).future);
        if (!mounted) return;
        for (final espacio in todos) {
          if (espacio.id == espacioId) _cambiarDePaso(() => _depto = espacio);
        }
      }
    }, TextosDeptosDeLaCasa.noPudimosAbrirAlta);
  }

  /// Lo que hace «Editar casa», o `null` si no se ofrece: sin saber quién es el colportor, o con la
  /// casa de baja (esa se reactiva, no se edita). Abre la vista 07 con la ubicación de la casa y, al
  /// guardar o cancelar, **vuelve a esta hoja**, que sigue abierta (si se dio de baja, o si se eligió
  /// «Abrir la existente», se cierra y en ese caso [alAbrirOtra] abre la otra): la casa se lee de la lista viva y
  /// muestra la dirección nueva sin cerrar la hoja ni mover el mapa. Comparte la guarda de las demás
  /// acciones (un doble toque abre una sola edición). Con la cuenta restringida no se abre otra edición.
  VoidCallback? _editarCasa() {
    final colportorId = widget.colportorId;
    if (colportorId == null || widget.item.esBaja) return null;
    final abrir = ref.watch(abridorEdicionUbicacionProvider);
    return () => _correr(() async {
      if (frenaPorCuentaRestringida(context, ref)) return;
      final salida = await abrir(
        context,
        colportorId: colportorId,
        ubicacionId: widget.item.ubicacion.id,
      );
      // Se dio de baja desde la 07 (09·01): la casa ya no está activa, así que la hoja no vuelve con
      // sus acciones (Registrar visita, Editar casa); se cierra, como el resto de la salida del mapa.
      if (salida is UbicacionBajaRealizada && mounted) widget.alCerrar();
      // «Abrir la existente»: la edición no se guardó y se abre esa otra casa, como en la vista 10.
      if (salida is UbicacionExistenteElegida && mounted) {
        final abrirOtra = widget.alAbrirOtra;
        if (abrirOtra == null) {
          widget.alCerrar();
        } else {
          abrirOtra(salida.ubicacionId);
        }
      }
    }, TextosEspacios.noPudimosAbrirEdicion);
  }

  /// Lo que hace «Registrar visita» en el espacio [espacioId] (el de la casa, o el depto elegido), o
  /// `null` si no se ofrece: sin destino enganchado, o con la casa de baja (no se registra nada en una
  /// casa dada de baja).
  VoidCallback? _registrarVisita(String? espacioId) {
    final destino = ref.watch(registrarVisitaDesdeLaCasaProvider);
    if (destino == null || widget.item.esBaja) return null;
    return () => _correr(() async {
      final resuelta = await destino((
        ubicacionId: widget.item.ubicacion.id,
        espacioId: espacioId,
        agendaId: null,
      ));
      // Se guardó o siguió a otro flujo: la hoja de la casa se va y el mapa queda libre, con el color
      // nuevo.
      if (resuelta == true && mounted) _volverAlMapa();
    }, TextosHojaCasa.noPudimosAbrirVisita);
  }

  /// Lo que hace «+ Agendar», o `null` si no se ofrece: sin destino enganchado, con la casa de baja o
  /// sin saber quién es el colportor. Abre «Agendar visita» con la casa y su espacio ya puestos y, como
  /// «Programar entrevista» de «¿Qué pasó?», pregunta con quién es la cita (`mostrarHojaConQuienParaProgramar`):
  /// con **una** sola persona va con ella; con **varias**, el selector de R·02; sin personas, queda
  /// «Sin persona». En un edificio sin depto elegido (todavía no hay espacio) el botón se ve y, al
  /// tocarlo, avisa que el depto se elige antes, como «Registrar visita» (decisiones del 29/10, #491).
  VoidCallback? _agendar(ContextoDeLaCasa contexto) {
    final destino = ref.watch(programarEntrevistaDesdeLaCasaProvider);
    final colportorId = widget.colportorId;
    if (destino == null || widget.item.esBaja || colportorId == null) return null;
    return () => _correr(() async {
      final espacioId = contexto.espacioId;
      if (espacioId == null) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(TextosRegistrarVisita.edificioSinDeptoParaAgendar)),
          );
        return;
      }
      final eleccion = await mostrarHojaConQuienParaProgramar(
        context,
        espacioId: espacioId,
        colportorId: colportorId,
      );
      if (eleccion == null || !mounted) return;
      final agendada = await destino((
        ubicacionId: widget.item.ubicacion.id,
        espacioId: espacioId,
        espacioPersonaId: eleccion.espacioPersonaId,
        personaId: switch (eleccion) {
          CitaConPersona(:final persona) => persona.personaId,
          CitaSinPersona() => null,
        },
      ));
      // Agendada: el mapa queda libre con la casa en su color nuevo (si se canceló, la hoja sigue).
      if (agendada == true && mounted) _volverAlMapa();
    }, TextosAgenda.noPudimosAbrir);
  }

  /// Lo que hace tocar a la persona [personaId] (abrir su ficha, 32B), o `null` si no se ofrece: sin
  /// destino enganchado la fila no se toca. Se puede abrir con la casa dada de baja (es solo ver).
  /// La ficha recibe el nombre de pila que la fila ya tiene ([nombre] vacío = sin nombre).
  VoidCallback? Function(Persona persona) _abrirFicha(ContextoDeLaCasa contexto) {
    final destino = ref.watch(fichaDePersonaDesdeLaCasaProvider);
    final espacioId = contexto.espacioId;
    return (persona) {
      if (destino == null || espacioId == null) return null;
      final pila = persona.nombre.trim();
      final completo = FormatoPersonas.nombreCompleto(persona);
      return () => _correr(
        () => destino((
          personaId: persona.id,
          espacioId: espacioId,
          nombre: pila.isEmpty ? null : pila,
          nombreCompleto: completo.isEmpty ? null : completo,
        )),
        TextosPestanasHojaCasa.noPudimosAbrirFicha,
      );
    };
  }

  /// Lo que hace «+ Agregar persona»: abre el alta corta (32A) con el espacio puesto; al volver con una
  /// persona nueva la pestaña lo dice (32A·05). `null` si no se ofrece: la casa está dada de baja, no
  /// hay espacio o no se sabe quién es el colportor.
  VoidCallback? _agregarPersona(ContextoDeLaCasa contexto) {
    final espacioId = contexto.espacioId;
    final colportorId = widget.colportorId;
    if (espacioId == null || colportorId == null || widget.item.esBaja) return null;
    return () => _correr(() async {
      // Con la cuenta restringida mientras la hoja estaba abierta no se da de alta a nadie.
      if (frenaPorCuentaRestringida(context, ref)) return;
      final nueva = await AltaPersonaPage.abrir(
        context,
        espacioId: espacioId,
        colportorId: colportorId,
      );
      if (nueva != null && mounted) _guardada = TextosPersonas.guardada(nueva.persona.nombre);
    }, TextosPestanasHojaCasa.noPudimosAbrirAlta);
  }

  /// Lo que hace «Sumar un libro» (42B·09A, «Venta crece») de la persona [personaId], o `null` si no
  /// se ofrece: sin destino o con la casa de baja. Comparte la guarda de una acción a la vez.
  VoidCallback? Function(String personaId) _sumarUnLibro(ContextoDeLaCasa contexto) {
    final destino = ref.watch(sumarUnLibroDesdeLaCasaProvider);
    return (personaId) {
      if (destino == null || widget.item.esBaja) return null;
      return () => _correr(() async {
        // Con la cuenta restringida mientras la hoja estaba abierta no se vende.
        if (frenaPorCuentaRestringida(context, ref)) return;
        final sumado = await destino((
          ubicacionId: widget.item.ubicacion.id,
          espacioId: contexto.espacioId,
          personaId: personaId,
        ));
        // Sumado: el mapa queda libre con la casa en su color nuevo (si no, la hoja sigue).
        if (sumado is VentaRegistradaEnLaCasa && mounted) _volverAlMapa();
      }, TextosVentaQueCrece.noPudimosAbrir);
    };
  }

  /// Lo que hace «$ Cobrar» de una cobranza de otra casa que se cobra en esta ubicación (su alternativa,
  /// vista 22D·01): abre el cobro de esa persona en **su** casa, no en esta. `null` si no se ofrece.
  VoidCallback? Function(ItemAgenda item) _cobrarDeOtraCasa() {
    final destino = ref.watch(cobrarDesdeLaCasaProvider);
    return (item) {
      final personaId = item.personaId;
      final casa = item.casa;
      if (destino == null || widget.item.esBaja || personaId == null || casa == null) return null;
      return () => _correr(() async {
        final cobrado = await destino((
          ubicacionId: casa.ubicacionId,
          espacioId: item.agenda.espacioId,
          personaId: personaId,
        ));
        if ((cobrado == true || cobrado is CobranzaAnotadaSinCobro) && mounted) _volverAlMapa();
      }, TextosHojaCasa.noPudimosAbrirCobro);
    };
  }

  /// Lo que hace «$ Cobrar» de la persona [personaId], o `null` si no se ofrece.
  VoidCallback? Function(String personaId) _cobrar(ContextoDeLaCasa contexto) {
    final destino = ref.watch(cobrarDesdeLaCasaProvider);
    return (personaId) {
      if (destino == null || widget.item.esBaja) return null;
      return () => _correr(() async {
        final cobrado = await destino((
          ubicacionId: widget.item.ubicacion.id,
          espacioId: contexto.espacioId,
          personaId: personaId,
        ));
        // Cobrado, o sin cobro pero con la visita «Cobranza» ya anotada (03/11): el mapa queda libre con
        // la casa en su color nuevo. Si no se cobró ni se anotó nada, la hoja sigue.
        if ((cobrado == true || cobrado is CobranzaAnotadaSinCobro) && mounted) _volverAlMapa();
      }, TextosHojaCasa.noPudimosAbrirCobro);
    };
  }
}

/// El título (la dirección), la ✕ y la línea de abajo.
class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.direccion,
    required this.subtitulo,
    required this.alCerrar,
    required this.alEditar,
    required this.tipo,
    this.alVolver,
  });

  final String direccion;

  /// La «‹» de C·10 («‹  Grecia 3313 · Depto 3B»), que vuelve a la lista de deptos; `null` = no va.
  final VoidCallback? alVolver;

  /// El tipo de la ubicación: el rótulo de «Editar …» lo sigue (casa, edificio o negocio).
  final TipoUbicacion tipo;
  final String subtitulo;
  final VoidCallback alCerrar;

  /// El botón «Editar …» junto a la dirección; `null` = no se ofrece.
  final VoidCallback? alEditar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (alVolver != null)
              Semantics(
                button: true,
                label: TextosDeptosDeLaCasa.volverALosDeptos,
                onTap: alVolver,
                child: ExcludeSemantics(
                  child: InkResponse(
                    key: ClavesDeptosDeLaCasa.volver,
                    onTap: alVolver,
                    radius: 24,
                    // 48×48 dp: la zona de toque mínima (QA #705).
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '‹',
                          style: TextStyle(fontSize: 30, height: 1, color: ColoresLista.tinta),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              // Con el botón la fila mide lo mismo que la ✕ (48 dp) y la dirección queda centrada en
              // ella (lo mismo que 12 dp de aire arriba), así que el botón no le suma alto; sin él, el
              // aire de siempre.
              child: Padding(
                padding: EdgeInsets.only(top: alEditar == null ? 12 : 0),
                // «Editar casa» (decisión de Cristian, 04/11; con el lápiz y el rótulo del tipo,
                // decisión del 05/11, #652) va junto a la dirección y, si no entra a su lado (texto
                // grande, calle larga), pasa abajo: ni la dirección ni el botón se recortan.
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        direccion,
                        key: ClavesHojaCasa.titulo,
                        style: const TextStyle(
                          fontFamily: 'SourceSerif4',
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: ColoresLista.tinta,
                        ),
                      ),
                    ),
                    if (alEditar != null)
                      Semantics(
                        button: true,
                        label: TextosHojaCasa.editarDe(tipo, direccion),
                        onTap: alEditar,
                        excludeSemantics: true,
                        child: TextButton.icon(
                          key: ClavesHojaCasa.editar,
                          onPressed: alEditar,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(TextosHojaCasa.editar(tipo)),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: ColoresAlta.azul,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            // El texto del tema (con su tipografía): un `TextStyle` suelto caería en
                            // la de sistema, más ancha.
                            textStyle: Theme.of(
                              context,
                            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Semantics(
              button: true,
              label: TextosMapaUbicaciones.cerrarVistaPrevia,
              onTap: alCerrar,
              child: ExcludeSemantics(
                child: InkResponse(
                  key: ClavesMapaUbicaciones.cerrarVistaPrevia,
                  onTap: alCerrar,
                  radius: 24,
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(Icons.close, size: 20, color: ColoresLista.grisTexto),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (subtitulo.isNotEmpty)
          Text(
            subtitulo,
            key: ClavesHojaCasa.subtitulo,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              height: 1.4,
              color: ColoresLista.grisTexto,
            ),
          ),
      ],
    );
  }
}

/// El resumen: los avisos que correspondan, la persona, la nota y «Registrar visita».
class _Resumen extends ConsumerWidget {
  const _Resumen({
    required this.item,
    required this.contexto,
    required this.ocupado,
    required this.guarda,
    required this.falla,
    required this.claveFalla,
    required this.alReactivar,
    required this.ahora,
    required this.colportorId,
    required this.alRegistrarVisita,
    required this.alAgendar,
    required this.alCobrar,
    required this.alCobrarDeOtraCasa,
    required this.alVolverAlMapa,
    required this.alSumar,
  });

  final ItemListaUbicacion item;
  final ContextoDeLaCasa contexto;
  final bool ocupado;
  final GuardaDeDestino guarda;
  final String? falla;
  final GlobalKey claveFalla;
  final FutureOr<void> Function()? alReactivar;
  final DateTime ahora;
  final String? colportorId;
  final VoidCallback? alRegistrarVisita;
  final VoidCallback? alAgendar;
  final VoidCallback? Function(String personaId) alCobrar;

  /// «$ Cobrar» de una cobranza de otra casa que se cobra en esta ubicación (vista 22D·01).
  final VoidCallback? Function(ItemAgenda item) alCobrarDeOtraCasa;

  /// Cierra la hoja y deja el mapa libre (22C·03).
  final VoidCallback alVolverAlMapa;

  /// «Sumar un libro» (42B·09A) de la persona; `null` = no se ofrece.
  final VoidCallback? Function(String personaId) alSumar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final persona = contexto.personaDestacada;
    final nota = contexto.nota;
    final distancia = item.distanciaMetros;
    final lejos = !item.esBaja && CercaniaDeLaCasa.estaLejos(distancia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (item.esBaja)
          AvisoHojaCasa.dadaDeBaja(alReactivar: alReactivar, tipo: item.ubicacion.tipo),
        if (lejos && distancia != null) AvisoHojaCasa.lejos(metros: distancia),
        if (colportorId != null && !item.esBaja)
          AvisoErrorVisitasAgendadas(colportorId: colportorId!, ubicacionId: item.ubicacion.id),
        if (persona != null)
          FilaPersonaDeLaCasa(
            persona: persona.persona,
            saldoCentavos: contexto.saldoDe(persona.persona.id),
            cuota: contexto.cuotaQueTocaDe(persona.persona.id),
            ahora: ahora,
            alCobrar: alCobrar(persona.persona.id),
            ocupada: ocupado,
          ),
        // 42B·09A: debajo de la persona, solo si tiene una venta abierta (sin ella no deja hueco).
        if (persona != null &&
            !item.esBaja &&
            alSumar(persona.persona.id) != null &&
            (ref.watch(ventasAbiertasDeProvider(persona.persona.id)).value?.isNotEmpty ?? false))
          FilaSumarUnLibro(
            personaId: persona.persona.id,
            nombre: persona.persona.nombre,
            alTocar: alSumar(persona.persona.id),
            ocupada: ocupado,
          ),
        if (nota != null) FilaNotaDelLugar(nota: nota),
        if (colportorId != null && !item.esBaja)
          VisitasAgendadasDeLaCasa(
            colportorId: colportorId!,
            ubicacionId: item.ubicacion.id,
            ahora: ahora,
            guarda: guarda,
            alCobrarDeOtraCasa: alCobrarDeOtraCasa,
            alVolverAlMapa: alVolverAlMapa,
          ),
        if (falla != null)
          AvisoAlta(key: claveFalla, color: ColoresAlta.rojo, glyph: '!', texto: falla!),
        if (alRegistrarVisita != null)
          BotonRegistrarVisita(alPresionar: alRegistrarVisita!, ocupado: ocupado),
        if (alAgendar != null) BotonAgendarDeLaCasa(alPresionar: alAgendar!, ocupado: ocupado),
      ],
    );
  }
}

/// La hoja subida (C·02): los avisos que correspondan, «Registrar visita», las pestañas y el contenido
/// de la elegida.
class _Arriba extends ConsumerWidget {
  const _Arriba({
    required this.item,
    required this.contexto,
    required this.ocupado,
    required this.guarda,
    required this.falla,
    required this.claveFalla,
    required this.guardada,
    required this.pestana,
    required this.colportorId,
    required this.alReactivar,
    required this.ahora,
    required this.alRegistrarVisita,
    required this.alAgendar,
    required this.alCobrar,
    required this.alCobrarDeOtraCasa,
    required this.alVolverAlMapa,
    required this.alAbrirFicha,
    required this.alAgregarPersona,
    required this.bajas,
    required this.alElegirPestana,
    this.agendasDelEspacio,
  });

  /// Con un depto elegido (C·10), las visitas agendadas que se ven son solo las de ese depto.
  final String? agendasDelEspacio;

  final ItemListaUbicacion item;
  final ContextoDeLaCasa contexto;
  final bool ocupado;
  final GuardaDeDestino guarda;
  final String? falla;
  final GlobalKey claveFalla;
  final String? guardada;
  final PestanaHojaCasa pestana;
  final String? colportorId;
  final FutureOr<void> Function()? alReactivar;
  final DateTime ahora;
  final VoidCallback? alRegistrarVisita;
  final VoidCallback? alAgendar;
  final VoidCallback? Function(String personaId) alCobrar;

  /// «$ Cobrar» de una cobranza de otra casa que se cobra en esta ubicación (vista 22D·01).
  final VoidCallback? Function(ItemAgenda item) alCobrarDeOtraCasa;

  /// Cierra la hoja y deja el mapa libre (22C·03).
  final VoidCallback alVolverAlMapa;
  final VoidCallback? Function(Persona persona) alAbrirFicha;
  final VoidCallback? alAgregarPersona;

  /// «Mostrar bajas» y las bajas de la pestaña Personas (32D·04).
  final List<Widget> bajas;
  final ValueChanged<PestanaHojaCasa> alElegirPestana;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final distancia = item.distanciaMetros;
    final lejos = !item.esBaja && CercaniaDeLaCasa.estaLejos(distancia);
    final historial = ref.watch(pestanaHistorialDeLaCasaProvider);
    final notas = ref.watch(pestanaNotasDeLaCasaProvider);
    final disponibles = [
      PestanaHojaCasa.personas,
      if (historial != null) PestanaHojaCasa.historial,
      if (notas != null) PestanaHojaCasa.notas,
    ];
    final elegida = disponibles.contains(pestana) ? pestana : PestanaHojaCasa.personas;
    final espacioId = contexto.espacioId!;
    final paraLaPestana = (
      ubicacionId: item.ubicacion.id,
      espacioId: espacioId,
      direccion: FormatoUbicaciones.direccion(item.ubicacion),
      colportorId: colportorId,
      esBaja: item.esBaja,
      esDepto: agendasDelEspacio != null,
    );
    final nota = contexto.nota;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (item.esBaja)
          AvisoHojaCasa.dadaDeBaja(alReactivar: alReactivar, tipo: item.ubicacion.tipo),
        if (lejos && distancia != null) AvisoHojaCasa.lejos(metros: distancia),
        if (colportorId != null && !item.esBaja)
          AvisoErrorVisitasAgendadas(colportorId: colportorId!, ubicacionId: item.ubicacion.id),
        if (falla != null)
          AvisoAlta(key: claveFalla, color: ColoresAlta.rojo, glyph: '!', texto: falla!),
        // El mismo orden que el resumen (23B·10): la lista, «Registrar visita» y «+ Agendar».
        if (colportorId != null && !item.esBaja)
          VisitasAgendadasDeLaCasa(
            colportorId: colportorId!,
            ubicacionId: item.ubicacion.id,
            ahora: ahora,
            guarda: guarda,
            alCobrarDeOtraCasa: alCobrarDeOtraCasa,
            alVolverAlMapa: alVolverAlMapa,
            espacioId: agendasDelEspacio,
          ),
        if (alRegistrarVisita != null)
          BotonRegistrarVisita(alPresionar: alRegistrarVisita!, ocupado: ocupado),
        if (alAgendar != null) BotonAgendarDeLaCasa(alPresionar: alAgendar!, ocupado: ocupado),
        PestanasDeLaHoja(pestanas: disponibles, elegida: elegida, alElegir: alElegirPestana),
        switch (elegida) {
          PestanaHojaCasa.personas => PestanaPersonasDeLaCasa(
            filas: [
              for (final p in contexto.personas)
                (
                  persona: p,
                  saldoCentavos: contexto.saldoDe(p.persona.id),
                  cuota: contexto.cuotaQueTocaDe(p.persona.id),
                  detalle: switch (contexto.ultimaEntrevistaDe[p.persona.id]) {
                    final fecha? => TextosPestanasHojaCasa.entrevistaDada(fecha),
                    null => null,
                  },
                  alCobrar: alCobrar(p.persona.id),
                  alAbrir: alAbrirFicha(p.persona),
                ),
            ],
            alAgregar: alAgregarPersona,
            ocupada: ocupado,
            guardada: guardada,
            ahora: ahora,
            bajas: bajas,
          ),
          PestanaHojaCasa.historial => historial!(context, paraLaPestana),
          PestanaHojaCasa.notas => notas!(context, paraLaPestana),
        },
        // Hasta que llegue la pestaña Notas (#447) la nota más reciente del lugar sigue a la vista, como
        // en el resumen: subir la hoja no puede esconder lo que ya se veía.
        if (notas == null && nota != null) FilaNotaDelLugar(nota: nota),
      ],
    );
  }
}

/// El depto como una casa (C·10 «Depto: como una casa»): los avisos que correspondan, «Registrar
/// visita», «PERSONAS» con todas las personas del depto («$ Cobrar» en la que debe, «+ Agregar
/// persona»), «Sumar un libro» de la que tiene una venta abierta, las visitas agendadas del depto y
/// «+ Agendar». Arriba de las personas, la nota del depto («NOTA DEL DEPTO» con «Editar», o «+ Agregar una
/// nota»; vista 11, 11N, #290).
class _ResumenDelDepto extends ConsumerWidget {
  const _ResumenDelDepto({
    required this.item,
    required this.contexto,
    required this.ocupado,
    required this.guarda,
    required this.falla,
    required this.claveFalla,
    required this.guardada,
    required this.alReactivar,
    required this.ahora,
    required this.colportorId,
    required this.alRegistrarVisita,
    required this.alAgendar,
    required this.alCobrar,
    required this.alCobrarDeOtraCasa,
    required this.alVolverAlMapa,
    required this.alSumar,
    required this.alAbrirFicha,
    required this.alAgregarPersona,
    required this.bajas,
    required this.agendasDelEspacio,
  });

  /// El depto: las visitas agendadas que se ven son solo las suyas.
  final String agendasDelEspacio;

  final ItemListaUbicacion item;
  final ContextoDeLaCasa contexto;
  final bool ocupado;
  final GuardaDeDestino guarda;
  final String? falla;
  final GlobalKey claveFalla;
  final String? guardada;
  final FutureOr<void> Function()? alReactivar;
  final DateTime ahora;
  final String? colportorId;
  final VoidCallback? alRegistrarVisita;
  final VoidCallback? alAgendar;
  final VoidCallback? Function(String personaId) alCobrar;

  /// «$ Cobrar» de una cobranza de otra casa que se cobra en esta ubicación (vista 22D·01).
  final VoidCallback? Function(ItemAgenda item) alCobrarDeOtraCasa;

  /// Cierra la hoja y deja el mapa libre (22C·03).
  final VoidCallback alVolverAlMapa;
  final VoidCallback? Function(String personaId) alSumar;
  final VoidCallback? Function(Persona persona) alAbrirFicha;
  final VoidCallback? alAgregarPersona;
  final List<Widget> bajas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final distancia = item.distanciaMetros;
    final lejos = !item.esBaja && CercaniaDeLaCasa.estaLejos(distancia);
    final destacada = contexto.personaDestacada;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (item.esBaja)
          AvisoHojaCasa.dadaDeBaja(alReactivar: alReactivar, tipo: item.ubicacion.tipo),
        if (lejos && distancia != null) AvisoHojaCasa.lejos(metros: distancia),
        if (colportorId != null && !item.esBaja)
          AvisoErrorVisitasAgendadas(colportorId: colportorId!, ubicacionId: item.ubicacion.id),
        if (falla != null)
          AvisoAlta(key: claveFalla, color: ColoresAlta.rojo, glyph: '!', texto: falla!),
        if (alRegistrarVisita != null)
          BotonRegistrarVisita(alPresionar: alRegistrarVisita!, ocupado: ocupado),
        FilaNotaDelDepto(
          espacioId: agendasDelEspacio,
          colportorId: colportorId,
          soloLectura: item.esBaja,
        ),
        Semantics(
          header: true,
          child: const Text(
            TextosDeptosDeLaCasa.personas,
            key: ClavesDeptosDeLaCasa.personas,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              letterSpacing: 1.4,
              color: ColoresAlta.gris,
            ),
          ),
        ),
        PestanaPersonasDeLaCasa(
          filas: [
            for (final p in contexto.personas)
              (
                persona: p,
                saldoCentavos: contexto.saldoDe(p.persona.id),
                cuota: contexto.cuotaQueTocaDe(p.persona.id),
                detalle: switch (contexto.ultimaEntrevistaDe[p.persona.id]) {
                  final fecha? => TextosPestanasHojaCasa.entrevistaDada(fecha),
                  null => null,
                },
                alCobrar: alCobrar(p.persona.id),
                alAbrir: alAbrirFicha(p.persona),
              ),
          ],
          alAgregar: alAgregarPersona,
          ocupada: ocupado,
          guardada: guardada,
          ahora: ahora,
          bajas: bajas,
        ),
        // 42B·09A, como en la casa: la persona que más debe (o la primera), si tiene una venta abierta.
        if (destacada != null &&
            !item.esBaja &&
            alSumar(destacada.persona.id) != null &&
            (ref.watch(ventasAbiertasDeProvider(destacada.persona.id)).value?.isNotEmpty ?? false))
          FilaSumarUnLibro(
            personaId: destacada.persona.id,
            nombre: destacada.persona.nombre,
            alTocar: alSumar(destacada.persona.id),
            ocupada: ocupado,
          ),
        if (colportorId != null && !item.esBaja)
          VisitasAgendadasDeLaCasa(
            colportorId: colportorId!,
            ubicacionId: item.ubicacion.id,
            ahora: ahora,
            guarda: guarda,
            alCobrarDeOtraCasa: alCobrarDeOtraCasa,
            alVolverAlMapa: alVolverAlMapa,
            espacioId: agendasDelEspacio,
          ),
        if (alAgendar != null) BotonAgendarDeLaCasa(alPresionar: alAgendar!, ocupado: ocupado),
      ],
    );
  }
}
