// #801 (P3 del QA de #800): en un iPhone con la Localización del sistema apagada no se ofrece «Activar
// GPS» (la app no puede abrir esa pantalla de Ajustes): el aviso dice dónde está el ajuste. Con el
// permiso de la app denegado el botón sigue (iOS sí abre los ajustes propios de la app) y en Android no
// cambia nada.
import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/services/geocodificador_inverso.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/alta_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_alta.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_mapa_ubicaciones.dart';
import 'package:dartz/dartz.dart' show Left;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alta_ubicacion_falsos.dart';
import '../../helpers/alta_ubicacion_qa_arnes.dart' show asentar;
import '../../helpers/lista_ubicaciones_falsos.dart';
import '../../helpers/zonas_falsas.dart';
import 'mapa_ubicaciones_arnes.dart';
import 'mapa_ubicaciones_page_test.dart' show canvas;

const _rutaLocalizacion =
    'Abrí Ajustes › Privacidad y seguridad › Localización y activá Localización.';

GpsFalso _gpsSin(MotivoSinGps motivo) => GpsFalso(Left(FailureGpsNoDisponible(motivo: motivo)));

Finder get _activar => find.text('Activar GPS');

// ------------------------------------------------------------------------------------------------
// Vista 06: la hoja del mapa
// ------------------------------------------------------------------------------------------------
Future<void> _montar06(
  WidgetTester tester, {
  required MotivoSinGps motivo,
  required bool ios,
  double escala = 1,
}) async {
  await montarMapaUbicaciones(
    tester,
    repo: RepoListaFalso(canvas()),
    gps: _gpsSin(motivo),
    escala: escala,
    otrosOverrides: [puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios)],
  );
  // La hoja arranca minimizada: se abre para ver el aviso de «sin GPS».
  await tocarAsa(tester);
}

// ------------------------------------------------------------------------------------------------
// Vista 41A·02: el alta sobre el mapa, sin GPS y sin punto
// ------------------------------------------------------------------------------------------------
Future<void> _montar41SinGps(
  WidgetTester tester, {
  required MotivoSinGps motivo,
  required bool ios,
}) async {
  await montarMapaUbicaciones(
    tester,
    repo: RepoListaFalso(canvas())..alta = RepoAltaFalso(),
    gps: _gpsSin(motivo),
    altaReal: true,
    otrosOverrides: [
      puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios),
      geocodificadorInversoProvider.overrideWithValue(
        GeocodificadorFalso((_) => const DireccionDelPunto(calle: 'Grecia', numero: '3307')),
      ),
      ubicadorZonaProvider.overrideWithValue(ubicadorSinZonas()),
    ],
  );
  await tester.tap(botonNueva);
  await asentarLista(tester, 12);
}

// ------------------------------------------------------------------------------------------------
// Vista 03: el alta en pantalla propia
// ------------------------------------------------------------------------------------------------
class _Anfitrion03 extends StatelessWidget {
  const _Anfitrion03();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () => AltaUbicacionPage.abrir(context, colportorId: 'col-1'),
        child: const Text('abrir'),
      ),
    ),
  );
}

Future<void> _montar03(
  WidgetTester tester, {
  required MotivoSinGps motivo,
  required bool ios,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overridesAlta(
          gps: _gpsSin(motivo),
          geocodificador: GeocodificadorFalso((_) => null),
          repo: RepoAltaFalso(),
          ahora: DateTime.utc(2026, 12, 1, 12),
          mapa: FabricaMapaFalsa(),
        ),
        puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios),
      ],
      child: MaterialApp(theme: temaClaro(), home: const _Anfitrion03()),
    ),
  );
  await tester.tap(find.text('abrir'));
  await asentar(tester);
}

void main() {
  test('«Activar GPS» se ofrece salvo en iOS con la Localización del sistema apagada', () {
    expect(seOfreceActivarElGps(MotivoSinGps.servicioApagado, puedeAbrirAjustes: true), isTrue);
    expect(seOfreceActivarElGps(MotivoSinGps.servicioApagado, puedeAbrirAjustes: false), isFalse);
    expect(seOfreceActivarElGps(MotivoSinGps.permisoDenegado, puedeAbrirAjustes: false), isTrue);
    expect(seOfreceActivarElGps(MotivoSinGps.sinSenal, puedeAbrirAjustes: false), isTrue);
    expect(seOfreceActivarElGps(null, puedeAbrirAjustes: false), isTrue);
    expect(RutasDeAjustesEnIos.localizacion, _rutaLocalizacion);
  });

  group('#801 · vista 06 (hoja del mapa)', () {
    testWidgets('iPhone con la Localización apagada: sin botón y con la ruta de Ajustes', (
      tester,
    ) async {
      await _montar06(tester, motivo: MotivoSinGps.servicioApagado, ios: true);

      expect(find.byKey(ClavesMapaUbicaciones.activarGps), findsNothing);
      expect(find.byKey(ClavesMapaUbicaciones.sinGpsEnIos), findsOneWidget);
      expect(find.textContaining(_rutaLocalizacion), findsOneWidget);
    });

    testWidgets('iPhone con el permiso de la app denegado: el botón sigue', (tester) async {
      await _montar06(tester, motivo: MotivoSinGps.permisoDenegado, ios: true);

      expect(find.byKey(ClavesMapaUbicaciones.activarGps), findsOneWidget);
      expect(find.byKey(ClavesMapaUbicaciones.sinGpsEnIos), findsNothing);
    });

    testWidgets('Android con la ubicación apagada: el botón sigue y no hay ruta de iOS', (
      tester,
    ) async {
      await _montar06(tester, motivo: MotivoSinGps.servicioApagado, ios: false);

      expect(find.byKey(ClavesMapaUbicaciones.activarGps), findsOneWidget);
      expect(find.textContaining('Privacidad y seguridad'), findsNothing);
    });

    testWidgets('iPhone con la Localización apagada y el texto al 200 %: se lee sin desbordar', (
      tester,
    ) async {
      await _montar06(tester, motivo: MotivoSinGps.servicioApagado, ios: true, escala: 2);

      expect(find.byKey(ClavesMapaUbicaciones.sinGpsEnIos), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('#801 · vista 41A·02 (alta sobre el mapa, sin GPS)', () {
    testWidgets('iPhone con la Localización apagada: sin «Activar GPS» y con la ruta', (
      tester,
    ) async {
      await _montar41SinGps(tester, motivo: MotivoSinGps.servicioApagado, ios: true);

      expect(_activar, findsNothing);
      expect(find.textContaining(_rutaLocalizacion), findsOneWidget);
      expect(find.textContaining(TextosAlta.sinGpsAviso), findsOneWidget);
    });

    testWidgets('iPhone con el permiso denegado: «Activar GPS» sigue', (tester) async {
      await _montar41SinGps(tester, motivo: MotivoSinGps.permisoDenegado, ios: true);

      expect(_activar, findsOneWidget);
      expect(find.textContaining('Privacidad y seguridad'), findsNothing);
    });

    testWidgets('Android con la ubicación apagada: «Activar GPS» sigue', (tester) async {
      await _montar41SinGps(tester, motivo: MotivoSinGps.servicioApagado, ios: false);

      expect(_activar, findsOneWidget);
    });
  });

  group('#801 · vista 03 (alta en pantalla propia, sin GPS)', () {
    testWidgets('iPhone con la Localización apagada: sin «Activar GPS» y con la ruta', (
      tester,
    ) async {
      await _montar03(tester, motivo: MotivoSinGps.servicioApagado, ios: true);

      expect(_activar, findsNothing);
      expect(find.textContaining(_rutaLocalizacion), findsOneWidget);
    });

    testWidgets('iPhone con el permiso denegado: «Activar GPS» sigue', (tester) async {
      await _montar03(tester, motivo: MotivoSinGps.permisoDenegado, ios: true);

      expect(_activar, findsOneWidget);
    });

    testWidgets('Android con la ubicación apagada: «Activar GPS» sigue', (tester) async {
      await _montar03(tester, motivo: MotivoSinGps.servicioApagado, ios: false);

      expect(_activar, findsOneWidget);
    });
  });
}
