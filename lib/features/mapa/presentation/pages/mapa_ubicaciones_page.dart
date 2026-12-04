import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/dispositivo/ajustes_en_esta_plataforma.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../agenda/domain/entities/tipo_agenda.dart';
import '../../../agenda/domain/services/armador_agenda.dart' show VentanaAgenda;
import '../../../agenda/domain/services/armador_agendados.dart';
import '../../../agenda/presentation/providers/consulta_agenda_providers.dart';
import '../../../agenda/presentation/providers/entrevista_providers.dart';
import '../../../agenda/presentation/widgets/aviso_entrevista_en_curso.dart';
import '../../../auth/presentation/widgets/aviso_modulo_bloqueado.dart';
import '../../../inicio/presentation/providers/navegacion_inicio_provider.dart';
import '../../../tiles/domain/entities/paquete_tiles.dart' show AmbitoTrabajo;
import '../../domain/entities/duplicado_ubicacion.dart';
import '../../domain/entities/lista_ubicaciones.dart';
import '../../domain/entities/ubicacion.dart' show TipoUbicacion;
import '../../domain/services/cuadrados_del_mapa.dart';
import '../../domain/services/proyeccion_mercator.dart';
import '../../domain/services/ubicaciones_en_el_punto.dart';
import '../../domain/value_objects/area_mapa.dart';
import '../../domain/value_objects/camara_mapa.dart';
import '../../domain/value_objects/coordenadas.dart';
import '../../domain/value_objects/limites_camara.dart';
import '../../domain/value_objects/modo_seguimiento.dart';
import '../formato_fuera_del_area.dart';
import '../formato_mapa_ubicaciones.dart';
import '../formato_ubicaciones.dart';
import '../mapa_base/mapa_base.dart';
import '../mapa_base/marcador_estado.dart' show VarianteMarcador;
import '../mapa_base/modelo_mapa_base.dart';
import '../providers/alta_ubicacion_notifier.dart';
import '../providers/fuera_del_area_providers.dart';
import '../providers/hoja_agendados_provider.dart';
import '../providers/lista_ubicaciones_providers.dart';
import '../providers/mapa_base_providers.dart';
import '../providers/mapa_principal_provider.dart';
import '../providers/mapa_ubicaciones_notifier.dart';
import '../providers/mapa_ubicaciones_providers.dart';
import '../providers/pantallas_sobre_el_mapa.dart';
import '../providers/situacion_mapa_providers.dart';
import '../providers/ubicacion_colportor_provider.dart';
import '../providers/zonas_del_mapa_providers.dart';
import '../widgets/alta_sobre_el_mapa.dart';
import '../widgets/aviso_mapa.dart';
import '../widgets/hoja_mapa_ubicaciones.dart';
import '../widgets/mapa_alta.dart';
import '../widgets/medir_alto.dart';
import '../widgets/piezas_alta.dart' show PinAlta;
import '../widgets/piezas_fuera_del_area.dart';
import '../widgets/piezas_mapa_ubicaciones.dart';
import 'alta_ubicacion_page.dart';

/// La pestaña «Mapa» (vista 06, HU-UBI-003): las ubicaciones del colportor sobre el mapa, su GPS y,
/// abajo, la hoja con «Cercanía» (la lista de la más cercana a la más lejana), «Agendados» o la vista
/// previa de la ubicación que se tocó.
///
/// Vive dentro de la pantalla principal (`IndexedStack`, que arma todas las pestañas al arrancar):
/// [activa] dice si la pestaña está a la vista. Hasta que se abre por primera vez no arma el mapa ni
/// lee la base: el mapa nativo cuesta memoria y datos. El GPS se pide esa primera vez, no al
/// arrancar la app, y se refresca cada vez que se vuelve a ella.
///
/// **Seguimiento de la ubicación** (#670, decisión de Cristian del 05/11, «GPS viejo»): el botón de
/// ubicación pasa por tres modos como en Maps —libre, seguir y seguir y girar con el teléfono— y
/// mover el mapa con el dedo vuelve a «libre». Mientras sigue, el GPS único mantiene la posición viva
/// con un stream; esta pestaña le avisa si está a la vista (activa y con la app en primer plano) y
/// fuera de ahí el stream se apaga. El modo vive en `ubicacionColportorProvider` y se recuerda
/// mientras la app está abierta.
///
/// Cada casa se ve con el color y el símbolo de su estado (`house_status`, vista 39, HU-VIS-005):
/// de lejos es un punto de color (M·01) y, acercando, un cuadrado de 40 dp con su número (M·02). Los
/// cuadrados aparecen solo cuando **entran todos** los de lo que se ve sin taparse (decisión de
/// Cristian del 23/10, «Números casas»: [CuadradosDelMapa]); hasta entonces siguen los puntos y los
/// grupos de HU-UBI-003.
///
/// La hoja tiene dos pestañas: «Cercanía» y «Agendados» (06C·03, #407: las visitas de la Agenda
/// sobre el mapa, con sus chips de tipo y sus grupos por día). Con «Agendados» el mapa atenúa las
/// casas que no tienen una visita de la lista ([PuntoMapa.atenuado]).
///
/// **Casas fuera del área** (#713, HU-SYNC-011, R-UB12): las que el motor marcó fuera del área del
/// colportor se dibujan con un aro ámbar ([PuntoMapa.fueraDelArea]) y llevan la etiqueta «FUERA DE TU
/// ÁREA» en «Cercanía» y en su hoja. En «Referencias» el colportor elige verlas u ocultarlas; ocultas,
/// no se dibujan ni están en «Cercanía» (la elegida sí: nunca se oculta lo que se está mirando) y el
/// mapa dice cuántas hay con «Ver». Es solo visual: no se borra ni se encola nada.
class MapaUbicacionesPage extends ConsumerStatefulWidget {
  const MapaUbicacionesPage({
    super.key,
    required this.colportorId,
    this.activa = true,
    this.alAbrirAlta,
  });

  /// UUID del colportor con la sesión iniciada: el mapa es «las que registré».
  final String colportorId;

  /// La pestaña está a la vista.
  final bool activa;

  /// Cómo se abre el alta (el pin, mantener el dedo en el mapa y «Registrar tu primera
  /// ubicación»), con el punto donde se mantuvo el dedo o se soltó el pin si lo hay. Por defecto es
  /// el alta sobre este mismo mapa (vista 41, `AltaSobreElMapa`); un test lo reemplaza.
  final Future<SalidaAltaUbicacion?> Function(Coordenadas? puntoInicial)? alAbrirAlta;

  @override
  ConsumerState<MapaUbicacionesPage> createState() => _MapaUbicacionesPageState();
}

/// Hasta dónde se encuadró el mapa solo, sin que el colportor lo moviera.
enum _Encuadre { ninguno, todas, gps }

class _MapaUbicacionesPageState extends ConsumerState<MapaUbicacionesPage>
    with WidgetsBindingObserver {
  ControladorMapaBase? _mapa;

  /// La vista del mapa: con ella se sabe dónde está en la pantalla (para soltar el pin y para las
  /// hojas de encima).
  final _claveMapa = GlobalKey();

  /// La cámara de ahora, también durante un gesto: el pin del alta y las etiquetas la siguen.
  final _camaraViva = ValueNotifier<CamaraMapa?>(null);

  /// El aviso que el mapa tiene encima, «Cargando el mapa…» o «No pudimos mostrar el mapa» (#789).
  /// Sin mapa dibujado no hay a qué señalar ni qué mover: mientras dice «No pudimos mostrar el
  /// mapa», el chip «Referencias», la brújula, el aviso de las casas ocultas, el cono, el pin del
  /// alta y el aviso de conexión («tus ubicaciones se siguen viendo» no sería verdad) no se
  /// dibujan. Queda lo que no depende del mapa: el aviso de la entrevista, los botones y la hoja.
  var _avisoDelMapa = AvisoDeCargaMapa.ninguno;

  /// Lo que mide de alto el aviso fijo de la entrevista (arriba de todo, #450): el aviso del mapa
  /// se acomoda debajo.
  final _altoDeLaEntrevista = ValueNotifier<double>(0);

  /// Cuántas altas se abrieron: cada una arranca de cero ([ParametrosAlta.apertura]).
  var _aperturasAlta = 0;

  /// El dueño del mapa principal (#655): las capas de encima mueven la cámara por él. Se guarda al
  /// montar (en `dispose` no se lee `ref`).
  late final MapaPrincipalNotifier _mapaPrincipal;
  Size _tamano = Size.zero;
  var _altura = AlturaHoja.minimizada;
  var _encuadre = _Encuadre.ninguno;

  /// Hasta dónde llega la cámara (el paquete de mapa de la ciudad), si ya se sabe; la pone `build`.
  /// Sin ellos el mapa no tiene límites.
  LimitesCamara? _limites;

  /// Una intención del shell (`irALaCasa`, `volverAlMapa`) ya movió la cámara: el encuadre automático
  /// de la primera vez (el GPS, o todas las ubicaciones) no se la vuelve a sacar.
  var _camaraDirigida = false;

  /// Cuántos gestos del colportor movieron el mapa: sirve para no tirarle la cámara de las manos.
  var _gestos = 0;

  /// La cámara de la última vez que el mapa quedó quieto: con ella se decide si las casas se dibujan
  /// como cuadrados (nunca mientras el mapa se mueve: el cuadro cambiaría a cada paso del gesto).
  CamaraMapa? _camaraQuieta;

  /// Lo último que se le preguntó a [CuadradosDelMapa] y lo que contestó: la misma cámara, vista y
  /// lista no se vuelven a calcular. [_cuadradosPintados] es lo que se dibujó en el último cuadro.
  ({
    CamaraMapa camara,
    Size vista,
    double reserva,
    ListaUbicaciones lista,
    FueraDelAreaEnElMapa fuera,
  })?
  _entradaCuadrados;
  var _cuadradosCalculados = false;
  var _cuadradosPintados = false;

  /// La app está en primer plano: con el teléfono bloqueado o en otra app el seguimiento se apaga.
  var _enPrimerPlano = true;

  /// El último movimiento de cámara de la colportora ya pasó el mapa a «libre»: al ver el cambio de
  /// modo se sabe que no hay que enderezar el mapa girado (se queda donde ella lo dejó).
  var _libreDeUnGesto = false;

  /// El nombre del modo se ve junto al botón de ubicación 2 s después de cada cambio (41E·03); el
  /// reloj lo apaga. Dos cambios seguidos reinician la cuenta: queda a la vista el último.
  var _rotuloVisible = false;
  Timer? _relojRotulo;

  /// En «Seguir y girar» ya llegó un rumbo y el mapa está girado hacia él: recién entonces el cono
  /// de orientación dice la verdad (41E·03C). Con el teléfono quieto desde que se entró al modo el
  /// mapa no gira (el rumbo sale del GPS al caminar, HU-UBI-003) y el cono no se dibuja.
  var _conRumbo = false;

  /// Un solo alta y una sola leyenda a la vez: un segundo toque no abre otra encima.
  var _abriendoAlta = false;

  /// La ubicación que se acaba de registrar desde este mapa, mientras su hoja sigue abierta: un edificio
  /// arranca sumando sus deptos (vista 39, N·04). Se olvida al cerrar la hoja o elegir otra.
  String? _recienRegistrada;

  /// El atrás de a un paso de la hoja de la casa (de un depto a la lista de deptos, C·10 → C·09): el
  /// atrás del teléfono lo usa antes de cerrar la hoja.
  final _atrasDeLaHoja = ValueNotifier<VoidCallback?>(null);
  var _abriendoReferencias = false;

  /// La pestaña se abrió alguna vez: desde ahí el mapa queda armado aunque se cambie de pestaña (la
  /// cámara y lo que se eligió no se pierden).
  late var _abierta = widget.activa;

  NotifierProvider<MapaUbicacionesNotifier, MapaUbicacionesState> get _proveedor =>
      mapaUbicacionesProvider(widget.colportorId);

  MapaUbicacionesNotifier get _notificador => ref.read(_proveedor.notifier);

  /// El GPS del colportor: lo pide esta pestaña (es la única vista que muestra el diálogo del
  /// permiso, #651) y lo leen todas las demás.
  UbicacionColportorNotifier get _gps => ref.read(ubicacionColportorProvider.notifier);

  /// El mismo GPS, guardado para `dispose`: ahí `ref` ya no se puede leer.
  late final UbicacionColportorNotifier _gpsAlDescartar;

  /// Las pantallas apiladas en el navegador y la ruta de esta pestaña: con otra pantalla encima que no
  /// sea una capa del mapa (la ficha de una persona, una agenda…) el seguimiento se apaga.
  late final PantallasSobreElMapa _pantallas;
  ModalRoute<dynamic>? _ruta;
  var _cubierta = false;

  @override
  void initState() {
    super.initState();
    _gpsAlDescartar = ref.read(ubicacionColportorProvider.notifier);
    _mapaPrincipal = ref.read(mapaPrincipalProvider.notifier);
    _pantallas = ref.read(pantallasSobreElMapaProvider)..cambios.addListener(_alCambiarLaPila);
    WidgetsBinding.instance.addObserver(this);
    final estadoApp = WidgetsBinding.instance.lifecycleState;
    _enPrimerPlano = estadoApp == null || estadoApp == AppLifecycleState.resumed;
    if (widget.activa) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _alAbrirPestana();
        _avisarSiEstaALaVista();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ruta = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(MapaUbicacionesPage anterior) {
    super.didUpdateWidget(anterior);
    // Cambiar un provider durante la construcción no se permite: se pide el GPS al terminar el
    // cuadro.
    if (widget.activa && !anterior.activa) {
      _abierta = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _alAbrirPestana();
        _avisarSiEstaALaVista();
      });
    } else if (!widget.activa && anterior.activa) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _avisarSiEstaALaVista());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pantallas.cambios.removeListener(_alCambiarLaPila);
    final mapa = _mapa;
    if (mapa != null) _mapaPrincipal.soltar(mapa);
    _camaraViva.dispose();
    _altoDeLaEntrevista.dispose();
    _atrasDeLaHoja.dispose();
    _relojRotulo?.cancel();
    // El mapa deja de estar a la vista: el seguimiento no sigue gastando batería sin pantalla. Fuera
    // del desmontaje (un provider no se toca mientras se arma o se desarma el árbol).
    final gps = _gpsAlDescartar;
    scheduleMicrotask(() => gps.mapaALaVista(false));
    super.dispose();
  }

  /// Se apiló o se cerró una pantalla: si el mapa quedó tapado por una que no es una capa suya, o
  /// dejó de estarlo, se lo dice al GPS (fuera del cuadro actual: el navegador avisa en pleno gesto).
  void _alCambiarLaPila() {
    if (!mounted) return;
    final cubierta = _pantallas.hayPantallaAjenaSobre(_ruta);
    if (cubierta == _cubierta) return;
    _cubierta = cubierta;
    scheduleMicrotask(_avisarSiEstaALaVista);
  }

  /// Le dice al GPS único si el mapa está a la vista: la pestaña activa y la app en primer plano, sin
  /// otra pantalla (que no sea el alta o «Modificar») encima.
  /// Cuando vuelve a estarlo con el seguimiento prendido, el mapa se lleva de nuevo a la posición.
  void _avisarSiEstaALaVista() {
    if (!mounted) return;
    final aLaVista = widget.activa && _enPrimerPlano && !_cubierta;
    _gps.mapaALaVista(aLaVista);
    if (!aLaVista) return;
    final gps = ref.read(ubicacionColportorProvider);
    if (gps.modo.sigue) _seguirConLaCamara(gps);
  }

  void _alAbrirPestana() {
    if (!mounted) return;
    unawaited(_gps.alAbrirPestana());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    _enPrimerPlano = estado == AppLifecycleState.resumed;
    _avisarSiEstaALaVista();
    // Volvió de los ajustes del sistema: si estaba sin GPS, se vuelve a intentar.
    if (estado == AppLifecycleState.resumed && widget.activa) {
      unawaited(_gps.reintentarGpsSiHaceFalta());
    }
  }

  // ---------------------------------------------------------------- cámara

  void _alCrearseElMapa(ControladorMapaBase mapa) {
    _mapa = mapa;
    _mapaPrincipal.registrar(mapa, area: _areaDelMapa);
    _camaraViva.value = mapa.camara;
    // Si el shell ya pidió algo, se atiende al terminar el cuadro: acá se está construyendo y no se
    // puede tocar ningún provider. La cámara la mueve la intención si le toca (`_atenderIntencion`);
    // si no la mueve, el encuadre de la primera vez sigue como siempre.
    if (ref.read(navegacionInicioProvider).intencion != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _atenderIntencion());
    }
    _encuadrarSiHaceFalta(ref.read(_proveedor));
  }

  /// Lo que el shell le pidió al mapa principal (`navegacionInicioProvider`): «ir a la casa» (centrarla,
  /// elegirla y subir su hoja, C·01) o «volver al mapa tras guardar» (cerrar la hoja y dejar la casa a
  /// la vista, con su color nuevo). Es la **única** forma en que algo de afuera mueve la cámara: un
  /// cambio de datos nunca lo hace.
  ///
  /// Si el mapa todavía no está listo (la pestaña se arma al abrirse, el mapa nativo tarda y la lista
  /// puede estar leyéndose) la intención queda pendiente y se vuelve a intentar cuando llega lo que
  /// faltaba.
  void _atenderIntencion() {
    if (!mounted) return;
    final navegacion = ref.read(navegacionInicioProvider);
    final intencion = navegacion.intencion;
    if (intencion == null) return;
    final estado = ref.read(_proveedor);
    final lista = estado.lista;
    // Sin lista no se sabe dónde está la casa; si la lista no se pudo leer no llega nunca y la
    // intención no puede quedar colgada.
    if (_mapa == null || _tamano.isEmpty || (lista == null && !estado.fallaLectura)) return;
    ItemListaUbicacion? casa;
    for (final item in lista?.items ?? const <ItemListaUbicacion>[]) {
      if (item.ubicacion.id == intencion.ubicacionId) casa = item;
    }
    ref.read(navegacionInicioProvider.notifier).atendida(intencion);
    if (intencion.conSuHoja) {
      // Una casa que no está entre las del colportor no tiene hoja que subir ni cámara que mover.
      if (casa != null) {
        _camaraDirigida = true;
        _elegir(intencion.ubicacionId, zoomMinimo: MapaAlta.zoomCalle);
      }
      return;
    }
    _notificador.cerrarSeleccion();
    if (casa == null) return;
    // Mapa recién armado, todavía sin encuadre (con la vista del país entera «todo se ve» y no sirve):
    // la casa a un zoom de calle. Si ya estaba encuadrado, solo se mueve si la casa quedó fuera.
    final sinEncuadrar = _encuadre == _Encuadre.ninguno;
    if (sinEncuadrar || !_estaALaVista(casa.ubicacion.coordenadas)) {
      _camaraDirigida = true;
      _centrarEn(casa.ubicacion.coordenadas, _altura, zoomMinimo: MapaAlta.zoomCalle);
    }
  }

  /// Dónde está la vista del mapa en la pantalla (coordenadas globales), o `null` si no se dibujó.
  Rect? _areaDelMapa() {
    final caja = _claveMapa.currentContext?.findRenderObject();
    if (caja is! RenderBox || !caja.hasSize || !caja.attached) return null;
    return caja.localToGlobal(Offset.zero) & caja.size;
  }

  /// El alta que está abierta sobre el mapa (vista 41), o `null`.
  ParametrosAlta? get _altaEnCurso => switch (ref.read(mapaPrincipalProvider)) {
    ColocandoPin(:final alta) => alta,
    _ => null,
  };

  /// Las casas fuera del área del mapa y si el colportor las ve (#713).
  FueraDelAreaEnElMapa get _fuera => ref.read(fueraDelAreaEnElMapaProvider(widget.colportorId));

  /// Las casas de [estado] que el mapa dibuja: todas menos las fuera del área que el colportor ocultó
  /// (la elegida siempre se dibuja).
  List<ItemListaUbicacion> _visibles(MapaUbicacionesState estado, [FueraDelAreaEnElMapa? fuera]) {
    final items = estado.lista?.items ?? const <ItemListaUbicacion>[];
    final cuales = fuera ?? _fuera;
    if (cuales.ocultas == 0) return items;
    final elegida = estado.seleccionadaId;
    return [
      for (final item in items)
        if (!cuales.oculta(item.ubicacion.id, elegida: elegida)) item,
    ];
  }

  /// «Ver» del aviso de las casas fuera del área ocultas: vuelven a dibujarse, y se anuncia.
  void _verFueraDelArea() {
    ref.read(verFueraDelAreaProvider.notifier).ver();
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        TextosFueraDelArea.anuncioVisibles,
        Directionality.of(context),
      ),
    );
  }

  /// ¿[punto] se ve en la parte del mapa que la hoja no tapa? Con un margen: un marcador pegado al
  /// borde no cuenta como «a la vista».
  bool _estaALaVista(Coordenadas punto) {
    final mapa = _mapa;
    if (mapa == null || _tamano.isEmpty) return false;
    final camara = mapa.camara;
    final casa = ProyeccionMercator.aPixeles(punto, camara.zoom);
    final centro = ProyeccionMercator.aPixeles(camara.centro, camara.zoom);
    const margen = 40.0;
    final x = _tamano.width / 2 + (casa.x - centro.x);
    final y = _tamano.height / 2 + (casa.y - centro.y);
    return x >= margen &&
        x <= _tamano.width - margen &&
        y >= margen &&
        y <= _tamano.height - _altoHoja(_altura) - margen;
  }

  /// Al abrir el mapa, una sola vez y mientras el colportor no lo haya movido: sobre su GPS, y si
  /// no hay, con todas sus ubicaciones a la vista. (La ciudad del colportor, que la HU pone primero,
  /// todavía no se conoce: #274.)
  void _encuadrarSiHaceFalta(MapaUbicacionesState estado) {
    final mapa = _mapa;
    if (mapa == null || _gestos > 0 || _camaraDirigida || _tamano.isEmpty) return;
    // Con un alta abierta el mapa no se mueve solo (vista 41).
    if (_altaEnCurso != null) return;
    final lectura = estado.lectura;
    // Con el GPS afuera del mapa descargado no hay a dónde ir: se encuadran las ubicaciones, como
    // sin GPS (el aviso sale solo si la colportora toca «Mi ubicación»).
    if (lectura != null && !_fueraDelMapa(lectura.coordenadas)) {
      if (_encuadre == _Encuadre.gps) return;
      _encuadre = _Encuadre.gps;
      // El punto azul queda en la parte que la hoja deja libre, no detrás de ella.
      _centrarEn(lectura.coordenadas, _altura, zoomMinimo: MapaAlta.zoomCalle);
      return;
    }
    final lista = estado.lista;
    // Mientras el GPS busca, se espera: encuadrar todo y después saltar al GPS son dos movimientos.
    if (_encuadre != _Encuadre.ninguno ||
        lista == null ||
        lista.sinUbicaciones ||
        estado.gps == EstadoGpsLista.buscando) {
      return;
    }
    _encuadre = _Encuadre.todas;
    // Las ocultas (#713) no cuentan: el mapa encuadra lo que dibuja.
    final visibles = _visibles(estado);
    final camara = ProyeccionMercator.camaraQueAjusta(
      [for (final item in visibles.isEmpty ? lista.items : visibles) item.ubicacion.coordenadas],
      ancho: _tamano.width,
      alto: _tamano.height,
      margen: 56,
      zoomMaximo: MapaAlta.zoomCalle,
    );
    unawaited(mapa.moverCamara(camara));
  }

  /// ¿[punto] cae fuera del mapa descargado? Sin límites conocidos, nunca.
  bool _fueraDelMapa(Coordenadas punto) {
    final limites = _limites;
    return limites != null && !limites.contiene(punto);
  }

  /// Lo que ocupan los botones flotantes («Mi ubicación» y el pin, con 10 entre ellos y 14 de margen
  /// abajo) sobre la hoja.
  double _altoBotones() => 52 + 10 + BotonPinCasaNueva.lado + 14;

  /// Lo que tiene que quedar libre sobre la hoja: los botones, y arriba el chip «Referencias» (48 dp
  /// de alto con 8 de margen arriba y 8 de aire hasta los botones). En un teléfono chico la hoja a 1/2
  /// se achica antes de pisarlos.
  double _reservaSobreLaHoja() => _altoBotones() + 8 + 48 + 8;

  double _altoHoja(AlturaHoja altura) => altura.alto(
    pantalla: MediaQuery.sizeOf(context).height,
    disponible: _tamano.height,
    escala: MediaQuery.textScalerOf(context),
    reserva: _reservaSobreLaHoja(),
    ancho: MediaQuery.sizeOf(context).width,
  );

  /// Centra el mapa en [punto] de modo que quede en la parte que la hoja de [altura] deja libre. El
  /// mapa mira hacia [rumbo] (por defecto, hacia donde ya mira).
  void _centrarEn(Coordenadas punto, AlturaHoja altura, {double zoomMinimo = 0, double? rumbo}) {
    final mapa = _mapa;
    if (mapa == null || _tamano.isEmpty) return;
    final zoom = math.max(mapa.camara.zoom, zoomMinimo);
    final mirando = rumbo ?? mapa.camara.rumbo;
    // El centro de la vista queda medio alto de hoja más abajo que el punto (en la pantalla, que
    // gira con el rumbo).
    final centro = ProyeccionMercator.centroQueDejaEn(
      punto,
      zoom: zoom,
      rumbo: mirando,
      desplazamientoY: -_altoHoja(altura) / 2,
    );
    unawaited(mapa.moverCamara(CamaraMapa(centro: centro, zoom: zoom, rumbo: mirando)));
  }

  // ---------------------------------------------------------------- seguimiento (#670)

  /// El mapa sigue a la colportora: se lleva a su posición, con el norte arriba o, en «Seguir y
  /// girar», con el rumbo hacia donde se mueve (si el teléfono está quieto no hay rumbo y el mapa se
  /// queda como estaba: no gira solo a cualquier lado). [alEntrar] es el primer centrado del modo,
  /// que acerca hasta la calle; los siguientes respetan el zoom que la colportora eligió.
  void _seguirConLaCamara(UbicacionColportorState gps, {bool alEntrar = false}) {
    final lectura = gps.lectura;
    if (!gps.modo.sigue || lectura == null) return;
    // Con una hoja de alta abierta el seguimiento se pausa: la cámara no se mueve sola (41E·03C).
    if (_altaEnCurso != null) return;
    // Afuera del mapa descargado la cámara se queda donde está (sin pantalla vacía); al entrar al
    // modo, que es lo que toca la colportora, se le dice por qué.
    if (_fueraDelMapa(lectura.coordenadas)) {
      if (alEntrar) _avisarFueraDelMapa();
      return;
    }
    final rumbo = gps.modo.gira ? lectura.rumboGrados ?? _mapa?.camara.rumbo ?? 0 : 0.0;
    _centrarEn(
      lectura.coordenadas,
      _altura,
      zoomMinimo: alEntrar ? MapaAlta.zoomCalle : 0,
      rumbo: rumbo,
    );
  }

  /// El GPS único cambió: si el mapa sigue a la colportora, la cámara va tras la posición; si se
  /// pasó a otro modo, se acomoda al nuevo; y si se cortó el seguimiento, se avisa.
  void _alCambiarElGps(UbicacionColportorState? anterior, UbicacionColportorState nuevo) {
    if (anterior == null) return;
    final cambioElModo = anterior.modo != nuevo.modo;
    if (nuevo.modo.sigue) {
      if (cambioElModo || anterior.lectura != nuevo.lectura) {
        _seguirConLaCamara(nuevo, alEntrar: cambioElModo && !anterior.modo.sigue);
      }
    } else if (cambioElModo && anterior.modo.gira) {
      // Dejó de girar. Si fue el botón (o un corte) el norte vuelve arriba; si fue la mano de la
      // colportora, el mapa se queda como lo dejó.
      final mapa = _mapa;
      if (!_libreDeUnGesto && mapa != null) {
        unawaited(mapa.moverCamara(mapa.camara.conRumbo(0)));
      }
    }
    if (cambioElModo) _libreDeUnGesto = false;
    _seguirElRumbo(nuevo, cambioElModo: cambioElModo);
    if (cambioElModo) _mostrarRotulo();
    if (nuevo.cortes != anterior.cortes) _avisarCorteDelSeguimiento(nuevo);
  }

  /// Lleva la cuenta de si el mapa ya giró hacia un rumbo en «Seguir y girar» (el cono). Con el alta
  /// abierta la cámara no se mueve sola, así que un rumbo que llega entonces no cuenta.
  void _seguirElRumbo(UbicacionColportorState gps, {required bool cambioElModo}) {
    final conRumbo =
        gps.modo.gira &&
        ((!cambioElModo && _conRumbo) ||
            (_altaEnCurso == null && gps.lectura?.rumboGrados != null));
    if (conRumbo != _conRumbo && mounted) setState(() => _conRumbo = conRumbo);
  }

  /// Muestra el nombre del modo junto al botón 2 s (41E·03), con cualquier cambio: el botón, la
  /// brújula, el dedo sobre el mapa o un corte del seguimiento.
  void _mostrarRotulo() {
    if (!mounted) return;
    _relojRotulo?.cancel();
    _relojRotulo = Timer(MedidasBotonUbicacion.duracionRotulo, () {
      if (mounted) setState(() => _rotuloVisible = false);
    });
    setState(() => _rotuloVisible = true);
  }

  /// La brújula (41E·03C) vuelve el mapa al norte. En «Seguir y girar» eso es «Seguir mi ubicación»
  /// (sigue a la colportora con el norte arriba, como la brújula de Maps); con el mapa libre que
  /// quedó girado, solo endereza la cámara. Decisión del orquestador (11/11), por el mapa de
  /// decisiones, convención de Material y Maps donde el canvas calla:
  /// https://github.com/Colportores/front-colportores-mobile/pull/697#issuecomment-6795758817
  void _alTocarBrujula() {
    final gps = ref.read(ubicacionColportorProvider);
    final mapa = _mapa;
    if (gps.modo.gira) {
      _gps.cambiarModo(ModoSeguimiento.seguir);
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          ModoSeguimiento.seguir.texto,
          Directionality.of(context),
        ),
      );
      // Sin una lectura el seguimiento no mueve la cámara: el norte se pone acá.
      if (gps.lectura != null) return;
    }
    if (mapa != null) unawaited(mapa.moverCamara(mapa.camara.conRumbo(0)));
  }

  /// El mapa está girado: el norte no queda arriba.
  static bool _girado(CamaraMapa? camara) {
    if (camara == null) return false;
    final rumbo = camara.rumbo % 360;
    return rumbo > .5 && rumbo < 359.5;
  }

  /// «Mi ubicación» con la colportora fuera del mapa descargado: se dice dónde está el problema y qué
  /// hacer. Un solo aviso a la vez (no se apilan si toca dos veces).
  void _avisarFueraDelMapa() {
    final mensajero = ScaffoldMessenger.maybeOf(context);
    if (mensajero == null) return;
    mensajero
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(TextosMapaUbicaciones.fueraDelMapaDescargado(_limites?.nombre))),
      );
  }

  /// El seguimiento se cortó solo: se dice qué pasó y qué hacer (con «Activar GPS» a mano si el
  /// permiso o la ubicación están apagados).
  void _avisarCorteDelSeguimiento(UbicacionColportorState gps) {
    final mensajero = ScaffoldMessenger.maybeOf(context);
    if (mensajero == null) return;
    // iOS con la Localización apagada: sin «Activar GPS» (no tiene a dónde llevar) y el aviso dice dónde
    // está el ajuste (#801).
    final conBoton = seOfreceActivarElGps(
      gps.motivoSinGps,
      puedeAbrirAjustes: ref.read(puedeAbrirAjustesDelSistemaProvider),
    );
    final sinGps = gps.gps == EstadoGpsLista.sinGps && conBoton;
    mensajero
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            gps.gps == EstadoGpsLista.sinGps && !conBoton
                ? '${TextosMapaUbicaciones.seguimientoCortado} ${RutasDeAjustesEnIos.localizacion}'
                : TextosMapaUbicaciones.seguimientoCortado,
          ),
          action: sinGps
              ? SnackBarAction(
                  label: TextosMapaUbicaciones.activarGps,
                  onPressed: () => unawaited(_gps.activarGps()),
                )
              : null,
        ),
      );
  }

  /// El botón de ubicación: libre → seguir → seguir y girar → libre. Desde «libre» pide además una
  /// lectura nueva (la de siempre de «Mi ubicación»); el mapa va a la posición cuando el modo cambia
  /// (`_alCambiarElGps`) y otra vez si la lectura trae otra. Dos toques seguidos pasan por los dos
  /// modos sin pisarse.
  void _alTocarMiUbicacion() {
    final eraLibre = ref.read(ubicacionColportorProvider).modo == ModoSeguimiento.libre;
    _gps.siguienteModo();
    final modo = ref.read(ubicacionColportorProvider).modo;
    if (eraLibre && modo.sigue) unawaited(_gps.refrescar());
    // El botón cambia de nombre: quien no lo ve oye en qué modo quedó.
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), modo.texto, Directionality.of(context)),
    );
  }

  // ---------------------------------------------------------------- cuadrados (M·02)

  /// ¿Entran todos los cuadrados de las casas que se ven, sin taparse? Se mira con la cámara de la
  /// última vez que el mapa quedó quieto y con la parte del mapa que la hoja no tapa.
  bool _entranLosCuadrados(MapaUbicacionesState estado) {
    final camara = _camaraQuieta;
    final lista = estado.lista;
    if (camara == null || lista == null || _tamano.isEmpty) return false;
    final reserva = _altoHoja(_altura);
    final fuera = _fuera;
    final previa = _entradaCuadrados;
    if (previa != null &&
        previa.camara == camara &&
        previa.vista == _tamano &&
        previa.reserva == reserva &&
        identical(previa.lista, lista) &&
        previa.fuera == fuera) {
      return _cuadradosCalculados;
    }
    _entradaCuadrados = (
      camara: camara,
      vista: _tamano,
      reserva: reserva,
      lista: lista,
      fuera: fuera,
    );
    // Solo cuentan las casas que se dibujan: una oculta (#713) no tapa a ninguna.
    return _cuadradosCalculados = CuadradosDelMapa.entranTodos(
      casas: [for (final item in _visibles(estado, fuera)) item.ubicacion.coordenadas],
      camara: camara,
      ancho: _tamano.width,
      alto: _tamano.height,
      reservaInferior: reserva,
    );
  }

  /// El mapa quedó quieto: si con esta cámara cambia entre puntos y cuadrados, se vuelve a dibujar.
  void _alQuedarQuieto(CamaraMapa camara, AreaMapa area) {
    _camaraQuieta = camara;
    _camaraViva.value = camara;
    if (!mounted) return;
    if (_entranLosCuadrados(ref.read(_proveedor)) != _cuadradosPintados) setState(() {});
  }

  // ---------------------------------------------------------------- acciones

  /// Un marcador o una fila de la lista: se abre su vista previa y el mapa se centra en ella.
  void _elegir(String ubicacionId, {double zoomMinimo = 0}) {
    final lista = ref.read(_proveedor).lista;
    ItemListaUbicacion? item;
    for (final candidato in lista?.items ?? const <ItemListaUbicacion>[]) {
      if (candidato.ubicacion.id == ubicacionId) item = candidato;
    }
    _notificador.seleccionar(ubicacionId);
    final nueva = _altura == AlturaHoja.minimizada ? AlturaHoja.tercio : _altura;
    if (nueva != _altura) setState(() => _altura = nueva);
    _soltarElSeguimiento();
    if (item != null) _centrarEn(item.ubicacion.coordenadas, nueva, zoomMinimo: zoomMinimo);
  }

  void _alTocarPunto(String id) {
    // El punto azul es «Tu ubicación»: no tiene vista previa.
    if (id == 'gps') return;
    final candidatas = _candidatasEnElPunto(id);
    if (candidatas.length >= 2) {
      _elegirEntre(candidatas);
      return;
    }
    _elegir(id);
  }

  /// Las ubicaciones entre las que hay que elegir al tocar [id] (vista 39, E·06): las que el mapa
  /// pinta a 44 dp o menos del toque, **solo** con el mapa en su zoom máximo —antes de eso se abre la
  /// más cercana y con los dedos se acerca—. Vacía si no hay nada que elegir.
  List<String> _candidatasEnElPunto(String id) {
    final lista = ref.read(_proveedor).lista;
    final camara = _mapa?.camara ?? _camaraQuieta;
    if (lista == null || camara == null) return const [];
    return UbicacionesEnElPunto.elegibles(
      tocada: id,
      todas: [
        // Una casa oculta (#713) no se dibuja: no está entre las que se eligen.
        for (final item in _visibles(ref.read(_proveedor)))
          (id: item.ubicacion.id, coordenadas: item.ubicacion.coordenadas),
      ],
      zoom: camara.zoom,
      zoomMaximo: MapaAlta.zoomMaximo,
    );
  }

  /// «3 ubicaciones acá»: la hoja pide elegir cuál, de la más cercana al toque a la más lejana. El
  /// mapa se centra en la tocada, que va primera.
  void _elegirEntre(List<String> ids) {
    final lista = ref.read(_proveedor).lista;
    ItemListaUbicacion? tocada;
    for (final candidato in lista?.items ?? const <ItemListaUbicacion>[]) {
      if (candidato.ubicacion.id == ids.first) tocada = candidato;
    }
    _notificador.elegirEntre(ids);
    // Elegir es mirar varias filas: a un tercio se verían una y media. Sube a la mitad (el colportor
    // la baja si quiere el mapa).
    const nueva = AlturaHoja.mitad;
    if (nueva != _altura) setState(() => _altura = nueva);
    _soltarElSeguimiento();
    if (tocada != null) _centrarEn(tocada.ubicacion.coordenadas, nueva);
  }

  /// El pin, el dedo mantenido en un lugar vacío o «Registrar tu primera ubicación»: el alta sobre este
  /// mismo mapa (vista 41, 41A y 41B). Con [punto] el pin arranca ahí (se soltó o se mantuvo el dedo);
  /// sin él, en la ubicación de la colportora, o sin GPS espera a que toque el mapa (41A·02).
  ///
  /// Al registrar, la casa nueva queda elegida con su hoja (C·01) y el mapa solo se mueve si no está
  /// a la vista. «Reutilizar esta» y «Abrir la existente» eligen la que ya estaba.
  Future<void> _empezarAlta([Coordenadas? punto]) async {
    if (widget.alAbrirAlta != null) return _abrirAlta(punto);
    if (_abriendoAlta || _altaEnCurso != null) return;
    // Con la cuenta restringida mientras esta pantalla estaba abierta no se empieza un alta nueva.
    if (frenaPorCuentaRestringida(context, ref)) return;
    _abriendoAlta = true;
    final parametros = ParametrosAlta(
      colportorId: widget.colportorId,
      puntoInicial: punto,
      apertura: ++_aperturasAlta,
    );
    _notificador.cerrarSeleccion();
    _mapaPrincipal.cambiarModo(ColocandoPin(parametros));
    SalidaAltaUbicacion? salida;
    try {
      salida = await abrirAltaSobreElMapa(context, parametros: parametros);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text(TextosMapaUbicaciones.noPudimosAbrirAlta)));
      }
    } finally {
      _abriendoAlta = false;
      // Sin `ref`: la pestaña puede haberse desmontado con el alta abierta, y el modo del mapa (que
      // vive con la app) no puede quedar colocando un pin que nadie dibuja.
      _mapaPrincipal.terminarAlta(parametros);
    }
    if (!mounted) return;
    switch (salida) {
      case UbicacionCreada(:final ubicacion):
        _recienRegistrada = ubicacion.id;
        _notificador.seleccionar(ubicacion.id);
        final nueva = _altura == AlturaHoja.minimizada ? AlturaHoja.tercio : _altura;
        if (nueva != _altura) setState(() => _altura = nueva);
        _soltarElSeguimiento();
        // La hoja de la casa vuelve a dibujarse: recién ahí se sabe si la casa quedó a la vista.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _estaALaVista(ubicacion.coordenadas)) return;
          _centrarEn(ubicacion.coordenadas, _altura, zoomMinimo: MapaAlta.zoomCalle);
        });
      case UbicacionReutilizada(:final ubicacionId):
        _alReutilizar(ubicacionId);
      case null:
        break;
    }
  }

  /// Se soltó el pin arrastrado desde su botón: si la punta cayó sobre el mapa, el alta arranca ahí.
  void _alSoltarElPin(Offset puntaGlobal) {
    final mapa = _mapa;
    final caja = _claveMapa.currentContext?.findRenderObject();
    if (mapa == null || caja is! RenderBox || !caja.hasSize) return;
    final local = caja.globalToLocal(puntaGlobal);
    if (!(Offset.zero & caja.size).contains(local)) return;
    final punto = ProyeccionMercator.dePantalla(
      local.dx,
      local.dy,
      mapa.camara,
      ancho: caja.size.width,
      alto: caja.size.height,
    );
    unawaited(_empezarAlta(punto));
  }

  /// Un toque en un lugar vacío del mapa: con el alta abierta en N·01, el pin va ahí (41A).
  void _alTocarElMapa(Coordenadas punto) {
    final alta = _altaEnCurso;
    if (alta == null) return;
    ref.read(altaUbicacionProvider(alta).notifier).marcarPunto(punto);
  }

  /// El dedo mantenido: con el alta abierta mueve el pin; si no, abre el alta ahí.
  void _alTocarLargo(Coordenadas punto) {
    if (_altaEnCurso != null) return _alTocarElMapa(punto);
    unawaited(_empezarAlta(punto));
  }

  /// La vista 03 (pantalla propia, con su mapa): solo cuando un test la pide con
  /// [MapaUbicacionesPage.alAbrirAlta]. Al volver la ubicación registrada (o la que se reutilizó)
  /// queda seleccionada.
  Future<void> _abrirAlta([Coordenadas? punto]) async {
    if (_abriendoAlta) return;
    // Con la cuenta restringida mientras esta pantalla estaba abierta no se empieza un alta nueva.
    if (frenaPorCuentaRestringida(context, ref)) return;
    _abriendoAlta = true;
    try {
      final personalizado = widget.alAbrirAlta;
      final salida = personalizado != null
          ? await personalizado(punto)
          : await AltaUbicacionPage.abrir(
              context,
              colportorId: widget.colportorId,
              puntoInicial: punto,
            );
      if (!mounted) return;
      switch (salida) {
        case UbicacionCreada(:final ubicacion):
          _recienRegistrada = ubicacion.id;
          _notificador.seleccionar(ubicacion.id);
          final nueva = _altura == AlturaHoja.minimizada ? AlturaHoja.tercio : _altura;
          if (nueva != _altura) setState(() => _altura = nueva);
          _soltarElSeguimiento();
          _centrarEn(ubicacion.coordenadas, nueva, zoomMinimo: MapaAlta.zoomCalle);
        case UbicacionReutilizada(:final ubicacionId):
          _alReutilizar(ubicacionId);
        case null:
          return;
      }
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text(TextosMapaUbicaciones.noPudimosAbrirAlta)));
    } finally {
      _abriendoAlta = false;
    }
  }

  /// El alta devolvió una ubicación que ya existía. Si es una de las del colportor se elige, como al
  /// crearla. Si no está en su lista es de otro colportor (el duplicado se mira contra toda la base):
  /// el mapa no la dibuja ni la centra, se lo dice y no deja ninguna selección colgada (decisión del
  /// 07/10 en el #294).
  void _alReutilizar(String ubicacionId) {
    final lista = ref.read(_proveedor).lista;
    final esDelColportor =
        lista == null || lista.items.any((item) => item.ubicacion.id == ubicacionId);
    if (esDelColportor) {
      _elegir(ubicacionId, zoomMinimo: MapaAlta.zoomCalle);
      return;
    }
    _notificador.cerrarSeleccion();
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(TextosMapaUbicaciones.ubicacionDeOtroColportor)));
  }

  Future<void> _abrirReferencias() async {
    if (_abriendoReferencias) return;
    _abriendoReferencias = true;
    try {
      await mostrarReferenciasMapa(context, colportorId: widget.colportorId);
    } finally {
      _abriendoReferencias = false;
    }
  }

  /// La colportora movió el mapa con el dedo: deja de seguirla (como en Maps).
  void _alMoverElMapa() {
    _gestos++;
    _soltarElSeguimiento();
  }

  /// Un gesto de la colportora sobre el mapa (arrastrarlo, elegir una casa o una fila) deja de
  /// seguirla: si no, la próxima lectura del GPS llevaría el mapa de vuelta a ella y pisaría lo que
  /// acaba de elegir. El mapa se queda como ella lo dejó (no se endereza).
  void _soltarElSeguimiento() {
    if (!ref.read(ubicacionColportorProvider).modo.sigue) return;
    _libreDeUnGesto = true;
    _gps.cambiarModo(ModoSeguimiento.libre);
  }

  void _cambiarAltura(AlturaHoja nueva) {
    if (nueva == _altura) return;
    setState(() => _altura = nueva);
  }

  // ---------------------------------------------------------------- dibujo

  /// Los marcadores del mapa. Con [agendadas] (la hoja en «Agendados», 06C·03) las casas que no están
  /// entre ellas se ven tenues; la elegida nunca. Las fuera del área ([fuera], #713) llevan su aro, y
  /// si el colportor las ocultó no se dibujan (salvo la elegida).
  List<PuntoMapa> _puntos(
    MapaUbicacionesState estado, {
    required bool cuadrados,
    required FueraDelAreaEnElMapa fuera,
    AltaUbicacionState? alta,
    Set<String>? agendadas,
  }) {
    final seleccionada = estado.seleccionada?.ubicacion.id;
    final candidatas = alta?.candidatas ?? const <CandidataDuplicado>[];
    final ids = {for (final c in candidatas) c.ubicacion.id};
    return [
      for (final item in _visibles(estado, fuera))
        if (!ids.contains(item.ubicacion.id))
          _punto(
            item,
            seleccionada: item.ubicacion.id == seleccionada,
            cuadrados: cuadrados,
            atenuado:
                agendadas != null &&
                item.ubicacion.id != seleccionada &&
                !agendadas.contains(item.ubicacion.id),
            fueraDelArea: fuera.ids.contains(item.ubicacion.id),
          ),
      for (var i = 0; i < candidatas.length; i++)
        _puntoCandidata(candidatas[i], i, varias: candidatas.length > 1, alta: alta!),
      if (estado.lectura != null)
        PuntoMapa(id: 'gps', coordenadas: estado.lectura!.coordenadas, estilo: EstiloPunto.gps),
    ];
  }

  /// Una candidata a duplicado del alta (41B): resaltada con su número (una sola, o la fila que se
  /// tocó) o con su letra (A, B…), para unir cada fila de la hoja con su marcador.
  PuntoMapa _puntoCandidata(
    CandidataDuplicado candidata,
    int indice, {
    required bool varias,
    required AltaUbicacionState alta,
  }) {
    final ubicacion = candidata.ubicacion;
    final letra = FormatoUbicaciones.rotuloCandidata(indice);
    final resaltada = !varias || alta.resaltada == ubicacion.id;
    return PuntoMapa(
      id: ubicacion.id,
      coordenadas: ubicacion.coordenadas,
      estilo: resaltada ? EstiloPunto.seleccionado : EstiloPunto.candidata,
      letra: varias ? letra : null,
      etiqueta: varias ? letra : FormatoMapaUbicaciones.etiquetaPuerta(ubicacion),
      variante: VarianteMarcador.de(
        candidata.estado,
        edificio: ubicacion.tipo == TipoUbicacion.edificio,
      ),
    );
  }

  /// El marcador de una casa: con [cuadrados] el cuadrado de M·02 (con el aro si es la elegida); si
  /// no, el que se toca, el de «cerca tuyo», la insignia de su estado (M·01) o, sin estado, el punto
  /// de «Sin visita». El estado sale de `house_status` (`ItemListaUbicacion.estado`).
  PuntoMapa _punto(
    ItemListaUbicacion item, {
    required bool seleccionada,
    required bool cuadrados,
    bool atenuado = false,
    bool fueraDelArea = false,
  }) {
    final ubicacion = item.ubicacion;
    final variante = VarianteMarcador.de(
      item.estado,
      edificio: ubicacion.tipo == TipoUbicacion.edificio,
    );
    final distancia = item.distanciaMetros;
    final cerca = distancia != null && distancia <= MapaUbicacionesState.radioCercaMetros;
    final estilo = cuadrados
        ? (seleccionada ? EstiloPunto.cuadradoSeleccionado : EstiloPunto.cuadrado)
        : seleccionada
        ? EstiloPunto.seleccionado
        : cerca
        ? EstiloPunto.cercano
        : (variante == VarianteMarcador.sinVisita ? EstiloPunto.contexto : EstiloPunto.conEstado);
    return PuntoMapa(
      id: ubicacion.id,
      coordenadas: ubicacion.coordenadas,
      estilo: estilo,
      variante: variante,
      etiqueta: estilo == EstiloPunto.contexto || estilo == EstiloPunto.conEstado
          ? null
          : FormatoMapaUbicaciones.etiquetaPuerta(ubicacion),
      atenuado: atenuado,
      fueraDelArea: fueraDelArea,
    );
  }

  // ---------------------------------------------------------------- hoja «Agendados» (06C·03)

  ClaveAgenda _claveAgenda(DateTime ahora) =>
      (colportorId: widget.colportorId, inicioDeHoy: VentanaAgenda.de(ahora).inicioDeHoy);

  /// Las visitas agendadas de la hoja, armadas con el chip de tipo [tipo]: las mismas de la pestaña
  /// Agenda con «Pendientes» (HU-VIS-002). Se leen siempre (la pestaña «Agendados N» dice cuántas hay).
  AsyncValue<VistaAgendados> _agendados(TipoAgenda? tipo) {
    final ahora = ref.read(relojAgendaProvider)();
    return ref
        .watch(agendaLeidaProvider(_claveAgenda(ahora)))
        .whenData((items) => ArmadorAgendados.armar(items, tipo, ahora));
  }

  /// «Agendados» sube la hoja a la mitad, como la dibuja el artboard («Hoja a 1/2 · Agendados»): a
  /// un tercio, en un teléfono chico, el error o el vacío quedaban con su acción bajo el pliegue.
  /// «Cercanía», con la hoja minimizada, la sube a un tercio, como tocar una fila o un marcador
  /// (decisión del orquestador del 11/11, P2 del QA de #704).
  void _elegirPestana(PestanaHojaMapa pestana) {
    ref.read(hojaDelMapaProvider(widget.colportorId).notifier).elegirPestana(pestana);
    final nueva = pestana == PestanaHojaMapa.agendados
        ? AlturaHoja.mitad
        : (_altura == AlturaHoja.minimizada ? AlturaHoja.tercio : _altura);
    if (nueva != _altura) setState(() => _altura = nueva);
  }

  @override
  Widget build(BuildContext context) {
    if (!_abierta) return const SizedBox.expand();
    final estado = ref.watch(_proveedor);
    final modoMapa = ref.watch(mapaPrincipalProvider);
    final parametrosAlta = modoMapa is ColocandoPin ? modoMapa.alta : null;
    final alta = parametrosAlta == null ? null : ref.watch(altaUbicacionProvider(parametrosAlta));
    final ambito = ref.watch(ambitoMapaUbicacionesProvider(widget.colportorId));
    final limites = ref.watch(limitesMapaProvider(ambito)).value;
    _limites = limites;
    final ahora = ref.watch(relojListaUbicacionesProvider)();
    final avisoVisible = ref.watch(avisoMapaVisibleProvider(ambito));
    final zonas = ref.watch(zonasParaElMapaProvider(widget.colportorId));
    final hojaDelMapa = ref.watch(hojaDelMapaProvider(widget.colportorId));
    final agendados = _agendados(hojaDelMapa.tipo);
    final fuera = ref.watch(fueraDelAreaEnElMapaProvider(widget.colportorId));
    ref.listen(navegacionInicioProvider.select((n) => n.intencion), (_, intencion) {
      if (intencion != null) _atenderIntencion();
    });
    ref.listen(ubicacionColportorProvider, _alCambiarElGps);
    // Los límites se leen del paquete y pueden llegar después de que el GPS ya mandó la cámara: si
    // la colportora resulta estar afuera del mapa descargado, el mapa se encuadra como sin GPS
    // (no se queda en el borde del paquete mirando un recuadro vacío).
    ref.listen(limitesMapaProvider(ambito), (_, nuevo) {
      _limites = nuevo.value;
      final lectura = ref.read(_proveedor).lectura;
      if (_encuadre == _Encuadre.gps && lectura != null && _fueraDelMapa(lectura.coordenadas)) {
        _encuadre = _Encuadre.ninguno;
      }
      _encuadrarSiHaceFalta(ref.read(_proveedor));
    });
    ref.listen(_proveedor, (anterior, nuevo) {
      // La hoja de la recién registrada se cerró o se eligió otra: la próxima vez es una más. Se mira el
      // id elegido y no la ubicación: la lista con la nueva puede llegar después de elegirla (Drift).
      if (_recienRegistrada != null && nuevo.seleccionadaId != _recienRegistrada) {
        _recienRegistrada = null;
      }
      // Sin ubicaciones o sin poder leerlas, la hoja sube sola para decir qué hacer: minimizada solo
      // se ve la pestaña, y a un tercio, en un teléfono chico, el botón quedaría debajo del borde.
      final sinUbicaciones =
          (nuevo.lista?.sinUbicaciones ?? false) && !(anterior?.lista?.sinUbicaciones ?? false);
      final fallo = nuevo.fallaLectura && !(anterior?.fallaLectura ?? false);
      final sube = (sinUbicaciones || fallo) && _altura == AlturaHoja.minimizada;
      if (sube) setState(() => _altura = AlturaHoja.mitad);
      final encuadradoAntes = _encuadre == _Encuadre.gps;
      // Lo que el shell pidió y esperaba a que llegara la lista (sin pedido no hace nada).
      _atenderIntencion();
      _encuadrarSiHaceFalta(nuevo);
      // La hoja más alta tapa más del mapa: si el mapa ya estaba sobre el GPS y el colportor no lo
      // movió, el punto azul se vuelve a poner en la parte libre.
      final lectura = nuevo.lectura;
      if (sube && encuadradoAntes && _gestos == 0 && lectura != null) {
        _centrarEn(lectura.coordenadas, _altura, zoomMinimo: MapaAlta.zoomCalle);
      }
    });

    // Con la vista previa abierta, el atrás del teléfono hace lo que la ✕: cierra la vista previa y
    // deja la hoja a la altura que tenía. Solo con la pestaña a la vista: en otra, el atrás es de
    // la pantalla principal (y esta le avisa que ya es de ella: `InicioPage`).
    final conVistaPrevia = widget.activa && estado.hayVistaPrevia;
    return PopScope(
      canPop: !conVistaPrevia,
      onPopInvokedWithResult: (salio, _) {
        if (salio || !widget.activa) return;
        // Con un depto abierto (C·10), el atrás vuelve a la lista de deptos; recién ahí cierra la hoja.
        final pasoAtras = _atrasDeLaHoja.value;
        if (pasoAtras != null) return pasoAtras();
        _notificador.cerrarSeleccion();
      },
      child: _contenido(
        context,
        estado,
        ambito,
        ahora,
        avisoVisible,
        zonas,
        parametrosAlta,
        alta,
        hojaDelMapa,
        agendados,
        fuera,
      ),
    );
  }

  /// Cuánto tapa la hoja del alta (vista 41) del mapa, de abajo hacia arriba. `0` mientras la hoja no
  /// publicó su borde o el mapa todavía no se dibujó.
  double _solapeDeLaHojaDelAlta(AltaUbicacionState? alta) {
    final borde = alta?.bordeDeLaHoja;
    final caja = _claveMapa.currentContext?.findRenderObject();
    if (borde == null || caja is! RenderBox || !caja.attached || !caja.hasSize) return 0;
    final fondoDelMapa = caja.localToGlobal(Offset(0, caja.size.height)).dy;
    return math.max(0.0, fondoDelMapa - borde);
  }

  Widget _contenido(
    BuildContext context,
    MapaUbicacionesState estado,
    AmbitoTrabajo ambito,
    DateTime ahora,
    bool avisoVisible,
    ZonasParaElMapa zonas,
    ParametrosAlta? parametrosAlta,
    AltaUbicacionState? alta,
    HojaDelMapaState hojaDelMapa,
    AsyncValue<VistaAgendados> agendados,
    FueraDelAreaEnElMapa fuera,
  ) {
    final lectura = estado.lectura;
    final modo = ref.watch(ubicacionColportorProvider.select((g) => g.modo));
    // Con el alta abierta (vista 41) la capa de encima tiene su hoja: la de «Cercanía», los botones y
    // lo de arriba se apartan y el mapa queda libre para el pin.
    final enAlta = parametrosAlta != null && alta != null;
    // 06C·03: con «Agendados» el mapa atenúa lo que no está agendado. Mientras se lee, o si no se pudo
    // leer, no atenúa nada (no se sabe qué está agendado).
    // «No pudimos mostrar el mapa»: las capas que dependen del mapa dibujado se apartan (#789).
    final mapaSinDibujar = _avisoDelMapa == AvisoDeCargaMapa.noSeDibuja;
    // La hoja del alta (otra ruta) es la que dice de dónde sale el punto cuando el mapa no se dibuja:
    // se entera por el estado del alta (#801).
    if (parametrosAlta != null && alta != null && alta.mapaSinDibujar != mapaSinDibujar) {
      final notificadorAlta = ref.read(altaUbicacionProvider(parametrosAlta).notifier);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notificadorAlta.publicarMapaSinDibujar(sinDibujar: mapaSinDibujar);
      });
    }
    final agendadas = hojaDelMapa.enAgendados && !enAlta && !agendados.hasError
        ? agendados.value?.ubicaciones
        : null;
    return LayoutBuilder(
      builder: (context, restricciones) {
        _tamano = restricciones.biggest;
        final hoja = enAlta ? 0.0 : _altoHoja(_altura);
        final cuadrados = _cuadradosPintados = _entranLosCuadrados(estado);
        // Lo que queda libre arriba, sobre los botones y la hoja: ahí caben el aviso de conexión y
        // «Referencias». La tarjeta del aviso no puede pasar de ahí (con el texto grande se
        // desliza): más abajo quedaría detrás de los botones y de la hoja, con sus acciones a las
        // que no se llega (QA del #294).
        final libre = math.max(0.0, _tamano.height - hoja - _altoBotones());
        return Stack(
          children: [
            Positioned.fill(
              key: _claveMapa,
              child: Semantics(
                // Las zonas son capas del estilo, no widgets: el lector de pantalla las oye acá.
                label: [
                  TextosMapaUbicaciones.mapa,
                  ?zonas.paraElLector,
                  ?FormatoFueraDelArea.paraElLector(fuera.cantidad, ver: fuera.ver),
                ].join('. '),
                container: true,
                child: ValueListenableBuilder<double>(
                  valueListenable: _altoDeLaEntrevista,
                  builder: (context, altoEntrevista, _) => MapaBase(
                    fuente: ref.watch(fuenteMapaProvider(ambito)),
                    camaraInicial: CamaraMapa(
                      centro: MapaAlta.centroPorDefecto,
                      zoom: MapaAlta.zoomPais,
                    ),
                    zoomMinimo: MapaAlta.zoomMinimo,
                    zoomMaximo: MapaAlta.zoomMaximo,
                    limites: _limites,
                    agruparPuntos: true,
                    puntos: _puntos(
                      estado,
                      cuadrados: cuadrados,
                      fuera: fuera,
                      alta: alta,
                      agendadas: agendadas,
                    ),
                    zonas: zonas.dibujo,
                    precision: lectura != null
                        ? CirculoPrecision(
                            centro: lectura.coordenadas,
                            radioMetros: lectura.precisionMetros.isFinite
                                ? lectura.precisionMetros
                                : 0,
                          )
                        : null,
                    cercania: lectura != null
                        ? CirculoCercania(
                            centro: lectura.coordenadas,
                            radioMetros: MapaUbicacionesState.radioCercaMetros,
                          )
                        : null,
                    reservaInferior: hoja,
                    // Lo que no se mueve: el aviso de la entrevista arriba y los botones sobre la hoja.
                    // Con el alta abierta no hay aviso de entrevista (se quita con el resto de la
                    // columna: su último alto medido ya no cuenta) y la hoja del alta, que es otra
                    // ruta encima, tapa la parte de abajo del mapa: se le suma su alto (#801).
                    margenDelAviso: EdgeInsets.only(
                      top: enAlta ? 0 : altoEntrevista,
                      bottom: enAlta ? _solapeDeLaHojaDelAlta(alta) : _altoBotones(),
                    ),
                    alCambiarAviso: (aviso) {
                      if (mounted && aviso != _avisoDelMapa) setState(() => _avisoDelMapa = aviso);
                    },
                    // Siguiendo, un pellizco acerca o aleja sin soltar a la colportora (como en Maps).
                    zoomSobreCentro: modo.sigue,
                    alCrearse: _alCrearseElMapa,
                    alMoverCamara: (camara) {
                      _camaraViva.value = camara;
                      _alMoverElMapa();
                    },
                    alQuedarQuieto: _alQuedarQuieto,
                    alTocar: _alTocarElMapa,
                    alTocarLargo: _alTocarLargo,
                    // Con el alta abierta, tocar una casa no abre su hoja: el pin es lo que se mueve.
                    alTocarPunto: (id) {
                      if (_altaEnCurso == null) _alTocarPunto(id);
                    },
                  ),
                ),
              ),
            ),
            if (modo.gira && _conRumbo && lectura != null && !enAlta && !mapaSinDibujar)
              Positioned.fill(
                child: _ConoSobreElMapa(camara: _camaraViva, punto: lectura.coordenadas),
              ),
            if (enAlta && !_avisoDelMapa.hay)
              Positioned.fill(
                child: _PinDelAlta(
                  camara: _camaraViva,
                  estado: alta,
                  alMover: ref.read(altaUbicacionProvider(parametrosAlta).notifier).moverPunto,
                ),
              ),
            if (!enAlta) ...[
              // Todo hijo del `Stack` va posicionado: uno sin posición (el aviso, que sin aviso es un
              // `SizedBox.shrink`) le da su tamaño al `Stack`, y un `Stack` de 0 x 0 no recibe toques.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: libre,
                // Con una entrevista en curso, su aviso fijo ocupa el borde de arriba y «Referencias»
                // y el aviso del mapa quedan debajo, en lo que sobra (decisión de Cristian, 23/10,
                // #450). Sin entrevista el `Expanded` ocupa todo: el mismo dibujo de siempre.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AvisoDeLaEntrevista(
                      colportorId: widget.colportorId,
                      alturaMaxima: libre,
                      alMedirAlto: (alto) => _altoDeLaEntrevista.value = alto,
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, restricciones) => Stack(
                          children: [
                            // «Referencias» y el aviso comparten el borde de arriba: con el aviso a
                            // la vista (la tarjeta o la píldora) el chip se corre, el canvas no los
                            // dibuja juntos.
                            // La brújula (41E·03C) va debajo de «Referencias» y, como el chip, se
                            // corre mientras el aviso ocupa el borde de arriba (#294; confirmado
                            // para la brújula el 11/11 en #697).
                            // Debajo va el aviso de las casas fuera del área ocultas (#713), con
                            // «Ver»: con el texto grande se parte en renglones, hasta el borde
                            // izquierdo (solo él tiene tope de ancho: el chip y la brújula miden
                            // lo suyo, como siempre).
                            if (!avisoVisible && !mapaSinDibujar)
                              Positioned(
                                top: 8,
                                right: 14,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    ChipReferencias(
                                      key: ClavesMapaUbicaciones.referencias,
                                      alPresionar: () => unawaited(_abrirReferencias()),
                                    ),
                                    ValueListenableBuilder<CamaraMapa?>(
                                      valueListenable: _camaraViva,
                                      builder: (context, camara, _) => modo.gira || _girado(camara)
                                          ? Padding(
                                              padding: const EdgeInsets.only(top: 10),
                                              child: BrujulaMapa(
                                                key: ClavesMapaUbicaciones.brujula,
                                                alPresionar: _alTocarBrujula,
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                    if (fuera.ocultas > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 10),
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: math.max(0, restricciones.maxWidth - 28),
                                          ),
                                          child: AvisoFueraDelAreaOcultas(
                                            key: ClavesFueraDelArea.avisoMapa,
                                            cantidad: fuera.ocultas,
                                            alVer: _verFueraDelArea,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (!mapaSinDibujar)
                              Positioned.fill(
                                child: AvisoMapaConectado(
                                  ambito: ambito,
                                  modo: AvisoMapaModo.flotante,
                                  altoLibre: restricciones.maxHeight,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 0, 14, 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: 10,
                          children: [
                            // El nombre del modo, 2 s a la izquierda del botón (41E·03).
                            Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: MedidasBotonUbicacion.separacionRotulo,
                                children: [
                                  if (_rotuloVisible)
                                    Flexible(
                                      child: RotuloModoSeguimiento(
                                        key: ClavesMapaUbicaciones.rotuloModo,
                                        modo: modo,
                                      ),
                                    ),
                                  BotonMiUbicacion(
                                    key: ClavesMapaUbicaciones.miUbicacion,
                                    gps: estado.gps,
                                    modo: modo,
                                    // Sin una lectura no hay a dónde ir: no está disponible
                                    // (HU-UBI-003, «Edge: sin GPS»).
                                    alPresionar: lectura == null ? null : _alTocarMiUbicacion,
                                  ),
                                ],
                              ),
                            ),
                            BotonPinCasaNueva(
                              key: ClavesMapaUbicaciones.nueva,
                              alTocar: () => unawaited(_empezarAlta()),
                              alSoltar: _alSoltarElPin,
                            ),
                          ],
                        ),
                      ),
                    ),
                    HojaMapaUbicaciones(
                      estado: estado,
                      altura: _altura,
                      alturaDisponible: _tamano.height,
                      reservaLibre: _reservaSobreLaHoja(),
                      ahora: ahora,
                      alCambiarAltura: _cambiarAltura,
                      alElegir: (id) => _elegir(id, zoomMinimo: MapaAlta.zoomCalle),
                      alCerrarVistaPrevia: _notificador.cerrarSeleccion,
                      alElegirDelPunto: (id) => _elegir(id),
                      alReintentar: _notificador.reintentar,
                      alActivarGps: () => unawaited(_gps.activarGps()),
                      alRegistrar: () => unawaited(_empezarAlta()),
                      colportorId: widget.colportorId,
                      recienRegistrada: _recienRegistrada,
                      atrasDeLaHoja: _atrasDeLaHoja,
                      hojaDelMapa: hojaDelMapa,
                      agendados: agendados,
                      alElegirPestana: _elegirPestana,
                      alElegirTipoAgendados: ref
                          .read(hojaDelMapaProvider(widget.colportorId).notifier)
                          .elegirTipo,
                      alReintentarAgendados: () => ref.invalidate(
                        agendaLeidaProvider(_claveAgenda(ref.read(relojAgendaProvider)())),
                      ),
                      fueraDelArea: fuera,
                      alVerFueraDelArea: _verFueraDelArea,
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// El cono de orientación (41E·03C) sobre el punto del GPS: sigue a la cámara de ahora, también
/// mientras se mueve.
class _ConoSobreElMapa extends StatelessWidget {
  const _ConoSobreElMapa({required this.camara, required this.punto});

  final ValueListenable<CamaraMapa?> camara;
  final Coordenadas punto;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, caja) => ValueListenableBuilder<CamaraMapa?>(
        valueListenable: camara,
        builder: (context, camara, _) {
          final tamano = caja.biggest;
          if (camara == null || tamano.isEmpty) return const SizedBox.shrink();
          final (:x, :y) = ProyeccionMercator.aPantalla(
            punto,
            camara,
            ancho: tamano.width,
            alto: tamano.height,
          );
          return Stack(
            children: [ConoOrientacion(key: ClavesMapaUbicaciones.cono, centro: Offset(x, y))],
          );
        },
      ),
    );
  }
}

/// El aviso fijo de la entrevista en curso arriba del mapa, con un margen. Sin entrevista no ocupa
/// nada.
class _AvisoDeLaEntrevista extends ConsumerWidget {
  const _AvisoDeLaEntrevista({
    required this.colportorId,
    required this.alturaMaxima,
    required this.alMedirAlto,
  });

  final String colportorId;

  /// Cuánto mide de alto lo que se dibuja (`0` sin entrevista): el aviso del mapa se acomoda debajo.
  final ValueChanged<double> alMedirAlto;

  /// Lo que queda libre arriba: el aviso no pasa de ahí menos el lugar de «Referencias» (con el
  /// texto grande se desplaza).
  final double alturaMaxima;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hay = ref.watch(entrevistaEnCursoProvider(colportorId).select((e) => e.hayEntrevista));
    if (!hay) return MedirAlto(alMedir: alMedirAlto, child: const SizedBox.shrink());
    // Le deja a «Referencias» su lugar debajo (8 + 48 dp) más el margen: el aviso se desplaza dentro
    // de lo que sobra y, si no sobra casi nada, conserva una fila (QA de #450).
    const lugarDeReferencias = 64.0;
    final tope = math.max(alturaMaxima - lugarDeReferencias, math.min(alturaMaxima, 56.0));
    return MedirAlto(
      alMedir: alMedirAlto,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: tope),
        child: SingleChildScrollView(
          primary: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: AvisoEntrevistaEnCurso(colportorId: colportorId),
          ),
        ),
      ),
    );
  }
}

/// El pin del alta sobre el mapa (vista 41) y las etiquetas de 41B («La nueva», «Ya registrada · a
/// 12 m», «A · a 12 m»). El pin se arrastra en N·01 (41A); en los otros pasos queda quieto. Lo que no
/// es el pin deja pasar los toques al mapa.
class _PinDelAlta extends StatefulWidget {
  const _PinDelAlta({required this.camara, required this.estado, required this.alMover});

  final ValueListenable<CamaraMapa?> camara;
  final AltaUbicacionState estado;
  final ValueChanged<Coordenadas> alMover;

  /// Lo que dice el lector de pantalla del pin (canvas: «Casa nueva»).
  static const etiqueta = 'Casa nueva';

  /// Lo que puede hacer con él en N·01.
  static const pista = 'Arrastralo para moverlo';

  @override
  State<_PinDelAlta> createState() => _PinDelAltaState();
}

class _PinDelAltaState extends State<_PinDelAlta> {
  /// Dónde está la punta mientras se arrastra (en la vista del mapa), o `null` sin arrastre.
  Offset? _arrastre;

  bool get _sePuedeMover => widget.estado.paso == PasoAlta.posicion && !widget.estado.guardando;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, caja) {
        final tamano = caja.biggest;
        return ValueListenableBuilder<CamaraMapa?>(
          valueListenable: widget.camara,
          builder: (context, camara, _) {
            if (camara == null || tamano.isEmpty) return const SizedBox.shrink();
            Offset enPantalla(Coordenadas punto) {
              final (:x, :y) = ProyeccionMercator.aPantalla(
                punto,
                camara,
                ancho: tamano.width,
                alto: tamano.height,
              );
              return Offset(x, y);
            }

            final punto = widget.estado.punto;
            final candidatas = widget.estado.candidatas;
            final punta = _arrastre ?? (punto == null ? null : enPantalla(punto));
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                for (var i = 0; i < candidatas.length; i++)
                  _etiqueta(
                    enPantalla(candidatas[i].ubicacion.coordenadas),
                    candidatas.length > 1
                        ? TextosAltaMapa.candidataA(
                            FormatoUbicaciones.rotuloCandidata(i),
                            FormatoUbicaciones.distancia(candidatas[i].distanciaMetros),
                          )
                        : TextosAltaMapa.yaRegistradaA(
                            FormatoUbicaciones.distancia(candidatas[i].distanciaMetros),
                          ),
                    sobre: 30,
                  ),
                if (punta != null && candidatas.isNotEmpty)
                  _etiqueta(punta, TextosAltaMapa.laNueva, sobre: 54),
                if (punta != null)
                  Positioned(
                    left: punta.dx - 24,
                    top: punta.dy - 56,
                    width: 48,
                    height: 56,
                    child: Semantics(
                      label: _PinDelAlta.etiqueta,
                      hint: _sePuedeMover ? _PinDelAlta.pista : null,
                      excludeSemantics: true,
                      child: GestureDetector(
                        key: const Key('alta_mapa_pin'),
                        behavior: HitTestBehavior.opaque,
                        onPanStart: _sePuedeMover ? (_) => setState(() => _arrastre = punta) : null,
                        onPanUpdate: _sePuedeMover
                            ? (d) => setState(() => _arrastre = (_arrastre ?? punta) + d.delta)
                            : null,
                        onPanEnd: _sePuedeMover
                            ? (_) {
                                final fin = _arrastre;
                                setState(() => _arrastre = null);
                                if (fin == null) return;
                                widget.alMover(
                                  ProyeccionMercator.dePantalla(
                                    fin.dx,
                                    fin.dy,
                                    camara,
                                    ancho: tamano.width,
                                    alto: tamano.height,
                                  ),
                                );
                              }
                            : null,
                        onPanCancel: () => setState(() => _arrastre = null),
                        child: const Align(
                          alignment: Alignment.bottomCenter,
                          child: PinAlta(etiqueta: _PinDelAlta.etiqueta),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// Una etiqueta centrada [sobre] dp por encima de [punto]. No atrapa toques.
  Widget _etiqueta(Offset punto, String texto, {required double sobre}) {
    return Positioned(
      left: punto.dx - 90,
      top: punto.dy - sobre - 28,
      width: 180,
      height: 28,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: context.colores.texto,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: context.colores.sobreNavy,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
