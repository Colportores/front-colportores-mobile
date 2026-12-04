// Las notificaciones en modo oscuro (#838, vista 24): el pedido del permiso, el centro, las preferencias,
// los avisos del servidor, el aviso de las alarmas y el aviso sutil de una push con la app abierta
// dibujan sus tarjetas, bordes, chips y avisos con los tokens del tema, no con la paleta clara.
import 'dart:async';

import 'package:colportores_mobile/features/notificaciones/domain/entities/destino_notificacion.dart';
import 'package:colportores_mobile/features/notificaciones/domain/entities/notificacion.dart';
import 'package:colportores_mobile/features/notificaciones/domain/entities/tipo_notificacion.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/pages/pedido_permiso_notificaciones_page.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/widgets/aviso_notificaciones.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/widgets/aviso_push_en_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/notificaciones_arnes.dart';
import '../helpers/qa_centro_notificaciones_156_arnes.dart' show EstadoCentro, llevarAlEstado;
import '../helpers/qa_vista24_alarmas_510_arnes.dart' show Estado617, llevarAlEstado617;
import '../helpers/qa_vista24_avisos_516_arnes.dart' show Estado736, llevarAlEstado736;
import '../helpers/tema_de_prueba.dart';
import '../helpers/tema_oscuro_838_arnes.dart';

const _tamano = (nombre: '390x844', ancho: 390.0, alto: 844.0);

Notificacion _aviso(TipoNotificacion tipo, {String? detalle, DestinoNotificacion? destino}) =>
    Notificacion(
      id: 'a-${tipo.name}',
      tipo: tipo,
      titulo: 'Cobranza a las 16:00',
      detalle: detalle,
      destino: destino,
      recibidaEn: DateTime.utc(2026, 11, 9, 15, 30),
    );

Future<void> _montarAvisoPush(WidgetTester tester, Notificacion aviso) async {
  tester.view
    ..physicalSize = telefono838
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaDeLasPruebas(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: AvisoPushEnApp(aviso: aviso, onAbrir: () {}, onCerrar: () {}),
          ),
        ),
      ),
    ),
  );
}

Future<void> _montarAviso(WidgetTester tester, TonoAviso tono, {String? accion}) async {
  tester.view
    ..physicalSize = telefono838
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaDeLasPruebas(),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: AvisoNotificaciones(
            tono: tono,
            texto: 'Las notificaciones están apagadas. No te van a llegar los recordatorios.',
            textoAccion: accion,
            onAccion: accion == null ? null : () {},
            onCerrar: () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  // Vista 24 A: el pedido del permiso en el primer ingreso.
  probarClaroYOscuro838('pedido del permiso 24A·01', (t) async {
    await abrirPantalla(t, Telefono(), const PedidoPermisoNotificacionesPage());
  });
  probarClaroYOscuro838('pedido del permiso 24A·02 esperando al sistema', (t) async {
    final telefono = Telefono();
    telefono.sistema.dialogoAbierto = Completer<void>();
    await abrirPantalla(t, telefono, const PedidoPermisoNotificacionesPage());
    await t.tap(pedidoActivar);
    await t.pump();
    addTearDown(() {
      final abierto = telefono.sistema.dialogoAbierto!;
      if (!abierto.isCompleted) abierto.complete();
    });
  });
  probarClaroYOscuro838('pedido del permiso con error al pedir', (t) async {
    final telefono = Telefono()..sistema.fallaAlPedir = true;
    await abrirPantalla(t, telefono, const PedidoPermisoNotificacionesPage());
    await t.tap(pedidoActivar);
    await t.pump();
    await t.pumpAndSettle();
  });

  // Los avisos de la vista 24: informa, advierte y falla.
  for (final tono in TonoAviso.values) {
    probarClaroYOscuro838('aviso ${tono.name}', (t) => _montarAviso(t, tono));
    probarClaroYOscuro838(
      'aviso ${tono.name} con acción',
      (t) => _montarAviso(t, tono, accion: 'Ir a configuración'),
    );
  }

  // Vista 24 C: el centro de notificaciones en cada estado.
  for (final e in EstadoCentro.values) {
    probarClaroYOscuro838(
      'centro ${e.rotulo}',
      (t) => llevarAlEstado(t, e, tamano: _tamano, escala: 1),
    );
  }

  // Vista 24 B: preferencias y avisos del servidor en cada estado.
  for (final e in Estado736.values) {
    probarClaroYOscuro838(
      'preferencias ${e.rotulo}',
      (t) => llevarAlEstado736(t, e, tamano: _tamano, escala: 1),
    );
  }

  // El aviso de las alarmas exactas y las preferencias con él.
  for (final e in Estado617.values) {
    probarClaroYOscuro838(
      'alarmas ${e.rotulo}',
      (t) => llevarAlEstado617(t, e, tamano: _tamano, escala: 1),
    );
  }

  // Vista 24 C·08: el aviso sutil de una push con la app abierta, de cada tipo.
  for (final tipo in TipoNotificacion.values) {
    probarClaroYOscuro838(
      'aviso push en la app ${tipo.name}',
      (t) => _montarAvisoPush(t, _aviso(tipo, destino: const DestinoAgenda('x'))),
    );
  }
  probarClaroYOscuro838(
    'aviso push en la app con detalle',
    (t) => _montarAvisoPush(
      t,
      _aviso(TipoNotificacion.ticketRechazado, detalle: 'Av. Italia 2810, apto. 1204'),
    ),
  );
}
