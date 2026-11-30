// `MapaBase` con `limites` (quick fix «el mapa se corta al alejar»): el zoom mínimo y el rectángulo
// del paquete llegan a la vista nativa, y la cámara inicial y toda cámara que pide el código se
// ajustan a ellos. Sin límites, el mapa es el de siempre. La vista nativa es la falsa de
// `mapa_base_falso.dart`.
import 'package:colportores_mobile/features/mapa/domain/services/fuente_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/camara_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/limites_camara.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/mapa_base.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mapa_base_falso.dart';

const _uruguay = Coordenadas(lat: -32.5228, lon: -55.7658);
final _limites = LimitesCamara.desdeBbox(
  const BboxPaquete(oeste: -60.495, sur: -32.095, este: -60.43, norte: -32.04),
  nombre: 'San Martín',
);
const _adentro = Coordenadas(lat: -32.07, lon: -60.46);

Widget _app(
  FabricaMapaFalsa fabrica, {
  LimitesCamara? limites,
  CamaraMapa camara = const CamaraMapa(centro: _uruguay, zoom: 5.5),
  double zoomMinimo = 3,
  ValueChanged<ControladorMapaBase>? alCrearse,
  ValueChanged<CamaraMapa>? alMoverCamara,
}) {
  return ProviderScope(
    overrides: [fabrica.override],
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 300,
          height: 400,
          child: MapaBase(
            fuente: const FuenteMapa.sinTiles(),
            camaraInicial: camara,
            zoomMinimo: zoomMinimo,
            limites: limites,
            alCrearse: alCrearse,
            alMoverCamara: alMoverCamara,
          ),
        ),
      ),
    ),
  );
}

Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  testWidgets('sin límites el mapa es el de siempre: el zoom mínimo del que lo usa y la cámara '
      'inicial tal cual', (tester) async {
    final fabrica = FabricaMapaFalsa();
    await tester.pumpWidget(_app(fabrica));
    await _asentar(tester);

    expect(fabrica.config!.limites, isNull);
    expect(fabrica.config!.zoomMinimo, 3);
    expect(fabrica.config!.camaraInicial, const CamaraMapa(centro: _uruguay, zoom: 5.5));
  });

  testWidgets('con límites la vista nativa recibe el rectángulo y el zoom mínimo del paquete (si '
      'es más cercano que el del que usa el mapa)', (tester) async {
    final fabrica = FabricaMapaFalsa();
    await tester.pumpWidget(_app(fabrica, limites: _limites));
    await _asentar(tester);

    expect(fabrica.config!.limites, _limites);
    expect(fabrica.config!.zoomMinimo, _limites.zoomMinimo);
  });

  testWidgets('si el que usa el mapa pide un zoom mínimo todavía más cercano, gana ese', (
    tester,
  ) async {
    final fabrica = FabricaMapaFalsa();
    await tester.pumpWidget(_app(fabrica, limites: _limites, zoomMinimo: 13));
    await _asentar(tester);

    expect(fabrica.config!.zoomMinimo, 13);
  });

  testWidgets('la cámara inicial de afuera del paquete abre en el centro del paquete, al zoom '
      'más lejano (no en el borde ni en un recuadro vacío)', (tester) async {
    final fabrica = FabricaMapaFalsa();
    await tester.pumpWidget(_app(fabrica, limites: _limites));
    await _asentar(tester);

    expect(fabrica.config!.camaraInicial.centro, _limites.centro);
    expect(fabrica.config!.camaraInicial.zoom, _limites.zoomMinimo);
    expect(fabrica.camara!.zoom, _limites.zoomMinimo);
  });

  testWidgets('una cámara inicial que ya está adentro no se toca', (tester) async {
    final fabrica = FabricaMapaFalsa();
    const adentro = CamaraMapa(centro: _adentro, zoom: 15);
    await tester.pumpWidget(_app(fabrica, limites: _limites, camara: adentro));
    await _asentar(tester);

    expect(fabrica.config!.camaraInicial, adentro);
  });

  group('lo que pide el código por el controlador', () {
    late ControladorMapaBase controlador;
    late FabricaMapaFalsa fabrica;

    setUp(() => fabrica = FabricaMapaFalsa());

    Future<void> montar(WidgetTester tester, {LimitesCamara? limites}) async {
      await tester.pumpWidget(
        _app(
          fabrica,
          limites: limites,
          camara: const CamaraMapa(centro: _adentro, zoom: 15),
          alCrearse: (c) => controlador = c,
        ),
      );
      await _asentar(tester);
    }

    testWidgets('afuera del rectángulo, la cámara va al punto más cercano del borde', (
      tester,
    ) async {
      await montar(tester, limites: _limites);

      await controlador.moverCamara(
        const CamaraMapa(centro: Coordenadas(lat: -32.07, lon: -50), zoom: 15),
      );
      await _asentar(tester);

      expect(fabrica.movimientos.last.centro.lat, -32.07);
      expect(fabrica.movimientos.last.centro.lon, _limites.area.este);
      expect(controlador.camara.centro.lon, _limites.area.este, reason: 'el mapa sabe dónde quedó');
    });

    testWidgets('más lejos del zoom mínimo, se queda en el zoom mínimo', (tester) async {
      await montar(tester, limites: _limites);

      await controlador.moverCamara(const CamaraMapa(centro: _adentro, zoom: 4));
      await _asentar(tester);

      expect(fabrica.movimientos.last.zoom, _limites.zoomMinimo);
      expect(controlador.camara.zoom, _limites.zoomMinimo);
    });

    testWidgets('una cámara de adentro llega como se pidió', (tester) async {
      await montar(tester, limites: _limites);
      const pedida = CamaraMapa(centro: _adentro, zoom: 17, rumbo: 40);

      await controlador.moverCamara(pedida);
      await _asentar(tester);

      expect(fabrica.movimientos.last, pedida);
    });

    testWidgets('sin límites, nada se ajusta', (tester) async {
      await montar(tester);
      const lejos = CamaraMapa(centro: _uruguay, zoom: 4);

      await controlador.moverCamara(lejos);
      await _asentar(tester);

      expect(fabrica.movimientos.last, lejos);
    });

    testWidgets('lo que ajusta el mapa no se toma por un gesto del colportor', (tester) async {
      final movidas = <CamaraMapa>[];
      await tester.pumpWidget(
        _app(
          fabrica,
          limites: _limites,
          camara: const CamaraMapa(centro: _adentro, zoom: 15),
          alCrearse: (c) => controlador = c,
          alMoverCamara: movidas.add,
        ),
      );
      await _asentar(tester);

      await controlador.moverCamara(const CamaraMapa(centro: _uruguay, zoom: 4));
      await _asentar(tester);

      expect(movidas, isEmpty);
    });
  });

  group('los límites llegan después de abrir el mapa (se leen del archivo)', () {
    testWidgets('la cámara que quedó afuera vuelve al paquete', (tester) async {
      final fabrica = FabricaMapaFalsa();
      await tester.pumpWidget(_app(fabrica));
      await _asentar(tester);
      expect(fabrica.camara!.centro, _uruguay);

      await tester.pumpWidget(_app(fabrica, limites: _limites));
      await _asentar(tester);

      expect(_limites.contiene(fabrica.camara!.centro), isTrue);
      expect(fabrica.camara!.zoom, greaterThanOrEqualTo(_limites.zoomMinimo));
      expect(fabrica.config!.limites, _limites);
    });

    testWidgets('la cámara que ya estaba adentro no se mueve', (tester) async {
      final fabrica = FabricaMapaFalsa();
      const adentro = CamaraMapa(centro: _adentro, zoom: 15);
      await tester.pumpWidget(_app(fabrica, camara: adentro));
      await _asentar(tester);

      await tester.pumpWidget(_app(fabrica, camara: adentro, limites: _limites));
      await _asentar(tester);

      expect(fabrica.movimientos, isEmpty);
    });

    testWidgets('si después no hay límites (se descargó otro mapa, o dejó de saberse) el mapa se '
        'libera y no se mueve', (tester) async {
      final fabrica = FabricaMapaFalsa();
      const adentro = CamaraMapa(centro: _adentro, zoom: 15);
      await tester.pumpWidget(_app(fabrica, camara: adentro, limites: _limites));
      await _asentar(tester);

      await tester.pumpWidget(_app(fabrica, camara: adentro));
      await _asentar(tester);

      expect(fabrica.config!.limites, isNull);
      expect(fabrica.config!.zoomMinimo, 3);
      expect(fabrica.movimientos, isEmpty);
    });
  });

  testWidgets('el pellizco para alejar no pasa del zoom mínimo del paquete', (tester) async {
    final fabrica = FabricaMapaFalsa();
    await tester.pumpWidget(
      _app(
        fabrica,
        limites: _limites,
        camara: CamaraMapa(centro: _adentro, zoom: _limites.zoomMinimo + 1),
      ),
    );
    await _asentar(tester);

    final centro = tester.getCenter(find.byType(MapaBase));
    final a = await tester.startGesture(centro - const Offset(100, 0), pointer: 1);
    final b = await tester.startGesture(centro + const Offset(100, 0), pointer: 2);
    for (var i = 0; i < 6; i++) {
      await a.moveBy(const Offset(14, 0));
      await b.moveBy(const Offset(-14, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await _asentar(tester);

    expect(fabrica.camara!.zoom, _limites.zoomMinimo);
  });
  group('con solo el zoom (los mapas con el pin fijo)', () {
    final soloZoom = _limites.conSoloElZoom();

    testWidgets('lo que pide el código afuera del rectángulo llega como se pidió: el centro no se '
        'limita', (tester) async {
      final fabrica = FabricaMapaFalsa();
      late ControladorMapaBase controlador;
      await tester.pumpWidget(
        _app(
          fabrica,
          limites: soloZoom,
          camara: const CamaraMapa(centro: _adentro, zoom: 15),
          alCrearse: (c) => controlador = c,
        ),
      );
      await _asentar(tester);
      const lejos = CamaraMapa(centro: _uruguay, zoom: 16);

      await controlador.moverCamara(lejos);
      await _asentar(tester);

      expect(fabrica.movimientos.last, lejos);
      expect(fabrica.config!.zoomMinimo, soloZoom.zoomMinimo);
    });

    testWidgets('si los límites llegan tarde, una cámara cerca de la calle afuera del paquete no '
        'se mueve (el punto que se guarda es el centro)', (tester) async {
      final fabrica = FabricaMapaFalsa();
      const enLaCalle = CamaraMapa(centro: _uruguay, zoom: 16);
      await tester.pumpWidget(_app(fabrica, camara: enLaCalle));
      await _asentar(tester);

      await tester.pumpWidget(_app(fabrica, camara: enLaCalle, limites: soloZoom));
      await _asentar(tester);

      expect(fabrica.movimientos, isEmpty);
      expect(fabrica.camara, enLaCalle);
    });

    testWidgets('si llegan tarde y la cámara miraba el país entero, pasa al paquete', (
      tester,
    ) async {
      final fabrica = FabricaMapaFalsa();
      await tester.pumpWidget(_app(fabrica));
      await _asentar(tester);

      await tester.pumpWidget(_app(fabrica, limites: soloZoom));
      await _asentar(tester);

      expect(fabrica.camara!.centro, soloZoom.centro);
      expect(fabrica.camara!.zoom, soloZoom.zoomMinimo);
    });
  });
}
