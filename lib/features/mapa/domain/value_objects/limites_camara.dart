import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../../../tiles/domain/entities/paquete_tiles.dart' show BboxPaquete;
import 'area_mapa.dart';
import 'camara_mapa.dart';
import 'coordenadas.dart';

/// Hasta dónde puede llegar la cámara del mapa principal: el rectángulo del paquete de mapa de la
/// ciudad (con un margen) y el zoom más lejano.
///
/// Un paquete PMTiles solo trae teselas de su rectángulo: más allá, el mapa es un color liso que
/// parece un error. Los límites salen del paquete que dibuja el mapa (su encabezado si está
/// descargado, el `bbox` del catálogo si se ve en línea), nunca de una lista de ciudades: los
/// paquetes se regeneran y su rectángulo cambia.
final class LimitesCamara extends Equatable {
  const LimitesCamara({
    required this.area,
    required this.zoomMinimo,
    this.nombre,
    this.soloZoom = false,
  });

  /// Los límites de [bbox]: el mismo rectángulo con [margenFraccion] de cada lado de margen (y no
  /// menos de [margenMinimoGrados]), para que no se sienta una pared en el borde del paquete.
  /// [nombre] es el de la ciudad, para los avisos.
  factory LimitesCamara.desdeBbox(BboxPaquete bbox, {String? nombre}) {
    final margenLon = math.max((bbox.este - bbox.oeste) * margenFraccion, margenMinimoGrados);
    final margenLat = math.max((bbox.norte - bbox.sur) * margenFraccion, margenMinimoGrados);
    final ancho = bbox.este - bbox.oeste;
    // El zoom al que el ancho del paquete entra justo en [anchoDeReferenciaDp] (un teléfono
    // chico), acotado a [zoomMinimoLejano]–[zoomMinimoCercano].
    final zoomDelAncho = math.log(anchoDeReferenciaDp * 360 / (ancho * 512)) / math.ln2;
    return LimitesCamara(
      area: AreaMapa(
        sur: math.max(bbox.sur - margenLat, -90),
        oeste: math.max(bbox.oeste - margenLon, -180),
        norte: math.min(bbox.norte + margenLat, 90),
        este: math.min(bbox.este + margenLon, 180),
      ),
      zoomMinimo: zoomDelAncho.isFinite
          ? zoomDelAncho.clamp(zoomMinimoLejano, zoomMinimoCercano).toDouble()
          : zoomMinimoCercano,
      nombre: nombre,
    );
  }

  /// Cuánto se agranda el rectángulo del paquete de cada lado, en fracción de su lado.
  static const margenFraccion = 0.10;

  /// El margen mínimo de cada lado, en grados (~550 m): un paquete de 1 km de lado no queda con
  /// la cámara pegada al borde.
  static const margenMinimoGrados = 0.005;

  /// El zoom más lejano al que se llega con una ciudad chica o mediana. A zoom 11 un teléfono
  /// muestra unos 11 km de ancho: un municipio entero, y el paquete de una ciudad (que se corta
  /// alineado a teselas de zoom 12 con un margen) lo cubre sin bordes a la vista.
  static const zoomMinimoCercano = 11.0;

  /// Lo más lejos que se deja alejar con una ciudad grande (Montevideo mide ~36 km): a zoom 10 entra
  /// casi toda en un teléfono.
  static const zoomMinimoLejano = 10.0;

  /// El ancho de pantalla con el que se calcula cuánto alejar: el de un teléfono chico, en dp.
  static const anchoDeReferenciaDp = 360.0;

  /// El rectángulo al que se limita el centro de la cámara.
  final AreaMapa area;

  /// El zoom más lejano que se deja (en la escala de MapLibre).
  final double zoomMinimo;

  /// La ciudad del paquete, si el catálogo la nombra.
  final String? nombre;

  /// Solo manda el zoom mínimo: el centro de la cámara no se limita. Es para los mapas con el pin
  /// fijo en el centro (alta y modificar una ubicación), donde el punto que se guarda es el centro:
  /// limitarlo lo correría de donde está parada la colportora.
  final bool soloZoom;

  /// Estos límites, pero solo con el zoom mínimo ([soloZoom]).
  LimitesCamara conSoloElZoom() =>
      LimitesCamara(area: area, zoomMinimo: zoomMinimo, nombre: nombre, soloZoom: true);

  /// El centro del rectángulo.
  Coordenadas get centro =>
      Coordenadas(lat: (area.sur + area.norte) / 2, lon: (area.oeste + area.este) / 2);

  /// ¿[punto] cae dentro de los límites?
  bool contiene(Coordenadas punto) => area.contiene(punto);

  /// La cámara más cercana a [camara] que respeta los límites: nunca más lejos que [zoomMinimo]
  /// y con el centro dentro del rectángulo (el punto del borde más cercano). Con [alCentro], un
  /// centro que cae afuera pasa al centro del rectángulo: para la cámara con la que abre el mapa,
  /// que no tiene un destino al que acercarse. Una cámara que ya los respeta vuelve igual.
  ///
  /// Con [soloZoom] una cámara que ya está al zoom mínimo o más cerca vuelve igual (el centro nunca
  /// se toca, por lejos que esté); una que está más lejos sube al zoom mínimo y, si su centro queda
  /// fuera del paquete (la vista de «todo Uruguay» del alta sin GPS), va al centro del paquete: a ese
  /// zoom, el centro del país es campo sin teselas.
  CamaraMapa ajustar(CamaraMapa camara, {bool alCentro = false}) {
    if (soloZoom) {
      if (camara.zoom.isFinite && camara.zoom >= zoomMinimo) return camara;
      final fuera = !contiene(camara.centro);
      return CamaraMapa(
        centro: fuera ? centro : camara.centro,
        zoom: zoomMinimo,
        rumbo: camara.rumbo,
      );
    }
    final zoom = camara.zoom.isFinite ? math.max(camara.zoom, zoomMinimo) : zoomMinimo;
    final adentro =
        camara.centro.lat.isFinite && camara.centro.lon.isFinite && contiene(camara.centro);
    final lat = !camara.centro.lat.isFinite || (alCentro && !adentro)
        ? centro.lat
        : camara.centro.lat.clamp(area.sur, area.norte).toDouble();
    final lon = !camara.centro.lon.isFinite || (alCentro && !adentro)
        ? centro.lon
        : camara.centro.lon.clamp(area.oeste, area.este).toDouble();
    if (zoom == camara.zoom && lat == camara.centro.lat && lon == camara.centro.lon) return camara;
    return CamaraMapa(
      centro: Coordenadas(lat: lat, lon: lon),
      zoom: zoom,
      rumbo: camara.rumbo,
    );
  }

  /// La cámara con la que abre el mapa si no hay nada mejor que mostrar: el centro del paquete, al
  /// zoom más lejano.
  CamaraMapa get camaraInicial => CamaraMapa(centro: centro, zoom: zoomMinimo);

  @override
  List<Object?> get props => [area, zoomMinimo, nombre, soloZoom];
}
