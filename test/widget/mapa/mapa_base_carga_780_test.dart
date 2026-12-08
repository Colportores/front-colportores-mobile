// `MapaBase` nunca queda como un lienzo liso sin explicación (#780, «iOS: ninguna pantalla en negro
// en producción»). Mientras la vista prepara lo que necesita dice «Cargando el mapa…»; si no pudo
// prepararlo, o el mapa nativo no avisa que cargó el estilo dentro del plazo, «No pudimos mostrar el
// mapa» con «Reintentar».
//
// El mapa nativo no se dibuja en `flutter test`. Lo que se prueba acá es lo que decide `MapaBase`
// con lo que la vista le avisa (`EventosVistaMapa.carga`): una vista guionada avisa lo que el test
// le pide. Los últimos tests usan la vista de MapLibre de verdad en lo que sí se puede armar sin el
// mapa nativo: la preparación de sus recursos.
import 'dart:async';

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/mapa/domain/services/fuente_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/camara_mapa.dart';
import 'package:colportores_mobile/features/mapa/domain/value_objects/coordenadas.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/mapa_base.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/modelo_mapa_base.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/recursos_mapa_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/mapa_base_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/aviso_mapa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mapa_base_falso.dart';

const _centro = Coordenadas(lat: -34.88761, lon: -56.13024);
const _camara = CamaraMapa(centro: _centro, zoom: 16);
const _plazo = MapaBase.plazoDeCargaPorDefecto;
const _demora = MapaBase.demoraDelCargando;
const _unMomento = Duration(milliseconds: 1);

Finder get _aviso => find.byKey(ClavesAvisoMapa.noSeDibuja);
Finder get _cargando => find.byKey(ClavesAvisoMapa.cargando);
Finder get _titulo => find.text('No pudimos mostrar el mapa');

/// El cuerpo del aviso (decisión del 30/11, P10 de #780): qué hacer si «Reintentar» no alcanza.
Finder get _cuerpo => find.text('Si sigue sin verse, cerrá la app y abrila otra vez.');

/// Lo que se ve del aviso: la ventana por la que la tarjeta se desliza cuando no entra entera (un
/// mapa chico, el texto grande). Si entra, mide lo mismo que la tarjeta.
Finder get _ventanaDelAviso =>
    find.ancestor(of: _aviso, matching: find.byType(SingleChildScrollView)).first;
Finder get _textoCargando => find.text('Cargando el mapa…');
Finder get _reintentar => find.widgetWithText(FilledButton, 'Reintentar');

bool _habilitado(WidgetTester tester) => tester.widget<FilledButton>(_reintentar).onPressed != null;

/// Una vista que avisa de su carga lo que el test le pide.
class _VistaGuionada {
  EventosVistaMapa? _eventos;

  /// Cuántas veces `MapaBase` le pidió que pruebe de nuevo.
  var reintentos = 0;

  /// Lo que avisa cuando le piden reintentar; `null`: no contesta nada.
  CargaVistaMapa? alReintentar = CargaVistaMapa.dibujando;

  /// Lo que avisa apenas se arma, en `initState` (en medio del build, como la de MapLibre con sus
  /// recursos); `null`: nada.
  CargaVistaMapa? alArmarse;

  /// Los toques que le llegaron a la vista.
  var toques = 0;

  Widget construir(BuildContext context, ConfigVistaMapa config, EventosVistaMapa eventos) {
    _eventos = eventos;
    return _Lienzo(vista: this, fondo: config.fondo);
  }

  void avisar(CargaVistaMapa estado) => _eventos!.carga(estado, reintentar: _reintentar);

  void _reintentar() {
    reintentos++;
    final respuesta = alReintentar;
    if (respuesta != null) avisar(respuesta);
  }

  Override get override => constructorVistaMapaProvider.overrideWithValue(construir);
}

class _Lienzo extends StatefulWidget {
  const _Lienzo({required this.vista, required this.fondo});

  final _VistaGuionada vista;
  final Color fondo;

  @override
  State<_Lienzo> createState() => _LienzoState();
}

class _LienzoState extends State<_Lienzo> {
  @override
  void initState() {
    super.initState();
    final estado = widget.vista.alArmarse;
    if (estado != null) widget.vista.avisar(estado);
  }

  @override
  Widget build(BuildContext context) {
    // La vista nativa no aporta nodos de accesibilidad de Flutter.
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.vista.toques++,
        child: SizedBox.expand(child: ColoredBox(color: widget.fondo)),
      ),
    );
  }
}

/// Un `MapaBase` de [ancho] × [alto] (o de toda la pantalla, sin medidas) con la vista de
/// [overrides].
Widget _app(
  List<Override> overrides, {
  double? ancho = 300,
  double? alto = 400,
  double textScale = 1,
  InteraccionMapa interaccion = const InteraccionMapa(),
  double reservaInferior = 0,
  Duration plazo = _plazo,
  EdgeInsets margenDelAviso = EdgeInsets.zero,
  ValueChanged<AvisoDeCargaMapa>? alCambiarAviso,
}) {
  final mapa = MapaBase(
    fuente: const FuenteMapa.sinTiles(),
    camaraInicial: _camara,
    interaccion: interaccion,
    reservaInferior: reservaInferior,
    margenDelAviso: margenDelAviso,
    alCambiarAviso: alCambiarAviso,
    plazoDeCarga: plazo,
  );
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: temaClaro(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ancho == null || alto == null
            ? mapa
            : Center(
                child: SizedBox(width: ancho, height: alto, child: mapa),
              ),
      ),
    ),
  );
}

/// Arma el mapa con [vista] y deja pasar el cuadro en que `MapaBase` anota lo que la vista avisó al
/// armarse.
Future<void> _montar(
  WidgetTester tester,
  _VistaGuionada vista, {
  double? ancho = 300,
  double? alto = 400,
  double textScale = 1,
  InteraccionMapa interaccion = const InteraccionMapa(),
  double reservaInferior = 0,
  Duration plazo = _plazo,
  EdgeInsets margenDelAviso = EdgeInsets.zero,
  ValueChanged<AvisoDeCargaMapa>? alCambiarAviso,
}) async {
  await tester.pumpWidget(
    _app(
      [vista.override],
      ancho: ancho,
      alto: alto,
      textScale: textScale,
      interaccion: interaccion,
      reservaInferior: reservaInferior,
      plazo: plazo,
      margenDelAviso: margenDelAviso,
      alCambiarAviso: alCambiarAviso,
    ),
  );
  await tester.pump();
}

/// La vista avisa [estado] (fuera de un build, como el mapa nativo) y se dibuja el cuadro.
Future<void> _avisar(WidgetTester tester, _VistaGuionada vista, CargaVistaMapa estado) async {
  vista.avisar(estado);
  await tester.pump();
}

void _pantalla(WidgetTester tester, Size medida) {
  tester.view.physicalSize = medida;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _esperarDentro(Rect adentro, Rect afuera, {required String que}) {
  expect(adentro.left, greaterThanOrEqualTo(afuera.left), reason: '$que: se sale por la izquierda');
  expect(adentro.right, lessThanOrEqualTo(afuera.right), reason: '$que: se sale por la derecha');
  expect(adentro.top, greaterThanOrEqualTo(afuera.top), reason: '$que: se sale por arriba');
  expect(adentro.bottom, lessThanOrEqualTo(afuera.bottom), reason: '$que: se sale por abajo');
}

void main() {
  group('MapaBase — la carga de la vista (#780)', () {
    testWidgets(
      'una vista que no avisa nada de su carga se da por lista: ni «Cargando el mapa…» ni '
      'aviso, pase el tiempo que pase',
      (tester) async {
        // La vista falsa de todos los tests de pantallas: no sabe de la carga.
        final fabrica = FabricaMapaFalsa();
        await tester.pumpWidget(_app([fabrica.override]));
        await tester.pump();
        await tester.pump(_plazo * 3);

        expect(fabrica.armada, isTrue);
        expect(_cargando, findsNothing);
        expect(_aviso, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    group('mientras la vista prepara', () {
      testWidgets('dice «Cargando el mapa…» desde el primer momento, aunque la vista lo avise '
          'mientras se arma, y el lector de pantalla lo anuncia', (tester) async {
        final semantica = tester.ensureSemantics();
        try {
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.preparando;
          await _montar(tester, vista);

          expect(tester.takeException(), isNull);
          expect(_cargando, findsOneWidget);
          expect(_textoCargando, findsOneWidget);
          expect(
            find.descendant(of: _cargando, matching: find.byType(CircularProgressIndicator)),
            findsOneWidget,
          );
          expect(_aviso, findsNothing);
          expect(
            tester.getSemantics(find.bySemanticsLabel('Cargando el mapa…')),
            isSemantics(label: 'Cargando el mapa…', isLiveRegion: true),
          );
        } finally {
          semantica.dispose();
        }
      });

      testWidgets('el cartel no tapa los toques: el mapa de abajo sigue respondiendo', (
        tester,
      ) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.preparando;
        await _montar(tester, vista);

        await tester.tapAt(tester.getCenter(_cargando));
        await tester.pump();

        expect(vista.toques, 1);
      });

      testWidgets('si la preparación no termina nunca, al plazo sale el aviso: «Cargando el mapa…» '
          'no queda para siempre', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.preparando;
        await _montar(tester, vista);

        await tester.pump(_plazo - _unMomento);
        expect(_cargando, findsOneWidget);
        expect(_aviso, findsNothing);

        await tester.pump(_unMomento * 2);
        expect(_cargando, findsNothing);
        expect(_aviso, findsOneWidget);
      });

      testWidgets('cuando termina y el mapa nativo dibuja, no queda nada encima', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.preparando;
        await _montar(tester, vista);

        await _avisar(tester, vista, CargaVistaMapa.dibujando);
        // Ya se venía diciendo: se sigue diciendo mientras el mapa nativo dibuja.
        expect(_cargando, findsOneWidget);

        await _avisar(tester, vista, CargaVistaMapa.lista);
        expect(_cargando, findsNothing);
        expect(_aviso, findsNothing);

        await tester.pump(_plazo * 2);
        expect(_aviso, findsNothing);
      });
    });

    group('si la vista no pudo preparar', () {
      testWidgets('sale «No pudimos mostrar el mapa» con «Reintentar», y nada cargando', (
        tester,
      ) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
        await _montar(tester, vista);

        expect(tester.takeException(), isNull);
        expect(_aviso, findsOneWidget);
        expect(_titulo, findsOneWidget);
        expect(_reintentar, findsOneWidget);
        expect(_habilitado(tester), isTrue);
        expect(_cargando, findsNothing);
      });

      testWidgets('«Reintentar» le pide a la vista que pruebe de nuevo y dice «Cargando el mapa…»; '
          'si vuelve a fallar, el aviso vuelve con el botón habilitado y nada cargando', (
        tester,
      ) async {
        final vista = _VistaGuionada()
          ..alArmarse = CargaVistaMapa.falloAlPreparar
          ..alReintentar = CargaVistaMapa.preparando;
        await _montar(tester, vista);

        await tester.tap(_reintentar);
        await tester.pump();

        expect(vista.reintentos, 1);
        expect(_aviso, findsNothing);
        expect(_cargando, findsOneWidget);

        await _avisar(tester, vista, CargaVistaMapa.falloAlPreparar);

        expect(_aviso, findsOneWidget);
        expect(_habilitado(tester), isTrue);
        expect(_cargando, findsNothing);

        // Y se puede volver a probar las veces que haga falta.
        await tester.tap(_reintentar);
        await tester.pump();
        expect(vista.reintentos, 2);
        expect(_cargando, findsOneWidget);

        await _avisar(tester, vista, CargaVistaMapa.falloAlPreparar);
        // El reloj del intento que falló no sigue corriendo por detrás.
        await tester.pump(_plazo * 2);
        expect(_aviso, findsOneWidget);
        expect(_habilitado(tester), isTrue);
        expect(_cargando, findsNothing);
        expect(vista.reintentos, 2);
      });

      testWidgets('un doble toque en «Reintentar» es un solo reintento', (tester) async {
        final vista = _VistaGuionada()
          ..alArmarse = CargaVistaMapa.falloAlPreparar
          ..alReintentar = null;
        await _montar(tester, vista);

        await tester.tap(_reintentar);
        await tester.tap(_reintentar, warnIfMissed: false);
        await tester.pump();

        expect(vista.reintentos, 1);
        expect(_cargando, findsOneWidget);
      });

      testWidgets('un reintento que la vista no contesta tampoco queda cargando para siempre: al '
          'plazo vuelve el aviso', (tester) async {
        final vista = _VistaGuionada()
          ..alArmarse = CargaVistaMapa.falloAlPreparar
          ..alReintentar = null;
        await _montar(tester, vista);

        await tester.tap(_reintentar);
        await tester.pump();
        await tester.pump(_plazo - _unMomento);
        expect(_cargando, findsOneWidget);

        await tester.pump(_unMomento * 2);
        expect(_cargando, findsNothing);
        expect(_aviso, findsOneWidget);
        expect(_habilitado(tester), isTrue);
      });
    });

    group('si el mapa nativo no avisa que cargó el estilo', () {
      testWidgets('el que dibuja enseguida no muestra nada: ni «Cargando el mapa…» ni aviso', (
        tester,
      ) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
        await _montar(tester, vista);
        expect(_cargando, findsNothing);

        await tester.pump(const Duration(milliseconds: 400));
        expect(_cargando, findsNothing);

        await _avisar(tester, vista, CargaVistaMapa.lista);
        await tester.pump(_plazo * 2);

        expect(_cargando, findsNothing);
        expect(_aviso, findsNothing);
      });

      testWidgets(
        'si tarda dice «Cargando el mapa…», y vencido el plazo, el aviso con «Reintentar»',
        (tester) async {
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
          await _montar(tester, vista);

          await tester.pump(_demora - _unMomento);
          expect(_cargando, findsNothing);
          await tester.pump(_unMomento * 2);
          expect(_cargando, findsOneWidget);
          expect(_aviso, findsNothing);

          await tester.pump(_plazo - _demora - _unMomento * 2);
          expect(_cargando, findsOneWidget);
          expect(_aviso, findsNothing);

          await tester.pump(_unMomento * 2);
          expect(_cargando, findsNothing);
          expect(_aviso, findsOneWidget);
          expect(_titulo, findsOneWidget);
          expect(_habilitado(tester), isTrue);
        },
      );

      testWidgets('el estilo que carga justo después del plazo quita el aviso solo', (
        tester,
      ) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
        await _montar(tester, vista);
        await tester.pump(_plazo);
        expect(_aviso, findsOneWidget);

        await tester.pump(_unMomento);
        await _avisar(tester, vista, CargaVistaMapa.lista);

        expect(_aviso, findsNothing);
        expect(_cargando, findsNothing);
        await tester.pump(_plazo * 2);
        expect(_aviso, findsNothing);
      });

      testWidgets(
        '«Reintentar» le pide a la vista otro mapa y dice «Cargando el mapa…» enseguida; si '
        'tampoco carga, al plazo vuelve el aviso con el botón habilitado; y cuando carga, se va',
        (tester) async {
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
          await _montar(tester, vista);
          await tester.pump(_plazo);

          await tester.tap(_reintentar);
          await tester.pump();

          expect(vista.reintentos, 1);
          expect(_aviso, findsNothing);
          expect(_cargando, findsOneWidget, reason: 'sin la demora de un mapa que recién se abre');

          await tester.pump(_plazo);
          expect(_cargando, findsNothing);
          expect(_aviso, findsOneWidget);
          expect(_habilitado(tester), isTrue);

          await tester.tap(_reintentar);
          await tester.pump();
          expect(vista.reintentos, 2);
          await _avisar(tester, vista, CargaVistaMapa.lista);

          expect(_aviso, findsNothing);
          expect(_cargando, findsNothing);
          await tester.pump(_plazo * 2);
          expect(_aviso, findsNothing);
        },
      );

      testWidgets('un doble toque en «Reintentar» arma un solo mapa', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
        await _montar(tester, vista);
        await tester.pump(_plazo);

        await tester.tap(_reintentar);
        await tester.tap(_reintentar, warnIfMissed: false);
        await tester.pump();

        expect(vista.reintentos, 1);
      });

      testWidgets('un estilo nuevo con el aviso puesto vuelve a esperar, diciendo «Cargando el '
          'mapa…»', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
        await _montar(tester, vista);
        await tester.pump(_plazo);
        expect(_aviso, findsOneWidget);

        // Cambió la fuente del mapa (terminó la descarga, volvió la señal): la vista arma otro estilo.
        await _avisar(tester, vista, CargaVistaMapa.dibujando);
        expect(_aviso, findsNothing);
        expect(_cargando, findsOneWidget);

        await tester.pump(_plazo);
        expect(_aviso, findsOneWidget);
        expect(_cargando, findsNothing);
      });

      testWidgets('el plazo es el que recibe el mapa', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.dibujando;
        await _montar(tester, vista, plazo: const Duration(seconds: 3));

        await tester.pump(const Duration(seconds: 3) - _unMomento);
        expect(_aviso, findsNothing);
        await tester.pump(_unMomento * 2);
        expect(_aviso, findsOneWidget);
      });
    });

    group('al desmontar', () {
      for (final (nombre, estado) in [
        ('preparando', CargaVistaMapa.preparando),
        ('esperando al mapa nativo', CargaVistaMapa.dibujando),
      ]) {
        testWidgets('$nombre, con el reloj corriendo: no quedan timers ni lanza, y un aviso tardío '
            'de la vista no rompe', (tester) async {
          final vista = _VistaGuionada()..alArmarse = estado;
          await _montar(tester, vista);
          await tester.pump(const Duration(seconds: 1));

          await tester.pumpWidget(const SizedBox());
          vista
            ..avisar(CargaVistaMapa.lista)
            ..avisar(CargaVistaMapa.falloAlPreparar);
          await tester.pump(_plazo * 2);

          // Un timer vivo haría fallar el test al terminar («A Timer is still pending»).
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('en medio de un reintento: no quedan timers ni lanza', (tester) async {
        final vista = _VistaGuionada()
          ..alArmarse = CargaVistaMapa.falloAlPreparar
          ..alReintentar = null;
        await _montar(tester, vista);
        await tester.tap(_reintentar);
        await tester.pump();

        await tester.pumpWidget(const SizedBox());
        await tester.pump(_plazo * 2);

        expect(tester.takeException(), isNull);
      });
    });

    group('medidas', () {
      for (final medida in const [Size(320, 568), Size(360, 640)]) {
        testWidgets('con el texto al 200 % el aviso y «Cargando el mapa…» entran en '
            '${medida.width.toInt()} × ${medida.height.toInt()} sin desborde, y «Reintentar» mide 48 '
            'o más', (tester) async {
          _pantalla(tester, medida);
          final pantalla = Offset.zero & medida;
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
          await _montar(tester, vista, ancho: null, alto: null, textScale: 2);

          expect(tester.takeException(), isNull);
          // Con el cuerpo, en la pantalla más chica la tarjeta puede no entrar entera: se desliza.
          // Lo que se ve no se sale de la pantalla, arranca por el título y nada queda fuera de
          // alcance: el cuerpo está y «Reintentar» se alcanza deslizando.
          final ventana = tester.getRect(_ventanaDelAviso);
          _esperarDentro(ventana, pantalla, que: 'el aviso');
          _esperarDentro(tester.getRect(_titulo), ventana, que: 'el título');
          expect(_cuerpo, findsOneWidget);
          await tester.ensureVisible(_reintentar);
          await tester.pump();
          expect(tester.takeException(), isNull);
          final tarjeta = tester.getRect(_aviso);
          final boton = tester.getRect(_reintentar);
          _esperarDentro(boton, tarjeta, que: '«Reintentar»');
          _esperarDentro(boton, ventana, que: '«Reintentar», deslizando');
          expect(boton.height, greaterThanOrEqualTo(48));
          expect(boton.width, greaterThanOrEqualTo(48));
          _esperarDentro(
            tester.getRect(find.descendant(of: _reintentar, matching: find.text('Reintentar'))),
            boton,
            que: 'el texto de «Reintentar»',
          );

          await _avisar(tester, vista, CargaVistaMapa.preparando);

          expect(tester.takeException(), isNull);
          final cartel = tester.getRect(_cargando);
          _esperarDentro(cartel, pantalla, que: '«Cargando el mapa…»');
          _esperarDentro(tester.getRect(_textoCargando), cartel, que: 'el texto de «Cargando»');
        });
      }

      // La tarjeta no siempre entra en 150 de alto (según el ancho, el título ocupa uno, dos o tres
      // renglones): lo que no entra se desliza dentro del mapa, sin salirse de él.
      for (final escala in const [1.0, 2.0]) {
        testWidgets(
          'en un mapa chico y sin gestos (la vista previa de 150 de alto de los duplicados), '
          'con el texto al ${(escala * 100).toInt()} %, el aviso no se sale del mapa ni desborda, y '
          '«Reintentar» responde aunque a la vista no le llegue ningún toque',
          (tester) async {
            final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
            await _montar(
              tester,
              vista,
              alto: 150,
              textScale: escala,
              interaccion: InteraccionMapa.ninguna,
            );

            expect(tester.takeException(), isNull);
            final mapa = tester.getRect(find.byType(MapaBase));
            final aLaVista = tester.getRect(
              find.ancestor(of: _aviso, matching: find.byType(SingleChildScrollView)),
            );
            _esperarDentro(aLaVista, mapa, que: 'lo que se ve del aviso');

            // El mapa sin gestos no recibe toques…
            await tester.tapAt(mapa.topLeft + const Offset(4, 4));
            expect(vista.toques, 0);

            // …y el botón del aviso sí, deslizando hasta él si hace falta.
            await tester.ensureVisible(_reintentar);
            await tester.pump();
            final boton = tester.getRect(_reintentar);
            _esperarDentro(boton, mapa, que: '«Reintentar»');
            expect(boton.height, greaterThanOrEqualTo(48));

            await tester.tap(_reintentar);
            await tester.pump();
            expect(vista.reintentos, 1);
            expect(tester.takeException(), isNull);
          },
        );
      }

      testWidgets('con la hoja tapando la mitad de abajo, el aviso y «Cargando el mapa…» quedan en '
          'lo que se ve', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
        await _montar(tester, vista, reservaInferior: 200);

        final mapa = tester.getRect(find.byType(MapaBase));
        final libre = Rect.fromLTRB(mapa.left, mapa.top, mapa.right, mapa.bottom - 200);
        // Lo que se ve del aviso queda arriba de la hoja; si la tarjeta no entra entera en ese
        // espacio se desliza, y «Reintentar» se alcanza sin quedar debajo de la hoja.
        _esperarDentro(tester.getRect(_ventanaDelAviso), libre, que: 'el aviso');
        await tester.ensureVisible(_reintentar);
        await tester.pump();
        _esperarDentro(tester.getRect(_reintentar), libre, que: '«Reintentar»');

        await _avisar(tester, vista, CargaVistaMapa.preparando);
        _esperarDentro(tester.getRect(_cargando), libre, que: '«Cargando el mapa…»');
      });

      testWidgets('una hoja más alta que el mapa no rompe el dibujo', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
        await _montar(tester, vista, reservaInferior: 900);

        expect(tester.takeException(), isNull);
      });
    });

    group('el aviso no se pisa con lo que la pantalla pone encima (#789)', () {
      testWidgets('cuenta cada cambio del aviso una sola vez, en el orden en que se ve', (
        tester,
      ) async {
        final vista = _VistaGuionada();
        final avisos = <AvisoDeCargaMapa>[];
        await _montar(tester, vista, alCambiarAviso: avisos.add);
        expect(avisos, isEmpty);

        await _avisar(tester, vista, CargaVistaMapa.preparando);
        expect(avisos, [AvisoDeCargaMapa.cargando]);

        // Otro cuadro con el mismo aviso no lo cuenta de nuevo.
        await tester.pump(const Duration(milliseconds: 10));
        expect(avisos, [AvisoDeCargaMapa.cargando]);

        await _avisar(tester, vista, CargaVistaMapa.falloAlPreparar);
        expect(avisos, [AvisoDeCargaMapa.cargando, AvisoDeCargaMapa.noSeDibuja]);

        // «Reintentar»: vuelve a «Cargando el mapa…» y, cuando carga, no queda aviso.
        await tester.tap(_reintentar);
        await tester.pump();
        expect(avisos.last, AvisoDeCargaMapa.cargando);
        await _avisar(tester, vista, CargaVistaMapa.lista);
        expect(avisos.last, AvisoDeCargaMapa.ninguno);
        expect(avisos.where((a) => a == AvisoDeCargaMapa.noSeDibuja), hasLength(1));
      });

      testWidgets('un mapa que dibuja enseguida no cuenta ningún aviso', (tester) async {
        final vista = _VistaGuionada();
        final avisos = <AvisoDeCargaMapa>[];
        await _montar(tester, vista, alCambiarAviso: avisos.add);

        await _avisar(tester, vista, CargaVistaMapa.dibujando);
        await _avisar(tester, vista, CargaVistaMapa.lista);
        await tester.pump(_plazo);

        expect(avisos, isEmpty);
      });

      testWidgets('el aviso tardío que se va solo (el estilo carga después del plazo) también se '
          'cuenta', (tester) async {
        final vista = _VistaGuionada();
        final avisos = <AvisoDeCargaMapa>[];
        await _montar(tester, vista, alCambiarAviso: avisos.add);

        await _avisar(tester, vista, CargaVistaMapa.dibujando);
        await tester.pump(_plazo + _unMomento);
        expect(avisos.last, AvisoDeCargaMapa.noSeDibuja);
        await _avisar(tester, vista, CargaVistaMapa.lista);

        expect(avisos.last, AvisoDeCargaMapa.ninguno);
      });

      testWidgets(
        'el margen de la pantalla (arriba un aviso fijo, abajo botones) deja al aviso en lo '
        'que queda libre, a 200 % y todo',
        (tester) async {
          _pantalla(tester, const Size(360, 640));
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
          await _montar(
            tester,
            vista,
            ancho: null,
            alto: null,
            textScale: 2,
            reservaInferior: 200,
            margenDelAviso: const EdgeInsets.only(top: 120, bottom: 90),
          );

          expect(tester.takeException(), isNull);
          const libre = Rect.fromLTRB(0, 120, 360, 640 - 200 - 90);
          _esperarDentro(tester.getRect(_ventanaDelAviso), libre, que: 'el aviso');
          await tester.ensureVisible(_reintentar);
          await tester.pump();
          _esperarDentro(tester.getRect(_reintentar), libre, que: '«Reintentar»');
          expect(tester.getRect(_reintentar).height, greaterThanOrEqualTo(48));

          await _avisar(tester, vista, CargaVistaMapa.preparando);
          _esperarDentro(tester.getRect(_cargando), libre, que: '«Cargando el mapa…»');
        },
      );

      testWidgets(
        'si el margen y la hoja no dejan ni un renglón, el aviso se ve igual: se ignora el '
        'margen y no rompe',
        (tester) async {
          _pantalla(tester, const Size(360, 640));
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
          await _montar(
            tester,
            vista,
            ancho: null,
            alto: null,
            reservaInferior: 300,
            margenDelAviso: const EdgeInsets.only(top: 200, bottom: 200),
          );

          expect(tester.takeException(), isNull);
          const libre = Rect.fromLTRB(0, 0, 360, 640 - 300);
          _esperarDentro(tester.getRect(_ventanaDelAviso), libre, que: 'el aviso');
          expect(_reintentar, findsOneWidget);
        },
      );

      testWidgets(
        'en un mapa de 150 de alto, la tarjeta es el título y «Reintentar», sin el cuerpo; '
        'con más lugar vuelve el cuerpo',
        (tester) async {
          final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
          await _montar(tester, vista, alto: 150, interaccion: InteraccionMapa.ninguna);

          expect(_titulo, findsOneWidget);
          expect(_reintentar, findsOneWidget);
          expect(_cuerpo, findsNothing);
          final mapa = tester.getRect(find.byType(MapaBase));
          _esperarDentro(tester.getRect(_ventanaDelAviso), mapa, que: 'lo que se ve del aviso');

          await tester.pumpWidget(const SizedBox());
          final otra = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
          await _montar(tester, otra, alto: 400);
          expect(_cuerpo, findsOneWidget);
        },
      );

      testWidgets('la tarjeta compacta de 150 de alto, con el texto al 200 %, no desborda y '
          '«Reintentar» se alcanza', (tester) async {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
        await _montar(
          tester,
          vista,
          alto: 150,
          textScale: 2,
          interaccion: InteraccionMapa.ninguna,
          margenDelAviso: const EdgeInsets.only(bottom: 40),
        );

        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_reintentar);
        await tester.pump();
        await tester.tap(_reintentar);
        await tester.pump();
        expect(vista.reintentos, 1);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('cumple las guías de accesibilidad con el aviso y con «Cargando el mapa…»: área de '
        'toque (Android e iOS), botón con nombre y contraste', (tester) async {
      final semantica = tester.ensureSemantics();
      try {
        final vista = _VistaGuionada()..alArmarse = CargaVistaMapa.falloAlPreparar;
        await _montar(tester, vista, ancho: null, alto: null);

        expect(
          tester.getSemantics(_reintentar),
          isSemantics(label: 'Reintentar', isButton: true, isEnabled: true, hasTapAction: true),
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));

        await _avisar(tester, vista, CargaVistaMapa.preparando);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semantica.dispose();
      }
    });
  });

  // La vista de MapLibre de verdad (la que arma `constructorVistaMapaProvider` sin reemplazar), en lo
  // que se puede armar sin el mapa nativo: mientras sus recursos no están, dibuja solo el color liso.
  group('VistaMapLibre — la preparación de los recursos (#780)', () {
    testWidgets('mientras los prepara, el mapa dice «Cargando el mapa…»', (tester) async {
      final nunca = Completer<RecursosMapa>();
      await tester.pumpWidget(_app([recursosMapaProvider.overrideWith((ref) => nunca.future)]));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(_cargando, findsOneWidget);
      expect(_aviso, findsNothing);
    });

    testWidgets('si no puede prepararlos sale el aviso; «Reintentar» los prepara de nuevo, y si '
        'vuelve a fallar el aviso sigue con el botón habilitado y nada cargando', (tester) async {
      var preparaciones = 0;
      await tester.pumpWidget(
        _app([
          recursosMapaProvider.overrideWith((ref) async {
            preparaciones++;
            throw StateError('no se pudo leer el estilo');
          }),
        ]),
      );
      await tester.pump();
      await tester.pump();

      expect(preparaciones, 1);
      expect(_aviso, findsOneWidget);
      expect(_cargando, findsNothing);

      // No reintenta sola.
      await tester.pump(_plazo * 2);
      expect(preparaciones, 1);
      expect(_aviso, findsOneWidget);

      await tester.tap(_reintentar);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(preparaciones, 2);
      expect(_aviso, findsOneWidget);
      expect(_habilitado(tester), isTrue);
      expect(_cargando, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un doble toque en «Reintentar» los prepara una sola vez más', (tester) async {
      var preparaciones = 0;
      final respuestas = <Completer<RecursosMapa>>[];
      await tester.pumpWidget(
        _app([
          recursosMapaProvider.overrideWith((ref) {
            preparaciones++;
            final respuesta = Completer<RecursosMapa>();
            respuestas.add(respuesta);
            return respuesta.future;
          }),
        ]),
      );
      await tester.pump();
      respuestas.last.completeError(StateError('no se pudo leer el estilo'));
      await tester.pump();
      await tester.pump();
      expect(_aviso, findsOneWidget);

      await tester.tap(_reintentar);
      await tester.tap(_reintentar, warnIfMissed: false);
      await tester.pump();
      await tester.pump();

      expect(preparaciones, 2);
      // Mientras prepara de nuevo lo dice, sin el aviso.
      expect(_cargando, findsOneWidget);
      expect(_aviso, findsNothing);

      respuestas.last.completeError(StateError('no se pudo leer el estilo'));
      await tester.pump();
      await tester.pump();
      expect(_aviso, findsOneWidget);
      expect(_cargando, findsNothing);
    });
  });
}
