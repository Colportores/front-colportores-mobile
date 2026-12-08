// El logo y el símbolo de la marca (#795): la versión sale del tema, sin deformar, con su nombre para
// el lector de pantalla, sin parpadeo al cambiar de tema y sin romper la pantalla si falta la imagen.
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _oscuro() {
  final claro = temaClaro();
  return claro.copyWith(colorScheme: claro.colorScheme.copyWith(brightness: Brightness.dark));
}

Widget _app(Widget hijo, {ThemeData? tema, double escala = 1, AssetBundle? bundle}) {
  final app = MaterialApp(
    theme: tema ?? temaClaro(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
      child: child!,
    ),
    home: Scaffold(body: Center(child: hijo)),
  );
  return bundle == null ? app : DefaultAssetBundle(bundle: bundle, child: app);
}

String _asset(WidgetTester tester) =>
    (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName;

/// Un bundle que no encuentra ninguna imagen: la marca no se carga.
class _BundleSinImagenes extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => Future<ByteData>.error(FlutterError('sin $key'));
}

void main() {
  group('LogoColportores', () {
    testWidgets('dado un tema claro, cuando se pinta, entonces usa la versión para fondo claro', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const LogoColportores()));
      expect(_asset(tester), AssetsDeMarca.logoClaro);
    });

    testWidgets('dado un tema oscuro, cuando se pinta, entonces usa la versión para fondo oscuro', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const LogoColportores(), tema: _oscuro()));
      expect(_asset(tester), AssetsDeMarca.logoOscuro);
    });

    testWidgets('cambia de versión solo cuando cambia el tema, sin hueco entre una y otra', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const LogoColportores()));
      expect(_asset(tester), AssetsDeMarca.logoClaro);
      final antes = tester.getSize(find.byType(LogoColportores));

      await tester.pumpWidget(_app(const LogoColportores(), tema: _oscuro()));
      await tester.pumpAndSettle(); // el tema se anima 200 ms
      expect(_asset(tester), AssetsDeMarca.logoOscuro);
      // La versión anterior se queda hasta que la nueva está lista, y el lugar no cambia de tamaño.
      expect(tester.widget<Image>(find.byType(Image)).gaplessPlayback, isTrue);
      expect(tester.getSize(find.byType(LogoColportores)), antes);

      await tester.pumpWidget(_app(const LogoColportores()));
      await tester.pumpAndSettle();
      expect(_asset(tester), AssetsDeMarca.logoClaro);
    });

    testWidgets('no se deforma: el ancho sale de su proporción para cualquier alto', (
      tester,
    ) async {
      for (final alto in [24.0, 36.0, 60.0]) {
        await tester.pumpWidget(_app(LogoColportores(alto: alto)));
        final tam = tester.getSize(find.byType(LogoColportores));
        expect(tam.height, alto);
        expect(tam.width / tam.height, closeTo(ReglasDeMarca.proporcionDelLogo, 0.001));
        expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
      }
    });

    testWidgets('con el texto al 200 % mide lo mismo: el logo no es texto', (tester) async {
      await tester.pumpWidget(_app(const LogoColportores()));
      final normal = tester.getSize(find.byType(LogoColportores));
      await tester.pumpWidget(_app(const LogoColportores(), escala: 2));
      expect(tester.getSize(find.byType(LogoColportores)), normal);
    });

    testWidgets('en 320 dp de ancho entra entero, aun con el texto al 200 %', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const LogoColportores(), escala: 2));
      expect(tester.takeException(), isNull);
      final caja = tester.getRect(find.byType(LogoColportores));
      expect(caja.left, greaterThanOrEqualTo(ReglasDeMarca.zonaDeRespetoDelLogo(36)));
      expect(caja.right, lessThanOrEqualTo(320 - ReglasDeMarca.zonaDeRespetoDelLogo(36)));
    });

    testWidgets('el lector de pantalla lo lee como imagen con el nombre de la marca', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await tester.pumpWidget(_app(const LogoColportores()));
      expect(
        tester.getSemantics(find.byType(LogoColportores)),
        isSemantics(label: 'Colportores', isImage: true),
      );
      // Un solo nodo: la imagen de adentro no suma un segundo anuncio.
      expect(find.bySemanticsLabel('Colportores'), findsOneWidget);
      semantica.dispose();
    });

    test('no baja de 24 de alto (manual de marca §7)', () {
      expect(() => LogoColportores(alto: 20), throwsAssertionError);
      expect(() => SimboloColportores(lado: 20), throwsAssertionError);
    });

    testWidgets('si la imagen no carga, la pantalla no se rompe y el lugar sigue reservado', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const LogoColportores(), bundle: _BundleSinImagenes()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(LogoColportores)).height, 36);
    });
  });

  group('SimboloColportores', () {
    testWidgets('elige la versión según el tema y se pinta cuadrado', (tester) async {
      await tester.pumpWidget(_app(const SimboloColportores()));
      expect(_asset(tester), AssetsDeMarca.simboloClaro);
      expect(tester.getSize(find.byType(SimboloColportores)), const Size(96, 96));

      await tester.pumpWidget(_app(const SimboloColportores(), tema: _oscuro()));
      await tester.pumpAndSettle();
      expect(_asset(tester), AssetsDeMarca.simboloOscuro);
    });
  });

  group('ReglasDeMarca', () {
    test('la zona de respeto del logo es 1x (la altura de la «x») y la del símbolo, un cuarto', () {
      expect(ReglasDeMarca.zonaDeRespetoDelLogo(24), closeTo(10.6, 0.001));
      expect(ReglasDeMarca.zonaDeRespetoDelSimbolo(96), 24);
    });
  });

  group('PrecargaDeMarca', () {
    testWidgets('deja las cuatro piezas en la caché de imágenes, antes del primer cuadro', (
      tester,
    ) async {
      PaintingBinding.instance.imageCache.clear();
      await tester.runAsync(PrecargaDeMarca.cargar);
      for (final asset in AssetsDeMarca.todos) {
        final clave = await AssetImage(asset).obtainKey(ImageConfiguration.empty);
        expect(
          PaintingBinding.instance.imageCache.containsKey(clave),
          isTrue,
          reason: '$asset quedó cargado',
        );
      }
    });

    testWidgets('con la imagen ya cargada, el primer cuadro la trae sin esperar', (tester) async {
      PaintingBinding.instance.imageCache.clear();
      await tester.runAsync(PrecargaDeMarca.cargar);
      await tester.pumpWidget(_app(const SimboloColportores()));
      // Ya hay un cuadro con la imagen decodificada, sin ningún `pump` más.
      expect(find.byWidgetPredicate((w) => w is RawImage && w.image != null), findsOneWidget);
    });

    test('nunca lanza ni espera de más: con un tope mínimo vuelve igual', () async {
      await PrecargaDeMarca.cargar(limite: Duration.zero);
    });
  });
}
