// QA de #861 (PR #870): vista 43 «Cambiá tu contraseña» (primer acceso con contraseña temporal).
// Cubre los 11 artboards (A·01 a A·11) en 360×640 y 412×915 a 1,0× y 2,0× con las fuentes reales,
// la validación de entradas, los casos límite (falla a mitad, acciones superpuestas, reentrada), la
// raíz de la app y la privacidad. Los hallazgos van con `skip` y el motivo `QA #861: …`; con
// `--dart-define=QA_HALLAZGOS=true` se corren igual para ver el fallo.
import 'dart:async';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/core/secure_storage/secure_storage_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/contrasena_temporal_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/contrasena_temporal_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cambiar_contrasena_temporal_use_case.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/cambiar_contrasena_temporal_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/contrasena_temporal_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/qa_hojas_teclado_324_arnes.dart' show cargarTipografias;

import '../helpers/qa_vista43_861_arnes.dart';

void main() {
  setUpAll(cargarTipografias);

  group('Cobertura por artboard: textos literales del diseño', () {
    testWidgets('A·01 al entrar: rótulo, título, explicación, requisitos neutros', (tester) async {
      await montar(tester);
      expect(find.text('PRIMER ACCESO'), findsOneWidget);
      expect(find.text('Cambiá tu contraseña'), findsOneWidget);
      expect(
        find.text(
          'Entraste con una contraseña temporal. Elegí una tuya para seguir: la temporal deja '
          'de servir.',
        ),
        findsOneWidget,
      );
      expect(find.text('CONTRASEÑA NUEVA'), findsOneWidget);
      expect(find.text('REPETIR CONTRASEÑA'), findsOneWidget);
      for (final t in [
        'Al menos 8 caracteres',
        'Una mayúscula',
        'Un número',
        'Distinta de la temporal',
      ]) {
        expect(find.textContaining(t, findRichText: true), findsOneWidget);
      }
      expect(find.text('○'), findsNWidgets(4));
      expect(find.text('Guardar contraseña'), findsOneWidget);
      expect(habilitado(tester), isFalse);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('Mostrar contraseña'), findsNWidgets(2));
    });

    testWidgets('A·02: etiquetas «CUMPLE LOS REQUISITOS» / «COINCIDEN» y aviso de qué pasa', (
      tester,
    ) async {
      await montar(tester);
      await completar(tester, buena43);
      expect(find.text('REPETIR CONTRASEÑA · ✓ COINCIDEN'), findsOneWidget);
      expect(
        find.text('Desde ahora entrás con esta contraseña, en este teléfono y en cualquier otro.'),
        findsOneWidget,
      );
      expect(find.text('✓'), findsNWidgets(4));
      expect(habilitado(tester), isTrue);
    });

    testWidgets('A·03: «· faltan 3» con ✕ y texto, sin depender del color', (tester) async {
      await montar(tester);
      await completar(tester, 'abcde');
      expect(find.text('✕'), findsNWidgets(3));
      expect(find.textContaining('· faltan 3', findRichText: true), findsOneWidget);
      expect(find.text('✓'), findsOneWidget); // «Distinta de la temporal»
      expect(habilitado(tester), isFalse);
    });

    testWidgets('A·04: el aviso sale al dejar el campo, no mientras escribe', (tester) async {
      await montar(tester);
      const aviso = 'Las contraseñas no coinciden. Escribila igual en los dos campos.';
      await tester.enterText(nueva, buena43);
      await tester.enterText(repetida, 'NuevaClave');
      await tester.pump();
      expect(find.text(aviso), findsNothing);
      // Al dejar el segundo campo.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(find.text(aviso), findsOneWidget);
      expect(habilitado(tester), isFalse);
    });

    testWidgets('A·05: «Esa es la contraseña temporal…» y el foco vuelve al primer campo', (
      tester,
    ) async {
      final m = await montar(tester, temporal: null);
      m.cambio.falla = const FailureValidacion(
        campos: {'password': 'Tiene que ser distinta de la anterior.'},
      );
      await completar(tester, temporal43);
      await tocarGuardar(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Esa es la contraseña temporal. Elegí una distinta para seguir.'),
        findsOneWidget,
      );
      expect(etiqueta(tester, req('distinta')), endsWith('no cumple'));
      final foco = tester.widget<TextField>(nueva).focusNode!;
      expect(foco.hasFocus, isTrue);
      expect(tester.widget<TextField>(nueva).controller!.text, temporal43);
    });

    testWidgets('A·06: «Guardando…», el porqué, «Cerrar sesión» apagado, campos apagados', (
      tester,
    ) async {
      final m = await montar(tester);
      await Estado43.a06.llegar(tester, m);
      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        find.text(
          'Estamos protegiendo tus datos con la contraseña nueva. Puede tardar unos segundos: no '
          'cierres la app.',
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextButton>(cerrarSesion).onPressed, isNull);
      expect(tester.widget<TextField>(nueva).enabled, isFalse);
      expect(tester.widget<TextField>(repetida).enabled, isFalse);
      expect(find.text('Distinta de la temporal'), findsNothing);
      await liberar(tester, m);
    });

    testWidgets('A·07: aviso con título y qué hacer, y lo escrito se conserva', (tester) async {
      final m = await montar(tester);
      await Estado43.a07.llegar(tester, m);
      expect(find.text('Necesitás conexión para cambiar la contraseña'), findsOneWidget);
      expect(
        find.text(
          'Conectate a internet (datos o wifi) y tocá «Guardar contraseña». No perdés lo que '
          'escribiste.',
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(nueva).controller!.text, buena43);
      // Vuelve la señal: el aviso se va solo.
      m.conexion.add(TipoConexion.wifi);
      await tester.pump();
      await tester.pump();
      expect(avisoSinConexion, findsNothing);
    });

    testWidgets('A·08: aviso del servidor con qué hacer y botón habilitado de nuevo', (
      tester,
    ) async {
      final m = await montar(tester);
      await Estado43.a08.llegar(tester, m);
      expect(
        find.text(
          'No pudimos guardar la contraseña. Probá de nuevo en unos minutos; si sigue, avisale a '
          'tu coordinador.',
        ),
        findsOneWidget,
      );
      expect(habilitado(tester), isTrue);
    });

    testWidgets('A·10: el atrás del sistema no sale y dice qué hacer', (tester) async {
      final m = await montar(tester);
      await Estado43.a10.llegar(tester, m);
      expect(
        find.text(
          'Para seguir, elegí tu contraseña nueva. Si ahora no podés, tocá «Cerrar sesión».',
        ),
        findsOneWidget,
      );
      expect(find.text('Cambiá tu contraseña'), findsOneWidget);
    });

    testWidgets('A·11: hoja «¿Cerrar sesión?» con el principal «Seguir y cambiarla»', (
      tester,
    ) async {
      final m = await montar(tester);
      await Estado43.a11.llegar(tester, m);
      expect(find.text('¿Cerrar sesión?'), findsOneWidget);
      expect(
        find.text(
          'Vas a volver al login. Cuando entres de nuevo te vamos a pedir lo mismo: cambiar la '
          'contraseña temporal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Seguir y cambiarla'), findsOneWidget);
      expect(find.byType(FilledButton).evaluate().length, greaterThanOrEqualTo(2));
      // El principal (relleno) es «Seguir y cambiarla»; «Cerrar sesión» es el secundario.
      expect(
        find.descendant(of: find.byType(FilledButton), matching: find.text('Seguir y cambiarla')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(OutlinedButton), matching: find.text('Cerrar sesión')),
        findsOneWidget,
      );
    });
  });

  group('Matriz de estados × tamaños (fuentes reales): sin desborde y con salida a mano', () {
    for (final e in Estado43.values) {
      for (final (tam, esc) in matriz) {
        testWidgets('${e.rotulo} · ${sufijo(tam, esc)}', (tester) async {
          final m = await montar(tester, tam: tam, escala: esc);
          await e.llegar(tester, m);
          expect(tester.takeException(), isNull);
          if (e != Estado43.a11) {
            // El botón principal y «Cerrar sesión» se pueden alcanzar.
            await tester.ensureVisible(guardar);
            await tester.pump();
            final r = tester.getRect(guardar);
            expect(r.left, greaterThanOrEqualTo(0));
            expect(r.right, lessThanOrEqualTo(tam.width));
            expect(r.height, greaterThanOrEqualTo(40));
            await tester.ensureVisible(cerrarSesion);
            await tester.pump();
            expect(tester.getRect(cerrarSesion).height, greaterThanOrEqualTo(48));
          }
          await liberar(tester, m);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('el aviso de error queda a la vista tras fallar, a 360×640 ×2,0', (tester) async {
      final m = await montar(tester, escala: 2);
      m.cambio.falla = const FailureServidor(status: 500);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final r = tester.getRect(avisoError);
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.bottom, lessThanOrEqualTo(640), reason: 'el aviso queda bajo el pliegue');
    });

    testWidgets('con el teclado abierto el campo enfocado queda sobre el teclado', (tester) async {
      await montar(tester, escala: 2);
      await tester.ensureVisible(repetida);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.showKeyboard(repetida);
      await tester.pumpAndSettle();
      final r = tester.getRect(repetida);
      expect(r.bottom, lessThanOrEqualTo(640 - 280), reason: 'el teclado tapa el campo');
    });
  });

  group('Hallazgos (con `skip`; `--dart-define=QA_HALLAZGOS=true` los corre)', () {
    testWidgets(
      'QA #861: A·05: con la temporal recién escrita (la app la reconoce) sale el aviso del '
      'artboard, no solo la ✕',
      (tester) async {
        await montar(tester);
        await completar(tester, temporal43);
        expect(
          find.text('Esa es la contraseña temporal. Elegí una distinta para seguir.'),
          findsOneWidget,
          reason: 'A·05 del diseño: «o la app ya la reconoce» → aviso con qué hacer',
        );
      },
    );

    testWidgets('QA #861: A·06: «Guardando…» queda en un solo renglón a 360×640 ×2,0', (
      tester,
    ) async {
      final m = await montar(tester, escala: 2);
      await Estado43.a06.llegar(tester, m);
      final p = tester.renderObject<RenderParagraph>(find.text('Guardando…'));
      final cajas = p.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 11));
      final renglones = cajas.map((c) => c.top.round()).toSet().length;
      expect(renglones, 1, reason: 'se parte en «Guardando» y «…»');
      await liberar(tester, m);
    }, skip: !hallazgos43);
  });

  group('Validación de entradas', () {
    final casos = <(String, String, bool)>[
      ('vacía', '', false),
      ('solo espacios (8)', '        ', false),
      ('espacios con número y mayúscula, 8 caracteres', 'A 1     ', true),
      ('7 caracteres', 'Abcdef1', false),
      ('8 caracteres justos', 'Abcdefg1', true),
      ('sin mayúscula', 'abcdefg1', false),
      ('sin número', 'Abcdefgh', false),
      ('mayúscula con tilde y Ñ', 'Ñandú2026', true),
      ('emoji cuenta como 1 (6 emoji + A1)', '😀😀😀😀😀😀A1', true),
      ('7 caracteres con emoji', '😀😀😀😀😀A1', false),
      ('72 bytes justos', 'A1${'a' * 70}', true),
      ('73 bytes', 'A1${'a' * 71}', false),
      ('caracteres especiales', r'''Ab1'";<>&%$#''', true),
      ('pegado de 5000 caracteres', 'A1${'x' * 4998}', false),
    ];
    for (final (nombre, texto, valida) in casos) {
      testWidgets('contraseña $nombre → botón ${valida ? 'habilitado' : 'apagado'}', (
        tester,
      ) async {
        await montar(tester);
        await completar(tester, texto);
        expect(tester.takeException(), isNull);
        expect(habilitado(tester), valida);
        if (texto.length > 100) {
          expect(find.text('Es demasiado larga. Acortala.'), findsOneWidget);
        }
      });
    }

    testWidgets('repetida distinta por mayúscula o por un espacio final: no coincide', (
      tester,
    ) async {
      await montar(tester);
      await completar(tester, buena43, rep: 'nuevaclave1');
      expect(habilitado(tester), isFalse);
      await completar(tester, buena43, rep: '$buena43 ');
      expect(habilitado(tester), isFalse);
      await completar(tester, buena43, rep: buena43);
      expect(habilitado(tester), isTrue);
    });

    testWidgets('repetida vacía con la nueva buena: apagado y «Repetí…» al enviar por teclado', (
      tester,
    ) async {
      await montar(tester);
      await tester.enterText(nueva, buena43);
      await tester.pump();
      expect(habilitado(tester), isFalse);
      await tester.showKeyboard(repetida);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(
        find.text('Repetí la contraseña para confirmar que está bien escrita.'),
        findsOneWidget,
      );
    });

    testWidgets('enviar vacío por teclado dice qué falta (no queda mudo)', (tester) async {
      await montar(tester);
      await tester.showKeyboard(repetida);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('Escribí la contraseña nueva.'), findsOneWidget);
    });

    testWidgets('mostrar y ocultar la contraseña no pierde lo escrito', (tester) async {
      await montar(tester);
      await completar(tester, buena43);
      await tester.tap(find.text('Mostrar contraseña').first);
      await tester.pump();
      expect(find.text('Ocultar contraseña'), findsOneWidget);
      expect(tester.widget<TextField>(nueva).controller!.text, buena43);
      expect(tester.widget<TextField>(repetida).controller!.text, buena43);
    });

    testWidgets(
      'el servidor rechaza por débil (weak_password): aviso en el campo, nada se pierde',
      (tester) async {
        final m = await montar(tester);
        m.cambio.falla = const FailureValidacion(
          campos: {'password': 'Elegí una contraseña más difícil de adivinar.'},
        );
        await completar(tester, buena43);
        await tocarGuardar(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Elegí una contraseña más difícil de adivinar.'), findsOneWidget);
        expect(tester.widget<TextField>(nueva).controller!.text, buena43);
        expect(habilitado(tester), isTrue);
      },
    );
  });

  group('Casos límite de cada flujo', () {
    testWidgets('falla a mitad (excepción sin traducir): el botón vuelve y lo escrito se queda', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.lanza = StateError('boom');
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('No pudimos guardar la contraseña'), findsOneWidget);
      expect(find.text('Guardando…'), findsNothing);
      expect(habilitado(tester), isTrue);
      expect(tester.widget<TextField>(nueva).controller!.text, buena43);
      expect(tester.widget<TextButton>(cerrarSesion).onPressed, isNotNull);
      expect(find.textContaining('boom'), findsNothing);
    });

    testWidgets('doble toque y «Listo» del teclado durante «Guardando…»: un solo pedido', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.pendiente = Completer<void>();
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.tap(guardar, warnIfMissed: false);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(m.cambio.pedidos, 1);
      await liberar(tester, m);
    });

    testWidgets('error y reintento: dos pedidos en orden, el aviso viejo se va al reintentar', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.falla = const FailureServidor(status: 500);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(avisoError, findsOneWidget);
      m.cambio.falla = null;
      m.cambio.pendiente = Completer<void>();
      await tocarGuardar(tester);
      await tester.pump();
      expect(avisoError, findsNothing);
      expect(m.cambio.pedidos, 2);
      await liberar(tester, m);
    });

    testWidgets('escribir después de un error limpia el aviso y vuelve a validar', (tester) async {
      final m = await montar(tester);
      m.cambio.falla = const FailureServidor(status: 500);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(nueva, '${buena43}x');
      await tester.pump();
      expect(avisoError, findsNothing);
      expect(habilitado(tester), isFalse, reason: 'ya no coincide con la repetida');
    });

    testWidgets('sin conexión al guardar: lo escrito queda; el aviso se va al volver la señal', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.falla = const FailureSinConexion();
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(avisoSinConexion, findsOneWidget);
      expect(habilitado(tester), isTrue);
      expect(tester.widget<TextField>(repetida).controller!.text, buena43);
      m.conexion.add(TipoConexion.datosMoviles);
      await tester.pump();
      await tester.pump();
      expect(avisoSinConexion, findsNothing);
    });

    testWidgets('abierta sin conexión: aviso desde el principio y se va al volver', (tester) async {
      final m = await montar(tester, conectado: TipoConexion.sinConexion);
      expect(avisoSinConexion, findsOneWidget);
      m.conexion.add(TipoConexion.wifi);
      await tester.pump();
      await tester.pump();
      expect(avisoSinConexion, findsNothing);
    });

    testWidgets('sesión vencida: dice «Tocá Cerrar sesión» y «Cerrar sesión» sigue disponible', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.falla = const FailureEnlaceRecuperacionVencido();
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Tu sesión se cerró'), findsOneWidget);
      expect(tester.widget<TextButton>(cerrarSesion).onPressed, isNotNull);
    });

    testWidgets('límite de pedidos (429): muestra el mensaje del servidor, no uno genérico', (
      tester,
    ) async {
      final m = await montar(tester);
      m.cambio.falla = const FailureServidor(
        status: 429,
        mensaje: 'Demasiados intentos. Probá en unos minutos.',
      );
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Demasiados intentos. Probá en unos minutos.'), findsOneWidget);
    });

    testWidgets('atrás varias veces seguidas: un solo aviso a la vez, sin salir', (tester) async {
      await montar(tester);
      for (var i = 0; i < 3; i++) {
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(avisoAtras, findsOneWidget);
      expect(find.text('Cambiá tu contraseña'), findsOneWidget);
    });

    testWidgets('atrás mientras guarda no corta nada ni avisa', (tester) async {
      final m = await montar(tester);
      await Estado43.a06.llegar(tester, m);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(avisoAtras, findsNothing);
      expect(find.text('Guardando…'), findsOneWidget);
      await liberar(tester, m);
    });

    testWidgets('el aviso de «atrás» no tapa «Guardar contraseña» a 360×640 ×2,0', (tester) async {
      await montar(tester, escala: 2);
      await completar(tester, buena43);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(guardar);
      await tester.pump();
      expect(tester.any(guardar.hitTestable()), isTrue);
    });

    testWidgets('«Seguir y cambiarla» vuelve al formulario sin perder lo escrito', (tester) async {
      final m = await montar(tester);
      await completar(tester, buena43);
      await Estado43.a11.llegar(tester, m);
      await tester.tap(find.byKey(const Key('contrasena_temporal_hoja_seguir')));
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar sesión?'), findsNothing);
      expect(tester.widget<TextField>(nueva).controller!.text, buena43);
      expect(habilitado(tester), isTrue);
    });

    testWidgets('tocar fuera de la hoja la cierra y no cierra la sesión', (tester) async {
      final m = await montar(tester);
      await Estado43.a11.llegar(tester, m);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar sesión?'), findsNothing);
      expect(find.text('Cambiá tu contraseña'), findsOneWidget);
    });

    testWidgets('reentrada: montar de nuevo el formulario deja los campos vacíos y apagado', (
      tester,
    ) async {
      final m = await montar(tester);
      await completar(tester, buena43);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: m.container,
          child: MaterialApp(
            theme: temaClaro(),
            home: const CambiarContrasenaTemporalPage(usuarioId: usuario43),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(nueva).controller!.text, isEmpty);
      expect(habilitado(tester), isFalse);
    });
  });

  group('Accesibilidad (semántica)', () {
    testWidgets('los avisos de error y de sin conexión son región viva', (tester) async {
      final semantica = tester.ensureSemantics();
      final m = await montar(tester);
      m.cambio.falla = const FailureServidor(status: 500);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSemantics(avisoError), isSemantics(isLiveRegion: true));
      semantica.dispose();
    });

    testWidgets('el título es un encabezado', (tester) async {
      final semantica = tester.ensureSemantics();
      await montar(tester);
      expect(
        tester.getSemantics(find.text('Cambiá tu contraseña')),
        isSemantics(isHeader: true, label: 'Cambiá tu contraseña'),
      );
      semantica.dispose();
    });

    testWidgets(
      'QA #861: cada campo de contraseña tiene un nombre que lo distingue para el lector',
      (tester) async {
        final semantica = tester.ensureSemantics();
        await montar(tester);
        final a = tester.getSemantics(nueva).label;
        final b = tester.getSemantics(repetida).label;
        expect(a, isNot(equals(b)), reason: 'los dos campos dicen lo mismo: «$a» / «$b»');
        expect(a.toLowerCase(), contains('nueva'));
        expect(b.toLowerCase(), contains('repet'));
        semantica.dispose();
      },
    );

    testWidgets('A·03: lo que falta lo dice el nodo del requisito, no solo el color', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester);
      await completar(tester, 'abcde');
      expect(etiqueta(tester, req('largo')), contains('faltan 3'));
      expect(etiqueta(tester, req('mayuscula')), endsWith('no cumple'));
      semantica.dispose();
    });

    testWidgets('las guías de toque y de etiqueta pasan en A·01, A·02, A·07 y A·08', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      for (final e in [Estado43.a01, Estado43.a02, Estado43.a07, Estado43.a08]) {
        final m = await montar(tester);
        await e.llegar(tester, m);
        await tester.pump(const Duration(milliseconds: 400));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: e.rotulo);
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline), reason: e.rotulo);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: e.rotulo);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      semantica.dispose();
    });

    testWidgets('texto al 200 %: «Mostrar contraseña» pasa a ícono con etiqueta y a 48 dp', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, escala: 2);
      expect(find.byTooltip('Mostrar contraseña'), findsNWidgets(2));
      for (final b in tester.widgetList(find.byType(IconButton))) {
        expect(b, isA<IconButton>());
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantica.dispose();
    });
  });

  group('Privacidad', () {
    testWidgets(
      'lo que escribe la persona no sale en el árbol de avisos ni en el mensaje de error',
      (tester) async {
        final m = await montar(tester);
        m.cambio.lanza = StateError('detalle interno');
        await completar(tester, 'Secreta-Única-9');
        await tocarGuardar(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final visibles = find.byWidgetPredicate(
          (w) =>
              w is Text &&
              ((w.data ?? '').contains('Secreta') || (w.data ?? '').contains('interno')),
        );
        expect(visibles, findsNothing);
      },
    );

    test('el repositorio de la marca no vuelca el usuario_id en sus logs de falla', () async {
      // Un almacén que no deja leer ni escribir: cada falla se loguea.
      final salida = MemoryOutput();
      final logger = AppLogger(
        logger: Logger(level: Level.debug, printer: _PlanoSimple(), output: salida),
      );
      final repo = ContrasenaTemporalRepositoryImpl(
        ContrasenaTemporalEnMemoria(debenCambiar: {'usuario-privado-123'}),
        AlmacenSeguroEnMemoria()..simularFalla = true,
        logger: logger,
      );
      await repo.marcaLocal('usuario-privado-123');
      await repo.consultarServidor('usuario-privado-123');
      await repo.olvidarMarca('usuario-privado-123');
      final lineas = salida.buffer.expand((e) => e.lines).toList();
      expect(lineas, isNotEmpty);
      expect(lineas.join('\n'), isNot(contains('usuario-privado-123')));
    });
  });

  group('La raíz de la app', () {
    late AuthRemoteDataSourceEnMemoria auth;
    late AlmacenSeguroEnMemoria almacen;
    late ContrasenaTemporalEnMemoria servidor;
    late CambioQa cambio;

    setUp(() {
      auth = AuthRemoteDataSourceEnMemoria(
        credenciales: const {'ana@example.com': temporal43, 'beto@example.com': 'Otra1234'},
      );
      almacen = AlmacenSeguroEnMemoria();
      servidor = ContrasenaTemporalEnMemoria();
      cambio = CambioQa();
    });

    Future<ProviderContainer> abrir(
      WidgetTester tester, {
      String correo = 'ana@example.com',
      String clave = temporal43,
      bool conFlag = true,
      ContrasenaTemporalRemoteDataSource? origen,
      Size tam = const Size(360, 640),
      double escala = 1,
      Stream<TipoConexion>? conexion,
    }) async {
      fijarVista(tester, tam, escala: escala);
      final dbLocal = DbLocalRepositoryEnMemoria();
      final container = ProviderContainer(
        overrides: [
          authRemoteDataSourceProvider.overrideWithValue(auth),
          authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
          dbLocalRepositoryProvider.overrideWithValue(dbLocal),
          recuperacionPasswordRemoteDataSourceProvider.overrideWithValue(
            RecuperacionPasswordEnMemoria(),
          ),
          cambiarContrasenaTemporalUseCaseProvider.overrideWith(
            (ref) => CambiarContrasenaTemporalUseCase(
              cambio,
              dbLocal,
              ref.watch(turnoDbLocalProvider),
              ref.watch(contrasenaTemporalRepositoryProvider),
            ),
          ),
          almacenSeguroProvider.overrideWithValue(almacen),
          contrasenaTemporalRemoteDataSourceProvider.overrideWithValue(origen ?? servidor),
          if (conexion != null) conexionProvider.overrideWith((ref) => conexion),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sesionProvider.future);
      await container.read(sesionProvider.notifier).iniciarSesion(email: correo, password: clave);
      if (conFlag) servidor.debenCambiar.add(container.read(sesionProvider).value!.usuarioId);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const ColportoresApp()),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('A·11 de punta a punta: «Cerrar sesión» vuelve al login y al entrar de nuevo '
        'vuelve la pantalla', (tester) async {
      await abrir(tester);
      expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      await tester.tap(cerrarSesion);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('contrasena_temporal_hoja_cerrar')));
      await tester.pumpAndSettle();
      expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('otra cuenta del mismo teléfono (sin flag) no queda frenada por la marca de Ana', (
      tester,
    ) async {
      await abrir(tester); // Ana deja la marca en el almacén.
      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), isNotNull);
      final c2 = await abrir(tester, correo: 'beto@example.com', clave: 'Otra1234', conFlag: false);
      expect(c2.read(sesionProvider).value, isNotNull);
      expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 20));
    });

    testWidgets('A·09: la franja a 360×640 ×2,0 no desborda lo que sigue', (tester) async {
      await abrir(tester, escala: 2);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('franja_contrasena_cambiada')), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (conCapturas43) await foto43(tester, 'a09_360x2');
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
    });

    testWidgets('A·09: la franja es región viva y se va a los 6 s sin tocar la pantalla de abajo', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester);
      await completar(tester, buena43);
      await tocarGuardar(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (conCapturas43) await foto43(tester, 'a09_360');
      expect(
        tester.getSemantics(find.textContaining('Listo, ya tenés tu contraseña')),
        isSemantics(isLiveRegion: true),
      );
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('franja_contrasena_cambiada')), findsNothing);
      semantica.dispose();
    });

    testWidgets('QA #861: mientras el servidor no contesta la marca, la persona no ve otra pantalla '
        'primero', (tester) async {
      final lenta = _MarcaLenta();
      await abrir(tester, origen: lenta, conFlag: false);
      // La lectura sigue en vuelo: la app ya muestra algo. Si eso no es «Cambiá tu contraseña», la
      // persona puede usar la app hasta que conteste (tope de 15 s).
      expect(lenta.lecturas, greaterThan(0));
      expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      lenta.responder(true);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'QA #861: si el servidor falla al leer la marca (500), la cuenta con temporal entra igual',
      (tester) async {
        servidor.falla = const ServidorException();
        await abrir(tester);
        expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      },
    );

    testWidgets('reabrir sin conexión con la marca guardada: vuelve la pantalla con el aviso', (
      tester,
    ) async {
      final primera = await abrir(tester);
      final id = primera.read(sesionProvider).value!.usuarioId;
      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), id);
      await tester.pumpWidget(const SizedBox.shrink());
      servidor.falla = const SinConexionException();
      final c = StreamController<TipoConexion>.broadcast();
      addTearDown(c.close);
      await abrir(tester, conFlag: false, conexion: c.stream);
      c.add(TipoConexion.sinConexion);
      await tester.pumpAndSettle();
      expect(find.byType(CambiarContrasenaTemporalPage), findsOneWidget);
      expect(avisoSinConexion, findsOneWidget);
    });

    group('«Verificando tu cuenta…» (decisión del 09/12: ante la duda no se entra)', () {
      final verificando = find.byKey(const Key('contrasena_temporal_verificando'));
      final sinRespuesta = find.byKey(const Key('contrasena_temporal_sin_respuesta'));
      final reintentar = find.byKey(const Key('contrasena_temporal_reintentar'));

      Future<void> cerrar(WidgetTester tester) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 1));
      }

      testWidgets('con la lectura en vuelo: solo «Verificando…», «Reintentar» y «Cerrar sesión»', (
        tester,
      ) async {
        final lenta = _MarcaLenta();
        await abrir(tester, origen: lenta, conFlag: false);
        expect(verificando, findsOneWidget);
        expect(sinRespuesta, findsNothing);
        expect(reintentar, findsOneWidget);
        expect(cerrarSesion, findsOneWidget);
        expect(nueva, findsNothing);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        lenta.responder(true);
        await tester.pumpAndSettle();
        expect(nueva, findsOneWidget);
        await cerrar(tester);
      });

      testWidgets('servidor caído y sin copia: aviso literal con qué hacer, sin entrar', (
        tester,
      ) async {
        servidor.falla = const ServidorException();
        await abrir(tester);
        expect(verificando, findsOneWidget);
        expect(
          find.text('No pudimos revisar tu cuenta. Revisá tu conexión y tocá «Reintentar».'),
          findsOneWidget,
        );
        expect(reintentar, findsOneWidget);
        expect(tester.widget<TextButton>(cerrarSesion).onPressed, isNotNull);
        // «atrás» tampoco deja salir.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(verificando, findsOneWidget);
        await cerrar(tester);
      });

      testWidgets(
        'reintento automático cada 10 s: al volver el servidor sigue solo al formulario',
        (tester) async {
          servidor.falla = const SinConexionException();
          await abrir(tester);
          expect(sinRespuesta, findsOneWidget);
          final antes = servidor.lecturas;
          servidor.falla = null;
          await tester.pump(const Duration(seconds: 9));
          expect(servidor.lecturas, antes, reason: 'reintentó antes de los 10 s');
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(servidor.lecturas, greaterThan(antes));
          expect(nueva, findsOneWidget);
          await cerrar(tester);
        },
      );

      testWidgets(
        '«Reintentar» con el servidor de vuelta y sin necesidad de cambiar: entra a la app',
        (tester) async {
          servidor.falla = const ServidorException();
          await abrir(tester, conFlag: false);
          servidor.falla = null;
          await tester.tap(reintentar);
          await tester.pumpAndSettle();
          expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
          expect(tester.takeException(), isNull);
          await cerrar(tester);
        },
      );

      testWidgets(
        '«Reintentar» sin éxito, varias veces seguidas: sigue el aviso y no se rompe nada',
        (tester) async {
          servidor.falla = const ServidorException();
          await abrir(tester);
          for (var i = 0; i < 3; i++) {
            await tester.tap(reintentar);
            await tester.tap(reintentar, warnIfMissed: false);
            await tester.pumpAndSettle();
          }
          expect(sinRespuesta, findsOneWidget);
          expect(tester.takeException(), isNull);
          await cerrar(tester);
        },
      );

      testWidgets('«Cerrar sesión» desde «Verificando…» pregunta y vuelve al login', (
        tester,
      ) async {
        servidor.falla = const ServidorException();
        await abrir(tester);
        await tester.tap(cerrarSesion);
        await tester.pumpAndSettle();
        expect(find.text('¿Cerrar sesión?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('contrasena_temporal_hoja_cerrar')));
        await tester.pumpAndSettle();
        expect(verificando, findsNothing);
        await cerrar(tester);
      });

      testWidgets('con la copia «no hace falta» y el servidor caído entra (trabaja sin señal)', (
        tester,
      ) async {
        // Primer ingreso con el servidor contestando que no hace falta: queda la copia.
        await abrir(tester, conFlag: false);
        expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        servidor.falla = const SinConexionException();
        await abrir(tester, conFlag: false);
        expect(find.byType(CambiarContrasenaTemporalPage), findsNothing);
        expect(tester.takeException(), isNull);
        await cerrar(tester);
      });

      testWidgets(
        'con la copia «tiene que cambiarla» y el servidor caído: formulario, no «Verificando»',
        (tester) async {
          await abrir(tester);
          await tester.pumpWidget(const SizedBox.shrink());
          servidor.falla = const ServidorException();
          await abrir(tester, conFlag: false);
          expect(nueva, findsOneWidget);
          expect(verificando, findsNothing);
          await cerrar(tester);
        },
      );

      testWidgets(
        'sesión ya abierta sin copia y sin señal (primer arranque tras actualizar): no entra',
        (tester) async {
          // Documenta el comportamiento decidido: una cuenta que nunca leyó la marca y arranca sin
          // señal no puede usar la app (ver P3 del archivo de pendientes).
          servidor.falla = const SinConexionException();
          final c = StreamController<TipoConexion>.broadcast();
          addTearDown(c.close);
          await abrir(tester, conFlag: false, conexion: c.stream);
          c.add(TipoConexion.sinConexion);
          await tester.pumpAndSettle();
          expect(sinRespuesta, findsOneWidget);
          await cerrar(tester);
        },
      );

      for (final (tam, esc) in matriz) {
        testWidgets('sin desborde ni zona muerta · ${sufijo(tam, esc)}', (tester) async {
          servidor.falla = const ServidorException();
          await abrir(tester, tam: tam, escala: esc);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(reintentar);
          await tester.pump();
          expect(tester.getRect(reintentar).height, greaterThanOrEqualTo(40));
          await tester.ensureVisible(cerrarSesion);
          await tester.pump();
          expect(tester.getRect(cerrarSesion).height, greaterThanOrEqualTo(48));
          if (conCapturas43) await foto43(tester, 'verif_${tam.width.toInt()}_${esc.toInt()}');
          await cerrar(tester);
        });
      }
    });
  });

  group('Lectura de la marca en la base (42703)', () {
    test('una base sin la columna (42703) no frena a nadie', () async {
      final origen = ContrasenaTemporalSupabase(
        (_) async =>
            throw const PostgrestException(message: 'column does not exist', code: '42703'),
      );
      expect(await origen.debeCambiar('u'), isFalse);
    });

    test('otro error de la base se avisa como falla del servidor', () async {
      final origen = ContrasenaTemporalSupabase(
        (_) async => throw const PostgrestException(message: 'boom', code: '42501'),
      );
      expect(origen.debeCambiar('u'), throwsA(isA<ServidorException>()));
    });

    test('sin respuesta a tiempo cuenta como sin conexión', () async {
      final origen = ContrasenaTemporalSupabase(
        (_) => Completer<Map<String, dynamic>?>().future,
        tope: const Duration(milliseconds: 10),
      );
      expect(origen.debeCambiar('u'), throwsA(isA<SinConexionException>()));
    });

    test('la marca en true de otra cuenta del teléfono no se pisa al cambiar la propia', () async {
      final almacen = AlmacenSeguroEnMemoria({
        ClaveSegura.cambioDeContrasenaPendiente: 'otra-cuenta',
      });
      final repo = ContrasenaTemporalRepositoryImpl(ContrasenaTemporalEnMemoria(), almacen);
      await repo.olvidarMarca('mia');
      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), 'otra-cuenta');
      expect(await repo.marcaLocal('otra-cuenta'), isTrue);
      expect(await repo.marcaLocal('mia'), isNull);
    });
  });
}

/// Una lectura de la marca que contesta cuando el test lo decide.
final class _MarcaLenta implements ContrasenaTemporalRemoteDataSource {
  final _c = Completer<bool>();
  int lecturas = 0;

  void responder(bool v) => _c.complete(v);

  @override
  Future<bool> debeCambiar(String usuarioId) {
    lecturas++;
    return _c.future;
  }
}

final class _PlanoSimple extends LogPrinter {
  @override
  List<String> log(LogEvent event) => ['${event.message}'];
}
