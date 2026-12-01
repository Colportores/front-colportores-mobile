import 'dart:async';
import 'dart:math' as math;

import 'package:colportores_mapa/colportores_mapa.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/app_logger.dart';
import '../../domain/services/fuente_mapa.dart';
import '../../domain/services/proyeccion_mercator.dart';
import '../../domain/value_objects/area_mapa.dart';
import '../../domain/value_objects/camara_mapa.dart';
import '../../domain/value_objects/coordenadas.dart';
import '../../domain/value_objects/limites_camara.dart';
import '../providers/mapa_base_providers.dart';
import '../widgets/aviso_mapa.dart';
import 'modelo_mapa_base.dart';
import 'zonas_mapa.dart';

/// Qué le dice el mapa al colportor sobre su propia carga (#780).
enum AvisoDeCargaMapa {
  /// El mapa se ve, o la vista no avisa nada de su carga: no hay aviso.
  ninguno,

  /// «Cargando el mapa…».
  cargando,

  /// «No pudimos mostrar el mapa», con «Reintentar».
  noSeDibuja;

  /// Hay un aviso sobre el mapa.
  bool get hay => this != ninguno;
}

/// El recuadro que tiene que quedar a la vista al abrir el mapa: la cámara más cercana que deja a
/// todos los [puntos] adentro, con [margen] píxeles libres en cada borde y sin pasar de
/// [zoomMaximo].
final class AjusteMapa extends Equatable {
  const AjusteMapa({required this.puntos, this.margen = 0, this.zoomMaximo = 18});

  final List<Coordenadas> puntos;
  final double margen;
  final double zoomMaximo;

  @override
  List<Object?> get props => [puntos, margen, zoomMaximo];
}

/// El mapa base de la app (vistas 03, 04, 06, 07 y 10): MapLibre Native con el estilo de backend
/// (#42), la paleta del canvas y los tiles de [fuente] —el paquete descargado, que anda sin red, o
/// el PMTiles online—. Sin tiles queda el color liso del diseño.
///
/// Los puntos, sus grupos y el radio de precisión del GPS se dibujan como capas del estilo, no
/// como widgets. La vista nativa está detrás de [ConstructorVistaMapa] (`constructorVistaMapaProvider`):
/// los tests de widgets la reemplazan por una falsa.
///
/// La cámara arranca en [camaraInicial] o en [ajuste] (uno de los dos). Después la mueve el
/// colportor (se avisa por [alMoverCamara]) o quien usa el mapa, por el [ControladorMapaBase] de
/// [alCrearse] (eso no se avisa como gesto).
///
/// Nunca queda como un lienzo liso sin explicación (#780): mientras la vista prepara lo que necesita
/// dice «Cargando el mapa…», y si no pudo prepararlo o el mapa nativo no avisa que cargó dentro de
/// [plazoDeCarga], «No pudimos mostrar el mapa» con «Reintentar». Lo que pasa lo avisa la vista
/// ([EventosVistaMapa.carga]); el aviso va acá, encima de la vista, para que el botón responda
/// también en los mapas sin gestos (que no dejan pasar ningún toque a la vista).
class MapaBase extends ConsumerStatefulWidget {
  const MapaBase({
    super.key,
    required this.fuente,
    this.camaraInicial,
    this.ajuste,
    this.zoomMinimo = 3,
    this.zoomMaximo = TokensMapa.zoomMaximo,
    this.limites,
    this.interaccion = const InteraccionMapa(),
    this.zoomSobreCentro = false,
    this.fondo = ColoresMapa.fondo,
    this.puntos = const [],
    this.zonas = const [],
    this.agruparPuntos = false,
    this.precision,
    this.cercania,
    this.reservaInferior = 0,
    this.reservaDerecha = _reservaDerechaPorDefecto,
    this.margenDelAviso = EdgeInsets.zero,
    this.plazoDeCarga = plazoDeCargaPorDefecto,
    this.alCambiarAviso,
    this.alCrearse,
    this.alMoverCamara,
    this.alQuedarQuieto,
    this.alTocar,
    this.alTocarLargo,
    this.alTocarPunto,
  }) : assert(camaraInicial != null || ajuste != null, 'Falta la cámara inicial o el ajuste');

  final FuenteMapa fuente;
  final CamaraMapa? camaraInicial;
  final AjusteMapa? ajuste;
  final double zoomMinimo;
  final double zoomMaximo;

  /// Hasta dónde llega la cámara: el rectángulo del paquete de mapa y el zoom más lejano (el que
  /// sea más cercano entre este y [zoomMinimo]). Con `null` no hay límites (sin paquete o sin su
  /// rectángulo el mapa no se bloquea). La cámara inicial y toda cámara que se pida por
  /// [ControladorMapaBase.moverCamara] se ajustan a ellos.
  final LimitesCamara? limites;
  final InteraccionMapa interaccion;

  /// El zoom con los dedos se hace sobre el centro del mapa: el pellizco y el doble toque (con su
  /// variante de un dedo, tocar y arrastrar) acercan y, al terminar, el mapa vuelve al centro que
  /// tenía antes, con el zoom nuevo. MapLibre acerca sobre el punto entre los dedos (o el tocado), y
  /// con un pin fijo en el centro eso correría el punto sin que el colportor lo mueva. El doble
  /// toque no se apaga: es la forma de acercar con un solo dedo.
  final bool zoomSobreCentro;

  /// La etiqueta del nodo de accesibilidad del punto del GPS (el canvas lo marca como imagen
  /// «Tu ubicación»). La precisión no se repite ahí: la dice el chip «GPS ±N m».
  static const textoTuUbicacion = 'Tu ubicación';

  /// El color de fondo: lo que se ve sin tiles y mientras cargan.
  final Color fondo;

  /// Lo que se dibuja encima del mapa. El punto [EstiloPunto.gps] además le suma al lector de
  /// pantalla un nodo «Tu ubicación» sobre el punto, sin acción, ubicado con la cámara de la última
  /// vez que el mapa quedó quieto; si el punto queda fuera de la pantalla no hay nodo.
  final List<PuntoMapa> puntos;

  /// Las zonas de las campañas del colportor (#511): un relleno y un borde por debajo de los
  /// puntos, con el nombre encima. No tapan ni reciben toques: el toque sigue siendo de los puntos.
  final List<ZonaMapa> zonas;
  final bool agruparPuntos;
  final CirculoPrecision? precision;

  /// El área punteada de «cerca tuyo» (vista 06); sin ella no se dibuja nada.
  final CirculoCercania? cercania;

  /// Lo que tapa el borde de abajo de la vista (la hoja de la vista 06): la atribución
  /// «© OpenStreetMap» se sube esos dp para quedar a la vista, no debajo de la hoja.
  final double reservaInferior;

  /// Lo que tapa el borde derecho de la vista, abajo (un botón flotante): la atribución deja libre
  /// ese ancho. Por defecto, un botón de 52 dp a 14 dp del borde y un respiro.
  final double reservaDerecha;

  /// Lo que la pantalla pone encima del mapa y no puede moverse (un aviso fijo arriba, una columna
  /// de botones, un rótulo): el aviso «No pudimos mostrar el mapa» y «Cargando el mapa…» se centran
  /// en lo que queda libre, sin pisarlo (#789). Se suma a [reservaInferior].
  final EdgeInsets margenDelAviso;

  static const _reservaDerechaPorDefecto = 80.0;

  /// Cuánto se espera a que la vista termine de cargar (preparar lo que necesita y que el mapa
  /// nativo avise que cargó el estilo) antes de decir «No pudimos mostrar el mapa». El estilo y sus
  /// recursos están en el teléfono (los tiles en línea se piden después y no cuentan), así que carga
  /// en menos de un segundo, y en un teléfono lento recién abierto, en dos o tres: 12 s es cuatro
  /// veces eso, y poco para quedarse mirando un color liso. Si carga después, el aviso se va solo.
  static const plazoDeCargaPorDefecto = Duration(seconds: 12);

  /// Cuánto se espera al mapa nativo sin decir nada: lo normal es que dibuje antes, y «Cargando el
  /// mapa…» parpadeando medio segundo cada vez que se abre un mapa molesta más de lo que explica.
  /// (Mientras la vista prepara, y después de «Reintentar», se dice desde el primer momento.)
  static const demoraDelCargando = Duration(milliseconds: 1500);

  /// El plazo de carga de este mapa: [plazoDeCargaPorDefecto], salvo en un test.
  final Duration plazoDeCarga;

  /// Avisa cuando el mapa pasa a decir «Cargando el mapa…» o «No pudimos mostrar el mapa», y cuando
  /// deja de decirlo. La pantalla esconde lo que depende del mapa dibujado (el pin del centro, los
  /// botones que lo mueven) mientras haya un aviso: sin mapa no marcan nada y taparían el aviso
  /// (#789). Se avisa después del cuadro, nunca en medio de un `build`.
  final ValueChanged<AvisoDeCargaMapa>? alCambiarAviso;

  /// El mapa existe: [ControladorMapaBase] para moverlo y leer la cámara.
  final ValueChanged<ControladorMapaBase>? alCrearse;

  /// El colportor movió el mapa (arrastre, o zoom que no sea de los de [zoomSobreCentro]). No avisa
  /// los movimientos que pidió el propio código ni lo que deja el zoom sobre el centro.
  final ValueChanged<CamaraMapa>? alMoverCamara;

  /// El mapa dejó de moverse: la cámara y el área que se ve.
  final void Function(CamaraMapa camara, AreaMapa area)? alQuedarQuieto;

  /// Se tocó el mapa en [Coordenadas] (no un punto).
  final ValueChanged<Coordenadas>? alTocar;

  /// El colportor mantuvo el dedo apoyado en un lugar vacío del mapa (sin punto ni grupo en los
  /// 48 dp alrededor del dedo): el atajo para dar de alta una ubicación ahí.
  final ValueChanged<Coordenadas>? alTocarLargo;

  /// Se tocó el punto con ese [PuntoMapa.id]. Un grupo no avisa: acerca el mapa hasta separarse.
  final ValueChanged<String>? alTocarPunto;

  @override
  ConsumerState<MapaBase> createState() => _MapaBaseState();
}

class _MapaBaseState extends ConsumerState<MapaBase>
    implements ControladorMapaBase, EventosVistaMapa {
  /// Cuánto después de soltar el último dedo de un pellizco se restaura el centro si la vista no
  /// avisó antes que dejó de moverse.
  static const _esperaRestaurarPellizco = Duration(milliseconds: 350);

  /// Cuánto después de un toque corto puede caer el segundo para que sea un doble toque (el mismo
  /// plazo de Android y de Flutter).
  static const _ventanaDobleToque = kDoubleTapTimeout;

  /// Lo mismo con el doble toque: MapLibre acerca con una animación (~300 ms) que arranca al soltar
  /// el segundo toque, y se la espera entera antes de dar por hecho que no hubo zoom.
  static const _esperaRestaurarDobleToque = Duration(milliseconds: 1000);

  /// El lado del nodo de «Tu ubicación»: lo que mide el punto azul (radio 9,5 más el borde).
  static const _ladoMarcaGps = 24.0;

  /// Un movimiento de cámara a menos de esto del destino que pidió el código es el eco de ese
  /// pedido, no un gesto: 1e-6 grados son unos 11 cm.
  static const _toleranciaEcoGrados = 1e-6;

  CamaraMapa? _inicial;
  CamaraMapa? _camara;
  Size _tamano = Size.zero;

  PuertoVistaMapa? _puerto;
  CamaraMapa? _pendiente;

  /// Los destinos que el código pidió hace poco y cuyo eco todavía puede llegar. El seguimiento de
  /// la ubicación (#670) mueve la cámara a cada lectura: si llega la segunda antes de que vuelva el
  /// eco de la primera, ese eco no es un gesto del colportor.
  final _ecos = <CamaraMapa>[];
  static const _ecosRecordados = 4;

  /// La cámara de la última vez que el mapa quedó quieto: con ella se ubica el nodo de «Tu ubicación».
  CamaraMapa? _camaraQuieta;

  final _dedos = <int, _Dedo>{};

  /// En lo que va del gesto hubo dos dedos a la vez (no es un toque).
  var _hubo2Dedos = false;

  /// Hay un zoom sobre el centro en curso (pellizco o doble toque): el centro se corre mientras
  /// dura y se restaura al terminar. No es un gesto del colportor.
  var _zoomPendiente = false;
  var _esDobleToque = false;
  int? _dedoDelDobleToque;

  /// Desde que arrancó el zoom llegó al menos un movimiento de cámara.
  var _huboMovimiento = false;
  Coordenadas? _centroPrevio;
  Timer? _timerRestaurar;

  /// Dónde cayó el último toque corto, mientras todavía puede ser el primero de un doble toque.
  Offset? _ultimoToque;
  Timer? _timerUltimoToque;

  /// El primer dedo del gesto lleva apoyado al menos [kLongPressTimeout]: es una pulsación larga,
  /// no el primer toque de un doble toque.
  var _pulsacionLarga = false;
  Timer? _timerPulsacionLarga;

  /// En qué está la carga de la vista, según lo que avisó. Una vista que no avisa está lista.
  var _carga = _Carga.lista;

  /// Mientras [_carga] es [_Carga.cargando]: ya se dice «Cargando el mapa…» (al mapa nativo se lo
  /// espera [MapaBase.demoraDelCargando] sin decir nada).
  var _cargandoALaVista = false;

  /// Lo que la vista sabe hacer para probar de nuevo: lo trae cada aviso de [carga].
  VoidCallback? _reintentarVista;

  /// El aviso de carga que ya se le contó a [MapaBase.alCambiarAviso].
  var _avisoNotificado = AvisoDeCargaMapa.ninguno;
  Timer? _timerPlazoCarga;
  Timer? _timerDemoraCargando;

  @override
  void initState() {
    super.initState();
    widget.alCrearse?.call(this);
  }

  @override
  void didUpdateWidget(MapaBase anterior) {
    super.didUpdateWidget(anterior);
    final ajuste = widget.ajuste;
    if (ajuste != null && ajuste != anterior.ajuste && _tamano.longestSide > 0) {
      unawaited(moverCamara(_resolverInicial()));
    }
    // Los límites llegan cuando se lee el paquete (puede ser después de abrir el mapa): si la
    // cámara quedó afuera, vuelve adentro.
    final limites = widget.limites;
    if (limites != null && limites != anterior.limites && _tamano.longestSide > 0) {
      final actual = camara;
      final ajustada = limites.ajustar(actual, alCentro: true);
      if (ajustada != actual) unawaited(moverCamara(ajustada));
    }
  }

  @override
  void dispose() {
    _timerRestaurar?.cancel();
    _timerUltimoToque?.cancel();
    _timerPulsacionLarga?.cancel();
    _timerPlazoCarga?.cancel();
    _timerDemoraCargando?.cancel();
    super.dispose();
  }

  bool get _zoomSobreCentro => widget.zoomSobreCentro && widget.interaccion.zoom;

  CamaraMapa _resolverInicial() {
    final camara = widget.camaraInicial ?? _camaraDelAjuste(widget.ajuste!);
    return widget.limites?.ajustar(camara, alCentro: true) ?? camara;
  }

  CamaraMapa _camaraDelAjuste(AjusteMapa ajuste) {
    return ProyeccionMercator.camaraQueAjusta(
      ajuste.puntos,
      ancho: _tamano.width,
      alto: _tamano.height,
      margen: ajuste.margen,
      zoomMaximo: ajuste.zoomMaximo,
    );
  }

  // ---- ControladorMapaBase --------------------------------------------------------------------

  @override
  CamaraMapa get camara => _camara ?? _inicial ?? _resolverInicial();

  @override
  Future<void> moverCamara(CamaraMapa camara) async {
    // Lo que se pide afuera de los límites se lleva al borde: la cámara nativa haría lo mismo, y
    // acá se sabe dónde quedó.
    camara = widget.limites?.ajustar(camara) ?? camara;
    _camara = camara;
    _ecos.add(camara);
    if (_ecos.length > _ecosRecordados) _ecos.removeAt(0);
    // Con un zoom sobre el centro en curso, lo que pide el código (por ejemplo, centrar en el punto
    // que se tocó) es el centro al que se vuelve al terminar, no el de antes del zoom.
    if (_zoomPendiente) _centroPrevio = camara.centro;
    final puerto = _puerto;
    if (puerto == null) {
      _pendiente = camara;
      return;
    }
    await _mover(puerto, camara);
  }

  Future<void> _mover(PuertoVistaMapa puerto, CamaraMapa camara) async {
    try {
      await puerto.moverCamara(camara);
    } on Object catch (e, s) {
      AppLogger.instance.error(LogModulo.map, 'camara', 'No se pudo mover el mapa', {}, e, s);
    }
  }

  // ---- EventosVistaMapa -----------------------------------------------------------------------

  @override
  void listo(PuertoVistaMapa puerto) {
    if (!mounted) return;
    _puerto = puerto;
    final pendiente = _pendiente;
    _pendiente = null;
    if (pendiente != null) unawaited(_mover(puerto, pendiente));
    _informarQuieta(pendiente ?? camara);
  }

  @override
  void carga(CargaVistaMapa estado, {required VoidCallback reintentar}) {
    if (!mounted) return;
    _reintentarVista = reintentar;
    // La vista avisa cuando se entera, y eso puede ser mientras se arma (en medio de un build, donde
    // no se puede pedir otro): ahí el aviso se anota al terminar el cuadro.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _anotarCarga(estado));
    } else {
      _anotarCarga(estado);
    }
  }

  @override
  void camaraMovida(CamaraMapa camara) {
    if (!mounted) return;
    _camara = camara;
    if (_esEcoDelCodigo(camara)) return;
    _ecos.clear();
    // Con el zoom sobre el centro este se corre (el zoom es sobre los dedos o el punto tocado): se
    // restaura al terminar.
    if (_zoomPendiente) {
      _huboMovimiento = true;
      return;
    }
    widget.alMoverCamara?.call(camara);
  }

  @override
  void camaraQuieta(CamaraMapa camara) {
    if (!mounted) return;
    _camara = camara;
    // Lo que sigue ya no es el eco de un pedido del código.
    _ecos.clear();
    if (_zoomPendiente) {
      // El doble toque anima: un «quieta» de antes de que arrancara no es el final del zoom.
      if (_dedos.isEmpty && (!_esDobleToque || _huboMovimiento)) _restaurarCentro();
      return;
    }
    _informarQuieta(camara);
  }

  @override
  void toque(Coordenadas coordenadas) {
    if (mounted) widget.alTocar?.call(coordenadas);
  }

  @override
  void toquePunto(String id) {
    if (mounted) widget.alTocarPunto?.call(id);
  }

  @override
  void toqueLargo(Coordenadas coordenadas) {
    if (mounted) widget.alTocarLargo?.call(coordenadas);
  }

  bool _esEcoDelCodigo(CamaraMapa camara) {
    return _ecos.any(
      (esperada) =>
          (camara.centro.lat - esperada.centro.lat).abs() < _toleranciaEcoGrados &&
          (camara.centro.lon - esperada.centro.lon).abs() < _toleranciaEcoGrados,
    );
  }

  void _informarQuieta(CamaraMapa camara) {
    _camaraQuieta = camara;
    // El nodo «Tu ubicación» se reubica cuando el mapa queda quieto.
    if (mounted && _puntoGps != null) setState(() {});
    final alQuedarQuieto = widget.alQuedarQuieto;
    if (alQuedarQuieto == null) return;
    final area = ProyeccionMercator.areaVisible(camara, ancho: _tamano.width, alto: _tamano.height);
    alQuedarQuieto(camara, area);
  }

  // ---- La carga de la vista (#780) ---------------------------------------------------------------
  //
  // La vista avisa en qué está; acá corre el plazo y se decide qué se le dice al colportor. Toda
  // espera tiene plazo (también la de preparar y la de un reintento que la vista no contesta), así
  // que «Cargando el mapa…» nunca queda para siempre: o se ve el mapa, o sale el aviso con
  // «Reintentar».

  void _anotarCarga(CargaVistaMapa estado) {
    if (!mounted) return;
    switch (estado) {
      case CargaVistaMapa.preparando:
        _esperarCarga(aLaVista: true);
      case CargaVistaMapa.dibujando:
        // Si ya se venía diciendo algo (se preparaba, se reintentó, o estaba el aviso), se sigue
        // diciendo; un mapa que recién se abre espera un momento callado.
        _esperarCarga(aLaVista: _carga == _Carga.fallo || _cargandoALaVista);
      case CargaVistaMapa.lista:
        _terminarCarga(_Carga.lista);
      case CargaVistaMapa.falloAlPreparar:
        _terminarCarga(_Carga.fallo);
    }
  }

  void _esperarCarga({required bool aLaVista}) {
    _timerPlazoCarga?.cancel();
    _timerDemoraCargando?.cancel();
    _timerPlazoCarga = Timer(widget.plazoDeCarga, () => _terminarCarga(_Carga.fallo));
    if (!aLaVista) {
      _timerDemoraCargando = Timer(MapaBase.demoraDelCargando, () {
        if (mounted && _carga == _Carga.cargando) setState(() => _cargandoALaVista = true);
      });
    }
    setState(() {
      _carga = _Carga.cargando;
      _cargandoALaVista = aLaVista;
    });
  }

  void _terminarCarga(_Carga resultado) {
    _timerPlazoCarga?.cancel();
    _timerDemoraCargando?.cancel();
    if (!mounted) return;
    setState(() {
      _carga = resultado;
      _cargandoALaVista = false;
    });
  }

  void _reintentarCarga() {
    // Con el primer toque el aviso deja de estar: un doble toque es un solo reintento.
    if (_carga != _Carga.fallo) return;
    _esperarCarga(aLaVista: true);
    _reintentarVista?.call();
  }

  // ---- Zoom sobre el centro -------------------------------------------------------------------
  //
  // MapLibre acerca sobre los dedos (pellizco) o sobre el punto tocado (doble toque, y tocar dos
  // veces y arrastrar): el centro se corre. Con [MapaBase.zoomSobreCentro] ese corrimiento no cuenta
  // como un gesto del colportor y, al terminar, el mapa vuelve al centro que tenía. El doble toque
  // se reconoce acá, con los punteros que ve el `Listener`, porque la vista nativa no avisa qué
  // gesto fue: solo manda cámaras.

  void _alBajarDedo(PointerDownEvent evento) {
    _timerRestaurar?.cancel();
    final segundoToque = _dedos.isEmpty && _esSegundoToque(evento.position);
    _olvidarUltimoToque();
    _dedos[evento.pointer] = _Dedo(evento.position);
    if (_dedos.length >= 2) _hubo2Dedos = true;
    if (_dedos.length == 1) _empezarPulsacion();
    if (!_zoomSobreCentro || _zoomPendiente) return;
    if (_dedos.length >= 2) {
      _iniciarZoom(dobleToque: false);
    } else if (segundoToque) {
      _iniciarZoom(dobleToque: true);
      _dedoDelDobleToque = evento.pointer;
    }
  }

  void _alMoverDedo(PointerMoveEvent evento) {
    final dedo = _dedos[evento.pointer];
    if (dedo == null) return;
    dedo.posicion = evento.position;
    // Un pellizco que ya terminó y un dedo que sigue arrastrando (o tocar, soltar un dedo y
    // arrastrar con el otro): es un arrastre del colportor, no el resto del zoom. Se avisa y se
    // deja de restaurar el centro, así no se descarta el ajuste. El dedo del doble toque en sí
    // (tocar dos veces y arrastrar) sí es zoom.
    if (_zoomPendiente &&
        _dedos.length == 1 &&
        evento.pointer != _dedoDelDobleToque &&
        dedo.seMovioDesdeReferencia) {
      _terminarZoomPorArrastre();
    }
  }

  void _alSoltarDedo(PointerEvent evento) {
    // El dedo que estaba apoyado cuando se cerró la pantalla todavía suelta su evento: no hay nada
    // que hacer, y un temporizador armado acá quedaría colgado.
    if (!mounted) return;
    final dedo = _dedos.remove(evento.pointer);
    if (dedo == null) return;
    if (_dedos.length == 1) {
      // El que queda ya no hace pellizco: lo que se mueva desde acá cuenta como arrastre.
      _dedos.values.single.reiniciarReferencia();
    }
    if (_dedos.isNotEmpty) return;
    final fueLarga = _pulsacionLarga;
    _terminarPulsacion();
    final fueToque =
        evento is PointerUpEvent && !_hubo2Dedos && !dedo.seMovioDesdeElInicio && !fueLarga;
    _hubo2Dedos = false;
    if (_zoomPendiente) {
      // Lo normal es que la vista avise que dejó de moverse y ahí se restaura; esto es por si no.
      _timerRestaurar?.cancel();
      _timerRestaurar = Timer(
        _esDobleToque ? _esperaRestaurarDobleToque : _esperaRestaurarPellizco,
        _restaurarCentro,
      );
    } else if (fueToque && _zoomSobreCentro) {
      _ultimoToque = evento.position;
      _timerUltimoToque = Timer(_ventanaDobleToque, _olvidarUltimoToque);
    }
  }

  void _empezarPulsacion() {
    _pulsacionLarga = false;
    _timerPulsacionLarga?.cancel();
    _timerPulsacionLarga = Timer(kLongPressTimeout, () => _pulsacionLarga = true);
  }

  void _terminarPulsacion() {
    _timerPulsacionLarga?.cancel();
    _timerPulsacionLarga = null;
    _pulsacionLarga = false;
  }

  bool _esSegundoToque(Offset posicion) {
    final anterior = _ultimoToque;
    return anterior != null && (posicion - anterior).distance <= kDoubleTapSlop;
  }

  void _olvidarUltimoToque() {
    _timerUltimoToque?.cancel();
    _timerUltimoToque = null;
    _ultimoToque = null;
  }

  void _iniciarZoom({required bool dobleToque}) {
    _zoomPendiente = true;
    _esDobleToque = dobleToque;
    _huboMovimiento = false;
    _centroPrevio = camara.centro;
  }

  /// Termina el zoom pendiente sin volver al centro: lo que sigue es un arrastre, y se avisa como
  /// tal (con la cámara de ahora; los siguientes movimientos llegan solos).
  void _terminarZoomPorArrastre() {
    _timerRestaurar?.cancel();
    _limpiarZoom();
    widget.alMoverCamara?.call(camara);
  }

  void _limpiarZoom() {
    _zoomPendiente = false;
    _esDobleToque = false;
    _huboMovimiento = false;
    _dedoDelDobleToque = null;
    _centroPrevio = null;
  }

  void _restaurarCentro() {
    _timerRestaurar?.cancel();
    if (!_zoomPendiente || !mounted) return;
    final centro = _centroPrevio;
    _limpiarZoom();
    if (centro == null) return;
    final destino = CamaraMapa(centro: centro, zoom: camara.zoom, rumbo: camara.rumbo);
    unawaited(moverCamara(destino));
    _informarQuieta(destino);
  }

  // ---- «Tu ubicación» -------------------------------------------------------------------------

  /// El punto del GPS, si el mapa lo dibuja.
  PuntoMapa? get _puntoGps {
    for (final punto in widget.puntos) {
      if (punto.estilo == EstiloPunto.gps) return punto;
    }
    return null;
  }

  /// Dónde cae el punto del GPS en la vista, con la cámara de la última vez que el mapa quedó
  /// quieto; `null` si no hay punto, la vista no está lista o el punto queda fuera de la pantalla.
  Offset? _posicionDelGps() {
    final punto = _puntoGps;
    final camara = _camaraQuieta;
    if (punto == null || camara == null || _tamano.isEmpty) return null;
    // Con el mapa girado (seguimiento «Seguir y girar», #670) el punto cae donde lo muestra la pantalla.
    final (:x, :y) = ProyeccionMercator.aPantalla(
      punto.coordenadas,
      camara,
      ancho: _tamano.width,
      alto: _tamano.height,
    );
    if (x < 0 || x > _tamano.width || y < 0 || y > _tamano.height) return null;
    return Offset(x, y);
  }

  /// Lo que le queda libre al aviso: la vista menos la hoja de abajo ([MapaBase.reservaInferior]) y lo
  /// que la pantalla pone encima ([MapaBase.margenDelAviso]). Si entre las dos no deja ni un renglón
  /// (la hoja alta con un teléfono chico), se ignora el margen de la pantalla: el aviso tiene que
  /// poder leerse y tocarse, aunque cubra un botón.
  Rect _zonaDelAviso() {
    final ancho = _tamano.width;
    final alto = _tamano.height;
    final margen = widget.margenDelAviso;
    final hoja = widget.reservaInferior.clamp(0, alto).toDouble();
    var arriba = margen.top;
    var abajo = hoja + margen.bottom;
    if (alto - arriba - abajo < _altoMinimoDelAviso) {
      arriba = 0;
      abajo = hoja;
    }
    final izquierda = margen.left.clamp(0, ancho / 2).toDouble();
    final derecha = margen.right.clamp(0, ancho / 2).toDouble();
    return Rect.fromLTRB(izquierda, arriba, ancho - derecha, alto - abajo);
  }

  /// Menos que esto de alto libre y el aviso se pone donde pueda: ni el título entra.
  static const _altoMinimoDelAviso = 96.0;

  /// Lo que el mapa le está diciendo al colportor de su carga.
  AvisoDeCargaMapa get _avisoActual => switch (_carga) {
    _Carga.fallo => AvisoDeCargaMapa.noSeDibuja,
    _Carga.cargando when _cargandoALaVista => AvisoDeCargaMapa.cargando,
    _ => AvisoDeCargaMapa.ninguno,
  };

  /// Le cuenta a la pantalla que el aviso cambió, al terminar el cuadro (en medio de un `build` no se
  /// puede pedir que otro widget se arme de nuevo).
  void _contarElAviso(AvisoDeCargaMapa aviso) {
    if (aviso == _avisoNotificado) return;
    _avisoNotificado = aviso;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.alCambiarAviso?.call(_avisoNotificado);
    });
  }

  // ---- Dibujo ---------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    _contarElAviso(_avisoActual);
    final constructor = ref.watch(constructorVistaMapaProvider);
    final colorNuevo = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(
      builder: (context, restricciones) {
        final tamano = restricciones.biggest;
        _tamano = Size(
          tamano.width.isFinite ? tamano.width : 0,
          tamano.height.isFinite ? tamano.height : 0,
        );
        final inicial = _inicial ??= _resolverInicial();
        _camara ??= inicial;
        final config = ConfigVistaMapa(
          fuente: widget.fuente,
          camaraInicial: inicial,
          zoomMinimo: math.max(widget.zoomMinimo, widget.limites?.zoomMinimo ?? 0),
          zoomMaximo: widget.zoomMaximo,
          limites: widget.limites,
          interaccion: widget.interaccion,
          dobleToqueZoom: widget.interaccion.zoom,
          fondo: widget.fondo,
          colorNuevo: colorNuevo,
          puntos: widget.puntos,
          agruparPuntos: widget.agruparPuntos,
          precision: widget.precision,
          cercania: widget.cercania,
          puntosTocables: widget.alTocarPunto != null,
          zonas: widget.zonas,
        );
        final marcaGps = _posicionDelGps();
        Widget vista = constructor(context, config, this);
        // Sin gestos el mapa es una imagen: los toques siguen de largo hacia el scroll de la
        // pantalla donde esté (la vista nativa los reclamaría todos).
        if (!widget.interaccion.hay) vista = IgnorePointer(child: vista);
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _alBajarDedo,
              onPointerMove: _alMoverDedo,
              onPointerUp: _alSoltarDedo,
              onPointerCancel: _alSoltarDedo,
              child: vista,
            ),
            if (marcaGps != null)
              Positioned(
                left: marcaGps.dx - _ladoMarcaGps / 2,
                top: marcaGps.dy - _ladoMarcaGps / 2,
                width: _ladoMarcaGps,
                height: _ladoMarcaGps,
                // Sin acción ni dibujo: solo el nodo que le dice a TalkBack dónde está el punto
                // azul (que es una capa del estilo y no un widget). No atrapa toques.
                child: Semantics(
                  container: true,
                  image: true,
                  label: MapaBase.textoTuUbicacion,
                  child: const SizedBox.expand(),
                ),
              ),
            if (widget.fuente.hayTiles)
              _AtribucionOsm(
                reservaInferior: widget.reservaInferior,
                reserva: widget.reservaDerecha,
              ),
            // Encima de todo y fuera del `IgnorePointer` de la vista, en lo que queda a la vista
            // (la hoja de la vista 06 tapa el borde de abajo).
            if (_carga == _Carga.fallo || (_carga == _Carga.cargando && _cargandoALaVista))
              Positioned.fromRect(
                rect: _zonaDelAviso(),
                child: _carga == _Carga.fallo
                    ? AvisoMapaSinDibujar(alReintentar: _reintentarCarga)
                    : const AvisoCargandoMapa(),
              ),
          ],
        );
      },
    );
  }
}

/// En qué está la carga de la vista para el colportor.
enum _Carga {
  /// El mapa se ve (o la vista no avisa nada de su carga).
  lista,

  /// Se espera a la vista, con el plazo corriendo.
  cargando,

  /// No se pudo preparar o venció el plazo: el aviso con «Reintentar».
  fallo,
}

/// Un dedo apoyado en el mapa: dónde empezó y dónde está.
class _Dedo {
  _Dedo(this.posicion) : inicio = posicion, referencia = posicion;

  final Offset inicio;
  Offset posicion;

  /// Desde dónde se mide si el dedo se movió «de verdad» ([kTouchSlop]): al apoyarse, o al soltarse
  /// el otro dedo de un pellizco.
  Offset referencia;

  bool get seMovioDesdeElInicio => (posicion - inicio).distance > kTouchSlop;
  bool get seMovioDesdeReferencia => (posicion - referencia).distance > kTouchSlop;

  void reiniciarReferencia() => referencia = posicion;
}

/// «© OpenStreetMap»: la atribución que pide la licencia de los datos (ODbL). Crece con el texto del
/// sistema y el lector de pantalla la lee. Si no entra en una línea baja a dos renglones, sin
/// elipsis, y a la derecha deja libre lo que ocupa un botón flotante del mapa.
class _AtribucionOsm extends StatelessWidget {
  const _AtribucionOsm({required this.reservaInferior, required this.reserva});

  /// El texto corto del token de lib-mapa (`TokensMapa.atribucionCorto`).
  static const texto = TokensMapa.atribucionCorto;

  /// Lo que tapa el borde de abajo (la hoja de la vista 06).
  final double reservaInferior;

  /// Del borde derecho: lo que ocupa un botón flotante.
  final double reserva;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 6,
      right: reserva,
      bottom: reservaInferior + 4,
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: IgnorePointer(
          // Un nodo propio para el lector de pantalla: no se mezcla con el rótulo del mapa.
          child: Semantics(
            container: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xCCFFFFFF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  texto,
                  style: TextStyle(fontSize: 10, height: 1.2, color: ColoresMapa.tinta),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
