// Las pantallas de acceso que cambió #839 en modo oscuro: «Esperando asignación» (vista 18, pendiente
// y suspendida), «Ya te asignaron» (18-A07) y «Nueva contraseña» (vista 15: formulario vacío,
// contraseña débil, válida, guardando, error, sin conexión, enlace vencido y éxito). Cada una se monta
// en claro (captura) y en oscuro (captura + ningún color claro fijo + contraste AA).
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/estado_cuenta_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/asignacion_campania_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/estado_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/cuenta_asignada_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/asignacion_campania_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/tema_de_prueba.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

const _email = 'ana@example.com';

void _pantalla(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// La app entera con la cuenta de Ana entrada y en [estado] (18-A01 pendiente, suspendida).
Future<void> _espera(WidgetTester tester, EstadoCuenta estado) async {
  _pantalla(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
        authRemoteDataSourceProvider.overrideWithValue(
          AuthRemoteDataSourceEnMemoria(credenciales: const {_email: 'secreto123'}),
        ),
        authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
        ahoraEsperaProvider.overrideWithValue(() => DateTime(2026, 9, 30, 14, 30)),
        asignacionCampaniaDataSourceProvider.overrideWithValue(AsignacionCampaniaEnMemoria()),
        estadoCuentaRemoteDataSourceProvider.overrideWithValue(
          EstadoCuentaEnMemoria(estado: estado),
        ),
        estadoCuentaLocalDataSourceProvider.overrideWithValue(EstadoCuentaLocalEnMemoria()),
      ],
      child: const ColportoresApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('login_email')), _email);
  await tester.enterText(find.byKey(const Key('login_password')), 'secreto123');
  await tester.tap(find.byKey(const Key('login_enviar')));
  await tester.pumpAndSettle();
}

/// «Nueva contraseña» (vista 15) con el enlace [enlace] y la recuperación en memoria [recuperacion].
Future<void> _nuevaContrasena(
  WidgetTester tester,
  RecuperacionPasswordEnMemoria recuperacion, {
  EnlaceRecuperacion enlace = EnlaceRecuperacion.valido,
}) async {
  _pantalla(tester);
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: 'Vieja1234'}),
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
  recuperacion.simularEnlace(enlace);
  await tester.pumpAndSettle();
}

Finder _k(String k) => find.byKey(Key('confirmar_recuperacion_$k'));

Future<void> _escribir(WidgetTester tester, String nueva, {String? repetida}) async {
  await tester.enterText(_k('nueva'), nueva);
  if (repetida != null) await tester.enterText(_k('repetida'), repetida);
  // El botón pasa de apagado a encendido con una animación: se la deja terminar antes de medir.
  await tester.pumpAndSettle();
}

Future<void> _guardar(WidgetTester tester) async {
  await tester.ensureVisible(_k('guardar'));
  await tester.tap(_k('guardar'));
  await tester.pumpAndSettle();
}

RecuperacionPasswordEnMemoria _recuperacion() =>
    RecuperacionPasswordEnMemoria(passwordActual: 'Vieja1234');

void main() {
  probarClaroYOscuro839('auth', [
    Pantalla839('18_esperando_asignacion', (tester) async {
      await _espera(tester, EstadoCuenta.pendienteAsignacion);
      return null;
    }),
    Pantalla839('18_cuenta_suspendida', (tester) async {
      await _espera(tester, EstadoCuenta.suspendida);
      return null;
    }),
    Pantalla839('18_07_ya_te_asignaron', (tester) async {
      _pantalla(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            asignacionCampaniaDataSourceProvider.overrideWithValue(AsignacionCampaniaEnMemoria()),
          ],
          child: MaterialApp(
            theme: temaDeLasPruebas(),
            home: CuentaAsignadaPage(onTerminar: () {}),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // La pantalla se cierra sola a los 2,4 s: se la deja terminar para no dejar el reloj pendiente.
      return () => tester.pump(CuentaAsignadaPage.duracion + const Duration(seconds: 1));
    }),
    Pantalla839('15_01_nueva_contrasena_vacia', (tester) async {
      await _nuevaContrasena(tester, _recuperacion());
      return null;
    }),
    Pantalla839('15_02_contrasena_debil', (tester) async {
      await _nuevaContrasena(tester, _recuperacion());
      await _escribir(tester, 'abc');
      return null;
    }),
    Pantalla839('15_03_no_coinciden', (tester) async {
      await _nuevaContrasena(tester, _recuperacion());
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave2');
      return null;
    }),
    Pantalla839('15_03_lista_para_guardar', (tester) async {
      await _nuevaContrasena(tester, _recuperacion());
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave1');
      return null;
    }),
    Pantalla839('15_04_guardando', (tester) async {
      final r = _recuperacion()..demoraAlActualizar = Completer<void>();
      await _nuevaContrasena(tester, r);
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave1');
      await tester.tap(_k('guardar'));
      await tester.pump();
      return () async {
        r.demoraAlActualizar!.complete();
        await tester.pumpAndSettle();
      };
    }),
    Pantalla839('15_05_error_al_guardar', (tester) async {
      final r = _recuperacion();
      await _nuevaContrasena(tester, r);
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave1');
      r.fallaAlActualizar = const CredencialesInvalidasException();
      await _guardar(tester);
      return null;
    }),
    Pantalla839('15_08_sin_conexion_al_guardar', (tester) async {
      final r = _recuperacion();
      await _nuevaContrasena(tester, r);
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave1');
      r.simularSinConexion = true;
      await _guardar(tester);
      return null;
    }),
    Pantalla839('15_06_enlace_vencido', (tester) async {
      await _nuevaContrasena(tester, _recuperacion(), enlace: EnlaceRecuperacion.vencido);
      return null;
    }),
    Pantalla839('15_enlace_sin_conexion', (tester) async {
      await _nuevaContrasena(tester, _recuperacion(), enlace: EnlaceRecuperacion.sinConexion);
      return null;
    }),
    Pantalla839('15_09_contrasena_actualizada', (tester) async {
      await _nuevaContrasena(tester, _recuperacion());
      await _escribir(tester, 'NuevaClave1', repetida: 'NuevaClave1');
      await _guardar(tester);
      return null;
    }),
  ]);
}
