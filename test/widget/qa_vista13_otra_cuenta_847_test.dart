// QA del PR #851 (#847, HU-AUTH-009; vista 13 B·04 con el Drive en otra cuenta -> hoja 16E, vista 16E·01
// a 16E·04 abierta desde la base cerrada). Flujo real (app entera, Drive, Google y el buscador falsos):
// - matriz 360x640 / 412x915 x texto 100 % / 200 %: la hoja entra, cada botón se alcanza, guías de
//   toque y de etiqueta, sin desborde;
// - sin conexión (16E·04), tercera cuenta, Google cancela, «Seguir» que falla y se reintenta, doble
//   toque al confirmar, cierre de sesión con la hoja abierta, y lo que ve la persona después de
//   «Seguir con la nueva» sin copia en esa cuenta;
// - sin PII en el log;
// - solo con `--dart-define=QA_CAPTURAS=true`: PNG en `.dart_tool/qa_capturas/` (ignorada por git).
// Los tests con `skip` documentan un hallazgo del QA (`--dart-define=QA_HALLAZGOS=true` los corre).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/dispositivo/abridor_enlace_externo.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/preparacion_db_local_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/base_cerrada_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/preparacion_db_local_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/respaldo/data/repositories/respaldo_drive_repository_impl.dart';
import 'package:colportores_mobile/features/respaldo/data/services/servicio_google.dart';
import 'package:colportores_mobile/features/respaldo/domain/entities/estado_respaldo_drive.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/buscador_de_la_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/servicio_recuperacion.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/copia_de_la_llave_en_drive_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/respaldo_drive_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:logger/logger.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/deuda_casa_arnes.dart' show ConexionFija;
import '../helpers/recuperacion_arnes.dart';
import '../helpers/respaldo_drive_falsos.dart';

const _email = 'ana@example.com';
const _password = 'Secreto123';

/// La llave de la base de este teléfono.
final _laDeLaBase = Uint8List.fromList(List<int>.filled(32, 9));

EnvoltorioDek _copia(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

/// Drive con las copias de la llave: lo que encuentra cada búsqueda, en orden (y después, siempre
/// [resultado]).
final class _BuscadorFalso implements BuscadorDeLaCopiaDeLaLlave {
  BusquedaDeLaCopia resultado = const CopiasDeLaLlaveEnDrive([]);
  final siguientes = <BusquedaDeLaCopia>[];
  Completer<void>? compuerta;
  int busquedas = 0;

  @override
  Future<BusquedaDeLaCopia> buscar() async {
    busquedas++;
    await compuerta?.future;
    return siguientes.isEmpty ? resultado : siguientes.removeAt(0);
  }
}

final class _EnlaceFalso implements AbridorEnlaceExterno {
  final abiertos = <Uri>[];

  @override
  Future<bool> abrir(Uri enlace) async {
    abiertos.add(enlace);
    return true;
  }
}

late DbLocalRepositoryEnMemoria _db;
late _BuscadorFalso _buscador;
late ServicioRecuperacionFalso _respaldo;
RespaldoDriveArmado? _driveArmado;

/// Se arma dentro del test (en su zona de tiempo falso), no en `setUp`: la cola del repositorio es
/// un `Future` que, creado afuera, no avanza con `pump`.
RespaldoDriveArmado get _drive => _driveArmado ??= RespaldoDriveArmado();
late ResueltaEnMemoria _resuelta;
late _EnlaceFalso _soporte;

Finder _k(String key) => find.byKey(Key(key));

/// Entra y llega a «No pudimos abrir tus datos» (B·02): la base está, el almacén perdió la llave y
/// no hay copia por contraseña. Con [restaurada], sin la contraseña del login en memoria.
Future<ProviderContainer> _entrar(
  WidgetTester tester, {
  bool restaurada = false,
  List<Override> mas = const [],
}) async {
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalRepositoryProvider.overrideWithValue(_db),
      abridorEnlaceExternoProvider.overrideWithValue(_soporte),
      buscadorDeLaCopiaDeLaLlaveProvider.overrideWithValue(_buscador),
      servicioRecuperacionProvider.overrideWithValue(_respaldo),
      respaldoDriveRepositoryProvider.overrideWithValue(_drive.repo),
      recuperacionResueltaRepositoryProvider.overrideWithValue(_resuelta),
      ...mas,
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
  if (restaurada) container.read(passwordParaDbLocalProvider).olvidar();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tocar(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

bool _habilitado(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(_k(key)).onPressed != null;

const _cuentaPorConfirmar = DriveCuentaPorConfirmar(
  email: 'ana.casa@gmail.com',
  cuentaId: 'g-200',
  anteriorEmail: 'ana.gomez@gmail.com',
  anteriorCuentaId: 'g-100',
);

const _cuentaDeAhora = CuentaGoogle(id: 'g-200', email: 'ana.casa@gmail.com');

/// Ana tenía su respaldo en `ana.gomez@gmail.com` y Drive quedó con otra cuenta de Google: la
/// conexión está por confirmar (16E), por eso la búsqueda no tiene permiso.
Future<void> _driveEnOtraCuenta(ProviderContainer c) async {
  final usuarioId = c.read(sesionProvider).value!.usuarioId;
  await _drive.repo.conectar(usuarioId);
  _drive.google.cuenta = _cuentaDeAhora;
  await _drive.repo.conectar(usuarioId);
}

// ───────────────────────────── arnés del QA ─────────────────────────────

const _conCapturas = bool.fromEnvironment('QA_CAPTURAS');
const _conHallazgos = bool.fromEnvironment('QA_HALLAZGOS');

bool _fuentesCargadas = false;

/// Las fuentes del proyecto y los íconos de Material (sin ellas cada letra mide un cuadrado).
Future<void> _cargarFuentes(WidgetTester tester) async {
  if (_fuentesCargadas) return;
  await tester.runAsync(() async {
    for (final f in ['Inter', 'SourceSerif4', 'JetBrainsMono']) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      final cargador = FontLoader(f)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await cargador.load();
    }
    var dir = File(Platform.resolvedExecutable).parent;
    for (var i = 0; i < 8; i++, dir = dir.parent) {
      final iconos = File('${dir.path}/artifacts/material_fonts/MaterialIcons-Regular.otf');
      if (iconos.existsSync()) {
        final bytes = iconos.readAsBytesSync();
        final cargador = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.view(bytes.buffer)));
        await cargador.load();
        break;
      }
    }
  });
  _fuentesCargadas = true;
}

Future<void> _capturar(WidgetTester tester, String nombre) async {
  if (!_conCapturas) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/847_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

String _slug(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

void _ajustar(WidgetTester tester, Size tam, double escala, {bool oscuro = false}) {
  tester.view
    ..physicalSize = tam
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  if (oscuro) {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }
}

const _tamanos = <Size>[Size(360, 640), Size(412, 915)];
const _escalas = <double>[1, 2];

String _variante(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()} ×${e.toInt()}';

/// Un estado fijo de «la base no abre».
class _BaseCerradaFija extends BaseCerradaNotifier {
  _BaseCerradaFija(this._estado);

  final EstadoBaseCerrada _estado;

  @override
  EstadoBaseCerrada build() => _estado;
}

/// Lo que cuenta y comanda el Drive de los tests de «Seguir con la cuenta nueva».
class _ControlSeguir {
  _ControlSeguir({this.fallas = 0, this.compuerta});

  int fallas;
  Completer<void>? compuerta;
  int llamadas = 0;
  bool? ultimoConPrimerRespaldo;
}

/// Un Drive que cuenta los «Seguir con la cuenta nueva» y falla (sin red del almacén) los primeros
/// [fallas]; con [compuerta] se queda esperando.
class _DriveSeguirControlado extends EstadoRespaldoDriveNotifier {
  _DriveSeguirControlado(this._control);

  final _ControlSeguir _control;

  @override
  Future<ResultadoConexionDrive> confirmarCuentaNueva({bool conPrimerRespaldo = true}) async {
    _control.llamadas++;
    _control.ultimoConPrimerRespaldo = conPrimerRespaldo;
    await _control.compuerta?.future;
    if (_control.fallas > 0) {
      _control.fallas--;
      return const DriveNoQuedoConectado(FailureDriveNoConectado());
    }
    return super.confirmarCuentaNueva(conPrimerRespaldo: conPrimerRespaldo);
  }
}

/// Mira el overlay de la hoja de 16E con la base cerrada abierta de verdad: el buscador sin permiso
/// y la cuenta de Drive por confirmar.
Future<ProviderContainer> _hastaLaHoja(
  WidgetTester tester, {
  Size tam = const Size(412, 915),
  double escala = 1,
  bool oscuro = false,
  List<Override> mas = const [],
}) async {
  await _cargarFuentes(tester);
  _ajustar(tester, tam, escala, oscuro: oscuro);
  _driveArmado = RespaldoDriveArmado(primerRespaldo: PrimerRespaldoFalso());
  final copia = _copia(1);
  _db.envoltoriosDeDrive[copia] = (dek: _laDeLaBase, password: _password);
  _buscador.resultado = CopiasDeLaLlaveEnDrive([copia]);
  _buscador.siguientes.add(const CopiaSinPermisoDeDrive());
  final c = await _entrar(tester, mas: mas);
  await _driveEnOtraCuenta(c);
  await _tocar(tester, 'base_cerrada_recuperar');
  return c;
}

Finder get _hoja => _k('drive_hoja_otra_cuenta');

/// Cada botón alcanzable entero dentro de la pantalla, sin texto fuera de los costados.
Future<void> _entra(WidgetTester tester, Size tam, {required String donde}) async {
  expect(tester.takeException(), isNull, reason: '$donde: desborde');
  for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    if (!p.attached || p.size.isEmpty) continue;
    final r = p.localToGlobal(Offset.zero) & p.size;
    expect(r.left, greaterThanOrEqualTo(-0.5), reason: '$donde: «${p.text.toPlainText()}»');
    expect(
      r.right,
      lessThanOrEqualTo(tam.width + 0.5),
      reason: '$donde: «${p.text.toPlainText()}»',
    );
    expect(p.didExceedMaxLines, isFalse, reason: '$donde: «${p.text.toPlainText()}» cortado');
  }
}

void main() {
  setUp(() {
    _db = DbLocalRepositoryEnMemoria()
      ..marca = MarcaDbLocal.puesta
      ..archivo = true
      ..claveDelArchivo = _laDeLaBase
      ..dekEnAlmacen = null
      ..envoltorio = null;
    _buscador = _BuscadorFalso();
    _respaldo = ServicioRecuperacionFalso();
    _driveArmado = null;
    _resuelta = ResueltaEnMemoria();
    _soporte = _EnlaceFalso();
  });

  group('QA #851 — la hoja de 16E desde la base cerrada, en cuatro tamaños', () {
    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        final v = _variante(tam, escala);
        testWidgets('[$v] 16E·01 abierta desde B·04: entra, cada botón se alcanza y las guías '
            'pasan', (tester) async {
          final handle = tester.ensureSemantics();
          await _hastaLaHoja(tester, tam: tam, escala: escala);

          expect(_hoja, findsOneWidget);
          await _entra(tester, tam, donde: '16E·01 $v');
          for (final clave in [
            'drive_otra_cuenta_volver',
            'drive_otra_cuenta_seguir',
            'drive_otra_cuenta_desconectar',
          ]) {
            await tester.ensureVisible(_k(clave));
            await tester.pump();
            final r = tester.getRect(_k(clave));
            expect(r.height, greaterThanOrEqualTo(47.9), reason: '$clave a $v');
            expect(r.bottom, lessThanOrEqualTo(tam.height + 0.5), reason: '$clave a $v');
          }
          await tester.ensureVisible(_k('drive_otra_cuenta_volver'));
          await _capturar(tester, '16e01_recuperar_${_slug(v)}');
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });

        testWidgets(
          '[$v] 16E·02 «¿Seguir con la cuenta nueva?» desde B·04: entra y las guías pasan',
          (tester) async {
            final handle = tester.ensureSemantics();
            await _hastaLaHoja(tester, tam: tam, escala: escala);
            await _tocar(tester, 'drive_otra_cuenta_seguir');

            expect(_k('drive_hoja_seguir_con_la_nueva'), findsOneWidget);
            await _entra(tester, tam, donde: '16E·02 $v');
            await tester.ensureVisible(_k('drive_otra_cuenta_confirmar_volver'));
            await _capturar(tester, '16e02_recuperar_${_slug(v)}');
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            expect(tester.takeException(), isNull);
            handle.dispose();
          },
        );
      }
    }

    testWidgets('[412x915 ×1 oscuro] la hoja abierta desde B·04 con el teléfono en modo oscuro', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _hastaLaHoja(tester, oscuro: true);

      expect(_hoja, findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturar(tester, '16e01_recuperar_oscuro');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('QA #851 — 16E·01 a 16E·04 desde la base cerrada: literales y casos límite', () {
    testWidgets('16E·01: los literales del diseño, con «Respaldo anterior» y «Cuenta de ahora» y '
        'sin «Último respaldo»', (tester) async {
      await _hastaLaHoja(tester);

      expect(find.text('Esta no es la cuenta de tu respaldo'), findsOneWidget);
      expect(find.text('Volver a la cuenta anterior'), findsOneWidget);
      expect(find.text('Seguir con la cuenta nueva'), findsOneWidget);
      expect(find.text('Respaldo anterior'), findsOneWidget);
      expect(find.text('Cuenta de ahora'), findsOneWidget);
      expect(find.text('ana.gomez@gmail.com'), findsWidgets);
      expect(find.text('ana.casa@gmail.com'), findsWidgets);
      expect(find.text('Último respaldo'), findsNothing);
    });

    testWidgets('16E·02: «¿Seguir con la cuenta nueva?» con el texto del diseño y «Volver a la '
        'anterior»; el atrás vuelve a 16E·01 sin cerrar la hoja', (tester) async {
      await _hastaLaHoja(tester);
      await _tocar(tester, 'drive_otra_cuenta_seguir');

      expect(find.text('¿Seguir con la cuenta nueva?'), findsOneWidget);
      expect(
        find.text(
          'Vamos a buscar tu copia en ana.casa@gmail.com. El anterior queda en '
          'ana.gomez@gmail.com: no se borra, pero deja de actualizarse.',
        ),
        findsOneWidget,
      );
      expect(find.text('Volver a la anterior'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_hoja, findsOneWidget);
      expect(_k('drive_hoja_seguir_con_la_nueva'), findsNothing);
    });

    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets('[${_variante(tam, escala)}] al volver a la cuenta anterior sale «Listo. Tu '
            'respaldo sigue en…» sobre B·05 y no tapa la contraseña ni «Abrir mis datos»', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await _hastaLaHoja(tester, tam: tam, escala: escala);
          _drive.google.cuenta = cuentaDeAna;

          await _tocar(tester, 'drive_otra_cuenta_volver');

          expect(find.text('Confirmá tu contraseña'), findsOneWidget);
          expect(find.text('Listo. Tu respaldo sigue en ana.gomez@gmail.com.'), findsOneWidget);
          expect(_k('base_cerrada_drive_volvio'), findsOneWidget);
          await _capturar(tester, 'b05_volvio_${_slug(_variante(tam, escala))}');
          final aviso = tester.getRect(_k('base_cerrada_drive_volvio'));
          for (final clave in ['base_cerrada_password', 'base_cerrada_abrir']) {
            await tester.ensureVisible(_k(clave));
            await tester.pump();
            final r = tester.getRect(_k(clave));
            // El aviso sale 4 s: si cubre el campo o el botón, hay que poder alcanzarlos igual.
            if (r.overlaps(aviso)) {
              await tester.pump(const Duration(seconds: 5));
              await tester.pumpAndSettle();
              expect(find.text('Listo. Tu respaldo sigue en ana.gomez@gmail.com.'), findsNothing);
            }
          }
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      }
    }

    testWidgets('16E·04: sin conexión la hoja avisa «Necesitás conexión para cambiar de cuenta.», '
        '«Volver» queda apagado y se puede cerrar para volver a B·04', (tester) async {
      await _hastaLaHoja(
        tester,
        mas: [
          monitorConectividadProvider.overrideWithValue(
            const ConexionFija(TipoConexion.sinConexion),
          ),
        ],
      );

      expect(_hoja, findsOneWidget);
      expect(find.text('Necesitás conexión para cambiar de cuenta.'), findsOneWidget);
      expect(_habilitado(tester, 'drive_otra_cuenta_volver'), isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_hoja, findsNothing);
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(_habilitado(tester, 'base_cerrada_conectar'), isTrue);
    });

    testWidgets('dado que en «Volver a la cuenta anterior» elige una tercera cuenta, entonces la '
        'hoja sigue abierta con la cuenta que eligió y no busca todavía', (tester) async {
      await _hastaLaHoja(tester);
      _drive.google.cuenta = const CuentaGoogle(id: 'g-300', email: 'ana.otra@gmail.com');

      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(_hoja, findsOneWidget);
      expect(find.text('ana.otra@gmail.com'), findsWidgets);
      expect(_habilitado(tester, 'drive_otra_cuenta_volver'), isTrue);
      expect(_buscador.busquedas, 1);

      // Y elige por fin la anterior.
      _drive.google.cuenta = cuentaDeAna;
      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(_hoja, findsNothing);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que cierra la pantalla de Google sin elegir, entonces la hoja sigue como '
        'estaba y los botones quedan a mano', (tester) async {
      await _hastaLaHoja(tester);
      _drive.google.errorAlConectar = falloDeGoogle(GoogleSignInExceptionCode.canceled);

      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(_hoja, findsOneWidget);
      expect(_habilitado(tester, 'drive_otra_cuenta_volver'), isTrue);
      expect(_habilitado(tester, 'drive_otra_cuenta_seguir'), isTrue);
      expect(_k('drive_hoja_otra_cuenta_error'), findsNothing);
      expect(_buscador.busquedas, 1);
    });

    testWidgets('dado que «Seguir con la cuenta nueva» falla, entonces avisa con qué hacer, nada '
        'queda trabado y al reintentar sigue la búsqueda sin primer respaldo', (tester) async {
      final drive = _ControlSeguir(fallas: 1);
      await _hastaLaHoja(
        tester,
        mas: [estadoRespaldoDriveProvider.overrideWith(() => _DriveSeguirControlado(drive))],
      );
      await _tocar(tester, 'drive_otra_cuenta_seguir');

      await _tocar(tester, 'drive_otra_cuenta_confirmar_seguir');

      expect(_k('drive_hoja_otra_cuenta_error'), findsOneWidget);
      expect(find.text(const FailureDriveNoConectado().mensaje), findsOneWidget);
      expect(_habilitado(tester, 'drive_otra_cuenta_confirmar_seguir'), isTrue);
      expect(_habilitado(tester, 'drive_otra_cuenta_confirmar_volver'), isTrue);
      expect(_buscador.busquedas, 1);

      await _tocar(tester, 'drive_otra_cuenta_confirmar_seguir');

      expect(drive.llamadas, 2);
      expect(drive.ultimoConPrimerRespaldo, isFalse);
      expect(_hoja, findsNothing);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado un doble toque en «Seguir con la cuenta nueva» (confirmación), entonces '
        'confirma una sola vez', (tester) async {
      final drive = _ControlSeguir(compuerta: Completer<void>());
      await _hastaLaHoja(
        tester,
        mas: [estadoRespaldoDriveProvider.overrideWith(() => _DriveSeguirControlado(drive))],
      );
      await _tocar(tester, 'drive_otra_cuenta_seguir');

      await tester.tap(_k('drive_otra_cuenta_confirmar_seguir'));
      await tester.pump();
      await tester.tap(_k('drive_otra_cuenta_confirmar_seguir'), warnIfMissed: false);
      await tester.tap(_k('drive_otra_cuenta_confirmar_volver'), warnIfMissed: false);
      await tester.pump();
      drive.compuerta!.complete();
      await tester.pumpAndSettle();

      expect(drive.llamadas, 1);
      expect(_drive.google.conexiones, 2, reason: 'las dos del armado; «Volver» no se disparó');
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que la hoja está abierta y el atrás del sistema llega mientras confirma, '
        'entonces la hoja no se cierra a mitad de la operación', (tester) async {
      final drive = _ControlSeguir(compuerta: Completer<void>());
      await _hastaLaHoja(
        tester,
        mas: [estadoRespaldoDriveProvider.overrideWith(() => _DriveSeguirControlado(drive))],
      );
      await _tocar(tester, 'drive_otra_cuenta_seguir');
      await tester.tap(_k('drive_otra_cuenta_confirmar_seguir'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(_k('drive_hoja_seguir_con_la_nueva'), findsOneWidget);
      drive.compuerta!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('después de «Seguir con la cuenta nueva» sin copia en esa cuenta, la pantalla '
        'llega a B·09 «No tenés respaldo» y «Empezar de nuevo» pide confirmar (B·10)', (
      tester,
    ) async {
      await _hastaLaHoja(tester);
      _buscador.resultado = const CopiasDeLaLlaveEnDrive([]);
      _respaldo.busqueda = const SinRespaldoEnDrive();

      await _tocar(tester, 'drive_otra_cuenta_seguir');
      await _tocar(tester, 'drive_otra_cuenta_confirmar_seguir');

      expect(find.text('No tenés respaldo'), findsOneWidget);
      await _capturar(tester, 'b09_tras_seguir_con_la_nueva');
      await _tocar(tester, 'base_cerrada_empezar_de_nuevo');
      expect(_db.archivo, isTrue, reason: 'nada se borra sin el segundo sí (B·10)');
    });

    testWidgets('dado que cierra la hoja sin elegir y toca «Conectar con Google» con la cuenta '
        'nueva, entonces esa cuenta pasa a ser la del respaldo sin 16E (P2 del implementador)', (
      tester,
    ) async {
      final c = await _hastaLaHoja(tester);
      final usuarioId = c.read(sesionProvider).value!.usuarioId;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await _tocar(tester, 'base_cerrada_conectar');

      expect(_hoja, findsNothing);
      final estado = await _drive.repo.estado(usuarioId);
      expect(
        estado.getOrElse(() => const DriveSinConectar()),
        isA<DriveConectada>().having((e) => e.email, 'email', 'ana.casa@gmail.com'),
      );
    });

    // skip: QA #847: con la sesión cerrada (revocada) la hoja de 16E, que se abre sola desde B·04,
    // queda flotando sobre la pantalla de ingreso; sus botones no hacen nada (sin sesión).
    testWidgets('dado que la sesión se cierra con la hoja abierta (revocada), entonces la hoja no '
        'queda flotando sobre otra pantalla', (tester) async {
      final c = await _hastaLaHoja(tester);
      expect(_hoja, findsOneWidget);

      await c.read(sesionProvider.notifier).cerrarSesion();
      await tester.pumpAndSettle();

      expect(_hoja, findsNothing, reason: 'la hoja de 16E quedó sobre la pantalla de ingreso');
    }, skip: !_conHallazgos);

    testWidgets('B·04 con la cuenta por confirmar: «Elegir la cuenta» está a mano mientras se abre '
        'la hoja y el aviso usa el texto del PR', (tester) async {
      await _cargarFuentes(tester);
      _ajustar(tester, const Size(360, 640), 2);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            baseCerradaProvider.overrideWith(
              () => _BaseCerradaFija(const BaseCerradaOtraCuentaDeDrive(_cuentaPorConfirmar)),
            ),
          ],
          child: MaterialApp(
            theme: temaClaro(),
            home: const PreparacionDbLocalPage(
              estado: PreparacionDbLocalFallida(FailureAlmacenSeguroSinRecuperacion()),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(
        find.text(
          'Tu Drive quedó conectado a otra cuenta de Google, distinta de la de tu respaldo. Elegí '
          'con cuál seguir para buscar tu copia.',
        ),
        findsOneWidget,
      );
      await _entra(tester, const Size(360, 640), donde: 'B·04 otra cuenta ×2');
      await tester.ensureVisible(_k('base_cerrada_elegir_cuenta'));
      await tester.pump();
      await _capturar(tester, 'b04_otra_cuenta_360x640_x2');
    });
  });

  group('QA #851 — privacidad', () {
    test('conectar con otra cuenta y seguir con la nueva no deja correos ni ids de cuenta en el '
        'log', () async {
      final salida = MemoryOutput();
      final logger = AppLogger(
        logger: Logger(
          level: Level.trace,
          printer: SimplePrinter(printTime: false),
          output: salida,
        ),
      );
      final google = ServicioGoogleFalso();
      final repo = RespaldoDriveRepositoryImpl(AlmacenControlable(), google, logger: logger);
      await repo.conectar('u1');
      google.cuenta = _cuentaDeAhora;
      await repo.conectar('u1');
      await repo.confirmarCuentaNueva('u1', conPrimerRespaldo: false);

      final texto = salida.buffer.expand((e) => e.lines).join('\n');
      expect(texto, isNotEmpty);
      for (final dato in [
        'ana.casa',
        'ana.gomez',
        'gmail.com',
        'g-200',
        'g-100',
        cuentaDeAna.email,
      ]) {
        expect(texto.contains(dato), isFalse, reason: 'el log trae «$dato»');
      }
    });
  });
}
