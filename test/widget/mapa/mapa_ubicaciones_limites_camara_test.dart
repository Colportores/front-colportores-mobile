// Vista 06 «Mapa de ubicaciones», quick fix «el mapa se corta al alejar» (pedido de Cristian,
// 30/11, «aplicá también zoom mínimo»): el paquete de mapa de la ciudad solo trae teselas de su
// rectángulo, y fuera de él el mapa queda liso, como roto. La cámara no puede alejarse de un zoom
// mínimo ni arrastrarse afuera del rectángulo del paquete; «Mi ubicación» con la colportora afuera no
// deja un mapa vacío: se queda donde estaba y le dice qué pasa y qué hacer. Los límites salen del
// paquete (su encabezado o el catálogo) en tiempo de ejecución; sin ellos el mapa no se bloquea.
//
// Estados de la vista que se prueban acá (no hay artboard nuevo: es el mapa de siempre):
//   - con límites: zoom mínimo y rectángulo en la vista nativa, cámara inicial dentro;
//   - sin paquete o sin rectángulo: el mapa de siempre;
//   - los límites llegan tarde (se leen del archivo): la cámara vuelve adentro;
//   - GPS adentro: «Mi ubicación» centra como siempre; GPS afuera: aviso que guía, cámara quieta,
//     sin spinner trabado ni botón apagado; vuelve adentro: el seguimiento sigue.
import 'dart:async';

import 'package:colportores_mobile/features/mapa/domain/value_objects/camara_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/limites_camara.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/modo_seguimiento.dart';
import 'package:colportores_mobile/features/mapa/presentation/formato_mapa_ubicaciones.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_base_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/ubicacion_colportor_provider.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/mapa_alta.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alta_ubicacion_falsos.dart';
import '../../helpers/lista_ubicaciones_falsos.dart';
import 'mapa_ubicaciones_arnes.dart';
import 'mapa_ubicaciones_page_test.dart' show canvas;

// El paquete de Montevideo (catálogo de la demo): el GPS de los tests (Av. Italia) cae adentro.
const _bboxMontevideo = BboxPaquete(oeste: -56.433, sur: -34.945, este: -55.948, norte: -34.701);
const _salto = Coordenadas(lat: -31.38, lon: -57.96);
const _alOeste = Coordenadas(lat: -34.90, lon: -56.19);

LimitesCamara _montevideo() => LimitesCamara.desdeBbox(_bboxMontevideo, nombre: 'Montevideo');

Override _limites(LimitesCamara? limites) => limitesMapaProvider.overrideWith((ref, _) => limites);

GpsFalso _gpsEn(Coordenadas punto) => GpsFalso(Right(lecturaGps(6, punto: punto)));

ModoSeguimiento _modo(WidgetTester tester) =>
    contenedorDeLaPestana(tester).read(ubicacionColportorProvider).modo;

Future<void> _tocarBoton(WidgetTester tester) async {
  await tester.tap(botonMiUbicacion);
  await asentarLista(tester);
}

Finder _aviso(String? ciudad) => find.text(TextosMapaUbicaciones.fueraDelMapaDescargado(ciudad));

void main() {
  group('con los límites del paquete', () {
    testWidgets('la vista nativa recibe el rectángulo y el zoom mínimo del paquete', (
      tester,
    ) async {
      final limites = _montevideo();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [_limites(limites)],
      );

      expect(m.mapa.config!.limites, limites);
      expect(m.mapa.config!.zoomMinimo, limites.zoomMinimo);
      expect(m.mapa.config!.zoomMinimo, greaterThan(MapaAlta.zoomMinimo));
    });

    testWidgets('la cámara abre adentro del rectángulo y nunca más lejos del zoom mínimo', (
      tester,
    ) async {
      final limites = _montevideo();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(limites)],
      );

      final camara = m.mapa.camara!;
      expect(limites.contiene(camara.centro), isTrue, reason: 'no queda mirando el área vacía');
      expect(camara.zoom, greaterThanOrEqualTo(limites.zoomMinimo));
      for (final movida in m.mapa.movimientos) {
        expect(limites.contiene(movida.centro), isTrue);
        expect(movida.zoom, greaterThanOrEqualTo(limites.zoomMinimo));
      }
    });

    testWidgets('lo que pide el código afuera del rectángulo (por ejemplo, ir a una casa lejana) '
        'se lleva al borde: no hay pantalla vacía', (tester) async {
      final limites = _montevideo();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [_limites(limites)],
      );

      m.mapa.moverPorGesto(const CamaraMapa(centro: _alOeste, zoom: 14));
      await asentarLista(tester);

      expect(limites.contiene(m.mapa.camara!.centro), isTrue);
    });
  });

  group('sin límites (sin paquete, sin rectángulo o sin saber todavía)', () {
    testWidgets('el mapa es el de siempre: sin rectángulo y con el zoom mínimo de la app', (
      tester,
    ) async {
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [_limites(null)],
      );

      expect(m.mapa.config!.limites, isNull);
      expect(m.mapa.config!.zoomMinimo, MapaAlta.zoomMinimo);
    });

    testWidgets('con el GPS lejos, «Mi ubicación» lo lleva igual y no avisa nada', (tester) async {
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(null)],
      );

      await _tocarBoton(tester);

      expect(find.byType(SnackBar), findsNothing);
      expect(dpALaDerechaDelPunto(m.mapa, _salto), closeTo(0, 0.01));
    });

    testWidgets('mientras no se sabe (se está leyendo el paquete) el mapa no se bloquea', (
      tester,
    ) async {
      final lectura = Completer<LimitesCamara?>();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [limitesMapaProvider.overrideWith((ref, _) => lectura.future)],
      );

      expect(m.mapa.config!.limites, isNull);
      expect(botonMiUbicacion, findsOneWidget);
      await _tocarBoton(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(m.mapa.camara, isNotNull);
    });
  });

  group('los límites llegan tarde (se leen del archivo después de abrir el mapa)', () {
    testWidgets('con el GPS adentro, el mapa queda sobre la colportora', (tester) async {
      final lectura = Completer<LimitesCamara?>();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [limitesMapaProvider.overrideWith((ref, _) => lectura.future)],
      );
      expect(dpALaDerechaDelPunto(m.mapa, puntoItalia), closeTo(0, 0.01));

      lectura.complete(_montevideo());
      await asentarLista(tester);

      expect(m.mapa.config!.limites, _montevideo());
      expect(dpALaDerechaDelPunto(m.mapa, puntoItalia), closeTo(0, 0.01));
    });

    testWidgets('con el GPS afuera, el mapa deja la colportora y encuadra las ubicaciones, adentro '
        'del paquete', (tester) async {
      final limites = _montevideo();
      final lectura = Completer<LimitesCamara?>();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [limitesMapaProvider.overrideWith((ref, _) => lectura.future)],
      );
      expect(dpALaDerechaDelPunto(m.mapa, _salto), closeTo(0, 0.01), reason: 'aún no se sabía');

      lectura.complete(limites);
      await asentarLista(tester);

      final camara = m.mapa.camara!;
      expect(limites.contiene(camara.centro), isTrue);
      expect(camara.zoom, greaterThanOrEqualTo(limites.zoomMinimo));
      // Encuadra las ubicaciones (Av. Italia), no el borde del paquete.
      expect(dpALaDerechaDelPunto(m.mapa, puntoItalia).abs(), lessThan(400));
      expect(dpBajoElPunto(m.mapa, puntoItalia).abs(), lessThan(800));
    });
  });

  group('«Mi ubicación»', () {
    testWidgets('con la colportora adentro del paquete centra como siempre, sin aviso', (
      tester,
    ) async {
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [_limites(_montevideo())],
      );

      await _tocarBoton(tester);

      expect(find.byType(SnackBar), findsNothing);
      expect(dpALaDerechaDelPunto(m.mapa, puntoItalia), closeTo(0, 0.01));
      expect(dpBajoElPunto(m.mapa, puntoItalia), closeTo(altoHoja(tester) / 2, 0.01));
      expect(m.mapa.camara!.zoom, MapaAlta.zoomCalle);
    });

    testWidgets('con la colportora afuera avisa qué pasa y qué hacer, y el mapa se queda donde '
        'estaba', (tester) async {
      final semantica = tester.ensureSemantics();
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(_montevideo())],
      );
      final antes = m.mapa.camara!;
      final movimientosAntes = m.mapa.movimientos.length;

      await _tocarBoton(tester);

      expect(_aviso('Montevideo'), findsOneWidget);
      expect(m.mapa.camara, antes, reason: 'no se manda el mapa a un lugar sin teselas');
      expect(m.mapa.movimientos, hasLength(movimientosAntes));
      // El aviso dice dónde está el problema y cómo seguir; no es un error en seco.
      final texto = TextosMapaUbicaciones.fueraDelMapaDescargado('Montevideo');
      expect(texto, contains('fuera del mapa descargado de Montevideo'));
      expect(texto, contains('tocá «Mi ubicación»'));
      // El botón no queda trabado ni apagado: se puede volver a tocar.
      expect(_modo(tester), ModoSeguimiento.seguir);
      await _tocarBoton(tester);
      expect(_modo(tester), ModoSeguimiento.seguirYGirar);
      semantica.dispose();
    });

    testWidgets('varios toques seguidos no apilan avisos: queda uno solo', (tester) async {
      await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(_montevideo())],
      );

      // libre → seguir (avisa) → seguir y girar → libre → seguir (avisa otra vez, en lugar del anterior)
      for (var i = 0; i < 4; i++) {
        await _tocarBoton(tester);
      }

      expect(_aviso('Montevideo'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('sin el nombre de la ciudad el aviso igual guía', (tester) async {
      final sinNombre = LimitesCamara.desdeBbox(_bboxMontevideo);
      await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(sinNombre)],
      );

      await _tocarBoton(tester);

      expect(_aviso(null), findsOneWidget);
      expect(
        TextosMapaUbicaciones.fueraDelMapaDescargado(null),
        startsWith('Estás fuera del mapa'),
      );
      expect(TextosMapaUbicaciones.fueraDelMapaDescargado('  '), isNot(contains(' de  ')));
    });

    testWidgets('si la colportora vuelve al paquete mientras se la sigue, el mapa la sigue otra '
        'vez', (tester) async {
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(_montevideo())],
      );
      await _tocarBoton(tester);
      final afuera = m.mapa.camara!;

      m.gps.moverse(lecturaGps(5, punto: puntoItalia));
      await asentarLista(tester);

      expect(m.mapa.camara, isNot(afuera));
      expect(dpALaDerechaDelPunto(m.mapa, puntoItalia), closeTo(0, 0.01));
    });

    testWidgets('mientras se la sigue y sale del paquete, el mapa se queda quieto y no repite el '
        'aviso', (tester) async {
      final m = await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        otrosOverrides: [_limites(_montevideo())],
      );
      await _tocarBoton(tester);
      final adentro = m.mapa.camara!;

      m.gps.moverse(lecturaGps(5, punto: _salto));
      await asentarLista(tester);

      expect(m.mapa.camara, adentro);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets(
    'el mapa abierto con el texto al 200 % y en un teléfono chico no desborda con el aviso',
    (tester) async {
      await montarMapaUbicaciones(
        tester,
        repo: RepoListaFalso(canvas()),
        gps: _gpsEn(_salto),
        otrosOverrides: [_limites(_montevideo())],
        tamano: const Size(320, 568),
        escala: 2,
      );

      await _tocarBoton(tester);

      expect(_aviso('Montevideo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
