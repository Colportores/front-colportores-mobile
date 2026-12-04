// QA del PR #846 (#283, HU-AUTH-009; vista 13, B·02 a B·11 y C·01 a C·07), con la tipografía real del
// proyecto: con las fuentes de prueba de `flutter_test` cada letra mide un cuadrado, así que la
// geometría va en un archivo aparte (las fuentes cargadas valen para todo el archivo).
//
// - Siempre: cada estado de B y de C en 360×640 y 412×915, con el texto al 100 % y al 200 %: sin
//   desborde, sin texto partido fuera de la pantalla y con cada botón a mano; guías de toque,
//   etiqueta y contraste; casos límite de la contraseña (solo espacios, pegado largo, emoji, lo
//   tipeado no se pierde tras un error).
// - Hallazgos de la QA, con `skip` (decisiones del orquestador del 04/12 sin aplicar):
//   `--dart-define=QA_HALLAZGOS=true` los corre para verlos fallar.
// - Solo con `--dart-define=QA_CAPTURAS=true`: una captura PNG de cada estado en
//   `.dart_tool/qa_capturas/` (carpeta ignorada por git: las capturas no se commitean).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/dispositivo/abridor_enlace_externo.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/presentation/hoja_inferior.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/preparacion_db_local_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/base_cerrada_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/copia_de_la_llave_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/preparacion_db_local_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/widgets/franja_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/buscador_de_la_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/copia_de_la_llave_en_drive_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/deuda_casa_arnes.dart' show ConexionFija;
import '../helpers/logger_mudo.dart';
import '../helpers/recuperacion_arnes.dart';

const _verHallazgos = bool.fromEnvironment('QA_HALLAZGOS');
const _conCapturas = bool.fromEnvironment('QA_CAPTURAS');
const _email = 'ana@example.com';
const _password = 'Secreto123';

/// Los hallazgos van con `skip` salvo que se corran a propósito.
const _skipHallazgos = _verHallazgos ? false : true;

bool _fuentesCargadas = false;

/// Las fuentes del proyecto y los íconos de Material.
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

Future<void> _capturar(WidgetTester tester, Finder dentro, String nombre) async {
  if (!_conCapturas) return;
  await tester.runAsync(() async {
    final render = tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: dentro, matching: find.byType(RepaintBoundary)).first,
    );
    final img = await render.toImage();
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/283_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

String _slug(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

Finder _k(String key) => find.byKey(Key(key));

/// Un estado fijo de «la base no abre».
class _BaseCerradaFija extends BaseCerradaNotifier {
  _BaseCerradaFija(this._estado);

  final EstadoBaseCerrada _estado;

  @override
  EstadoBaseCerrada build() => _estado;
}

/// Un estado fijo de la copia de la llave.
class _CopiaFija extends CopiaDeLaLlaveNotifier {
  _CopiaFija(this._estado);

  final EstadoCopiaDeLaLlave _estado;

  @override
  EstadoCopiaDeLaLlave build() => _estado;
}

/// La DB local que el test abre y cierra a mano (como la inicialización y el cierre de sesión).
class _DbControlable extends DbLocalNotifier {
  @override
  AppDatabase? build() => null;

  void publicar(AppDatabase? db) => state = db;
}

Future<void> _ajustar(WidgetTester tester, Size tam, double escala) async {
  tester.view.physicalSize = tam;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

const _tamanos = <Size>[Size(360, 640), Size(412, 915)];
const _escalas = <double>[1, 2];

String _variante(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()} ×${e.toInt()}';

// ───────────────────────────── sección B ─────────────────────────────

final _estadosB = <String, EstadoBaseCerrada>{
  '13B · 02 No abre': const BaseCerradaNoAbre(),
  '13B · 03 Buscando': const BaseCerradaBuscando(),
  '13B · 04 Permiso Drive': const BaseCerradaSinPermisoDeDrive(),
  '13B · 04 Permiso Drive cancelado': const BaseCerradaSinPermisoDeDrive(
    aviso: FailureDriveCancelado(),
  ),
  '13B · 04 Conectando': const BaseCerradaSinPermisoDeDrive(conectando: true),
  '13B · 05 Contraseña': const BaseCerradaPideContrasena(),
  '13B · 05 Abriendo': const BaseCerradaPideContrasena(abriendo: true),
  '13B · 06 Contraseña mal': const BaseCerradaPideContrasena(error: FailurePasswordNoAbreDatos()),
  '13B · 07 Abiertos': const BaseCerradaAbierta(),
  '13B · 08 Restaurar': BaseCerradaRestaurar(DateTime(2026, 10, 22, 21)),
  '13B · 08 Restaurando': BaseCerradaRestaurar(DateTime(2026, 10, 22, 21), restaurando: true),
  '13B · 09 Sin respaldo': const BaseCerradaSinRespaldo(),
  '13B · 09 Borrando': const BaseCerradaSinRespaldo(borrando: true),
  '13B · 11 Sin conexión': const BaseCerradaSinConexion(),
  'Fallo de la búsqueda': const BaseCerradaFallo(),
};

Future<void> _montarB(WidgetTester tester, EstadoBaseCerrada estado, {bool oscuro = false}) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [baseCerradaProvider.overrideWith(() => _BaseCerradaFija(estado))],
        child: MaterialApp(
          theme: oscuro ? temaOscuro() : temaClaro(),
          home: const PreparacionDbLocalPage(
            estado: PreparacionDbLocalFallida(FailureAlmacenSeguroSinRecuperacion()),
          ),
        ),
      ),
    );

/// Sin desborde, nada de texto fuera de los costados ni cortado por `maxLines`, y cada botón se
/// alcanza entero.
Future<void> _entra(WidgetTester tester, Size tam, {required String donde}) async {
  expect(tester.takeException(), isNull, reason: '$donde: desborde');
  for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    if (!p.attached || p.size.isEmpty) continue;
    final r = p.localToGlobal(Offset.zero) & p.size;
    expect(
      r.left,
      greaterThanOrEqualTo(-0.5),
      reason: '$donde: «${p.text.toPlainText()}» a la izq.',
    );
    expect(
      r.right,
      lessThanOrEqualTo(tam.width + 0.5),
      reason: '$donde: «${p.text.toPlainText()}»',
    );
    expect(p.didExceedMaxLines, isFalse, reason: '$donde: «${p.text.toPlainText()}» cortado');
  }
  for (final boton in tester.widgetList<ButtonStyleButton>(
    find.byWidgetPredicate((w) => w is ButtonStyleButton),
  )) {
    await tester.ensureVisible(find.byWidget(boton));
    await tester.pump();
    final r = tester.getRect(find.byWidget(boton));
    expect(r.left, greaterThanOrEqualTo(-0.5), reason: '$donde: botón');
    expect(r.right, lessThanOrEqualTo(tam.width + 0.5), reason: '$donde: botón');
    expect(r.top, greaterThanOrEqualTo(-0.5), reason: '$donde: botón');
    expect(r.bottom, lessThanOrEqualTo(tam.height + 0.5), reason: '$donde: botón entero');
  }
  expect(tester.takeException(), isNull, reason: '$donde: desborde al traer los botones');
}

// ───────────────────────────── sección C ─────────────────────────────

final _estadosC = <String, EstadoCopiaDeLaLlave>{
  '13C · 01 Franja': const EstadoCopiaDeLaLlave(caida: true),
  '13C · 06 Error': const EstadoCopiaDeLaLlave(caida: true, noSePudo: true),
};

Future<void> _montarFranja(WidgetTester tester, EstadoCopiaDeLaLlave estado) => tester.pumpWidget(
  ProviderScope(
    overrides: [copiaDeLaLlaveProvider.overrideWith(() => _CopiaFija(estado))],
    child: MaterialApp(
      theme: temaClaro(),
      home: Scaffold(
        body: SafeArea(
          child: Builder(
            builder: (context) => Column(
              children: [
                // Como la franja de avisos de Hoy: con tope de alto y scroll.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
                  child: const SingleChildScrollView(child: FranjaCopiaDeLaLlave()),
                ),
                const Expanded(child: Center(child: Text('Hoy'))),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

/// La hoja de «Confirmar ahora» con [estado], abierta directo (el estado fijo no pasa por
/// `alAbrirLaHoja`).
Future<void> _montarHoja(WidgetTester tester, EstadoCopiaDeLaLlave estado) async {
  // «Confirmando…» tiene una animación sin fin: no se espera a que se asiente.
  await tester.pumpWidget(
    ProviderScope(
      overrides: [copiaDeLaLlaveProvider.overrideWith(() => _CopiaFija(estado))],
      child: MaterialApp(
        theme: temaClaro(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                key: const Key('qa_abrir_hoja'),
                onPressed: () => unawaited(
                  mostrarHojaInferior<void>(
                    context: context,
                    isScrollControlled: true,
                    enableDrag: false,
                    builder: (_) => const HojaCopiaDeLaLlave(),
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
  await tester.tap(_k('qa_abrir_hoja'));
  if (estado.confirmando) {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  } else {
    await tester.pumpAndSettle();
  }
}

/// Una conexión que cambia durante el test.
final class _MonitorMutable implements MonitorConectividad {
  _MonitorMutable(this.tipo);

  TipoConexion tipo;
  final _cambios = StreamController<TipoConexion>.broadcast();

  void poner(TipoConexion nuevo) {
    tipo = nuevo;
    _cambios.add(nuevo);
  }

  @override
  Future<TipoConexion> actual() async => tipo;

  @override
  Stream<TipoConexion> get cambios => _cambios.stream;
}

late DbLocalRepositoryEnMemoria _db;
late AuthRemoteDataSourceEnMemoria _remote;
late AppDatabase _base;

/// «Hoy» reducido a la franja, con la DB local de verdad: la copia caída sale de la revisión.
Future<ProviderContainer> _montarHoyConDb(
  WidgetTester tester, {
  TipoConexion conexion = TipoConexion.wifi,
  _MonitorMutable? monitor,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      dbLocalRepositoryProvider.overrideWithValue(_db),
      authRemoteDataSourceProvider.overrideWithValue(_remote),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalProvider.overrideWith(_DbControlable.new),
      monitorConectividadProvider.overrideWithValue(monitor ?? ConexionFija(conexion)),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
  container.read(passwordParaDbLocalProvider).olvidar();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: temaClaro(),
        home: const Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                SingleChildScrollView(child: FranjaCopiaDeLaLlave()),
                Expanded(child: Center(child: Text('Hoy'))),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  (container.read(dbLocalProvider.notifier) as _DbControlable).publicar(_base);
  await tester.pumpAndSettle();
  return container;
}

// ───────────────────── la app entera (contraseña de B·05) ─────────────────────

final _laDeLaBase = Uint8List.fromList(List<int>.filled(32, 9));

EnvoltorioDek _copia(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

final class _Buscador implements BuscadorDeLaCopiaDeLaLlave {
  _Buscador(this.resultado);

  BusquedaDeLaCopia resultado;

  @override
  Future<BusquedaDeLaCopia> buscar() async => resultado;
}

final class _Enlace implements AbridorEnlaceExterno {
  @override
  Future<bool> abrir(Uri enlace) async => true;
}

/// La app entera hasta «Confirmá tu contraseña» (B·05), con una copia en Drive que abre con
/// [_password] y es la llave de la base del teléfono.
Future<void> _hastaLaContrasena(WidgetTester tester) async {
  final db = DbLocalRepositoryEnMemoria()
    ..marca = MarcaDbLocal.puesta
    ..archivo = true
    ..claveDelArchivo = _laDeLaBase
    ..dekEnAlmacen = null
    ..envoltorio = null;
  final copia = _copia(1);
  db.envoltoriosDeDrive[copia] = (dek: _laDeLaBase, password: _password);
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalRepositoryProvider.overrideWithValue(db),
      abridorEnlaceExternoProvider.overrideWithValue(_Enlace()),
      buscadorDeLaCopiaDeLaLlaveProvider.overrideWithValue(
        _Buscador(CopiasDeLaLlaveEnDrive([copia])),
      ),
      servicioRecuperacionProvider.overrideWithValue(ServicioRecuperacionFalso()),
      recuperacionResueltaRepositoryProvider.overrideWithValue(ResueltaEnMemoria()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(_k('base_cerrada_recuperar'));
  await tester.tap(_k('base_cerrada_recuperar'));
  await tester.pumpAndSettle();
}

Future<void> _probar(WidgetTester tester, String password) async {
  await tester.enterText(_k('base_cerrada_password'), password);
  await tester.ensureVisible(_k('base_cerrada_abrir'));
  await tester.tap(_k('base_cerrada_abrir'));
  await tester.pumpAndSettle();
}

String _textoDelCampo(WidgetTester tester) =>
    tester.widget<TextField>(_k('base_cerrada_password')).controller!.text;

void main() {
  setUp(() {
    _db = dbLocalYaPreparada()
      ..abierta = true
      ..envoltorio = null;
    _remote = AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password});
    _base = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    addTearDown(_base.close);
  });

  group('QA #846 · vista 13 B · matriz de tamaños con la tipografía real', () {
    for (final MapEntry(key: rotulo, value: estado) in _estadosB.entries) {
      for (final tam in _tamanos) {
        for (final escala in _escalas) {
          testWidgets('$rotulo · ${_variante(tam, escala)}: entra sin desborde y se llega a cada '
              'botón', (tester) async {
            await _cargarFuentes(tester);
            await _ajustar(tester, tam, escala);
            await _montarB(tester, estado);
            await tester.pump();

            await _entra(tester, tam, donde: '$rotulo ${_variante(tam, escala)}');
            await _capturar(
              tester,
              find.byType(PreparacionDbLocalPage),
              '${_slug(rotulo)}_${_variante(tam, escala).replaceAll(' ', '_').replaceAll('×', 'x')}',
            );
          });
        }
      }

      testWidgets('$rotulo · 360x640 ×1: toque de 48 y etiquetas', (tester) async {
        await _cargarFuentes(tester);
        final handle = tester.ensureSemantics();
        await _ajustar(tester, const Size(360, 640), 1);
        await _montarB(tester, estado);
        await tester.pump();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }

    testWidgets('tema oscuro: los estados que se ven con más color (B·02, B·06, B·07, B·09, B·11) '
        'sin desborde', (tester) async {
      await _cargarFuentes(tester);
      final handle = tester.ensureSemantics();
      for (final rotulo in [
        '13B · 02 No abre',
        '13B · 06 Contraseña mal',
        '13B · 07 Abiertos',
        '13B · 09 Sin respaldo',
        '13B · 11 Sin conexión',
      ]) {
        await _ajustar(tester, const Size(360, 640), 1);
        await tester.pumpWidget(const SizedBox());
        await _montarB(tester, _estadosB[rotulo]!, oscuro: true);
        await tester.pump();
        await _entra(tester, const Size(360, 640), donde: 'oscuro $rotulo');
        await _capturar(tester, find.byType(PreparacionDbLocalPage), 'oscuro_${_slug(rotulo)}');
      }
      handle.dispose();
    });

    for (final tam in _tamanos) {
      for (final escala in _escalas) {
        testWidgets('13B · 10 Confirmar · ${_variante(tam, escala)}: la hoja entra y sus dos '
            'botones se alcanzan', (tester) async {
          await _cargarFuentes(tester);
          await _ajustar(tester, tam, escala);
          await _montarB(tester, const BaseCerradaSinRespaldo());
          await tester.pump();
          await tester.ensureVisible(_k('base_cerrada_empezar_de_nuevo'));
          await tester.tap(_k('base_cerrada_empezar_de_nuevo'));
          await tester.pumpAndSettle();

          expect(_k('base_cerrada_hoja'), findsOneWidget);
          await _entra(tester, tam, donde: '13B · 10 ${_variante(tam, escala)}');
          await tester.ensureVisible(_k('base_cerrada_confirmar_borrar'));
          await tester.ensureVisible(_k('base_cerrada_no_borrar'));
          await tester.pump();
          expect(
            tester.getRect(_k('base_cerrada_no_borrar')).bottom,
            lessThanOrEqualTo(tam.height),
          );
          await _capturar(
            tester,
            _k('base_cerrada_hoja'),
            '13b_10_${_variante(tam, escala).replaceAll(' ', '_').replaceAll('×', 'x')}',
          );
        });
      }
    }
  });

  group('QA #846 · vista 13 C · matriz de tamaños con la tipografía real', () {
    for (final MapEntry(key: rotulo, value: estado) in _estadosC.entries) {
      for (final tam in _tamanos) {
        for (final escala in _escalas) {
          testWidgets('$rotulo · ${_variante(tam, escala)}: la franja entra, «Confirmar ahora» se '
              'alcanza', (tester) async {
            await _cargarFuentes(tester);
            await _ajustar(tester, tam, escala);
            await _montarFranja(tester, estado);
            await tester.pump();

            await _entra(tester, tam, donde: '$rotulo ${_variante(tam, escala)}');
            expect(find.text('Hoy'), findsOneWidget, reason: 'la franja no tapa Hoy');
            await _capturar(
              tester,
              find.byType(Scaffold),
              '${_slug(rotulo)}_${_variante(tam, escala).replaceAll(' ', '_').replaceAll('×', 'x')}',
            );
          });
        }
      }
    }

    final hojas = <String, EstadoCopiaDeLaLlave>{
      '13C · 02 Hoja': const EstadoCopiaDeLaLlave(caida: true),
      '13C · 03 Equivocada': const EstadoCopiaDeLaLlave(
        caida: true,
        errorDeContrasena: FailureCredencialesInvalidas(),
      ),
      '13C · 03 Sin conexión': const EstadoCopiaDeLaLlave(
        caida: true,
        errorDeContrasena: FailureSinConexion(),
      ),
      '13C · 04 Confirmando': const EstadoCopiaDeLaLlave(caida: true, confirmando: true),
    };
    for (final MapEntry(key: rotulo, value: estado) in hojas.entries) {
      for (final tam in _tamanos) {
        for (final escala in _escalas) {
          testWidgets('$rotulo · ${_variante(tam, escala)}: la hoja entra y sus botones se '
              'alcanzan', (tester) async {
            await _cargarFuentes(tester);
            await _ajustar(tester, tam, escala);
            await _montarHoja(tester, estado);

            expect(_k('copia_llave_hoja'), findsOneWidget);
            await _entra(tester, tam, donde: '$rotulo ${_variante(tam, escala)}');
            await _capturar(
              tester,
              _k('copia_llave_hoja'),
              '${_slug(rotulo)}_${_variante(tam, escala).replaceAll(' ', '_').replaceAll('×', 'x')}',
            );
          });
        }
      }

      testWidgets('$rotulo · 360x640 ×1: toque de 48 y etiquetas', (tester) async {
        await _cargarFuentes(tester);
        final handle = tester.ensureSemantics();
        await _ajustar(tester, const Size(360, 640), 1);
        await _montarHoja(tester, estado);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  });

  group('QA #846 · contraste de los textos de la vista (cálculo con los colores del tema)', () {
    // `textContrastGuideline` mide píxeles: con la tipografía real y letra chica da cifras falsas
    // por el suavizado (2,3 para un gris que vale 5,3). Se calcula con los colores del tema.
    double razon(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final (mayor, menor) = la >= lb ? (la, lb) : (lb, la);
      return (mayor + 0.05) / (menor + 0.05);
    }

    for (final (nombre, tema) in [('claro', temaClaro()), ('oscuro', temaOscuro())]) {
      test('tema $nombre: el gris del eyebrow y de los apoyos, el texto de los avisos y el del '
          'botón que borra llegan a 4,5:1', () {
        final fondo = tema.scaffoldBackgroundColor;
        final superficie = tema.colorScheme.surface;
        final colores = tema.extension<ColoresColportaje>()!;
        expect(razon(colores.gris, fondo), greaterThanOrEqualTo(4.5), reason: 'gris sobre fondo');
        expect(razon(colores.gris, superficie), greaterThanOrEqualTo(4.5));
        expect(
          razon(tema.colorScheme.error, fondo),
          greaterThanOrEqualTo(4.5),
          reason: 'texto de error sobre fondo',
        );
        expect(
          razon(tema.colorScheme.onError, tema.colorScheme.error),
          greaterThanOrEqualTo(4.5),
          reason: '«Empezar de nuevo» (B·09)',
        );
        expect(
          razon(tema.colorScheme.onPrimary, tema.colorScheme.primary),
          greaterThanOrEqualTo(4.5),
          reason: '«Recuperar mis datos», «Abrir mis datos», «Confirmar»',
        );
      });
    }
  });

  group('QA #846 · con el teclado abierto (300 px) en 360x640', () {
    for (final escala in _escalas) {
      testWidgets('B·05/B·06 ×${escala.toInt()}: el campo queda sobre el teclado y «Abrir mis '
          'datos» se alcanza', (tester) async {
        await _cargarFuentes(tester);
        await _ajustar(tester, const Size(360, 640), escala);
        await _montarB(
          tester,
          const BaseCerradaPideContrasena(error: FailurePasswordNoAbreDatos()),
        );
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.tap(_k('base_cerrada_password'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        const libre = 640.0 - 300;
        final campo = tester.getRect(
          find.descendant(of: _k('base_cerrada_password'), matching: find.byType(EditableText)),
        );
        expect(campo.top, greaterThanOrEqualTo(0));
        expect(campo.bottom, lessThanOrEqualTo(libre), reason: 'el campo no queda tapado');
        await tester.ensureVisible(_k('base_cerrada_abrir'));
        await tester.pump();
        expect(tester.getRect(_k('base_cerrada_abrir')).bottom, lessThanOrEqualTo(libre));
        await _capturar(
          tester,
          find.byType(PreparacionDbLocalPage),
          'teclado_13b_06_x${escala.toInt()}',
        );
      });

      testWidgets(
        escala > 1
            ? 'QA #846: 13C·02 ×2 con el teclado abierto en 360x640 el campo de la hoja queda '
                  'detrás del teclado (la hoja no achica su alto con el teclado)'
            : '13C·02 ×1: la hoja con el campo enfocado deja el campo y «Confirmar» sobre el '
                  'teclado',
        (tester) async {
          await _cargarFuentes(tester);
          await _ajustar(tester, const Size(360, 640), escala);
          await _montarHoja(tester, const EstadoCopiaDeLaLlave(caida: true));
          await tester.tap(_k('copia_llave_password'));
          await tester.pumpAndSettle();
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          const libre = 640.0 - 300;
          final campo = tester.getRect(
            find.descendant(of: _k('copia_llave_password'), matching: find.byType(EditableText)),
          );
          expect(campo.top, greaterThanOrEqualTo(0));
          expect(campo.bottom, lessThanOrEqualTo(libre), reason: 'el campo no queda tapado');
          await tester.ensureVisible(_k('copia_llave_confirmar'));
          await tester.pump();
          expect(tester.getRect(_k('copia_llave_confirmar')).bottom, lessThanOrEqualTo(libre));
          await _capturar(tester, _k('copia_llave_hoja'), 'teclado_13c_02_x${escala.toInt()}');
        },
        skip: escala > 1 ? _skipHallazgos : false,
      );
    }
  });

  group('QA #846 · la contraseña de «Confirmá tu contraseña» (B·05/B·06)', () {
    testWidgets('solo espacios: se prueba como cualquier contraseña, dice que no abre y el campo '
        'no se pierde', (tester) async {
      await _hastaLaContrasena(tester);

      await _probar(tester, '   ');

      expect(
        find.text('Esa contraseña no abre la copia. Probá de nuevo con la de tu cuenta.'),
        findsOneWidget,
      );
      expect(_textoDelCampo(tester), '   ', reason: 'lo tipeado no se pierde tras el error');
      expect(tester.takeException(), isNull);
    });

    testWidgets('un pegado de 5000 caracteres con emoji: no revienta, dice que no abre y se puede '
        'volver a probar con la buena', (tester) async {
      await _cargarFuentes(tester);
      await _ajustar(tester, const Size(360, 640), 1);
      await _hastaLaContrasena(tester);

      final largo = 'Ñandú-😀-'.padRight(5000, 'x');
      await _probar(tester, largo);

      expect(
        find.text('Esa contraseña no abre la copia. Probá de nuevo con la de tu cuenta.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      expect(_textoDelCampo(tester), largo, reason: 'lo tipeado no se pierde tras el error');

      await _probar(tester, _password);
      expect(find.text('Tus datos están de vuelta'), findsOneWidget);
    });

    testWidgets('contraseña mal y después la buena: el error se va y abre', (tester) async {
      await _hastaLaContrasena(tester);

      await _probar(tester, 'otra');
      expect(find.textContaining('no abre la copia'), findsOneWidget);
      await _probar(tester, _password);

      expect(find.textContaining('no abre la copia'), findsNothing);
      expect(find.text('Abrimos tus datos como estaban'), findsOneWidget);
    });
  });

  group('QA #846 · casos de la copia de la llave (sección C) con la DB local real', () {
    testWidgets('con señal la franja sale: la contraseña se pide con «Confirmar ahora»', (
      tester,
    ) async {
      await _montarHoyConDb(tester);

      expect(_k('copia_llave_franja'), findsOneWidget);
      expect(find.text('Confirmar ahora'), findsOneWidget);
    });

    testWidgets(
      'QA #846: P4 (1) del 04/12 sin aplicar: sin señal la franja de «Hoy» sigue pidiendo la '
      'contraseña (la HU: «sin señal me la pide cuando haya»; decisión: la franja solo con señal)',
      (tester) async {
        await _montarHoyConDb(tester, conexion: TipoConexion.sinConexion);

        expect(_k('copia_llave_franja'), findsNothing, reason: 'sin señal no se pide');
        expect(find.text('Confirmar ahora'), findsNothing);
      },
      skip: _skipHallazgos,
    );

    testWidgets(
      'QA #846: P4 (1) del 04/12 sin aplicar: la franja que estaba y se queda sin señal se va, y '
      'vuelve al volver la señal',
      (tester) async {
        // Con señal sale; la conexión cae: la franja se oculta (la decisión pide «solo con señal»).
        final monitor = _MonitorMutable(TipoConexion.wifi);
        await _montarHoyConDb(tester, monitor: monitor);
        expect(_k('copia_llave_franja'), findsOneWidget);
        monitor.poner(TipoConexion.sinConexion);
        await tester.pumpAndSettle();

        expect(_k('copia_llave_franja'), findsNothing);
        monitor.poner(TipoConexion.wifi);
        await tester.pumpAndSettle();
        expect(_k('copia_llave_franja'), findsOneWidget, reason: 'vuelve con la señal');
      },
      skip: _skipHallazgos,
    );
  });

  group('QA #846 · fecha del respaldo en B·08 (P4 (3) del 04/12)', () {
    Future<void> montar(WidgetTester tester, DateTime fecha) async {
      await _ajustar(tester, const Size(412, 915), 1);
      await _montarB(tester, BaseCerradaRestaurar(fecha));
      await tester.pump();
    }

    testWidgets(
      'QA #846: P4 (3) sin aplicar: un respaldo de ayer a las 21:00 dice «ayer 21:00», como el '
      'diseño',
      (tester) async {
        final n = DateTime.now();
        await montar(tester, DateTime(n.year, n.month, n.day - 1, 21));

        expect(find.text('ayer 21:00'), findsOneWidget);
        expect(find.textContaining('después de ayer a las 21:00'), findsOneWidget);
      },
      skip: _skipHallazgos,
    );

    testWidgets('QA #846: P4 (3) sin aplicar: un respaldo de hoy dice «hoy HH:mm»', (tester) async {
      final n = DateTime.now();
      await montar(tester, DateTime(n.year, n.month, n.day, 0, 5));

      expect(find.text('hoy 00:05'), findsOneWidget);
    }, skip: _skipHallazgos);

    testWidgets('un respaldo de hace 3 días sigue con la fecha absoluta', (tester) async {
      final n = DateTime.now();
      final vieja = DateTime(n.year, n.month, n.day - 3, 21);
      await montar(tester, vieja);

      expect(find.textContaining('/'), findsWidgets);
      expect(find.textContaining('ayer'), findsNothing);
      expect(find.textContaining('hoy 21:00'), findsNothing);
    });
  });
}
