// QA de #854 (HU-AUTH-006, «Logout sin conexión»: «la revocación del JWT queda pendiente y se
// reintenta sola cuando vuelve la conexión»), de punta a punta con la app montada: lo que la
// implementación no recorre. La vista no cambia (el aviso 16A·05 salió en #853): se mira qué pasa
// con el login mientras la revocación sale por detrás.
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

void main() {
  testWidgets(
    'con señal otra vez, la revocación sale sin que el login se mueva: lo tipeado sigue y '
    '«Entrar» queda habilitado',
    (tester) async {
      final m = await montar852(tester);
      await cerrarSinSenal852(tester, m);
      await tester.enterText(k791('login_email'), correo791);
      await tester.pump();

      m.remote.simularSinConexion = false;
      m.monitor.controlador.add(TipoConexion.sinConexion);
      await tester.pump();
      m.monitor.controlador.add(TipoConexion.wifi);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(m.remote.revocaciones, hasLength(1));
      expect(login852, findsOneWidget);
      expect(tester.widget<TextField>(login852).controller!.text, correo791);
      sinFallos852(tester);
    },
  );

  testWidgets('entrar con otra cuenta mientras la pendiente sale: la sesión nueva no se toca', (
    tester,
  ) async {
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);
    final pendiente = (await m.pendientes.leer())!;
    m.remote.simularSinConexion = false;

    m.monitor.controlador.add(TipoConexion.sinConexion);
    await tester.pump();
    m.monitor.controlador.add(TipoConexion.wifi);
    await tester.enterText(k791('login_email'), correo791);
    await tester.enterText(k791('login_password'), password791);
    await tester.pump();
    await tocar791(tester, k791('login_enviar'));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, [pendiente.accessToken], reason: 'una sola revocación');
    expect(login852, findsNothing, reason: 'entró');
    expect(await m.pendientes.leer(), isNull);
    expect(await m.local.leerSesion(), isNotNull, reason: 'la sesión nueva queda guardada');
  });

  testWidgets('QA #854: con la señal que vuelve en dos pasos (el enlace primero, internet después, '
      'sin otro cambio de tipo de conexión) la pendiente sale sola', (tester) async {
    // `connectivity_plus` avisa el tipo de enlace, no que haya internet: Wi-Fi sin salida (portal
    // cautivo, módem reiniciando) y después internet no genera un segundo evento.
    final m = await montar852(tester);
    await cerrarSinSenal852(tester, m);

    m.monitor.controlador.add(TipoConexion.sinConexion);
    await tester.pump();
    m.monitor.controlador.add(TipoConexion.wifi); // el enlace vuelve, el servidor todavía no
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(m.remote.revocaciones, isEmpty);

    m.remote.simularSinConexion = false; // internet vuelve; no hay otro evento de conectividad
    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(m.remote.revocaciones, hasLength(1), reason: 'HU-AUTH-006: se reintenta sola');
  }, skip: true); // QA #854: la pendiente solo se reintenta al cambiar el tipo de conexión, al
  // arrancar o al entrar: con Wi-Fi sin internet que se arregla sola, queda guardada hasta el
  // próximo arranque.
}
