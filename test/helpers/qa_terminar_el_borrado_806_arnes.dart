// Arnés del QA de «Terminar el borrado» (HU-AUTH-013, #806): llega a cada estado de la pantalla, en
// cualquier tamaño y escala, y monta la app con una sesión guardada (el caso en que se corta el
// borrado antes de cerrarla).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/models/sesion_model.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'db_local_repository_en_memoria.dart';
import 'qa_vista23_408_arnes.dart' show cargarFuentes408, conCapturas408;
import 'terminar_el_borrado_806_arnes.dart';

export 'qa_vista23_408_arnes.dart' show conCapturas408, usarFuentesReales408;
export 'terminar_el_borrado_806_arnes.dart';

const chico806 = Size(360, 640);
const grande806 = Size(412, 915);

/// Cada estado de «Terminar el borrado» a los que un test puede llegar.
enum Est806 {
  inicio,
  inicioConDrive,
  borrando,
  error,
  fallaDrive,
  fallaDriveSinConexion;

  bool get conDrive =>
      this == inicioConDrive || this == fallaDrive || this == fallaDriveSinConexion;
}

String sufijo806(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()}_x$e';

/// Monta la app con la marca puesta y lleva la pantalla hasta [e].
Future<Mundo806> llegarA806(
  WidgetTester tester,
  Est806 e, {
  Size tamano = chico806,
  double escala = 1,
}) async {
  final m = Mundo806(marca: BorradoPorTerminar(incluirBackupDrive: e.conDrive));
  switch (e) {
    case Est806.borrando:
      m.datos.demora = Completer<void>();
    case Est806.error:
      m.datos.respuestas.insert(0, const Left(FailureInesperado()));
    case Est806.fallaDrive:
      m.datos.respuestas.insert(0, const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado));
    case Est806.fallaDriveSinConexion:
      m.datos.respuestas.insert(
        0,
        const Right(ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion),
      );
    case Est806.inicio || Est806.inicioConDrive:
      break;
  }
  await montar806(tester, m, tamano: tamano, escala: escala);
  if (e.index >= Est806.borrando.index) {
    await tocar806(tester, 'terminar_borrado_boton', asentar: e != Est806.borrando);
  }
  return m;
}

/// La sesión que quedó guardada en el teléfono.
final class LocalConSesion806 implements AuthLocalDataSource {
  LocalConSesion806(this.sesion);

  SesionModel? sesion;

  @override
  Future<SesionModel?> leerSesion() async => sesion;

  @override
  Future<void> guardarSesion(SesionModel s) async => sesion = s;

  @override
  Future<void> borrarSesion() async => sesion = null;
}

/// Como `montar806`, pero con una sesión guardada en el teléfono (el borrado se cortó antes de cerrarla).
Future<LocalConSesion806> montarConSesion806(WidgetTester tester, Mundo806 m) async {
  await cargarFuentes408(tester);
  tester.view.physicalSize = chico806;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final local = LocalConSesion806(
    SesionModel(
      usuarioId: 'u-1',
      email: 'ana@example.com',
      accessToken: 'token',
      // Vencida: la app la renueva al abrir, y ahí se entera de si el servidor la sigue aceptando.
      expiraEn: DateTime.utc(2020),
      nombre: 'Ana',
    ),
  );
  final container = ProviderContainer(
    overrides: <Override>[
      dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
      authRemoteDataSourceProvider.overrideWithValue(m.remote),
      authLocalDataSourceProvider.overrideWithValue(local),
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
  return local;
}

/// La pantalla como PNG en `.dart_tool/qa_capturas/` (solo con `--dart-define=QA_CAPTURAS=true`).
Future<void> capturar806(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/806_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
