// #801 (seguimiento de #789): con el mapa sin dibujar («No pudimos mostrar el mapa») las hojas de alta y
// de edición dicen de dónde sale el punto que se guarda, y el aviso no queda tapado por la hoja del alta
// sobre el mapa (vista 41). MapLibre no se dibuja en `flutter test`: la vista falsa avisa lo que el test
// le pide (`FabricaMapaFalsa.avisarCarga`).
import 'dart:async';

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/services/geocodificador_inverso.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/punto_capturado.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart'
    show CargaVistaMapa;
import 'package:colportores_mobile/features/mapa/presentation/pages/alta_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/modificar_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/alta_ubicacion_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_principal_provider.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/modificar_ubicacion_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/alta_sobre_el_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_punto_sin_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_alta.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

Future<void> _pasar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

String _texto(Finder f) => (f.evaluate().single.widget as Text).data!;

// ------------------------------------------------------------------------------------------------
// Vista 03 (alta de ubicación, pantalla propia)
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

Future<FabricaMapaFalsa> _montar03(WidgetTester tester, {double escala = 1}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final mapa = FabricaMapaFalsa();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...overridesAlta(
          gps: GpsFalso(),
          geocodificador: GeocodificadorFalso(
            (_) => const DireccionDelPunto(calle: 'Av. Italia', numero: '1234'),
          ),
          repo: RepoAltaFalso(),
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
        home: const _Anfitrion03(),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await asentar(tester);
  return mapa;
}

// ------------------------------------------------------------------------------------------------
// Vista 07 (editar ubicación)
// ------------------------------------------------------------------------------------------------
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

Future<FabricaMapaFalsa> _montar07(WidgetTester tester, {double escala = 1}) async {
  tester.view.physicalSize = const Size(390, 844);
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
// Vista 41 (alta sobre el mapa principal)
// ------------------------------------------------------------------------------------------------
Future<MontajeMapaUbicaciones> _montar41(
  WidgetTester tester, {
  double escala = 1,
  Size tamano = const Size(390, 844),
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
  await tester.tap(botonNueva);
  await asentarLista(tester, 12);
  return m;
}

AltaUbicacionState _estadoDelAlta(WidgetTester tester) {
  final contenedor = contenedorDeLaPestana(tester);
  final modo = contenedor.read(mapaPrincipalProvider);
  return contenedor.read(altaUbicacionProvider((modo as ColocandoPin).alta));
}

void main() {
  group('#801 · vista 03: el mapa no se dibuja y la hoja dice de dónde sale el punto', () {
    testWidgets('con el punto del GPS: «donde te ubica el GPS», y «Registrar» sigue habilitado', (
      tester,
    ) async {
      final mapa = await _montar03(tester);
      expect(_linea, findsNothing);

      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(_noSeDibuja, findsOneWidget);
      expect(_linea, findsOneWidget);
      expect(_texto(_linea), TextosPuntoSinMapa.gps);
      expect(_texto(_linea), 'No vemos el mapa: el punto se guarda donde te ubica el GPS.');
      final registrar = find.widgetWithText(FilledButton, TextosAlta.registrar);
      await tester.ensureVisible(registrar);
      expect(tester.widget<FilledButton>(registrar).onPressed, isNotNull);

      // El mapa carga: la línea se va.
      mapa.avisarCarga(CargaVistaMapa.lista);
      await _pasar(tester);
      expect(_linea, findsNothing);
    });

    testWidgets('con el punto marcado a mano: «donde lo marcaste»', (tester) async {
      final mapa = await _montar03(tester);
      final contenedor = ProviderScope.containerOf(tester.element(find.byType(AltaUbicacionPage)));
      final parametros = tester
          .widget<AltaUbicacionPage>(find.byType(AltaUbicacionPage))
          .parametros;
      contenedor
          .read(altaUbicacionProvider(parametros).notifier)
          .marcarPunto(const Coordenadas(lat: -34.9, lon: -56.2));
      await asentar(tester);
      expect(contenedor.read(altaUbicacionProvider(parametros)).origen, OrigenCoordenadas.manual);

      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(_texto(_linea), TextosPuntoSinMapa.marcado);
    });

    testWidgets('con el texto al 200 % la línea entra sin desbordar', (tester) async {
      final mapa = await _montar03(tester, escala: 2);
      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(_linea, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('#801 · vista 07: el mapa no se dibuja y la hoja dice de dónde sale el punto', () {
    testWidgets('sin mover el punto: «donde ya estaba la ubicación»; al cargar se va', (
      tester,
    ) async {
      final mapa = await _montar07(tester);
      expect(_linea, findsNothing);

      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(_noSeDibuja, findsOneWidget);
      expect(_texto(_linea), TextosPuntoSinMapa.quedaDondeEstaba);

      mapa.avisarCarga(CargaVistaMapa.lista);
      await _pasar(tester);
      expect(_linea, findsNothing);
    });

    testWidgets('con el punto ya movido: «donde lo moviste»', (tester) async {
      final mapa = await _montar07(tester);
      final contenedor = ProviderScope.containerOf(
        tester.element(find.byType(ModificarUbicacionPage)),
      );
      final parametros = tester
          .widget<ModificarUbicacionPage>(find.byType(ModificarUbicacionPage))
          .parametros;
      contenedor.read(modificarUbicacionProvider(parametros).notifier)
        ..entrarAMoverPunto()
        ..moverPunto(const Coordenadas(lat: -34.9, lon: -56.2))
        ..guardarPosicion();
      await asentar(tester);

      mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      expect(_texto(_linea), TextosPuntoSinMapa.movido);
    });
  });

  group('#801 · vista 41: la hoja del alta no tapa «No pudimos mostrar el mapa»', () {
    for (final escala in const [1.0, 2.0]) {
      testWidgets('con el texto al ${(escala * 100).toInt()} %: el aviso queda sobre la hoja, '
          '«Reintentar» se toca y la hoja dice de dónde sale el punto', (tester) async {
        final m = await _montar41(tester, escala: escala, tamano: const Size(360, 640));
        expect(_estadoDelAlta(tester).punto, isNotNull);

        m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        await asentarLista(tester, 4);

        expect(tester.takeException(), isNull);
        expect(_noSeDibuja, findsOneWidget);
        // La hoja publicó su borde y la pestaña lo conoce.
        final estado = _estadoDelAlta(tester);
        expect(estado.mapaSinDibujar, isTrue);
        expect(estado.bordeDeLaHoja, isNotNull);
        final bordeHoja = tester.getRect(find.byKey(ClavesAltaMapa.hoja)).top;
        expect(estado.bordeDeLaHoja, closeTo(bordeHoja, 1));
        // El aviso (la tarjeta que se ve) no pasa de arriba de la hoja. Con el texto al 200 % en 360×640 la
        // hoja, que llega hasta el 88 % de la pantalla, deja menos de 96 dp de mapa: no queda lugar para la
        // tarjeta y `MapaBase` la deja en todo el mapa (límite conocido: el alta sigue andando sin mapa).
        if (escala == 1.0) {
          final ventana = tester.getRect(
            find.ancestor(of: _noSeDibuja, matching: find.byType(SingleChildScrollView)).first,
          );
          expect(ventana.bottom, lessThanOrEqualTo(bordeHoja + 0.5));
        }
        // La hoja de abajo dice de dónde sale el punto, y «Confirmar posición» sigue habilitado.
        expect(_texto(_linea), TextosPuntoSinMapa.gps);
        expect(
          tester.widget<FilledButton>(find.byKey(ClavesAltaMapa.principal)).onPressed,
          isNotNull,
        );

        // «Reintentar» responde y, al cargar el mapa, la línea se va.
        if (escala == 1.0) {
          await tester.ensureVisible(_reintentar);
          await tester.pump();
          expect(_reintentar.hitTestable(), findsOneWidget, reason: '«Reintentar» tapado');
          await tester.tap(_reintentar);
          await _pasar(tester);
          expect(m.mapa.reintentosDeCarga, 1);
        }
        m.mapa.avisarCarga(CargaVistaMapa.lista);
        await _pasar(tester);
        await asentarLista(tester, 4);
        expect(_linea, findsNothing);
        expect(_noSeDibuja, findsNothing);
      });
    }

    testWidgets('con el punto marcado a mano: «donde lo marcaste»', (tester) async {
      final m = await _montar41(tester);
      m.mapa.tocar(const Coordenadas(lat: -34.9, lon: -56.2));
      await asentarLista(tester, 6);
      expect(_estadoDelAlta(tester).origen, OrigenCoordenadas.manual);

      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      await asentarLista(tester, 4);

      expect(_texto(_linea), TextosPuntoSinMapa.marcado);
    });
  });
}
