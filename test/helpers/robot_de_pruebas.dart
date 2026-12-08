// El robot del recorrido de iOS (#815, `integration_test/recorrido_ios.dart`) sobre un `WidgetTester`: las mismas
// visitas (`integration_test/recorrido/visitas_*.dart`) corren en Linux, con `flutter test`, contra la app real
// (`ColportoresApp`, los providers reales) con una base de Drift en memoria y la semilla del recorrido
// (`integration_test/recorrido/semilla.dart`). Sirve para comprobar, sin simulador, que cada clave existe, que
// cada toque abre lo que dice y que los datos sembrados alcanzan para la pantalla.
//
// Cómo se usa (`test/widget/recorrido_visitas_test.dart`):
//
//   final app = await montarAppDemo(tester);          // la app real, con sesión, base en memoria y semilla
//   final robot = RobotDePruebas(tester);
//   await correrVisita(tester, robot, visita);        // falla el test con un mensaje claro si algo no anda
//   await cerrarAppDemo(tester, app);                 // cierra la raíz: no quedan timers pendientes
//
// La semántica es la del robot de iOS (mismo criterio de «la última coincidencia», de `navega` por el contador
// de `pantallasSobreElMapaProvider`, de esperas con tope y de «volver a Inicio pase lo que pase»), pero el tiempo es
// el del reloj falso de `flutter_test`: `pausa` y `esperar` avanzan el reloj con `tester.pump(Duration)` en pasos
// chicos, así que una pausa de 3 s no tarda 3 s.
//
// Lo que NO se puede hacer en Linux (queda dicho en el informe de #815):
// - El mapa de MapLibre no se dibuja: la pestaña Mapa usa `FabricaMapaFalsa` (un recuadro que avisa toques,
//   gestos y cámara como la vista nativa). No hay tiles, ni puntos dibujados, ni toque sobre un marcador real
//   (`FabricaMapaFalsa.tocarPunto`/`tocar` lo simulan desde un `Fn`: `app.mapa`).
// - Sin GPS: la ubicación del teléfono es la que da el fake de la app (no hay permiso ni posición real).
// - La cámara y la galería son las del recorrido (`CapturadorDelRecorrido`: contestan con el logo de la app, #824) y
//   la compresión devuelve esa misma imagen; la de iOS comprime de verdad (`flutter_image_compress`).
// - Sin notificaciones del sistema (permisos y recordatorios en memoria: `Telefono`),
//   sin Keystore ni cifrado (la preparación de la base es la del fake `dbLocalYaPreparada`) y sin backend (el
//   pull no baja nada, como en la cuenta de demostración).
// - `capturar` no saca imagen: solo anota el nombre (`RobotDePruebas.capturas`).
// - Fuentes: se cargan las reales del proyecto, pero el motor de texto es el de `flutter_test`: un desborde de
//   una o dos letras puede no verse igual que en el iPhone.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/notificaciones/permiso_notificaciones_sistema.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/pantallas_sobre_el_mapa.dart';
import 'package:colportores_mobile/features/tickets/domain/services/puertos_de_fotos.dart'
    show CompresorDeImagen;
import 'package:colportores_mobile/features/tickets/presentation/providers/tickets_providers.dart'
    show almacenDeFotosDeTicketProvider, capturadorDeFotoProvider, compresorDeImagenProvider;
import 'package:colportores_mobile/main.dart' show enganchesDeLaApp;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/recorrido/foto_falsa.dart';
import '../../integration_test/recorrido/pasos.dart';
import '../../integration_test/recorrido/semilla.dart' show sembrarRecorrido;
import 'db_local_repository_en_memoria.dart';
import 'logger_mudo.dart';
import 'mapa_base_falso.dart';
import 'notificaciones_arnes.dart' show Telefono;
import 'qa_ios_789_arnes.dart' show cargarFuentesQa;
import 'tickets_falsos.dart' show AlmacenDeFotosEnMemoria;

/// El tamaño del teléfono del recorrido (un iPhone: 390 × 844 dp).
const tamanoDelRecorrido = Size(390, 844);

/// El paso con que `pausa` y `esperar` avanzan el reloj falso.
const _pasoDeLaPausa = Duration(milliseconds: 100);

/// Una falla de un paso de una visita, con lo que se veía en la pantalla.
final class FallaDeVisita implements Exception {
  FallaDeVisita(this.visita, this.paso, this.descripcionDelPaso, this.error, this.textos);

  final String visita;

  /// El número del paso (desde 1); 0 si falló antes del primero (ir a la pestaña).
  final int paso;
  final String descripcionDelPaso;
  final Object error;
  final List<String> textos;

  @override
  String toString() =>
      'La visita «$visita» falló en el paso $paso ($descripcionDelPaso): $error\n'
      'En pantalla (lo de la pantalla de más arriba va al final): '
      '${textos.skip(textos.length > 60 ? textos.length - 60 : 0).join(' | ')}';
}

// ---- La app ----------------------------------------------------------------------------------------------

/// El compresor de Linux: devuelve la imagen tal cual (ya es chica), como si cada paso de la escalera la hubiera
/// achicado. Con una imagen que no se puede leer en iOS la app dice «foto ilegible»; acá no se prueba.
final class CompresorQueDevuelveLaMisma implements CompresorDeImagen {
  const CompresorQueDevuelveLaMisma();

  @override
  Future<Uint8List?> comprimirComoJpeg(
    Uint8List original, {
    required int ladoMaximo,
    required int calidad,
  }) async => original;
}

/// Lo que arma [montarAppDemo].
final class AppDemo {
  AppDemo({required this.contenedor, required this.db, required this.mapa, required this.telefono});

  /// El contenedor de Riverpod de la app real.
  final ProviderContainer contenedor;

  /// La base de Drift en memoria que usa la app.
  final AppDatabase db;

  /// La vista falsa del mapa (toques, cámara).
  final FabricaMapaFalsa mapa;

  /// El teléfono falso (permisos, recordatorios, conexión).
  final Telefono telefono;
}

/// Monta la app real (`ColportoresApp`) con la cuenta de demostración (demo@colportores.app / demo1234, el fake de
/// auth), una base de Drift en memoria (`dbLocalProvider`) y los fakes de lo que no existe en Linux (mapa,
/// permisos, recordatorios, preparación de la base). Inicia sesión y espera a ver Inicio. NO siembra: eso lo hace
/// `sembrarEnContenedor(app.contenedor)` (la semilla de `integration_test/recorrido/semilla.dart`).
///
/// [extra]: overrides propios de un test, después de los de la app.
Future<AppDemo> montarAppDemo(WidgetTester tester, {List<Override> extra = const []}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  await cargarFuentesQa(tester);
  tester.view
    ..physicalSize = tamanoDelRecorrido
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
  final mapa = FabricaMapaFalsa();
  final telefono = Telefono(estado: EstadoSistemaNotificaciones.activadas)
    ..recordatorios.permisoConcedido = true;
  final contenedor = ProviderContainer(
    overrides: [
      // La preparación de la base (HU-AUTH-009) ya hecha; la base de verdad es la de abajo.
      dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
      dbLocalProvider.overrideWith(() => _DbFija(db)),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      authRemoteDataSourceProvider.overrideWithValue(AuthRemoteDataSourceEnMemoria.demo()),
      ...telefono.overrides,
      ...overridesPestanaMapa(mapa),
      // Los enganches de `main.dart`: la hoja de la casa → cobrar, vender, la ficha, la agenda…
      ...enganchesDeLaApp(),
      // La foto del ticket (#824): cámara y galería del recorrido, copia local en memoria y una compresión que
      // devuelve la misma imagen (en Linux no hay `flutter_image_compress`).
      capturadorDeFotoProvider.overrideWithValue(
        CapturadorDelRecorrido(leer: () async => File(imagenDelRecorrido).readAsBytesSync()),
      ),
      compresorDeImagenProvider.overrideWithValue(const CompresorQueDevuelveLaMisma()),
      almacenDeFotosDeTicketProvider.overrideWithValue(AlmacenDeFotosEnMemoria()),
      ...extra,
    ],
  );
  addTearDown(() {
    // Si el test cerró la raíz con [cerrarAppDemo], ya está soltado.
    try {
      contenedor.dispose();
    } on Object {
      // ya estaba
    }
  });
  await contenedor.read(sesionProvider.future);
  await contenedor
      .read(sesionProvider.notifier)
      .iniciarSesion(email: 'demo@colportores.app', password: 'demo1234');
  await tester.pumpWidget(
    UncontrolledProviderScope(container: contenedor, child: const ColportoresApp()),
  );
  final app = AppDemo(contenedor: contenedor, db: db, mapa: mapa, telefono: telefono);
  final robot = RobotDePruebas(tester);
  await robot.esperar(
    () => robot.hayClave('inicio_principal'),
    'Inicio (la app con sesión iniciada)',
    tope: const Duration(seconds: 30),
  );
  await robot.pausa(const Duration(seconds: 1));
  return app;
}

/// Cierra la raíz como los QA existentes: saca el árbol, suelta el contenedor, cierra la base y deja correr los
/// timers que quedaban (el reloj falso), para que el test no termine con timers pendientes.
Future<void> cerrarAppDemo(WidgetTester tester, AppDemo app) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  app.contenedor.dispose();
  // La base espera cosas del reloj falso (sus streams) y del real: se conduce como la semilla.
  await RobotDePruebas(tester).conducir(app.db.close);
  await tester.pump(const Duration(seconds: 5));
}

class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

// ---- El robot --------------------------------------------------------------------------------------------

/// El robot de `recorrido_ios.dart` sobre un [WidgetTester] (ver la cabecera del archivo).
final class RobotDePruebas implements ManosDelRobot {
  RobotDePruebas(this.tester);

  final WidgetTester tester;

  /// Los nombres de las capturas que pidieron los pasos, en orden (`capturar` no saca imagen).
  final capturas = <String>[];

  /// Las pantallas (`…Page`) que se veían en cada captura, de abajo hacia arriba, por nombre de captura (#815: con
  /// esto el test de cobertura comprueba que el recorrido pasa por cada pantalla del inventario del PR).
  final paginasPorCaptura = <String, List<String>>{};

  Future<void> _cola = Future<void>.value();

  /// Una sola llamada al `WidgetTester` a la vez (`pump`, `tapAt`, `runAsync` no se pueden solapar): lo que corre
  /// [conducir] y lo que hace un paso con código propio ([Fn]) comparten el tester. Por turnos, en orden de llegada
  /// (si no, el que vuelve a pedir enseguida dejaría sin turno al otro).
  Future<R> _exclusivo<R>(Future<R> Function() accion) {
    final previa = _cola;
    final turno = Completer<void>();
    _cola = turno.future;
    return previa.then((_) => accion()).whenComplete(turno.complete);
  }

  /// Corre [accion] (la semilla, un [Fn]) hasta que termine, dejando correr las dos clases de tiempo que un test de
  /// widgets separa: el reloj falso (con `pump`) y el real (con `runAsync`: la base de Drift y lo que espera una
  /// lectura real). Sin esto, algo que espere a un stream de Drift se queda esperando para siempre.
  Future<R> conducir<R>(Future<R> Function() accion) async {
    var terminado = false;
    Object? error;
    StackTrace? pila;
    R? valor;
    unawaited(
      accion().then<void>(
        (v) {
          valor = v;
          terminado = true;
        },
        onError: (Object e, StackTrace s) {
          error = e;
          pila = s;
          terminado = true;
        },
      ),
    );
    while (!terminado) {
      await _exclusivo(
        () => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1))),
      );
      if (terminado) break;
      await _exclusivo(() => tester.pump(const Duration(milliseconds: 10)));
    }
    if (error != null) Error.throwWithStackTrace(error!, pila!);
    return valor as R;
  }

  /// Siembra la cuenta de demostración (`sembrarRecorrido`) con [conducir].
  Future<void> sembrar() async {
    await conducir(() => sembrarRecorrido(this));
  }

  // ---- Esperas y búsqueda ---------------------------------------------------------------------------

  /// Avanza el reloj falso [duracion], en pasos chicos (se dibuja un cuadro por paso).
  @override
  Future<void> pausa(Duration duracion) async {
    var falta = duracion;
    while (falta > Duration.zero) {
      final paso = falta < _pasoDeLaPausa ? falta : _pasoDeLaPausa;
      await _exclusivo(() => tester.pump(paso));
      falta -= paso;
    }
  }

  @override
  Future<void> esperar(
    bool Function() condicion,
    String que, {
    Duration tope = const Duration(seconds: 90),
  }) async {
    var corrido = Duration.zero;
    while (!condicion()) {
      if (corrido >= tope) throw TimeoutException('no apareció $que en ${tope.inSeconds} s');
      await _exclusivo(() => tester.pump(_pasoDeLaPausa));
      corrido += _pasoDeLaPausa;
    }
  }

  /// El primer elemento del árbol que cumple [condicion] (recorrido en profundidad); con [ultimo], el último:
  /// las pantallas de abajo siguen en el árbol y el último es el de la pantalla de más arriba.
  Element? _buscar(bool Function(Element) condicion, {bool ultimo = false}) {
    Element? encontrado;
    void visitar(Element e) {
      if (encontrado != null && !ultimo) return;
      if (condicion(e)) {
        encontrado = e;
        if (!ultimo) return;
      }
      e.visitChildren(visitar);
    }

    final raiz = WidgetsBinding.instance.rootElement;
    if (raiz != null) visitar(raiz);
    return encontrado;
  }

  /// Los textos que se ven (los `Text` con datos), en el orden del árbol.
  List<String> textosVisibles() {
    final textos = <String>[];
    void visitar(Element e) {
      final w = e.widget;
      if (w is Text && (w.data ?? '').isNotEmpty) textos.add(w.data!);
      e.visitChildren(visitar);
    }

    final raiz = WidgetsBinding.instance.rootElement;
    if (raiz != null) visitar(raiz);
    return textos;
  }

  bool Function(Element) _conClave(String clave) =>
      (e) => e.widget.key == Key(clave);

  bool Function(Element) _esTexto(String texto) =>
      (e) => e.widget is Text && _textoDe(e.widget as Text) == texto;

  String? _textoDe(Text t) => t.data ?? t.textSpan?.toPlainText();

  @override
  bool hayClave(String clave) => _buscar(_conClave(clave)) != null;

  @override
  bool hayTexto(String texto) => _buscar(_esTexto(texto)) != null;

  // ---- Lo que el robot le ofrece a los pasos con código propio ([Fn]) ------------------------------------

  @override
  ProviderContainer get contenedor =>
      ProviderScope.containerOf(navigatorKeyColportores.currentContext!);

  @override
  NavigatorState get navegador => navigatorKeyColportores.currentState!;

  /// El observador de navegación de la app: su contador sube cada vez que se apila o desapila una pantalla.
  PantallasSobreElMapa get pantallas => contenedor.read(pantallasSobreElMapaProvider);

  @override
  Future<void> tocarClave(String clave, {bool ultimo = false}) =>
      _tocarSi(_conClave(clave), 'la clave $clave', ultimo: ultimo);

  @override
  Future<void> tocarTexto(String texto) =>
      _tocarSi(_esTexto(texto), 'el texto «$texto»', ultimo: true);

  @override
  Future<void> tocarTooltip(String mensaje) => _tocarSi(
    (e) => e.widget is Tooltip && (e.widget as Tooltip).message == mensaje,
    'el botón «$mensaje»',
    ultimo: true,
  );

  @override
  Future<void> escribir(String clave, String texto) async {
    await esperar(() => hayClave(clave), 'el campo $clave para escribir');
    final elemento = _buscar(_conClave(clave), ultimo: true)!;
    EditableTextState? estado;
    void bajar(Element e) {
      if (estado != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        estado = e.state as EditableTextState;
        return;
      }
      e.visitChildren(bajar);
    }

    // El campo contiene un `EditableText` (o es él).
    bajar(elemento);
    if (estado == null) throw StateError('el campo $clave no tiene un EditableText');
    estado!.userUpdateTextEditingValue(
      TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: texto.length),
      ),
      SelectionChangedCause.keyboard,
    );
    await pausa(const Duration(milliseconds: 300));
  }

  /// No saca imagen: anota el nombre y deja correr el reloj lo que el robot de iOS espera antes de la captura.
  @override
  Future<void> capturar(String nombre) async {
    await pausa(const Duration(milliseconds: 600));
    capturas.add(nombre);
    // El árbol va de la pantalla de abajo a la de arriba; las de abajo de una pantalla opaca están fuera de escena
    // (no cuentan), las de abajo de una hoja o un diálogo se siguen viendo. Los genéricos (`FormularioDeNotaPage<T>`)
    // se anotan sin el tipo.
    paginasPorCaptura[nombre] = find
        .byWidgetPredicate((w) => RegExp(r'Page(<.*>)?$').hasMatch(w.runtimeType.toString()))
        .evaluate()
        .map((e) => e.widget.runtimeType.toString().split('<').first)
        .toList();
  }

  @override
  Future<void> empujar(Route<void> ruta) async {
    final antes = pantallas.cambios.value;
    unawaited(navegador.push(ruta));
    await esperar(
      () => pantallas.cambios.value != antes,
      'que se apile la pantalla empujada',
      tope: const Duration(seconds: 10),
    );
    await pausa(const Duration(milliseconds: 2500));
  }

  /// Cierra todo lo que esté encima de Inicio (pantallas, hojas, diálogos) y espera a verlo.
  @override
  Future<void> volverAInicio() async {
    final nav = navigatorKeyColportores.currentState;
    if (nav != null && nav.canPop()) nav.popUntil((ruta) => ruta.isFirst);
    await pausa(const Duration(milliseconds: 800));
    await esperar(
      () => hayClave('inicio_principal'),
      'volver a Inicio',
      tope: const Duration(seconds: 20),
    );
  }

  /// Espera a que ninguna pantalla se apile ni se desapile durante 3 s y deja Inicio a la vista.
  Future<void> asentarNavegacion() async {
    for (var vuelta = 0; vuelta < 3; vuelta++) {
      final antes = pantallas.cambios.value;
      await pausa(const Duration(seconds: 3));
      if (pantallas.cambios.value == antes) return;
      await volverAInicio();
    }
  }

  /// Toca con [tocar] y, si [navega], espera a que se apile una pantalla.
  Future<void> tocarYEsperar(
    Future<void> Function() tocar, {
    required bool navega,
    required String que,
  }) async {
    final antes = pantallas.cambios.value;
    await tocar();
    if (navega) {
      await esperar(
        () => pantallas.cambios.value != antes,
        'que $que abra una pantalla (¿el botón está apagado?)',
        tope: const Duration(seconds: 10),
      );
    }
    await pausa(const Duration(milliseconds: 2500));
  }

  /// El atrás del sistema, una pantalla.
  Future<void> atras() async {
    await navegador.maybePop();
    await pausa(const Duration(seconds: 1));
  }

  // ---- Manos ------------------------------------------------------------------------------------------

  /// Toca el centro del primer widget que cumple [condicion] (lo desliza a la vista si hace falta).
  Future<void> _tocarSi(bool Function(Element) condicion, String que, {bool ultimo = false}) async {
    await esperar(
      () => _buscar(condicion, ultimo: ultimo) != null,
      que,
      tope: const Duration(seconds: 25),
    );
    final elemento = _buscar(condicion, ultimo: ultimo)!;
    try {
      unawaited(
        Scrollable.ensureVisible(
          elemento,
          alignment: 0.5,
          duration: const Duration(milliseconds: 150),
        ).catchError((Object _) {}),
      );
    } on Object {
      // Sin área que se deslice: ya está a la vista.
    }
    await pausa(const Duration(milliseconds: 300));
    final caja = elemento.renderObject! as RenderBox;
    final centro = caja.localToGlobal(caja.size.center(Offset.zero));
    await _exclusivo(() => tester.tapAt(centro));
    await pausa(const Duration(milliseconds: 400));
  }
}

// ---- Una visita ------------------------------------------------------------------------------------------

/// Describe un paso para los mensajes de falla.
String _describir(Paso paso) => switch (paso) {
  K(:final clave, :final navega, :final ultimo) =>
    'K($clave${navega ? '' : ', navega: false'}${ultimo ? ', ultimo: true' : ''})',
  T(:final texto) => 'T(«$texto»)',
  Tip(:final mensaje) => 'Tip(«$mensaje»)',
  W(:final clave, :final texto) => 'W($clave, «$texto»)',
  C(:final nombre) => 'C($nombre)',
  Atras() => 'Atras()',
  Espera(:final clave) => 'Espera($clave)',
  Pausa(:final duracion) => 'Pausa(${duracion.inMilliseconds} ms)',
  Fn(:final nombre) => 'Fn($nombre)',
};

/// Hace lo mismo que `_visitar` de `recorrido_ios.dart`: va a la pestaña de la visita, hace sus pasos con las mismas
/// reglas, y al final vuelve a Inicio (pase lo que pase) y comprueba que se llega. Si algo falla, FALLA el test con
/// la visita, el paso, el error y los textos que se veían (en vez de anotar «omitidas»).
Future<void> correrVisita(WidgetTester tester, RobotDePruebas robot, Visita visita) async {
  var indice = 0;
  String? descripcion = 'ir a la pestaña ${visita.pestana}';
  FallaDeVisita? falla;
  try {
    if (visita.pestana != null) {
      await robot.volverAInicio();
      await robot.tocarClave('inicio_pestana_${visita.pestana}');
      await robot.pausa(const Duration(seconds: 2));
      _revisarExcepcion(tester);
    }
    for (final paso in visita.pasos) {
      descripcion = _describir(paso);
      switch (paso) {
        case K(:final clave, :final navega, :final ultimo):
          await robot.tocarYEsperar(
            () => robot.tocarClave(clave, ultimo: ultimo),
            navega: navega,
            que: 'la clave $clave',
          );
        case T(:final texto, :final navega):
          await robot.tocarYEsperar(
            () => robot.tocarTexto(texto),
            navega: navega,
            que: 'el texto «$texto»',
          );
        case Tip(:final mensaje, :final navega):
          await robot.tocarYEsperar(
            () => robot.tocarTooltip(mensaje),
            navega: navega,
            que: 'el botón «$mensaje»',
          );
        case W(:final clave, :final texto):
          await robot.escribir(clave, texto);
        case C(:final nombre):
          await robot.capturar(nombre);
        case Atras():
          await robot.atras();
        case Espera(:final clave, :final tope):
          await robot.esperar(() => robot.hayClave(clave), 'la clave $clave', tope: tope);
        case Pausa(:final duracion):
          await robot.pausa(duracion);
        case Fn(:final accion):
          await robot.conducir(() => accion(robot));
      }
      _revisarExcepcion(tester);
      indice++;
    }
  } on Object catch (error) {
    falla = FallaDeVisita(
      visita.nombre,
      indice + 1,
      descripcion ?? '?',
      error,
      robot.textosVisibles(),
    );
  } finally {
    try {
      await robot.volverAInicio();
      // Un hilo que se cortó a mitad (una venta, un cobro) puede seguir vivo y empujar su próxima pantalla
      // después del `popUntil`: se espera a que deje de moverse y se vuelve a cerrar.
      await robot.asentarNavegacion();
    } on Object catch (error) {
      falla ??= FallaDeVisita(
        visita.nombre,
        indice + 1,
        'volver a Inicio',
        'no volvió a Inicio: $error',
        robot.textosVisibles(),
      );
    }
  }
  if (falla != null) fail(falla.toString());
}

/// Una excepción de Flutter durante el paso (un desborde, un error de un builder) es una falla del paso.
void _revisarExcepcion(WidgetTester tester) {
  final excepcion = tester.takeException();
  if (excepcion != null) throw StateError('Flutter lanzó una excepción en el paso: $excepcion');
}
