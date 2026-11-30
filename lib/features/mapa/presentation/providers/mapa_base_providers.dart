import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../tiles/domain/entities/paquete_tiles.dart'
    show AmbitoTrabajo, BboxPaquete, PaqueteDescargado, PaqueteTiles;
import '../../../tiles/presentation/providers/tiles_providers.dart';
import '../../domain/entities/situacion_mapa.dart' show PaqueteHallado;
import '../../domain/services/fuente_mapa.dart';
import '../../domain/value_objects/limites_camara.dart';
import '../mapa_base/modelo_mapa_base.dart';
import '../mapa_base/vista_maplibre.dart';
import 'situacion_mapa_providers.dart';

/// De dónde salen los tiles del mapa de fondo de [AmbitoTrabajo] (HU-UBI-003, ADR-011): el paquete
/// PMTiles descargado (offline, el priorizado), el PMTiles del bucket de Storage (online) o nada.
final fuenteMapaProvider = Provider.autoDispose.family<FuenteMapa, AmbitoTrabajo>(
  (ref, ambito) => ref.watch(situacionMapaProvider(ambito).select((situacion) => situacion.fuente)),
);

/// El paquete descargado que dibuja el mapa de [AmbitoTrabajo] (el mismo que elige
/// `rutasDescargadasProvider`), con todo lo que se sabe de él. Un error al leer el registro cuenta
/// como «sin descarga».
final paqueteOfflineDelAmbitoProvider = StreamProvider.autoDispose
    .family<PaqueteDescargado?, AmbitoTrabajo>((ref, ambito) {
      if (!ambito.conocido) return Stream.value(null);
      return ref.watch(observarPaqueteOfflineUseCaseProvider)(ambito).handleError((Object _) {});
    });

/// Hasta dónde puede llegar la cámara del mapa de [AmbitoTrabajo]: el rectángulo del paquete que
/// dibuja el mapa. Descargado, el de su encabezado (lo que el archivo tiene de verdad); en línea, el
/// `bbox` del catálogo. Se lee en tiempo de ejecución: los paquetes se regeneran y cambian.
///
/// `null` (sin límites, el mapa no se bloquea) mientras no se sabe, si no hay paquete o si no se
/// pudo leer su rectángulo. Nunca lanza.
final limitesMapaProvider = FutureProvider.autoDispose.family<LimitesCamara?, AmbitoTrabajo>((
  ref,
  ambito,
) async {
  if (!ambito.conocido) return null;
  try {
    final descargado = ref.watch(paqueteOfflineDelAmbitoProvider(ambito)).value;
    if (descargado != null) {
      final bbox =
          await ref.read(lectorBboxPmtilesProvider)(descargado.rutas) ?? descargado.paquete.bbox;
      return _limitesDe(bbox, descargado.paquete);
    }
    final consulta = ref.watch(paqueteDelAmbitoProvider(ambito)).value;
    if (consulta is PaqueteHallado) return _limitesDe(consulta.paquete.bbox, consulta.paquete);
    return null;
  } on Object {
    return null;
  }
});

LimitesCamara? _limitesDe(BboxPaquete? bbox, PaqueteTiles paquete) =>
    bbox == null ? null : LimitesCamara.desdeBbox(bbox, nombre: paquete.nombre);

/// La vista nativa de `MapaBase`: MapLibre. Los tests de widgets la reemplazan por una falsa (la
/// vista nativa no se dibuja en `flutter test`).
final constructorVistaMapaProvider = Provider<ConstructorVistaMapa>(
  (ref) => construirVistaMapLibre,
);
