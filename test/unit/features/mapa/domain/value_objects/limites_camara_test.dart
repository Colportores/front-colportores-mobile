// Quick fix «el mapa se corta al alejar»: hasta dónde llega la cámara del mapa principal. Los
// límites salen del rectángulo (bbox) del paquete de mapa que se lee en tiempo de ejecución: ningún
// número es de una ciudad.
import 'package:colportores_mobile/features/mapa/domain/value_objects/camara_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/limites_camara.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:test/test.dart';

// Libertador San Martín: ~7 km de lado.
const _lsm = BboxPaquete(oeste: -60.495, sur: -32.095, este: -60.43, norte: -32.04);
// Montevideo: ~45 km de ancho.
const _montevideo = BboxPaquete(oeste: -56.433, sur: -34.945, este: -55.948, norte: -34.701);
// Achar: 1,2 x 1,3 km.
const _achar = BboxPaquete(oeste: -56.1887, sur: -32.4128, este: -56.1757, norte: -32.4010);

void main() {
  group('el zoom más lejano', () {
    test('una ciudad chica o mediana no se aleja de zoom 11', () {
      expect(LimitesCamara.desdeBbox(_lsm).zoomMinimo, 11);
      expect(LimitesCamara.desdeBbox(_achar).zoomMinimo, 11);
    });

    test(
      'una ciudad grande se deja alejar hasta que entre en el teléfono, sin pasar de zoom 10',
      () {
        expect(LimitesCamara.desdeBbox(_montevideo).zoomMinimo, 10);
      },
    );

    test('un rectángulo enorme (un departamento) nunca baja de 10: el mínimo no depende de la '
        'ciudad', () {
      const departamento = BboxPaquete(oeste: -57.5, sur: -35.0, este: -55.0, norte: -33.5);
      expect(LimitesCamara.desdeBbox(departamento).zoomMinimo, 10);
    });
  });

  group('el rectángulo con margen', () {
    test('agranda cada lado un 10 % del lado', () {
      final limites = LimitesCamara.desdeBbox(_montevideo);

      expect(limites.area.oeste, closeTo(-56.433 - 0.0485, 1e-9));
      expect(limites.area.este, closeTo(-55.948 + 0.0485, 1e-9));
      expect(limites.area.sur, closeTo(-34.945 - 0.0244, 1e-9));
      expect(limites.area.norte, closeTo(-34.701 + 0.0244, 1e-9));
    });

    test(
      'un paquete muy chico lleva al menos el margen mínimo, para no quedar pegado al borde',
      () {
        final limites = LimitesCamara.desdeBbox(_achar);

        expect(limites.area.oeste, closeTo(-56.1887 - LimitesCamara.margenMinimoGrados, 1e-9));
        expect(limites.area.norte, closeTo(-32.4010 + LimitesCamara.margenMinimoGrados, 1e-9));
      },
    );

    test('el margen no se sale del mundo', () {
      const raro = BboxPaquete(oeste: -179.99, sur: -89.99, este: 179.99, norte: 89.99);
      final area = LimitesCamara.desdeBbox(raro).area;

      expect(area.esValida, isTrue);
      expect(area.oeste, -180);
      expect(area.norte, 90);
    });

    test('trae el nombre de la ciudad para los avisos', () {
      expect(LimitesCamara.desdeBbox(_lsm, nombre: 'San Martín').nombre, 'San Martín');
      expect(LimitesCamara.desdeBbox(_lsm).nombre, isNull);
    });
  });

  group('ajustar la cámara', () {
    final limites = LimitesCamara.desdeBbox(_lsm);
    const adentro = Coordenadas(lat: -32.07, lon: -60.46);

    test('una cámara que ya los respeta vuelve igual', () {
      const camara = CamaraMapa(centro: adentro, zoom: 14, rumbo: 30);
      expect(identical(limites.ajustar(camara), camara), isTrue);
    });

    test('no deja alejar más del zoom mínimo y conserva el centro y el rumbo', () {
      final ajustada = limites.ajustar(const CamaraMapa(centro: adentro, zoom: 5.5, rumbo: 30));

      expect(ajustada.zoom, limites.zoomMinimo);
      expect(ajustada.centro, adentro);
      expect(ajustada.rumbo, 30);
    });

    test('lleva un centro de afuera al punto más cercano del borde', () {
      const alEste = Coordenadas(lat: -32.07, lon: -50);
      final ajustada = limites.ajustar(const CamaraMapa(centro: alEste, zoom: 14));

      expect(ajustada.centro.lat, -32.07);
      expect(ajustada.centro.lon, limites.area.este);
      expect(limites.contiene(ajustada.centro), isTrue);
    });

    test('con alCentro, un centro de afuera pasa al centro del paquete', () {
      const uruguay = Coordenadas(lat: -32.5228, lon: -55.7658);
      final ajustada = limites.ajustar(
        const CamaraMapa(centro: uruguay, zoom: 5.5),
        alCentro: true,
      );

      expect(ajustada.centro, limites.centro);
      expect(ajustada.zoom, limites.zoomMinimo);
    });

    test('con alCentro, un centro de adentro no se toca', () {
      final ajustada = limites.ajustar(const CamaraMapa(centro: adentro, zoom: 14), alCentro: true);
      expect(ajustada.centro, adentro);
    });

    test('un centro o un zoom que no son números no rompen: caen al centro y al mínimo', () {
      final ajustada = limites.ajustar(
        const CamaraMapa(
          centro: Coordenadas(lat: double.nan, lon: double.infinity),
          zoom: double.nan,
        ),
      );

      expect(ajustada.centro, limites.centro);
      expect(ajustada.zoom, limites.zoomMinimo);
    });
  });

  group('contiene', () {
    final limites = LimitesCamara.desdeBbox(_lsm);

    test('un punto del paquete o del margen está adentro', () {
      expect(limites.contiene(const Coordenadas(lat: -32.07, lon: -60.46)), isTrue);
      expect(limites.contiene(const Coordenadas(lat: -32.04 + 0.001, lon: -60.43)), isTrue);
    });

    test('un punto lejos, como un GPS en otra ciudad, está afuera', () {
      expect(limites.contiene(const Coordenadas(lat: -34.88, lon: -56.13)), isFalse);
    });
  });

  test('la cámara inicial es el centro del paquete al zoom más lejano', () {
    final limites = LimitesCamara.desdeBbox(_montevideo);

    expect(limites.camaraInicial.centro.lat, closeTo(-34.823, 1e-3));
    expect(limites.camaraInicial.zoom, 10);
  });
  group('solo el zoom (los mapas con el pin fijo en el centro)', () {
    final limites = LimitesCamara.desdeBbox(_lsm, nombre: 'San Martín').conSoloElZoom();
    const adentro = Coordenadas(lat: -32.07, lon: -60.46);
    const lejos = Coordenadas(lat: -34.88, lon: -56.13);

    test('conserva el rectángulo, el nombre y el zoom mínimo, y se marca como solo zoom', () {
      final completos = LimitesCamara.desdeBbox(_lsm, nombre: 'San Martín');

      expect(limites.soloZoom, isTrue);
      expect(completos.soloZoom, isFalse);
      expect(limites.area, completos.area);
      expect(limites.zoomMinimo, completos.zoomMinimo);
      expect(limites.nombre, 'San Martín');
    });

    test('una cámara al zoom mínimo o más cerca vuelve igual, esté donde esté: el centro nunca '
        'se toca', () {
      const camara = CamaraMapa(centro: lejos, zoom: 16, rumbo: 20);
      expect(identical(limites.ajustar(camara), camara), isTrue);
      expect(identical(limites.ajustar(camara, alCentro: true), camara), isTrue);
    });

    test('una cámara más lejos sube al zoom mínimo y conserva el centro si está en el paquete', () {
      final ajustada = limites.ajustar(const CamaraMapa(centro: adentro, zoom: 5));

      expect(ajustada.zoom, limites.zoomMinimo);
      expect(ajustada.centro, adentro);
    });

    test(
      'una cámara más lejos y con el centro afuera (el país entero) va al centro del paquete',
      () {
        final ajustada = limites.ajustar(const CamaraMapa(centro: lejos, zoom: 5.5));

        expect(ajustada.centro, limites.centro);
        expect(ajustada.zoom, limites.zoomMinimo);
      },
    );

    test('un zoom que no es número cuenta como lejos', () {
      final ajustada = limites.ajustar(const CamaraMapa(centro: adentro, zoom: double.nan));
      expect(ajustada.zoom, limites.zoomMinimo);
    });
  });
}
