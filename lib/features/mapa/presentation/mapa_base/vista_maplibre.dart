import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../../core/logging/app_logger.dart';
import '../../domain/services/proyeccion_mercator.dart';
import '../../domain/value_objects/camara_mapa.dart';
import '../../domain/value_objects/coordenadas.dart';
import '../../domain/value_objects/limites_camara.dart';
import 'estilo_mapa.dart';
import 'marcador_cercano.dart';
import 'marcador_estado.dart';
import 'modelo_mapa_base.dart';
import 'recursos_mapa_providers.dart';
import 'seleccion_toque.dart';
import 'unidades_vista_nativa.dart';

/// La vista nativa de `MapaBase`: MapLibre Native (Android e iOS) con el estilo de
/// [ConstructorEstiloMapa]. Es la implementación por defecto de [ConstructorVistaMapa].
Widget construirVistaMapLibre(
  BuildContext context,
  ConfigVistaMapa config,
  EventosVistaMapa eventos,
) => VistaMapLibre(config: config, eventos: eventos);

class VistaMapLibre extends ConsumerStatefulWidget {
  const VistaMapLibre({super.key, required this.config, required this.eventos});

  final ConfigVistaMapa config;
  final EventosVistaMapa eventos;

  @override
  ConsumerState<VistaMapLibre> createState() => _VistaMapLibreState();
}

class _VistaMapLibreState extends ConsumerState<VistaMapLibre> {
  static const _modulo = LogModulo.map;

  ml.MapLibreMapController? _controlador;
  var _estiloListo = false;
  String? _estilo;
  Object? _claveEstilo;
  var _avisoError = false;

  /// Las imágenes de los puntos (las etiquetas de «cerca tuyo» de `MarcadorCercano` y las insignias
  /// y cuadrados de estado de `MarcadorEstado`) que ya están registradas en el estilo que se ve, y
  /// las que no se pudieron registrar (no se vuelve a intentar hasta que el estilo se recargue: esos
  /// puntos se dibujan con el círculo de respaldo). Recargar el estilo las pierde.
  final _etiquetas = <String>{};
  final _etiquetasFallidas = <String>{};
  var _generacionEstilo = 0;

  /// Cuál es el último pedido de empujar los puntos: si mientras se pintaban las etiquetas llegó
  /// otro, el viejo se descarta (no pisa lo nuevo).
  var _secuenciaPuntos = 0;

  /// Cuántas veces se armó el mapa nativo: «Reintentar» descarta el que no avisó que cargó el
  /// estilo y arma otro (otra vista de plataforma), con la cámara donde estaba ([_camaraAlRearmar]).
  var _armado = 0;
  ml.CameraPosition? _camaraAlRearmar;

  @override
  void initState() {
    super.initState();
    // En qué está la preparación se le avisa a `MapaBase`, que es quien se lo dice al colportor
    // (#780): acá, mientras prepara o si no pudo, solo queda el color liso.
    ref.listenManual(
      recursosMapaProvider,
      (_, recursos) => _alCambiarRecursos(recursos),
      fireImmediately: true,
    );
  }

  void _avisarCarga(CargaVistaMapa estado) => widget.eventos.carga(estado, reintentar: _reintentar);

  void _alCambiarRecursos(AsyncValue<RecursosMapa> recursos) {
    // Con los recursos listos lo que falta es el estilo: lo avisan [_estiloPara] y [_alCargarEstilo].
    if (recursos.hasValue) return;
    if (recursos.isLoading) {
      _avisarCarga(CargaVistaMapa.preparando);
      return;
    }
    if (!_avisoError) {
      _avisoError = true;
      AppLogger.instance.error(
        _modulo,
        'recursos',
        'No se pudieron preparar los recursos',
        {},
        recursos.error,
        recursos.stackTrace,
      );
    }
    _avisarCarga(CargaVistaMapa.falloAlPreparar);
  }

  /// El «Reintentar» del aviso de `MapaBase`. Sin recursos, los prepara de nuevo (el resultado
  /// llega por [_alCambiarRecursos]). Con recursos, lo que falló es el mapa nativo, que no avisó que
  /// cargó el estilo: se arma otro.
  void _reintentar() {
    if (!mounted) return;
    if (!ref.read(recursosMapaProvider).hasValue) {
      ref.invalidate(recursosMapaProvider);
      return;
    }
    setState(() {
      _camaraAlRearmar = _controlador?.cameraPosition ?? _camaraAlRearmar;
      _controlador = null;
      _estiloListo = false;
      _armado++;
    });
    _avisarCarga(CargaVistaMapa.dibujando);
  }

  @override
  void didUpdateWidget(VistaMapLibre anterior) {
    super.didUpdateWidget(anterior);
    final config = widget.config;
    final antes = anterior.config;
    if (!listEquals(config.puntos, antes.puntos)) unawaited(_empujarPuntos());
    if (config.precision != antes.precision) unawaited(_empujarPrecision());
    if (config.cercania != antes.cercania) unawaited(_empujarCercania());
    if (!listEquals(config.zonas, antes.zonas)) unawaited(_empujarZonas());
  }

  /// El estilo no cambia mientras no cambie lo que lo define: cambiarlo recarga la vista entera.
  /// Los puntos y el radio de precisión no lo definen (entran por `setGeoJsonSource`).
  String _estiloPara(RecursosMapa recursos) {
    final config = widget.config;
    final clave = (recursos, config.fuente, config.agruparPuntos, config.fondo, config.colorNuevo);
    if (_estilo == null || _claveEstilo != clave) {
      final directorio = recursos.directorio;
      _estilo = directorio == null
          ? ConstructorEstiloMapa.construirSinRecursos(
              estiloBase: recursos.estiloBase,
              config: config,
            )
          : ConstructorEstiloMapa.construir(
              estiloBase: recursos.estiloBase,
              directorioRecursos: directorio,
              config: config,
            );
      _claveEstilo = clave;
      _estiloListo = false;
      // Un estilo nuevo es otra espera: el plazo de `MapaBase` vuelve a correr.
      _avisarCarga(CargaVistaMapa.dibujando);
    }
    return _estilo!;
  }

  Future<void> _empujarPuntos() async {
    final controlador = _controlador;
    if (controlador == null || !_estiloListo) return;
    final numero = ++_secuenciaPuntos;
    final puntos = widget.config.puntos;
    try {
      await _registrarImagenes(controlador, puntos);
      if (!mounted || numero != _secuenciaPuntos) return;
      // Los dos juntos: un punto que cambia de estilo (el que se toca, el que queda cerca del GPS,
      // el que pasa a cuadrado al acercar) pasa de una fuente a la otra, y entre un empujón y el otro
      // se vería dos veces o ninguna.
      await Future.wait([
        controlador.setGeoJsonSource(
          ConstructorEstiloMapa.fuentePuntos,
          ConstructorEstiloMapa.coleccionPuntos(puntos, imagenes: {..._etiquetas}),
        ),
        controlador.setGeoJsonSource(
          ConstructorEstiloMapa.fuentePuntosLibres,
          ConstructorEstiloMapa.coleccionPuntosLibres(puntos, imagenes: {..._etiquetas}),
        ),
      ]);
    } on Object catch (e, s) {
      AppLogger.instance.error(_modulo, 'puntos', 'No se pudieron actualizar los puntos', {}, e, s);
    }
  }

  /// Pinta y registra en el estilo la imagen que cada punto necesita y todavía no tiene: la etiqueta
  /// de «cerca tuyo» (una por número de puerta y estado: son pocas), la insignia de estado de lejos
  /// y el cuadrado de estado de cerca (una por estado: nueve como mucho) y el aro del cuadrado
  /// seleccionado. Una que falla no frena a las demás ni a los puntos: ese punto se dibuja con el
  /// círculo de respaldo.
  Future<void> _registrarImagenes(
    ml.MapLibreMapController controlador,
    List<PuntoMapa> puntos,
  ) async {
    final escala = UnidadesVistaNativa.paraImagenes(
      densidad: MediaQuery.devicePixelRatioOf(context),
    );
    final generacion = _generacionEstilo;
    final pendientes = <String, Future<Uint8List> Function()>{};
    for (final punto in puntos) {
      final etiqueta = punto.etiqueta;
      final variante = punto.variante;
      switch (punto.estilo) {
        case EstiloPunto.cercano when etiqueta != null:
          pendientes[MarcadorCercano.nombre(etiqueta, variante)] = () =>
              MarcadorCercano.dibujar(etiqueta, escala: escala, variante: variante);
        case EstiloPunto.conEstado when variante != null:
          pendientes[MarcadorEstado.nombreInsignia(variante)] = () =>
              MarcadorEstado.dibujarInsignia(variante, escala: escala);
        case EstiloPunto.cuadrado || EstiloPunto.cuadradoSeleccionado when variante != null:
          pendientes[MarcadorEstado.nombreCuadrado(variante)] = () =>
              MarcadorEstado.dibujarCuadrado(variante, escala: escala);
          if (punto.estilo == EstiloPunto.cuadradoSeleccionado) {
            pendientes[MarcadorEstado.nombreAro] = () => MarcadorEstado.dibujarAro(escala: escala);
          }
        default:
          break;
      }
    }
    for (final MapEntry(key: nombre, value: dibujar) in pendientes.entries) {
      if (_etiquetas.contains(nombre) || _etiquetasFallidas.contains(nombre)) continue;
      try {
        final imagen = await dibujar();
        await controlador.addImage(nombre, imagen);
        // Si el estilo se recargó mientras tanto, la imagen quedó en el viejo.
        if (generacion == _generacionEstilo) _etiquetas.add(nombre);
      } on Object catch (e, s) {
        if (generacion == _generacionEstilo) _etiquetasFallidas.add(nombre);
        AppLogger.instance.error(
          _modulo,
          'etiqueta',
          'No se pudo registrar la imagen de un punto',
          {},
          e,
          s,
        );
      }
    }
  }

  Future<void> _empujarPrecision() async {
    final controlador = _controlador;
    if (controlador == null || !_estiloListo) return;
    try {
      await controlador.setGeoJsonSource(
        ConstructorEstiloMapa.fuentePrecision,
        ConstructorEstiloMapa.poligonoPrecision(widget.config.precision),
      );
    } on Object catch (e, s) {
      AppLogger.instance.error(_modulo, 'precision', 'No se pudo actualizar el radio', {}, e, s);
    }
  }

  /// Las zonas y sus nombres (#511): dos fuentes que se actualizan juntas, para que una zona y su
  /// nombre no se vean en cuadros distintos.
  Future<void> _empujarZonas() async {
    final controlador = _controlador;
    if (controlador == null || !_estiloListo) return;
    final zonas = widget.config.zonas;
    try {
      await Future.wait([
        controlador.setGeoJsonSource(
          ConstructorEstiloMapa.fuenteZonas,
          ConstructorEstiloMapa.coleccionZonas(zonas),
        ),
        controlador.setGeoJsonSource(
          ConstructorEstiloMapa.fuenteZonasRotulos,
          ConstructorEstiloMapa.coleccionRotulosDeZonas(zonas),
        ),
      ]);
    } on Object catch (e, s) {
      AppLogger.instance.error(_modulo, 'zonas', 'No se pudieron actualizar las zonas', {}, e, s);
    }
  }

  Future<void> _empujarCercania() async {
    final controlador = _controlador;
    if (controlador == null || !_estiloListo) return;
    try {
      await controlador.setGeoJsonSource(
        ConstructorEstiloMapa.fuenteCercania,
        ConstructorEstiloMapa.poligonoCercania(widget.config.cercania),
      );
    } on Object catch (e, s) {
      AppLogger.instance.error(_modulo, 'cercania', 'No se pudo actualizar el área', {}, e, s);
    }
  }

  void _alCargarEstilo() {
    _estiloListo = true;
    // También si llega tarde, con el aviso ya puesto: el mapa se ve y el aviso se va solo.
    _avisarCarga(CargaVistaMapa.lista);
    // Un estilo nuevo arranca sin las imágenes que se habían registrado.
    _generacionEstilo++;
    _etiquetas.clear();
    _etiquetasFallidas.clear();
    // Entre que se armó el estilo y se cargó pudieron cambiar los puntos.
    unawaited(_empujarPuntos());
    unawaited(_empujarPrecision());
    unawaited(_empujarCercania());
    unawaited(_empujarZonas());
  }

  CamaraMapa _aCamara(ml.CameraPosition posicion) => CamaraMapa(
    centro: Coordenadas(lat: posicion.target.latitude, lon: posicion.target.longitude),
    zoom: posicion.zoom,
    rumbo: posicion.bearing,
  );

  void _alQuedarQuieta() {
    final posicion = _controlador?.cameraPosition;
    if (posicion != null) widget.eventos.camaraQuieta(_aCamara(posicion));
  }

  /// Cuántas unidades de la vista nativa tiene un dp: Android da los toques y consulta en píxeles
  /// nativos (la densidad del teléfono), iOS en puntos (1).
  double _unidadesPorDp() => UnidadesVistaNativa.paraToques(
    plataforma: defaultTargetPlatform,
    densidad: MediaQuery.devicePixelRatioOf(context),
  );

  /// El punto o grupo más cercano al toque dentro de un área de 48 dp (el objetivo táctil mínimo),
  /// o `null` si no hay ninguno. Las coordenadas del toque son las de la vista nativa.
  ///
  /// Con casas dibujadas como cuadrados (vista 39, M·02) el toque elige la más cercana **dentro de
  /// 44 dp** del dedo (decisión de Cristian del 23/10, «Números casas»): un cuadrado mide 40 y no se
  /// tapan entre sí, así que tocar en el hueco entre dos elige la más cerca, y tocar lejos de todas
  /// no elige ninguna.
  Future<Object?> _elementoTocado(
    ml.MapLibreMapController controlador,
    math.Point<double> punto,
    Coordenadas toque,
    double unidadesPorDp,
    List<String> capas,
  ) async {
    final cuadrados = widget.config.hayCuadrados;
    final hallados = await controlador.queryRenderedFeaturesInRect(
      cuadrados
          ? SeleccionToque.areaDeCuadrados(punto, unidadesPorDp: unidadesPorDp)
          : SeleccionToque.area(punto, unidadesPorDp: unidadesPorDp),
      capas,
      null,
    );
    double? maximoMetros;
    if (cuadrados) {
      final zoom = controlador.cameraPosition?.zoom;
      if (zoom != null) {
        maximoMetros =
            SeleccionToque.radioDeCuadradosDp * ProyeccionMercator.metrosPorPixel(toque.lat, zoom);
      }
    }
    return SeleccionToque.masCercano(hallados, toque, maximoMetros: maximoMetros);
  }

  Future<void> _alTocar(math.Point<double> punto, ml.LatLng coordenadas) async {
    final controlador = _controlador;
    final toque = Coordenadas(lat: coordenadas.latitude, lon: coordenadas.longitude);
    final unidades = _unidadesPorDp();
    if (widget.config.puntosTocables && controlador != null) {
      try {
        final elemento = await _elementoTocado(
          controlador,
          punto,
          toque,
          unidades,
          ConstructorEstiloMapa.capasTocables,
        );
        if (elemento != null && await _tocarElemento(controlador, elemento)) return;
      } on Object catch (e, s) {
        AppLogger.instance.error(
          _modulo,
          'toque',
          'No se pudo consultar el punto tocado',
          {},
          e,
          s,
        );
      }
    }
    widget.eventos.toque(toque);
  }

  /// Un toque largo en un punto vacío. Si hay un punto o un grupo bajo el dedo (en el área de
  /// 48 dp) no es un atajo para dar de alta: es el colportor apoyado en un marcador. «Tu ubicación»
  /// no cuenta: no tiene acción, y apoyar el dedo junto a la casa que se quiere registrar (donde el
  /// colportor está parado) tiene que abrir el alta.
  Future<void> _alTocarLargo(math.Point<double> punto, ml.LatLng coordenadas) async {
    final controlador = _controlador;
    final toque = Coordenadas(lat: coordenadas.latitude, lon: coordenadas.longitude);
    final unidades = _unidadesPorDp();
    if (widget.config.puntosTocables && controlador != null) {
      try {
        final elemento = await _elementoTocado(
          controlador,
          punto,
          toque,
          unidades,
          ConstructorEstiloMapa.capasTocablesLargo,
        );
        if (elemento != null) return;
      } on Object catch (e, s) {
        AppLogger.instance.error(
          _modulo,
          'toque',
          'No se pudo consultar el punto tocado',
          {},
          e,
          s,
        );
      }
    }
    widget.eventos.toqueLargo(toque);
  }

  /// Un punto avisa su id; un grupo acerca el mapa hasta que se separe. `false` si no se entendió
  /// el elemento (el toque se trata como un toque al mapa).
  Future<bool> _tocarElemento(ml.MapLibreMapController controlador, Object? elemento) async {
    if (elemento is! Map<String, dynamic>) return false;
    final propiedades = elemento['properties'];
    if (propiedades is! Map<String, dynamic>) return false;
    if (propiedades['cluster'] == true) {
      final id = propiedades['cluster_id'];
      final geometria = elemento['geometry'];
      if (id is! num || geometria is! Map<String, dynamic>) return false;
      final coordenadas = geometria['coordinates'];
      if (coordenadas is! List<dynamic> || coordenadas.length < 2) return false;
      final zoom = await controlador.getClusterExpansionZoom(
        ConstructorEstiloMapa.fuentePuntos,
        id.toInt(),
      );
      await controlador.animateCamera(
        ml.CameraUpdate.newLatLngZoom(
          ml.LatLng((coordenadas[1] as num).toDouble(), (coordenadas[0] as num).toDouble()),
          zoom.toDouble(),
        ),
      );
      return true;
    }
    final id = propiedades['id'];
    if (id is! String) return false;
    widget.eventos.toquePunto(id);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final recursos = ref.watch(recursosMapaProvider).value;
    // Mientras prepara, o si no pudo, el color liso: encima `MapaBase` dice qué pasa («Cargando el
    // mapa…», o el aviso con «Reintentar»), según lo que le avisó [_alCambiarRecursos].
    if (recursos == null) return ColoredBox(color: config.fondo);
    return _mapa(config, _estiloPara(recursos));
  }

  Widget _mapa(ConfigVistaMapa config, String estilo) {
    final camara = config.camaraInicial;
    return ml.MapLibreMap(
      key: ValueKey(_armado),
      styleString: estilo,
      initialCameraPosition:
          _camaraAlRearmar ??
          ml.CameraPosition(
            target: ml.LatLng(camara.centro.lat, camara.centro.lon),
            zoom: camara.zoom,
          ),
      minMaxZoomPreference: ml.MinMaxZoomPreference(config.zoomMinimo, config.zoomMaximo),
      // El centro de la cámara no sale del paquete de mapa: fuera de él no hay teselas.
      cameraTargetBounds: _limitesNativos(config.limites),
      scrollGesturesEnabled: config.interaccion.desplazar,
      zoomGesturesEnabled: config.interaccion.zoom,
      doubleClickZoomEnabled: config.dobleToqueZoom,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      logoEnabled: false,
      // La atribución («© OpenStreetMap») la dibuja `MapaBase`, en Flutter; el botón nativo se
      // corre fuera de la vista para que no se superponga con los controles de la pantalla.
      attributionButtonMargins: const math.Point(-200, -200),
      trackCameraPosition: true,
      // Los puntos son capas del estilo, no anotaciones: sin los administradores de anotaciones el
      // mapa dibuja más rápido.
      annotationOrder: const [],
      onMapCreated: (controlador) {
        _controlador = controlador;
        widget.eventos.listo(_PuertoMapLibre(controlador));
      },
      onStyleLoadedCallback: _alCargarEstilo,
      onCameraMove: (posicion) => widget.eventos.camaraMovida(_aCamara(posicion)),
      onCameraIdle: _alQuedarQuieta,
      onMapClick: (punto, coordenadas) => unawaited(_alTocar(punto, coordenadas)),
      onMapLongClick: (punto, coordenadas) => unawaited(_alTocarLargo(punto, coordenadas)),
    );
  }
}

/// Los límites de la cámara para MapLibre; sin límites, sin tope.
ml.CameraTargetBounds _limitesNativos(LimitesCamara? limites) {
  if (limites == null || limites.soloZoom) return ml.CameraTargetBounds.unbounded;
  final area = limites.area;
  return ml.CameraTargetBounds(
    ml.LatLngBounds(
      southwest: ml.LatLng(area.sur, area.oeste),
      northeast: ml.LatLng(area.norte, area.este),
    ),
  );
}

class _PuertoMapLibre implements PuertoVistaMapa {
  const _PuertoMapLibre(this._controlador);

  final ml.MapLibreMapController _controlador;

  @override
  Future<void> moverCamara(CamaraMapa camara) async {
    await _controlador.moveCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: ml.LatLng(camara.centro.lat, camara.centro.lon),
          zoom: camara.zoom,
          bearing: camara.rumbo,
        ),
      ),
    );
  }
}
