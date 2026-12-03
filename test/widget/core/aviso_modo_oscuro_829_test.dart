// El aviso «Modo oscuro en desarrollo» (#829): aparece solo con el tema oscuro, empuja el contenido
// sin taparlo, se cierra con la ✕ (un toque o dos) y no se pierde nada de la pantalla al cambiar de
// modo con la app abierta.
import 'dart:async';

import 'package:colportores_mobile/core/arranque/arranque_de_la_app.dart';
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/aviso_modo_oscuro.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _aviso = Key('aviso_modo_oscuro');
const _cerrar = Key('aviso_modo_oscuro_cerrar');
const _frase = 'Modo oscuro en desarrollo: algunas partes pueden no verse como corresponde.';

/// Una pantalla con un campo de texto (para ver que no se pierde lo escrito) y un botón al borde de
/// arriba, el que un aviso mal puesto taparía.
class _Pantalla extends StatefulWidget {
  const _Pantalla();

  @override
  State<_Pantalla> createState() => _PantallaState();
}

class _PantallaState extends State<_Pantalla> {
  var toques = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hoy'),
        actions: [
          IconButton(
            key: const Key('boton_de_arriba'),
            tooltip: 'Acción de arriba',
            onPressed: () => setState(() => toques++),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          const TextField(key: Key('campo')),
          Text('toques: $toques', key: const Key('toques')),
        ],
      ),
    );
  }
}

Widget _app({ThemeMode modo = ThemeMode.system, double escala = 1}) {
  return MaterialApp(
    theme: temaClaro(),
    darkTheme: temaOscuro(),
    themeMode: modo,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
      child: AvisoModoOscuroHost(child: child!),
    ),
    home: const _Pantalla(),
  );
}

/// El modo del teléfono (el del sistema, el que sigue la app).
void _telefono(WidgetTester tester, Brightness modo) {
  tester.platformDispatcher.platformBrightnessTestValue = modo;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

Future<void> _tamano(WidgetTester tester, Size tamano) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'dado el teléfono en modo oscuro, cuando abre la app, entonces ve el aviso con la frase',
    (tester) async {
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app());
      expect(find.byKey(_aviso), findsOneWidget);
      expect(find.text(_frase), findsOneWidget);
      expect(Theme.of(tester.element(find.byType(Scaffold))).brightness, Brightness.dark);
    },
  );

  testWidgets('dado el teléfono en modo claro, cuando abre la app, entonces no hay aviso', (
    tester,
  ) async {
    _telefono(tester, Brightness.light);
    await tester.pumpWidget(_app());
    expect(find.byKey(_aviso), findsNothing);
    expect(find.text(_frase), findsNothing);
    expect(Theme.of(tester.element(find.byType(Scaffold))).brightness, Brightness.light);
  });

  testWidgets('dado el aviso arriba, cuando se ve la pantalla, entonces la empuja y no tapa nada', (
    tester,
  ) async {
    await _tamano(tester, const Size(390, 844));
    _telefono(tester, Brightness.dark);
    await tester.pumpWidget(_app());
    final aviso = tester.getRect(find.byKey(_aviso));
    final barra = tester.getRect(find.byType(AppBar));
    expect(aviso.top, 0);
    // La barra de la pantalla empieza donde termina el aviso: ningún botón queda debajo de él.
    expect(barra.top, greaterThanOrEqualTo(aviso.bottom));
    expect(
      tester.getRect(find.byKey(const Key('boton_de_arriba'))).top,
      greaterThanOrEqualTo(aviso.bottom),
    );

    // Y el botón de arriba sigue andando.
    await tester.tap(find.byKey(const Key('boton_de_arriba')));
    await tester.pump();
    expect(find.text('toques: 1'), findsOneWidget);
  });

  testWidgets('dado el aviso, cuando se toca la ✕, entonces se va y la pantalla sube', (
    tester,
  ) async {
    await _tamano(tester, const Size(390, 844));
    _telefono(tester, Brightness.dark);
    await tester.pumpWidget(_app());
    expect(tester.getTopLeft(find.byType(AppBar)).dy, greaterThan(0));

    await tester.tap(find.byKey(_cerrar));
    await tester.pump();
    expect(find.byKey(_aviso), findsNothing);
    expect(tester.getTopLeft(find.byType(AppBar)).dy, 0);
  });

  testWidgets('dado un doble toque en la ✕, cuando se cierra, entonces cierra una vez y no falla', (
    tester,
  ) async {
    _telefono(tester, Brightness.dark);
    await tester.pumpWidget(_app());
    await tester.tap(find.byKey(_cerrar));
    // El segundo toque cae en la pantalla de abajo (el aviso ya no está): no rompe nada.
    await tester.tap(find.byKey(_cerrar), warnIfMissed: false);
    await tester.pump();
    expect(find.byKey(_aviso), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text('toques: 0'), findsOneWidget);
  });

  testWidgets(
    'dado el aviso cerrado, cuando el teléfono pasa a claro y vuelve a oscuro, entonces no reaparece',
    (tester) async {
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app());
      await tester.tap(find.byKey(_cerrar));
      await tester.pump();

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(find.byKey(_aviso), findsNothing);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(find.byKey(_aviso), findsNothing);
    },
  );

  testWidgets(
    'dado lo escrito en un campo, cuando el modo cambia a claro y a oscuro, entonces no se pierde',
    (tester) async {
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app());
      await tester.enterText(find.byKey(const Key('campo')), 'Marta');
      await tester.tap(find.byKey(const Key('boton_de_arriba')));
      await tester.pump();

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(find.byKey(_aviso), findsNothing);
      expect(find.text('Marta'), findsOneWidget);
      expect(find.text('toques: 1'), findsOneWidget);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(find.byKey(_aviso), findsOneWidget);
      expect(find.text('Marta'), findsOneWidget);
      expect(find.text('toques: 1'), findsOneWidget);
    },
  );

  testWidgets(
    'dado texto al 200 % a 320 dp, cuando se ve el aviso, entonces no desborda y deja lugar',
    (tester) async {
      await _tamano(tester, const Size(320, 640));
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app(escala: 2));
      expect(tester.takeException(), isNull);
      final aviso = tester.getRect(find.byKey(_aviso));
      // Con la letra de prueba (Ahem, ancha) el aviso ocupa mucho; con la letra real queda en menos de
      // la mitad (`aviso_modo_oscuro_829_medidas_test.dart`). Acá: lo de abajo sigue a la vista.
      expect(aviso.bottom, lessThan(640));
      expect(tester.getRect(find.byType(Scaffold)).top, greaterThanOrEqualTo(aviso.bottom));
      // La ✕ se puede tocar: 48 como mínimo.
      final cerrar = tester.getSize(find.byKey(_cerrar));
      expect(cerrar.width, greaterThanOrEqualTo(48));
      expect(cerrar.height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(_cerrar));
      await tester.pump();
      expect(find.byKey(_aviso), findsNothing);
    },
  );

  testWidgets(
    'dado el lector de pantalla, cuando recorre el aviso, entonces lee la frase y nombra la ✕',
    (tester) async {
      final semantica = tester.ensureSemantics();
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app());
      expect(find.bySemanticsLabel(_frase), findsOneWidget);
      expect(find.bySemanticsLabel(TextosModoOscuro.cerrar), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(_cerrar)),
        isSemantics(isButton: true, hasTapAction: true, isEnabled: true),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantica.dispose();
    },
  );

  testWidgets(
    'dado `themeMode` fijo, cuando se pinta, entonces el aviso sigue al tema y no al teléfono',
    (tester) async {
      _telefono(tester, Brightness.dark);
      await tester.pumpWidget(_app(modo: ThemeMode.light));
      expect(find.byKey(_aviso), findsNothing);
      _telefono(tester, Brightness.light);
      await tester.pumpWidget(_app(modo: ThemeMode.dark));
      await tester.pumpAndSettle();
      expect(find.byKey(_aviso), findsOneWidget);
    },
  );

  group('arranque con el teléfono en modo oscuro', () {
    Widget arranque() => ArranqueDeLaApp(preparar: () => Completer<Widget>().future);

    testWidgets(
      'dado el modo oscuro, cuando arranca, entonces sale oscuro y con el símbolo para fondo oscuro',
      (tester) async {
        _telefono(tester, Brightness.dark);
        await tester.pumpWidget(arranque());
        final tema = Theme.of(tester.element(find.byType(Scaffold)));
        expect(tema.brightness, Brightness.dark);
        expect(tema.scaffoldBackgroundColor, const Color(0xFF0E1A2B));
        final imagen = tester.widget<Image>(
          find.descendant(of: find.byType(SimboloColportores), matching: find.byType(Image)),
        );
        expect((imagen.image as AssetImage).assetName, AssetsDeMarca.simboloOscuro);
        expect(find.text(TextosArranque.preparando), findsOneWidget);
      },
    );

    testWidgets(
      'dado el modo oscuro, cuando el arranque falla, entonces «No pudimos abrir la app» se lee y se reintenta',
      (tester) async {
        final semantica = tester.ensureSemantics();
        _telefono(tester, Brightness.dark);
        await tester.pumpWidget(
          ArranqueDeLaApp(
            preparar: () => Future<Widget>.error(const FallaDeArranque(PasoDeArranque.sesion)),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('arranque_falla_titulo')), findsOneWidget);
        expect(find.byKey(const Key('arranque_reintentar')), findsOneWidget);
        expect(Theme.of(tester.element(find.byType(Scaffold))).brightness, Brightness.dark);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );

    testWidgets(
      'dado el modo oscuro, cuando el arranque tarda, entonces el aviso de demora se lee contra el fondo oscuro',
      (tester) async {
        final semantica = tester.ensureSemantics();
        _telefono(tester, Brightness.dark);
        await tester.pumpWidget(
          ArranqueDeLaApp(
            avisoDeDemora: const Duration(seconds: 1),
            preparar: () => Completer<Widget>().future,
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(const Key('arranque_demora')), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );

    testWidgets('dado el modo claro, cuando arranca, entonces sigue crema', (tester) async {
      _telefono(tester, Brightness.light);
      await tester.pumpWidget(arranque());
      final tema = Theme.of(tester.element(find.byType(Scaffold)));
      expect(tema.brightness, Brightness.light);
      expect(tema.scaffoldBackgroundColor, const Color(0xFFFAFAF7));
    });
  });
}
