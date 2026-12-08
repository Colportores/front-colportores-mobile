// Seguimiento de #854 (#856), HU-AUTH-006 «Logout sin conexión»: la revocación pendiente se reintenta
// con espera creciente aunque no cambie el tipo de conexión, y al volver la app al frente; un error
// pasajero del servidor no la tira; y cuando por fin sale con el login a la vista, el aviso 16A·05 pasa
// a «Tu sesión se cerró por completo.». Con la app montada, como la ve la persona.
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

const avisoCompleto856 = 'Tu sesión se cerró por completo.';

final textoCompleto856 = find.descendant(of: aviso852, matching: find.text(avisoCompleto856));

/// La app pasa a segundo plano y vuelve al frente.
Future<void> irseYVolver856(WidgetTester tester) async {
  final ciclo = tester.binding;
  for (final estado in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    ciclo.handleAppLifecycleStateChanged(estado);
  }
  await tester.pump();
}

void main() {
  group('P1: reintento con espera y al volver la app al frente', () {
    testWidgets('Wi-Fi sin salida que se arregla solo, sin otro cambio de conexión: sale sola '
        'tras la espera', (tester) async {
      final m = await montar852(tester, conReintentoDeRevocacion: true);
      await cerrarSinSenal852(tester, m);
      m.monitor.controlador.add(TipoConexion.wifi);
      await tester.pump();
      expect(m.remote.revocaciones, isEmpty);

      m.remote.simularSinConexion = false;
      await tester.pump(SesionNotifier.esperasDeLaRevocacion.first);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(await m.pendientes.leer(), isEmpty);
      sinFallos852(tester);
    });

    testWidgets('la espera crece: sin señal no insiste cada pocos segundos', (tester) async {
      final m = await montar852(tester, conReintentoDeRevocacion: true);
      await cerrarSinSenal852(tester, m);
      var intentosSinSenal = 0;
      // Cada intento sin señal deja pendiente y reprograma; contamos hasta cuándo se sostiene.
      for (final espera in SesionNotifier.esperasDeLaRevocacion) {
        await tester.pump(espera - const Duration(seconds: 1));
        expect(m.remote.revocaciones, isEmpty);
        await tester.pump(const Duration(seconds: 1));
        intentosSinSenal++;
      }
      expect(intentosSinSenal, SesionNotifier.esperasDeLaRevocacion.length);
      expect(await m.pendientes.leer(), isNotEmpty, reason: 'sigue guardada: nunca se pierde');

      m.remote.simularSinConexion = false;
      await tester.pump(SesionNotifier.esperasDeLaRevocacion.last);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(m.remote.revocaciones, hasLength(1));
    });

    testWidgets('al volver la app al frente la pendiente sale enseguida, sin esperar', (
      tester,
    ) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;
      expect(m.remote.revocaciones, isEmpty);

      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(await m.pendientes.leer(), isEmpty);
    });

    testWidgets('volver al frente varias veces seguidas no revoca dos veces', (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;

      await irseYVolver856(tester);
      await irseYVolver856(tester);
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
    });
  });

  group('P2: un error pasajero del servidor no tira la pendiente', () {
    testWidgets('con un 503 sigue guardada, se reintenta con espera y sale cuando el servidor '
        'vuelve', (tester) async {
      final m = await montar852(tester, conReintentoDeRevocacion: true);
      await cerrarSinSenal852(tester, m);
      m.remote
        ..simularSinConexion = false
        ..fallaAlRevocar = const ServidorException(status: 503);

      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(m.remote.revocaciones, isEmpty);
      expect(await m.pendientes.leer(), isNotEmpty, reason: 'un 503 no es «token rechazado»');
      expect(aviso852, findsOneWidget);
      expect(login852, findsOneWidget);

      m.remote.fallaAlRevocar = null;
      // El intento que falló (el de volver al frente) deja la espera siguiente, más larga.
      await tester.pump(SesionNotifier.esperasDeLaRevocacion[1]);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(await m.pendientes.leer(), isEmpty);
    });

    testWidgets('con un 403 (token vencido) se da por resuelta: ya no hay nada que revocar', (
      tester,
    ) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote
        ..simularSinConexion = false
        ..fallaAlRevocar = const ServidorException(status: 403, mensaje: 'bad_jwt');

      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(await m.pendientes.leer(), isEmpty);
      await tester.pump(const Duration(hours: 1));
      expect(await m.pendientes.leer(), isEmpty);
    });
  });

  group('P6: el aviso pasa a «Tu sesión se cerró por completo.»', () {
    testWidgets('con el login a la vista, cuando la revocación sale, el aviso cambia', (
      tester,
    ) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      expect(find.text(avisoSinConexion852), findsOneWidget);

      m.remote.simularSinConexion = false;
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(textoCompleto856, findsOneWidget);
      expect(find.text(avisoSinConexion852), findsNothing, reason: 'ya no «se va a cerrar»');
      expect(bordeDiscontinuo852, findsNothing, reason: 'ya no es el estado «sin conexión»');
      expect(login852, findsOneWidget);
      sinFallos852(tester);
    });

    testWidgets('se puede cerrar con la ✕ y no vuelve', (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(cerrarAviso852, findsOneWidget);

      await tocar791(tester, cerrarAviso852);
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(aviso852, findsNothing);
      sinFallos852(tester);
    });

    testWidgets('el cambio se anuncia a quien usa lector de pantalla (región viva con el texto)', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      final nodo = tester.getSemantics(
        find
            .ancestor(
              of: aviso852,
              matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.liveRegion == true,
              ),
            )
            .first,
      );
      expect(nodo.label, contains(avisoCompleto856));
      semantica.dispose();
    });

    testWidgets('si la persona está en «¿Olvidaste tu contraseña?», la pantalla no se mueve y al '
        'volver al login el aviso ya está actualizado', (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      await tocar791(tester, k791('login_olvidaste_clave'));
      expect(login852, findsNothing);

      m.remote.simularSinConexion = false;
      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(login852, findsNothing, reason: 'no la sacó de la pantalla en la que estaba');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(login852, findsOneWidget);
      expect(textoCompleto856, findsOneWidget);
    });

    testWidgets('mientras sigue pendiente, el aviso no cambia', (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);

      await irseYVolver856(tester);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(find.text(avisoSinConexion852), findsOneWidget);
      expect(textoCompleto856, findsNothing);
    });

    testWidgets('si la persona entra de nuevo, no queda aviso (ni el de «cerró por completo»)', (
      tester,
    ) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;
      await tester.enterText(k791('login_email'), correo791);
      await tester.enterText(k791('login_password'), password791);
      await tester.pump();
      await tocar791(tester, k791('login_enviar'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(login852, findsNothing, reason: 'entró');
      expect(m.remote.revocaciones, hasLength(1));
      expect(find.text(avisoCompleto856), findsNothing);
    });

    for (final (nombre, tamano, escala, oscuro) in [
      ('320x568 al 200 %', const Size(320, 568), 2.0, false),
      ('en modo oscuro', chico791, 1.0, true),
    ]) {
      testWidgets('se ve entero $nombre', (tester) async {
        final m = await montar852(tester, tamano: tamano, escala: escala, oscuro: oscuro);
        await cerrarSinSenal852(tester, m);
        m.remote.simularSinConexion = false;
        await irseYVolver856(tester);
        await tester.pumpAndSettle(const Duration(seconds: 2));

        await tester.ensureVisible(textoCompleto856);
        await tester.pump();
        expect(textoCompleto856, findsOneWidget);
        sinFallos852(tester);
      });
    }
  });

  group('con una pendiente que el aviso no mira', () {
    testWidgets('con la app abierta de nuevo (sin aviso en pantalla) la revocación sale y no '
        'inventa un aviso', (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      m.remote.simularSinConexion = false;

      await reabrir852(tester, m);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(aviso852, findsNothing, reason: 'el aviso del cierre era de la app anterior');
    });
  });
}
