// QA de «Terminar el borrado» (HU-AUTH-013, seguimiento #806). Complementa
// `terminar_el_borrado_806_test.dart` con lo que el implementador no probó: cada estado de la
// pantalla en 360×640 y 412×915 a 1,0× y 2,0× (sin desbordar, sin cortar texto, sin partir palabras),
// las guías de toque y de etiqueta, el anuncio de los avisos, acciones superpuestas sobre
// «Reintentar», fallas repetidas y la sesión guardada que el borrado dejó sin cerrar.
//
// Los tests de los hallazgos van con `skip` hasta que el implementador los arregla:
// `--dart-define=QA_HALLAZGOS=true` los corre. Capturas: `--dart-define=QA_CAPTURAS=true`.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:colportores_mobile/features/auth/domain/entities/motivo_expiracion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/aviso_sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart'
    show sinFallos791, sinPalabrasPartidas791, sinTextoCortado791;
import '../helpers/qa_terminar_el_borrado_806_arnes.dart';

const _verHallazgos = bool.fromEnvironment('QA_HALLAZGOS');

Finder _regionViva(Finder texto) => find.ancestor(
  of: texto,
  matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
);

bool _habilitado(WidgetTester tester, String clave) =>
    tester.widget<FilledButton>(k806(clave)).onPressed != null;

void main() {
  group('cada estado cabe en pantalla (360×640 y 412×915, 1,0× y 2,0×)', () {
    for (final e in Est806.values) {
      for (final tamano in [chico806, grande806]) {
        for (final escala in [1.0, 2.0]) {
          testWidgets('${e.name} a ${sufijo806(tamano, escala)}', (tester) async {
            final m = await llegarA806(tester, e, tamano: tamano, escala: escala);

            sinFallos791(tester);
            sinTextoCortado791(tester);
            sinPalabrasPartidas791(tester);
            await capturar806(tester, '${e.name}_${sufijo806(tamano, escala)}');
            // Lo que se puede hacer está a mano (alcanzable con scroll).
            final accion = switch (e) {
              Est806.inicio || Est806.inicioConDrive => 'terminar_borrado_boton',
              Est806.error => 'borrar_datos_reintentar',
              Est806.fallaDrive || Est806.fallaDriveSinConexion => 'borrar_datos_drive_reintentar',
              Est806.borrando => 'borrar_datos_no_cierres',
            };
            await tester.scrollUntilVisible(
              k806(accion),
              200,
              scrollable: find.byType(Scrollable).first,
              maxScrolls: 50,
            );
            expect(k806(accion), findsOneWidget);
            await liberar806(tester, m);
          });
        }
      }
    }
  });

  group('guías de accesibilidad (toque, etiqueta e iOS)', () {
    for (final e in Est806.values) {
      for (final tamano in [chico806, grande806]) {
        testWidgets('${e.name} a ${sufijo806(tamano, 1)}', (tester) async {
          final handle = tester.ensureSemantics();
          final m = await llegarA806(tester, e, tamano: tamano);

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          await liberar806(tester, m);
          handle.dispose();
        });
      }
    }
  });

  group('los avisos se anuncian', () {
    testWidgets('el error al terminar anuncia su título y deja «Reintentar» a mano', (
      tester,
    ) async {
      await llegarA806(tester, Est806.error);

      expect(_regionViva(find.text('No pudimos eliminar tu cuenta')), findsWidgets);
      expect(find.textContaining('Reintentá.'), findsOneWidget);
      expect(k806('borrar_datos_reintentar'), findsOneWidget);
    });

    // skip: QA #806 — la falla de Drive (artboard 19·A07) no es región viva: el lector no anuncia que
    // el borrado terminó con un backup sin borrar.
    testWidgets('la falla de Drive anuncia su título (el progreso anterior sí lo hacía)', (
      tester,
    ) async {
      await llegarA806(tester, Est806.fallaDrive);

      expect(_regionViva(find.text('Cuenta dada de baja y teléfono borrado')), findsWidgets);
    }, skip: !_verHallazgos);

    testWidgets('el progreso anuncia su título', (tester) async {
      final m = await llegarA806(tester, Est806.borrando);

      expect(_regionViva(find.text('Eliminando tu cuenta')), findsWidgets);
      await liberar806(tester, m);
    });

    // skip: QA #806 — el título «No pudimos eliminar tu cuenta» (se lee solo, es la región viva) dice lo
    // contrario del mensaje: la baja ya salió.
    testWidgets(
      'el título del error no contradice al mensaje: la cuenta ya está dada de baja',
      (tester) async {
        await llegarA806(tester, Est806.error);

        expect(
          find.text('No pudimos eliminar tu cuenta'),
          findsNothing,
          reason:
              'el lector anuncia solo el título y la baja ya salió: dice lo contrario de la verdad',
        );
      },
      skip: !_verHallazgos,
    );
  });

  group('acciones superpuestas', () {
    testWidgets('doble toque en «Reintentar» del error: un solo borrado más', (tester) async {
      final m = await llegarA806(tester, Est806.error);
      m.datos.demora = Completer<void>();
      expect(m.datos.borradosConDrive, hasLength(1));

      await tester.ensureVisible(k806('borrar_datos_reintentar'));
      await tester.pump();
      await tester.tap(k806('borrar_datos_reintentar'));
      // Sin cuadro de por medio: el segundo toque cae sobre el mismo botón.
      await tester.tap(k806('borrar_datos_reintentar'));
      await tester.pump();

      expect(m.datos.borradosConDrive, hasLength(2));
      await liberar806(tester, m);
      expect(m.datos.borradosConDrive, hasLength(2));
    });

    testWidgets('doble toque en «Reintentar» de Drive: un solo borrado más', (tester) async {
      final m = await llegarA806(tester, Est806.fallaDrive);
      m.datos.demora = Completer<void>();

      await tester.ensureVisible(k806('borrar_datos_drive_reintentar'));
      await tester.pump();
      await tester.tap(k806('borrar_datos_drive_reintentar'));
      await tester.tap(k806('borrar_datos_drive_reintentar'));
      await tester.pump();

      expect(m.datos.borradosConDrive, hasLength(2));
      await liberar806(tester, m);
    });

    testWidgets('«Ir al login» y «Reintentar» de Drive a la vez: no se pisan', (tester) async {
      final m = await llegarA806(tester, Est806.fallaDrive);
      m.datos.demora = Completer<void>();

      await tester.ensureVisible(k806('borrar_datos_drive_reintentar'));
      await tester.pump();
      await tester.tap(k806('borrar_datos_drive_reintentar'));
      await tester.tap(k806('borrar_datos_ir_al_login'));
      await tester.pump();
      await liberar806(tester, m);

      // Termine como termine, la pantalla no queda trabada: o el login o un botón habilitado.
      final enLogin = k806('login_enviar').evaluate().isNotEmpty;
      final conSalida =
          k806('borrar_datos_drive_reintentar').evaluate().isNotEmpty ||
          k806('borrar_datos_reintentar').evaluate().isNotEmpty;
      expect(enLogin || conSalida, isTrue);
      expect(k806('borrar_datos_borrando'), findsNothing);
    });
  });

  group('fallas repetidas y reentradas', () {
    testWidgets('si «Reintentar» también falla, el botón vuelve a habilitarse y la marca sigue', (
      tester,
    ) async {
      final m = await llegarA806(tester, Est806.error);
      m.datos.respuestas
        ..clear()
        ..add(const Left(FailureInesperado()));

      for (var i = 0; i < 3; i++) {
        await tocar806(tester, 'borrar_datos_reintentar');
        expect(k806('borrar_datos_error'), findsOneWidget);
        expect(_habilitado(tester, 'borrar_datos_reintentar'), isTrue);
        expect(k806('borrar_datos_borrando'), findsNothing);
      }
      expect(m.marcas.ultimaConocida, const BorradoPorTerminar(incluirBackupDrive: false));
      expect(m.datos.reintentos, everyElement(isTrue));
    });

    testWidgets('error → reintentar con Drive → falla de Drive → reintentar → login', (
      tester,
    ) async {
      final m = Mundo806(marca: const BorradoPorTerminar(incluirBackupDrive: true));
      m.datos.respuestas
        ..clear()
        ..addAll([
          const Left(FailureInesperado()),
          const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado),
          const Right(ResultadoBorradoDatosLocales.completo),
        ]);
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');
      expect(k806('borrar_datos_error'), findsOneWidget);
      await tocar806(tester, 'borrar_datos_reintentar');
      expect(k806('borrar_datos_falla_drive'), findsOneWidget);
      await tocar806(tester, 'borrar_datos_drive_reintentar');

      expect(k806('login_enviar'), findsOneWidget);
      expect(m.datos.borradosConDrive, [true, true, true]);
      expect(m.marcas.ultimaConocida, isNull);
    });

    testWidgets('cerrar la app con la falla de Drive en pantalla: lo local ya está borrado y abre '
        'en el login', (tester) async {
      final m = await llegarA806(tester, Est806.fallaDrive);
      expect(m.marcas.ultimaConocida, isNull, reason: 'lo local ya se borró y la sesión se cerró');

      await reabrir806(tester, m);

      expect(k806('login_enviar'), findsOneWidget);
      expect(k806('terminar_borrado_titulo'), findsNothing);
    });

    testWidgets(
      'con Drive pedido y sin conexión: dice que no se pudo borrar el backup y deja reintentar',
      (tester) async {
        await llegarA806(tester, Est806.fallaDriveSinConexion);

        expect(k806('borrar_datos_falla_drive'), findsOneWidget);
        expect(
          find.text('No pudimos borrar el backup remoto; intentalo más tarde desde Drive.'),
          findsOneWidget,
        );
        expect(_habilitado(tester, 'borrar_datos_drive_reintentar'), isTrue);
      },
    );

    testWidgets('«Terminar el borrado» no pide contraseña, frase ni casillas (HU-AUTH-013)', (
      tester,
    ) async {
      await llegarA806(tester, Est806.inicioConDrive);

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(_habilitado(tester, 'terminar_borrado_boton'), isTrue);
    });
  });

  group('la sesión que el borrado dejó sin cerrar', () {
    const marca = BorradoPorTerminar(incluirBackupDrive: false);

    testWidgets('sin conexión y con la sesión guardada: igual abre en «Terminar el borrado» y '
        'termina en el login', (tester) async {
      final m = Mundo806(marca: marca);
      final local = await montarConSesion806(tester, m);

      expect(k806('terminar_borrado_titulo'), findsOneWidget);
      await tocar806(tester, 'terminar_borrado_boton');

      expect(local.sesion, isNull, reason: 'terminar cierra la sesión guardada');
      expect(m.marcas.ultimaConocida, isNull);
      expect(k806('login_enviar'), findsOneWidget);
    });

    testWidgets(
      'si el servidor avisa que la sesión se revocó mientras está «Terminar el borrado», al terminar '
      'el login no habla de «sesión vencida» a quien eliminó su cuenta',
      (tester) async {
        final m = Mundo806(marca: marca);
        await montar806(tester, m);
        expect(k806('terminar_borrado_titulo'), findsOneWidget);

        // La baja revocó las sesiones: el cliente de Supabase se entera al renovar y lo avisa.
        m.remote.simularExpiracion(MotivoExpiracion.revocada);
        await tester.pumpAndSettle();
        await tocar806(tester, 'terminar_borrado_boton');

        expect(k806('login_enviar'), findsOneWidget);
        expect(
          m.container.read(avisoSesionProvider),
          isNull,
          reason: 'el aviso de sesión revocada no corresponde: la persona dio de baja su cuenta',
        );
      },
    );

    testWidgets('el estado de la sesión no cambia la pantalla mientras se borra', (tester) async {
      final m = Mundo806(marca: marca)..datos.demora = Completer<void>();
      await montarConSesion806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton', asentar: false);
      expect(k806('borrar_datos_borrando'), findsOneWidget);
      expect(m.container.read(sesionProvider).value, anyOf(isNull, isNotNull));

      await liberar806(tester, m);
      expect(k806('login_enviar'), findsOneWidget);
    });
  });

  group('privacidad', () {
    test('la marca no lleva datos personales en su texto', () {
      const marca = BorradoPorTerminar(incluirBackupDrive: true);

      expect(marca.toString(), isNot(contains('@')));
      expect(marca.toString().length, lessThan(80));
    });
  });
}
