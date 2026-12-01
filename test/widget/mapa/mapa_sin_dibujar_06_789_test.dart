// Vista 06 «Mapa de ubicaciones» (#789, seguimiento de #780): «No pudimos mostrar el mapa» no se pisa
// con lo que la pantalla pone encima (el chip «Referencias», el aviso de conexión, los botones y la
// hoja a la mitad, con el texto al 200 %). El mapa nativo no se dibuja en `flutter test`: la vista
// falsa avisa lo que el test le pide (`FabricaMapaFalsa.avisarCarga`).
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart'
    show CargaVistaMapa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_mapa_ubicaciones.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/lista_ubicaciones_falsos.dart';
import '../../helpers/mapa_descargas_arnes.dart';
import 'mapa_ubicaciones_arnes.dart';
import 'mapa_ubicaciones_page_test.dart' show canvas;

Finder get _aviso => find.byKey(ClavesAvisoMapa.noSeDibuja);
Finder get _cargando => find.byKey(ClavesAvisoMapa.cargando);
Finder get _conexion => find.byKey(ClavesAvisoMapa.sinConexion);
Finder get _referencias => find.byKey(ClavesMapaUbicaciones.referencias);
Finder get _reintentar => find.widgetWithText(FilledButton, 'Reintentar');

/// Lo que se ve del aviso: la ventana por la que la tarjeta se desliza si no entra entera.
Rect _ventana(WidgetTester tester) =>
    tester.getRect(find.ancestor(of: _aviso, matching: find.byType(SingleChildScrollView)).first);

Future<void> _pasar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

Future<MontajeMapaUbicaciones> _montar(
  WidgetTester tester, {
  double escala = 1,
  Size tamano = const Size(390, 844),
  TipoConexion conexion = TipoConexion.wifi,
}) => montarMapaUbicaciones(
  tester,
  repo: RepoListaFalso(canvas()),
  arnes: ArnesMapa(conexion: conexion, catalogo: [paqueteMontevideo]),
  escala: escala,
  tamano: tamano,
);

void main() {
  group('#789 · vista 06 con el mapa sin dibujar', () {
    testWidgets(
      '«Referencias» se aparta y el aviso de conexión también (sin mapa, «tus ubicaciones '
      'se siguen viendo» no sería verdad); al cargar el mapa vuelven',
      (tester) async {
        final m = await _montar(tester, conexion: TipoConexion.sinConexion);
        expect(_conexion, findsOneWidget);

        m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);

        expect(_aviso, findsOneWidget);
        expect(_conexion, findsNothing);
        expect(_referencias, findsNothing);
        expect(find.text('Sin conexión a internet'), findsNothing);
        expect(tester.takeException(), isNull);

        m.mapa.avisarCarga(CargaVistaMapa.lista);
        await _pasar(tester);

        expect(_aviso, findsNothing);
        expect(_conexion, findsOneWidget);
      },
    );

    testWidgets('con conexión: «Referencias» se aparta y vuelve al cargar', (tester) async {
      final m = await _montar(tester);
      expect(_referencias, findsOneWidget);

      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      expect(_referencias, findsNothing);
      expect(_aviso, findsOneWidget);

      m.mapa.avisarCarga(CargaVistaMapa.lista);
      await _pasar(tester);
      expect(_referencias, findsOneWidget);
    });

    for (final escala in const [1.0, 2.0]) {
      testWidgets(
        'con la hoja a la mitad y el texto al ${(escala * 100).toInt()} %: el aviso queda '
        'arriba de los botones y de la hoja, y «Reintentar» se toca',
        (tester) async {
          final m = await _montar(tester, escala: escala, tamano: const Size(360, 640));
          await tocarAsa(tester, 2);
          final hojaArriba = tester.getRect(hoja).top;

          m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
          await _pasar(tester);

          expect(_aviso, findsOneWidget);
          expect(tester.takeException(), isNull);
          final botones = tester.getRect(find.byKey(ClavesMapaUbicaciones.miUbicacion));
          final ventana = _ventana(tester);
          expect(ventana.top, greaterThanOrEqualTo(0));
          expect(ventana.bottom, lessThanOrEqualTo(hojaArriba + 0.5));
          // Ni la columna de botones (a la derecha, sobre la hoja) ni la hoja pisan el aviso.
          expect(ventana.bottom, lessThanOrEqualTo(botones.top + 0.5));

          await tester.ensureVisible(_reintentar);
          await tester.pump();
          await tester.tap(_reintentar);
          await tester.pump();
          expect(m.mapa.reintentosDeCarga, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('«Cargando el mapa…» queda en lo que se ve y no tapa los toques', (tester) async {
      final m = await _montar(tester);

      m.mapa.avisarCarga(CargaVistaMapa.preparando);
      await _pasar(tester);

      expect(_cargando, findsOneWidget);
      final hojaArriba = tester.getRect(hoja).top;
      expect(tester.getRect(_cargando).bottom, lessThanOrEqualTo(hojaArriba + 0.5));
    });

    testWidgets('volver atrás y reentrar: la pestaña vuelve a empezar sin el aviso de antes', (
      tester,
    ) async {
      final m = await _montar(tester);
      m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);
      expect(_aviso, findsOneWidget);

      m.montada.value = false;
      await tester.pumpAndSettle();
      m.montada.value = true;
      await tester.pumpAndSettle();

      // La vista nueva no avisó nada: el mapa se da por listo y vuelven las capas.
      expect(_aviso, findsNothing);
      expect(_referencias, findsOneWidget);
    });
  });
}
