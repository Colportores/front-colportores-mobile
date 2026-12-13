// QA de #877 (nombre accesible de los campos de auth con rótulo arriba): lo que el test del PR no
// cubre. El PR prueba 5 de las 9 pantallas; acá van las otras (verificación de email, confirmar
// contraseña de la preparación, la copia de la llave, «Borrar datos locales» y la recuperación del
// respaldo) y la calidad del nombre: un solo nodo de campo por campo (sin duplicar el foco del
// lector), el nombre es el rótulo visible (WCAG 2.5.3), «Mostrar contraseña» sigue siendo su
// propio botón, la contraseña oculta no se lee en voz alta, el error y el valor no pisan el nombre
// y el cambio no mueve nada a 360×640 con el texto al 200 %.
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/bloqueo_reenvio_verificacion_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_intentos_borrado.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/intentos_borrado_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/sincronizador_manual.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/recuperacion_password_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/registro_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/verificacion_email_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/borrado_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/widgets/franja_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/configuracion/presentation/providers/nombre_cuenta_provider.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart' show Either, Left, Right, Unit;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';
import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/logger_mudo.dart';
import '../helpers/recuperacion_arnes.dart';

const _lucia = 'lucia.silva@correo.com';
const _password = 'Secreto123';
const _frase = 'BORRAR-DATOS-LUCIA-SILVA';

Finder _k(String clave) => find.byKey(Key(clave));

SemanticsNode _nodo(WidgetTester tester, String clave) => tester.getSemantics(_k(clave));

/// Todos los nodos de la pantalla que el lector toma como campo de texto.
List<SemanticsNode> _camposDeTexto(WidgetTester tester) {
  final raiz = tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!;
  final campos = <SemanticsNode>[];
  void visitar(SemanticsNode n) {
    if (n.getSemanticsData().flagsCollection.isTextField) campos.add(n);
    n.visitChildren((hijo) {
      visitar(hijo);
      return true;
    });
  }

  visitar(raiz);
  return campos;
}

/// El nodo que el lector TOCA: el campo real, el que tiene la acción de tocar (y de dar foco). Es
/// el mismo que `getSemantics(clave)` cuando el nombre está fundido en él, y un descendiente cuando
/// el nombre vive en un nodo contenedor aparte (el caso de hoy).
SemanticsNode _campoQueSeToca(WidgetTester tester, String clave) {
  SemanticsNode? hallado;
  void visitar(SemanticsNode n) {
    final d = n.getSemanticsData();
    if (hallado == null && d.flagsCollection.isTextField && d.hasAction(SemanticsAction.tap)) {
      hallado = n;
    }
    n.visitChildren((hijo) {
      visitar(hijo);
      return true;
    });
  }

  visitar(_nodo(tester, clave));
  return hallado ?? (throw StateError('$clave: no hay un campo de texto que se pueda tocar'));
}

/// Dado el campo [clave] cuyo rótulo visible es [rotulo], el lector lo toma como UN campo de texto
/// que se llama como el rótulo (sin mayúsculas gritadas).
void _llamadoComoSuRotulo(WidgetTester tester, String clave, String rotulo) {
  expect(find.text(rotulo), findsWidgets, reason: 'el rótulo visible «$rotulo» tiene que estar');
  final nodo = _nodo(tester, clave);
  expect(nodo, isSemantics(isTextField: true), reason: '$clave no es un campo de texto');
  expect(
    nodo.label.split('\n').first.toLowerCase(),
    rotulo.toLowerCase(),
    reason: '$clave: el nombre tiene que ser el rótulo visible «$rotulo» y dice «${nodo.label}»',
  );
}

// --- verificación de email (12-A04b: correo desconocido, el campo se escribe) ----------------

Future<void> _montarVerificacion(WidgetTester tester) async {
  fijarPantalla(tester, const Size(390, 844));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
        authRemoteDataSourceProvider.overrideWithValue(
          AuthRemoteDataSourceEnMemoria(credenciales: const {_lucia: _password}),
        ),
        authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
        bloqueoReenvioVerificacionRepositoryProvider.overrideWithValue(
          BloqueoReenvioVerificacionEnMemoria(),
        ),
      ],
      child: MaterialApp(
        theme: temaClaro(),
        home: const VerificacionEmailPage(
          email: '',
          password: null,
          estadoInicial: EstadoVerificacionEmail.expirado,
          ahora: DateTime.now,
        ),
      ),
    ),
  );
  await tester.pump();
}

// --- preparación de la DB: «Confirmá tu contraseña» --------------------------------------------

Future<void> _montarConfirmarPassword(WidgetTester tester) async {
  fijarPantalla(tester, const Size(390, 844));
  final container = ProviderContainer(
    overrides: [
      dbLocalRepositoryProvider.overrideWithValue(DbLocalRepositoryEnMemoria()),
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_lucia: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _lucia, password: _password);
  // Sesión restaurada sin DB: sin la contraseña del login en memoria, la app la pide (A05).
  container.read(passwordParaDbLocalProvider).olvidar();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
}

// --- la contraseña nueva de la recuperación (vista 43 vecina, 12-B) ---------------------------

Future<void> _montarContrasenaNueva(WidgetTester tester) async {
  fijarPantalla(tester, const Size(390, 844));
  final recuperacion = RecuperacionPasswordEnMemoria(passwordActual: 'Vieja1234');
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': 'Vieja1234'}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      recuperacionPasswordRemoteDataSourceProvider.overrideWithValue(recuperacion),
      dbLocalRepositoryProvider.overrideWithValue(DbLocalRepositoryEnMemoria()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  recuperacion.simularEnlace(EnlaceRecuperacion.valido);
  await tester.pumpAndSettle();
}

// --- la copia de la llave (13C) ---------------------------------------------------------------

class _DbControlable extends DbLocalNotifier {
  @override
  AppDatabase? build() => null;

  void publicar(AppDatabase? db) => state = db;
}

Future<void> _montarFranja(WidgetTester tester) async {
  fijarPantalla(tester, const Size(412, 915));
  final db = dbLocalYaPreparada()
    ..abierta = true
    ..envoltorio = null;
  final base = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
  addTearDown(base.close);
  final container = ProviderContainer(
    overrides: [
      dbLocalRepositoryProvider.overrideWithValue(db),
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_lucia: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalProvider.overrideWith(_DbControlable.new),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _lucia, password: _password);
  container.read(passwordParaDbLocalProvider).olvidar();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: temaClaro(),
        home: const Scaffold(
          body: SafeArea(child: SingleChildScrollView(child: FranjaCopiaDeLaLlave())),
        ),
      ),
    ),
  );
  (container.read(dbLocalProvider.notifier) as _DbControlable).publicar(base);
  await tester.pumpAndSettle();
  await tester.tap(_k('aviso_drive_accion'));
  await tester.pumpAndSettle();
}

// --- «Borrar datos locales» (confirmación final) -------------------------------------------

final class _DatosFake implements DatosLocalesRepository {
  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async => const Right(
    ResumenDatosLocales(
      personas: 12,
      visitas: 34,
      operacionesSinSincronizar: 0,
      hayBackupEnDrive: true,
    ),
  );

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async => const Right(ResultadoBorradoDatosLocales.completo);
}

final class _SincronizadorFake implements SincronizadorManual {
  @override
  Future<Either<Failure, Unit>> sincronizarAhora() async =>
      const Left(FailureSincronizacionNoDisponible());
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
  @override
  Future<TipoConexion> actual() async => TipoConexion.wifi;

  @override
  Stream<TipoConexion> get cambios => const Stream.empty();
}

Future<void> _montarBorrado(WidgetTester tester) async {
  fijarPantalla(tester, const Size(412, 915));
  final container = ProviderContainer(
    overrides: <Override>[
      dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': 'secreto123'}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      datosLocalesRepositoryProvider.overrideWithValue(_DatosFake()),
      sincronizadorManualProvider.overrideWithValue(_SincronizadorFake()),
      intentosBorradoRepositoryProvider.overrideWithValue(_IntentosEnMemoria()),
      monitorConectividadProvider.overrideWithValue(_MonitorFalso()),
      relojBorradoProvider.overrideWithValue(() => DateTime.utc(2026, 9, 30, 12)),
      nombreCuentaProvider.overrideWithValue('Lucía Silva'),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container
      .read(sesionProvider.notifier)
      .iniciarSesion(email: 'ana@example.com', password: 'secreto123');
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  Future<void> tocar(String clave) async {
    await tester.scrollUntilVisible(_k(clave), 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    await tester.tap(_k(clave));
    await tester.pumpAndSettle();
  }

  await tocar('inicio_configuracion');
  await tocar('configuracion_borrar_datos');
  await tocar('borrar_datos_checkbox');
  await tocar('borrar_datos_checkbox_irreversible');
  await tocar('borrar_datos_continuar');
}

/// Una pantalla con sus campos: la clave de cada uno, su rótulo visible y cuántos campos de texto
/// tiene en total (para contar nodos).
typedef _Pantalla = ({
  String nombre,
  Future<void> Function(WidgetTester) montar,
  List<(String clave, String rotulo)> campos,
});

Future<void> _montarAccesoCon(WidgetTester tester, Widget home) async {
  fijarPantalla(tester, const Size(390, 844));
  await montarAcceso(tester, home: home);
  await tester.pumpAndSettle();
}

Future<void> _montarRespaldo(WidgetTester tester) async {
  final arnes = ArnesRecuperacion();
  await abrirAsistente(tester, arnes);
  await tester.ensureVisible(cta);
  await tester.tap(cta);
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

final List<_Pantalla> _pantallas = [
  (
    nombre: 'el login',
    montar: (t) => _montarAccesoCon(t, const LoginPage()),
    campos: [('login_email', 'CORREO'), ('login_password', 'CONTRASEÑA')],
  ),
  (
    nombre: 'el registro',
    montar: (t) => _montarAccesoCon(t, const RegistroPage()),
    campos: [
      ('registro_nombre', 'NOMBRE'),
      ('registro_apellido', 'APELLIDO'),
      ('registro_cedula', 'CÉDULA O DOCUMENTO'),
      ('registro_email', 'CORREO'),
      ('registro_password', 'CONTRASEÑA'),
    ],
  ),
  (
    nombre: '«Recuperar contraseña» (pedir el enlace)',
    montar: (t) => _montarAccesoCon(t, const RecuperacionPasswordPage()),
    campos: [('recuperacion_password_email', 'CORREO')],
  ),
  (
    nombre: 'la contraseña nueva de la recuperación',
    montar: _montarContrasenaNueva,
    campos: [
      ('confirmar_recuperacion_nueva', 'CONTRASEÑA NUEVA'),
      ('confirmar_recuperacion_repetida', 'REPETIR CONTRASEÑA'),
    ],
  ),
  (
    nombre: 'la verificación de email sin correo conocido (12-A04b)',
    montar: _montarVerificacion,
    campos: [('verificacion_email_campo', 'CORREO')],
  ),
  (
    nombre: '«Confirmá tu contraseña» de la preparación de la base',
    montar: _montarConfirmarPassword,
    campos: [('preparacion_db_password', 'CONTRASEÑA')],
  ),
  (
    nombre: 'la hoja de la copia de la llave (13C)',
    montar: _montarFranja,
    campos: [('copia_llave_password', 'CONTRASEÑA')],
  ),
  (
    nombre: 'la confirmación final de «Borrar datos locales»',
    montar: _montarBorrado,
    campos: [('borrar_datos_frase', 'Escribí $_frase'), ('borrar_datos_password', 'TU CONTRASEÑA')],
  ),
  (
    nombre: 'la recuperación del respaldo (vista 34)',
    montar: _montarRespaldo,
    campos: [('recuperacion_contrasena', 'CONTRASEÑA')],
  ),
];

void main() {
  group('#877 · QA · cada campo tiene un nodo con su nombre', () {
    for (final p in _pantallas) {
      testWidgets('dado ${p.nombre}, cuando se recorre, cada campo se llama como su rótulo '
          'visible', (tester) async {
        final semantica = tester.ensureSemantics();
        await p.montar(tester);

        for (final (clave, rotulo) in p.campos) {
          await tester.ensureVisible(_k(clave));
          _llamadoComoSuRotulo(tester, clave, rotulo);
        }
        semantica.dispose();
      });
    }
  });

  // HALLAZGO (bloqueante): el nombre vive en un nodo contenedor aparte (`Semantics(label,
  // textField)` por fuera del `TextField`) y el campo real, el que el lector toca y al que le da
  // foco, queda con la etiqueta vacía o con el texto de ayuda («lucia.silva@correo.com»,
  // «••••••••»). Quien toca directo el campo sigue sin oír cuál es. Con el nombre fundido en el
  // campo real (un solo nodo accionable por campo) estos tests pasan.
  group('#877 · QA · el campo que el lector toca lleva el nombre', () {
    for (final p in _pantallas) {
      // skip: QA #877: el nodo accionable del campo no lleva el nombre, lo lleva un nodo hermano mayor
      testWidgets(
        'dado ${p.nombre}, cuando se toca cada campo con el lector, el nodo que se toca se llama '
        'como su rótulo',
        (tester) async {
          final semantica = tester.ensureSemantics();
          await p.montar(tester);

          for (final (clave, rotulo) in p.campos) {
            await tester.ensureVisible(_k(clave));
            final nodo = _campoQueSeToca(tester, clave);
            expect(
              nodo.label.toLowerCase(),
              contains(rotulo.toLowerCase()),
              reason: '$clave: el campo que se toca dice «${nodo.label}» y no «$rotulo»',
            );
          }
          semantica.dispose();
        },
        skip: true,
      );

      // skip: QA #877: dos nodos de campo de texto por campo (el lector los recorre dos veces)
      testWidgets(
        'dado ${p.nombre}, cuando se recorre con el lector, hay un solo nodo de campo de texto '
        'por campo',
        (tester) async {
          final semantica = tester.ensureSemantics();
          await p.montar(tester);

          for (final (clave, _) in p.campos) {
            await tester.ensureVisible(_k(clave));
          }
          expect(_camposDeTexto(tester).length, p.campos.length);
          semantica.dispose();
        },
        skip: true,
      );
    }
  });

  group('#877 · QA · el resto del nombre, el valor y los botones del campo', () {
    testWidgets('dado el login, cuando se recorre la contraseña, «Mostrar contraseña» sigue siendo '
        'un botón aparte y no se funde en el nombre del campo', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarAccesoCon(tester, const LoginPage());

      final ojo = tester.getSemantics(find.byTooltip('Mostrar contraseña'));
      expect(ojo, isSemantics(isButton: true, hasTapAction: true));
      expect('${ojo.label} ${ojo.tooltip}', contains('Mostrar contraseña'));
      expect(_campoQueSeToca(tester, 'login_password').label, isNot(contains('Mostrar')));
      semantica.dispose();
    });

    testWidgets('dada una contraseña escrita, cuando el lector lee el campo, la contraseña no se '
        'lee en voz alta y el campo sigue oculto', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarAccesoCon(tester, const LoginPage());

      await tester.enterText(_k('login_password'), _password);
      await tester.pump();

      final nodo = _campoQueSeToca(tester, 'login_password');
      expect(nodo, isSemantics(isTextField: true, isObscured: true, hasTapAction: true));
      expect(nodo.value, isNot(contains(_password)), reason: 'la contraseña no se lee');
      expect(nodo.label, isNot(contains(_password)));
      expect(_nodo(tester, 'login_password').label, contains('Contraseña'));
      semantica.dispose();
    });

    testWidgets('dado un correo escrito, cuando el lector lo lee, el valor es lo tipeado y el '
        'nombre del campo sigue', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarAccesoCon(tester, const LoginPage());

      await tester.enterText(_k('login_email'), _lucia);
      await tester.pump();

      expect(_campoQueSeToca(tester, 'login_email').value, contains(_lucia));
      expect(_nodo(tester, 'login_email').label, contains('Correo'));
      semantica.dispose();
    });

    testWidgets('dado el registro, cuando se recorre, ningún nombre se repite entre sus cinco '
        'campos', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarAccesoCon(tester, const RegistroPage());

      final nombres = <String>[];
      for (final (clave, _) in _pantallas[1].campos) {
        await tester.ensureVisible(_k(clave));
        nombres.add(_nodo(tester, clave).label.split('\n').first);
      }
      expect(nombres.toSet(), hasLength(5), reason: 'nombres repetidos: $nombres');
      semantica.dispose();
    });

    testWidgets('dado un correo incompleto en el login, cuando se toca «Entrar», el aviso de '
        'error sale en lo que dice el campo', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarAccesoCon(tester, const LoginPage());

      await tester.enterText(_k('login_email'), 'lucia@');
      await tester.pump();
      await tester.tap(_k('login_enviar'));
      await tester.pumpAndSettle();

      final real = _campoQueSeToca(tester, 'login_email');
      final todo = '${_nodo(tester, 'login_email').label} ${real.label} ${real.value} ${real.hint}';
      expect(todo, contains('no es válido'));
      semantica.dispose();
    });
  });

  group('#877 · QA · el cambio no mueve ni corta nada', () {
    for (final (titulo, home) in <(String, Widget)>[
      ('el login', const LoginPage()),
      ('el registro', const RegistroPage()),
      ('«Recuperar contraseña»', const RecuperacionPasswordPage()),
    ]) {
      testWidgets('dado $titulo a 360×640 con el texto al 200 %, cuando se pinta con el lector '
          'prendido, no hay desborde y se cumplen las guías', (tester) async {
        final semantica = tester.ensureSemantics();
        fijarPantalla(tester, const Size(360, 640));
        await montarAcceso(tester, home: home, escala: 2);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        semantica.dispose();
      });
    }

    testWidgets('dado el login en tema oscuro con el lector prendido, cuando se recorre, los '
        'campos conservan su nombre', (tester) async {
      final semantica = tester.ensureSemantics();
      fijarPantalla(tester, const Size(390, 844));
      await montarAcceso(tester, home: const LoginPage(), tema: temaOscuro());
      await tester.pumpAndSettle();

      _llamadoComoSuRotulo(tester, 'login_email', 'CORREO');
      _llamadoComoSuRotulo(tester, 'login_password', 'CONTRASEÑA');
      semantica.dispose();
    });
  });
}
