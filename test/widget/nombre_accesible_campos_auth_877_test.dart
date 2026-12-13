// El nombre accesible de los campos de auth con rótulo arriba (#877, seguimiento de #861): el
// rótulo es un texto suelto y el campo no lleva etiqueta propia, así que quien toca el campo con
// TalkBack no oía cuál era. Cada campo lleva ahora su nombre (el patrón de la vista 43).
import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/recuperacion_password_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/registro_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/widgets/base_cerrada_13b.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';
import '../helpers/db_local_repository_en_memoria.dart';

/// El nombre que oye quien toca el campo con el lector de pantalla.
String _nombre(WidgetTester tester, String clave) =>
    tester.getSemantics(find.byKey(Key(clave))).label;

/// Dado el campo [clave], cuando el lector lo recorre, entonces es un campo de texto con [nombre].
void _esUnCampoLlamado(WidgetTester tester, String clave, String nombre) {
  final semantica = tester.getSemantics(find.byKey(Key(clave)));
  expect(semantica, isSemantics(isTextField: true), reason: '$clave no es un campo de texto');
  // El nombre tiene que estar en el nodo que el lector toca (el que da foco), no en un contenedor.
  expect(
    semantica.getSemanticsData().hasAction(SemanticsAction.focus),
    isTrue,
    reason: '$clave: el nodo con el nombre no es el campo que se toca (sin acción de foco)',
  );
  expect(
    semantica.label,
    contains(nombre),
    reason: '$clave tiene que llamarse «$nombre» y dice «${semantica.label}»',
  );
}

void main() {
  group('#877 · el nombre accesible de los campos de auth', () {
    testWidgets('dado el login, cuando se recorre, el correo y la contraseña tienen su nombre', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      fijarPantalla(tester, const Size(390, 844));
      await montarAcceso(tester, home: const LoginPage());
      await tester.pumpAndSettle();

      _esUnCampoLlamado(tester, 'login_email', 'Correo');
      _esUnCampoLlamado(tester, 'login_password', 'Contraseña');
      semantica.dispose();
    });

    testWidgets('dado el registro, cuando se recorre, cada uno de los cinco campos se llama como '
        'su rótulo', (tester) async {
      final semantica = tester.ensureSemantics();
      fijarPantalla(tester, const Size(390, 844));
      await montarAcceso(tester, home: const RegistroPage());
      await tester.pumpAndSettle();

      for (final (clave, nombre) in [
        ('registro_nombre', 'Nombre'),
        ('registro_apellido', 'Apellido'),
        ('registro_cedula', 'Cédula o documento'),
        ('registro_email', 'Correo'),
        ('registro_password', 'Contraseña'),
      ]) {
        await tester.ensureVisible(find.byKey(Key(clave)));
        _esUnCampoLlamado(tester, clave, nombre);
      }
      semantica.dispose();
    });

    testWidgets('dado «Recuperar contraseña», cuando se recorre, el campo se llama «Correo»', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      fijarPantalla(tester, const Size(390, 844));
      await montarAcceso(tester, home: const RecuperacionPasswordPage());
      await tester.pumpAndSettle();

      _esUnCampoLlamado(tester, 'recuperacion_password_email', 'Correo');
      semantica.dispose();
    });

    testWidgets('dada la contraseña nueva de la recuperación, cuando se recorre, los dos campos se '
        'distinguen', (tester) async {
      final semantica = tester.ensureSemantics();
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

      _esUnCampoLlamado(tester, 'confirmar_recuperacion_nueva', 'Contraseña nueva');
      _esUnCampoLlamado(tester, 'confirmar_recuperacion_repetida', 'Repetir contraseña');
      expect(
        _nombre(tester, 'confirmar_recuperacion_nueva'),
        isNot(equals(_nombre(tester, 'confirmar_recuperacion_repetida'))),
      );
      semantica.dispose();
    });

    testWidgets('dado el campo de contraseña de «No pudimos abrir tus datos», cuando se recorre, '
        'se llama «Contraseña»', (tester) async {
      final semantica = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: Scaffold(
            body: CampoContrasenaBaseCerrada(
              controller: controller,
              error: null,
              habilitado: true,
              alEnviar: () {},
            ),
          ),
        ),
      );

      _esUnCampoLlamado(tester, 'base_cerrada_password', 'Contraseña');
      semantica.dispose();
    });
  });
}
