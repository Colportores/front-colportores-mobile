// «Terminar el borrado» (HU-AUTH-013, seguimiento #806; P2 de #791, decisión del agente de decisiones,
// 01/12: nunca un callejón sin salida). El servidor ya dio de baja la cuenta y la app se cerró antes
// de borrar el teléfono: con la marca «baja confirmada» en el almacén seguro, al abrir la app se ve
// directamente «Terminar el borrado», que no pide conexión, sesión ni contraseña. El canvas del
// pedido E1 todavía no llegó a `main`: los textos son una propuesta (se reemplazan con el diseño).
//
// Un test por escenario y por caso límite: doble toque, falla a mitad (el botón vuelve a habilitarse),
// cerrar y abrir la app otra vez, atrás mientras borra, con y sin Drive.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/aviso_sesion_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart'
    show sinFallos791, sinPalabrasPartidas791, sinTextoCortado791;
import '../helpers/terminar_el_borrado_806_arnes.dart';

const _sinDrive = BorradoPorTerminar(incluirBackupDrive: false);
const _conDrive = BorradoPorTerminar(incluirBackupDrive: true);

void main() {
  group('al abrir la app con la baja ya confirmada', () {
    testWidgets('dado que quedó la marca y no hay sesión, cuando abro la app, entonces veo '
        '«Terminar el borrado» y no el login', (tester) async {
      final m = Mundo806(marca: _sinDrive);

      await montar806(tester, m);

      expect(k806('terminar_borrado_titulo'), findsOneWidget);
      expect(find.text('Terminar el borrado'), findsNWidgets(2), reason: 'el título y el botón');
      expect(find.textContaining('Tu cuenta ya está dada de baja'), findsOneWidget);
      expect(k806('login_enviar'), findsNothing);
      expect(m.datos.borradosConDrive, isEmpty, reason: 'no empieza solo: la persona lo pide');
    });

    testWidgets('no pide contraseña ni la frase: la baja ya salió y la cuenta ya no entra', (
      tester,
    ) async {
      await montar806(tester, Mundo806(marca: _sinDrive));

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('sin la marca, la app abre como siempre: el login', (tester) async {
      await montar806(tester, Mundo806());

      expect(k806('login_enviar'), findsOneWidget);
      expect(k806('terminar_borrado_titulo'), findsNothing);
    });

    testWidgets('si la persona había pedido borrar Drive, la pantalla lo dice (y que hace falta '
        'conexión para eso)', (tester) async {
      await montar806(tester, Mundo806(marca: _conDrive));

      expect(k806('terminar_borrado_drive'), findsOneWidget);
      expect(find.textContaining('hace falta conexión'), findsOneWidget);
    });

    testWidgets('sin Drive no habla de Drive', (tester) async {
      await montar806(tester, Mundo806(marca: _sinDrive));

      expect(k806('terminar_borrado_drive'), findsNothing);
    });
  });

  group('«Terminar el borrado»', () {
    testWidgets('dado que no hay conexión, cuando toco el botón, entonces borra el teléfono sin '
        'volver a pedir la baja, ni contar, y vuelve al login con la marca borrada', (
      tester,
    ) async {
      final m = Mundo806(marca: _sinDrive);
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(m.datos.borradosConDrive, [false]);
      expect(m.datos.reintentos, [true], reason: 'es el reintento: no cuenta pendientes');
      expect(m.datos.llamadasResumen, 0);
      expect(m.baja.pedidos, isEmpty, reason: 'la baja ya salió: no se vuelve a pedir');
      expect(m.marcas.ultimaConocida, isNull, reason: 'terminó: la marca ya no hace falta');
      expect(k806('login_enviar'), findsOneWidget);
      expect(k806('terminar_borrado_titulo'), findsNothing);
      expect(m.container.read(sesionProvider).value, isNull);
    });

    testWidgets('con Drive pedido, el borrado lo incluye', (tester) async {
      final m = Mundo806(marca: _conDrive);
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(m.datos.borradosConDrive, [true]);
      expect(k806('login_enviar'), findsOneWidget);
    });

    testWidgets('mientras borra muestra los pasos y «No cierres la app.»', (tester) async {
      final m = Mundo806(marca: _sinDrive)..datos.demora = Completer<void>();
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton', asentar: false);

      expect(k806('borrar_datos_borrando'), findsOneWidget);
      expect(find.text('Dando de baja tu cuenta, hecho'), findsNothing);
      expect(
        find.bySemanticsLabel('Borrando los datos de este teléfono, en curso'),
        findsOneWidget,
      );
      expect(k806('borrar_datos_no_cierres'), findsOneWidget);
      expect(k806('terminar_borrado_boton'), findsNothing);

      await liberar806(tester, m);
    });

    testWidgets('doble toque: el borrado sale una sola vez', (tester) async {
      final m = Mundo806(marca: _sinDrive)..datos.demora = Completer<void>();
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton', asentar: false);
      // El botón ya no está: un segundo toque no tiene a dónde caer.
      expect(k806('terminar_borrado_boton'), findsNothing);
      await liberar806(tester, m);

      expect(m.datos.borradosConDrive, hasLength(1));
    });

    testWidgets('atrás del sistema mientras borra: no sale ni deja el borrado sin nadie que lo '
        'muestre', (tester) async {
      final m = Mundo806(marca: _sinDrive)..datos.demora = Completer<void>();
      await montar806(tester, m);
      await tocar806(tester, 'terminar_borrado_boton', asentar: false);

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(k806('borrar_datos_borrando'), findsOneWidget);

      await liberar806(tester, m);
    });
  });

  group('cuando el borrado falla a mitad', () {
    testWidgets('dice que la cuenta ya está de baja, deja «Reintentar» habilitado y la marca '
        'puesta', (tester) async {
      final m = Mundo806(marca: _sinDrive)
        ..datos.respuestas.insert(0, const Left(FailureInesperado()));
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(k806('borrar_datos_error'), findsOneWidget);
      expect(
        find.text(
          'Tu cuenta ya está dada de baja, pero no pudimos terminar de borrar los datos de este '
          'teléfono. Reintentá.',
        ),
        findsOneWidget,
      );
      expect(k806('borrar_datos_borrando'), findsNothing, reason: 'nada de «borrando» trabado');
      final reintentar = tester.widget<FilledButton>(k806('borrar_datos_reintentar'));
      expect(reintentar.onPressed, isNotNull);
      expect(
        k806('borrar_datos_volver_configuracion'),
        findsNothing,
        reason: 'no hay a dónde volver',
      );
      expect(m.marcas.ultimaConocida, _sinDrive, reason: 'falta terminar: sigue la marca');
    });

    testWidgets('«Reintentar» termina el borrado y vuelve al login', (tester) async {
      final m = Mundo806(marca: _sinDrive)
        ..datos.respuestas.insert(0, const Left(FailureInesperado()));
      await montar806(tester, m);
      await tocar806(tester, 'terminar_borrado_boton');

      await tocar806(tester, 'borrar_datos_reintentar');

      expect(m.datos.reintentos, [true, true]);
      expect(m.marcas.ultimaConocida, isNull);
      expect(k806('login_enviar'), findsOneWidget);
    });

    testWidgets('si el borrado lanza (el dominio no debería), la pantalla no queda en «borrando»', (
      tester,
    ) async {
      final m = Mundo806(marca: _sinDrive)..datos.lanzar = StateError('se cayó');
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(k806('borrar_datos_error'), findsOneWidget);
      expect(tester.widget<FilledButton>(k806('borrar_datos_reintentar')).onPressed, isNotNull);
      expect(m.marcas.ultimaConocida, _sinDrive);
    });

    testWidgets('si la sesión guardada no se puede cerrar, tampoco se da por terminado', (
      tester,
    ) async {
      final m = Mundo806(marca: _sinDrive)..local.fallarAlBorrar = true;
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(k806('borrar_datos_error'), findsOneWidget);
      expect(m.marcas.ultimaConocida, _sinDrive, reason: 'la marca se borra solo al final');
    });
  });

  group('cerrar la app y abrirla de nuevo', () {
    testWidgets(
      'si se cortó entre la baja y el borrado, la marca sigue: abre otra vez en «Terminar '
      'el borrado»',
      (tester) async {
        final m = Mundo806(marca: _conDrive)..datos.demora = Completer<void>();
        await montar806(tester, m);
        await tocar806(tester, 'terminar_borrado_boton', asentar: false);
        // El proceso muere con el borrado en vuelo: no llega a borrar la marca.
        expect(m.marcas.ultimaConocida, _conDrive);

        m.datos.demora = null;
        await reabrir806(tester, m);

        expect(k806('terminar_borrado_titulo'), findsOneWidget);
        expect(k806('terminar_borrado_drive'), findsOneWidget, reason: 'recuerda lo que se eligió');
        await tocar806(tester, 'terminar_borrado_boton');
        expect(k806('login_enviar'), findsOneWidget);
      },
    );

    testWidgets('después de terminar, abrir la app otra vez muestra el login', (tester) async {
      final m = Mundo806(marca: _sinDrive);
      await montar806(tester, m);
      await tocar806(tester, 'terminar_borrado_boton');

      await reabrir806(tester, m);

      expect(k806('login_enviar'), findsOneWidget);
      expect(k806('terminar_borrado_titulo'), findsNothing);
    });

    testWidgets('después de fallar, abrir la app otra vez ofrece terminar de nuevo', (
      tester,
    ) async {
      final m = Mundo806(marca: _sinDrive)
        ..datos.respuestas.insert(0, const Left(FailureInesperado()));
      await montar806(tester, m);
      await tocar806(tester, 'terminar_borrado_boton');

      await reabrir806(tester, m);

      expect(k806('terminar_borrado_titulo'), findsOneWidget);
      await tocar806(tester, 'terminar_borrado_boton');
      expect(k806('login_enviar'), findsOneWidget);
    });
  });

  group('cuando Drive no se pudo borrar', () {
    testWidgets('lo local ya se borró: avisa, deja reintentar Drive y va al login con el aviso', (
      tester,
    ) async {
      final m = Mundo806(marca: _conDrive)
        ..datos.respuestas.insert(
          0,
          const Right(ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion),
        );
      await montar806(tester, m);

      await tocar806(tester, 'terminar_borrado_boton');

      expect(k806('borrar_datos_falla_drive'), findsOneWidget);
      expect(find.textContaining('No pudimos borrar el backup remoto'), findsOneWidget);
      expect(k806('terminar_borrado_titulo'), findsNothing);

      await tocar806(tester, 'borrar_datos_ir_al_login');

      expect(k806('login_enviar'), findsOneWidget);
      expect(m.container.read(avisoSesionProvider), isA<FailureBackupDriveNoBorrado>());
    });

    testWidgets('«Reintentar» vuelve a pedir el borrado del backup y, si sale, va al login', (
      tester,
    ) async {
      final m = Mundo806(
        marca: _conDrive,
      )..datos.respuestas.insert(0, const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado));
      await montar806(tester, m);
      await tocar806(tester, 'terminar_borrado_boton');

      await tocar806(tester, 'borrar_datos_drive_reintentar');

      expect(m.datos.borradosConDrive, [true, true]);
      expect(m.marcas.ultimaConocida, isNull);
      expect(k806('login_enviar'), findsOneWidget);
    });
  });

  group('accesibilidad', () {
    testWidgets('el título es un encabezado y el botón es del tamaño de un toque', (tester) async {
      final handle = tester.ensureSemantics();
      await montar806(tester, Mundo806(marca: _sinDrive));

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester.getSemantics(k806('terminar_borrado_titulo')).flagsCollection.isHeader, isTrue);
      handle.dispose();
    });
  });

  group('datos límite: texto al 200 % en un teléfono chico (320×568)', () {
    const chico = Size(320, 568);

    testWidgets('la explicación y el botón se leen enteros y el botón se alcanza', (tester) async {
      await montar806(tester, Mundo806(marca: _conDrive), tamano: chico, escala: 2);

      sinFallos791(tester);
      sinTextoCortado791(tester);
      sinPalabrasPartidas791(tester);
      await tester.scrollUntilVisible(
        k806('terminar_borrado_boton'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.getSize(k806('terminar_borrado_boton')).height, greaterThanOrEqualTo(52));
    });

    testWidgets('el progreso no se desborda', (tester) async {
      final m = Mundo806(marca: _sinDrive)..datos.demora = Completer<void>();
      await montar806(tester, m, tamano: chico, escala: 2);

      await tocar806(tester, 'terminar_borrado_boton', asentar: false);

      sinFallos791(tester);
      sinTextoCortado791(tester);
      await liberar806(tester, m);
    });

    testWidgets('el error y «Reintentar» se leen enteros', (tester) async {
      final m = Mundo806(marca: _sinDrive)
        ..datos.respuestas.insert(0, const Left(FailureInesperado()));
      await montar806(tester, m, tamano: chico, escala: 2);

      await tocar806(tester, 'terminar_borrado_boton');

      sinFallos791(tester);
      sinTextoCortado791(tester);
      sinPalabrasPartidas791(tester);
      await tester.scrollUntilVisible(
        k806('borrar_datos_reintentar'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    });

    testWidgets('la falla de Drive se lee entera', (tester) async {
      final m = Mundo806(
        marca: _conDrive,
      )..datos.respuestas.insert(0, const Right(ResultadoBorradoDatosLocales.backupDriveNoBorrado));
      await montar806(tester, m, tamano: chico, escala: 2);

      await tocar806(tester, 'terminar_borrado_boton');

      sinFallos791(tester);
      sinTextoCortado791(tester);
      sinPalabrasPartidas791(tester);
    });
  });
}
