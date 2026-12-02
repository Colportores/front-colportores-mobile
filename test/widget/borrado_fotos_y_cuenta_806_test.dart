// Seguimiento #806 de «Eliminar mi cuenta» (HU-AUTH-013), por las decisiones del 01/12:
//
// - P4 de #791: las fotos de tickets sin subir frenan también «Borrar datos locales» (HU-AUTH-010) y
//   «Cerrar sesión» (HU-AUTH-006), con el literal de la decisión «Foto sin sub», 03/11: «Tenés N fotos
//   de tickets sin subir. Conectate para que suban antes de seguir.».
// - QA de #807, P1: la cuenta suspendida con algo sin subir dice por qué no puede eliminarla y no
//   ofrece «Sincronizar ahora» (el servidor rechaza el push de una cuenta suspendida).
// - QA de #807, P2: el aviso de operaciones rechazadas suma «Ir al estado de sincronización».
//
// Lo de «Terminar el borrado» (P2 de #791) está en `terminar_el_borrado_806_test.dart`.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/configuracion/presentation/flujo_borrado.dart';
import 'package:colportores_mobile/features/sincronizacion/presentation/pages/sincronizacion_page.dart';
import 'package:colportores_mobile/features/sincronizacion/presentation/providers/sincronizacion_providers.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';
import '../helpers/sincronizacion_falsos.dart';

const _fotos2 = 'Tenés 2 fotos de tickets sin subir. Conectate para que suban antes de seguir.';
const _suspendida =
    'Tu cuenta está suspendida: lo que tenés sin subir queda en este teléfono hasta que te la '
    'reactiven. No podés eliminarla hasta entonces.';

bool _habilitado(WidgetTester tester, String clave) =>
    tester.widget<FilledButton>(k791(clave)).onPressed != null;

Mundo791 _mundo({int pendientes = 0, int fotos = 0, EstadoCuenta cuenta = EstadoCuenta.activa}) {
  final m = Mundo791(cuenta: cuenta);
  m.datos.respuestas
    ..clear()
    ..add(Right(resumen791(pendientes: pendientes, fotos: fotos)));
  return m;
}

Future<void> _abrirBorrarDatos(WidgetTester tester) =>
    tocar791(tester, k791('configuracion_borrar_datos'));

/// Lo que se cuenta cada vez que se pide el resumen, en orden (la última se repite).
void _resumenes(Mundo791 m, List<({int pendientes, int fotos})> lista) {
  m.datos.respuestas
    ..clear()
    ..addAll([for (final r in lista) Right(resumen791(pendientes: r.pendientes, fotos: r.fotos))]);
}

void main() {
  group('«Borrar datos locales» con fotos de tickets sin subir (P4 de #791)', () {
    testWidgets('dado que tengo 2 fotos sin subir, cuando abro «Borrar datos locales», entonces '
        'veo el aviso de la decisión «Foto sin sub» y «Continuar» queda apagado', (tester) async {
      final m = _mundo(fotos: 2);
      await montar791(tester, m);

      await _abrirBorrarDatos(tester);
      await marcarCasillas791(tester);

      expect(find.text(_fotos2), findsOneWidget);
      expect(tester.widget<Text>(k791f('borrar_datos_fotos')).data, '2');
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
      expect(
        k791('borrar_datos_sincronizar'),
        findsOneWidget,
        reason: 'las fotos suben al sincronizar',
      );
      expect(
        tester.widget<Text>(k791('borrar_datos_leyenda_bloqueo')).data,
        FlujoBorrado.leyendaConFotos,
      );
      expect(m.datos.borrados, isEmpty);
    });

    testWidgets('con una sola, el texto va en singular', (tester) async {
      final m = _mundo(fotos: 1);
      await montar791(tester, m);

      await _abrirBorrarDatos(tester);

      expect(
        find.text('Tenés 1 foto de ticket sin subir. Conectate para que suba antes de seguir.'),
        findsOneWidget,
      );
    });

    testWidgets('sin fotos todo queda como estaba: ni la fila ni el aviso', (tester) async {
      final m = _mundo();
      await montar791(tester, m);

      await _abrirBorrarDatos(tester);
      await marcarCasillas791(tester);

      expect(k791f('borrar_datos_fotos'), findsNothing);
      expect(k791('borrar_datos_aviso_pendientes'), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('con operaciones y fotos a la vez, dice las dos cosas', (tester) async {
      final m = _mundo(pendientes: 3, fotos: 2);
      await montar791(tester, m);

      await _abrirBorrarDatos(tester);

      expect(find.textContaining('Tenés 3 operaciones sin sincronizar'), findsOneWidget);
      expect(find.text(_fotos2), findsOneWidget);
    });

    testWidgets('«Sincronizar ahora» sube las fotos y destraba «Continuar»', (tester) async {
      final m = _mundo(fotos: 2);
      m.sync.alSincronizar = () => _resumenes(m, [(pendientes: 0, fotos: 0)]);
      await montar791(tester, m);
      await _abrirBorrarDatos(tester);
      await marcarCasillas791(tester);

      await tocar791(tester, k791('borrar_datos_sincronizar'));

      expect(m.sync.llamadas, 1);
      expect(find.text(_fotos2), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('datos límite: 4500 fotos', (tester) async {
      final m = _mundo(fotos: 4500);
      await montar791(tester, m);

      await _abrirBorrarDatos(tester);

      expect(
        find.text(
          'Tenés 4500 fotos de tickets sin subir. Conectate para que suban antes de seguir.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('carrera: se saca una foto entre el resumen y la confirmación → no se borra nada y '
        'vuelve al resumen con el bloqueo', (tester) async {
      final m = _mundo();
      await montar791(tester, m);
      await _abrirBorrarDatos(tester);
      await marcarCasillas791(tester);
      await tocar791(tester, k791('borrar_datos_continuar'));
      // Entre el resumen y la confirmación se sacó una foto de un ticket.
      _resumenes(m, [(pendientes: 0, fotos: 1)]);
      m.datos.respuestaBorrado = const Left(FailureBorradoConPendientes(pendientes: 1));
      await completar791(tester, frase: 'BORRAR-DATOS-LUCIA-SILVA');

      await confirmar791(tester);

      expect(k791('borrar_datos_aviso_pendientes'), findsOneWidget);
      expect(find.textContaining('Tenés 1 foto de ticket sin subir'), findsOneWidget);
      expect(m.container.read(sesionProvider).value, isNotNull, reason: 'la sesión sigue abierta');
    });

    testWidgets('texto al 200 % en 320×568: los dos avisos se leen enteros', (tester) async {
      final m = _mundo(pendientes: 3, fotos: 2);
      await montar791(tester, m, tamano: const Size(320, 568), escala: 2);

      await _abrirBorrarDatos(tester);

      sinFallos791(tester);
      sinTextoCortado791(tester);
      sinPalabrasPartidas791(tester);
    });
  });

  group('«Cerrar sesión» con fotos de tickets sin subir (P4 de #791)', () {
    testWidgets('dado que tengo 3 fotos sin subir, cuando toco «Cerrar sesión», entonces la hoja '
        'avisa y no deja seguir', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      expect(k791('configuracion_dialogo_cierre'), findsOneWidget);
      expect(
        find.text('Tenés 3 fotos de tickets sin subir. Conectate para que suban antes de seguir.'),
        findsOneWidget,
      );
      expect(k791('configuracion_dialogo_confirmar'), findsNothing, reason: 'no hay cómo seguir');
      expect(k791('configuracion_todo_sincronizado'), findsNothing);
      expect(k791('configuracion_reintentar_conteo'), findsOneWidget);
      expect(k791('configuracion_dialogo_cancelar'), findsOneWidget);
      expect(m.container.read(sesionProvider).value, isNotNull);
    });

    testWidgets('«Cancelar» cierra la hoja y la sesión sigue abierta', (tester) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      await tocar791(tester, k791('configuracion_dialogo_cancelar'));

      expect(k791('configuracion_dialogo_cierre'), findsNothing);
      expect(m.container.read(sesionProvider).value, isNotNull);
    });

    testWidgets('«Reintentar» cuenta de nuevo: con las fotos ya subidas deja cerrar la sesión', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      // Se conectó y las fotos subieron solas.
      _resumenes(m, [(pendientes: 0, fotos: 0)]);
      await tocar791(tester, k791('configuracion_reintentar_conteo'));

      expect(k791('configuracion_aviso_fotos'), findsNothing);
      expect(k791('configuracion_todo_sincronizado'), findsOneWidget);
      await tocar791(tester, k791('configuracion_dialogo_confirmar'));
      expect(m.container.read(sesionProvider).value, isNull);
      expect(k791('login_enviar'), findsOneWidget);
    });

    testWidgets('«Reintentar» con las fotos todavía sin subir: sigue sin dejar cerrar', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await tocar791(tester, k791('configuracion_cerrar_sesion'));
      _resumenes(m, [(pendientes: 0, fotos: 1)]);

      await tocar791(tester, k791('configuracion_reintentar_conteo'));

      expect(
        find.text('Tenés 1 foto de ticket sin subir. Conectate para que suba antes de seguir.'),
        findsOneWidget,
      );
      expect(k791('configuracion_dialogo_confirmar'), findsNothing);
    });

    testWidgets('doble toque en «Reintentar»: cuenta una sola vez y el botón no queda trabado', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m);
      await tocar791(tester, k791('configuracion_cerrar_sesion'));
      final antes = m.datos.llamadasResumen;
      m.datos.demoraResumen = Completer<void>();

      await tester.tap(k791('configuracion_reintentar_conteo'));
      await tester.pump();
      await tester.tap(k791('configuracion_reintentar_conteo'), warnIfMissed: false);
      await tester.pump();
      m.datos.demoraResumen!.complete();
      await tester.pumpAndSettle();

      expect(m.datos.llamadasResumen, antes + 1);
      expect(k791('configuracion_reintentar_conteo'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(k791('configuracion_reintentar_conteo')).onPressed,
        isNotNull,
      );
    });

    testWidgets('con operaciones y fotos, avisa las dos y tampoco deja cerrar', (tester) async {
      final m = _mundo(pendientes: 2, fotos: 3);
      await montar791(tester, m);

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      expect(k791('configuracion_aviso_fotos'), findsOneWidget);
      expect(k791('configuracion_aviso_pendientes'), findsOneWidget);
      expect(k791('configuracion_dialogo_confirmar'), findsNothing);
    });

    testWidgets('sin fotos, la hoja sigue como siempre (HU-AUTH-006)', (tester) async {
      final m = _mundo();
      await montar791(tester, m);

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      expect(k791('configuracion_aviso_fotos'), findsNothing);
      expect(k791('configuracion_todo_sincronizado'), findsOneWidget);
      expect(k791('configuracion_dialogo_confirmar'), findsOneWidget);
    });

    testWidgets('con solo operaciones sigue pudiendo «Cerrar sesión igual» (HU-AUTH-006)', (
      tester,
    ) async {
      final m = _mundo(pendientes: 2);
      await montar791(tester, m);

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      expect(find.text('Cerrar sesión igual'), findsOneWidget);
    });

    testWidgets('texto al 200 % en 320×568: el aviso y los botones se leen enteros', (
      tester,
    ) async {
      final m = _mundo(pendientes: 2, fotos: 3);
      await montar791(tester, m, tamano: const Size(320, 568), escala: 2);

      await tocar791(tester, k791('configuracion_cerrar_sesion'));

      sinFallos791(tester);
      sinTextoCortado791(tester);
    });
  });

  group('cuenta suspendida con algo sin subir (QA de #807, P1)', () {
    testWidgets('con fotos sin subir, dice por qué no puede eliminarla y no ofrece «Sincronizar '
        'ahora»', (tester) async {
      final m = _mundo(fotos: 2, cuenta: EstadoCuenta.suspendida);
      await montar791(tester, m);

      await abrir791(tester, m);
      await marcarCasillas791(tester);

      expect(find.text(_suspendida), findsOneWidget);
      expect(k791('borrar_datos_sincronizar'), findsNothing);
      expect(
        find.text(_fotos2),
        findsNothing,
        reason: 'no manda a «conectar» lo que no puede subir',
      );
      expect(k791('borrar_datos_leyenda_bloqueo'), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isFalse);
    });

    testWidgets('con operaciones y fotos, el mismo texto una sola vez', (tester) async {
      final m = _mundo(pendientes: 3, fotos: 2, cuenta: EstadoCuenta.suspendida);
      await montar791(tester, m);

      await abrir791(tester, m);

      expect(find.text(_suspendida), findsOneWidget);
      expect(find.textContaining('Sincronizalas'), findsNothing);
      expect(k791('borrar_datos_sincronizar'), findsNothing);
    });

    testWidgets('sin nada pendiente sigue como cualquier cuenta: sin aviso y con las casillas', (
      tester,
    ) async {
      final m = _mundo(cuenta: EstadoCuenta.suspendida);
      await montar791(tester, m);

      await abrir791(tester, m);
      await marcarCasillas791(tester);

      expect(find.text(_suspendida), findsNothing);
      expect(_habilitado(tester, 'borrar_datos_continuar'), isTrue);
    });

    testWidgets('si no se pueden contar, bloquea con «Reintentar» (ante la duda se bloquea)', (
      tester,
    ) async {
      final m = Mundo791(cuenta: EstadoCuenta.suspendida);
      m.datos.respuestas
        ..clear()
        ..add(const Left(FailureDatosLocalesIlegibles()));
      await montar791(tester, m);

      await abrir791(tester, m);

      expect(k791('borrar_datos_sin_conteo'), findsOneWidget);
      expect(k791('borrar_datos_reintentar_conteo'), findsOneWidget);
      expect(find.text(_suspendida), findsNothing);
    });

    testWidgets(
      'también si llega por Configuración («Ir a Configuración» de la cuenta suspendida)',
      (tester) async {
        final m = _mundo(pendientes: 4, cuenta: EstadoCuenta.suspendida);
        await montar791(tester, m);
        await tocar791(tester, k791('espera_configuracion'));

        await tocar791(tester, k791('configuracion_eliminar_cuenta'));

        expect(find.text(_suspendida), findsOneWidget);
        expect(k791('borrar_datos_sincronizar'), findsNothing);
      },
    );

    testWidgets(
      'una cuenta activa con pendientes sigue viendo «Sincronizar ahora» y no el aviso de '
      'la suspendida',
      (tester) async {
        final m = _mundo(pendientes: 4);
        await montar791(tester, m);

        await abrir791(tester, m);

        expect(find.text(_suspendida), findsNothing);
        expect(k791('borrar_datos_sincronizar'), findsOneWidget);
        expect(find.textContaining('Tenés 4 operaciones sin sincronizar'), findsOneWidget);
      },
    );

    testWidgets('«Borrar datos locales» de una cuenta suspendida no cambia: ahí no se da de baja', (
      tester,
    ) async {
      final m = _mundo(pendientes: 4, cuenta: EstadoCuenta.suspendida);
      await montar791(tester, m);
      await tocar791(tester, k791('espera_configuracion'));

      await _abrirBorrarDatos(tester);

      expect(find.text(_suspendida), findsNothing);
      expect(k791('borrar_datos_sincronizar'), findsOneWidget);
    });
  });

  group(
    '«Ir al estado de sincronización» en el aviso de operaciones rechazadas (QA de #807, P2)',
    () {
      /// Después de «Sincronizar ahora» quedan 2 operaciones rechazadas: no se destraban sincronizando.
      Future<Mundo791> rechazadas(WidgetTester tester, {required bool eliminar}) async {
        final m = _mundo(pendientes: 2);
        final telefono = TelefonoSync();
        await montar791(
          tester,
          m,
          extra: [
            servicioSincronizacionProvider.overrideWithValue(telefono.servicio),
            ...telefono.overridesSinConexion,
          ],
        );
        if (eliminar) {
          await abrir791(tester, m);
        } else {
          await _abrirBorrarDatos(tester);
        }
        await tocar791(tester, k791('borrar_datos_sincronizar'));
        return m;
      }

      for (final eliminar in [true, false]) {
        final flujo = eliminar ? '«Eliminar mi cuenta»' : '«Borrar datos locales»';

        testWidgets(
          'en $flujo, después de sincronizar con operaciones rechazadas, el aviso dice qué '
          'hacer y deja el botón a mano',
          (tester) async {
            await rechazadas(tester, eliminar: eliminar);

            expect(k791('borrar_datos_aviso_sync'), findsOneWidget);
            expect(find.textContaining('revisalas y corregilas'), findsOneWidget);
            expect(k791('borrar_datos_ir_a_sincronizacion'), findsOneWidget);
            expect(find.text('Ir al estado de sincronización'), findsOneWidget);
          },
        );

        testWidgets('en $flujo, el botón abre el estado de sincronización y al volver cuenta de '
            'nuevo', (tester) async {
          final m = await rechazadas(tester, eliminar: eliminar);
          final antes = m.datos.llamadasResumen;

          await tocar791(tester, k791('borrar_datos_ir_a_sincronizacion'));
          expect(find.byType(SincronizacionPage), findsOneWidget);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          expect(find.byType(SincronizacionPage), findsNothing);
          expect(k791('borrar_datos_resumen'), findsOneWidget);
          expect(m.datos.llamadasResumen, antes + 1, reason: 'lo corregido ya no bloquea');
        });

        testWidgets('en $flujo, un doble toque abre una sola pantalla', (tester) async {
          await rechazadas(tester, eliminar: eliminar);

          await tester.ensureVisible(k791('borrar_datos_ir_a_sincronizacion'));
          await tester.pump();
          await tester.tap(k791('borrar_datos_ir_a_sincronizacion'));
          await tester.tap(k791('borrar_datos_ir_a_sincronizacion'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.byType(SincronizacionPage), findsOneWidget);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(SincronizacionPage), findsNothing);
          expect(k791('borrar_datos_resumen'), findsOneWidget);
        });
      }

      testWidgets('antes de sincronizar el botón no está: el primer paso es «Sincronizar ahora»', (
        tester,
      ) async {
        final m = _mundo(pendientes: 2);
        await montar791(tester, m);

        await abrir791(tester, m);

        expect(k791('borrar_datos_sincronizar'), findsOneWidget);
        expect(k791('borrar_datos_ir_a_sincronizacion'), findsNothing);
      });

      testWidgets('si sincronizar falla (sin conexión), el aviso es el de la conexión y no manda a '
          'corregir nada', (tester) async {
        final m = _mundo(pendientes: 2);
        m.sync.respuesta = const Left(
          FailureServidor(mensaje: 'No pudimos sincronizar ahora. Revisá tu conexión.'),
        );
        await montar791(tester, m);
        await abrir791(tester, m);

        await tocar791(tester, k791('borrar_datos_sincronizar'));

        expect(find.textContaining('Revisá tu conexión'), findsOneWidget);
        expect(k791('borrar_datos_ir_a_sincronizacion'), findsNothing);
      });

      testWidgets('si sincronizar sale bien y no queda nada, ni aviso ni botón', (tester) async {
        final m = _mundo(pendientes: 2);
        m.sync.alSincronizar = () => _resumenes(m, [(pendientes: 0, fotos: 0)]);
        await montar791(tester, m);
        await abrir791(tester, m);

        await tocar791(tester, k791('borrar_datos_sincronizar'));

        expect(k791('borrar_datos_ir_a_sincronizacion'), findsNothing);
        expect(k791('borrar_datos_aviso_sync'), findsNothing);
      });

      testWidgets('texto al 200 % en 320×568: el botón se lee entero y se alcanza', (tester) async {
        final m = _mundo(pendientes: 2);
        final telefono = TelefonoSync();
        await montar791(
          tester,
          m,
          tamano: const Size(320, 568),
          escala: 2,
          extra: [
            servicioSincronizacionProvider.overrideWithValue(telefono.servicio),
            ...telefono.overridesSinConexion,
          ],
        );
        await abrir791(tester, m);
        await tocar791(tester, k791('borrar_datos_sincronizar'));

        await tester.ensureVisible(k791('borrar_datos_ir_a_sincronizacion'));
        await tester.pump();

        sinFallos791(tester);
        sinTextoCortado791(tester);
        expect(
          tester.getSize(k791('borrar_datos_ir_a_sincronizacion')).height,
          greaterThanOrEqualTo(48),
        );
      });
    },
  );
}
