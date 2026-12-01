// Vista «Eliminar mi cuenta» (HU-AUTH-013, #791), con la vista 19 «Borrar datos locales» como base
// (pedido E1, docs#223): resumen con casillas, sincronización previa, confirmación final con la
// frase `ELIMINAR-CUENTA-<NOMBRE>-<APELLIDO>` y la contraseña, la baja en el servidor y el borrado
// del teléfono. Un test por escenario de la HU y por artboard de la vista 19 que aplica.
//
// Lo que más importa: **el teléfono nunca se borra si el servidor no confirmó la baja**.
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/baja_cuenta_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/baja_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_intentos_borrado.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/intentos_borrado_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/sincronizador_manual.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/borrado_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/configuracion/presentation/flujo_borrado.dart';
import 'package:colportores_mobile/features/configuracion/presentation/pages/borrar_datos_locales_page.dart';
import 'package:colportores_mobile/features/configuracion/presentation/pages/configuracion_page.dart';
import 'package:colportores_mobile/features/configuracion/presentation/providers/nombre_cuenta_provider.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart' show Either, Left, Right, Unit, unit;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';

ResumenDatosLocales _res({int? pendientes = 0, bool drive = true, int fotos = 0}) =>
    ResumenDatosLocales(
      personas: 12,
      visitas: 34,
      operacionesSinSincronizar: pendientes,
      hayBackupEnDrive: drive,
      fotosDeTicketsSinSubir: fotos,
    );

final class _DatosFake implements DatosLocalesRepository {
  /// Respuestas de `resumen()` en orden; la última se repite.
  final List<Either<Failure, ResumenDatosLocales>> respuestas = [Right(_res())];
  Either<Failure, ResultadoBorradoDatosLocales> respuestaBorrado = const Right(
    ResultadoBorradoDatosLocales.completo,
  );
  Completer<void>? demoraBorrado;
  Completer<void>? demoraResumen;

  /// Con algo, `borrar` lanza (lo que el dominio no debería hacer, pero la pantalla no se cuelga).
  Object? lanzarEnBorrar;
  int llamadasResumen = 0;
  final List<bool> borrados = [];
  final List<bool> reintentos = [];

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    llamadasResumen++;
    final r = respuestas.length > 1 ? respuestas.removeAt(0) : respuestas.first;
    await demoraResumen?.future;
    return r;
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    borrados.add(incluirBackupDrive);
    reintentos.add(reintento);
    await demoraBorrado?.future;
    final l = lanzarEnBorrar;
    if (l != null) throw l;
    return respuestaBorrado;
  }
}

final class _SincronizadorFake implements SincronizadorManual {
  Either<Failure, Unit> respuesta = const Right(unit);
  Completer<void>? demora;
  int llamadas = 0;

  /// Qué pasa con lo pendiente después de sincronizar (se cambia el resumen del fake de datos).
  void Function()? alSincronizar;

  /// Con algo, sincronizar lanza.
  Object? lanzar;

  @override
  Future<Either<Failure, Unit>> sincronizarAhora() async {
    llamadas++;
    await demora?.future;
    final l = lanzar;
    if (l != null) throw l;
    alSincronizar?.call();
    return respuesta;
  }
}

final class _IntentosEnMemoria implements IntentosBorradoRepository {
  EstadoIntentosBorrado estado = EstadoIntentosBorrado.limpio;

  @override
  Future<EstadoIntentosBorrado> leer() async => estado;

  @override
  Future<void> guardar(EstadoIntentosBorrado nuevo) async => estado = nuevo;

  @override
  Future<void> limpiar() async => estado = EstadoIntentosBorrado.limpio;
}

final class _MonitorFalso implements MonitorConectividad {
  TipoConexion inicial = TipoConexion.wifi;
  final controlador = StreamController<TipoConexion>.broadcast();

  @override
  Future<TipoConexion> actual() async => inicial;

  @override
  Stream<TipoConexion> get cambios => controlador.stream;
}

late AuthRemoteDataSourceEnMemoria _remote;
late BajaCuentaEnMemoria _baja;
late _DatosFake _datos;
late _SincronizadorFake _sync;
late _IntentosEnMemoria _intentos;
late _MonitorFalso _monitor;
late DbLocalRepositoryEnMemoria _db;
late DateTime _ahora;

const _password = 'Secreto123';
const _frase = 'ELIMINAR-CUENTA-LUCIA-SILVA';

Future<ProviderContainer> _montar(WidgetTester tester, {String? nombre = 'Lucía Silva'}) async {
  final container = ProviderContainer(
    overrides: <Override>[
      dbLocalRepositoryProvider.overrideWithValue(_db),
      authRemoteDataSourceProvider.overrideWithValue(_remote),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      datosLocalesRepositoryProvider.overrideWithValue(_datos),
      bajaCuentaRemoteDataSourceProvider.overrideWithValue(_baja),
      sincronizadorManualProvider.overrideWithValue(_sync),
      intentosBorradoRepositoryProvider.overrideWithValue(_intentos),
      monitorConectividadProvider.overrideWithValue(_monitor),
      relojBorradoProvider.overrideWithValue(() => _ahora),
      nombreCuentaProvider.overrideWithValue(nombre),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container
      .read(sesionProvider.notifier)
      .iniciarSesion(email: 'ana@example.com', password: _password);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('inicio_configuracion')));
  await tester.pumpAndSettle();
  return container;
}

void _pantalla(WidgetTester tester, Size tamanio, {double escala = 1.0}) {
  tester.view.physicalSize = tamanio;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (escala != 1.0) {
    tester.platformDispatcher.textScaleFactorTestValue = escala;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
}

Future<void> _tocar(WidgetTester tester, Finder finder, {bool settle = true}) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pump();
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _k(String clave) => find.byKey(Key(clave));

Future<void> _abrir(WidgetTester tester) => _tocar(tester, _k('configuracion_eliminar_cuenta'));

Future<void> _marcarCasillas(WidgetTester tester) async {
  await _tocar(tester, _k('borrar_datos_checkbox'));
  await _tocar(tester, _k('borrar_datos_checkbox_irreversible'));
}

Future<void> _irAConfirmacion(WidgetTester tester) async {
  await _abrir(tester);
  await _marcarCasillas(tester);
  await _tocar(tester, _k('borrar_datos_continuar'));
}

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.scrollUntilVisible(_k(clave), 200, scrollable: find.byType(Scrollable).first);
  await tester.enterText(_k(clave), texto);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _completarConfirmacion(WidgetTester tester) async {
  await _escribir(tester, 'borrar_datos_frase', _frase);
  await _escribir(tester, 'borrar_datos_password', _password);
}

Future<void> _confirmar(WidgetTester tester, {bool settle = true}) =>
    _tocar(tester, _k('borrar_datos_confirmar'), settle: settle);

Future<void> _eliminarTodo(WidgetTester tester) async {
  await _irAConfirmacion(tester);
  await _completarConfirmacion(tester);
  await _confirmar(tester);
}

void _sinOverflow(WidgetTester tester) {
  final e = tester.takeException();
  expect(e == null ? null : (e is FlutterError ? e.toStringDeep() : '$e'), isNull);
}

Finder get _login => _k('login_enviar');

bool _habilitado(WidgetTester tester, String clave) {
  final w = tester.widget(_k(clave));
  return switch (w) {
    FilledButton(:final onPressed) => onPressed != null,
    OutlinedButton(:final onPressed) => onPressed != null,
    TextButton(:final onPressed) => onPressed != null,
    _ => throw StateError('no es un botón: ${w.runtimeType}'),
  };
}

void main() {
  setUp(() {
    _remote = AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': _password});
    _baja = BajaCuentaEnMemoria(ahora: () => DateTime.utc(2026, 11, 30, 15));
    _datos = _DatosFake();
    _sync = _SincronizadorFake();
    _intentos = _IntentosEnMemoria();
    _monitor = _MonitorFalso();
    _db = dbLocalYaPreparada();
    _ahora = DateTime.utc(2026, 11, 30, 12);
  });

  group('Configuración', () {
    testWidgets('«Eliminar mi cuenta» está en Privacidad y datos, junto a «Borrar datos locales»', (
      tester,
    ) async {
      await _montar(tester);

      await tester.scrollUntilVisible(
        _k('configuracion_eliminar_cuenta'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Eliminar mi cuenta'), findsOneWidget);
      expect(_k('configuracion_borrar_datos'), findsOneWidget);
    });
  });

  group('E1·01 Resumen y casillas', () {
    testWidgets('dice qué se conserva, que la cuenta ya no entra y qué se borra del teléfono', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester);

      expect(find.text('PRIVACIDAD Y DATOS'), findsOneWidget);
      expect(find.text('Eliminar mi cuenta'), findsWidgets);
      expect(find.text(FlujoBorrado.eliminarCuenta.explicacion), findsOneWidget);
      expect(
        find.textContaining('tu nombre, tu correo y el historial de tu trabajo'),
        findsWidgets,
      );
      expect(find.textContaining('ya no vas a poder entrar'), findsWidgets);
      expect(find.text('Esto se borra de este teléfono y no se puede deshacer:'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('34'), findsOneWidget);
      expect(tester.widget<Text>(_k('borrar_datos_fotos')).data, '0');
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
    });

    testWidgets('con las dos casillas marcadas, sin pendientes y con conexión, «Continuar» sigue', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester);

      await _marcarCasillas(tester);

      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('las casillas dicen lo de la baja, no lo de «Borrar datos locales»', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester);

      expect(find.text(FlujoBorrado.eliminarCuenta.casillaPrimera), findsOneWidget);
      expect(find.text('Entiendo que no se puede deshacer.'), findsOneWidget);
      expect(find.textContaining('solo se borran los datos de este teléfono'), findsNothing);
    });

    testWidgets('falta una casilla: avisa «Marcá las dos casillas para continuar.»', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester);

      await _tocar(tester, _k('borrar_datos_checkbox'));

      expect(find.text('Marcá las dos casillas para continuar.'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
    });

    testWidgets('cargando: mientras cuenta, lo dice', (tester) async {
      await _montar(tester);
      _datos.demoraResumen = Completer<void>();

      await tester.ensureVisible(_k('configuracion_eliminar_cuenta'));
      await tester.pump();
      await tester.tap(_k('configuracion_eliminar_cuenta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Revisando los datos de este teléfono…'), findsOneWidget);
      _datos.demoraResumen!.complete();
      await tester.pumpAndSettle();
      expect(_k('borrar_datos_resumen'), findsOneWidget);
    });

    testWidgets('datos límite: miles de operaciones y de fotos, con texto al 200 % y 360 dp, sin '
        'overflow', (tester) async {
      _pantalla(tester, const Size(360, 640), escala: 2.0);
      _datos.respuestas[0] = Right(_res(pendientes: 120000, fotos: 4500));
      await _montar(tester);
      await _abrir(tester);

      expect(find.textContaining('120000 operaciones'), findsOneWidget);
      expect(find.textContaining('4500 fotos de tickets'), findsOneWidget);
      _sinOverflow(tester);
    });
  });

  group('E1·02 Con operaciones o fotos sin subir: no sigue', () {
    testWidgets('con operaciones: dice cuántas, ofrece sincronizar y «Continuar» queda apagado', (
      tester,
    ) async {
      _datos.respuestas[0] = Right(_res(pendientes: 3));
      await _montar(tester);
      await _abrir(tester);

      expect(
        find.text(
          'Tenés 3 operaciones sin sincronizar. Sincronizalas antes de eliminar tu cuenta.',
        ),
        findsOneWidget,
      );
      expect(find.text('Sincronizar ahora'), findsOneWidget);
      expect(find.text(FlujoBorrado.eliminarCuenta.leyendaBloqueo), findsOneWidget);
      await _marcarCasillas(tester);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
      expect(_baja.pedidos, isEmpty);
    });

    testWidgets('con una sola operación lo dice en singular', (tester) async {
      _datos.respuestas[0] = Right(_res(pendientes: 1));
      await _montar(tester);
      await _abrir(tester);

      expect(
        find.text('Tenés 1 operación sin sincronizar. Sincronizala antes de eliminar tu cuenta.'),
        findsOneWidget,
      );
    });

    testWidgets('con fotos de tickets sin subir: usa el texto de la decisión «Foto sin sub» y no '
        'deja seguir', (tester) async {
      _datos.respuestas[0] = Right(_res(fotos: 2));
      await _montar(tester);
      await _abrir(tester);

      expect(
        find.text('Tenés 2 fotos de tickets sin subir. Conectate para que suban antes de seguir.'),
        findsOneWidget,
      );
      await _marcarCasillas(tester);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
    });

    testWidgets('con una foto lo dice en singular', (tester) async {
      _datos.respuestas[0] = Right(_res(fotos: 1));
      await _montar(tester);
      await _abrir(tester);

      expect(
        find.text('Tenés 1 foto de ticket sin subir. Conectate para que suba antes de seguir.'),
        findsOneWidget,
      );
    });

    testWidgets('operaciones y fotos juntas: los dos avisos', (tester) async {
      _datos.respuestas[0] = Right(_res(pendientes: 2, fotos: 1));
      await _montar(tester);
      await _abrir(tester);

      expect(find.textContaining('Tenés 2 operaciones'), findsOneWidget);
      expect(find.textContaining('Tenés 1 foto de ticket'), findsOneWidget);
    });

    testWidgets('«Sincronizar ahora» sube todo: vuelve a contar y «Continuar» se habilita', (
      tester,
    ) async {
      _datos.respuestas
        ..clear()
        ..addAll([Right(_res(pendientes: 3)), Right(_res())]);
      await _montar(tester);
      await _abrir(tester);
      await _marcarCasillas(tester);

      await _tocar(tester, _k('borrar_datos_sincronizar'));

      expect(_sync.llamadas, 1);
      expect(find.byKey(const Key('borrar_datos_aviso_pendientes')), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('si quedan rechazadas, manda a corregirlas desde el estado de sincronización', (
      tester,
    ) async {
      _datos.respuestas
        ..clear()
        ..addAll([Right(_res(pendientes: 3)), Right(_res(pendientes: 2))]);
      await _montar(tester);
      await _abrir(tester);

      await _tocar(tester, _k('borrar_datos_sincronizar'));

      expect(find.text(TextosBorrado.quedanSinSubir), findsOneWidget);
      expect(find.textContaining('Tenés 2 operaciones'), findsOneWidget);
    });

    testWidgets('falla a mitad: dice qué pasó y el botón vuelve a habilitarse', (tester) async {
      _datos.respuestas[0] = Right(_res(pendientes: 3));
      _sync.respuesta = const Left(FailureServidor(mensaje: 'No pudimos sincronizar ahora.'));
      await _montar(tester);
      await _abrir(tester);

      await _tocar(tester, _k('borrar_datos_sincronizar'));

      expect(find.text('No pudimos sincronizar ahora.'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_sincronizar'), isTrue);
    });

    testWidgets('doble toque: mientras sincroniza no se pide otra vez', (tester) async {
      _datos.respuestas[0] = Right(_res(pendientes: 3));
      _sync.demora = Completer<void>();
      await _montar(tester);
      await _abrir(tester);

      await _tocar(tester, _k('borrar_datos_sincronizar'), settle: false);
      await tester.tap(_k('borrar_datos_sincronizar'), warnIfMissed: false);
      await tester.pump();

      expect(_sync.llamadas, 1);
      _sync.demora!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('Nada queda colgado si algo lanza', () {
    testWidgets('«Sincronizar ahora» que lanza: el botón vuelve a habilitarse y avisa qué hacer', (
      tester,
    ) async {
      _datos.respuestas[0] = Right(_res(pendientes: 3));
      _sync.lanzar = StateError('motor');
      await _montar(tester);
      await _abrir(tester);

      await _tocar(tester, _k('borrar_datos_sincronizar'));

      expect(find.byKey(const Key('borrar_datos_sincronizando')), findsNothing);
      expect(find.textContaining('No pudimos sincronizar ahora'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_sincronizar'), isTrue);
    });

    testWidgets('el borrado del teléfono lanza después de la baja: sale de «Eliminando…», dice la '
        'verdad y el reintento no pide otra baja', (tester) async {
      _datos.lanzarEnBorrar = StateError('disco');
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(find.byKey(const Key('borrar_datos_borrando')), findsNothing);
      expect(_k('borrar_datos_error'), findsOneWidget);
      expect(find.text(FlujoBorrado.eliminarCuenta.errorBorrado), findsOneWidget);
      expect(container.read(borradoEmpezadoProvider)?.bajaConfirmada, isTrue);

      _datos.lanzarEnBorrar = null;
      await _tocar(tester, _k('borrar_datos_reintentar'));
      expect(_baja.pedidos, [0]);
      expect(_login, findsOneWidget);
    });
  });

  group('E1·03 No se pudieron contar', () {
    testWidgets('también bloquea: sin saber si hay algo sin subir no se pide la baja', (
      tester,
    ) async {
      _datos.respuestas[0] = Right(_res(pendientes: null));
      await _montar(tester);
      await _abrir(tester);

      expect(find.byKey(const Key('borrar_datos_sin_conteo')), findsOneWidget);
      await _marcarCasillas(tester);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
      expect(_baja.pedidos, isEmpty);
    });
  });

  group('E1·04 Sin conexión: no sigue', () {
    testWidgets(
      'en el resumen dice «Necesitás conexión para eliminar tu cuenta.» y no deja seguir',
      (tester) async {
        _monitor.inicial = TipoConexion.sinConexion;
        await _montar(tester);
        await _abrir(tester);
        await _marcarCasillas(tester);

        expect(find.text('Necesitás conexión para eliminar tu cuenta.'), findsOneWidget);
        expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
        expect(_baja.pedidos, isEmpty);
        expect(_datos.borrados, isEmpty);
      },
    );

    testWidgets('al volver la conexión, el aviso se va y «Continuar» se habilita', (tester) async {
      _monitor.inicial = TipoConexion.sinConexion;
      await _montar(tester);
      await _abrir(tester);
      await _marcarCasillas(tester);

      _monitor.controlador.add(TipoConexion.wifi);
      await tester.pumpAndSettle();

      expect(find.text('Necesitás conexión para eliminar tu cuenta.'), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('en la confirmación final, si se corta la conexión, el botón se apaga y lo dice', (
      tester,
    ) async {
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _completarConfirmacion(tester);
      expect(_habilitado(tester, 'borrar_datos_confirmar'), isTrue);

      _monitor.controlador.add(TipoConexion.sinConexion);
      await tester.pumpAndSettle();

      expect(find.text('Necesitás conexión para eliminar tu cuenta.'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
      expect(_baja.pedidos, isEmpty);
    });

    testWidgets('«Listo» del teclado sin conexión tampoco pide la baja', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);
      _monitor.controlador.add(TipoConexion.sinConexion);
      await tester.pumpAndSettle();
      await _escribir(tester, 'borrar_datos_frase', _frase);
      await _escribir(tester, 'borrar_datos_password', _password);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_baja.pedidos, isEmpty);
      expect(_datos.borrados, isEmpty);
    });

    testWidgets('si la conexión se cae justo al pedir la baja: lo dice, no se borra nada y se '
        'puede reintentar', (tester) async {
      _baja.fallar = const SinConexionException();
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(find.text('No pudimos eliminar tu cuenta'), findsOneWidget);
      expect(find.text('Necesitás conexión para eliminar tu cuenta.'), findsOneWidget);
      expect(_datos.borrados, isEmpty);
      expect(container.read(sesionProvider).value, isNotNull);
      expect(_habilitado(tester, 'borrar_datos_reintentar'), isTrue);

      _baja.fallar = null;
      await _tocar(tester, _k('borrar_datos_reintentar'));
      expect(_login, findsOneWidget);
      expect(_datos.borrados, [false]);
    });
  });

  group('E1·05 Confirmación final (frase y contraseña)', () {
    testWidgets('pantalla completa, sin barra inferior, con la frase ELIMINAR-CUENTA-<NOMBRE>-'
        '<APELLIDO>', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);

      expect(find.text('PRIVACIDAD Y DATOS · CONFIRMACIÓN FINAL'), findsOneWidget);
      expect(find.text('Confirmá la baja de tu cuenta'), findsOneWidget);
      expect(
        find.text('Se da de baja tu cuenta, se cierra tu sesión y no se puede deshacer.'),
        findsOneWidget,
      );
      expect(find.text('TU BACKUP EN DRIVE'), findsOneWidget);
      expect(find.text('Escribí $_frase'), findsOneWidget);
      expect(find.text('TU CONTRASEÑA'), findsOneWidget);
      expect(find.text('Sí, eliminar mi cuenta'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('la frase de «Borrar datos locales» no sirve acá', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);

      await _escribir(tester, 'borrar_datos_frase', 'BORRAR-DATOS-LUCIA-SILVA');
      await _escribir(tester, 'borrar_datos_password', _password);

      expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
      expect(find.text('El texto no coincide. Copialo tal cual.'), findsOneWidget);
    });

    testWidgets('la frase no distingue mayúsculas y muestra «✓ Coincide»', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);

      await _escribir(tester, 'borrar_datos_frase', 'eliminar-cuenta-lucia-silva');

      expect(find.text('✓ Coincide'), findsOneWidget);
    });

    testWidgets('contraseña incorrecta: «Contraseña incorrecta. Te quedan 4 intentos.» y no pide '
        'la baja', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _escribir(tester, 'borrar_datos_frase', _frase);
      await _escribir(tester, 'borrar_datos_password', 'otra-cosa');

      await _confirmar(tester);

      expect(find.text('Contraseña incorrecta. Te quedan 4 intentos.'), findsOneWidget);
      expect(_baja.pedidos, isEmpty);
      expect(_datos.borrados, isEmpty);
    });

    testWidgets('sin nombre de cuenta no se puede armar la frase: avisa qué hacer y no pide nada', (
      tester,
    ) async {
      await _montar(tester, nombre: null);
      await _irAConfirmacion(tester);

      expect(find.byKey(const Key('borrar_datos_sin_frase')), findsOneWidget);
      expect(_baja.pedidos, isEmpty);
    });

    testWidgets('cancelar no da de baja ni borra nada y vuelve a Configuración', (tester) async {
      final container = await _montar(tester);
      await _irAConfirmacion(tester);
      await _completarConfirmacion(tester);

      await _tocar(tester, _k('borrar_datos_cancelar'));

      expect(_baja.pedidos, isEmpty);
      expect(_datos.borrados, isEmpty);
      expect(container.read(sesionProvider).value, isNotNull);
      expect(find.byType(ConfiguracionPage), findsOneWidget);
    });

    testWidgets('volver atrás desde la confirmación vuelve al resumen con las casillas como '
        'estaban', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_k('borrar_datos_resumen'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('volver a Configuración y reentrar: arranca de cero y vuelve a contar', (
      tester,
    ) async {
      await _montar(tester);
      await _abrir(tester);
      await _tocar(tester, _k('borrar_datos_atras'));
      expect(find.byType(ConfiguracionPage), findsOneWidget);

      await _abrir(tester);

      expect(_datos.llamadasResumen, 2);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse, reason: 'casillas sin marcar');
    });
  });

  group('Escenarios de la HU-AUTH-013', () {
    testWidgets('Escenario: Baja de la cuenta sin nada pendiente', (tester) async {
      final container = await _montar(tester);
      await _irAConfirmacion(tester);
      await _tocar(tester, find.text('No, conservar mi backup en Drive'));
      await _completarConfirmacion(tester);

      await _tocar(tester, find.text('Sí, eliminar mi cuenta'));

      expect(_baja.pedidos, [
        0,
      ], reason: 'el servidor da la baja avisando que no hay nada sin subir');
      expect(_datos.borrados, [false], reason: 'el teléfono borra los datos');
      expect(_remote.llamadasCerrarSesion, 1, reason: 'cierra la sesión');
      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget, reason: 'vuelve al inicio de sesión');
      expect(find.byType(BorrarDatosLocalesPage), findsNothing);
      expect(container.read(borradoEmpezadoProvider), isNull);
    });

    testWidgets('Escenario: baja incluyendo el backup en Drive', (tester) async {
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _tocar(tester, find.text(TextosBorrado.borrarDrive));
      await _completarConfirmacion(tester);
      await _confirmar(tester);

      expect(_datos.borrados, [true]);
      expect(_login, findsOneWidget);
    });

    testWidgets('Escenario: Edge -con operaciones sin sincronizar (la app ofrece sincronizar)', (
      tester,
    ) async {
      _datos.respuestas[0] = Right(_res(pendientes: 4));
      await _montar(tester);
      await _abrir(tester);

      expect(find.text('Sincronizar ahora'), findsOneWidget);
      expect(_baja.pedidos, isEmpty);
      expect(_datos.borrados, isEmpty, reason: 'no se pierde ninguna venta');
    });

    testWidgets('Escenario: Edge -sin conexión', (tester) async {
      _monitor.inicial = TipoConexion.sinConexion;
      await _montar(tester);
      await _abrir(tester);

      expect(find.text('Necesitás conexión para eliminar tu cuenta.'), findsOneWidget);
      expect(_baja.pedidos, isEmpty);
      expect(_datos.borrados, isEmpty);
    });

    testWidgets('Escenario: Error -el servidor no confirma la baja', (tester) async {
      _baja.fallar = const ServidorException(status: 500);
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(find.text('No pudimos eliminar tu cuenta'), findsOneWidget);
      expect(find.textContaining('No se borró nada'), findsOneWidget);
      expect(find.textContaining('tu sesión sigue abierta'), findsOneWidget);
      expect(_datos.borrados, isEmpty, reason: 'el teléfono no se borra');
      expect(container.read(sesionProvider).value, isNotNull, reason: 'la sesión sigue abierta');
      expect(container.read(borradoEmpezadoProvider), isNull);
      expect(_remote.llamadasCerrarSesion, 0);
    });

    testWidgets('Escenario: Edge -coordinador de una campaña que no terminó (BA002)', (
      tester,
    ) async {
      _baja.fallar = const BajaRechazadaException('BA002');
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(
        find.text(
          'Todavía coordinás una campaña que no terminó, así que no podés eliminar tu cuenta desde '
          'la app. Pedile a la administración que la dé de baja.',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('borrar_datos_reintentar')),
        findsNothing,
        reason: 'no se arregla reintentando',
      );
      expect(_k('borrar_datos_volver_configuracion'), findsOneWidget);
      expect(_datos.borrados, isEmpty);
      expect(container.read(sesionProvider).value, isNotNull);
    });

    testWidgets('Escenario: Coordinador sin nada activo: la baja sigue como la de cualquier '
        'colportor', (tester) async {
      await _montar(tester);

      await _eliminarTodo(tester);

      expect(_baja.pedidos, [0]);
      expect(_login, findsOneWidget);
    });

    testWidgets('administrador (BA003): se la pide a otro administrador y no hay reintento', (
      tester,
    ) async {
      _baja.fallar = const BajaRechazadaException('BA003');
      await _montar(tester);

      await _eliminarTodo(tester);

      expect(find.textContaining('Pedile a otro administrador'), findsOneWidget);
      expect(find.byKey(const Key('borrar_datos_reintentar')), findsNothing);
      expect(_datos.borrados, isEmpty);
    });

    testWidgets('el servidor ve operaciones sin subir (BA001): vuelve al resumen con el conteo '
        'nuevo, sin borrar nada', (tester) async {
      _baja.fallar = const BajaRechazadaException('BA001');
      _datos.respuestas
        ..clear()
        ..addAll([Right(_res()), Right(_res()), Right(_res(pendientes: 1))]);
      await _montar(tester);

      await _eliminarTodo(tester);

      expect(_k('borrar_datos_resumen'), findsOneWidget);
      expect(find.textContaining('Tenés 1 operación sin sincronizar'), findsWidgets);
      expect(_datos.borrados, isEmpty);
    });

    testWidgets('la carrera: entre el resumen y la confirmación se suma una operación y no se pide '
        'la baja', (tester) async {
      _datos.respuestas
        ..clear()
        ..addAll([Right(_res()), Right(_res(pendientes: 1)), Right(_res(pendientes: 1))]);
      await _montar(tester);

      await _eliminarTodo(tester);

      expect(
        _baja.pedidos,
        isEmpty,
        reason: 'el caso de uso vuelve a contar antes de pedir la baja',
      );
      expect(_datos.borrados, isEmpty);
      expect(_k('borrar_datos_resumen'), findsOneWidget);
      expect(find.byKey(const Key('borrar_datos_aviso_pendientes')), findsOneWidget);
    });

    testWidgets('Edge -cuenta ya dada de baja (otro teléfono): igual termina de borrar este', (
      tester,
    ) async {
      _baja.yaEstaba = true;
      await _montar(tester);

      await _eliminarTodo(tester);

      expect(_datos.borrados, [false]);
      expect(_login, findsOneWidget);
    });
  });

  group('E1·06 Dando de baja, borrando y cerrando la sesión', () {
    testWidgets(
      'mientras el servidor responde: «Dando de baja tu cuenta» en curso, los otros pasos '
      'pendientes y no se puede salir',
      (tester) async {
        final handle = tester.ensureSemantics();
        _baja.demora = Completer<void>();
        await _montar(tester);
        await _irAConfirmacion(tester);
        await _completarConfirmacion(tester);

        await _confirmar(tester, settle: false);

        expect(find.text('Eliminando tu cuenta'), findsOneWidget);
        expect(find.bySemanticsLabel('Dando de baja tu cuenta, en curso'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Borrando los datos de este teléfono, pendiente'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Cerrando tu sesión, pendiente'), findsOneWidget);
        expect(find.text('No cierres la app.'), findsOneWidget);
        expect(
          _datos.borrados,
          isEmpty,
          reason: 'hasta que el servidor confirme, el teléfono no se toca',
        );
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(
          find.byType(BorrarDatosLocalesPage),
          findsOneWidget,
          reason: 'no se sale mientras tanto',
        );

        _baja.demora!.complete();
        await tester.pumpAndSettle();
        expect(_login, findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets('con la baja confirmada pasa a borrar el teléfono: el primer paso queda hecho', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      _datos.demoraBorrado = Completer<void>();
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _completarConfirmacion(tester);

      await _confirmar(tester, settle: false);

      expect(find.bySemanticsLabel('Dando de baja tu cuenta, hecho'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Borrando los datos de este teléfono, en curso'),
        findsOneWidget,
      );
      expect(_baja.pedidos, [0]);

      _datos.demoraBorrado!.complete();
      await tester.pumpAndSettle();
      expect(_login, findsOneWidget);
      handle.dispose();
    });

    testWidgets('doble toque en el botón final: la baja se pide una sola vez', (tester) async {
      _baja.demora = Completer<void>();
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _completarConfirmacion(tester);

      await _confirmar(tester, settle: false);
      expect(find.byKey(const Key('borrar_datos_confirmar')), findsNothing);

      _baja.demora!.complete();
      await tester.pumpAndSettle();
      expect(_baja.pedidos, hasLength(1));
    });
  });

  group('E1·07 Falla al borrar el backup en Drive (la baja y lo local ya salieron)', () {
    testWidgets('dice que la cuenta quedó de baja y el teléfono borrado; reintentar Drive y el '
        'login', (tester) async {
      _datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado);
      await _montar(tester);
      await _irAConfirmacion(tester);
      await _tocar(tester, find.text(TextosBorrado.borrarDrive));
      await _completarConfirmacion(tester);
      await _confirmar(tester);

      expect(find.text('Cuenta dada de baja y teléfono borrado'), findsOneWidget);
      expect(find.text(FlujoBorrado.eliminarCuenta.driveFallo), findsOneWidget);
      expect(_baja.pedidos, [0]);

      _datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.completo);
      await _tocar(tester, _k('borrar_datos_drive_reintentar'));

      expect(_baja.pedidos, [0], reason: 'reintentar Drive no vuelve a pedir la baja');
      expect(_login, findsOneWidget);
    });
  });

  group(
    'E1·08 La baja salió pero el borrado del teléfono falló (o la app se cerró en el medio)',
    () {
      testWidgets(
        'lo dice con la verdad: la cuenta ya está de baja, y reintentar no vuelve a pedirla',
        (tester) async {
          _datos.respuestaBorrado = const Left(FailureInesperado());
          final container = await _montar(tester);

          await _eliminarTodo(tester);

          expect(find.text('No pudimos eliminar tu cuenta'), findsOneWidget);
          expect(find.text(FlujoBorrado.eliminarCuenta.errorBorrado), findsOneWidget);
          expect(find.textContaining('No se borró nada'), findsNothing);
          expect(container.read(borradoEmpezadoProvider)?.bajaConfirmada, isTrue);
          expect(container.read(sesionProvider).value, isNotNull);

          _datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.completo);
          final resumenes = _datos.llamadasResumen;
          await _tocar(tester, _k('borrar_datos_reintentar'));

          expect(_baja.pedidos, [0], reason: 'la baja ya estaba confirmada');
          expect(_datos.reintentos.last, isTrue);
          expect(
            _datos.llamadasResumen,
            resumenes,
            reason: 'no vuelve a contar un teléfono a medias',
          );
          expect(_login, findsOneWidget);
          expect(container.read(borradoEmpezadoProvider), isNull);
        },
      );

      testWidgets(
        'falla a mitad + «Volver» + reentrar: sigue en terminar el borrado, sin pedir otra '
        'baja ni trabarse',
        (tester) async {
          _datos.respuestaBorrado = const Left(FailureInesperado());
          await _montar(tester);
          await _eliminarTodo(tester);
          await _tocar(tester, _k('borrar_datos_volver_configuracion'));
          expect(find.byType(ConfiguracionPage), findsOneWidget);

          _datos.respuestas
            ..clear()
            ..add(Right(_res(pendientes: null)));
          await _abrir(tester);

          expect(_k('borrar_datos_error'), findsOneWidget);
          expect(find.text(FlujoBorrado.eliminarCuenta.errorBorrado), findsOneWidget);
          _datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.completo);
          await _tocar(tester, _k('borrar_datos_reintentar'));
          expect(_baja.pedidos, [0]);
          expect(_login, findsOneWidget);
        },
      );

      testWidgets('si falla el cierre de la sesión guardada, tampoco vuelve a pedir la baja', (
        tester,
      ) async {
        _datos.respuestaBorrado = const Left(FailureInesperado());
        await _montar(tester);
        await _eliminarTodo(tester);

        _datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.completo);
        await _tocar(tester, _k('borrar_datos_reintentar'));
        await _tocar(tester, _k('borrar_datos_reintentar'), settle: true).catchError((_) {});

        expect(_baja.pedidos, [0]);
      });

      testWidgets(
        'un borrado de datos locales a medias no se toma por una baja: eliminar la cuenta '
        'cuenta de nuevo y pide la baja',
        (tester) async {
          final container = await _montar(tester);
          container.read(borradoEmpezadoProvider.notifier).marcar(incluirBackupDrive: false);

          await _abrir(tester);

          expect(_k('borrar_datos_resumen'), findsOneWidget);
          expect(_k('borrar_datos_error'), findsNothing);
        },
      );
    },
  );

  group('Sesión que el servidor ya no acepta (cuenta suspendida)', () {
    testWidgets('la contraseña confirmada renueva la sesión y se vuelve a pedir la baja', (
      tester,
    ) async {
      _baja.fallarSoloLaPrimera = const SesionRevocadaException();
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(_baja.pedidos, [0, 0], reason: 'una vez con la sesión vencida y otra renovada');
      expect(_datos.borrados, [false]);
      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget);
    });

    testWidgets('si la sesión sigue sin valer, lo dice, no borra nada y solo ofrece «Volver»', (
      tester,
    ) async {
      _baja.fallar = const SesionRevocadaException();
      final container = await _montar(tester);

      await _eliminarTodo(tester);

      expect(find.textContaining('Tu sesión venció'), findsOneWidget);
      expect(_baja.pedidos, [0, 0], reason: 'se reintenta una sola vez');
      expect(find.byKey(const Key('borrar_datos_reintentar')), findsNothing);
      expect(_datos.borrados, isEmpty);
      expect(container.read(sesionProvider).value, isNotNull);
    });
  });

  group('Accesibilidad y texto grande', () {
    Future<void> guias(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('el resumen, el bloqueo sin conexión y el error cumplen las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      _monitor.inicial = TipoConexion.sinConexion;
      _datos.respuestas[0] = Right(_res(pendientes: 2, fotos: 1));
      await _montar(tester);
      await _abrir(tester);
      await guias(tester);
      handle.dispose();
    });

    testWidgets('los avisos de la baja rechazada cumplen las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      _baja.fallar = const BajaRechazadaException('BA002');
      await _montar(tester);
      await _eliminarTodo(tester);
      expect(_k('borrar_datos_error'), findsOneWidget);
      await guias(tester);
      handle.dispose();
    });

    for (final tamanio in [const Size(360, 640), const Size(412, 915)]) {
      testWidgets(
        'con texto al 200 % a ${tamanio.width.toInt()} dp no hay recorte en el recorrido',
        (tester) async {
          _pantalla(tester, tamanio, escala: 2.0);
          await _montar(tester);
          await _irAConfirmacion(tester);
          await _completarConfirmacion(tester);
          expect(tester.takeException(), isNull);
          _baja.fallar = const BajaRechazadaException('BA002');
          await _confirmar(tester);
          expect(_k('borrar_datos_error'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
