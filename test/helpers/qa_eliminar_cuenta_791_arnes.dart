// Arnés del QA de «Eliminar mi cuenta» (HU-AUTH-013, #791, pedido E1 con la vista 19 como base): lleva
// la pantalla a cada artboard de la vista 19 que aplica y a los estados que el canvas no dibuja, desde
// Configuración o desde la pantalla de cuenta suspendida, en cualquier tamaño y escala de texto. Las
// capturas solo se sacan con `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas` (fuera
// de git).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/baja_cuenta_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/estado_cuenta_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/asignacion_campania_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/baja_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/estado_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_intentos_borrado.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/intentos_borrado_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/sincronizador_manual.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/asignacion_campania_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/borrado_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/configuracion/presentation/providers/nombre_cuenta_provider.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart' show Either, Left, Right, Unit, unit;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'db_local_repository_en_memoria.dart';
import 'qa_vista23_408_arnes.dart' show cargarFuentes408, conCapturas408;

export 'qa_vista23_408_arnes.dart' show conCapturas408, usarFuentesReales408;

const chico791 = Size(360, 640);
const grande791 = Size(412, 915);

const password791 = 'Secreto123';
const frase791 = 'ELIMINAR-CUENTA-LUCIA-SILVA';
const correo791 = 'ana@example.com';

String sufijo791(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()}_x$e';

ResumenDatosLocales resumen791({int? pendientes = 0, bool drive = true, int fotos = 0}) =>
    ResumenDatosLocales(
      personas: 48,
      visitas: 212,
      operacionesSinSincronizar: pendientes,
      hayBackupEnDrive: drive,
      fotosDeTicketsSinSubir: fotos,
    );

final class DatosFalsos791 implements DatosLocalesRepository {
  /// Respuestas de `resumen()` en orden; la última se repite.
  final List<Either<Failure, ResumenDatosLocales>> respuestas = [Right(resumen791())];
  Either<Failure, ResultadoBorradoDatosLocales> respuestaBorrado = const Right(
    ResultadoBorradoDatosLocales.completo,
  );
  Completer<void>? demoraBorrado;
  Completer<void>? demoraResumen;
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
    return respuestaBorrado;
  }
}

final class SincronizadorFalso791 implements SincronizadorManual {
  Either<Failure, Unit> respuesta = const Right(unit);
  Completer<void>? demora;
  int llamadas = 0;
  void Function()? alSincronizar;

  @override
  Future<Either<Failure, Unit>> sincronizarAhora() async {
    llamadas++;
    await demora?.future;
    alSincronizar?.call();
    return respuesta;
  }
}

final class IntentosEnMemoria791 implements IntentosBorradoRepository {
  EstadoIntentosBorrado estado = EstadoIntentosBorrado.limpio;

  @override
  Future<EstadoIntentosBorrado> leer() async => estado;

  @override
  Future<void> guardar(EstadoIntentosBorrado nuevo) async => estado = nuevo;

  @override
  Future<void> limpiar() async => estado = EstadoIntentosBorrado.limpio;
}

final class MonitorFalso791 implements MonitorConectividad {
  TipoConexion inicial = TipoConexion.wifi;
  final controlador = StreamController<TipoConexion>.broadcast();

  @override
  Future<TipoConexion> actual() async => inicial;

  @override
  Stream<TipoConexion> get cambios => controlador.stream;
}

/// Todo lo que el test puede tocar antes y después de montar la pantalla.
final class Mundo791 {
  Mundo791({
    this.nombre = 'Lucía Silva',
    this.cuenta = EstadoCuenta.activa,
    Map<String, String> credenciales = const {correo791: password791},
    AuthLocalDataSource? local,
  }) : remote = AuthRemoteDataSourceEnMemoria(credenciales: credenciales),
       local = local ?? AuthLocalDataSourceEnMemoria(),
       baja = BajaCuentaEnMemoria(ahora: () => DateTime.utc(2026, 12, 1, 15)),
       estadoCuenta = EstadoCuentaEnMemoria(estado: cuenta);

  final String? nombre;
  final EstadoCuenta cuenta;
  final AuthRemoteDataSourceEnMemoria remote;

  /// La sesión guardada en el teléfono (un test puede pasar una que falle al borrarla, #852).
  final AuthLocalDataSource local;
  final BajaCuentaEnMemoria baja;
  final EstadoCuentaEnMemoria estadoCuenta;
  final datos = DatosFalsos791();
  final sync = SincronizadorFalso791();
  final intentos = IntentosEnMemoria791();

  /// La revocación que un cierre sin señal dejó pendiente (#854): vive en el «almacén» del teléfono,
  /// así que sobrevive a una app que se cierra y se abre de nuevo con el mismo mundo.
  final pendientes = RevocacionPendienteEnMemoria();
  final monitor = MonitorFalso791();
  final db = dbLocalYaPreparada();
  final ahora = DateTime.utc(2026, 12, 1, 12);
  late ProviderContainer container;

  bool get desdeSuspendida => cuenta == EstadoCuenta.suspendida;
}

Finder k791(String clave) => find.byKey(Key(clave));

/// Como [k791] pero también encuentra lo que la lista perezosa no construyó (fuera de la vista).
Finder k791f(String clave) => find.byKey(Key(clave), skipOffstage: false);

/// Monta la app entera con sesión iniciada. Desde Configuración (cuenta activa) o hasta la pantalla de
/// cuenta suspendida.
Future<Mundo791> montar791(
  WidgetTester tester,
  Mundo791 m, {
  Size tamano = chico791,
  double escala = 1,
  List<Override> extra = const [],
  bool entrar = true,
  bool conReintentoDeRevocacion = false,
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
      dbLocalRepositoryProvider.overrideWithValue(m.db),
      authRemoteDataSourceProvider.overrideWithValue(m.remote),
      authLocalDataSourceProvider.overrideWithValue(m.local),
      datosLocalesRepositoryProvider.overrideWithValue(m.datos),
      bajaCuentaRemoteDataSourceProvider.overrideWithValue(m.baja),
      sincronizadorManualProvider.overrideWithValue(m.sync),
      intentosBorradoRepositoryProvider.overrideWithValue(m.intentos),
      revocacionPendienteRepositoryProvider.overrideWithValue(m.pendientes),
      // El reintento programado de la revocación (#856) deja un `Timer` pendiente: solo lo quieren los
      // tests que lo prueban (`conReintentoDeRevocacion`).
      if (!conReintentoDeRevocacion) esperaRevocacionProvider.overrideWithValue((_, _) => () {}),
      monitorConectividadProvider.overrideWithValue(m.monitor),
      relojBorradoProvider.overrideWithValue(() => m.ahora),
      nombreCuentaProvider.overrideWithValue(m.nombre),
      ahoraEsperaProvider.overrideWithValue(() => DateTime(2026, 12, 1, 14, 30)),
      asignacionCampaniaDataSourceProvider.overrideWithValue(AsignacionCampaniaEnMemoria()),
      estadoCuentaRemoteDataSourceProvider.overrideWithValue(m.estadoCuenta),
      estadoCuentaLocalDataSourceProvider.overrideWithValue(EstadoCuentaLocalEnMemoria()),
      ...extra,
    ],
  );
  addTearDown(container.dispose);
  m.container = container;
  await container.read(sesionProvider.future);
  // `entrar: false`: la app se abre de nuevo sin sesión (después de un cierre), sin volver a entrar.
  if (entrar) {
    await container
        .read(sesionProvider.notifier)
        .iniciarSesion(email: correo791, password: password791);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  if (entrar && !m.desdeSuspendida) {
    await tester.tap(k791('inicio_configuracion'));
    await tester.pumpAndSettle();
  }
  return m;
}

Future<void> tocar791(WidgetTester tester, Finder finder, {bool asentar = true}) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 200,
  );
  await tester.pump();
  await tester.tap(finder);
  if (asentar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> escribir791(WidgetTester tester, String clave, String texto) async {
  await tester.scrollUntilVisible(
    k791(clave),
    200,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 200,
  );
  await tester.enterText(k791(clave), texto);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Abre «Eliminar mi cuenta» desde donde esté la persona.
Future<void> abrir791(WidgetTester tester, Mundo791 m, {bool asentar = true}) => tocar791(
  tester,
  k791(m.desdeSuspendida ? 'espera_eliminar_mi_cuenta' : 'configuracion_eliminar_cuenta'),
  asentar: asentar,
);

Future<void> marcarCasillas791(WidgetTester tester) async {
  await tocar791(tester, k791('borrar_datos_checkbox'));
  await tocar791(tester, k791('borrar_datos_checkbox_irreversible'));
}

Future<void> aConfirmacion791(WidgetTester tester, Mundo791 m) async {
  await abrir791(tester, m);
  await marcarCasillas791(tester);
  await tocar791(tester, k791('borrar_datos_continuar'));
}

Future<void> completar791(WidgetTester tester, {String frase = frase791, String? clave}) async {
  await escribir791(tester, 'borrar_datos_frase', frase);
  await escribir791(tester, 'borrar_datos_password', clave ?? password791);
}

Future<void> confirmar791(WidgetTester tester, {bool asentar = true}) =>
    tocar791(tester, k791('borrar_datos_confirmar'), asentar: asentar);

/// Cada estado al que se puede llegar. `a0N` son los artboards de la vista 19 que aplican a la baja; el
/// resto son los que el canvas no dibuja (el diseño E1 todavía no llegó a `main`).
enum Estado791 {
  a01Resumen('19·A01 Resumen y casillas'),
  a02BloqueoOperaciones('19·A02 Bloqueado por operaciones sin subir'),
  a02bBloqueoFotos('19·A02 Bloqueado por fotos sin subir'),
  a02cBloqueoAmbos('19·A02 Bloqueado por operaciones y fotos'),
  a03SinConteo('19·A03 No se pudieron contar'),
  a04FaltaCasilla('19·A04 Falta una casilla'),
  a05Confirmacion('19·A05 Confirmación final'),
  a05bIncorrectas('19·A05b Frase y contraseña incorrectas'),
  a06DandoDeBaja('19·A06 Dando de baja'),
  a06bBorrando('19·A06 Borrando el teléfono'),
  a07FallaDrive('19·A07 Falla al borrar el backup en Drive'),
  a08ErrorNoConfirma('19·A08 El servidor no confirma'),
  a08bCoordina('19·A08 Coordina una campaña (BA002)'),
  a08cAdministrador('19·A08 Administrador (BA003)'),
  a08dSesionVencida('19·A08 Sesión vencida'),
  a08eBorradoFallo('19·A08 La baja salió y el borrado falló'),
  a09SinConexionResumen('19·A09 Sin conexión en el resumen'),
  a09bSinConexionConfirmacion('19·A09 Sin conexión en la confirmación'),
  a09cSeCortaAlPedir('19·A09 Se corta la conexión al pedir la baja'),
  cargando('Contando lo que hay en el teléfono'),
  suspendidaAviso('18·A06 Cuenta suspendida con «Eliminar mi cuenta»'),
  configuracion('33/16 Configuración con «Eliminar mi cuenta»');

  const Estado791(this.rotulo);
  final String rotulo;
}

/// Lo que hay que preparar ANTES de montar.
Mundo791 preparar791(Estado791 e, {String? nombre = 'Lucía Silva'}) {
  final m = Mundo791(
    nombre: nombre,
    cuenta: e == Estado791.suspendidaAviso ? EstadoCuenta.suspendida : EstadoCuenta.activa,
  );
  switch (e) {
    case Estado791.a02BloqueoOperaciones:
      m.datos.respuestas
        ..clear()
        ..add(Right(resumen791(pendientes: 3)));
    case Estado791.a02bBloqueoFotos:
      m.datos.respuestas
        ..clear()
        ..add(Right(resumen791(fotos: 2)));
    case Estado791.a02cBloqueoAmbos:
      m.datos.respuestas
        ..clear()
        ..add(Right(resumen791(pendientes: 3, fotos: 2)));
    case Estado791.a03SinConteo:
      m.datos.respuestas
        ..clear()
        ..add(const Left(FailureDatosLocalesIlegibles()));
    case Estado791.a06DandoDeBaja:
      m.baja.demora = Completer<void>();
    case Estado791.a06bBorrando:
      m.datos.demoraBorrado = Completer<void>();
    case Estado791.a07FallaDrive:
      m.datos.respuestaBorrado = const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado);
    case Estado791.a08ErrorNoConfirma:
      m.baja.fallar = const ServidorException();
    case Estado791.a08bCoordina:
      m.baja.fallar = const BajaRechazadaException('BA002');
    case Estado791.a08cAdministrador:
      m.baja.fallar = const BajaRechazadaException('BA003');
    case Estado791.a08dSesionVencida:
      m.baja.fallar = const SesionRevocadaException();
    case Estado791.a08eBorradoFallo:
      m.datos.respuestaBorrado = const Left(FailureInesperado());
    case Estado791.a09SinConexionResumen:
      m.monitor.inicial = TipoConexion.sinConexion;
    case Estado791.a09cSeCortaAlPedir:
      m.baja.fallar = const SinConexionException();
    case Estado791.cargando:
      m.datos.demoraResumen = Completer<void>();
    case Estado791.a01Resumen ||
        Estado791.a04FaltaCasilla ||
        Estado791.a05Confirmacion ||
        Estado791.a05bIncorrectas ||
        Estado791.a09bSinConexionConfirmacion ||
        Estado791.suspendidaAviso ||
        Estado791.configuracion:
      break;
  }
  return m;
}

/// Lleva la pantalla a [e]. Devuelve el mundo para que el test lo suelte con [liberar791].
Future<Mundo791> llegarA791(
  WidgetTester tester,
  Estado791 e, {
  Size tamano = chico791,
  double escala = 1,
  String? nombre = 'Lucía Silva',
}) async {
  final m = preparar791(e, nombre: nombre);
  await montar791(tester, m, tamano: tamano, escala: escala);
  switch (e) {
    case Estado791.suspendidaAviso:
      break;
    case Estado791.configuracion:
      await tester.scrollUntilVisible(
        k791('configuracion_eliminar_cuenta'),
        200,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 200,
      );
      await tester.pump();
    case Estado791.cargando:
      await abrir791(tester, m, asentar: false);
    case Estado791.a01Resumen ||
        Estado791.a02BloqueoOperaciones ||
        Estado791.a02bBloqueoFotos ||
        Estado791.a02cBloqueoAmbos ||
        Estado791.a03SinConteo ||
        Estado791.a09SinConexionResumen:
      await abrir791(tester, m);
      if (e == Estado791.a01Resumen || e == Estado791.a09SinConexionResumen) {
        await marcarCasillas791(tester);
      }
    case Estado791.a04FaltaCasilla:
      await abrir791(tester, m);
      await tocar791(tester, k791('borrar_datos_checkbox'));
    case Estado791.a05Confirmacion:
      await aConfirmacion791(tester, m);
      await completar791(tester);
    case Estado791.a05bIncorrectas:
      await aConfirmacion791(tester, m);
      await completar791(tester, clave: 'incorrecta');
      await confirmar791(tester);
      await escribir791(tester, 'borrar_datos_frase', 'ELIMINAR-CUENTA-LUCIA-SILB');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 300));
    case Estado791.a09bSinConexionConfirmacion:
      await aConfirmacion791(tester, m);
      await completar791(tester);
      m.monitor.controlador.add(TipoConexion.sinConexion);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    case Estado791.a06DandoDeBaja || Estado791.a06bBorrando:
      await aConfirmacion791(tester, m);
      await completar791(tester);
      await confirmar791(tester, asentar: false);
      await tester.pump(const Duration(milliseconds: 400));
    case Estado791.a07FallaDrive:
      await aConfirmacion791(tester, m);
      await tocar791(tester, find.text('Sí, borrar también mi backup en Drive'));
      await completar791(tester);
      await confirmar791(tester);
    case Estado791.a08ErrorNoConfirma ||
        Estado791.a08bCoordina ||
        Estado791.a08cAdministrador ||
        Estado791.a08dSesionVencida ||
        Estado791.a08eBorradoFallo ||
        Estado791.a09cSeCortaAlPedir:
      await aConfirmacion791(tester, m);
      await completar791(tester);
      await confirmar791(tester);
  }
  return m;
}

/// Suelta lo que dejó trabado el estado y deja correr los cuadros pendientes.
Future<void> liberar791(WidgetTester tester, Mundo791 m) async {
  for (final c in [m.baja.demora, m.datos.demoraBorrado, m.datos.demoraResumen, m.sync.demora]) {
    if (c != null && !c.isCompleted) c.complete();
  }
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

/// Nada se desborda ni se corta con puntos suspensivos en la pantalla.
void sinFallos791(WidgetTester tester) {
  final e = tester.takeException();
  expect(e == null ? null : (e is FlutterError ? e.toStringDeep() : '$e'), isNull);
}

void sinTextoCortado791(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    if (e.findAncestorWidgetOfExactType<InputDecorator>() != null) continue;
    final p = e.renderObject! as RenderParagraph;
    expect(p.didExceedMaxLines, isFalse, reason: 'texto cortado: ${p.text.toPlainText()}');
  }
}

/// Una palabra partida a la mitad por falta de ancho (el motor de texto corta donde puede).
void sinPalabrasPartidas791(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    if (!p.hasSize || p.size.width <= 0) continue;
    final texto = p.text.toPlainText();
    for (final palabra in texto.split(RegExp(r'[\s\-·]+'))) {
      // Un correo no tiene dónde cortarse: se mide aparte (no es una palabra del texto de la pantalla).
      if (palabra.length < 4 || palabra.contains('@')) continue;
      final medida = TextPainter(
        text: TextSpan(text: palabra, style: p.text.style),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
      )..layout();
      expect(
        medida.width <= p.size.width + 0.5,
        isTrue,
        reason: 'la palabra «$palabra» no entra en $texto',
      );
    }
  }
}

Future<void> capturar791(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 1);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/791_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
