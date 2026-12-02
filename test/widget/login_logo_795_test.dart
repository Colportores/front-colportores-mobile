// El logo de la marca en el inicio de sesión (#795): arriba del formulario, a su tamaño y con su aire,
// en la versión del tema, y que siga ahí al ir a «Recuperar acceso» y volver.
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/ultimo_correo_repository_impl.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';

ThemeData _oscuro() {
  final claro = temaClaro();
  return claro.copyWith(colorScheme: claro.colorScheme.copyWith(brightness: Brightness.dark));
}

Future<void> _montar(WidgetTester tester, {ThemeData? tema, double escala = 1}) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
          authRemoteDataSourceProvider.overrideWithValue(
            AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': 'secreto123'}),
          ),
          authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
          ultimoCorreoRepositoryProvider.overrideWithValue(UltimoCorreoEnMemoria(null)),
        ],
        child: MaterialApp(
          theme: tema ?? temaClaro(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
            child: child!,
          ),
          home: const LoginPage(),
        ),
      ),
    );

final _logo = find.byKey(const Key('login_logo'));

String _asset(WidgetTester tester) =>
    (tester.widget<Image>(find.descendant(of: _logo, matching: find.byType(Image))).image
            as AssetImage)
        .assetName;

void main() {
  testWidgets(
    'dado el login, cuando abre, entonces muestra el logo de la marca y no la marca provisoria',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _montar(tester);
      await tester.pumpAndSettle();

      expect(_logo, findsOneWidget);
      expect(_asset(tester), AssetsDeMarca.logoClaro);
      expect(find.text('COLPORTAJE'), findsNothing);
      expect(tester.getSize(_logo).height, 36);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('con el tema oscuro usa el logo para fondo oscuro', (tester) async {
    await _montar(tester, tema: _oscuro());
    await tester.pumpAndSettle();
    expect(_asset(tester), AssetsDeMarca.logoOscuro);
  });

  testWidgets('deja su zona de respeto: 1x a la izquierda y arriba, y hasta el título', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _montar(tester);
    await tester.pumpAndSettle();

    final x = ReglasDeMarca.zonaDeRespetoDelLogo(36);
    final caja = tester.getRect(_logo);
    expect(caja.left, greaterThanOrEqualTo(x));
    expect(caja.top, greaterThanOrEqualTo(x));
    final titulo = tester.getRect(find.text('Iniciá tu jornada'));
    expect(titulo.top - caja.bottom, greaterThanOrEqualTo(x));
  });

  testWidgets('en 320 dp con el texto al 200 % el logo se ve entero y la pantalla no desborda', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _montar(tester, escala: 2);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getSize(_logo).height, 36);
    expect(tester.getRect(_logo).right, lessThanOrEqualTo(320));
  });

  testWidgets('al ir a «Recuperar acceso» y volver, el logo sigue en el login', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _montar(tester);
    await tester.pumpAndSettle();

    final recuperar = find.text('¿Olvidaste tu clave?');
    await tester.ensureVisible(recuperar);
    await tester.tap(recuperar);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(_logo, findsOneWidget);
    expect(_asset(tester), AssetsDeMarca.logoClaro);
  });
}
