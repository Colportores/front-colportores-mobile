// Arnés de la QA de #861 (vista 43 «Cambiá tu contraseña»): montaje del formulario, los estados
// A·01 a A·11 y los finders. Lo usan `qa_vista43_cambiar_contrasena_861_test.dart` y sus guías y
// capturas.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/contrasena_temporal_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/recuperacion_password_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/turno_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cambiar_contrasena_temporal_use_case.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/cambiar_contrasena_temporal_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/contrasena_temporal_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';

const hallazgos43 = bool.fromEnvironment('QA_HALLAZGOS');
const usuario43 = 'usuario-a';
const temporal43 = 'Temporal1';
const buena43 = 'NuevaClave1';

/// El cambio de contraseña en el servidor, con los modos que piden los casos límite.
final class CambioQa implements RecuperacionPasswordRepository {
  int pedidos = 0;
  final recibidas = <String>[];
  Failure? falla;
  Object? lanza;
  Completer<void>? pendiente;

  @override
  String? usuarioId = usuario43;

  @override
  Stream<EnlaceRecuperacion> get enlaces => const Stream.empty();

  @override
  Future<Either<Failure, Unit>> actualizarPassword(String nueva) async {
    pedidos++;
    recibidas.add(nueva);
    await pendiente?.future;
    if (lanza case final e?) throw e;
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

final guardar = find.byKey(const Key('contrasena_temporal_guardar'));
final nueva = find.byKey(const Key('contrasena_temporal_nueva'));
final repetida = find.byKey(const Key('contrasena_temporal_repetida'));
final cerrarSesion = find.byKey(const Key('contrasena_temporal_cerrar_sesion'));
final avisoError = find.byKey(const Key('contrasena_temporal_error'));
final avisoSinConexion = find.byKey(const Key('contrasena_temporal_sin_conexion'));
final avisoGuardando = find.byKey(const Key('contrasena_temporal_guardando_detalle'));
final avisoLista = find.byKey(const Key('contrasena_temporal_lista'));
final avisoAtras = find.byKey(const Key('contrasena_temporal_atras'));
Finder req(String cual) => find.byKey(Key('contrasena_temporal_req_$cual'));

bool habilitado(WidgetTester tester) => tester.widget<FilledButton>(guardar).onPressed != null;
String etiqueta(WidgetTester tester, Finder f) => tester.getSemantics(f).label;

/// Lo que arma cada prueba: el contenedor, el cambio falso y la conexión.
class Montaje {
  Montaje(this.cambio, this.conexion, this.container);
  final CambioQa cambio;
  final StreamController<TipoConexion> conexion;
  final ProviderContainer container;
}

void fijarVista(WidgetTester tester, Size tam, {double escala = 1}) {
  tester.view.physicalSize = tam;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<Montaje> montar(
  WidgetTester tester, {
  Size tam = const Size(360, 640),
  double escala = 1,
  bool oscuro = false,
  TipoConexion conectado = TipoConexion.wifi,
  String? temporal = temporal43,
  PasoContrasenaTemporal paso = PasoContrasenaTemporal.cambiar,
}) async {
  fijarVista(tester, tam, escala: escala);
  final cambio = CambioQa();
  final conexion = StreamController<TipoConexion>.broadcast();
  addTearDown(conexion.close);
  final container = ProviderContainer(
    overrides: [
      conexionProvider.overrideWith((ref) => conexion.stream),
      contrasenaTemporalRepositoryProvider.overrideWithValue(
        ContrasenaTemporalRepositoryImpl(
          ContrasenaTemporalEnMemoria(debenCambiar: {usuario43}),
          AlmacenSeguroEnMemoria(),
        ),
      ),
      cambiarContrasenaTemporalUseCaseProvider.overrideWith(
        (ref) => CambiarContrasenaTemporalUseCase(
          cambio,
          DbLocalRepositoryEnMemoria(),
          TurnoDbLocal(),
          ref.watch(contrasenaTemporalRepositoryProvider),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (temporal != null) container.read(passwordParaDbLocalProvider).recordar(temporal);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: temaClaro(),
        darkTheme: temaOscuro(),
        themeMode: oscuro ? ThemeMode.dark : ThemeMode.light,
        home: CambiarContrasenaTemporalPage(usuarioId: usuario43, paso: paso),
      ),
    ),
  );
  conexion.add(conectado);
  await tester.pumpAndSettle();
  return Montaje(cambio, conexion, container);
}

Future<void> completar(WidgetTester tester, String n, {String? rep}) async {
  await tester.enterText(nueva, n);
  await tester.enterText(repetida, rep ?? n);
  await tester.pump();
}

Future<void> tocarGuardar(WidgetTester tester) async {
  await tester.ensureVisible(guardar);
  await tester.tap(guardar);
}

/// Los estados de la vista 43 a los que se llega desde el formulario suelto (A·09 va por la raíz).
enum Estado43 {
  a01('A·01 al entrar'),
  a02('A·02 lista para guardar'),
  a03('A·03 contraseña débil'),
  a04('A·04 no coinciden'),
  a05('A·05 igual a la temporal'),
  a06('A·06 guardando'),
  a07('A·07 sin conexión'),
  a08('A·08 error'),
  a10('A·10 atrás'),
  a11('A·11 cerrar sesión');

  const Estado43(this.rotulo);
  final String rotulo;

  Future<void> llegar(WidgetTester tester, Montaje m) async {
    switch (this) {
      case a01:
        break;
      case a02:
        await completar(tester, buena43);
      case a03:
        await completar(tester, 'abcde');
      case a04:
        await completar(tester, buena43, rep: 'NuevaClave');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
      case a05:
        await completar(tester, temporal43);
      case a06:
        m.cambio.pendiente = Completer<void>();
        await completar(tester, buena43);
        await tocarGuardar(tester);
        await tester.pump();
      case a07:
        await completar(tester, buena43);
        m.conexion.add(TipoConexion.sinConexion);
        await tester.pump();
        await tester.pump();
      case a08:
        m.cambio.falla = const FailureServidor(status: 500);
        await completar(tester, buena43);
        await tocarGuardar(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      case a10:
        await completar(tester, 'Abcdefg');
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
      case a11:
        await tester.ensureVisible(cerrarSesion);
        await tester.tap(cerrarSesion);
        await tester.pumpAndSettle();
    }
  }
}

Future<void> liberar(WidgetTester tester, Montaje m) async {
  if (m.cambio.pendiente case final p? when !p.isCompleted) p.complete();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

const matriz = <(Size, double)>[
  (Size(360, 640), 1.0),
  (Size(360, 640), 2.0),
  (Size(412, 915), 1.0),
  (Size(412, 915), 2.0),
];

String sufijo(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()} ${e}x';

const conCapturas43 = bool.fromEnvironment('QA_CAPTURAS');

/// Una captura PNG en `.dart_tool/qa_capturas/` (gitignored, nunca al commit).
Future<void> foto43(WidgetTester tester, String nombre) async {
  await tester.runAsync(() async {
    final capa = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & tester.view.physicalSize);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/qa861_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
