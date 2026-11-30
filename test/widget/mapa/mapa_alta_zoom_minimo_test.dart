// Vista 03 «Nueva ubicación», quick fix «el mapa se corta al alejar» (decisión del 30/11, pendiente
// P1): el mapa con el pin fijo en el centro toma el zoom mínimo del paquete de la ciudad, pero NO su
// rectángulo: el punto que se guarda es el centro del mapa, y limitar el centro lo correría de donde
// está parada la colportora (o impediría registrar una casa fuera del paquete).
import 'package:colportores_mobile/features/mapa/domain/entities/marcador_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/camara_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/limites_camara.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_base_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/mapa_alta.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mapa_base_falso.dart';

final _limites = LimitesCamara.desdeBbox(
  const BboxPaquete(oeste: -56.433, sur: -34.945, este: -55.948, norte: -34.701),
  nombre: 'Montevideo',
);
const _enLaCiudad = Coordenadas(lat: -34.88761, lon: -56.13024);
const _enSalto = Coordenadas(lat: -31.38, lon: -57.96);

Future<FabricaMapaFalsa> _montar(
  WidgetTester tester, {
  LimitesCamara? limites,
  Coordenadas? punto,
}) async {
  final fabrica = FabricaMapaFalsa();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        fabrica.override,
        limitesMapaProvider.overrideWith((ref, _) => limites),
        marcadoresCercanosProvider.overrideWith((ref, _) => Stream.value(const <MarcadorMapa>[])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 500,
            child: MapaAlta(
              parametros: const ParametrosAlta(colportorId: 'col-1'),
              estado: AltaUbicacionState(punto: punto),
              alMoverCentro: (_) {},
              alTocar: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  return fabrica;
}

void main() {
  testWidgets('con el paquete de la ciudad el mapa del alta no se aleja del zoom mínimo, y sin '
      'rectángulo', (tester) async {
    final fabrica = await _montar(tester, limites: _limites, punto: _enLaCiudad);

    expect(fabrica.config!.zoomMinimo, _limites.zoomMinimo);
    expect(fabrica.config!.limites!.soloZoom, isTrue);
  });

  testWidgets('con un punto de adentro, la cámara abre en él, a la calle', (tester) async {
    final fabrica = await _montar(tester, limites: _limites, punto: _enLaCiudad);

    expect(fabrica.config!.camaraInicial, const CamaraMapa(centro: _enLaCiudad, zoom: 16));
  });

  testWidgets('con el punto afuera del paquete (la colportora está lejos de su ciudad) la cámara '
      'abre igual sobre ella: el punto que se guarda no se corre', (tester) async {
    final fabrica = await _montar(tester, limites: _limites, punto: _enSalto);

    expect(fabrica.config!.camaraInicial.centro, _enSalto);
    expect(fabrica.config!.camaraInicial.zoom, 16);
    expect(fabrica.camara!.centro, _enSalto);
  });

  testWidgets('sin punto (el país entero) y con paquete, abre en el centro del paquete al zoom '
      'mínimo: a ese zoom el centro del país es campo sin teselas', (tester) async {
    final fabrica = await _montar(tester, limites: _limites);

    expect(fabrica.config!.camaraInicial.centro, _limites.centro);
    expect(fabrica.config!.camaraInicial.zoom, _limites.zoomMinimo);
  });

  testWidgets('sin paquete el mapa del alta es el de siempre: Uruguay entero y el zoom mínimo de '
      'la app', (tester) async {
    final fabrica = await _montar(tester);

    expect(fabrica.config!.limites, isNull);
    expect(fabrica.config!.zoomMinimo, MapaAlta.zoomMinimo);
    expect(fabrica.config!.camaraInicial.zoom, MapaAlta.zoomPais);
    expect(fabrica.config!.camaraInicial.centro, MapaAlta.centroPorDefecto);
  });
}
