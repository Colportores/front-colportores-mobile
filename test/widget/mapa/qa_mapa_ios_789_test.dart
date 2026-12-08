// QA de #789 / PR #800 (vistas 03, 06, 07, 10 y 04): lo que la suite del PR no mide.
//
// - Vista 06, sin conexión en un iPhone (06C·05 y 06C·06): sin «Activar datos», con la ruta de iOS, a
//   360×640 y 412×915, con texto 1,0 y 2,0 y las cuatro guías.
// - «No pudimos mostrar el mapa» sobre las vistas 06 (hoja minimizada, a un tercio y a la mitad), 03,
//   07 y 10: dentro de lo que queda a la vista, sin pisar lo que la pantalla pone encima, con
//   «Reintentar» al alcance y las guías de accesibilidad.
//
// MapLibre no se dibuja en `flutter test`: el mapa es la vista falsa de `mapa_base_falso.dart`. Que el
// render nativo avise bien su carga y que la cámara se conserve al rearmarlo queda para la prueba
// manual en un iPhone.
import 'dart:async';

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/services/geocodificador_inverso.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart'
    show CargaVistaMapa;
import 'package:colportores_mobile/features/mapa/presentation/pages/alta_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/modificar_ubicacion_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/posibles_duplicados_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_alta.dart'
    show TextosAlta;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_alta.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alta_ubicacion_falsos.dart';
import '../../helpers/alta_ubicacion_qa_arnes.dart' show asentar;
import '../../helpers/duplicados_falsos.dart';
import '../../helpers/lista_ubicaciones_falsos.dart';
import '../../helpers/mapa_descargas_arnes.dart';
import '../../helpers/modificar_ubicacion_falsos.dart';
import '../../helpers/qa_ios_789_arnes.dart';
import 'mapa_ubicaciones_arnes.dart';
import 'mapa_ubicaciones_page_test.dart' show canvas;

Finder get _noSeDibuja => find.byKey(ClavesAvisoMapa.noSeDibuja);
Finder get _sinConexion => find.byKey(ClavesAvisoMapa.sinConexion);
Finder get _pildora => find.byKey(ClavesAvisoMapa.pildora);
Finder get _reintentar => find.widgetWithText(FilledButton, 'Reintentar');

const _rutaDatos = 'Abrí Ajustes › Celular (o Datos móviles) para activarlos.';

Future<void> _pasar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Lo que se ve del aviso: la ventana por la que la tarjeta se desliza si no entra entera.
Rect _ventana(WidgetTester tester) => tester.getRect(
  find.ancestor(of: _noSeDibuja, matching: find.byType(SingleChildScrollView)).first,
);

String _tam(Size t) => '${t.width.toInt()}×${t.height.toInt()}';

/// «Reintentar» responde: con el toque se pide una vez y, al cargar el mapa, el aviso se va.
Future<void> _reintentarYCargar(WidgetTester tester, FabricaMapaFalsa mapa) async {
  await tester.ensureVisible(_reintentar);
  await tester.pump();
  // «Reintentar» no puede quedar tapado por lo que la pantalla pone encima del mapa.
  expect(_reintentar.hitTestable(), findsOneWidget, reason: '«Reintentar» tapado');
  await tester.tap(_reintentar);
  await _pasar(tester);
  expect(mapa.reintentosDeCarga, 1);
  expect(_noSeDibuja, findsNothing);
  mapa.avisarCarga(CargaVistaMapa.lista);
  await _pasar(tester);
}

// ------------------------------------------------------------------------------------------------
// Vista 06
// ------------------------------------------------------------------------------------------------
Future<MontajeMapaUbicaciones> _montar06(
  WidgetTester tester, {
  required Size tam,
  required double escala,
  TipoConexion conexion = TipoConexion.wifi,
  bool ios = true,
  AmbitoTrabajo? ambito,
}) {
  final arnes = ArnesMapa(conexion: conexion, catalogo: [paqueteMontevideo])
    ..puedeAbrirAjustes = !ios;
  return montarMapaUbicaciones(
    tester,
    repo: RepoListaFalso(canvas()),
    arnes: arnes,
    escala: escala,
    tamano: tam,
    ambito: ambito,
  );
}

void main() {
  test('el texto blanco del aviso rojo «Sin conexión» tiene el contraste AA (4,5:1)', () {
    expect(contrasteQa(Colors.white, ColoresAlta.rojo), greaterThanOrEqualTo(4.5));
  });

  group('QA #789 · vista 06 sin conexión en un iPhone (06C·05 y 06C·06)', () {
    for (final tam in tamanosQa) {
      for (final escala in escalasQa) {
        for (final conCiudad in const [false, true]) {
          for (final ios in const [true, false]) {
            final rotulo =
                '${ios ? 'iPhone' : 'Android'} · ${_tam(tam)} · ${(escala * 100).toInt()} % · '
                '${conCiudad ? 'con' : 'sin'} ciudad';

            pruebaQa('06C·05 $rotulo: la tarjeta entra en la pantalla, no pisa la hoja y pasa '
                'las guías', (tester) async {
              await _montar06(
                tester,
                tam: tam,
                escala: escala,
                conexion: TipoConexion.sinConexion,
                ios: ios,
                ambito: conCiudad ? const AmbitoTrabajo(ciudadId: 'montevideo') : null,
              );

              expect(tester.takeException(), isNull);
              expect(_sinConexion, findsOneWidget);
              expect(find.text('Sin conexión a internet'), findsOneWidget);
              if (ios) {
                expect(find.text('Activar datos'), findsNothing);
                expect(find.textContaining(_rutaDatos), findsOneWidget);
              } else {
                expect(find.text('Activar datos'), findsOneWidget);
              }
              await capturarQa(tester, 'v06_sinconexion_${ios ? 'ios' : 'android'}_$rotulo');
              // Lo que se ve de la tarjeta (se desliza si no entra) queda en la pantalla y sobre la hoja.
              final ventana = tester.getRect(
                find.ancestor(of: _sinConexion, matching: find.byType(SingleChildScrollView)).first,
              );
              expect(ventana.top, greaterThanOrEqualTo(0));
              expect(ventana.bottom, lessThanOrEqualTo(tester.getRect(hoja).top + 0.5));
              if (!conCapturas) await guiasQa(tester);
            });
          }
        }

        pruebaQa('06C·05 iPhone ${_tam(tam)} · ${(escala * 100).toInt()} %: la ruta de Ajustes (lo '
            'único que le dice a la persona dónde está el ajuste) se lee sin deslizar la tarjeta', (
          tester,
        ) async {
          await _montar06(tester, tam: tam, escala: escala, conexion: TipoConexion.sinConexion);
          final ventana = tester.getRect(
            find.ancestor(of: _sinConexion, matching: find.byType(SingleChildScrollView)).first,
          );
          final ruta = tester.getRect(find.textContaining(_rutaDatos));
          expect(ruta.bottom, lessThanOrEqualTo(ventana.bottom + 0.5));
        });

        pruebaQa('06C·06 ${_tam(tam)} · ${(escala * 100).toInt()} %: minimizar deja la píldora '
            '«Sin conexión · Descargar mapa» y la ruta no queda huérfana', (tester) async {
          await _montar06(
            tester,
            tam: tam,
            escala: escala,
            conexion: TipoConexion.sinConexion,
            ambito: const AmbitoTrabajo(ciudadId: 'montevideo'),
          );
          // Con la letra grande la tarjeta se abre desde su final (la ruta de Ajustes) y la ✕ queda
          // arriba: se desliza hasta ella.
          await tester.ensureVisible(find.byTooltip('Minimizar aviso'));
          await tester.pump();
          await tester.tap(find.byTooltip('Minimizar aviso'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(_pildora, findsOneWidget);
          expect(_sinConexion, findsNothing);
          expect(find.textContaining('Abrí Ajustes'), findsNothing);
          await guiasQa(tester);
        });
      }
    }
  });

  group('QA #789 · vista 06 con el mapa sin dibujar', () {
    for (final tam in tamanosQa) {
      for (final escala in escalasQa) {
        for (final asas in const [0, 1, 2]) {
          for (final conexion in const [TipoConexion.wifi, TipoConexion.sinConexion]) {
            final altura = const ['minimizada', 'a un tercio', 'a la mitad'][asas];
            pruebaQa('hoja $altura · ${_tam(tam)} · ${(escala * 100).toInt()} % · '
                '${conexion == TipoConexion.wifi ? 'con' : 'sin'} conexión: el aviso queda sobre la '
                'hoja, «Reintentar» se toca y pasa las guías', (tester) async {
              final m = await _montar06(tester, tam: tam, escala: escala, conexion: conexion);
              if (asas > 0) await tocarAsa(tester, asas);
              final hojaArriba = tester.getRect(hoja).top;

              m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
              await _pasar(tester);

              expect(tester.takeException(), isNull);
              expect(_noSeDibuja, findsOneWidget);
              await capturarQa(
                tester,
                'v06_sin_dibujar_h${asas}_${conexion.name}_${_tam(tam)}_${(escala * 100).toInt()}',
              );
              // Sin mapa no hay «Referencias» ni aviso de conexión que diga «tus ubicaciones se
              // siguen viendo».
              expect(chipReferencias, findsNothing);
              expect(_sinConexion, findsNothing);
              final ventana = _ventana(tester);
              expect(ventana.top, greaterThanOrEqualTo(0));
              expect(ventana.bottom, lessThanOrEqualTo(hojaArriba + 0.5));
              // «Reintentar» está a la vista sin desplazar nada cuando la ventana lo permite, y
              // mide al menos 48 dp.
              expect(tester.getSize(_reintentar).height, greaterThanOrEqualTo(48));
              await guiasQa(tester);
              await _reintentarYCargar(tester, m.mapa);
            });
          }
        }
      }
    }

    pruebaQa('falla a mitad: «Reintentar» que vuelve a fallar deja el aviso y el botón vivos; el '
        'segundo intento carga', (tester) async {
      final m = await _montar06(tester, tam: const Size(360, 640), escala: 1);
      m.mapa
        ..alReintentarCarga = CargaVistaMapa.falloAlPreparar
        ..avisarCarga(CargaVistaMapa.falloAlPreparar);
      await _pasar(tester);

      for (var i = 1; i <= 3; i++) {
        await tester.tap(_reintentar);
        await _pasar(tester);
        expect(m.mapa.reintentosDeCarga, i);
        expect(_noSeDibuja, findsOneWidget);
        expect(tester.widget<FilledButton>(_reintentar).onPressed, isNotNull);
      }
      m.mapa.alReintentarCarga = CargaVistaMapa.dibujando;
      await tester.tap(_reintentar);
      await _pasar(tester);
      expect(_noSeDibuja, findsNothing);
      expect(chipReferencias, findsOneWidget);
    });

    pruebaQa('el aviso se va y vuelve (mapa que carga y se rompe de nuevo): cada vez aparta y '
        'devuelve las capas, sin acumular estado', (tester) async {
      final m = await _montar06(
        tester,
        tam: const Size(360, 640),
        escala: 1,
        conexion: TipoConexion.sinConexion,
      );
      final chipAntes = chipReferencias.evaluate().length;
      for (var i = 0; i < 3; i++) {
        m.mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
        await _pasar(tester);
        expect(_noSeDibuja, findsOneWidget);
        expect(_sinConexion, findsNothing);
        expect(chipReferencias, findsNothing);
        m.mapa.avisarCarga(CargaVistaMapa.lista);
        await _pasar(tester);
        expect(_noSeDibuja, findsNothing);
        expect(_sinConexion, findsOneWidget);
        expect(chipReferencias.evaluate().length, chipAntes);
      }
    });
  });

  // ----------------------------------------------------------------------------------------------
  // Vista 03
  // ----------------------------------------------------------------------------------------------
  group('QA #789 · vista 03 con el mapa sin dibujar', () {
    for (final tam in tamanosQa) {
      for (final escala in escalasQa) {
        pruebaQa('${_tam(tam)} · ${(escala * 100).toInt()} %: pin, pista y «Volver a mi '
            'ubicación» se apartan; el aviso pasa las guías y «Reintentar» responde', (
          tester,
        ) async {
          fijarTamanoQa(tester, tam);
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
                  ahora: DateTime.utc(2026, 10, 2, 12),
                  mapa: mapa,
                ),
              ],
              child: MaterialApp(
                theme: temaClaro(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () =>
                            unawaited(AltaUbicacionPage.abrir(context, colportorId: 'col-1')),
                        child: const Text('abrir'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('abrir'));
          await asentar(tester);

          mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
          await _pasar(tester);

          expect(tester.takeException(), isNull);
          expect(_noSeDibuja, findsOneWidget);
          await capturarQa(tester, 'v03_sin_dibujar_${_tam(tam)}_${(escala * 100).toInt()}');
          expect(find.byType(PinAlta), findsNothing);
          expect(find.text(TextosAlta.mover), findsNothing);
          expect(tester.getSize(_reintentar).height, greaterThanOrEqualTo(48));
          // #815, M3: la ✕ y el chip del GPS no tapan el título del aviso: la tarjeta queda debajo.
          final tarjeta = tester.getRect(_noSeDibuja);
          final cerrar = find.widgetWithIcon(BotonRedondoMapa, Icons.close);
          expect(cerrar, findsOneWidget);
          expect(tarjeta.top, greaterThanOrEqualTo(tester.getRect(cerrar).bottom - 0.5));
          final chip = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ChipGps');
          expect(chip, findsOneWidget);
          expect(tarjeta.top, greaterThanOrEqualTo(tester.getRect(chip).bottom - 0.5));
          await guiasQa(tester);
          await _reintentarYCargar(tester, mapa);
          expect(find.byType(PinAlta), findsOneWidget);
        });
      }
    }
  });

  // ----------------------------------------------------------------------------------------------
  // Vista 07
  // ----------------------------------------------------------------------------------------------
  group('QA #789 · vista 07 con el mapa sin dibujar', () {
    for (final tam in tamanosQa) {
      for (final escala in escalasQa) {
        pruebaQa('${_tam(tam)} · ${(escala * 100).toInt()} %: el pin y el fantasma se apartan; '
            'el aviso pasa las guías y «Reintentar» responde', (tester) async {
          fijarTamanoQa(tester, tam);
          final mapa = FabricaMapaFalsa();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...overridesAlta(
                  gps: GpsFalso(),
                  geocodificador: GeocodificadorFalso(
                    (_) => const DireccionDelPunto(calle: 'Av. Italia', numero: '1250'),
                  ),
                  ciudades: CiudadesFalsas(),
                  repo: RepoEdicionFalso(ubicacionGuardada(), espacios: 2),
                  ahora: DateTime.utc(2026, 10, 2, 12),
                  mapa: mapa,
                ),
              ],
              child: MaterialApp(
                theme: temaClaro(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => unawaited(
                          ModificarUbicacionPage.abrir(
                            context,
                            colportorId: 'col-1',
                            ubicacionId: 'ubi-1',
                          ),
                        ),
                        child: const Text('abrir'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('abrir'));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }

          mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
          await _pasar(tester);

          expect(tester.takeException(), isNull);
          expect(_noSeDibuja, findsOneWidget);
          await capturarQa(tester, 'v07_sin_dibujar_${_tam(tam)}_${(escala * 100).toInt()}');
          expect(find.byType(PinAlta), findsNothing);
          // Sin mapa, «Mover el punto» no se dibuja: no tapa «Reintentar» (B1 del QA de #800).
          expect(find.text('Mover el punto'), findsNothing);
          expect(tester.getSize(_reintentar).height, greaterThanOrEqualTo(48));
          // «Reintentar» queda a la vista y recibe el toque: es lo que está encima en su centro.
          final boton = tester.renderObject(_reintentar);
          final golpe = tester.hitTestOnBinding(tester.getCenter(_reintentar));
          expect(golpe.path.any((e) => identical(e.target, boton)), isTrue);
          await guiasQa(tester);
          await _reintentarYCargar(tester, mapa);
          expect(find.byType(PinAlta), findsOneWidget);
          expect(find.text('Mover el punto'), findsOneWidget);
        });
      }
    }
  });

  // ----------------------------------------------------------------------------------------------
  // Vista 10
  // ----------------------------------------------------------------------------------------------
  group('QA #789 · vista 10 (hoja de comparar) con la vista previa sin dibujar', () {
    for (final tam in tamanosQa) {
      for (final escala in escalasQa) {
        pruebaQa('${_tam(tam)} · ${(escala * 100).toInt()} %: la tarjeta compacta (título y '
            '«Reintentar») no tapa el chip de la distancia y pasa las guías', (tester) async {
          fijarTamanoQa(tester, tam);
          final mapa = FabricaMapaFalsa();
          final datos = DuplicadosEnMemoria()
            ..agregar(
              ubicacionDuplicable('ub-a', creada: DateTime.utc(2026, 8, 1, 10)),
              espacios: 2,
            )
            ..agregar(
              ubicacionDuplicable('ub-b', metrosAlNorte: 12, creada: DateTime.utc(2026, 8, 5, 10)),
            );
          addTearDown(datos.cerrar);
          await tester.pumpWidget(
            ProviderScope(
              overrides: overridesDuplicados(datos, conMapa: true, mapa: mapa),
              child: MaterialApp(
                theme: temaClaro(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        key: const Key('abrir'),
                        onPressed: () =>
                            unawaited(PosiblesDuplicadosPage.abrir(context, colportorId: 'col-1')),
                        child: const Text('abrir'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const Key('abrir')));
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }
          final revisar = find.byKey(const Key('revisar_ub-a|ub-b'));
          await tester.ensureVisible(revisar);
          await tester.pump();
          await tester.tap(revisar);
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }
          final distancia = find.byKey(const Key('comparar_distancia'));
          expect(distancia, findsOneWidget);

          mapa.avisarCarga(CargaVistaMapa.falloAlPreparar);
          await _pasar(tester);

          expect(tester.takeException(), isNull);
          expect(_noSeDibuja, findsOneWidget);
          await capturarQa(tester, 'v10_sin_dibujar_${_tam(tam)}_${(escala * 100).toInt()}');
          expect(_ventana(tester).bottom, lessThanOrEqualTo(tester.getRect(distancia).top + 0.5));
          expect(tester.getSize(_reintentar).height, greaterThanOrEqualTo(48));
          // #815, M2: la vista previa crece con la letra grande y la tarjeta se ve entera (título y
          // «Reintentar»), sin recortarse ni pedir que se deslice.
          if (escala > 1) {
            expect(
              tester.getRect(_reintentar).bottom,
              lessThanOrEqualTo(_ventana(tester).bottom + 0.5),
            );
            expect(
              tester.getRect(_reintentar).top,
              greaterThanOrEqualTo(_ventana(tester).top - 0.5),
            );
          }
          await guiasQa(tester);
          await _reintentarYCargar(tester, mapa);
        });
      }
    }
  });
}
