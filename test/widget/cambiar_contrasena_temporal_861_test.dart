// #861 — vista 43 «Cambiá tu contraseña» (primer acceso con contraseña temporal). Un grupo por
// artboard (A·01 a A·11) con sus textos literales, los casos límite (doble toque, falla a mitad,
// atrás, texto al 200 %) y la raíz de la app: la pantalla va antes que cualquier otra, no se saltea
// y al reabrir sin conexión vuelve.
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/core/secure_storage/secure_storage_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/contrasena_temporal_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/recuperacion_password_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/turno_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cambiar_contrasena_temporal_use_case.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/cambiar_contrasena_temporal_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/contrasena_temporal_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';

const _usuario = 'usuario-a';
const _temporal = 'Temporal1';

final class _CambioFalso implements RecuperacionPasswordRepository {
  int pedidos = 0;
  Failure? falla;
  Completer<void>? pendiente;

  @override
  String? usuarioId = _usuario;

  @override
  Stream<EnlaceRecuperacion> get enlaces => const Stream.empty();

  @override
  Future<Either<Failure, Unit>> actualizarPassword(String nueva) async {
    pedidos++;
    await pendiente?.future;
    if (falla case final f?) return Left(f);
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> cerrarTodasLasSesiones() async => const Right(unit);

  @override
  Future<Either<Failure, Unit>> abandonar() async => const Right(unit);

  @override
  bool get otrasSesionesSinCerrar => false;

  @override
  Future<Either<Failure, Unit>> cerrarOtrasSesionesPendientes(String usuarioId) async =>
      const Right(unit);
}

late _CambioFalso _cambio;
late StreamController<TipoConexion> _conexion;
late ProviderContainer _container;

Finder get _guardar => find.byKey(const Key('contrasena_temporal_guardar'));
Finder get _nueva => find.byKey(const Key('contrasena_temporal_nueva'));
Finder get _repetida => find.byKey(const Key('contrasena_temporal_repetida'));
Finder _req(String cual) => find.byKey(Key('contrasena_temporal_req_$cual'));

bool _habilitado(WidgetTester tester) => tester.widget<FilledButton>(_guardar).onPressed != null;

String _etiqueta(WidgetTester tester, Finder f) => tester.getSemantics(f).label;

Future<void> _montar(WidgetTester tester, {String? temporal = _temporal}) async {
  _container = ProviderContainer(
    overrides: [
      conexionProvider.overrideWith((ref) => _conexion.stream),
      contrasenaTemporalRepositoryProvider.overrideWithValue(
        ContrasenaTemporalRepositoryImpl(
          ContrasenaTemporalEnMemoria(debenCambiar: {_usuario}),
          AlmacenSeguroEnMemoria(),
        ),
      ),
      cambiarContrasenaTemporalUseCaseProvider.overrideWith(
        (ref) => CambiarContrasenaTemporalUseCase(
          _cambio,
          DbLocalRepositoryEnMemoria(),
          TurnoDbLocal(),
          ref.watch(contrasenaTemporalRepositoryProvider),
        ),
      ),
    ],
  );
  addTearDown(_container.dispose);
  if (temporal != null) _container.read(passwordParaDbLocalProvider).recordar(temporal);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: _container,
      child: MaterialApp(
        theme: temaClaro(),
        home: const CambiarContrasenaTemporalPage(usuarioId: _usuario),
      ),
    ),
  );
  _conexion.add(TipoConexion.wifi);
  await tester.pumpAndSettle();
}

Future<void> _completar(WidgetTester tester, String nueva, {String? repetida}) async {
  await tester.enterText(_nueva, nueva);
  await tester.enterText(_repetida, repetida ?? nueva);
  await tester.pump();
}

Future<void> _tocarGuardar(WidgetTester tester) async {
  await tester.ensureVisible(_guardar);
  await tester.tap(_guardar);
}

void main() {
  setUp(() {
    _cambio = _CambioFalso();
    _conexion = StreamController<TipoConexion>.broadcast();
  });

  tearDown(() => _conexion.close());

  group('A·01 al entrar', () {
    testWidgets('dado el primer acceso, muestra el formulario con sus textos, los requisitos '
        'neutros, «Cerrar sesión» y sin flecha atrás; «Guardar contraseña» apagado', (
      tester,
    ) async {
      await _montar(tester);

      expect(find.text('PRIMER ACCESO'), findsOneWidget);
      expect(find.text('Cambiá tu contraseña'), findsOneWidget);
      expect(
        find.text(
          'Entraste con una contraseña temporal. Elegí una tuya para seguir: la temporal deja de '
          'servir.',
        ),
        findsOneWidget,
      );
      for (final r in ['largo', 'mayuscula', 'numero', 'distinta']) {
        expect(_etiqueta(tester, _req(r)), endsWith('no cumple'));
      }
      expect(find.text('Distinta de la temporal'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(_habilitado(tester), isFalse);
    });
  });

  group('A·02 lista para guardar', () {
    testWidgets(
      'dada una contraseña válida repetida igual, se tilda todo, dice qué pasa al guardar '
      'y habilita el botón',
      (tester) async {
        await _montar(tester);
        await _completar(tester, 'NuevaClave1');

        for (final r in ['largo', 'mayuscula', 'numero', 'distinta']) {
          expect(_etiqueta(tester, _req(r)), endsWith(': cumple'));
        }
        expect(find.text('REPETIR CONTRASEÑA · ✓ COINCIDEN'), findsOneWidget);
        expect(
          find.text(
            'Desde ahora entrás con esta contraseña, en este teléfono y en cualquier otro.',
          ),
          findsOneWidget,
        );
        expect(_habilitado(tester), isTrue);
      },
    );
  });

  group('A·03 contraseña débil', () {
    testWidgets('marca con ✕ y texto lo que falta y deja el botón apagado', (tester) async {
      await _montar(tester);
      await _completar(tester, 'abcde');

      expect(_etiqueta(tester, _req('largo')), contains('faltan 3'));
      expect(_etiqueta(tester, _req('mayuscula')), endsWith('no cumple'));
      expect(_etiqueta(tester, _req('numero')), endsWith('no cumple'));
      expect(find.text('✕'), findsNWidgets(3));
      expect(_habilitado(tester), isFalse);
    });
  });

  group('A·04 no coinciden', () {
    testWidgets('no avisa mientras escribe; al confirmar desde el teclado dice qué hacer', (
      tester,
    ) async {
      await _montar(tester);
      await _completar(tester, 'NuevaClave1', repetida: 'NuevaClave');
      const aviso = 'Las contraseñas no coinciden. Escribila igual en los dos campos.';
      expect(find.text(aviso), findsNothing);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(find.text(aviso), findsOneWidget);
      expect(_habilitado(tester), isFalse);
    });
  });

  group('A·05 igual a la temporal', () {
    testWidgets('la app reconoce la temporal del login: ✕ en «Distinta de la temporal» y no deja '
        'guardar', (tester) async {
      await _montar(tester);
      await _completar(tester, _temporal);

      expect(_etiqueta(tester, _req('distinta')), endsWith('no cumple'));
      expect(_habilitado(tester), isFalse);
    });

    testWidgets('sin la temporal en memoria, el servidor la rechaza (same_password): el aviso lo '
        'dice, el requisito pasa a ✕ y el foco vuelve al primer campo', (tester) async {
      _cambio.falla = const FailureValidacion(
        campos: {'password': 'Tiene que ser distinta de la anterior.'},
      );
      await _montar(tester, temporal: null);
      await _completar(tester, _temporal);
      expect(_habilitado(tester), isTrue);

      await _tocarGuardar(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('Esa es la contraseña temporal. Elegí una distinta para seguir.'),
        findsOneWidget,
      );
      expect(_etiqueta(tester, _req('distinta')), endsWith('no cumple'));
      expect(tester.widget<TextField>(_nueva).focusNode!.hasFocus, isTrue);
      expect(_habilitado(tester), isFalse);
    });
  });

  group('A·06 guardando', () {
    testWidgets('muestra «Guardando…» y por qué tarda, apaga «Cerrar sesión» y un doble toque '
        'manda un solo pedido', (tester) async {
      _cambio.pendiente = Completer<void>();
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await _tocarGuardar(tester);
      await tester.tap(_guardar, warnIfMissed: false);
      await tester.pump();

      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        find.text(
          'Estamos protegiendo tus datos con la contraseña nueva. Puede tardar unos segundos: no '
          'cierres la app.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('contrasena_temporal_cerrar_sesion')))
            .onPressed,
        isNull,
      );
      expect(_cambio.pedidos, 1);

      _cambio.pendiente!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('A·07 sin conexión', () {
    testWidgets(
      'dado que la pantalla se abre sin conexión, lo dice y qué hacer; el aviso se va solo '
      'cuando vuelve',
      (tester) async {
        await _montar(tester);
        _conexion.add(TipoConexion.sinConexion);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_guardar);
        await tester.pumpAndSettle();

        expect(find.text('Necesitás conexión para cambiar la contraseña'), findsOneWidget);
        expect(
          find.text(
            'Conectate a internet (datos o wifi) y tocá «Guardar contraseña». No perdés lo que '
            'escribiste.',
          ),
          findsOneWidget,
        );

        _conexion.add(TipoConexion.wifi);
        await tester.pumpAndSettle();
        expect(find.text('Necesitás conexión para cambiar la contraseña'), findsNothing);
      },
    );

    testWidgets('dado que se corta al guardar, lo escrito se conserva y el botón vuelve a '
        'habilitarse', (tester) async {
      _cambio.falla = const FailureSinConexion();
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await _tocarGuardar(tester);
      await tester.pumpAndSettle();

      expect(find.text('Necesitás conexión para cambiar la contraseña'), findsOneWidget);
      expect(tester.widget<TextField>(_nueva).controller!.text, 'NuevaClave1');
      expect(_habilitado(tester), isTrue);
      expect(find.text('Guardando…'), findsNothing);

      // Reintento con conexión: sale bien.
      _cambio.falla = null;
      _conexion.add(TipoConexion.sinConexion);
      await tester.pump();
      _conexion.add(TipoConexion.wifi);
      await tester.pumpAndSettle();
      expect(find.text('Necesitás conexión para cambiar la contraseña'), findsNothing);
      await _tocarGuardar(tester);
      await tester.pumpAndSettle();
      expect(_container.read(franjaContrasenaCambiadaProvider), isNotNull);
    });
  });

  group('A·08 error', () {
    testWidgets('dado un error del servidor, dice qué hacer y el botón vuelve a habilitarse', (
      tester,
    ) async {
      _cambio.falla = const FailureServidor(status: 500);
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await _tocarGuardar(tester);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No pudimos guardar la contraseña. Probá de nuevo en unos minutos; si sigue, avisale a '
          'tu coordinador.',
        ),
        findsOneWidget,
      );
      expect(_habilitado(tester), isTrue);
    });
  });

  group('A·09 éxito', () {
    testWidgets('al guardar entra directo: baja la marca, pide la franja y la preparación de la '
        'base pendiente usa la contraseña nueva', (tester) async {
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await _tocarGuardar(tester);
      await tester.pumpAndSettle();

      expect(_container.read(contrasenaTemporalProvider(_usuario)).value, isFalse);
      expect(_container.read(franjaContrasenaCambiadaProvider), isNotNull);
      expect(_container.read(passwordParaDbLocalProvider).actual, 'NuevaClave1');
    });
  });

  group('A·10 atrás', () {
    testWidgets('el atrás del sistema no sale y dice qué hacer', (tester) async {
      await _montar(tester);

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      expect(
        find.text(
          'Para seguir, elegí tu contraseña nueva. Si ahora no podés, tocá «Cerrar sesión».',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('A·11 cerrar sesión', () {
    testWidgets('pregunta antes; «Seguir y cambiarla» vuelve al formulario sin perder nada', (
      tester,
    ) async {
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await tester.tap(find.byKey(const Key('contrasena_temporal_cerrar_sesion')));
      await tester.pumpAndSettle();

      expect(find.text('¿Cerrar sesión?'), findsOneWidget);
      expect(
        find.text(
          'Vas a volver al login. Cuando entres de nuevo te vamos a pedir lo mismo: cambiar la '
          'contraseña temporal.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('contrasena_temporal_hoja_cerrar')), findsOneWidget);

      await tester.tap(find.text('Seguir y cambiarla'));
      await tester.pumpAndSettle();

      expect(find.text('¿Cerrar sesión?'), findsNothing);
      expect(tester.widget<TextField>(_nueva).controller!.text, 'NuevaClave1');
    });
  });

  group('accesibilidad', () {
    testWidgets('tamaños de toque y etiquetas', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantica.dispose();
    });

    testWidgets('con texto al 200 % en un teléfono chico no desborda', (tester) async {
      tester.view.physicalSize = const Size(640, 1200);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      _cambio.falla = const FailureServidor(status: 500);
      await _montar(tester);
      await _completar(tester, 'NuevaClave1');
      await _tocarGuardar(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('la raíz de la app', () {
    late AuthRemoteDataSourceEnMemoria auth;
    late AlmacenSeguroEnMemoria almacen;
    late ContrasenaTemporalEnMemoria servidor;

    setUp(() {
      auth = AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': _temporal});
      almacen = AlmacenSeguroEnMemoria();
      servidor = ContrasenaTemporalEnMemoria();
    });

    Future<ProviderContainer> abrirLaApp(WidgetTester tester, {bool entrar = true}) async {
      final dbLocal = DbLocalRepositoryEnMemoria();
      final container = ProviderContainer(
        overrides: [
          authRemoteDataSourceProvider.overrideWithValue(auth),
          authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
          dbLocalRepositoryProvider.overrideWithValue(dbLocal),
          recuperacionPasswordRemoteDataSourceProvider.overrideWithValue(
            RecuperacionPasswordEnMemoria(),
          ),
          cambiarContrasenaTemporalUseCaseProvider.overrideWith(
            (ref) => CambiarContrasenaTemporalUseCase(
              _cambio,
              dbLocal,
              ref.watch(turnoDbLocalProvider),
              ref.watch(contrasenaTemporalRepositoryProvider),
            ),
          ),
          almacenSeguroProvider.overrideWithValue(almacen),
          contrasenaTemporalRemoteDataSourceProvider.overrideWithValue(servidor),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sesionProvider.future);
      if (entrar) {
        await container
            .read(sesionProvider.notifier)
            .iniciarSesion(email: 'ana@example.com', password: _temporal);
        servidor.debenCambiar.add(container.read(sesionProvider).value!.usuarioId);
      }
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const ColportoresApp()),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('dada una cuenta con contraseña temporal, tras el login la pantalla va antes que '
        'cualquier otra y guarda la copia de la marca', (tester) async {
      await abrirLaApp(tester);

      expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), isNotNull);
    });

    testWidgets('al guardar entra directo con la franja verde, que se va a los 6 s', (
      tester,
    ) async {
      await abrirLaApp(tester);
      await _completar(tester, 'NuevaClave1');
      await _tocarGuardar(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
      expect(find.byKey(const Key('franja_contrasena_cambiada')), findsOneWidget);
      expect(
        find.text(
          'Listo, ya tenés tu contraseña. Desde ahora entrás con ella; la temporal ya no sirve.',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('franja_contrasena_cambiada')), findsNothing);
    });

    testWidgets(
      'sin respuesta del servidor ni copia en el teléfono no entra: «No pudimos revisar tu '
      'cuenta…»; con «Reintentar» y el servidor diciendo que no hace falta, entra',
      (tester) async {
        servidor.falla = const ServidorException();
        final container = await abrirLaApp(tester, entrar: true);
        servidor.debenCambiar.clear();

        expect(find.text('Verificando tu cuenta…'), findsOneWidget);
        expect(
          find.text('No pudimos revisar tu cuenta. Revisá tu conexión y tocá «Reintentar».'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('contrasena_temporal_nueva')), findsNothing);

        servidor.falla = null;
        await tester.tap(find.byKey(const Key('contrasena_temporal_reintentar')));
        await tester.pumpAndSettle();

        expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
        final id = container.read(sesionProvider).value!.usuarioId;
        expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), 'no:$id');
      },
    );

    testWidgets('sin respuesta, vuelve a preguntar sola', (tester) async {
      servidor.falla = const SinConexionException();
      await abrirLaApp(tester);
      final antes = servidor.lecturas;

      servidor.falla = null;
      await tester.pump(CambiarContrasenaTemporalPage.reintentoAutomatico);
      await tester.pumpAndSettle();

      expect(servidor.lecturas, greaterThan(antes));
      expect(find.byKey(const Key('contrasena_temporal_nueva')), findsOneWidget);
    });

    testWidgets('dada la marca guardada, al cerrar y reabrir sin conexión vuelve la pantalla', (
      tester,
    ) async {
      final primera = await abrirLaApp(tester);
      final usuarioId = primera.read(sesionProvider).value!.usuarioId;
      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), usuarioId);
      await tester.pumpWidget(const SizedBox.shrink());

      servidor.falla = const SinConexionException();
      final reabierta = ProviderContainer(
        overrides: [
          contrasenaTemporalRemoteDataSourceProvider.overrideWithValue(servidor),
          almacenSeguroProvider.overrideWithValue(almacen),
        ],
      );
      addTearDown(reabierta.dispose);

      expect(await reabierta.read(contrasenaTemporalProvider(usuarioId).future), isTrue);
    });
  });
}
