// Arnés de «Terminar el borrado» (HU-AUTH-013, seguimiento #806): monta la app entera **sin sesión**, como
// después de que la app se cerró entre la baja de la cuenta y el borrado del teléfono, con la marca
// «baja confirmada» puesta (o no).
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/baja_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:colportores_mobile/features/auth/data/repositories/borrado_por_terminar_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart' show Either, Right;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'db_local_repository_en_memoria.dart';
import 'qa_vista23_408_arnes.dart' show cargarFuentes408;

export 'qa_vista23_408_arnes.dart' show usarFuentesReales408;

/// Lo que el borrado del teléfono hace en cada llamada.
final class DatosFalsos806 implements DatosLocalesRepository {
  /// Qué contesta `borrar`, en orden; la última se repite.
  final List<Either<Failure, ResultadoBorradoDatosLocales>> respuestas = [
    const Right(ResultadoBorradoDatosLocales.completo),
  ];

  /// Con algo, `borrar` espera a que se complete (el borrado en vuelo).
  Completer<void>? demora;

  /// Con algo, `borrar` lanza (lo que el dominio no debería hacer).
  Object? lanzar;

  final List<bool> borradosConDrive = [];
  final List<bool> reintentos = [];
  int llamadasResumen = 0;

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    llamadasResumen++;
    return const Right(
      ResumenDatosLocales(
        personas: 0,
        visitas: 0,
        operacionesSinSincronizar: 0,
        hayBackupEnDrive: false,
      ),
    );
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    borradosConDrive.add(incluirBackupDrive);
    reintentos.add(reintento);
    await demora?.future;
    final l = lanzar;
    if (l != null) throw l;
    return respuestas.length > 1 ? respuestas.removeAt(0) : respuestas.first;
  }
}

/// La sesión guardada en el teléfono, que puede no dejarse borrar (el almacén seguro roto).
final class LocalFalso806 implements AuthLocalDataSource {
  bool fallarAlBorrar = false;

  @override
  Future<SesionModel?> leerSesion() async => null;

  @override
  Future<void> guardarSesion(SesionModel sesion) async {}

  @override
  Future<void> borrarSesion() async {
    if (fallarAlBorrar) throw StateError('el almacén no deja borrar la sesión');
  }
}

final class MonitorFalso806 implements MonitorConectividad {
  TipoConexion inicial = TipoConexion.sinConexion;
  final controlador = StreamController<TipoConexion>.broadcast();

  @override
  Future<TipoConexion> actual() async => inicial;

  @override
  Stream<TipoConexion> get cambios => controlador.stream;
}

/// Todo lo que el test puede tocar antes y después de montar la app.
final class Mundo806 {
  Mundo806({BorradoPorTerminar? marca}) : marcas = BorradoPorTerminarEnMemoria(marca);

  /// La marca en el almacén: sobrevive a «cerrar y abrir la app» ([reabrir806]).
  final BorradoPorTerminarEnMemoria marcas;
  final datos = DatosFalsos806();
  final baja = BajaCuentaEnMemoria();

  /// Sin conexión por defecto: terminar el borrado no la pide.
  final monitor = MonitorFalso806();
  final remote = AuthRemoteDataSourceEnMemoria(credenciales: const {});
  final local = LocalFalso806();
  late ProviderContainer container;

  /// Los contenedores que ya se soltaron al «cerrar la app»: no se sueltan dos veces.
  final soltados = <ProviderContainer>{};
}

Finder k806(String clave) => find.byKey(Key(clave));

/// Monta la app con un contenedor nuevo (un arranque en frío), sobre lo que [m] tiene guardado.
Future<void> montar806(
  WidgetTester tester,
  Mundo806 m, {
  Size tamano = const Size(360, 640),
  double escala = 1,
}) async {
  await cargarFuentes408(tester);
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (escala != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = escala;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final container = ProviderContainer(
    overrides: <Override>[
      dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
      authRemoteDataSourceProvider.overrideWithValue(m.remote),
      authLocalDataSourceProvider.overrideWithValue(m.local),
      datosLocalesRepositoryProvider.overrideWithValue(m.datos),
      bajaCuentaRemoteDataSourceProvider.overrideWithValue(m.baja),
      borradoPorTerminarRepositoryProvider.overrideWithValue(m.marcas),
      monitorConectividadProvider.overrideWithValue(m.monitor),
    ],
  );
  addTearDown(() {
    if (m.soltados.add(container)) container.dispose();
  });
  m.container = container;
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
}

/// «Cerrar la app y abrirla de nuevo»: lo único que sobrevive es lo guardado en el teléfono.
Future<void> reabrir806(WidgetTester tester, Mundo806 m, {double escala = 1}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  if (m.soltados.add(m.container)) m.container.dispose();
  await montar806(tester, m, escala: escala);
}

Future<void> tocar806(WidgetTester tester, String clave, {bool asentar = true}) async {
  await tester.scrollUntilVisible(
    k806(clave),
    200,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pump();
  await tester.tap(k806(clave));
  if (asentar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Suelta lo que dejó trabado el estado y deja correr los cuadros pendientes.
Future<void> liberar806(WidgetTester tester, Mundo806 m) async {
  final d = m.datos.demora;
  if (d != null && !d.isCompleted) d.complete();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}
