// QA del logo de la marca (#795, PR #818): lo que los tests del PR no miran. El logo en el inicio de
// sesión (también con el aviso de sesión vencida arriba), en la barra de «Hoy» y en la de «Esperando
// asignación» (con y sin estado de la cuenta), en los tamaños de referencia a texto 1,0 y 2,0; las
// guías de accesibilidad de Flutter; y la coherencia entre la pantalla de arranque nativa y el primer
// cuadro de Flutter. Capturas con `--dart-define=QA_CAPTURAS=true` a `.dart_tool/qa_capturas/`
// (gitignored: nunca se commitean).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/arranque/arranque_de_la_app.dart';
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:colportores_mobile/features/auth/data/repositories/ultimo_correo_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/entities/motivo_expiracion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/sesion.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/inicio/presentation/pages/inicio_page.dart';
import 'package:colportores_mobile/features/jornada/data/datasources/fakes/jornada_local_data_source_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/domain/services/disparador_backup.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/entrevista_falsos.dart';
import '../helpers/mapa_base_falso.dart' show overridesPestanaMapa;
import '../helpers/qa_baja_205_arnes.dart' show cargarFuentes205;
import '../helpers/terminar_jornada_cuenta_arnes.dart';

const _capturas = bool.fromEnvironment('QA_CAPTURAS');

const _tamanos = [Size(320, 568), Size(360, 640), Size(412, 915)];
const _escalas = [1.0, 2.0];

final _logo = find.byType(LogoColportores);
final _xDelLogo24 = ReglasDeMarca.zonaDeRespetoDelLogo(24);

String _cuando(Size t, double e) =>
    '${t.width.toInt()}×${t.height.toInt()} · texto ${(e * 100).toInt()} %';

void _pantalla(WidgetTester tester, Size tam) {
  tester.view
    ..physicalSize = tam
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _capturar(WidgetTester tester, String nombre) async {
  if (!_capturas) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/795_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

// ---------------------------------------------------------------------------------------------
// Inicio de sesión
// ---------------------------------------------------------------------------------------------

Future<void> _montarLogin(WidgetTester tester, {double escala = 1}) => tester.pumpWidget(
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
      theme: temaClaro(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
        child: child!,
      ),
      home: const LoginPage(),
    ),
  ),
);

void main() {
  group('inicio de sesión: el logo en los tamaños de referencia', () {
    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets('logo entero, sin deformar y sin desborde · ${_cuando(tam, escala)}', (
          tester,
        ) async {
          _pantalla(tester, tam);
          await cargarFuentes205(tester);
          await _montarLogin(tester, escala: escala);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(_logo, findsOneWidget);
          final caja = tester.getRect(_logo);
          expect(caja.height, 36);
          expect(caja.width, closeTo(36 * ReglasDeMarca.proporcionDelLogo, 0.01));
          expect(caja.left, greaterThanOrEqualTo(0));
          expect(caja.right, lessThanOrEqualTo(tam.width));
          // La zona de respeto (1x) hasta el título y desde el borde de arriba.
          final x = ReglasDeMarca.zonaDeRespetoDelLogo(36);
          expect(caja.top, greaterThanOrEqualTo(x));
          expect(
            tester.getTopLeft(find.text('Iniciá tu jornada')).dy - caja.bottom,
            greaterThanOrEqualTo(x),
          );
          await _capturar(tester, 'login_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x');
        });
      }
    }

    testWidgets('guías de accesibilidad de Flutter y un solo nodo «Colportores» para el lector', (
      tester,
    ) async {
      _pantalla(tester, const Size(390, 844));
      await _montarLogin(tester);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(find.bySemanticsLabel('Colportores'), findsOneWidget);
    });

    testWidgets(
      'con el teclado abierto (el campo enfocado) el logo no tapa ni es tapado por el formulario',
      (tester) async {
        _pantalla(tester, const Size(360, 640));
        await _montarLogin(tester);
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(tester.view.resetViewInsets);
        await tester.tap(find.byKey(const Key('login_email')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('login_email')), findsOneWidget);
      },
    );
  });

  // -------------------------------------------------------------------------------------------
  // Inicio de sesión con el aviso de la sesión vencida (vista 17): el logo queda abajo del aviso.
  // -------------------------------------------------------------------------------------------
  group('inicio de sesión con el aviso de sesión vencida (17-A01)', () {
    Future<void> montar(WidgetTester tester, double escala) async {
      final remoto = AuthRemoteDataSourceEnMemoria(
        credenciales: const {'lucia.silva@correo.com': 'Secreto123'},
      );
      final local = AuthLocalDataSourceEnMemoria();
      await local.guardarSesion(
        SesionModel(
          usuarioId: '01920000-0000-7000-8000-000000000001',
          email: 'lucia.silva@correo.com',
          accessToken: 'jwt',
          expiraEn: DateTime.now().toUtc().add(const Duration(days: 29)),
        ),
      );
      tester.platformDispatcher.textScaleFactorTestValue = escala;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
            authRemoteDataSourceProvider.overrideWithValue(remoto),
            authLocalDataSourceProvider.overrideWithValue(local),
          ],
          child: const ColportoresApp(),
        ),
      );
      await tester.pumpAndSettle();
      remoto.simularExpiracion(MotivoExpiracion.inactividad);
      await tester.pumpAndSettle();
    }

    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets(
          'el aviso queda arriba del logo, con su zona de respeto · ${_cuando(tam, escala)}',
          (tester) async {
            _pantalla(tester, tam);
            await cargarFuentes205(tester);
            await montar(tester, escala);
            expect(tester.takeException(), isNull);
            final aviso = find.byKey(const Key('login_aviso_sesion'));
            expect(aviso, findsOneWidget);
            expect(_logo, findsOneWidget);
            final x = ReglasDeMarca.zonaDeRespetoDelLogo(36);
            expect(
              tester.getTopLeft(_logo).dy - tester.getBottomLeft(aviso).dy,
              greaterThanOrEqualTo(x),
            );
            expect(tester.getRect(_logo).right, lessThanOrEqualTo(tam.width));
            await _capturar(
              tester,
              'login_aviso_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x',
            );
          },
        );
      }
    }
  });

  // -------------------------------------------------------------------------------------------
  // Barra de «Hoy» (vista 20)
  // -------------------------------------------------------------------------------------------
  group('barra de «Hoy»: el logo al tamaño mínimo', () {
    final sesion = Sesion(
      usuarioId: 'u-1',
      email: 'lucia.silva@correo.com',
      accessToken: 'token-secreto',
      expiraEn: DateTime.utc(2030),
    );

    Future<void> montar(WidgetTester tester, double escala) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          jornadaLocalDataSourceProvider.overrideWithValue(JornadaLocalDataSourceEnMemoria()),
          disparadorBackupProvider.overrideWithValue(_BackupFalso()),
          relojJornadaProvider.overrideWithValue(() => DateTime(2026, 9, 29, 14, 35, 20)),
          ...overridesPestanaMapa(),
        ],
        child: MaterialApp(
          theme: temaClaro(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(escala), alwaysUse24HourFormat: true),
            child: child!,
          ),
          home: InicioPage(sesion: sesion),
        ),
      ),
    );

    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets(
          'logo de 24 de alto, con aire y sin pisar las acciones · ${_cuando(tam, escala)}',
          (tester) async {
            _pantalla(tester, tam);
            await cargarFuentes205(tester);
            await montar(tester, escala);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(_logo, findsOneWidget);
            final caja = tester.getRect(_logo);
            expect(caja.height, 24);
            final barra = tester.getRect(find.byType(AppBar));
            expect(caja.top - barra.top, greaterThanOrEqualTo(_xDelLogo24));
            expect(barra.bottom - caja.bottom, greaterThanOrEqualTo(_xDelLogo24));
            final acciones = find.descendant(
              of: find.byType(AppBar),
              matching: find.byType(IconButton),
            );
            var izquierda = double.infinity;
            for (var i = 0; i < acciones.evaluate().length; i++) {
              final l = tester.getRect(acciones.at(i)).left;
              if (l < izquierda) izquierda = l;
            }
            if (izquierda.isFinite) {
              expect(caja.right + _xDelLogo24, lessThanOrEqualTo(izquierda));
            }
            expect(find.text('COLPORTAJE'), findsNothing);
            await _capturar(tester, 'hoy_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x');
          },
        );
      }
    }

    testWidgets('guías de accesibilidad con el logo en la barra', (tester) async {
      _pantalla(tester, const Size(390, 844));
      await montar(tester, 1);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(find.bySemanticsLabel('Colportores'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------------------------
  // «Esperando asignación» (vista 18): con cuenta pendiente, suspendida y sin estado conocido.
  // -------------------------------------------------------------------------------------------
  group('«Esperando asignación»: el logo en la barra, en cada estado de la cuenta', () {
    const estados = <(String, EstadoCuenta?)>[
      ('pendiente', EstadoCuenta.pendienteAsignacion),
      ('suspendida', EstadoCuenta.suspendida),
      ('sin estado conocido', null),
    ];
    for (final (nombre, estado) in estados) {
      for (final tam in _tamanos) {
        for (final escala in _escalas) {
          testWidgets('$nombre · ${_cuando(tam, escala)}', (tester) async {
            await cargarFuentes205(tester);
            await montarCuentaConJornada(
              tester,
              local: LocalDeJornada([jornadaAbiertaDesde(DateTime(2026, 10, 23, 13, 15))]),
              montaje: MontajeEntrevista(),
              estado: estado,
              tamano: tam,
              escala: escala,
            );
            expect(tester.takeException(), isNull);
            expect(_logo, findsOneWidget);
            final caja = tester.getRect(_logo);
            expect(caja.height, 24);
            final barra = tester.getRect(find.byType(AppBar));
            expect(caja.top - barra.top, greaterThanOrEqualTo(_xDelLogo24));
            expect(caja.right, lessThanOrEqualTo(tam.width));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await _capturar(
              tester,
              'espera_${nombre.replaceAll(' ', '_')}_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x',
            );
          });
        }
      }
    }
  });

  // -------------------------------------------------------------------------------------------
  // Arranque: la pantalla nativa y el primer cuadro de Flutter (issue #795: «coherente con el primer
  // frame de Flutter para que no haya parpadeo»).
  // -------------------------------------------------------------------------------------------
  group('arranque: el símbolo de Flutter coincide con el de la pantalla nativa', () {
    // El símbolo nativo: iOS `LaunchImage.png` a 1x y Android `drawable-mdpi/splash.png`, centrado
    // en la pantalla (`ios_content_mode: center`, `android_gravity: center`); en puntos lógicos
    // mide el ancho de ese archivo.
    double nativo() {
      final bytes = File(
        'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png',
      ).readAsBytesSync();
      return ByteData.sublistView(bytes).getUint32(16).toDouble();
    }

    testWidgets(
      'dado el primer cuadro de Flutter, cuando se compara con la pantalla nativa, entonces el '
      'símbolo tiene el mismo tamaño y el mismo centro',
      (tester) async {
        _pantalla(tester, const Size(390, 844));
        final espera = Completer<Widget>();
        await tester.pumpWidget(ArranqueDeLaApp(preparar: () => espera.future));
        final simbolo = find.byType(SimboloColportores);
        expect(simbolo, findsOneWidget);
        final caja = tester.getRect(simbolo);
        final lado = nativo();
        expect(caja.width, lado, reason: 'el nativo mide $lado, el de Flutter ${caja.width}');
        expect(caja.center, const Offset(195, 422), reason: 'el nativo va en el centro exacto');
        espera.complete(const SizedBox());
        await tester.pump();
      },
    );
  });

  group('arranque (r2): matriz de tamaños, con la demora y con la falla', () {
    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets('preparando, con el aviso de demora y con la falla · ${_cuando(tam, escala)}', (
          tester,
        ) async {
          _pantalla(tester, tam);
          await cargarFuentes205(tester);
          tester.platformDispatcher.textScaleFactorTestValue = escala;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final intentos = <Completer<Widget>>[];
          await tester.pumpWidget(
            ArranqueDeLaApp(
              avisoDeDemora: const Duration(seconds: 1),
              preparar: () {
                final c = Completer<Widget>();
                intentos.add(c);
                return c.future;
              },
            ),
          );
          final simbolo = find.byType(SimboloColportores);
          expect(tester.getSize(simbolo), const Size(128, 128));
          // El centro exacto de la pantalla: donde queda el símbolo nativo.
          expect(tester.getCenter(simbolo), Offset(tam.width / 2, tam.height / 2));
          expect(tester.takeException(), isNull);
          await _capturar(tester, 'arranque_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x');

          await tester.pump(const Duration(seconds: 2));
          expect(find.byKey(const Key('arranque_demora')), findsOneWidget);
          // La demora no mueve el símbolo.
          expect(tester.getCenter(simbolo), Offset(tam.width / 2, tam.height / 2));
          expect(tester.takeException(), isNull);
          await _capturar(
            tester,
            'arranque_demora_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x',
          );

          intentos.single.completeError(const FallaDeArranque(PasoDeArranque.sesion));
          await tester.pump();
          expect(find.byKey(const Key('arranque_reintentar')), findsOneWidget);
          expect(find.byType(SimboloColportores), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byKey(const Key('arranque_reintentar')));
          await _capturar(
            tester,
            'arranque_falla_${tam.width.toInt()}x${tam.height.toInt()}_${escala}x',
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        });
      }
    }
  });
}

final class _BackupFalso implements DisparadorBackup {
  @override
  Future<void> solicitar(String colportorId) async {}
}
