// QA de #801 (PR #814): casos límite de lo que el PR cambia y que sus tests no tocan: el aviso de corte del
// seguimiento en iOS (vista 06), el mapa que se rompe ANTES de abrir el alta (vista 41), el alta cerrada con
// el mapa roto, el teclado abierto, los pasos de la hoja, lo tipeado que no se pierde (vista 03) y la
// accesibilidad de la línea «No vemos el mapa…» (vistas 03 y 07). MapLibre no se dibuja en `flutter test`:
// la vista falsa avisa lo que el test le pide (`FabricaMapaFalsa.avisarCarga`).
import 'dart:async';

import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/services/geocodificador_inverso.dart';
import 'package:colportores_mobile/features/mapa/presentation/formato_mapa_ubicaciones.dart'
    show TextosMapaUbicaciones;
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart'
    show CargaVistaMapa;
import 'package:colportores_mobile/features/mapa/presentation/pages/alta_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/modificar_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_principal_provider.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/alta_sobre_el_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_punto_sin_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_alta.dart';
import 'package:dartz/dartz.dart' show Left;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alta_ubicacion_falsos.dart';
import '../../helpers/alta_ubicacion_qa_arnes.dart' show asentar;
import '../../helpers/lista_ubicaciones_falsos.dart';
import '../../helpers/modificar_ubicacion_falsos.dart';
import '../../helpers/zonas_falsas.dart';
import 'mapa_ubicaciones_arnes.dart';
import 'mapa_ubicaciones_page_test.dart' show canvas;

Finder get _linea => find.byKey(ClavesAvisoPuntoSinMapa.linea);
Finder get _noSeDibuja => find.byKey(ClavesAvisoMapa.noSeDibuja);
Finder get _reintentar => find.widgetWithText(FilledButton, 'Reintentar');
Finder get _activar => find.text('Activar GPS');

Future<void> _pasar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

String _texto(Finder f) => (f.evaluate().single.widget as Text).data!;

GpsFalso _gpsSin(MotivoSinGps motivo) => GpsFalso(Left(FailureGpsNoDisponible(motivo: motivo)));

List<Override> _soloEn({required bool ios}) => [
  puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios),
];

// ------------------------------------------------------------------------------------------------
// Vista 03 / 07
// ------------------------------------------------------------------------------------------------
class _Anfitrion03 extends StatelessWidget {
  const _Anfitrion03();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () => unawaited(AltaUbicacionPage.abrir(context, colportorId: 'col-1')),
        child: const Text('abrir'),
      ),
    ),
  );
}

class _Anfitrion07 extends StatelessWidget {
  const _Anfitrion07();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () => unawaited(
          ModificarUbicacionPage.abrir(context, colportorId: 'col-1', ubicacionId: 'ubi-1'),
        ),
        child: const Text('abrir'),
      ),
    ),
  );
}

Future<FabricaMapaFalsa> _montar03(
  WidgetTester tester, {
  double escala = 1,
  GpsFalso? gps,
  bool ios = false,
  Size tamano = const Size(360, 640),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final mapa = FabricaMapaFalsa();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overridesAlta(
          gps: gps ?? GpsFalso(),
          geocodificador: GeocodificadorFalso(
            (_) => const DireccionDelPunto(calle: 'Av. Italia', numero: '1234'),
          ),
          repo: RepoAltaFalso(),
          ahora: DateTime.utc(2026, 12, 1, 12),
          mapa: mapa,
        ),
        ..._soloEn(ios: ios),
      ],
      child: MaterialApp(
        theme: temaClaro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: const _Anfitrion03(),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await asentar(tester);
  return mapa;
}

Future<FabricaMapaFalsa> _montar07(
  WidgetTester tester, {
  double escala = 1,
  Size tamano = const Size(360, 640),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final mapa = FabricaMapaFalsa();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overridesAlta(
          gps: GpsFalso(),
          geocodificador: GeocodificadorFalso(
            (_) => const DireccionDelPunto(calle: 'Av. Italia', numero: '1250'),
          ),
          repo: RepoEdicionFalso(ubicacionGuardada(), espacios: 2),
          ahora: DateTime.utc(2026, 12, 1, 12),
          mapa: mapa,
        ),
      ],
      child: MaterialApp(
        theme: temaClaro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: const _Anfitrion07(),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await asentar(tester);
  return mapa;
}

// ------------------------------------------------------------------------------------------------
// Vista 41
// ------------------------------------------------------------------------------------------------
Future<MontajeMapaUbicaciones> _montar41(
  WidgetTester tester, {
  double escala = 1,
  Size tamano = const Size(390, 844),
  bool abrirAlta = true,
}) async {
  var secuencia = 0;
  final lista = RepoListaFalso(canvas())..alta = RepoAltaFalso();
  final m = await montarMapaUbicaciones(
    tester,
    repo: lista,
    altaReal: true,
    escala: escala,
    tamano: tamano,
    otrosOverrides: [
      geocodificadorInversoProvider.overrideWithValue(
        GeocodificadorFalso((_) => const DireccionDelPunto(calle: 'Grecia', numero: '3307')),
      ),
      ubicadorZonaProvider.overrideWithValue(ubicadorSinZonas()),
      esperaPuntoAltaProvider.overrideWithValue(const Duration(milliseconds: 20)),
      generadorIdUbicacionProvider.overrideWithValue(() => 'nueva-${++secuencia}'),
    ],
  );
  if (abrirAlta) {
    await tester.tap(botonNueva);
    await asentarLista(tester, 12);
  }
  return m;
}

AltaUbicacionState _estadoDelAlta(WidgetTester tester) {
  final contenedor = contenedorDeLaPestana(tester);
  final modo = contenedor.read(mapaPrincipalProvider);
  return contenedor.read(altaUbicacionProvider((modo as ColocandoPin).alta));
}

/// El borde de abajo de la tarjeta de «No pudimos mostrar el mapa» (la ventana que se desliza).
double _fondoDelAviso(WidgetTester tester) => tester
    .getRect(find.ancestor(of: _noSeDibuja, matching: find.byType(SingleChildScrollView)).first)
    .bottom;

// ------------------------------------------------------------------------------------------------
// Vista 06: el seguimiento se corta en iOS
// ------------------------------------------------------------------------------------------------
Future<MontajeMapaUbicaciones> _montar06Cortado(
  WidgetTester tester, {
  required MotivoSinGps motivo,
  required bool ios,
  double escala = 1,
  Size tamano = const Size(390, 844),
}) async {
  final m = await montarMapaUbicaciones(
    tester,
    repo: RepoListaFalso(canvas()),
    escala: escala,
    tamano: tamano,
    otrosOverrides: _soloEn(ios: ios),
  );
  await tester.tap(botonMiUbicacion);
  await asentarLista(tester);
  m.gps.fallarElSeguimiento(motivo);
  await asentarLista(tester);
  return m;
}

Finder get _snack => find.byType(SnackBar);
Finder get _textoDelSnack => find.descendant(of: _snack, matching: find.byType(Text));

void main() {
  group('QA #801 · vista 06: aviso de corte del seguimiento en iOS', () {
    testWidgets(
      'iPhone con la Localización apagada: el aviso dice dónde está el ajuste y no ofrece '
      '«Activar GPS»',
      (tester) async {
        await _montar06Cortado(tester, motivo: MotivoSinGps.servicioApagado, ios: true);

        expect(_snack, findsOneWidget);
        expect(
          find.descendant(
            of: _snack,
            matching: find.textContaining(RutasDeAjustesEnIos.localizacion),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _snack,
            matching: find.textContaining(TextosMapaUbicaciones.seguimientoCortado),
          ),
          findsOneWidget,
        );
        expect(find.byType(SnackBarAction), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'iPhone con el permiso de la app denegado: texto de siempre y «Activar GPS» a mano',
      (tester) async {
        final m = await _montar06Cortado(tester, motivo: MotivoSinGps.permisoDenegado, ios: true);

        expect(find.text(TextosMapaUbicaciones.seguimientoCortado), findsOneWidget);
        expect(find.textContaining('Privacidad y seguridad'), findsNothing);
        await tester.tap(find.widgetWithText(SnackBarAction, TextosMapaUbicaciones.activarGps));
        await asentarLista(tester);
        expect(m.gps.activaciones, [MotivoSinGps.permisoDenegado]);
      },
    );

    testWidgets('iPhone sin señal: el aviso no manda a Ajustes (no es la Localización)', (
      tester,
    ) async {
      await _montar06Cortado(tester, motivo: MotivoSinGps.sinSenal, ios: true);

      expect(find.text(TextosMapaUbicaciones.seguimientoCortado), findsOneWidget);
      expect(find.textContaining('Privacidad y seguridad'), findsNothing);
    });

    testWidgets(
      'iPhone chico con la letra al 200 % y la Localización apagada: el aviso entra en la '
      'pantalla sin desbordar',
      (tester) async {
        await _montar06Cortado(
          tester,
          motivo: MotivoSinGps.servicioApagado,
          ios: true,
          escala: 2,
          tamano: const Size(360, 640),
        );

        expect(tester.takeException(), isNull);
        final caja = tester.getRect(_snack);
        expect(caja.left, greaterThanOrEqualTo(0));
        expect(caja.right, lessThanOrEqualTo(360));
        expect(caja.bottom, lessThanOrEqualTo(640));
        // Ninguna línea del aviso queda cortada: el texto ocupa lo que necesita.
        final texto = tester.renderObject<RenderBox>(_textoDelSnack.first);
        expect(texto.size.height, greaterThan(0));
      },
    );

    testWidgets('dos cortes seguidos en iOS con la Localización apagada dejan un solo aviso', (
      tester,
    ) async {
      final m = await _montar06Cortado(tester, motivo: MotivoSinGps.servicioApagado, ios: true);
      // El aviso tapa el botón: se descarta antes de volver a seguir (como lo haría la persona).
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).hideCurrentSnackBar();
      await asentarLista(tester);
      await tester.tap(botonMiUbicacion);
      await asentarLista(tester);
      m.gps.fallarElSeguimiento(MotivoSinGps.servicioApagado);
      await asentarLista(tester);

      expect(_snack, findsOneWidget);
    });
  });

  group('QA #801 · vista 41: el mapa se rompe en otro momento que el de los tests del PR', () {
    testWidgets(
      'el mapa ya estaba roto cuando se abre el alta: la hoja dice de dónde sale el punto '
      'y no tapa el aviso',
      (tester) async {
        final m = await _montar41(tester, tamano: const Size(360, 640), abrirAlta: false);
        m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        await asentarLista(tester, 4);
        expect(_noSeDibuja, findsOneWidget);

        await tester.tap(botonNueva);
        await asentarLista(tester, 12);
        await asentarLista(tester, 4);

        expect(tester.takeException(), isNull);
        expect(_noSeDibuja, findsOneWidget);
        expect(_estadoDelAlta(tester).mapaSinDibujar, isTrue);
        expect(_linea, findsOneWidget);
        expect(_texto(_linea), TextosPuntoSinMapa.gps);
        final bordeHoja = tester.getRect(find.byKey(ClavesAltaMapa.hoja)).top;
        expect(_fondoDelAviso(tester), lessThanOrEqualTo(bordeHoja + 0.5));
      },
    );

    testWidgets('se cierra el alta con el mapa roto: el aviso vuelve a su lugar y «Reintentar» se '
        'puede tocar', (tester) async {
      final m = await _montar41(tester, tamano: const Size(360, 640));
      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      await asentarLista(tester, 4);
      expect(_linea, findsOneWidget);

      await tester.tap(find.byKey(ClavesAltaMapa.cerrar));
      await asentarLista(tester, 12);

      expect(find.byKey(ClavesAltaMapa.hoja), findsNothing);
      expect(_linea, findsNothing);
      expect(_noSeDibuja, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_reintentar);
      await tester.pump();
      expect(_reintentar.hitTestable(), findsOneWidget, reason: '«Reintentar» tapado');
      await tester.tap(_reintentar);
      await _pasar(tester);
      expect(m.mapa.reintentosDeCarga, 1);
    });

    testWidgets('se cierra y se vuelve a abrir el alta con el mapa roto: no queda un borde viejo', (
      tester,
    ) async {
      final m = await _montar41(tester, tamano: const Size(360, 640));
      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      await asentarLista(tester, 4);
      await tester.tap(find.byKey(ClavesAltaMapa.cerrar));
      await asentarLista(tester, 12);

      await tester.tap(botonNueva);
      await asentarLista(tester, 12);
      await asentarLista(tester, 4);

      expect(tester.takeException(), isNull);
      final bordeHoja = tester.getRect(find.byKey(ClavesAltaMapa.hoja)).top;
      expect(_estadoDelAlta(tester).bordeDeLaHoja, closeTo(bordeHoja, 1));
      expect(_linea, findsOneWidget);
      expect(_fondoDelAviso(tester), lessThanOrEqualTo(bordeHoja + 0.5));
    });

    testWidgets('con el teclado abierto y el mapa roto: sin desbordes y la hoja sigue diciendo de '
        'dónde sale el punto', (tester) async {
      final m = await _montar41(tester, tamano: const Size(390, 844));
      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      await asentarLista(tester, 4);

      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetViewInsets);
      await asentarLista(tester, 6);

      expect(tester.takeException(), isNull);
      expect(_linea, findsOneWidget);
    });

    testWidgets(
      '«Confirmar posición» con el mapa roto: la línea sigue en «¿Qué hay acá?» y se va al '
      'elegir la ciudad',
      (tester) async {
        final m = await _montar41(tester, tamano: const Size(390, 844));
        m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        await asentarLista(tester, 4);

        await tester.tap(find.byKey(ClavesAltaMapa.principal));
        await asentarLista(tester, 8);
        expect(_estadoDelAlta(tester).paso, PasoAlta.queHayAca);
        expect(_texto(_linea), TextosPuntoSinMapa.gps);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(ClavesAltaMapa.ciudad));
        await asentarLista(tester, 8);
        expect(_estadoDelAlta(tester).paso, PasoAlta.ciudad);
        expect(_linea, findsNothing);
        final bordeHoja = tester.getRect(find.byKey(ClavesAltaMapa.hoja)).top;
        expect(_estadoDelAlta(tester).bordeDeLaHoja, closeTo(bordeHoja, 1));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('QA #801 · vista 03: mapa roto y datos de la persona', () {
    testWidgets('sin GPS y con el mapa roto: no se inventa un punto (sin línea) y en iOS el aviso '
        'manda a Localización', (tester) async {
      final mapa = await _montar03(tester, gps: _gpsSin(MotivoSinGps.servicioApagado), ios: true);
      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(tester.takeException(), isNull);
      expect(_linea, findsNothing);
      expect(_activar, findsNothing);
      expect(find.textContaining(RutasDeAjustesEnIos.localizacion), findsOneWidget);
      final registrar = find.widgetWithText(FilledButton, TextosAlta.registrar);
      await tester.ensureVisible(registrar);
      expect(tester.widget<FilledButton>(registrar).onPressed, isNull);
    });

    testWidgets('sin GPS en iOS con la letra al 200 % en 360×640: el aviso con la ruta se lee y no '
        'desborda', (tester) async {
      final mapa = await _montar03(
        tester,
        gps: _gpsSin(MotivoSinGps.servicioApagado),
        ios: true,
        escala: 2,
      );
      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(tester.takeException(), isNull);
      expect(find.textContaining(RutasDeAjustesEnIos.localizacion), findsOneWidget);
    });

    testWidgets('lo tipeado no se pierde cuando el mapa se rompe y se arregla dos veces', (
      tester,
    ) async {
      final mapa = await _montar03(tester);
      final numero = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '1234');
      expect(numero, findsOneWidget);
      await tester.enterText(numero, '742 ñ😀 bis');
      await tester.pump();

      for (var i = 0; i < 2; i++) {
        mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        expect(_linea, findsOneWidget);
        mapa.avisarCarga(CargaVistaMapa.lista);
        await _pasar(tester);
        expect(_linea, findsNothing);
      }

      expect(find.text('742 ñ😀 bis'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final escala in const [1.0, 2.0]) {
      testWidgets('con el mapa roto la línea es región viva y la hoja cumple las guías de '
          'accesibilidad (texto al ${(escala * 100).toInt()} %)', (tester) async {
        final semantica = tester.ensureSemantics();
        final mapa = await _montar03(tester, escala: escala);
        mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        await asentar(tester);

        expect(_linea, findsOneWidget);
        expect(tester.getSemantics(_linea), isSemantics(isLiveRegion: true));

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      });
    }
  });

  group('QA #801 · vista 07: editar con el mapa roto', () {
    testWidgets('«Guardar cambios» sigue habilitado, la línea se anuncia y entra al 200 %', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final mapa = await _montar07(tester, escala: 2);
      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      await asentar(tester);

      expect(tester.takeException(), isNull);
      expect(_texto(_linea), TextosPuntoSinMapa.quedaDondeEstaba);
      // «Guardar cambios» solo se habilita con un cambio: se corrige el número.
      final numero = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '1234');
      await tester.ensureVisible(numero);
      await tester.enterText(numero, '1235');
      await asentar(tester);
      final guardar = find.widgetWithText(FilledButton, 'Guardar cambios');
      await tester.ensureVisible(guardar);
      expect(tester.widget<FilledButton>(guardar).onPressed, isNotNull);
      expect(tester.getSemantics(_linea), isSemantics(isLiveRegion: true));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantica.dispose();
    });
  });
}
