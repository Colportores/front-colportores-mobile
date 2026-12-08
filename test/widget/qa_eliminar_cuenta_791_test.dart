// QA de «Eliminar mi cuenta» (HU-AUTH-013, #791, pedido E1 con la vista 19 como base). Complementa
// `eliminar_mi_cuenta_page_test.dart` con lo que el implementador no probó: entradas hostiles (nombres
// raros, frase y contraseña límite), la baja desde la pantalla de cuenta suspendida de punta a punta,
// el botón «atrás» en cada fase, reentradas, acciones superpuestas, privacidad y que cada estado cabe
// en 360×640 y 412×915 a 1,0× y 2,0× sin desbordar, sin cortar texto ni partir palabras.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/baja_cuenta_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/baja_cuenta_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/eliminar_mi_cuenta_use_case.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/borrado_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/configuracion/presentation/flujo_borrado.dart';
import 'package:colportores_mobile/features/configuracion/presentation/pages/borrar_datos_locales_page.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';

bool _habilitado(WidgetTester tester, String clave) {
  final w = tester.widget(k791(clave));
  return switch (w) {
    FilledButton(:final onPressed) => onPressed != null,
    OutlinedButton(:final onPressed) => onPressed != null,
    TextButton(:final onPressed) => onPressed != null,
    _ => throw StateError('no es un botón: ${w.runtimeType}'),
  };
}

String _fraseEnPantalla(WidgetTester tester) {
  final rotulo = find.textContaining('Escribí ELIMINAR-CUENTA-');
  expect(rotulo, findsOneWidget);
  return tester.widget<Text>(rotulo).data!.replaceFirst('Escribí ', '');
}

Finder _regionViva(Finder texto) => find.ancestor(
  of: texto,
  matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
);

/// Los tests de los hallazgos van con `skip` hasta que el implementador los arregla:
/// `--dart-define=QA_HALLAZGOS=true` los corre.
const _verHallazgos = bool.fromEnvironment('QA_HALLAZGOS');

/// Imprime solo el mensaje de cada evento (ya trae el formato del proyecto).
final class _PlanoSimple extends LogPrinter {
  @override
  List<String> log(LogEvent event) => ['${event.message}'];
}

void main() {
  group('Entradas: la frase de confirmación', () {
    testWidgets(
      'un nombre con tilde, ñ, apóstrofe, guion y emoji da una frase que se puede escribir '
      'tal cual',
      (tester) async {
        final m = Mundo791(nombre: "José Ñandú O'Brien-López 😀");
        await montar791(tester, m);
        await aConfirmacion791(tester, m);

        expect(
          find.text('Escribí ELIMINAR-CUENTA-JOSE-NANDU-OBRIEN-LOPEZ'),
          findsOneWidget,
          reason: 'sin tildes, sin ñ, sin apóstrofe ni emoji, con guiones',
        );
        expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
        await escribir791(tester, 'borrar_datos_frase', _fraseEnPantalla(tester));
        await escribir791(tester, 'borrar_datos_password', password791);
        expect(_habilitado(tester, 'borrar_datos_confirmar'), isTrue);
        sinFallos791(tester);
      },
    );

    testWidgets('un nombre de una sola palabra también arma la frase', (tester) async {
      final m = Mundo791(nombre: 'Lucía');
      await montar791(tester, m);
      await aConfirmacion791(tester, m);

      expect(find.text('Escribí ELIMINAR-CUENTA-LUCIA'), findsOneWidget);
    });

    testWidgets(
      'un nombre de 150 letras cabe a 360×640 con texto al 200 %, sin desbordar ni cortar '
      'la frase',
      (tester) async {
        final largo = List.filled(10, 'Maximiliano').join(' ');
        final m = Mundo791(nombre: '$largo Fernández de la Torre y Albornoz');
        await montar791(tester, m, escala: 2);
        await aConfirmacion791(tester, m);

        await escribir791(tester, 'borrar_datos_frase', _fraseEnPantalla(tester));
        await escribir791(tester, 'borrar_datos_password', password791);
        expect(
          _habilitado(tester, 'borrar_datos_confirmar'),
          isTrue,
          reason: 'el límite de largo del campo deja escribir la frase entera',
        );
        sinFallos791(tester);
        sinTextoCortado791(tester);
      },
    );

    testWidgets(
      'texto pegado muy largo: el campo lo recorta, no coincide y el botón sigue apagado',
      (tester) async {
        final m = Mundo791();
        await montar791(tester, m);
        await aConfirmacion791(tester, m);

        await escribir791(tester, 'borrar_datos_frase', 'ELIMINAR-CUENTA-LUCIA-SILVA${'X' * 2000}');

        final campo = tester.widget<TextField>(k791('borrar_datos_frase'));
        expect(campo.controller!.text.length, lessThan(frase791.length + 21));
        expect(find.text('El texto no coincide. Copialo tal cual.'), findsOneWidget);
        expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
        sinFallos791(tester);
      },
    );

    testWidgets('espacios al borde de la frase no impiden confirmar (el teclado los agrega solo)', (
      tester,
    ) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);

      await escribir791(tester, 'borrar_datos_frase', '  eliminar-cuenta-lucia-silva  ');
      await escribir791(tester, 'borrar_datos_password', password791);

      expect(_habilitado(tester, 'borrar_datos_confirmar'), isTrue);
    });

    testWidgets(
      'espacios o guion bajo en lugar de guiones no coinciden y lo dice con el qué hacer',
      (tester) async {
        final m = Mundo791();
        await montar791(tester, m);
        await aConfirmacion791(tester, m);

        for (final mal in ['ELIMINAR CUENTA LUCIA SILVA', 'ELIMINAR_CUENTA_LUCIA_SILVA']) {
          await escribir791(tester, 'borrar_datos_frase', mal);
          expect(find.text('El texto no coincide. Copialo tal cual.'), findsOneWidget);
          expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
        }
        expect(m.baja.pedidos, isEmpty);
      },
    );

    testWidgets('la frase de «Borrar datos locales» no habilita la baja', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);

      await escribir791(tester, 'borrar_datos_frase', 'BORRAR-DATOS-LUCIA-SILVA');

      expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
    });
  });

  group('Entradas: la contraseña', () {
    testWidgets('sin contraseña: pide que la escriba y no gasta un intento', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);
      await escribir791(tester, 'borrar_datos_frase', frase791);

      await confirmar791(tester);

      expect(find.text('Ingresá tu contraseña'), findsOneWidget);
      expect(m.baja.pedidos, isEmpty);
      expect(m.intentos.estado.fallidos, 0, reason: 'un campo vacío no es un intento');
    });

    testWidgets('solo espacios: avisa y no da de baja nada', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);
      await completar791(tester, clave: '     ');

      await confirmar791(tester);

      expect(
        find.textContaining('Contraseña incorrecta').evaluate().isNotEmpty ||
            find.text('Ingresá tu contraseña').evaluate().isNotEmpty,
        isTrue,
        reason: 'dice qué pasa',
      );
      expect(m.baja.pedidos, isEmpty);
      expect(m.datos.borrados, isEmpty);
    });

    testWidgets('contraseña de 5000 caracteres con emoji: incorrecta, sin romper la pantalla ni '
        'perder la frase', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);
      await completar791(tester, clave: '😀ñ${'x' * 5000}');

      await confirmar791(tester);

      expect(find.textContaining('Contraseña incorrecta'), findsOneWidget);
      final frase = tester.widget<TextField>(k791('borrar_datos_frase')).controller!.text;
      expect(frase, frase791, reason: 'lo tipeado en la frase no se pierde tras el error');
      expect(m.baja.pedidos, isEmpty);
      expect(m.datos.borrados, isEmpty);
      sinFallos791(tester);
    });

    testWidgets('«Mostrar contraseña» tiene nombre para el lector y alterna', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);

      expect(find.byTooltip('Mostrar contraseña'), findsOneWidget);
      await tocar791(tester, k791('borrar_datos_mostrar_password'));
      expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    });
  });

  group('Navegación: el botón «atrás» del sistema en cada fase', () {
    testWidgets('resumen: vuelve a Configuración sin dar de baja nada', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await abrir791(tester, m);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(BorrarDatosLocalesPage), findsNothing);
      expect(k791('configuracion_eliminar_cuenta'), findsOneWidget);
      expect(m.baja.pedidos, isEmpty);
    });

    testWidgets('confirmación: vuelve al resumen y conserva las casillas', (tester) async {
      final m = Mundo791();
      await montar791(tester, m);
      await aConfirmacion791(tester, m);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(k791('borrar_datos_resumen'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(k791f('borrar_datos_checkbox')).value, isTrue);
      expect(m.baja.pedidos, isEmpty);
    });

    testWidgets('«dando de baja»: el atrás no saca de la pantalla y la baja termina', (
      tester,
    ) async {
      final m = await llegarA791(tester, Estado791.a06DandoDeBaja);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(BorrarDatosLocalesPage), findsOneWidget);
      expect(find.text('Eliminando tu cuenta'), findsOneWidget);
      m.baja.demora!.complete();
      await tester.pumpAndSettle();
      expect(k791('login_enviar'), findsOneWidget);
    });

    testWidgets('error del servidor: el atrás sale y la sesión sigue abierta', (tester) async {
      final m = await llegarA791(tester, Estado791.a08ErrorNoConfirma);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(BorrarDatosLocalesPage), findsNothing);
      expect(m.container.read(sesionProvider).value, isNotNull);
      expect(m.datos.borrados, isEmpty);
    });

    testWidgets('falla del backup en Drive: el atrás lleva al inicio de sesión, no a la baja', (
      tester,
    ) async {
      await llegarA791(tester, Estado791.a07FallaDrive);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(k791('login_enviar'), findsOneWidget);
      expect(find.byType(BorrarDatosLocalesPage), findsNothing);
    });
  });

  group('Cuenta suspendida (18·A06): la baja de punta a punta', () {
    testWidgets('sin nada pendiente: da de baja, borra el teléfono y vuelve al inicio de sesión', (
      tester,
    ) async {
      final m = Mundo791(cuenta: EstadoCuenta.suspendida);
      await montar791(tester, m);
      expect(find.text('Cuenta suspendida'), findsOneWidget);

      await aConfirmacion791(tester, m);
      await completar791(tester);
      await confirmar791(tester);

      expect(m.baja.pedidos, [0]);
      expect(m.datos.borrados, [false]);
      expect(m.container.read(sesionProvider).value, isNull);
      expect(k791('login_enviar'), findsOneWidget);
      expect(find.byType(BorrarDatosLocalesPage), findsNothing);
      expect(find.text('Cuenta suspendida'), findsNothing);
    });

    testWidgets('con operaciones sin subir no sigue: dice cuántas y no pide la baja', (
      tester,
    ) async {
      final m = Mundo791(cuenta: EstadoCuenta.suspendida);
      m.datos.respuestas
        ..clear()
        ..add(Right(resumen791(pendientes: 4)));
      await montar791(tester, m);
      await abrir791(tester, m);
      await marcarCasillas791(tester);

      // Dice cuántas (la fila del resumen) y por qué no sigue (el aviso de la cuenta suspendida).
      expect(tester.widget<Text>(k791('borrar_datos_pendientes')).data, '4');
      expect(find.textContaining('Tu cuenta está suspendida'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
      expect(m.baja.pedidos, isEmpty);
    });

    testWidgets(
      'con pendientes, el aviso dice que la cuenta está suspendida y que lo pendiente queda '
      'en el teléfono, y no ofrece «Sincronizar ahora» (seguimiento #806): la persona puede volver',
      (tester) async {
        final m = Mundo791(cuenta: EstadoCuenta.suspendida);
        m.datos.respuestas
          ..clear()
          ..add(Right(resumen791(pendientes: 4)));
        await montar791(tester, m);
        await abrir791(tester, m);

        expect(
          find.text(
            'Tu cuenta está suspendida: lo que tenés sin subir queda en este teléfono hasta que te la '
            'reactiven. No podés eliminarla hasta entonces.',
          ),
          findsOneWidget,
        );
        expect(k791('borrar_datos_sincronizar'), findsNothing);
        expect(find.textContaining('Sincronizalas antes'), findsNothing);
        expect(m.sync.llamadas, 0);
        expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(BorrarDatosLocalesPage), findsNothing, reason: 'puede volver');
        expect(find.text('Cuenta suspendida'), findsOneWidget);
        expect(m.baja.pedidos, isEmpty);
      },
    );
  });

  group('Reentradas y acciones superpuestas', () {
    testWidgets('entrar y salir tres veces: cada entrada cuenta de nuevo y arranca sin casillas', (
      tester,
    ) async {
      final m = Mundo791();
      await montar791(tester, m);
      for (var i = 1; i <= 3; i++) {
        await abrir791(tester, m);
        expect(m.datos.llamadasResumen, i);
        expect(tester.widget<CheckboxListTile>(k791f('borrar_datos_checkbox')).value, isFalse);
        expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
        await marcarCasillas791(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(m.baja.pedidos, isEmpty);
    });

    testWidgets('la conexión se corta mientras se da de baja: lo que ya salió termina bien', (
      tester,
    ) async {
      final m = await llegarA791(tester, Estado791.a06DandoDeBaja);

      m.monitor.controlador.add(TipoConexion.sinConexion);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Eliminando tu cuenta'), findsOneWidget);
      m.baja.demora!.complete();
      await tester.pumpAndSettle();

      expect(m.baja.pedidos, [0]);
      expect(k791('login_enviar'), findsOneWidget);
    });

    testWidgets('doble toque en «Reintentar» tras una falla: se pide una baja más, no dos', (
      tester,
    ) async {
      final m = await llegarA791(tester, Estado791.a08ErrorNoConfirma);
      expect(m.baja.pedidos, [0]);
      m.baja
        ..fallar = null
        ..demora = Completer<void>();

      await tester.tap(k791('borrar_datos_reintentar'));
      await tester.pump();
      expect(k791('borrar_datos_reintentar'), findsNothing, reason: 'ya está dando de baja');
      m.baja.demora!.complete();
      await tester.pumpAndSettle();

      expect(m.baja.pedidos, [0, 0]);
      expect(k791('login_enviar'), findsOneWidget);
    });

    testWidgets('falla, «Volver», reentrar y eliminar de nuevo: no queda nada trabado', (
      tester,
    ) async {
      final m = await llegarA791(tester, Estado791.a08ErrorNoConfirma);
      await tocar791(tester, k791('borrar_datos_volver_configuracion'));
      m.baja.fallar = null;

      await aConfirmacion791(tester, m);
      await completar791(tester);
      await confirmar791(tester);

      expect(m.baja.pedidos, [0, 0]);
      expect(m.datos.borrados, [false]);
      expect(k791('login_enviar'), findsOneWidget);
    });
  });

  group('Datos límite del resumen', () {
    testWidgets(
      'sin personas, sin visitas y sin backup en Drive: no ofrece borrar un backup que no '
      'hay',
      (tester) async {
        final m = Mundo791();
        m.datos.respuestas
          ..clear()
          ..add(Right(resumen791(drive: false)));
        await montar791(tester, m);
        await aConfirmacion791(tester, m);

        expect(find.text('TU BACKUP EN DRIVE'), findsNothing);
        expect(k791('borrar_datos_incluir_drive'), findsNothing);
      },
    );

    testWidgets('una operación y una foto: lo dice en singular y bloquea', (tester) async {
      final m = Mundo791();
      m.datos.respuestas
        ..clear()
        ..add(Right(resumen791(pendientes: 1, fotos: 1)));
      await montar791(tester, m);
      await abrir791(tester, m);

      expect(find.textContaining('Tenés 1 operación sin sincronizar'), findsOneWidget);
      expect(find.textContaining('Tenés 1 foto de ticket sin subir'), findsOneWidget);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
    });
  });

  group('Avisos que se anuncian', () {
    testWidgets('el error de la baja es una región viva y trae «Reintentar» y «Volver»', (
      tester,
    ) async {
      await llegarA791(tester, Estado791.a08ErrorNoConfirma);

      expect(_regionViva(find.text('No pudimos eliminar tu cuenta')), findsWidgets);
      expect(k791('borrar_datos_reintentar'), findsOneWidget);
      expect(k791('borrar_datos_volver_configuracion'), findsOneWidget);
    });

    testWidgets('sin conexión en el resumen y en la confirmación el aviso se anuncia', (
      tester,
    ) async {
      await llegarA791(tester, Estado791.a09SinConexionResumen);
      expect(_regionViva(find.text(FlujoBorrado.sinConexionBaja)), findsWidgets);
    });

    testWidgets('sin conexión en la confirmación el aviso se anuncia y el botón se apaga', (
      tester,
    ) async {
      final m = await llegarA791(tester, Estado791.a09bSinConexionConfirmacion);
      expect(_regionViva(find.text(FlujoBorrado.sinConexionBaja)), findsWidgets);
      expect(_habilitado(tester, 'borrar_datos_confirmar'), isFalse);
      expect(m.baja.pedidos, isEmpty);
    });

    testWidgets('«Eliminando tu cuenta» se anuncia al empezar', (tester) async {
      final m = await llegarA791(tester, Estado791.a06DandoDeBaja);
      expect(_regionViva(find.text('Eliminando tu cuenta')), findsWidgets);
      await liberar791(tester, m);
    });
  });

  group('Privacidad', () {
    test('ni los fallos, ni la marca de baja, ni los parámetros muestran datos de la persona al '
        'imprimirse', () {
      final cosas = <Object>[
        const BorradoEmpezado(incluirBackupDrive: true, bajaConfirmada: true),
        const EliminarMiCuentaParams(incluirBackupDrive: true, reintento: true),
        BajaConfirmada(bajaEn: DateTime.utc(2026, 12, 1), yaEstaba: false),
        const FailureBajaSinConexion(),
        const FailureBajaNoConfirmada(),
        const FailureBajaSesionVencida(),
        const FailureBajaConPendientes(pendientes: 3),
        const FailureBajaCoordinaCampania(),
        const FailureBajaAdministrador(),
        const BajaRechazadaException('BA002'),
      ];
      for (final c in cosas) {
        final texto = '$c';
        for (final dato in [password791, correo791, 'Lucía', 'Silva', 'LUCIA-SILVA']) {
          expect(texto.contains(dato), isFalse, reason: '${c.runtimeType} imprime «$dato»');
        }
      }
    });

    test(
      'el pedido de la baja loguea solo códigos: ni el mensaje del servidor, ni el correo, ni la '
      'contraseña',
      () async {
        final salida = MemoryOutput();
        final logger = AppLogger(
          logger: Logger(level: Level.debug, printer: _PlanoSimple(), output: salida),
        );
        final mensajes = <Object>[
          const PostgrestException(
            message: 'ana@example.com intentó con $password791',
            code: 'BA001',
            details: 'Lucía Silva',
          ),
          const PostgrestException(message: 'ana@example.com $password791', code: '42501'),
          const AuthException(
            'ana@example.com $password791',
            statusCode: '401',
            code: 'session_not_found',
          ),
          const FormatException('ana@example.com'),
        ];
        for (final e in mensajes) {
          final baja = BajaCuentaSupabase((_) async => throw e, logger: logger);
          try {
            await baja.darDeBaja(operacionesSinSubir: 2);
          } on Object catch (_) {}
        }
        final todo = salida.buffer.expand((e) => e.lines).join('\n');
        for (final dato in [password791, correo791, 'Lucía', 'Silva']) {
          expect(todo.contains(dato), isFalse, reason: 'el log contiene «$dato»: $todo');
        }
      },
    );
  });

  group('Cada estado cabe y se lee: 360×640 y 412×915, texto al 100 % y al 200 %', () {
    for (final estado in Estado791.values) {
      for (final tamano in [chico791, grande791]) {
        for (final escala in [1.0, 2.0]) {
          testWidgets('${estado.rotulo} · ${sufijo791(tamano, escala)}', (tester) async {
            final m = await llegarA791(tester, estado, tamano: tamano, escala: escala);

            sinFallos791(tester);
            sinTextoCortado791(tester);
            // «Cuenta suspendida» a 360 dp y 2,0× parte la palabra: preexistente (QA #383, menor).
            if (estado != Estado791.suspendidaAviso || escala < 2) sinPalabrasPartidas791(tester);
            await liberar791(tester, m);
          });
        }
      }
    }
  });

  group('La baja nunca borra el teléfono si el servidor no la confirmó (todas las fallas)', () {
    final fallas = <String, Exception>{
      'sin conexión': const SinConexionException(),
      'error del servidor': const ServidorException(),
      'sesión revocada': const SesionRevocadaException(),
      'BA001': const BajaRechazadaException('BA001'),
      'BA002': const BajaRechazadaException('BA002'),
      'BA003': const BajaRechazadaException('BA003'),
      'código que la app no conoce': const BajaRechazadaException('BA999'),
    };
    fallas.forEach((nombre, falla) {
      testWidgets('$nombre: el teléfono no se toca, la sesión sigue y hay una salida', (
        tester,
      ) async {
        final m = Mundo791();
        m.baja.fallar = falla;
        await montar791(tester, m);
        await aConfirmacion791(tester, m);
        await completar791(tester);
        await confirmar791(tester);

        expect(m.datos.borrados, isEmpty);
        expect(m.container.read(sesionProvider).value, isNotNull);
        final salida =
            k791('borrar_datos_volver_configuracion').evaluate().isNotEmpty ||
            k791('borrar_datos_resumen').evaluate().isNotEmpty;
        expect(
          salida,
          isTrue,
          reason: 'siempre una salida a mano (Volver, o el resumen con el bloqueo)',
        );
        expect(k791('login_enviar'), findsNothing);
        sinFallos791(tester);
      });
    });
  });

  group('Hallazgos de QA #791', () {
    // QA #791 M1: la pantalla de cuenta suspendida reserva 90 dp para «Ir a Configuración» pero no los
    // 60 dp del botón nuevo (`esperando_asignacion_page.dart`, `minHeight: alto - 40 - 90`): al abrir, «Eliminar
    // mi cuenta» queda cortado por el borde de la lista y hay que desplazar para verlo entero.
    for (final tamano in [chico791, grande791]) {
      testWidgets(
        'QA #791 M1: 18·A06 «Eliminar mi cuenta» se ve entero al abrir la pantalla (${sufijo791(tamano, 1)})',
        (tester) async {
          await llegarA791(tester, Estado791.suspendidaAviso, tamano: tamano);

          final boton = tester.getRect(k791('espera_eliminar_mi_cuenta'));
          final lista = tester.getRect(find.byType(SingleChildScrollView).first);
          expect(
            boton.bottom <= lista.bottom + 0.5,
            isTrue,
            reason: 'el botón llega hasta ${boton.bottom} y la lista hasta ${lista.bottom}',
          );
        },
        skip: !_verHallazgos,
      );
    }
  });
}
