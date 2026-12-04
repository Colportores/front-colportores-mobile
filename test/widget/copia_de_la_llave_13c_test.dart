// Vista 13, sección C «Copia llave» (HU-AUTH-009, #283): con la DB abierta y la copia de la llave
// faltante o dañada, «Hoy» lleva una franja que pide la contraseña sin bloquear nada. Un test por
// artboard (13C·01 a 13C·06) con su texto literal, y los casos límite: doble toque, falla a mitad,
// dos intentos seguidos, salir y entrar, contraseña vacía, sin conexión, 200 % a 320 dp y
// accesibilidad. 13C·07 («Borrar datos locales») está en borrar_datos_locales_page_test.dart.
import 'dart:async';

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/notificaciones/permiso_notificaciones_sistema.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/sesion.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/copia_de_la_llave_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/widgets/franja_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/inicio/presentation/pages/inicio_page.dart';
import 'package:colportores_mobile/features/jornada/data/datasources/fakes/jornada_local_data_source_en_memoria.dart';
import 'package:colportores_mobile/features/jornada/domain/services/disparador_backup.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/logger_mudo.dart';
import '../helpers/mapa_base_falso.dart' show overridesPestanaMapa;
import '../helpers/notificaciones_arnes.dart';

const _email = 'lucia.silva@correo.com';
const _password = 'Secreto123';

/// La DB local que el test abre y cierra a mano (como la inicialización y el cierre de sesión).
class _DbControlable extends DbLocalNotifier {
  @override
  AppDatabase? build() => null;

  void publicar(AppDatabase? db) => state = db;
}

late DbLocalRepositoryEnMemoria _db;
late AuthRemoteDataSourceEnMemoria _remote;
late AppDatabase _base;

Finder _k(String clave) => find.byKey(Key(clave));
Finder get _franja => _k('copia_llave_franja');
Finder get _hoja => _k('copia_llave_hoja');
Finder get _confirmarAhora =>
    find.descendant(of: _k('copia_llave_pedido'), matching: _k('aviso_drive_accion'));

Future<ProviderContainer> _montar(
  WidgetTester tester, {
  bool abrirDb = true,
  double escala = 1,
  Stream<TipoConexion>? conexion,
  Size tam = const Size(412, 915),
}) async {
  tester.view.physicalSize = tam;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      dbLocalRepositoryProvider.overrideWithValue(_db),
      authRemoteDataSourceProvider.overrideWithValue(_remote),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalProvider.overrideWith(_DbControlable.new),
      if (conexion != null) conexionProvider.overrideWith((ref) => conexion),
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        // Como la franja de avisos de Hoy: con tope de alto y scroll (`_FranjaDeAvisos`).
        home: Scaffold(
          body: SafeArea(
            child: Builder(
              builder: (context) => Column(
                children: [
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
  if (abrirDb) await _publicar(tester, container, _base);
  return container;
}

Future<void> _publicar(WidgetTester tester, ProviderContainer container, AppDatabase? db) async {
  (container.read(dbLocalProvider.notifier) as _DbControlable).publicar(db);
  await tester.pumpAndSettle();
}

Future<void> _abrirHoja(WidgetTester tester) async {
  // Con texto grande la franja (con tope de alto) se scrollea: se trae el botón a la vista.
  await tester.ensureVisible(_confirmarAhora);
  await tester.pump();
  await tester.tap(_confirmarAhora);
  await tester.pumpAndSettle();
}

Future<void> _escribirYConfirmar(WidgetTester tester, String password, {bool settle = true}) async {
  await tester.enterText(_k('copia_llave_password'), password);
  // Con texto grande el botón puede quedar abajo, dentro del scroll de la hoja.
  await tester.ensureVisible(_k('copia_llave_confirmar'));
  await tester.pump();
  await tester.tap(_k('copia_llave_confirmar'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
}

bool _habilitado(WidgetTester tester, String clave) =>
    tester.widget<FilledButton>(_k(clave)).onPressed != null;

Finder _regionViva(Finder de) => find.descendant(
  of: de,
  matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
);

void main() {
  setUp(() {
    _db = dbLocalYaPreparada()
      ..abierta = true
      ..envoltorio = null;
    _remote = AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password});
    _base = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    addTearDown(_base.close);
  });

  group('13C · 01 Franja en Hoy', () {
    testWidgets(
      '13C · 01 dada la DB abierta sin la copia de la llave, cuando se abre Hoy, entonces '
      'la franja pide la contraseña con «Confirmar ahora»',
      (tester) async {
        await _montar(tester);

        expect(_franja, findsOneWidget);
        expect(find.text('Confirmá tu contraseña para proteger tus datos.'), findsOneWidget);
        expect(find.text('Confirmar ahora'), findsOneWidget);
        expect(find.text('Hoy'), findsOneWidget, reason: 'no bloquea: Hoy sigue a la vista');
        expect(_k('copia_llave_error'), findsNothing);
      },
    );

    testWidgets('13C · 01 dada la copia dañada, cuando se abre Hoy, entonces también la pide', (
      tester,
    ) async {
      _db.envoltorio = (dek: _db.dekEnAlmacen!, password: _password);
      _db.envoltorioDanado = true;
      await _montar(tester);

      expect(_franja, findsOneWidget);
    });

    testWidgets('13C · 01 dado que no hay señal, cuando se abre Hoy, entonces la franja no sale y '
        'vuelve sola al volver la señal (HU: «sin señal, me la pide cuando haya»)', (tester) async {
      final cambios = StreamController<TipoConexion>();
      addTearDown(cambios.close);
      await _montar(tester, conexion: cambios.stream);
      cambios.add(TipoConexion.sinConexion);
      await tester.pumpAndSettle();

      expect(_franja, findsNothing);
      expect(find.text('Confirmar ahora'), findsNothing);
      expect(_db.envoltorio, isNull, reason: 'seguir sin señal no toca la copia');

      cambios.add(TipoConexion.wifi);
      await tester.pumpAndSettle();

      expect(_franja, findsOneWidget);
      expect(find.text('Confirmá tu contraseña para proteger tus datos.'), findsOneWidget);

      cambios.add(TipoConexion.sinConexion);
      await tester.pumpAndSettle();
      expect(_franja, findsNothing);

      cambios.add(TipoConexion.datosMoviles);
      await tester.pumpAndSettle();
      expect(_franja, findsOneWidget);
    });

    testWidgets('13C · 01 dada la copia sana, cuando se abre Hoy, entonces no hay franja', (
      tester,
    ) async {
      _db.envoltorio = (dek: _db.dekEnAlmacen!, password: _password);
      await _montar(tester);

      expect(_franja, findsNothing);
      expect(find.text('Confirmar ahora'), findsNothing);
    });

    testWidgets('13C · 01 dado que la DB no está abierta, cuando se abre Hoy, entonces no hay '
        'franja ni revisión', (tester) async {
      await _montar(tester, abrirDb: false);

      expect(_franja, findsNothing);
      expect(_db.llamadas, isNot(contains('estado')));
    });

    testWidgets('13C · 01 dado que el estado no se puede leer, cuando se abre Hoy, entonces no hay '
        'franja (nunca falla)', (tester) async {
      _db.fallas['estado'] = const FailureAlmacenSeguro();
      await _montar(tester);

      expect(_franja, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('13C · 02 Hoja para confirmar', () {
    testWidgets(
      '13C · 02 cuando toca «Confirmar ahora», entonces la hoja pide la contraseña con el '
      'título, la explicación, «Confirmar» y «Cancelar»',
      (tester) async {
        await _montar(tester);
        await _abrirHoja(tester);

        expect(_hoja, findsOneWidget);
        final titulo = find.descendant(
          of: _hoja,
          matching: find.text('Confirmá tu contraseña para proteger tus datos.'),
        );
        expect(titulo, findsOneWidget);
        expect(tester.getSemantics(titulo), isSemantics(isHeader: true));
        expect(
          find.text(
            'Rehacemos la copia de la llave que te deja abrir tus datos si el teléfono pierde la '
            'suya. Podés seguir trabajando igual.',
          ),
          findsOneWidget,
        );
        expect(find.text('CONTRASEÑA'), findsOneWidget);
        expect(find.text('Confirmar'), findsOneWidget);
        expect(find.text('Cancelar'), findsOneWidget);
        expect(_habilitado(tester, 'copia_llave_confirmar'), isTrue);
      },
    );

    testWidgets('13C · 02 cuando toca «Cancelar», entonces la hoja se cierra, la franja sigue y no '
        'se tocó nada', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);

      await tester.tap(_k('copia_llave_cancelar'));
      await tester.pumpAndSettle();

      expect(_hoja, findsNothing);
      expect(_franja, findsOneWidget);
      expect(_db.envoltorio, isNull);
    });

    testWidgets('13C · 02 doble toque en «Confirmar ahora» abre una sola hoja', (tester) async {
      await _montar(tester);

      await tester.tap(_confirmarAhora);
      await tester.tap(_confirmarAhora, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(_hoja, findsOneWidget);
      await tester.tap(_k('copia_llave_cancelar'));
      await tester.pumpAndSettle();
      expect(_hoja, findsNothing, reason: 'no queda otra hoja debajo');
    });

    testWidgets('13C · 02 «Mostrar contraseña» muestra y oculta lo escrito', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);
      bool oculta() => tester.widget<TextField>(_k('copia_llave_password')).obscureText;
      expect(oculta(), isTrue);

      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pump();
      expect(oculta(), isFalse);

      await tester.tap(find.byTooltip('Ocultar contraseña'));
      await tester.pump();
      expect(oculta(), isTrue);
    });
  });

  group('13C · 03 Contraseña equivocada', () {
    testWidgets('13C · 03 dada otra contraseña, cuando confirma, entonces el error va debajo del '
        'campo, la hoja sigue y no se rehace nada', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);

      await _escribirYConfirmar(tester, 'otra-Clave1');

      expect(
        find.text('Esa no es tu contraseña. Probá de nuevo, o tocá «Cancelar» y seguí trabajando.'),
        findsOneWidget,
      );
      expect(_hoja, findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(_habilitado(tester, 'copia_llave_confirmar'), isTrue);
      expect(_db.envoltorio, isNull);
    });

    testWidgets('13C · 03 dos intentos seguidos: equivocada y después la correcta, entonces queda '
        'protegida', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);

      await _escribirYConfirmar(tester, 'otra-Clave1');
      await _escribirYConfirmar(tester, _password);

      expect(_hoja, findsNothing);
      expect(_franja, findsNothing);
      expect(_db.envoltorio!.password, _password);
    });

    testWidgets('13C · 03 dada la contraseña vacía, cuando confirma, entonces pide que la ingrese '
        'sin ir al servidor', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);

      await _escribirYConfirmar(tester, '');

      expect(find.text('Ingresá tu contraseña'), findsOneWidget);
      expect(_hoja, findsOneWidget);
      expect(_db.llamadas, isNot(contains('envolver')));
    });

    testWidgets('13C · 03 sin conexión, cuando confirma, entonces dice para qué hace falta y la '
        'hoja sigue (para confirmar: texto que el diseño no dibuja)', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);
      _remote.simularSinConexion = true;

      await _escribirYConfirmar(tester, _password);

      expect(find.text('Necesitás conexión para confirmar tu contraseña.'), findsOneWidget);
      expect(_hoja, findsOneWidget);
      expect(find.text('Confirmando…'), findsNothing);
      expect(_db.envoltorio, isNull);
    });

    testWidgets('13C · 03 al reabrir la hoja después de un error, arranca sin el error', (
      tester,
    ) async {
      await _montar(tester);
      await _abrirHoja(tester);
      await _escribirYConfirmar(tester, 'otra-Clave1');
      await tester.tap(_k('copia_llave_cancelar'));
      await tester.pumpAndSettle();

      await _abrirHoja(tester);

      expect(find.textContaining('Esa no es tu contraseña'), findsNothing);
    });
  });

  group('13C · 04 Confirmando', () {
    testWidgets('13C · 04 mientras confirma, el botón dice «Confirmando…» y está apagado, no hay '
        '«Cancelar», atrás no cierra y un segundo toque no manda otro pedido', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);
      final espera = Completer<void>();
      _db.argon2idPendiente = espera;

      await _escribirYConfirmar(tester, _password, settle: false);

      expect(find.text('Confirmando…'), findsOneWidget);
      expect(_habilitado(tester, 'copia_llave_confirmar'), isFalse);
      expect(_k('copia_llave_cancelar'), findsNothing);
      await tester.tap(_k('copia_llave_confirmar'), warnIfMissed: false);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_hoja, findsOneWidget, reason: 'no se cierra mientras confirma');

      espera.complete();
      await tester.pumpAndSettle();

      expect(_hoja, findsNothing);
      expect(_db.aEnvolver, hasLength(1), reason: 'un solo pedido');
    });

    testWidgets('13C · 04 dada la DB que se cierra mientras confirma (salir), entonces la hoja se '
        'va y nada queda en «Confirmando…»', (tester) async {
      final container = await _montar(tester);
      await _abrirHoja(tester);
      final espera = Completer<void>();
      _remote.demoraIniciarSesion = espera;

      await _escribirYConfirmar(tester, _password, settle: false);
      expect(find.text('Confirmando…'), findsOneWidget);
      (container.read(dbLocalProvider.notifier) as _DbControlable).publicar(null);
      await tester.pump();
      espera.complete();
      await tester.pumpAndSettle();

      expect(_hoja, findsNothing);
      expect(_franja, findsNothing);
      expect(find.text('Confirmando…'), findsNothing);
      expect(container.read(copiaDeLaLlaveProvider).confirmando, isFalse);
    });
  });

  group('13C · 05 Listo', () {
    testWidgets('13C · 05 dada la contraseña de la cuenta, cuando confirma, entonces la hoja se '
        'cierra, la franja se va, avisa «Listo» y la copia queda rehecha', (tester) async {
      final container = await _montar(tester);
      await _abrirHoja(tester);

      await _escribirYConfirmar(tester, _password);

      expect(_hoja, findsNothing);
      expect(_franja, findsNothing);
      expect(find.text('Listo: tus datos quedaron protegidos.'), findsOneWidget);
      expect(_db.envoltorio!.password, _password);
      expect(_db.envoltorio!.dek, _db.dekEnAlmacen);
      expect(container.read(passwordParaDbLocalProvider).actual, isNull, reason: 'se olvida');
    });
  });

  group('13C · 06 No se pudo', () {
    testWidgets('13C · 06 dado que rehacer falla por otra cosa, cuando confirma, entonces la hoja '
        'se cierra y arriba de la franja va el error como región viva', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);
      _db.fallas['envolver'] = const FailureSinEspacio();

      await _escribirYConfirmar(tester, _password);

      expect(_hoja, findsNothing);
      const error =
          'No pudimos confirmar tu contraseña. Seguí trabajando y probá de nuevo con «Confirmar '
          'ahora».';
      expect(find.text(error), findsOneWidget);
      expect(_regionViva(_k('copia_llave_error')), findsWidgets);
      expect(find.text('Confirmar ahora'), findsOneWidget);
      expect(
        tester.getTopLeft(_k('copia_llave_error')).dy,
        lessThan(tester.getTopLeft(_k('copia_llave_pedido')).dy),
        reason: 'el error va arriba de la franja',
      );
    });

    testWidgets('13C · 06 después del error, «Confirmar ahora» vuelve a probar y lo deja '
        'protegido', (tester) async {
      await _montar(tester);
      await _abrirHoja(tester);
      _db.fallas['envolver'] = const FailureSinEspacio();
      await _escribirYConfirmar(tester, _password);

      _db.fallas.remove('envolver');
      await _abrirHoja(tester);
      expect(_k('copia_llave_error'), findsNothing, reason: 'la hoja arranca limpia');
      await _escribirYConfirmar(tester, _password);

      expect(_franja, findsNothing);
      expect(_db.envoltorio!.password, _password);
    });
  });

  group('salir y entrar', () {
    testWidgets('dado que no completó el pedido, cuando la DB se cierra y se vuelve a abrir, '
        'entonces lo vuelve a pedir', (tester) async {
      final container = await _montar(tester);
      expect(_franja, findsOneWidget);

      await _publicar(tester, container, null);
      expect(_franja, findsNothing);

      final otra = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
      addTearDown(otra.close);
      await _publicar(tester, container, otra);
      expect(_franja, findsOneWidget);
    });

    testWidgets('dada la copia rehecha, cuando la DB se vuelve a abrir, entonces no la pide', (
      tester,
    ) async {
      final container = await _montar(tester);
      await _abrirHoja(tester);
      await _escribirYConfirmar(tester, _password);
      await _publicar(tester, container, null);

      final otra = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
      addTearDown(otra.close);
      await _publicar(tester, container, otra);

      expect(_franja, findsNothing);
    });
  });

  group('texto grande y accesibilidad', () {
    testWidgets('a 200 % en 320 dp: la franja, la hoja y el error se leen enteros sin overflow', (
      tester,
    ) async {
      await _montar(tester, escala: 2, tam: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await _abrirHoja(tester);
      await _escribirYConfirmar(tester, 'otra-Clave1');

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Esa no es tu contraseña'), findsOneWidget);
      final error = tester.widget<TextField>(_k('copia_llave_password'));
      expect(error.decoration!.errorMaxLines, greaterThanOrEqualTo(6));
    });

    testWidgets('a 200 % en 320 dp: el error 13C·06 y la franja sin overflow', (tester) async {
      await _montar(tester, escala: 2, tam: const Size(320, 640));
      await _abrirHoja(tester);
      _db.fallas['envolver'] = const FailureSinEspacio();
      await _escribirYConfirmar(tester, _password);

      expect(tester.takeException(), isNull);
      expect(_k('copia_llave_error'), findsOneWidget);
    });

    testWidgets('la franja y la hoja cumplen las guías: toques de 48 y con nombre', (tester) async {
      final handle = tester.ensureSemantics();
      await _montar(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await _abrirHoja(tester);
      await _escribirYConfirmar(tester, 'otra-Clave1');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('montada en Hoy (InicioPage)', () {
    final sesion = Sesion(
      usuarioId: 'u-1',
      email: _email,
      accessToken: 'token',
      expiraEn: DateTime.utc(2030),
    );

    Future<void> montarInicio(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(tester.view.resetViewInsets);
      final telefono = Telefono(estado: EstadoSistemaNotificaciones.activadas);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jornadaLocalDataSourceProvider.overrideWithValue(JornadaLocalDataSourceEnMemoria()),
            disparadorBackupProvider.overrideWithValue(_BackupFalso()),
            relojJornadaProvider.overrideWithValue(() => DateTime(2026, 11, 10, 9, 30)),
            ...overridesPestanaMapa(),
            ...telefono.overrides,
            copiaDeLaLlaveProvider.overrideWith(_CopiaCaida.new),
          ],
          child: MaterialApp(
            theme: temaClaro(),
            home: InicioPage(sesion: sesion),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('13C · 01 con la copia caída la franja está en Hoy; con el teclado abierto no se '
        'dibuja, como los demás avisos', (tester) async {
      await montarInicio(tester);

      expect(_franja, findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      expect(_franja, findsNothing);
    });
  });
}

final class _BackupFalso implements DisparadorBackup {
  @override
  Future<void> solicitar(String colportorId) async {}
}

/// La copia caída sin revisar nada (para montar «Hoy» de verdad sin la DB).
class _CopiaCaida extends CopiaDeLaLlaveNotifier {
  @override
  EstadoCopiaDeLaLlave build() => const EstadoCopiaDeLaLlave(caida: true);
}
