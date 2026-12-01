// QA de #789 / PR #800 (vista 13, «Preparación de la base local cifrada»): «Abrir ajustes» en iOS.
//
// El diseño (13A·04 «Sin bloqueo de pantalla» y 13A·07 «Sin espacio») es de Android: en iOS la app no
// abre Ajustes y la decisión del 30/11 (issue #789) pide que el aviso diga dónde está el ajuste. La
// matriz: los dos estados × iPhone y Android × 360×640 y 412×915 × texto 1,0 y 2,0, con las cuatro
// guías de accesibilidad, sin desborde y con la acción principal al alcance.

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/dispositivo/abridor_ajustes_sistema.dart';
import 'package:colportores_mobile/core/dispositivo/abridor_enlace_externo.dart';
import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/inicio/presentation/pages/inicio_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/qa_ios_789_arnes.dart';

const _email = 'ana@example.com';
const _password = 'Secreto123';

late DbLocalRepositoryEnMemoria _db;
late _Ajustes _ajustes;

final class _Ajustes implements AbridorAjustesSistema {
  final llamadas = <String>[];

  @override
  Future<bool> abrirSeguridad() async {
    llamadas.add('seguridad');
    return true;
  }

  @override
  Future<bool> abrirAlmacenamiento() async {
    llamadas.add('almacenamiento');
    return true;
  }

  @override
  Future<bool> abrirFechaYHora() async => true;

  @override
  Future<bool> abrirRed() async {
    llamadas.add('red');
    return true;
  }
}

final class _Enlace implements AbridorEnlaceExterno {
  @override
  Future<bool> abrir(Uri enlace) async => true;
}

enum _Estado {
  sinBloqueo('13A·04 sin bloqueo de pantalla'),
  sinEspacio('13A·07 sin espacio');

  const _Estado(this.rotulo);

  final String rotulo;
}

Finder _k(String key) => find.byKey(Key(key));

Future<void> _entrar(
  WidgetTester tester,
  _Estado estado, {
  required bool ios,
  Size tam = const Size(360, 640),
  double escala = 1,
}) async {
  fijarTamanoQa(tester, tam);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  switch (estado) {
    case _Estado.sinBloqueo:
      _db.bloqueoPantalla = false;
    case _Estado.sinEspacio:
      _db.fallas['abrir'] = const FailureSinEspacio();
  }
  final container = ProviderContainer(
    overrides: [
      puedeAbrirAjustesDelSistemaProvider.overrideWithValue(!ios),
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalRepositoryProvider.overrideWithValue(_db),
      abridorAjustesSistemaProvider.overrideWithValue(_ajustes),
      abridorEnlaceExternoProvider.overrideWithValue(_Enlace()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _db = DbLocalRepositoryEnMemoria();
    _ajustes = _Ajustes();
  });

  group('QA #789 · vista 13 en iPhone: matriz de estados', () {
    for (final estado in _Estado.values) {
      for (final tam in tamanosQa) {
        for (final escala in escalasQa) {
          final rotulo = '${estado.rotulo} · iPhone · ${rotuloQa(tam, escala)}';

          testWidgets('$rotulo: sin «Abrir…», con la ruta, sin desborde y con las guías', (
            tester,
          ) async {
            await _entrar(tester, estado, ios: true, tam: tam, escala: escala);

            expect(tester.takeException(), isNull);
            expect(_k('preparacion_db_abrir_ajustes'), findsNothing);
            expect(_k('preparacion_db_abrir_almacenamiento'), findsNothing);
            expect(find.text('Abrir Ajustes'), findsNothing);
            expect(find.text('Abrir almacenamiento'), findsNothing);
            switch (estado) {
              case _Estado.sinBloqueo:
                expect(
                  find.text('Abrí Ajustes › Face ID y código (o Touch ID y código)'),
                  findsOneWidget,
                );
                expect(find.text('Ya lo configuré'), findsOneWidget);
              case _Estado.sinEspacio:
                expect(
                  find.text(
                    'Para ver qué ocupa más lugar: Abrí Ajustes › General › '
                    'Almacenamiento del iPhone.',
                  ),
                  findsOneWidget,
                );
                expect(find.text('Reintentar'), findsOneWidget);
            }
            // La acción principal queda al alcance (la pantalla se desplaza) y se puede tocar.
            final principal = _k('preparacion_db_reintentar');
            await tester.ensureVisible(principal);
            await tester.pump();
            expect(tester.getSize(principal).height, greaterThanOrEqualTo(48));
            await guiasQa(tester);
          });
        }
      }
    }

    for (final estado in _Estado.values) {
      for (final tam in tamanosQa) {
        testWidgets('${estado.rotulo} · Android · ${tam.width.toInt()}×${tam.height.toInt()}: '
            'no cambia nada (botón, ruta de siempre, sin texto de iOS) y pasa las guías', (
          tester,
        ) async {
          await _entrar(tester, estado, ios: false, tam: tam, escala: 2);

          expect(tester.takeException(), isNull);
          expect(find.textContaining('Face ID'), findsNothing);
          expect(find.textContaining('Almacenamiento del iPhone'), findsNothing);
          switch (estado) {
            case _Estado.sinBloqueo:
              expect(_k('preparacion_db_abrir_ajustes'), findsOneWidget);
              expect(find.text('Ajustes > Seguridad > Bloqueo de pantalla'), findsOneWidget);
            case _Estado.sinEspacio:
              expect(_k('preparacion_db_abrir_almacenamiento'), findsOneWidget);
          }
          await guiasQa(tester);
        });
      }
    }
  });

  group('QA #789 · vista 13 en iPhone: casos límite', () {
    testWidgets('sin bloqueo: «Ya lo configuré» SIN haberlo configurado vuelve al mismo aviso y no '
        'deja nada trabado (el botón sigue habilitado)', (tester) async {
      await _entrar(tester, _Estado.sinBloqueo, ios: true);

      for (var i = 0; i < 3; i++) {
        await tester.ensureVisible(_k('preparacion_db_reintentar'));
        await tester.tap(_k('preparacion_db_reintentar'));
        await tester.pumpAndSettle();
        expect(find.text('Abrí Ajustes › Face ID y código (o Touch ID y código)'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(_k('preparacion_db_reintentar')).onPressed,
          isNotNull,
        );
      }
      expect(_ajustes.llamadas, isEmpty);
      expect(find.byType(InicioPage), findsNothing);
    });

    testWidgets('sin bloqueo: doble toque seguido en «Ya lo configuré» no rompe ni abre dos veces '
        'la preparación cuando ya está configurado', (tester) async {
      await _entrar(tester, _Estado.sinBloqueo, ios: true);
      _db.bloqueoPantalla = true;
      final antes = _db.llamadas.where((l) => l == 'abrir').length;

      await tester.ensureVisible(_k('preparacion_db_reintentar'));
      await tester.tap(_k('preparacion_db_reintentar'));
      await tester.tap(_k('preparacion_db_reintentar'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(InicioPage), findsOneWidget);
      // Se abrió la base una sola vez.
      expect(_db.llamadas.where((l) => l == 'abrir').length - antes, lessThanOrEqualTo(1));
    });

    testWidgets('sin espacio: «Reintentar» con el espacio todavía lleno vuelve al aviso con la '
        'ruta; con el espacio liberado sigue a Inicio', (tester) async {
      await _entrar(tester, _Estado.sinEspacio, ios: true);

      await tester.ensureVisible(_k('preparacion_db_reintentar'));
      await tester.tap(_k('preparacion_db_reintentar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Almacenamiento del iPhone'), findsOneWidget);

      _db.fallas.remove('abrir');
      await tester.ensureVisible(_k('preparacion_db_reintentar'));
      await tester.tap(_k('preparacion_db_reintentar'));
      await tester.pumpAndSettle();
      expect(find.byType(InicioPage), findsOneWidget);
      expect(find.textContaining('Almacenamiento del iPhone'), findsNothing);
    });

    testWidgets('sin bloqueo: la ruta del aviso se anuncia entera con el lector (un solo nodo de '
        'texto con el «›» incluido)', (tester) async {
      await _entrar(tester, _Estado.sinBloqueo, ios: true);
      final semantica = tester.getSemantics(_k('preparacion_db_ruta_bloqueo'));
      expect(semantica.label, contains('Face ID y código'));
      expect(semantica.label, contains('Ajustes'));
    });
  });

  group('QA #789 · vista 13 en iPhone: capturas', () {
    for (final estado in _Estado.values) {
      for (final tam in tamanosQa) {
        for (final escala in escalasQa) {
          testWidgets('${estado.rotulo} · ${rotuloQa(tam, escala)} (fuentes reales)', (
            tester,
          ) async {
            await cargarFuentesQa(tester);
            await _entrar(tester, estado, ios: true, tam: tam, escala: escala);
            expect(tester.takeException(), isNull);
            expect(palabrasPartidasQa(tester), isEmpty);
            await capturarQa(
              tester,
              'v13_${estado.name}_ios_${tam.width.toInt()}x${tam.height.toInt()}_${(escala * 100).toInt()}',
            );
          });
        }
      }
    }
  });
}
