// HU-AUTH-009, «Base cerrada» — vista 13, sección B (B·02 a B·11; front-colportores-mobile#283): el
// almacén perdió la llave de la DB y la copia que se abre con la contraseña. Un test por artboard
// con su rótulo, y los casos límite: doble toque, cierre de sesión a mitad, app cerrada a mitad,
// contraseña vacía, permiso de Drive perdido a mitad, y accesibilidad (320 dp con texto al 200 %,
// encabezados, regiones vivas, toque ≥ 48 dp). La app entera con fakes; Drive, el respaldo y la
// cuenta de Google son falsos. Los literales se escriben a mano desde el diseño: un cambio de la
// constante tiene que fallar acá.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/dispositivo/abridor_enlace_externo.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/preparacion_db_local_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/base_cerrada_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/password_para_db_local.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/preparacion_db_local_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/inicio/presentation/pages/inicio_page.dart';
import 'package:colportores_mobile/features/respaldo/data/services/servicio_google.dart';
import 'package:colportores_mobile/features/respaldo/domain/entities/estado_respaldo_drive.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/buscador_de_la_copia_de_la_llave.dart';
import 'package:colportores_mobile/features/respaldo/domain/services/servicio_recuperacion.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/copia_de_la_llave_en_drive_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/recuperacion_providers.dart';
import 'package:colportores_mobile/features/respaldo/presentation/providers/respaldo_drive_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/recuperacion_arnes.dart';
import '../helpers/respaldo_drive_falsos.dart';

const _email = 'ana@example.com';
const _password = 'Secreto123';

// Los literales del diseño (vista 13, sección B, 30/11).
const _lit =
    'No pudimos abrir los datos guardados en este teléfono: se perdieron la llave que los protege '
    'y la copia que se abre con tu contraseña. No se borró nada.';
const _pierde =
    'Los datos guardados en este teléfono no se pueden abrir sin la llave que los protege. Si '
    'empezás de nuevo, se borran: se pierden las personas y las notas (que nunca se suben) y las '
    'ventas que todavía no se subieron. Lo que ya se subió no se pierde. No se puede deshacer.';
const _explicacion =
    'Vamos a intentar abrirlos con la copia de la llave que viaja con tu respaldo de Drive. No se '
    'borra nada sin que vos lo confirmes.';

/// La llave de la base de este teléfono.
final _laDeLaBase = Uint8List.fromList(List<int>.filled(32, 9));

EnvoltorioDek _copia(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

/// Drive con las copias de la llave: lo que encuentra cada búsqueda, en orden (y después, siempre
/// [resultado]).
final class _BuscadorFalso implements BuscadorDeLaCopiaDeLaLlave {
  BusquedaDeLaCopia resultado = const CopiasDeLaLlaveEnDrive([]);
  final siguientes = <BusquedaDeLaCopia>[];
  Completer<void>? compuerta;
  int busquedas = 0;

  @override
  Future<BusquedaDeLaCopia> buscar() async {
    busquedas++;
    await compuerta?.future;
    return siguientes.isEmpty ? resultado : siguientes.removeAt(0);
  }
}

final class _EnlaceFalso implements AbridorEnlaceExterno {
  final abiertos = <Uri>[];

  @override
  Future<bool> abrir(Uri enlace) async {
    abiertos.add(enlace);
    return true;
  }
}

late DbLocalRepositoryEnMemoria _db;
late _BuscadorFalso _buscador;
late ServicioRecuperacionFalso _respaldo;
RespaldoDriveArmado? _driveArmado;

/// Se arma dentro del test (en su zona de tiempo falso), no en `setUp`: la cola del repositorio es
/// un `Future` que, creado afuera, no avanza con `pump`.
RespaldoDriveArmado get _drive => _driveArmado ??= RespaldoDriveArmado();
late ResueltaEnMemoria _resuelta;
late _EnlaceFalso _soporte;

Finder _k(String key) => find.byKey(Key(key));
Finder get _principal => find.byType(InicioPage);
Finder get _preparacion => find.byType(PreparacionDbLocalPage);
int _veces(String llamada) => _db.llamadas.where((l) => l == llamada).length;

/// Entra y llega a «No pudimos abrir tus datos» (B·02): la base está, el almacén perdió la llave y
/// no hay copia por contraseña. Con [restaurada], sin la contraseña del login en memoria.
Future<ProviderContainer> _entrar(
  WidgetTester tester, {
  bool restaurada = false,
  List<Override> mas = const [],
}) async {
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: _password}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      dbLocalRepositoryProvider.overrideWithValue(_db),
      abridorEnlaceExternoProvider.overrideWithValue(_soporte),
      buscadorDeLaCopiaDeLaLlaveProvider.overrideWithValue(_buscador),
      servicioRecuperacionProvider.overrideWithValue(_respaldo),
      respaldoDriveRepositoryProvider.overrideWithValue(_drive.repo),
      recuperacionResueltaRepositoryProvider.overrideWithValue(_resuelta),
      ...mas,
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await container.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
  if (restaurada) container.read(passwordParaDbLocalProvider).olvidar();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tocar(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

bool _habilitado(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(_k(key)).onPressed != null;

/// Con copias en Drive, llega a «Confirmá tu contraseña» (B·05).
Future<ProviderContainer> _hastaLaContrasena(WidgetTester tester, {bool restaurada = false}) async {
  final c = await _entrar(tester, restaurada: restaurada);
  await _tocar(tester, 'base_cerrada_recuperar');
  return c;
}

Future<void> _abrirCon(WidgetTester tester, String password) async {
  await tester.enterText(_k('base_cerrada_password'), password);
  await _tocar(tester, 'base_cerrada_abrir');
}

/// Sin copias ni respaldo: llega a «No tenés respaldo» (B·09).
Future<ProviderContainer> _hastaSinRespaldo(WidgetTester tester) async {
  _respaldo.busqueda = const SinRespaldoEnDrive();
  final c = await _entrar(tester);
  await _tocar(tester, 'base_cerrada_recuperar');
  return c;
}

const _cuentaPorConfirmar = DriveCuentaPorConfirmar(
  email: 'ana.casa@gmail.com',
  cuentaId: 'g-200',
  anteriorEmail: 'ana.gomez@gmail.com',
  anteriorCuentaId: 'g-100',
);

const _cuentaDeAhora = CuentaGoogle(id: 'g-200', email: 'ana.casa@gmail.com');

/// Ana tenía su respaldo en `ana.gomez@gmail.com` y Drive quedó con otra cuenta de Google: la
/// conexión está por confirmar (16E), por eso la búsqueda no tiene permiso.
Future<void> _driveEnOtraCuenta(ProviderContainer c) async {
  final usuarioId = c.read(sesionProvider).value!.usuarioId;
  await _drive.repo.conectar(usuarioId);
  _drive.google.cuenta = _cuentaDeAhora;
  await _drive.repo.conectar(usuarioId);
}

/// Un Drive que, al conectar, devuelve otra cuenta por confirmar (el caso de la conexión de B·04).
class _DriveQueDaOtraCuenta extends EstadoRespaldoDriveNotifier {
  @override
  Future<ResultadoConexionDrive> conectar({bool conPrimerRespaldo = true}) async =>
      const DriveQuedoEnOtraCuenta(
        DriveCuentaPorConfirmar(
          email: 'ana.casa@gmail.com',
          cuentaId: 'g-200',
          anteriorEmail: 'ana.gomez@gmail.com',
          anteriorCuentaId: 'g-100',
        ),
      );
}

/// El ancestro `Semantics` de [texto] con [cumple].
Finder _semantica(String texto, bool Function(SemanticsProperties p) cumple) => find.ancestor(
  of: find.text(texto),
  matching: find.byWidgetPredicate((w) => w is Semantics && cumple(w.properties)),
);

void main() {
  setUp(() {
    _db = DbLocalRepositoryEnMemoria()
      ..marca = MarcaDbLocal.puesta
      ..archivo = true
      ..claveDelArchivo = _laDeLaBase
      ..dekEnAlmacen = null
      ..envoltorio = null;
    _buscador = _BuscadorFalso();
    _respaldo = ServicioRecuperacionFalso();
    _driveArmado = null;
    _resuelta = ResueltaEnMemoria();
    _soporte = _EnlaceFalso();
  });

  /// La copia de la llave de esta base, en Drive, que abre con la contraseña de la cuenta.
  void copiaDeEstaBase() {
    final copia = _copia(1);
    _db.envoltoriosDeDrive[copia] = (dek: _laDeLaBase, password: _password);
    _buscador.resultado = CopiasDeLaLlaveEnDrive([copia]);
  }

  /// Una copia que abre con la contraseña, pero de otro teléfono: su llave no abre esta base.
  void copiaDeOtroTelefono() {
    final copia = _copia(2);
    _db.envoltoriosDeDrive[copia] = (
      dek: Uint8List.fromList(List<int>.filled(32, 5)),
      password: _password,
    );
    _buscador.resultado = CopiasDeLaLlaveEnDrive([copia]);
  }

  group('Vista 13, sección B — un test por artboard', () {
    testWidgets(
      '13B · 02 La base no abre: el literal de la HU, qué vamos a intentar, «Recuperar mis '
      'datos», soporte y cerrar sesión; ni «Reintentar» ni «Empezar de nuevo»',
      (tester) async {
        await _entrar(tester);

        expect(find.text('TUS DATOS'), findsOneWidget);
        expect(find.text('No pudimos abrir tus datos'), findsOneWidget);
        expect(find.text(_lit), findsOneWidget);
        expect(find.text(_explicacion), findsOneWidget);
        expect(find.text('Recuperar mis datos'), findsOneWidget);
        expect(find.text('Contactar a soporte'), findsOneWidget);
        expect(find.text('Cerrar sesión'), findsOneWidget);
        expect(find.text('Reintentar'), findsNothing);
        expect(find.text('Empezar de nuevo'), findsNothing);
        expect(_buscador.busquedas, 0, reason: 'no busca hasta que lo pide');
        expect(_db.archivo, isTrue);

        await _tocar(tester, 'preparacion_db_contactar_soporte');
        final texto = _soporte.abiertos.single.queryParameters['text']!;
        expect(texto, contains('DB_ALMACEN_SIN_RECUPERACION'));
        expect(texto, isNot(contains(_email)));
      },
    );

    testWidgets('13B · 03 Buscando: los tres pasos (la copia en curso), «Traemos solo la copia de '
        'la llave, no tu respaldo.» y «Buscando…» apagado', (tester) async {
      _buscador.compuerta = Completer<void>();
      await _entrar(tester);

      await tester.tap(_k('base_cerrada_recuperar'));
      await tester.pump();

      expect(find.text('Buscando tu copia'), findsOneWidget);
      expect(find.bySemanticsLabel('Copia en Drive, en curso'), findsOneWidget);
      expect(find.bySemanticsLabel('Tu contraseña, pendiente'), findsOneWidget);
      expect(find.bySemanticsLabel('Respaldo, pendiente'), findsOneWidget);
      expect(find.text('Traemos solo la copia de la llave, no tu respaldo.'), findsOneWidget);
      expect(find.text('Buscando…'), findsOneWidget);
      expect(_habilitado(tester, 'base_cerrada_buscando'), isFalse);
      expect(find.text('Contactar a soporte'), findsOneWidget);
      expect(_respaldo.busquedas, 0, reason: 'trae solo la copia, no el respaldo');

      _buscador.compuerta!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('13B · 04 Permiso Drive: «Conectá tu Drive», el aviso del permiso perdido y '
        '«Conectar con Google»; conectado, vuelve a buscar y pide la contraseña', (tester) async {
      final copia = _copia(1);
      _db.envoltoriosDeDrive[copia] = (dek: _laDeLaBase, password: _password);
      _buscador.siguientes.add(const CopiaSinPermisoDeDrive());
      _buscador.resultado = CopiasDeLaLlaveEnDrive([copia]);
      await _entrar(tester);
      await _tocar(tester, 'base_cerrada_recuperar');

      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(
        find.text(
          'Este teléfono perdió el permiso para leer tu respaldo. Elegí la cuenta de Google de tu '
          'respaldo.',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Copia en Drive, en curso'), findsOneWidget);
      expect(find.text('Conectar con Google'), findsOneWidget);

      await _tocar(tester, 'base_cerrada_conectar');

      expect(_drive.google.conexiones, 1);
      expect(_buscador.busquedas, 2);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
      expect(_drive.guardado, isNotNull, reason: 'la cuenta quedó conectada');
    });

    testWidgets('13B · 05 Contraseña: la copia en Drive lista, «Encontramos la copia de la llave. '
        'Se abre con tu contraseña.», el campo con el ojo y «Abrir mis datos», sin soporte', (
      tester,
    ) async {
      copiaDeEstaBase();
      await _hastaLaContrasena(tester);

      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
      expect(find.bySemanticsLabel('Copia en Drive, listo'), findsOneWidget);
      expect(find.bySemanticsLabel('Tu contraseña, en curso'), findsOneWidget);
      expect(find.bySemanticsLabel('Respaldo, pendiente'), findsOneWidget);
      expect(
        find.text('Encontramos la copia de la llave. Se abre con tu contraseña.'),
        findsOneWidget,
      );
      expect(find.text('CONTRASEÑA'), findsOneWidget);
      expect(find.text('Abrir mis datos'), findsOneWidget);
      expect(find.text('Contactar a soporte'), findsNothing);

      TextField campo() => tester.widget<TextField>(_k('base_cerrada_password'));
      expect(campo().obscureText, isTrue);
      await _tocar(tester, 'base_cerrada_mostrar_password');
      expect(campo().obscureText, isFalse);
    });

    testWidgets(
      '13B · 06 Contraseña mal: el error va debajo del campo, se puede volver a probar y no '
      'se toca nada',
      (tester) async {
        copiaDeEstaBase();
        await _hastaLaContrasena(tester);

        await _abrirCon(tester, 'otra');

        expect(
          find.text('Esa contraseña no abre la copia. Probá de nuevo con la de tu cuenta.'),
          findsOneWidget,
        );
        expect(find.text('Confirmá tu contraseña'), findsOneWidget);
        expect(find.text('Contactar a soporte'), findsOneWidget);
        expect(_habilitado(tester, 'base_cerrada_abrir'), isTrue);
        expect(_db.abierta, isFalse);
        expect(_veces('descartar'), 0);
        expect(_respaldo.busquedas, 0, reason: 'una contraseña equivocada no salta al respaldo');

        await _abrirCon(tester, _password);
        expect(find.text('Tus datos están de vuelta'), findsOneWidget);
      },
    );

    testWidgets(
      '13B · 07 Abiertos: «Tus datos están de vuelta», no se perdió nada, y «Seguir» lleva '
      'a Hoy',
      (tester) async {
        copiaDeEstaBase();
        await _hastaLaContrasena(tester);

        await _abrirCon(tester, _password);

        expect(find.text('Tus datos están de vuelta'), findsOneWidget);
        expect(find.text('Abrimos tus datos como estaban'), findsOneWidget);
        expect(
          find.text(
            'Con la copia de tu respaldo. No se perdió nada, ni lo que no llegó a subirse.',
          ),
          findsOneWidget,
        );
        expect(_db.abierta, isTrue);
        expect(_db.dekEnAlmacen, _laDeLaBase, reason: 'el almacén vuelve a tener la llave');
        expect(_db.envoltorio?.password, _password, reason: 'y la copia del teléfono');
        expect(_veces('descartar'), 0);
        expect(_principal, findsNothing, reason: 'espera el «Seguir»');

        await _tocar(tester, 'base_cerrada_seguir');

        expect(_principal, findsOneWidget);
        expect(_veces('descartar'), 0);
        expect(_veces('crearDek'), 0, reason: 'es la misma base');
      },
    );

    testWidgets(
      '13B · 08 Restaurar: la copia no abre esta base; el último respaldo con su fecha, qué '
      'se pierde, y «Restaurar el respaldo» borra con ese sí y prepara la base nueva',
      (tester) async {
        copiaDeOtroTelefono();
        final c = await _hastaLaContrasena(tester);

        await _abrirCon(tester, _password);

        expect(find.text('Restaurá tu último respaldo'), findsOneWidget);
        expect(find.bySemanticsLabel('Copia en Drive, listo'), findsOneWidget);
        expect(find.bySemanticsLabel('Tu contraseña, listo'), findsOneWidget);
        expect(find.bySemanticsLabel('Respaldo, en curso'), findsOneWidget);
        expect(find.text('Último respaldo'), findsOneWidget);
        expect(find.text('22/10 a las 03:10'), findsOneWidget);
        expect(
          find.text('Se pierde lo que cargaste después del 22/10 a las 03:10 y no se subió.'),
          findsOneWidget,
        );
        expect(find.text('Contactar a soporte'), findsOneWidget);
        expect(_veces('descartar'), 0, reason: 'mostrar el respaldo no borra nada');
        expect(_db.abierta, isFalse);

        final usuarioId = c.read(sesionProvider).value!.usuarioId;
        _resuelta.usuarios.add(usuarioId);
        await _tocar(tester, 'base_cerrada_restaurar');

        expect(
          _resuelta.usuarios,
          isNot(contains(usuarioId)),
          reason: 'la vista 34 se vuelve a ofrecer',
        );
        expect(_veces('descartar'), greaterThanOrEqualTo(1));
        expect(_veces('crearDek'), 1, reason: 'una sola base nueva');
        expect(_principal, findsOneWidget);
        expect(
          _db.envoltorio?.password,
          _password,
          reason: 'la base nueva queda protegida con la contraseña que abrió la copia',
        );
      },
    );

    testWidgets(
      '13B · 09 Sin respaldo: «No tenés respaldo», qué se pierde (el literal) y «Empezar de '
      'nuevo» en rojo, con soporte a mano',
      (tester) async {
        await _hastaSinRespaldo(tester);

        expect(find.text('No tenés respaldo'), findsOneWidget);
        expect(find.text(_pierde), findsOneWidget);
        expect(TextosPreparacionDbLocal.empezarDeNuevoDetalle, _pierde);
        expect(find.text('Empezar de nuevo'), findsOneWidget);
        final boton = tester.widget<FilledButton>(_k('base_cerrada_empezar_de_nuevo'));
        final contexto = tester.element(_k('base_cerrada_empezar_de_nuevo'));
        expect(boton.style?.backgroundColor?.resolve({}), Theme.of(contexto).colorScheme.error);
        expect(find.text('Contactar a soporte'), findsOneWidget);
        expect(_veces('descartar'), 0);
      },
    );

    testWidgets(
      '13B · 10 Confirmar: la hoja pregunta; «No, volver» no borra; «Sí, borrar y empezar '
      'de nuevo» borra y prepara una base nueva',
      (tester) async {
        await _hastaSinRespaldo(tester);

        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');

        expect(find.text('¿Borrar los datos de este teléfono?'), findsOneWidget);
        expect(
          find.text(
            'Se borran las personas, las notas y las ventas que no se subieron. Lo que ya se subió '
            'vuelve cuando entres.',
          ),
          findsOneWidget,
        );
        expect(find.text('Sí, borrar y empezar de nuevo'), findsOneWidget);
        expect(find.text('No, volver'), findsOneWidget);
        expect(_veces('descartar'), 0, reason: 'preguntar no borra');

        await _tocar(tester, 'base_cerrada_no_borrar');
        expect(_k('base_cerrada_hoja'), findsNothing);
        expect(find.text('No tenés respaldo'), findsOneWidget);
        expect(_veces('descartar'), 0);

        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');
        await _tocar(tester, 'base_cerrada_confirmar_borrar');

        expect(_veces('descartar'), greaterThanOrEqualTo(1));
        expect(_veces('crearDek'), 1, reason: 'una sola base nueva');
        expect(_principal, findsOneWidget);
        expect(
          _db.envoltorio?.password,
          _password,
          reason: 'la base nueva ya tiene con qué recuperar',
        );
      },
    );

    testWidgets('13B · 11 Sin conexión: el literal, el aviso de conexión y «Reintentar»; no ofrece '
        'borrar', (tester) async {
      _buscador.resultado = const CopiaSinConexion();
      await _entrar(tester);
      await _tocar(tester, 'base_cerrada_recuperar');

      expect(find.text('No pudimos abrir tus datos'), findsOneWidget);
      expect(find.text(_lit), findsOneWidget);
      expect(
        find.text(
          'Necesitás conexión para buscar la copia en tu respaldo. Conectate y tocá «Reintentar».',
        ),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Empezar de nuevo'), findsNothing);
      expect(find.text('Contactar a soporte'), findsOneWidget);

      copiaDeEstaBase();
      await _tocar(tester, 'base_cerrada_reintentar');
      expect(_buscador.busquedas, 2);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });
  });

  group('Vista 13, sección B — los caminos y los casos límite', () {
    testWidgets(
      'dado que no hay copias en Drive, cuando busca, entonces va directo al respaldo sin '
      'pedir la contraseña',
      (tester) async {
        await _entrar(tester);
        await _tocar(tester, 'base_cerrada_recuperar');

        expect(_respaldo.busquedas, 1);
        expect(find.text('Restaurá tu último respaldo'), findsOneWidget);
        expect(_db.llamadas, isNot(contains('abrirDrive')));
      },
    );

    testWidgets(
      'dados varios respaldos, cuando la copia no sirve, entonces muestra la fecha del más '
      'nuevo',
      (tester) async {
        _respaldo.busqueda = VariosRespaldosEnDrive([
          respaldoDePrueba,
          RespaldoEnDrive(
            llave: 'llave-2',
            fecha: DateTime(2026, 11, 2, 21),
            partes: 3,
            bytes: 1024,
            completo: true,
            tieneLlave: true,
          ),
        ]);
        await _entrar(tester);
        await _tocar(tester, 'base_cerrada_recuperar');

        expect(find.text('02/11 a las 21:00'), findsOneWidget);
      },
    );

    for (final (nombre, desde, fila, aviso) in [
      (
        'hoy',
        () => DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day, 0, 5),
        'hoy 00:05',
        'Se pierde lo que cargaste después de hoy a las 00:05 y no se subió.',
      ),
      (
        'ayer',
        () => DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day - 1, 21),
        'ayer 21:00',
        'Se pierde lo que cargaste después de ayer a las 21:00 y no se subió.',
      ),
    ]) {
      testWidgets('13B · 08 dado un respaldo de $nombre, cuando se ofrece restaurar, entonces la '
          'fecha va relativa como en el diseño', (tester) async {
        _respaldo.busqueda = RespaldoEncontrado(
          RespaldoEnDrive(
            llave: 'llave-rel',
            fecha: desde(),
            partes: 3,
            bytes: 1024,
            completo: true,
            tieneLlave: true,
          ),
        );
        await _entrar(tester);
        await _tocar(tester, 'base_cerrada_recuperar');

        expect(find.text('Restaurá tu último respaldo'), findsOneWidget);
        expect(find.text(fila), findsOneWidget);
        expect(find.text(aviso), findsOneWidget);
      });
    }

    testWidgets('dada una sesión restaurada (sin la contraseña en memoria) y sin copias, cuando '
        'restaura el respaldo, entonces la preparación pide confirmar la contraseña', (
      tester,
    ) async {
      await _entrar(tester, restaurada: true);
      await _tocar(tester, 'base_cerrada_recuperar');
      await _tocar(tester, 'base_cerrada_restaurar');

      expect(_veces('descartar'), 1);
      expect(_k('preparacion_db_confirmar_password'), findsOneWidget);
    });

    testWidgets(
      'dado que la búsqueda en Drive falla por otra cosa, cuando busca, entonces lo dice y '
      'deja reintentar (para confirmar)',
      (tester) async {
        _buscador.resultado = const CopiaBusquedaFallida();
        await _entrar(tester);
        await _tocar(tester, 'base_cerrada_recuperar');

        expect(
          find.text('No pudimos buscar la copia en tu Drive. Probá de nuevo en unos minutos.'),
          findsOneWidget,
        );
        expect(_habilitado(tester, 'base_cerrada_reintentar'), isTrue);
        expect(find.text('Empezar de nuevo'), findsNothing);
      },
    );

    testWidgets(
      'dado que cancela la pantalla de Google, cuando vuelve, entonces sigue en «Conectá tu '
      'Drive» con el aviso',
      (tester) async {
        _buscador.resultado = const CopiaSinPermisoDeDrive();
        _drive.google.errorAlConectar = falloDeGoogle(GoogleSignInExceptionCode.canceled);
        await _entrar(tester);
        await _tocar(tester, 'base_cerrada_recuperar');

        await _tocar(tester, 'base_cerrada_conectar');

        expect(find.text('Conectá tu Drive'), findsOneWidget);
        expect(find.text(const FailureDriveCancelado().mensaje), findsOneWidget);
        expect(_habilitado(tester, 'base_cerrada_conectar'), isTrue);
      },
    );

    testWidgets('dado que no hay conexión al conectar Drive, cuando vuelve, entonces es «Sin '
        'conexión» (B·11)', (tester) async {
      _buscador.resultado = const CopiaSinPermisoDeDrive();
      _drive.google.errorAlConectar = const SocketException('sin red');
      await _entrar(tester);
      await _tocar(tester, 'base_cerrada_recuperar');

      await _tocar(tester, 'base_cerrada_conectar');

      expect(
        find.text(
          'Necesitás conexión para buscar la copia en tu respaldo. Conectate y tocá «Reintentar».',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'dado que Drive pierde el permiso a mitad (al buscar el respaldo), cuando la copia no '
      'sirve, entonces vuelve a «Conectá tu Drive»',
      (tester) async {
        copiaDeOtroTelefono();
        _respaldo.busqueda = const DriveSinPermiso();
        await _hastaLaContrasena(tester);

        await _abrirCon(tester, _password);

        expect(find.text('Conectá tu Drive'), findsOneWidget);
        expect(_veces('descartar'), 0);
      },
    );

    testWidgets(
      'dada la contraseña vacía, cuando toca «Abrir mis datos», entonces la pide sin probar '
      'nada',
      (tester) async {
        copiaDeEstaBase();
        await _hastaLaContrasena(tester);

        await _abrirCon(tester, '');

        expect(find.text('Ingresá tu contraseña'), findsOneWidget);
        expect(_db.llamadas, isNot(contains('abrirDrive')));
      },
    );

    testWidgets('dado un doble toque en «Recuperar mis datos», entonces busca una sola vez', (
      tester,
    ) async {
      _buscador.compuerta = Completer<void>();
      await _entrar(tester);

      await tester.tap(_k('base_cerrada_recuperar'));
      await tester.tap(_k('base_cerrada_recuperar'), warnIfMissed: false);
      await tester.pump();
      _buscador.compuerta!.complete();
      await tester.pumpAndSettle();

      expect(_buscador.busquedas, 1);
    });

    testWidgets('dado un doble toque en «Abrir mis datos», entonces prueba la copia una sola vez y '
        'muestra «Abriendo…»', (tester) async {
      copiaDeEstaBase();
      await _hastaLaContrasena(tester);
      _db.argon2idPendiente = Completer<void>();
      await tester.enterText(_k('base_cerrada_password'), _password);

      await tester.tap(_k('base_cerrada_abrir'));
      await tester.pump();
      await tester.tap(_k('base_cerrada_abrir'), warnIfMissed: false);
      await tester.pump();

      expect(find.text('Abriendo…'), findsOneWidget);
      expect(_habilitado(tester, 'base_cerrada_abrir'), isFalse);
      _db.argon2idPendiente!.complete();
      await tester.pumpAndSettle();

      expect(_veces('abrirDrive'), 1);
      expect(find.text('Tus datos están de vuelta'), findsOneWidget);
    });

    testWidgets('dado un doble toque en «Conectar con Google», entonces abre Google una sola vez', (
      tester,
    ) async {
      _buscador.resultado = const CopiaSinPermisoDeDrive();
      _drive.google.compuertaConectar = Completer<void>();
      await _entrar(tester);
      await _tocar(tester, 'base_cerrada_recuperar');

      await tester.tap(_k('base_cerrada_conectar'));
      await tester.pump();
      await tester.tap(_k('base_cerrada_conectar'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('Conectando…'), findsOneWidget);
      _drive.google.compuertaConectar!.complete();
      await tester.pumpAndSettle();

      expect(_drive.google.conexiones, 1);
    });

    testWidgets('dado un doble toque en «Empezar de nuevo», entonces abre una sola hoja', (
      tester,
    ) async {
      await _hastaSinRespaldo(tester);

      await tester.tap(_k('base_cerrada_empezar_de_nuevo'));
      await tester.tap(_k('base_cerrada_empezar_de_nuevo'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(_k('base_cerrada_hoja'), findsOneWidget);
      await _tocar(tester, 'base_cerrada_no_borrar');
      expect(_k('base_cerrada_hoja'), findsNothing);
      expect(_preparacion, findsOneWidget);
    });

    testWidgets(
      'dado un doble toque en «Sí, borrar y empezar de nuevo», entonces borra y prepara una '
      'sola vez y no cierra otra pantalla',
      (tester) async {
        await _hastaSinRespaldo(tester);
        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');

        await tester.tap(_k('base_cerrada_confirmar_borrar'));
        await tester.tap(_k('base_cerrada_confirmar_borrar'), warnIfMissed: false);
        await tester.pumpAndSettle();

        expect(_veces('descartar'), greaterThanOrEqualTo(1));
        expect(_veces('crearDek'), 1);
        expect(_principal, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dada la hoja abierta, cuando vuelve con atrás o toca afuera, entonces no borra nada',
      (tester) async {
        await _hastaSinRespaldo(tester);

        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_k('base_cerrada_hoja'), findsNothing);

        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(_k('base_cerrada_hoja'), findsNothing);

        expect(_veces('descartar'), 0);
        expect(find.text('No tenés respaldo'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que borra pero la base nueva no se puede preparar, entonces la pantalla dice la '
      'falla y deja reintentar: nada queda trabado',
      (tester) async {
        await _hastaSinRespaldo(tester);
        _db.fallas['crearDek'] = const FailureAlmacenSeguro();
        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');

        await _tocar(tester, 'base_cerrada_confirmar_borrar');

        expect(_veces('descartar'), greaterThanOrEqualTo(1));
        expect(
          find.text(_lit),
          findsNothing,
          reason: 'ya se borró: decir «No se borró nada» miente',
        );
        expect(_habilitado(tester, 'preparacion_db_reintentar'), isTrue);

        _db.fallas.remove('crearDek');
        await _tocar(tester, 'preparacion_db_reintentar');
        expect(_principal, findsOneWidget);
      },
    );

    testWidgets(
      'dado que la sesión se cierra con la hoja abierta, cuando toca «Sí», entonces no borra '
      'nada',
      (tester) async {
        final c = await _hastaSinRespaldo(tester);
        await _tocar(tester, 'base_cerrada_empezar_de_nuevo');

        await c.read(sesionProvider.notifier).cerrarSesion();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        if (_k('base_cerrada_confirmar_borrar').evaluate().isNotEmpty) {
          await tester.tap(_k('base_cerrada_confirmar_borrar'), warnIfMissed: false);
        }
        await tester.pumpAndSettle();

        expect(_veces('descartar'), 0);
        expect(_db.archivo, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dado que la sesión se cierra mientras busca, cuando la búsqueda termina, entonces no '
      'pasa nada y vuelve al login',
      (tester) async {
        _buscador.compuerta = Completer<void>();
        copiaDeEstaBase();
        final c = await _entrar(tester);
        await tester.tap(_k('base_cerrada_recuperar'));
        await tester.pump();

        await c.read(sesionProvider.notifier).cerrarSesion();
        _buscador.compuerta!.complete();
        await tester.pumpAndSettle();

        expect(_preparacion, findsNothing);
        expect(find.byKey(const Key('login_enviar')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dado que la sesión se cierra mientras prueba la contraseña, cuando termina, entonces '
      'la base no se abre',
      (tester) async {
        copiaDeEstaBase();
        final c = await _hastaLaContrasena(tester);
        _db.argon2idPendiente = Completer<void>();
        await tester.enterText(_k('base_cerrada_password'), _password);
        await tester.tap(_k('base_cerrada_abrir'));
        await tester.pump();

        await c.read(sesionProvider.notifier).cerrarSesion();
        _db.argon2idPendiente!.complete();
        await tester.pumpAndSettle();

        expect(_db.abierta, isFalse);
        expect(_db.llamadas, isNot(contains('reconstruir')));
        expect(find.byKey(const Key('login_enviar')), findsOneWidget);
      },
    );

    testWidgets('dado que la app se cierra mientras busca, cuando vuelve a abrir, entonces arranca '
        'otra vez en «No pudimos abrir tus datos» (B·02)', (tester) async {
      _buscador.compuerta = Completer<void>();
      await _entrar(tester);
      await tester.tap(_k('base_cerrada_recuperar'));
      await tester.pump();
      expect(find.text('Buscando tu copia'), findsOneWidget);

      // La app se cierra: otro contenedor, el mismo teléfono.
      await tester.pumpWidget(const SizedBox());
      _buscador
        ..compuerta = null
        ..busquedas = 0;
      await _entrar(tester);

      expect(find.text('No pudimos abrir tus datos'), findsOneWidget);
      expect(find.text('Recuperar mis datos'), findsOneWidget);
      expect(_buscador.busquedas, 0);
    });

    testWidgets('dado que sale y vuelve a entrar, entonces arranca en B·02 aunque haya quedado en '
        'B·09', (tester) async {
      final c = await _hastaSinRespaldo(tester);
      expect(find.text('No tenés respaldo'), findsOneWidget);

      await _tocar(tester, 'preparacion_db_cerrar_sesion');
      await c.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
      await tester.pumpAndSettle();

      expect(find.text('No pudimos abrir tus datos'), findsOneWidget);
      expect(find.text('No tenés respaldo'), findsNothing);
    });
  });

  group('Vista 13, sección B — B·04 con el Drive en otra cuenta (16E, #847)', () {
    final hoja = _k('drive_hoja_otra_cuenta');
    late PrimerRespaldoFalso primero;

    /// Llega a B·04 con el Drive en otra cuenta: la búsqueda no tiene permiso y la hoja de 16E se
    /// abre sola. Con la copia de esta base lista para cuando siga.
    Future<ProviderContainer> hastaLaHoja(WidgetTester tester) async {
      primero = PrimerRespaldoFalso();
      _driveArmado = RespaldoDriveArmado(primerRespaldo: primero);
      copiaDeEstaBase();
      _buscador.siguientes.add(const CopiaSinPermisoDeDrive());
      final c = await _entrar(tester);
      await _driveEnOtraCuenta(c);
      primero.llamadas = 0;
      await _tocar(tester, 'base_cerrada_recuperar');
      return c;
    }

    testWidgets('dado que el Drive quedó en otra cuenta, cuando busca la copia, entonces abre la '
        'hoja de 16E con las dos cuentas, en vez del error de B·04', (tester) async {
      await hastaLaHoja(tester);

      expect(hoja, findsOneWidget);
      expect(find.text('Esta no es la cuenta de tu respaldo'), findsOneWidget);
      expect(
        find.text(
          'Tu respaldo anterior quedó en ana.gomez@gmail.com. Ahora te conectaste con '
          'ana.casa@gmail.com.',
        ),
        findsOneWidget,
      );
      expect(find.text('Respaldo anterior'), findsOneWidget);
      expect(find.text('Cuenta de ahora'), findsOneWidget);
      // Con la base cerrada no se puede leer el último respaldo: la fila no dice «sin respaldo».
      expect(find.text('Último respaldo'), findsNothing);
      expect(find.text('Todavía sin respaldo'), findsNothing);
      expect(find.text(const FailureDriveNoConectado().mensaje), findsNothing);
      // Debajo, la pantalla sigue en B·04 con su salida a mano.
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(
        find.text(
          'Tu Drive quedó conectado a otra cuenta de Google, distinta de la de tu respaldo. Elegí '
          'con cuál seguir para buscar tu copia.',
        ),
        findsOneWidget,
      );
      expect(_k('base_cerrada_elegir_cuenta'), findsOneWidget);
    });

    testWidgets('dado que vuelve a la cuenta anterior, entonces sigue la búsqueda de la copia y '
        'pide la contraseña, sin subir nada', (tester) async {
      await hastaLaHoja(tester);
      _drive.google.cuenta = cuentaDeAna;

      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(hoja, findsNothing);
      expect(_buscador.busquedas, 2);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
      expect(primero.llamadas, 0, reason: 'el teléfono no abre: no sube un primer respaldo');
    });

    testWidgets('dado que vuelve a la cuenta anterior, entonces avisa «Listo. Tu respaldo sigue en '
        '…» y pide la contraseña', (tester) async {
      await hastaLaHoja(tester);
      _drive.google.cuenta = cuentaDeAna;

      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(find.text('Listo. Tu respaldo sigue en ana.gomez@gmail.com.'), findsOneWidget);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que va a seguir con la cuenta nueva, entonces el paso de confirmar dice que '
        'busca la copia, sin «Desde esta noche»', (tester) async {
      await hastaLaHoja(tester);

      await _tocar(tester, 'drive_otra_cuenta_seguir');

      expect(
        find.text(
          'Vamos a buscar tu copia en ana.casa@gmail.com. El anterior queda en '
          'ana.gomez@gmail.com: no se borra, pero deja de actualizarse.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Desde esta noche'), findsNothing);
    });

    testWidgets('dado que sigue con la cuenta nueva, entonces la confirma sin primer respaldo y '
        'sigue la búsqueda de la copia', (tester) async {
      final c = await hastaLaHoja(tester);

      await _tocar(tester, 'drive_otra_cuenta_seguir');
      expect(find.text('¿Seguir con la cuenta nueva?'), findsOneWidget);
      await _tocar(tester, 'drive_otra_cuenta_confirmar_seguir');

      expect(hoja, findsNothing);
      expect(_buscador.busquedas, 2);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
      expect(primero.llamadas, 0, reason: 'el teléfono no abre: no sube un primer respaldo');
      final estado = await _drive.repo.estado(c.read(sesionProvider).value!.usuarioId);
      expect(
        estado.getOrElse(() => const DriveSinConectar()),
        isA<DriveConectada>().having((e) => e.email, 'email', 'ana.casa@gmail.com'),
      );
    });

    testWidgets('dado que cierra la hoja sin elegir, entonces vuelve a B·04 sin error, y '
        '«Conectar con Google» sigue sirviendo', (tester) async {
      await hastaLaHoja(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(hoja, findsNothing);
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(_k('base_cerrada_aviso_drive'), findsNothing);
      expect(_habilitado(tester, 'base_cerrada_conectar'), isTrue);
      expect(_buscador.busquedas, 1, reason: 'no busca hasta que elija');

      await _tocar(tester, 'base_cerrada_conectar');

      expect(_buscador.busquedas, 2);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que desconecta el Drive desde la hoja, entonces vuelve a B·04', (
      tester,
    ) async {
      await hastaLaHoja(tester);

      await _tocar(tester, 'drive_otra_cuenta_desconectar');
      await _tocar(tester, 'drive_desconectar');

      expect(hoja, findsNothing);
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(_habilitado(tester, 'base_cerrada_conectar'), isTrue);
    });

    testWidgets('dado un doble toque en «Volver a la cuenta anterior», entonces abre Google una '
        'sola vez', (tester) async {
      await hastaLaHoja(tester);
      _drive.google.cuenta = cuentaDeAna;
      final antes = _drive.google.conexiones;
      _drive.google.compuertaConectar = Completer<void>();

      await tester.tap(_k('drive_otra_cuenta_volver'));
      await tester.pump();
      await tester.tap(_k('drive_otra_cuenta_volver'), warnIfMissed: false);
      await tester.pump();
      _drive.google.compuertaConectar!.complete();
      await tester.pumpAndSettle();

      expect(_drive.google.conexiones - antes, 1);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que Google falla al volver, entonces la hoja avisa, nada queda trabado y al '
        'reintentar sigue la búsqueda', (tester) async {
      await hastaLaHoja(tester);
      _drive.google.errorAlConectar = const SocketException('sin red');

      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(hoja, findsOneWidget);
      expect(_k('drive_hoja_otra_cuenta_sin_conexion'), findsOneWidget);
      expect(_habilitado(tester, 'drive_otra_cuenta_volver'), isTrue);
      expect(_buscador.busquedas, 1);

      _drive.google
        ..errorAlConectar = null
        ..cuenta = cuentaDeAna;
      await _tocar(tester, 'drive_otra_cuenta_volver');

      expect(hoja, findsNothing);
      expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    });

    testWidgets('dado que conecta Drive y Google devuelve otra cuenta, cuando toca «Conectar con '
        'Google», entonces abre la hoja de 16E en vez del aviso de error', (tester) async {
      _buscador.resultado = const CopiaSinPermisoDeDrive();
      await _entrar(
        tester,
        mas: [estadoRespaldoDriveProvider.overrideWith(_DriveQueDaOtraCuenta.new)],
      );
      await _tocar(tester, 'base_cerrada_recuperar');
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(hoja, findsNothing);

      await _tocar(tester, 'base_cerrada_conectar');

      expect(hoja, findsOneWidget);
      expect(find.text(const FailureDriveNoConectado().mensaje), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(hoja, findsNothing);
      expect(find.text('Conectá tu Drive'), findsOneWidget);
      expect(_habilitado(tester, 'base_cerrada_conectar'), isTrue);
    });

    testWidgets('dado que Drive pierde el permiso al buscar el respaldo y está en otra cuenta, '
        'entonces también abre la hoja de 16E', (tester) async {
      primero = PrimerRespaldoFalso();
      _driveArmado = RespaldoDriveArmado(primerRespaldo: primero);
      copiaDeOtroTelefono();
      _respaldo.busqueda = const DriveSinPermiso();
      final c = await _entrar(tester);
      await _driveEnOtraCuenta(c);
      await _tocar(tester, 'base_cerrada_recuperar');
      await _abrirCon(tester, _password);

      expect(hoja, findsOneWidget);
      expect(_veces('descartar'), 0);
    });

    testWidgets('dado que sale y vuelve a entrar con la hoja abierta, entonces arranca en B·02', (
      tester,
    ) async {
      final c = await hastaLaHoja(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await _tocar(tester, 'preparacion_db_cerrar_sesion');
      await c.read(sesionProvider.notifier).iniciarSesion(email: _email, password: _password);
      await tester.pumpAndSettle();

      expect(find.text('No pudimos abrir tus datos'), findsOneWidget);
      expect(hoja, findsNothing);
    });
  });

  group('Vista 13, sección B — accesibilidad', () {
    final estados = <String, EstadoBaseCerrada>{
      '13B · 02': const BaseCerradaNoAbre(),
      '13B · 03': const BaseCerradaBuscando(),
      '13B · 04': const BaseCerradaSinPermisoDeDrive(aviso: FailureDriveCancelado()),
      '13B · 04 con el Drive en otra cuenta': const BaseCerradaOtraCuentaDeDrive(
        _cuentaPorConfirmar,
      ),
      '13B · 05': const BaseCerradaPideContrasena(),
      '13B · 06': const BaseCerradaPideContrasena(error: FailurePasswordNoAbreDatos()),
      '13B · 07': const BaseCerradaAbierta(),
      '13B · 08': BaseCerradaRestaurar(DateTime(2026, 10, 22, 21)),
      '13B · 09': const BaseCerradaSinRespaldo(),
      '13B · 11': const BaseCerradaSinConexion(),
      'fallo de la búsqueda': const BaseCerradaFallo(),
    };

    Future<void> montar(WidgetTester tester, EstadoBaseCerrada estado) => tester.pumpWidget(
      ProviderScope(
        overrides: [baseCerradaProvider.overrideWith(() => _BaseCerradaFija(estado))],
        child: MaterialApp(
          theme: temaClaro(),
          home: const PreparacionDbLocalPage(
            estado: PreparacionDbLocalFallida(FailureAlmacenSeguroSinRecuperacion()),
          ),
        ),
      ),
    );

    for (final MapEntry(key: rotulo, value: estado) in estados.entries) {
      testWidgets(
        '$rotulo: sin overflow en 320x640 con el texto al 200 % y se llega a cada botón',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await montar(tester, estado);
          await tester.pump();

          expect(tester.takeException(), isNull);
          for (final boton in tester.widgetList<ButtonStyleButton>(
            find.byWidgetPredicate((w) => w is ButtonStyleButton),
          )) {
            await tester.ensureVisible(find.byWidget(boton));
          }
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('$rotulo: toque ≥ 48 dp, etiquetas y contraste en 390x844', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await montar(tester, estado);
        await tester.pump();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }

    testWidgets('el título es un encabezado y se anuncia al cambiar de paso', (tester) async {
      await montar(tester, const BaseCerradaBuscando());
      await tester.pump();

      expect(_semantica('Buscando tu copia', (p) => p.header ?? false), findsOneWidget);
      expect(_semantica('Buscando tu copia', (p) => p.liveRegion ?? false), findsOneWidget);
    });

    testWidgets(
      'B·04 con el Drive en otra cuenta: «Elegir la cuenta» abre una sola hoja de 16E, que '
      'entra en 320x640 con el texto al 200 %',
      (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await montar(tester, const BaseCerradaOtraCuentaDeDrive(_cuentaPorConfirmar));
        await tester.pump();

        await tester.ensureVisible(_k('base_cerrada_elegir_cuenta'));
        await tester.tap(_k('base_cerrada_elegir_cuenta'));
        await tester.tap(_k('base_cerrada_elegir_cuenta'), warnIfMissed: false);
        await tester.pumpAndSettle();

        expect(_k('drive_hoja_otra_cuenta'), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final clave in [
          'drive_otra_cuenta_volver',
          'drive_otra_cuenta_seguir',
          'drive_otra_cuenta_desconectar',
        ]) {
          await tester.ensureVisible(_k(clave));
        }
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    testWidgets('el botón que borra es el principal solo en B·09', (tester) async {
      for (final MapEntry(key: rotulo, value: estado) in estados.entries) {
        await tester.pumpWidget(const SizedBox());
        await montar(tester, estado);
        await tester.pump();
        expect(
          _k('base_cerrada_empezar_de_nuevo'),
          rotulo == '13B · 09' ? findsOneWidget : findsNothing,
          reason: rotulo,
        );
      }
    });

    testWidgets('13B · 10: la hoja entra en 320x640 con el texto al 200 %, con toque ≥ 48 dp, '
        'etiquetas y contraste', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await montar(tester, const BaseCerradaSinRespaldo());
      await tester.pump();

      await _tocar(tester, 'base_cerrada_empezar_de_nuevo');

      expect(tester.takeException(), isNull);
      expect(
        _semantica('¿Borrar los datos de este teléfono?', (p) => p.header ?? false),
        findsOneWidget,
      );
      await tester.ensureVisible(_k('base_cerrada_no_borrar'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await _tocar(tester, 'base_cerrada_no_borrar');
      expect(_k('base_cerrada_hoja'), findsNothing);
      handle.dispose();
    });
  });
}

/// Un estado fijo de «la base no abre», para la accesibilidad de cada artboard.
class _BaseCerradaFija extends BaseCerradaNotifier {
  _BaseCerradaFija(this._estado);

  final EstadoBaseCerrada _estado;

  @override
  EstadoBaseCerrada build() => _estado;
}
