// Quick fix «el mapa se corta al alejar»: `limitesMapaProvider` saca los límites de la cámara del
// paquete que dibuja el mapa, en tiempo de ejecución: el encabezado del archivo si está descargado, el
// `bbox` del catálogo si se ve en línea. Nunca lanza: sin paquete o sin rectángulo no hay límites y el
// mapa no se bloquea. Sin pantalla: la conexión, el catálogo y los archivos entran por los puertos
// falsos (`ArnesMapa`).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart' show FailureSinConexion;
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/limites_camara.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_base_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:colportores_mobile/features/tiles/presentation/providers/tiles_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/mapa_descargas_arnes.dart';

const _bboxCatalogo = BboxPaquete(oeste: -56.433, sur: -34.945, este: -55.948, norte: -34.701);
// El del encabezado del archivo: el paquete regenerado, con margen.
const _bboxArchivo = BboxPaquete(oeste: -56.5, sur: -35.0, este: -55.9, norte: -34.6);

PaqueteTiles _conBbox(PaqueteTiles p, BboxPaquete? bbox, {String? nombre = 'Montevideo'}) =>
    PaqueteTiles(
      id: p.id,
      nivel: p.nivel,
      ambitoId: p.ambitoId,
      nombre: nombre,
      version: p.version,
      partes: p.partes,
      bbox: bbox,
    );

Future<void> _dejarCorrer() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ArnesMapa arnes;

  Future<LimitesCamara?> limites({
    required ArnesMapa arnes,
    AmbitoTrabajo ambito = ambitoMontevideo,
    Future<BboxPaquete?> Function(List<String> rutas)? lector,
    List<PaqueteDescargado> descargados = const [],
  }) async {
    final contenedor = ProviderContainer(
      overrides: <Override>[
        ...arnes.overrides,
        if (lector != null) lectorBboxPmtilesProvider.overrideWithValue(lector),
      ],
    );
    addTearDown(contenedor.dispose);
    addTearDown(() => unawaited(arnes.cerrar()));
    for (final d in descargados) {
      await arnes.repositorio.registrar(d);
    }
    final suscripcion = contenedor.listen(limitesMapaProvider(ambito), (_, _) {});
    addTearDown(suscripcion.close);
    await _dejarCorrer();
    return contenedor.read(limitesMapaProvider(ambito)).value;
  }

  group('el mapa en línea (el paquete del catálogo)', () {
    test('los límites salen del bbox del catálogo, con el nombre de la ciudad', () async {
      arnes = ArnesMapa(catalogo: [_conBbox(paqueteMontevideo, _bboxCatalogo)]);

      final resultado = await limites(arnes: arnes);

      expect(resultado, LimitesCamara.desdeBbox(_bboxCatalogo, nombre: 'Montevideo'));
    });

    test('con otro bbox en el catálogo (se regeneró el paquete) los límites cambian: no hay '
        'ninguna ciudad escrita en la app', () async {
      const regenerado = BboxPaquete(oeste: -56.6, sur: -35.1, este: -55.8, norte: -34.5);
      arnes = ArnesMapa(catalogo: [_conBbox(paqueteMontevideo, regenerado)]);

      final resultado = await limites(arnes: arnes);

      expect(resultado, LimitesCamara.desdeBbox(regenerado, nombre: 'Montevideo'));
    });

    test('un catálogo sin bbox deja el mapa sin límites', () async {
      arnes = ArnesMapa(catalogo: [_conBbox(paqueteMontevideo, null)]);

      expect(await limites(arnes: arnes), isNull);
    });

    test('un catálogo sin el paquete de la ciudad deja el mapa sin límites', () async {
      arnes = ArnesMapa(catalogo: [_conBbox(paqueteCanelones, _bboxCatalogo)]);

      expect(await limites(arnes: arnes), isNull);
    });

    test('con el catálogo caído no hay límites y no se lanza nada', () async {
      arnes = ArnesMapa();
      arnes.repositorio.falloCatalogo = const FailureSinConexion();

      expect(await limites(arnes: arnes), isNull);
    });

    test('sin conexión no se le pregunta al catálogo: sin límites', () async {
      arnes = ArnesMapa(
        conexion: TipoConexion.sinConexion,
        catalogo: [_conBbox(paqueteMontevideo, _bboxCatalogo)],
      );

      expect(await limites(arnes: arnes), isNull);
    });
  });

  group('el mapa descargado', () {
    PaqueteDescargado descargado({BboxPaquete? bbox}) => PaqueteDescargado(
      paquete: _conBbox(paqueteMontevideo, bbox),
      rutas: const ['/datos/tiles/ciudad-montevideo-p1.pmtiles'],
    );

    test('los límites salen del encabezado del archivo, no del catálogo', () async {
      arnes = ArnesMapa(catalogo: [_conBbox(paqueteMontevideo, _bboxCatalogo)]);
      final pedidas = <List<String>>[];

      final resultado = await limites(
        arnes: arnes,
        descargados: [descargado(bbox: _bboxCatalogo)],
        lector: (rutas) async {
          pedidas.add(rutas);
          return _bboxArchivo;
        },
      );

      expect(resultado, LimitesCamara.desdeBbox(_bboxArchivo, nombre: 'Montevideo'));
      expect(pedidas.single, ['/datos/tiles/ciudad-montevideo-p1.pmtiles']);
    });

    test('un paquete bajado antes de que se guardara el bbox igual tiene límites: se lee del '
        'archivo', () async {
      arnes = ArnesMapa();

      final resultado = await limites(
        arnes: arnes,
        descargados: [descargado()],
        lector: (_) async => _bboxArchivo,
      );

      expect(resultado, isNotNull);
      expect(resultado!.contiene(const Coordenadas(lat: -34.9, lon: -56.2)), isTrue);
    });

    test('si el archivo no se puede leer, cae al bbox con el que se descargó', () async {
      arnes = ArnesMapa();

      final resultado = await limites(
        arnes: arnes,
        descargados: [descargado(bbox: _bboxCatalogo)],
        lector: (_) async => null,
      );

      expect(resultado, LimitesCamara.desdeBbox(_bboxCatalogo, nombre: 'Montevideo'));
    });

    test(
      'si no hay ni archivo legible ni bbox guardado, sin límites: el mapa no se bloquea',
      () async {
        arnes = ArnesMapa();

        final resultado = await limites(
          arnes: arnes,
          descargados: [descargado()],
          lector: (_) async => null,
        );

        expect(resultado, isNull);
      },
    );

    test('un lector que lanza no rompe el mapa: sin límites', () async {
      arnes = ArnesMapa();

      final resultado = await limites(
        arnes: arnes,
        descargados: [descargado(bbox: _bboxCatalogo)],
        lector: (_) => Future<BboxPaquete?>.error(StateError('disco roto')),
      );

      expect(resultado, isNull);
    });

    test('mapa descargado y sin conexión: los límites salen igual del archivo', () async {
      arnes = ArnesMapa(conexion: TipoConexion.sinConexion);

      final resultado = await limites(
        arnes: arnes,
        descargados: [descargado()],
        lector: (_) async => _bboxArchivo,
      );

      expect(resultado, isNotNull);
    });
  });

  test('sin ciudad ni zona conocidas no hay a qué paquete limitar', () async {
    arnes = ArnesMapa(catalogo: [_conBbox(paqueteMontevideo, _bboxCatalogo)]);

    expect(await limites(arnes: arnes, ambito: const AmbitoTrabajo()), isNull);
  });
}
