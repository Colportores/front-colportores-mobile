// Configuración: cerrar sesión (HU-AUTH-006) y borrar datos locales (HU-AUTH-010). Un test por
// escenario de aceptación, con el texto literal de la HU, más estados y accesibilidad.
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/notificaciones/fakes/push_remotas_en_memoria.dart';
import 'package:colportores_mobile/core/notificaciones/notificaciones_providers.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/estado_cuenta_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/estado_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cerrar_sesion_use_case.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/configuracion/data/repositories/aviso_privacidad_repository_impl.dart';
import 'package:colportores_mobile/features/configuracion/presentation/pages/borrar_datos_locales_page.dart';
import 'package:colportores_mobile/features/configuracion/presentation/pages/configuracion_page.dart';
import 'package:colportores_mobile/features/configuracion/presentation/providers/aviso_privacidad_providers.dart';
import 'package:colportores_mobile/features/configuracion/presentation/providers/nombre_cuenta_provider.dart';
import 'package:colportores_mobile/features/configuracion/presentation/widgets/hoja_cerrar_sesion.dart';
import 'package:colportores_mobile/features/inicio/presentation/pages/inicio_page.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/providers/push_remotas_providers.dart';
import 'package:colportores_mobile/features/respaldo/domain/entities/estado_respaldo_drive.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/servicio_respaldo.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/respaldo_automatico_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/respaldo_drive_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:colportores_mobile/features/tiles/presentation/providers/mapas_offline_providers.dart';
import 'package:colportores_mobile/features/tiles/presentation/providers/tiles_providers.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart'
    show
        BackupEntry,
        BackupService,
        JobState,
        Op,
        PullDelta,
        PushBatch,
        PushResult,
        SpecRegistry,
        SyncEngine,
        SyncSpec;
import 'package:sync_engine/testing.dart'
    show
        FakeArchive,
        FakeCrypto,
        FakeSnapshot,
        FakeSyncTransport,
        InMemoryJobStore,
        InMemoryLocalStore;

import '../helpers/auditoria_push_en_memoria.dart';
import '../helpers/datos_locales_de_push_en_memoria.dart';
import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/historial_notificaciones_falsos.dart';
import '../helpers/mapa_descargas_arnes.dart';
import '../helpers/respaldo_drive_falsos.dart';
import '../helpers/tiles_falsos.dart';

const _resumenBase = ResumenDatosLocales(
  personas: 12,
  visitas: 34,
  operacionesSinSincronizar: 0,
  hayBackupEnDrive: true,
);

final class _DatosLocalesFake implements DatosLocalesRepository {
  Either<Failure, ResumenDatosLocales> respuestaResumen = const Right(_resumenBase);
  Either<Failure, ResultadoBorradoDatosLocales> respuestaBorrado = const Right(
    ResultadoBorradoDatosLocales.completo,
  );
  Completer<void>? demoraResumen;
  Completer<void>? demoraBorrado;
  final List<bool> borrados = [];

  int llamadasResumen = 0;

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    llamadasResumen++;
    final respuesta = respuestaResumen;
    await demoraResumen?.future;
    return respuesta;
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    await demoraBorrado?.future;
    borrados.add(incluirBackupDrive);
    return respuestaBorrado;
  }
}

/// Almacén que no puede borrar la sesión: el cierre de sesión falla del lado local.
final class _LocalQueNoBorra implements AuthLocalDataSource {
  SesionModel? _sesion;
  bool fallar = false;

  /// Si está, [borrarSesion] espera a que el test la complete (cierre "en curso").
  Completer<void>? demora;

  /// Cuántas veces se intentó borrar la sesión.
  int intentos = 0;

  @override
  Future<SesionModel?> leerSesion() async => _sesion;

  @override
  Future<void> guardarSesion(SesionModel sesion) async {
    _sesion = sesion;
  }

  @override
  Future<void> borrarSesion() async {
    intentos++;
    await demora?.future;
    if (fallar) throw Exception('keystore');
    _sesion = null;
  }
}

/// Backend en memoria cuyas llamadas esperan a que el test las suelte: un ciclo de sync "en vuelo".
final class _TransporteQueSeTraba extends FakeSyncTransport {
  final Completer<void> compuerta = Completer<void>();

  /// Cuántas llamadas (push o pull) llegaron a la compuerta.
  int llamadas = 0;

  @override
  Future<PushResult> push(PushBatch batch) async {
    llamadas++;
    await compuerta.future;
    return super.push(batch);
  }

  @override
  Future<PullDelta> pull({required List<String> entities, String? watermark, int? limit}) async {
    llamadas++;
    await compuerta.future;
    return super.pull(entities: entities, watermark: watermark, limit: limit);
  }
}

/// Backend en memoria que **aplica** el primer lote y cuya respuesta no llega hasta que el test la
/// suelta: la señal se corta justo después de que el servidor guardó la operación, y el teléfono no
/// se entera.
final class _TransporteQuePierdeLaPrimeraRespuesta extends FakeSyncTransport {
  final Completer<void> respuesta = Completer<void>();
  int _lotes = 0;

  @override
  Future<PushResult> push(PushBatch batch) async {
    final resultado = await super.push(batch);
    if (++_lotes == 1) await respuesta.future;
    return resultado;
  }
}

/// Un Drive remoto cuya subida no termina hasta que el test la suelta: un respaldo «en vuelo».
final class _ArchivoQueSeTraba extends FakeArchive {
  _ArchivoQueSeTraba() : super(authorized: true, informaHashRemoto: true);

  final Completer<void> compuerta = Completer<void>();

  /// Cuántas subidas llegaron a la compuerta.
  int subidas = 0;

  @override
  Future<BackupEntry> upload({
    required List<int> payload,
    required String? parentId,
    required String watermark,
    DateTime? exportedAt,
    String? keyId,
    String? firma,
  }) async {
    subidas++;
    await compuerta.future;
    return super.upload(
      payload: payload,
      parentId: parentId,
      watermark: watermark,
      exportedAt: exportedAt,
      keyId: keyId,
      firma: firma,
    );
  }
}

const _pedidoDelPush = '3f2b8c1e-9a4d-4e7b-8c1a-5d6e7f8a9b0c';
const _eventoDelPush = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';
const _otroEventoDelPush = 'b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e';
const _eventoDeLaSesionCerrada = 'c3d4e5f6-a7b8-4c9d-8e0f-2a3b4c5d6e7f';

Map<String, Object?> _pedidoAutorizado(String evento) => {
  'type': 'pedido_autorizado',
  'pedido_id': _pedidoDelPush,
  'event_id': evento,
};

late AuthRemoteDataSourceEnMemoria _remote;
late _DatosLocalesFake _datos;

/// Monta la app con sesión iniciada y abre Configuración.
Future<ProviderContainer> _montar(
  WidgetTester tester, {
  AuthLocalDataSource? local,
  List<Override> extras = const [],
  EstadoCuenta? estado,
}) async {
  final container = ProviderContainer(
    overrides: [
      ...extras,
      if (estado != null)
        estadoCuentaRemoteDataSourceProvider.overrideWithValue(
          EstadoCuentaEnMemoria(estado: estado),
        ),
      if (estado != null)
        estadoCuentaLocalDataSourceProvider.overrideWithValue(EstadoCuentaLocalEnMemoria()),
      // HU-AUTH-009 (#27): la DB local se prepara antes de la pantalla principal; acá ya está.
      dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
      authRemoteDataSourceProvider.overrideWithValue(_remote),
      // El reintento programado de la revocación (#856) dejaría un `Timer` pendiente al terminar.
      esperaRevocacionProvider.overrideWithValue((_, _) => () {}),
      authLocalDataSourceProvider.overrideWithValue(local ?? AuthLocalDataSourceEnMemoria()),
      datosLocalesRepositoryProvider.overrideWithValue(_datos),
    ],
  );
  addTearDown(container.dispose);
  // La pantalla de los tests (800 × 600) no alcanza para ver «Cerrar sesión» sin desplazar con la fila
  // «Mostrar el aviso de privacidad» (#445): se la alarga, salvo que el test ya haya elegido un tamaño.
  if (tester.view.physicalSize == const Size(2400, 1800)) {
    tester.view.physicalSize = const Size(2400, 3000);
    addTearDown(tester.view.reset);
  }
  await container.read(sesionProvider.future);
  await container
      .read(sesionProvider.notifier)
      .iniciarSesion(email: 'ana@example.com', password: 'secreto123');

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.byKey(Key(estado == null ? 'inicio_configuracion' : 'espera_configuracion')),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Fija el tamaño de pantalla del test (convención del repo: 390x844 para guías de accesibilidad,
/// 360x740 para el chequeo de overflow con textScaler 2.0 — ver jornada_page_test.dart).
void _pantalla(WidgetTester tester, Size tamanio) {
  tester.view.physicalSize = tamanio;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Scrollea hasta [finder] y lo toca. Con texto grande en una pantalla chica, el ítem puede
/// todavía no estar construido (el `ListView` es perezoso más allá del cache extent) — por eso
/// `scrollUntilVisible` en vez de `ensureVisible`: scrollea de a poco hasta que aparece, en vez
/// de asumir que ya existe en el árbol (issue #56, hallazgo de accesibilidad a 360x740 + 2.0x).
Future<void> _tocar(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _abrirBorrado(WidgetTester tester) =>
    _tocar(tester, find.byKey(const Key('configuracion_borrar_datos')));

/// Repositorio cuyo cierre de sesión lanza: el `SesionNotifier` igual cierra la DB y resetea la
/// sesión. Lo demás no se usa en estos tests.
final class _RepoQueLanzaAlCerrar implements AuthRepository {
  @override
  Future<Either<Failure, ResultadoCierreSesion>> cerrarSesion() async =>
      throw StateError('falla inesperada');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Finder get _login => find.byKey(const Key('login_enviar'));

void main() {
  setUp(() {
    _remote = AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': 'secreto123'});
    _datos = _DatosLocalesFake();
  });

  group('HU-AUTH-006 — Cerrar sesión', () {
    testWidgets('Escenario: Logout exitoso con sync_queue vacía y con red', (tester) async {
      final container = await _montar(tester);
      expect(find.text('ana@example.com'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('configuracion_dialogo_cierre')),
          matching: find.text(TextosCerrarSesion.datosGuardados),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pumpAndSettle();

      expect(_remote.llamadasCerrarSesion, 1, reason: 'revoca el JWT en Supabase');
      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget, reason: 'la UI navega a la pantalla de login');
      expect(find.byType(ConfiguracionPage), findsNothing);
    });

    testWidgets('Escenario: Logout con sync_queue pendiente -advertencia', (tester) async {
      _datos.respuestaResumen = const Right(
        ResumenDatosLocales(
          personas: 0,
          visitas: 0,
          operacionesSinSincronizar: 3,
          hayBackupEnDrive: false,
        ),
      );
      final container = await _montar(tester);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Tenés 3 operaciones sin sincronizar. Si cerrás sesión ahora, se subirán cuando vuelvas '
          'a iniciar sesión.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.text('Cerrar sesión igual'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(container.read(sesionProvider).value, isNotNull, reason: 'cancelar no cierra nada');
      expect(find.byType(ConfiguracionPage), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión igual'));
      await tester.pumpAndSettle();
      expect(_login, findsOneWidget);
    });

    testWidgets('Escenario: Logout sin conexión', (tester) async {
      final container = await _montar(tester);
      _remote.simularSinConexion = true;

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Cerraste sesión en este teléfono. Se va a cerrar por completo cuando haya conexión.',
        ),
        findsOneWidget,
      );
      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget, reason: 'la UI navega al login');
      expect(find.byKey(const Key('login_aviso_sesion')), findsOneWidget);

      // La revocación quedó pendiente y se reintenta sola al volver a entrar con red.
      _remote.simularSinConexion = false;
      await container
          .read(sesionProvider.notifier)
          .iniciarSesion(email: 'ana@example.com', password: 'secreto123');
      await tester.pumpAndSettle();
      expect(_remote.revocaciones, hasLength(1));
    });

    testWidgets('error: si la sesión no se puede borrar, avisa y deja reintentar', (tester) async {
      final local = _LocalQueNoBorra();
      final container = await _montar(tester, local: local);
      local.fallar = true;

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pumpAndSettle();

      expect(find.text('No pudimos cerrar la sesión. Probá de nuevo.'), findsOneWidget);
      expect(container.read(sesionProvider).value, isNotNull);
      expect(find.byType(ConfiguracionPage), findsOneWidget);

      local.fallar = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(_login, findsOneWidget);
    });

    testWidgets('cargando: mientras revisa lo pendiente, muestra progreso y no acepta otro toque', (
      tester,
    ) async {
      _datos.demoraResumen = Completer<void>();
      await _montar(tester);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pump();
      expect(find.byKey(const Key('configuracion_cerrando')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pump();

      _datos.demoraResumen!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsOneWidget);
    });

    testWidgets('volver sale de Configuración sin tocar la sesión', (tester) async {
      final container = await _montar(tester);

      await tester.tap(find.byKey(const Key('configuracion_atras')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inicio_principal')), findsOneWidget);
      expect(container.read(sesionProvider).value, isNotNull);
    });

    group('vista 16 — principal (A01)', () {
      testWidgets('A01 Principal: secciones, cuenta, borrar datos, cierre al pie y barra', (
        tester,
      ) async {
        await _montar(tester, extras: [nombreCuentaProvider.overrideWithValue('Lucía Silva')]);

        expect(find.text('Configuración'), findsOneWidget);
        expect(find.text('Tu cuenta'), findsOneWidget);
        expect(find.text('LS'), findsOneWidget);
        expect(find.text('Lucía Silva'), findsOneWidget);
        expect(find.text('Sesión iniciada como'), findsOneWidget);
        expect(find.text('ana@example.com'), findsOneWidget);
        expect(find.text('Privacidad y datos'), findsOneWidget);
        expect(find.text('Borrar datos locales'), findsOneWidget);
        expect(
          find.text('Borra todo lo guardado en este teléfono y cierra tu sesión'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('configuracion_cerrar_sesion')), findsOneWidget);
        expect(find.text(TextosCerrarSesion.datosGuardados), findsOneWidget);
        for (final pestana in PestanaInicio.values) {
          expect(find.byKey(Key('inicio_pestana_${pestana.name}')), findsOneWidget);
        }
      });

      testWidgets('sin nombre de la cuenta (#243) muestra solo el correo, con su inicial', (
        tester,
      ) async {
        await _montar(tester);

        expect(find.byKey(const Key('configuracion_nombre')), findsNothing);
        expect(find.text('Sesión iniciada como'), findsOneWidget);
        expect(find.text('ana@example.com'), findsOneWidget);
        expect(find.text('A'), findsOneWidget);
      });

      testWidgets(
        'vista 35 (#132): la sección «Mapas» con la fila «Mapas offline» va entre «Tu cuenta» y «Privacidad y datos»',
        (tester) async {
          await _montar(tester);

          expect(find.text('Mapas'), findsOneWidget);
          expect(find.text('Mapas offline'), findsOneWidget);
          final cuenta = tester.getTopLeft(find.text('Tu cuenta')).dy;
          final mapas = tester.getTopLeft(find.text('Mapas')).dy;
          final privacidad = tester.getTopLeft(find.text('Privacidad y datos')).dy;
          expect(mapas, greaterThan(cuenta));
          expect(mapas, lessThan(privacidad));
        },
      );

      testWidgets('la fila «Mapas offline» no afirma nada mientras no se sabe qué hay descargado', (
        tester,
      ) async {
        await _montar(tester);

        final resumen = tester.widget<Text>(
          find.byKey(const Key('configuracion_mapas_offline_resumen')),
        );
        expect(resumen.data, isEmpty);
      });

      testWidgets(
        'la fila «Mapas offline» dice «Sin mapas descargados» y luego el mapa que se baja',
        (tester) async {
          final repositorio = RepositorioTilesEnMemoria();
          await _montar(
            tester,
            extras: [paquetesTilesRepositoryProvider.overrideWithValue(repositorio)],
          );
          Text resumen() =>
              tester.widget<Text>(find.byKey(const Key('configuracion_mapas_offline_resumen')));

          expect(resumen().data, 'Sin mapas descargados');

          await repositorio.registrar(descargadoDe(paqueteDe(bytesDePrueba(1500000))));
          await tester.pumpAndSettle();

          expect(resumen().data, 'Centro descargado · 2 MB');

          await repositorio.registrar(
            descargadoDe(
              paqueteDe(bytesDePrueba(3000000), id: 'zona-2', nivel: NivelCobertura.zona),
            ),
          );
          await tester.pumpAndSettle();

          expect(resumen().data, '2 mapas descargados · 5 MB');
        },
      );

      testWidgets('tocar la fila «Mapas offline» abre la pantalla de la vista 35 y se vuelve', (
        tester,
      ) async {
        final arnes = ArnesMapa(servirPaqueteMontevideo: false);
        addTearDown(() => unawaited(arnes.cerrar()));
        await _montar(
          tester,
          extras: [
            ...arnes.overrides,
            medidorEspacioDiscoProvider.overrideWithValue(EspacioFalso()),
          ],
        );

        await tester.tap(find.byKey(const Key('configuracion_mapas_offline')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('mapas_offline_pagina')), findsOneWidget);

        await tester.tap(find.byKey(const Key('mapas_offline_atras')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('configuracion_mapas_offline')), findsOneWidget);
      });

      testWidgets('con la cuenta pendiente de asignación la sección «Mapas» no se muestra', (
        tester,
      ) async {
        await _montar(tester, estado: EstadoCuenta.pendienteAsignacion);

        expect(find.byKey(const Key('configuracion_mapas_offline')), findsNothing);
        expect(find.text('Mapas'), findsNothing);
      });

      testWidgets('con la cuenta pendiente de asignación la barra muestra los módulos bloqueados', (
        tester,
      ) async {
        await _montar(tester, estado: EstadoCuenta.pendienteAsignacion);

        expect(find.byType(ConfiguracionPage), findsOneWidget);
        expect(find.byKey(const Key('inicio_barra')), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline), findsNWidgets(5));
        expect(find.byKey(const Key('configuracion_cerrar_sesion')), findsOneWidget);
      });

      testWidgets('elegir una pestaña en la barra vuelve a la pantalla principal en esa pestaña', (
        tester,
      ) async {
        await _montar(tester);

        await tester.tap(find.byKey(const Key('inicio_pestana_agenda')));
        await tester.pumpAndSettle();

        expect(find.byType(ConfiguracionPage), findsNothing);
        expect(find.byKey(const Key('pestana_agenda')), findsOneWidget);
      });

      testWidgets('volver y reentrar: Configuración queda como nueva y se puede cerrar sesión', (
        tester,
      ) async {
        final container = await _montar(tester);
        await tester.tap(find.byKey(const Key('configuracion_atras')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('inicio_configuracion')));
        await tester.pumpAndSettle();

        expect(find.byType(ConfiguracionPage), findsOneWidget);
        expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsNothing);
        await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
        await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
        await tester.pumpAndSettle();
        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
      });
    });

    group('vista 16 — la hoja «¿Cerrar sesión?» (A02 a A06)', () {
      late _LocalQueNoBorra local;

      setUp(() => local = _LocalQueNoBorra());

      Future<void> abrirHoja(WidgetTester tester) async {
        await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
        await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
        await tester.pumpAndSettle();
      }

      Future<void> confirmar(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
        await tester.pump();
      }

      void conPendientes(int n) {
        _datos.respuestaResumen = Right(
          ResumenDatosLocales(
            personas: 0,
            visitas: 0,
            operacionesSinSincronizar: n,
            hayBackupEnDrive: false,
          ),
        );
      }

      testWidgets('A02 Confirmar cierre (sin pendientes): texto, «Todo sincronizado» y botones', (
        tester,
      ) async {
        await _montar(tester);
        await abrirHoja(tester);

        expect(find.text('¿Cerrar sesión?'), findsOneWidget);
        expect(find.text(TextosCerrarSesion.datosGuardados), findsNWidgets(2));
        expect(find.text('Todo sincronizado'), findsOneWidget);
        expect(find.byKey(const Key('configuracion_aviso_pendientes')), findsNothing);
        final cerrar = find.byKey(const Key('configuracion_dialogo_confirmar'));
        expect(find.descendant(of: cerrar, matching: find.text('Cerrar sesión')), findsOneWidget);
        expect(tester.widget(cerrar), isA<FilledButton>());
        expect(
          tester.widget(find.byKey(const Key('configuracion_dialogo_cancelar'))),
          isA<OutlinedButton>(),
        );
      });

      testWidgets('A02 Cancelar cierra la hoja y no toca la sesión', (tester) async {
        final container = await _montar(tester);
        await abrirHoja(tester);

        await tester.tap(find.byKey(const Key('configuracion_dialogo_cancelar')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsNothing);
        expect(container.read(sesionProvider).value, isNotNull);
        expect(_remote.llamadasCerrarSesion, 0);
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('configuracion_cerrar_sesion')))
              .onPressed,
          isNotNull,
          reason: 'el botón vuelve a estar habilitado',
        );
      });

      testWidgets('A03 Con pendientes: aviso con el número, «Cancelar» principal', (tester) async {
        conPendientes(3);
        await _montar(tester);
        await abrirHoja(tester);

        expect(
          find.text(
            'Tenés 3 operaciones sin sincronizar. Si cerrás sesión ahora, se subirán cuando vuelvas '
            'a iniciar sesión.',
          ),
          findsOneWidget,
        );
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Todo sincronizado'), findsNothing);
        expect(
          tester.widget(find.byKey(const Key('configuracion_dialogo_cancelar'))),
          isA<FilledButton>(),
        );
        expect(
          tester.widget(find.byKey(const Key('configuracion_dialogo_confirmar'))),
          isA<OutlinedButton>(),
        );
        expect(
          tester.getTopLeft(find.byKey(const Key('configuracion_dialogo_cancelar'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const Key('configuracion_dialogo_confirmar'))).dy),
          reason: 'la acción segura va primero',
        );
      });

      testWidgets('A03 con una sola pendiente el aviso va en singular (#679)', (tester) async {
        conPendientes(1);
        await _montar(tester);
        await abrirHoja(tester);

        expect(
          find.text(
            'Tenés 1 operación sin sincronizar. Si cerrás sesión ahora, se subirá cuando vuelvas a '
            'iniciar sesión.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('operaciones'), findsNothing);
      });

      testWidgets('A03 «Cerrar sesión igual» cierra la sesión', (tester) async {
        conPendientes(3);
        final container = await _montar(tester);
        await abrirHoja(tester);

        await confirmar(tester);
        await tester.pumpAndSettle();

        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
        expect(find.byType(ConfiguracionPage), findsNothing);
      });

      testWidgets('datos límite: muchísimas pendientes se anuncian con el número completo', (
        tester,
      ) async {
        conPendientes(12345);
        await _montar(tester);
        await abrirHoja(tester);

        expect(find.textContaining('Tenés 12345 operaciones sin sincronizar'), findsOneWidget);
      });

      testWidgets('con una sola operación pendiente, singular: «Tenés 1 operación»', (
        tester,
      ) async {
        conPendientes(1);
        await _montar(tester);
        await abrirHoja(tester);

        expect(
          find.text(
            'Tenés 1 operación sin sincronizar. Si cerrás sesión ahora, se subirá cuando vuelvas '
            'a iniciar sesión.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('1 operaciones'), findsNothing);
        expect(find.text('1'), findsOneWidget);
      });

      testWidgets('con 2 pendientes, plural: «Tenés 2 operaciones»', (tester) async {
        conPendientes(2);
        await _montar(tester);
        await abrirHoja(tester);

        expect(find.textContaining('Tenés 2 operaciones sin sincronizar'), findsOneWidget);
      });

      group('si no se pueden contar las pendientes', () {
        void sinConteo() =>
            _datos.respuestaResumen = const Left(FailureInesperado(causa: 'sin db'));

        testWidgets('no dice «Todo sincronizado»: dice que no pudo revisar y qué hacer', (
          tester,
        ) async {
          sinConteo();
          await _montar(tester);
          await abrirHoja(tester);

          expect(find.text('Todo sincronizado'), findsNothing);
          expect(find.byKey(const Key('configuracion_todo_sincronizado')), findsNothing);
          expect(find.byKey(const Key('configuracion_aviso_pendientes')), findsNothing);
          expect(find.text(TextosCerrarSesion.sinRevisar), findsOneWidget);
          // El único que queda es el de la pantalla de atrás: la hoja no lo repite.
          expect(find.text(TextosCerrarSesion.datosGuardados), findsOneWidget);
          expect(find.byKey(const Key('configuracion_reintentar_conteo')), findsOneWidget);
          expect(
            tester.widget(find.byKey(const Key('configuracion_reintentar_conteo'))),
            isA<FilledButton>(),
          );
          final igual = find.byKey(const Key('configuracion_dialogo_confirmar'));
          expect(
            find.descendant(of: igual, matching: find.text('Cerrar sesión igual')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('configuracion_dialogo_cancelar')), findsOneWidget);
        });

        testWidgets('un conteo sin número (null) también cuenta como no revisado', (tester) async {
          _datos.respuestaResumen = const Right(
            ResumenDatosLocales(
              personas: 1,
              visitas: 1,
              operacionesSinSincronizar: null,
              hayBackupEnDrive: false,
            ),
          );
          await _montar(tester);
          await abrirHoja(tester);

          expect(find.text('Todo sincronizado'), findsNothing);
          expect(find.text(TextosCerrarSesion.sinRevisar), findsOneWidget);
        });

        testWidgets(
          '«Reintentar» vuelve a contar: sin nada pendiente muestra «Todo sincronizado»',
          (tester) async {
            sinConteo();
            await _montar(tester);
            await abrirHoja(tester);

            _datos.respuestaResumen = const Right(_resumenBase);
            await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
            await tester.pumpAndSettle();

            expect(find.text('Todo sincronizado'), findsOneWidget);
            expect(find.text(TextosCerrarSesion.sinRevisar), findsNothing);
            expect(find.byKey(const Key('configuracion_reintentar_conteo')), findsNothing);
            final cerrar = find.byKey(const Key('configuracion_dialogo_confirmar'));
            expect(
              find.descendant(of: cerrar, matching: find.text('Cerrar sesión')),
              findsOneWidget,
            );
          },
        );

        testWidgets('«Reintentar» con pendientes pasa al aviso de pendientes', (tester) async {
          sinConteo();
          await _montar(tester);
          await abrirHoja(tester);

          conPendientes(1);
          await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('configuracion_aviso_pendientes')), findsOneWidget);
          expect(find.textContaining('Tenés 1 operación sin sincronizar'), findsOneWidget);
          expect(find.text(TextosCerrarSesion.sinRevisar), findsNothing);
        });

        testWidgets('si reintentar vuelve a fallar, sigue igual y se puede reintentar de nuevo', (
          tester,
        ) async {
          sinConteo();
          await _montar(tester);
          await abrirHoja(tester);

          await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
          await tester.pumpAndSettle();

          expect(find.text(TextosCerrarSesion.sinRevisar), findsOneWidget);
          expect(find.text('Todo sincronizado'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(find.byKey(const Key('configuracion_reintentar_conteo')))
                .onPressed,
            isNotNull,
            reason: 'el botón vuelve a habilitarse: nada queda trabado en «Revisando…»',
          );
          expect(find.text('Revisando…'), findsNothing);

          _datos.respuestaResumen = const Right(_resumenBase);
          await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
          await tester.pumpAndSettle();
          expect(find.text('Todo sincronizado'), findsOneWidget);
        });

        testWidgets('doble toque en «Reintentar»: cuenta una sola vez mientras revisa', (
          tester,
        ) async {
          sinConteo();
          await _montar(tester);
          await abrirHoja(tester);
          final antes = _datos.llamadasResumen;

          _datos.demoraResumen = Completer<void>();
          await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
          await tester.pump();
          expect(find.text('Revisando…'), findsOneWidget);
          await tester.tap(
            find.byKey(const Key('configuracion_reintentar_conteo')),
            warnIfMissed: false,
          );
          await tester.pump();
          expect(_datos.llamadasResumen, antes + 1);
          expect(
            tester
                .widget<OutlinedButton>(find.byKey(const Key('configuracion_dialogo_confirmar')))
                .onPressed,
            isNull,
            reason: 'mientras revisa no se cierra la sesión',
          );

          _datos.demoraResumen!.complete();
          await tester.pumpAndSettle();
          expect(_datos.llamadasResumen, antes + 1);
        });

        testWidgets('«Cerrar sesión igual» cierra la sesión sin haber podido contar', (
          tester,
        ) async {
          sinConteo();
          final container = await _montar(tester);
          await abrirHoja(tester);

          await confirmar(tester);
          await tester.pumpAndSettle();

          expect(container.read(sesionProvider).value, isNull);
          expect(_login, findsOneWidget);
        });

        testWidgets(
          'si cerrar falla después de no poder contar, muestra el error y deja reintentar',
          (tester) async {
            sinConteo();
            local.fallar = true;
            await _montar(tester, local: local);
            await abrirHoja(tester);

            await confirmar(tester);
            await tester.pumpAndSettle();

            expect(find.byKey(const Key('configuracion_error_cierre')), findsOneWidget);
            expect(find.text(TextosCerrarSesion.sinRevisar), findsNothing);
            expect(find.byKey(const Key('configuracion_reintentar')), findsOneWidget);
          },
        );

        testWidgets('si el conteo lanza una excepción en el reintento, no se traba', (
          tester,
        ) async {
          var llamadas = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: temaClaro(),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => mostrarHojaCerrarSesion(
                    context,
                    pendientes: null,
                    cerrar: () async => true,
                    contar: () async {
                      llamadas++;
                      throw StateError('falla inesperada');
                    },
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('abrir'));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
          await tester.pumpAndSettle();

          expect(llamadas, 1);
          expect(find.text(TextosCerrarSesion.sinRevisar), findsOneWidget);
          expect(find.text('Revisando…'), findsNothing);
        });

        testWidgets('volver atrás y reentrar: la hoja vuelve a contar desde cero', (tester) async {
          sinConteo();
          await _montar(tester);
          await abrirHoja(tester);
          await tester.tap(find.byKey(const Key('configuracion_dialogo_cancelar')));
          await tester.pumpAndSettle();

          _datos.respuestaResumen = const Right(_resumenBase);
          await abrirHoja(tester);

          expect(find.text('Todo sincronizado'), findsOneWidget);
        });
      });

      testWidgets(
        'A04 Cerrando sesión: progreso, sin cancelar y sin cerrar la hoja; un solo cierre',
        (tester) async {
          local.demora = Completer<void>();
          final container = await _montar(tester, local: local);
          await abrirHoja(tester);

          await confirmar(tester);
          await tester.tap(
            find.byKey(const Key('configuracion_dialogo_confirmar')),
            warnIfMissed: false,
          );
          await tester.pump();

          final confirmarBoton = find.byKey(const Key('configuracion_dialogo_confirmar'));
          expect(
            find.descendant(of: confirmarBoton, matching: find.text('Cerrando sesión')),
            findsOneWidget,
          );
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(tester.widget<FilledButton>(confirmarBoton).onPressed, isNull);
          expect(
            tester
                .widget<OutlinedButton>(find.byKey(const Key('configuracion_dialogo_cancelar')))
                .onPressed,
            isNull,
          );
          await tester.tapAt(const Offset(10, 10));
          await tester.pump();
          expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsOneWidget);
          expect(_remote.llamadasCerrarSesion, 1, reason: 'doble tap: un solo cierre');

          local.demora!.complete();
          await tester.pumpAndSettle();
          expect(container.read(sesionProvider).value, isNull);
          expect(_login, findsOneWidget);
          expect(local.intentos, 1);
        },
      );

      testWidgets('A06 Error al cerrar: aviso, «Reintentar» y «Cancelar»', (tester) async {
        local.fallar = true;
        final container = await _montar(tester, local: local);
        await abrirHoja(tester);

        await confirmar(tester);
        await tester.pumpAndSettle();

        expect(find.text('No pudimos cerrar la sesión. Probá de nuevo.'), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Cancelar'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'nada queda cargando');
        expect(container.read(sesionProvider).value, isNotNull);

        await tester.tap(find.byKey(const Key('configuracion_dialogo_cancelar')));
        await tester.pumpAndSettle();
        expect(find.byType(ConfiguracionPage), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('configuracion_cerrar_sesion')))
              .onPressed,
          isNotNull,
          reason: 'la falla a mitad del cierre no deja el botón trabado',
        );
      });

      testWidgets('A06 «Reintentar» vuelve a intentar y, si sale, cierra la sesión', (
        tester,
      ) async {
        local.fallar = true;
        final container = await _montar(tester, local: local);
        await abrirHoja(tester);
        await confirmar(tester);
        await tester.pumpAndSettle();

        local.fallar = false;
        await tester.tap(find.byKey(const Key('configuracion_reintentar')));
        await tester.pumpAndSettle();

        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
        expect(local.intentos, 2);
      });

      testWidgets('dos «Reintentar» seguidos antes de que termine el primero: un solo intento', (
        tester,
      ) async {
        local.fallar = true;
        await _montar(tester, local: local);
        await abrirHoja(tester);
        await confirmar(tester);
        await tester.pumpAndSettle();
        expect(local.intentos, 1);

        local.fallar = false;
        local.demora = Completer<void>();
        final posicion = tester.getCenter(find.byKey(const Key('configuracion_reintentar')));
        await tester.tapAt(posicion);
        await tester.pump();
        await tester.tapAt(posicion);
        await tester.pump();
        expect(local.intentos, 2);

        local.demora!.complete();
        await tester.pumpAndSettle();
        expect(local.intentos, 2);
        expect(_login, findsOneWidget);
      });

      testWidgets('un error, cancelar y volver a abrir la hoja: arranca limpia, sin el error', (
        tester,
      ) async {
        local.fallar = true;
        await _montar(tester, local: local);
        await abrirHoja(tester);
        await confirmar(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('configuracion_dialogo_cancelar')));
        await tester.pumpAndSettle();

        await abrirHoja(tester);

        expect(find.byKey(const Key('configuracion_error_cierre')), findsNothing);
        expect(find.text('Todo sincronizado'), findsOneWidget);
      });

      testWidgets('si el cierre lanza una excepción, la hoja muestra el error y no queda trabada', (
        tester,
      ) async {
        var intentos = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: temaClaro(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => mostrarHojaCerrarSesion(
                  context,
                  pendientes: 0,
                  cerrar: () async {
                    intentos++;
                    throw StateError('falla inesperada');
                  },
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
        await tester.pumpAndSettle();

        expect(intentos, 1);
        expect(find.byKey(const Key('configuracion_error_cierre')), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byKey(const Key('configuracion_reintentar')), findsOneWidget);
      });

      testWidgets('si el cierre lanza pero la sesión ya quedó cerrada, no muestra un error falso', (
        tester,
      ) async {
        final container = await _montar(
          tester,
          extras: [
            cerrarSesionUseCaseProvider.overrideWithValue(
              CerrarSesionUseCase(_RepoQueLanzaAlCerrar()),
            ),
          ],
        );
        await abrirHoja(tester);

        await confirmar(tester);
        await tester.pumpAndSettle();

        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
        expect(find.byKey(const Key('configuracion_error_cierre')), findsNothing);
        expect(find.text('No pudimos cerrar la sesión. Probá de nuevo.'), findsNothing);
        expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsNothing);
      });

      testWidgets('volver con la hoja abierta la cierra sin cerrar la sesión', (tester) async {
        final container = await _montar(tester);
        await abrirHoja(tester);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('configuracion_dialogo_cierre')), findsNothing);
        expect(container.read(sesionProvider).value, isNotNull);
      });

      testWidgets('A05 Cierre sin conexión → login con el aviso, sin borrar nada del teléfono', (
        tester,
      ) async {
        final container = await _montar(tester);
        _remote.simularSinConexion = true;
        await abrirHoja(tester);

        await confirmar(tester);
        await tester.pumpAndSettle();

        expect(_login, findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('login_aviso_sesion')),
            matching: find.text(
              'Cerraste sesión en este teléfono. Se va a cerrar por completo cuando haya conexión.',
            ),
          ),
          findsOneWidget,
        );
        expect(container.read(sesionProvider).value, isNull);
        expect(_datos.borrados, isEmpty, reason: 'cerrar sesión nunca borra datos locales');
      });
    });

    // QA #56 — HU-AUTH-006, «Edge -logout en medio de un sync activo»: el motor de sync real, con
    // un backend en memoria que no contesta hasta que el test lo suelta, y la app armada como en
    // producción (`app.dart` dispara un ciclo al abrir la pantalla principal). El cierre espera al
    // ciclo hasta 5 s y, si no termina, cierra la DB igual.
    Future<({SyncEngine motor, _TransporteQueSeTraba servidor, ProviderContainer container})>
    montarConSyncEnVuelo(WidgetTester tester) async {
      final servidor = _TransporteQueSeTraba();
      final motor = SyncEngine(
        specs: SpecRegistry([SyncSpec.push('venta')], allEntities: {'venta'}),
        transport: servidor,
        jobs: InMemoryJobStore(),
        store: InMemoryLocalStore(),
      );
      addTearDown(() async {
        if (!servidor.compuerta.isCompleted) servidor.compuerta.complete();
        await motor.dispose();
      });
      // Una venta sin subir: el ciclo que arranca al abrir la pantalla principal la manda al backend.
      await motor.stage('venta', Op.insert, {'id': 'venta-1'}, clientOpId: 'op-1');
      final container = await _montar(tester, extras: [motorSyncProvider.overrideWithValue(motor)]);
      expect(servidor.llamadas, greaterThan(0), reason: 'hay un ciclo de sync en vuelo');
      return (motor: motor, servidor: servidor, container: container);
    }

    Future<void> cerrarSesionConfirmando(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pump();
    }

    testWidgets(
      'Escenario: Edge -logout en medio de un sync activo (espera con timeout de 5s, o cancela '
      'limpiamente): si el ciclo termina antes del timeout, la DB se cierra recién después',
      (tester) async {
        final (:motor, :servidor, :container) = await montarConSyncEnVuelo(tester);

        await cerrarSesionConfirmando(tester);
        await tester.pump(const Duration(seconds: 3));
        expect(
          container.read(cierresDbLocalProvider).pedidos,
          0,
          reason: 'el ciclo en curso todavía usa la DB: no se cierra debajo',
        );
        expect(container.read(sesionProvider).value, isNotNull);

        servidor.compuerta.complete();
        await tester.pumpAndSettle();

        expect(container.read(cierresDbLocalProvider).pedidos, 1);
        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
        expect(_datos.borrados, isEmpty, reason: 'cerrar sesión nunca borra datos locales');
        expect(tester.takeException(), isNull);
        await motor.settled;
      },
    );

    testWidgets(
      'Edge -logout en medio de un sync activo: si el ciclo no termina en 5 s, el cierre sigue y '
      'cierra la DB igual',
      (tester) async {
        final (:motor, :servidor, :container) = await montarConSyncEnVuelo(tester);

        await cerrarSesionConfirmando(tester);
        await tester.pump(const Duration(milliseconds: 4900));
        expect(
          container.read(cierresDbLocalProvider).pedidos,
          0,
          reason: 'todavía dentro de los 5 s',
        );
        expect(container.read(sesionProvider).value, isNotNull);

        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        expect(container.read(cierresDbLocalProvider).pedidos, 1);
        expect(container.read(sesionProvider).value, isNull);
        expect(
          _login,
          findsOneWidget,
          reason: 'la UI llega al login aunque el backend no conteste',
        );
        expect(_remote.llamadasCerrarSesion, 1);
        expect(_datos.borrados, isEmpty);

        // El backend contesta tarde: el ciclo termina sin dejar nada colgado ni lanzar.
        servidor.compuerta.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await motor.settled;
      },
    );

    // Decisión del 29/10 en #542 (P3): el motor no cancela el ciclo; vencidos los 5 s se cierra la
    // DB igual, lo que no subió queda en la cola y se retoma al volver a entrar, sin duplicarse.
    testWidgets(
      'Edge -logout en medio de un sync activo: la operación que iba en vuelo se retoma al volver '
      'a entrar y sube una sola vez',
      (tester) async {
        var ahora = DateTime.utc(2026, 10, 29, 12);
        final cola = InMemoryJobStore(clock: () => ahora);
        final servidor = _TransporteQuePierdeLaPrimeraRespuesta();
        final specs = SpecRegistry([SyncSpec.push('venta')], allEntities: {'venta'});
        final motor = SyncEngine(
          specs: specs,
          transport: servidor,
          jobs: cola,
          store: InMemoryLocalStore(),
        );
        SyncEngine? motorDeLaNuevaSesion;
        addTearDown(() async {
          if (!servidor.respuesta.isCompleted) servidor.respuesta.complete();
          await motor.dispose();
          await motorDeLaNuevaSesion?.dispose();
        });
        await motor.stage('venta', Op.insert, {'id': 'venta-1'}, clientOpId: 'op-1');
        final container = await _montar(
          tester,
          extras: [motorSyncProvider.overrideWithValue(motor)],
        );
        expect(servidor.appliedOpIds, {'op-1'}, reason: 'el servidor guardó la venta');
        expect(cola.withState(JobState.inFlight), hasLength(1), reason: 'el teléfono no se enteró');

        await cerrarSesionConfirmando(tester);
        await tester.pump(const Duration(milliseconds: 5100));
        await tester.pumpAndSettle();

        expect(container.read(cierresDbLocalProvider).pedidos, 1);
        expect(_login, findsOneWidget);
        expect(
          cola.withState(JobState.inFlight),
          hasLength(1),
          reason: 'cerrar sesión no pierde la operación: queda en la cola',
        );
        expect(cola.withState(JobState.done), isEmpty);

        // Vuelve a entrar: un motor nuevo sobre la misma cola. La operación colgada ya pasó su plazo.
        ahora = ahora.add(const Duration(minutes: 11));
        motorDeLaNuevaSesion = SyncEngine(
          specs: specs,
          transport: servidor,
          jobs: cola,
          store: InMemoryLocalStore(),
        );
        final salida = (await tester.runAsync(() => motorDeLaNuevaSesion!.syncNow()))!;

        expect(salida.ok, isTrue);
        expect(servidor.batches, hasLength(2), reason: 'se volvió a mandar');
        expect(servidor.appliedOpIds, {'op-1'}, reason: 'el servidor la reconoce: una sola vez');
        expect(servidor.rowsOf('venta'), hasLength(1));
        expect(cola.withState(JobState.done), hasLength(1));
        expect(cola.withState(JobState.inFlight), isEmpty);
        expect(cola.withState(JobState.pending), isEmpty);
      },
    );

    // QA #542: la espera de hasta 5 s no puede dejar a la persona mirando una pantalla que parece no
    // haber hecho caso, ni permitirle pedir el cierre dos veces o salir de la hoja a la mitad.
    testWidgets(
      'mientras el cierre espera al ciclo de sync la hoja dice «Cerrando sesión», no admite '
      'un segundo pedido ni el atrás, y la DB se cierra una sola vez',
      (tester) async {
        final (:motor, :servidor, :container) = await montarConSyncEnVuelo(tester);

        await cerrarSesionConfirmando(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Cerrando sesión'), findsWidgets);
        expect(container.read(sesionProvider).value, isNotNull);

        // Un segundo toque en el botón de la hoja y el atrás del sistema: no hacen nada.
        await tester.tap(
          find.byKey(const Key('configuracion_dialogo_confirmar')),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Cerrando sesión'), findsWidgets, reason: 'la hoja sigue hasta terminar');

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(container.read(cierresDbLocalProvider).pedidos, 1);
        expect(_remote.llamadasCerrarSesion, 1);
        expect(_login, findsOneWidget);
        servidor.compuerta.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await motor.settled;
      },
    );

    testWidgets('sin ningún sync en curso el cierre no espera nada', (tester) async {
      final container = await _montar(tester);

      await cerrarSesionConfirmando(tester);
      await tester.pumpAndSettle();

      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget);
    });

    // QA #56 — HU-AUTH-006, caso borde «Logout en medio de un backup»: el respaldo en Drive que la
    // app hace con el motor real (#185). No se cancela a mitad (como el ciclo de sync, decisión del
    // 29/10 en #542, P3): el cierre no lo espera ni se traba por él, y lo que el respaldo haga
    // después, con la sesión ya cerrada, no tira nada ni marca a la cuenta con un error de Drive.
    testWidgets(
      'caso borde: logout en medio de un backup cierra la sesión sin esperarlo y el backup, al '
      'terminar o fallar, no rompe nada ni marca el Drive',
      (tester) async {
        final drive = RespaldoDriveArmado();
        final archivo = _ArchivoQueSeTraba();
        final motor = SyncEngine(
          specs: SpecRegistry([SyncSpec.push('venta')], allEntities: {'venta'}),
          transport: FakeSyncTransport(),
          jobs: InMemoryJobStore(),
          store: InMemoryLocalStore(),
          backup: BackupService(archive: archivo, crypto: FakeCrypto(), snapshot: FakeSnapshot()),
        );
        addTearDown(() async {
          if (!archivo.compuerta.isCompleted) archivo.compuerta.complete();
          await motor.dispose();
        });
        final container = await _montar(
          tester,
          extras: [
            motorSyncProvider.overrideWithValue(motor),
            respaldoDriveRepositoryProvider.overrideWithValue(drive.repo),
          ],
        );
        final usuarioId = container.read(sesionProvider).value!.usuarioId;
        await drive.repo.conectar(usuarioId);

        // El respaldo que pidió la persona queda subiendo: Drive todavía no contestó.
        final respaldo = container
            .read(servicioRespaldoProvider)
            .respaldar(OrigenRespaldo.pedidoPorLaPersona);
        await tester.pump();
        expect(archivo.subidas, 1, reason: 'hay un respaldo en vuelo');

        await cerrarSesionConfirmando(tester);
        await tester.pumpAndSettle();

        expect(container.read(sesionProvider).value, isNull);
        expect(container.read(cierresDbLocalProvider).pedidos, 1);
        expect(_login, findsOneWidget, reason: 'el respaldo no frena el cierre');
        expect(_datos.borrados, isEmpty, reason: 'cerrar sesión nunca borra datos locales');

        // Drive contesta tarde, con la sesión ya cerrada.
        archivo.compuerta.complete();
        await tester.pumpAndSettle();
        final resultado = await respaldo;

        expect(resultado, anyOf(isA<RespaldoHecho>(), isA<RespaldoFallido>()));
        expect(tester.takeException(), isNull);
        expect(container.read(sesionProvider).value, isNull);
        expect(_login, findsOneWidget);
        expect(
          (await drive.repo.estado(usuarioId)).fold((_) => null, (e) => e),
          isA<DriveConectada>(),
          reason: 'cerrar sesión a mitad de un respaldo no deja a la cuenta con un error de Drive',
        );
      },
    );

    // QA #56 — HU-AUTH-006, caso borde «Logout justo cuando entra un push»: la push ya estaba
    // atendiéndose cuando se cerró la sesión, y otra llega con la sesión cerrada. Ninguna se avisa
    // sobre la pantalla de ingreso (el aviso sutil de arriba es de la sesión que se cerró), ni
    // vuelve a aparecer al entrar de nuevo.
    testWidgets('caso borde: logout justo cuando entra un push notification descarta el push', (
      tester,
    ) async {
      final push = PushRemotasEnMemoria();
      final centro = CentroArnes();
      final puerta = Completer<void>();
      final aviso = find.byKey(const Key('aviso_push_en_app_abrir'));
      final container = await _montar(
        tester,
        extras: [
          pushRemotasProvider.overrideWithValue(push),
          ...centro.overrides,
          auditoriaPushRepositoryProvider.overrideWithValue(AuditoriaPushEnMemoria()),
          datosLocalesDePushRepositoryProvider.overrideWithValue(DatosLocalesDePushEnMemoria()),
        ],
      );

      // Control: con la sesión abierta, una push se avisa arriba de la pantalla.
      push.llegaConLaAppAbierta(_pedidoAutorizado(_eventoDelPush));
      await tester.pump(const Duration(milliseconds: 50));
      expect(aviso, findsOneWidget);
      await tester.tap(find.byKey(const Key('aviso_push_en_app_cerrar')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(aviso, findsNothing);

      // Entra otra y todavía se está guardando cuando la persona confirma el cierre.
      centro.historial.puertaAlRegistrar = puerta;
      push.llegaConLaAppAbierta(_pedidoAutorizado(_otroEventoDelPush));
      await tester.pump(const Duration(milliseconds: 50));
      expect(aviso, findsNothing, reason: 'la push todavía se está guardando');

      await cerrarSesionConfirmando(tester);
      await tester.pumpAndSettle();
      expect(container.read(sesionProvider).value, isNull);
      expect(_login, findsOneWidget);

      // Termina de guardarse con la sesión cerrada: no se avisa sobre el ingreso.
      puerta.complete();
      await tester.pump(const Duration(milliseconds: 100));
      expect(aviso, findsNothing);
      expect(find.text('Tu pedido fue autorizado'), findsNothing);

      // Otra llega con la sesión cerrada: nadie la escucha, no se guarda ni se avisa.
      push.llegaConLaAppAbierta(_pedidoAutorizado(_eventoDeLaSesionCerrada));
      await tester.pump(const Duration(milliseconds: 100));
      expect(aviso, findsNothing);
      expect(
        centro.historial.filas.map((n) => n.id),
        isNot(contains('push-$_eventoDeLaSesionCerrada')),
        reason: 'la push de la sesión cerrada se descarta',
      );

      // Al volver a entrar no reaparece ningún aviso de la sesión anterior.
      await tester.enterText(find.byKey(const Key('login_email')), 'ana@example.com');
      await tester.enterText(find.byKey(const Key('login_password')), 'secreto123');
      await tester.ensureVisible(_login);
      await tester.tap(_login);
      await tester.pumpAndSettle();
      expect(container.read(sesionProvider).value, isNotNull);
      expect(aviso, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('HU-AUTH-010 — entrada desde Configuración', () {
    testWidgets('«Borrar datos locales» abre la vista 19 con el resumen', (tester) async {
      await _montar(tester);
      await _abrirBorrado(tester);

      expect(find.byType(BorrarDatosLocalesPage), findsOneWidget);
      expect(find.byKey(const Key('borrar_datos_resumen')), findsOneWidget);
    });
  });

  group('Accesibilidad', () {
    testWidgets('Configuración cumple las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      await _montar(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      handle.dispose();
    });

    testWidgets('el diálogo de confirmación con operaciones pendientes cumple las guías', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      _datos.respuestaResumen = const Right(
        ResumenDatosLocales(
          personas: 0,
          visitas: 0,
          operacionesSinSincronizar: 3,
          hayBackupEnDrive: false,
        ),
      );
      await _montar(tester);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('el aviso de error con "Reintentar" cumple las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      final local = _LocalQueNoBorra()..fallar = true;
      await _montar(tester, local: local);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cerrar la sesión. Probá de nuevo.'), findsOneWidget);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('la hoja «No pudimos revisar» (con «Reintentar») cumple las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      _datos.respuestaResumen = const Left(FailureInesperado(causa: 'sin db'));
      await _montar(tester);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      _datos.demoraResumen = Completer<void>();
      await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
      await tester.pump();
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      _datos.demoraResumen!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('con textScaler 2.0 la hoja «No pudimos revisar» no desborda ni en «Revisando…»', (
      tester,
    ) async {
      _pantalla(tester, const Size(360, 740));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      _datos.respuestaResumen = const Left(FailureInesperado(causa: 'sin db'));
      await _montar(tester);

      await _tocar(tester, find.byKey(const Key('configuracion_cerrar_sesion')));
      expect(find.byKey(const Key('configuracion_aviso_sin_revisar')), findsOneWidget);
      expect(tester.takeException(), isNull);

      _datos.demoraResumen = Completer<void>();
      await tester.ensureVisible(find.byKey(const Key('configuracion_reintentar_conteo')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('configuracion_reintentar_conteo')));
      await tester.pump();
      expect(find.text('Revisando…'), findsOneWidget);
      expect(tester.takeException(), isNull);
      _datos.demoraResumen!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('la hoja sin pendientes y la hoja cerrando cumplen las guías', (tester) async {
      final handle = tester.ensureSemantics();
      _pantalla(tester, const Size(390, 844));
      final local = _LocalQueNoBorra()..demora = Completer<void>();
      await _montar(tester, local: local);

      await tester.ensureVisible(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.tap(find.byKey(const Key('configuracion_cerrar_sesion')));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      await tester.tap(find.byKey(const Key('configuracion_dialogo_confirmar')));
      await tester.pump();
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      local.demora!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('con textScaler 2.0 no hay overflow en las hojas de cierre (A02 a A06) ni con '
        'nombre largo', (tester) async {
      _pantalla(tester, const Size(360, 740));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      _datos.respuestaResumen = const Right(
        ResumenDatosLocales(
          personas: 0,
          visitas: 0,
          operacionesSinSincronizar: 12345,
          hayBackupEnDrive: false,
        ),
      );
      final local = _LocalQueNoBorra()..fallar = true;
      await _montar(
        tester,
        local: local,
        extras: [
          nombreCuentaProvider.overrideWithValue(
            'María de los Ángeles Fernández de la Vega y Rodríguez-Silva',
          ),
        ],
      );
      expect(tester.takeException(), isNull);

      await _tocar(tester, find.byKey(const Key('configuracion_cerrar_sesion')));
      expect(find.byKey(const Key('configuracion_aviso_pendientes')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tocar(tester, find.byKey(const Key('configuracion_dialogo_confirmar')));
      expect(find.byKey(const Key('configuracion_error_cierre')), findsOneWidget);
      expect(tester.takeException(), isNull);

      local.demora = Completer<void>();
      await tester.ensureVisible(find.byKey(const Key('configuracion_reintentar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('configuracion_reintentar')));
      await tester.pump();
      expect(find.text('Cerrando sesión'), findsWidgets);
      expect(tester.takeException(), isNull);
      local.demora!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a 360 px y texto 2.0 el título no se parte y el correo se corta en «@» y «.»', (
      tester,
    ) async {
      _pantalla(tester, const Size(360, 740));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _montar(tester);

      final titulo = tester.renderObject<RenderParagraph>(find.text('Configuración'));
      final cajas = titulo.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: titulo.text.toPlainText().length),
      );
      expect(cajas, hasLength(1), reason: 'una sola línea: encoge en vez de partirse');
      final caja = find.ancestor(of: find.text('Configuración'), matching: find.byType(FittedBox));
      expect(tester.getRect(caja.first).right, lessThanOrEqualTo(360));

      final correo = find.byKey(const Key('configuracion_email'));
      expect(find.ancestor(of: correo, matching: find.byType(FittedBox)), findsNothing);
      expect(tester.getRect(correo).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });
  });

  group('Aviso de privacidad (#445) — «Mostrar el aviso de privacidad»', () {
    final interruptor = find.byKey(const Key('configuracion_aviso_privacidad'));

    bool encendido(WidgetTester tester) => tester.widget<SwitchListTile>(interruptor).value;

    Future<({ProviderContainer container, AvisoPrivacidadEnMemoria repo, String cuenta})> abrir(
      WidgetTester tester, {
      bool escondidoAntes = false,
      void Function(AvisoPrivacidadEnMemoria repo)? preparar,
    }) async {
      final repo = AvisoPrivacidadEnMemoria();
      preparar?.call(repo);
      final container = await _montar(
        tester,
        extras: [avisoPrivacidadRepositoryProvider.overrideWithValue(repo)],
      );
      final cuenta = container.read(sesionProvider).value!.usuarioId;
      if (escondidoAntes) {
        await repo.ocultar(cuenta);
        container.invalidate(avisoPrivacidadOcultoProvider(cuenta));
        await tester.pumpAndSettle();
      }
      return (container: container, repo: repo, cuenta: cuenta);
    }

    testWidgets('por defecto el aviso se muestra: el interruptor está encendido y dice qué hace', (
      tester,
    ) async {
      await abrir(tester);

      expect(find.text('Mostrar el aviso de privacidad'), findsOneWidget);
      expect(
        find.text(
          'Sale cuando agregás una persona o una nota, para recordarte que esos datos solo viven en tu celular.',
        ),
        findsOneWidget,
      );
      expect(encendido(tester), isTrue);
    });

    testWidgets('apagarlo esconde el aviso de esta cuenta y lo guarda', (tester) async {
      final a = await abrir(tester);

      await tester.tap(interruptor);
      await tester.pumpAndSettle();

      expect(encendido(tester), isFalse);
      expect(a.repo.ocultas, {a.cuenta});
    });

    testWidgets('si la cuenta lo había escondido, el interruptor aparece apagado y encenderlo lo '
        'vuelve a mostrar', (tester) async {
      final a = await abrir(tester, escondidoAntes: true);
      expect(encendido(tester), isFalse);

      await tester.tap(interruptor);
      await tester.pumpAndSettle();

      expect(encendido(tester), isTrue);
      expect(a.repo.ocultas, isEmpty);
    });

    testWidgets('falla a mitad: avisa que no se guardó, el interruptor queda como estaba y se '
        'puede reintentar', (tester) async {
      final a = await abrir(tester, preparar: (repo) => repo.fallaAlEscribir = true);

      await tester.tap(interruptor);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('configuracion_aviso_privacidad_falla')), findsOneWidget);
      expect(find.text('No pudimos guardar el cambio. Probá de nuevo.'), findsOneWidget);
      expect(encendido(tester), isTrue, reason: 'no cambió nada');
      expect(a.repo.ocultas, isEmpty);
      expect(
        tester.widget<SwitchListTile>(interruptor).onChanged,
        isNotNull,
        reason: 'nada quedó trabado',
      );

      a.repo.fallaAlEscribir = false;
      await tester.tap(interruptor);
      await tester.pumpAndSettle();
      expect(encendido(tester), isFalse);
      expect(a.repo.ocultas, {a.cuenta});
    });

    testWidgets('doble toque: mientras guarda el interruptor se apaga y se guarda una sola vez', (
      tester,
    ) async {
      final compuerta = Completer<void>();
      final a = await abrir(tester, preparar: (repo) => repo.compuerta = compuerta);

      await tester.tap(interruptor);
      await tester.pump();
      expect(tester.widget<SwitchListTile>(interruptor).onChanged, isNull);
      await tester.tap(interruptor, warnIfMissed: false);
      await tester.pump();

      compuerta.complete();
      await tester.pumpAndSettle();

      expect(a.repo.escrituras, 1);
      expect(encendido(tester), isFalse);
    });

    testWidgets('a 360 px y texto 2.0 no desborda y el interruptor mide al menos 48', (
      tester,
    ) async {
      _pantalla(tester, const Size(360, 740));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await abrir(tester);
      await tester.scrollUntilVisible(interruptor, 200, scrollable: find.byType(Scrollable).first);

      expect(tester.takeException(), isNull);
      expect(tester.getSize(interruptor).height, greaterThanOrEqualTo(48));
    });
  });
}
