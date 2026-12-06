// QA #838 (PR #849): el tema oscuro de agenda, notificaciones, cuenta, pedidos y transferencias, mirado
// con la pantalla ALTA. Los tests del PR montan a 390x844: lo que queda debajo del pliegue no entra en
// la captura que lee `textContrastGuideline` ni en la lista perezosa. Acá cada estado se monta a
// 390x2600 para ver el contenido entero en oscuro: ningún color claro fijo, ningún relleno claro grande
// (una «isla» blanca sobre el fondo oscuro) y contraste AA del texto.
import 'dart:async';

import 'package:colportores_mobile/features/cuenta/domain/entities/alquiler.dart'
    show EstadoDePagoDeAlquiler;
import 'package:colportores_mobile/features/cuenta/domain/entities/detalle_de_mi_plata.dart'
    show DetalleDeMiPlata;
import 'package:colportores_mobile/features/cuenta/presentation/widgets/piezas_mi_plata.dart'
    show CategoriaDeMiPlata;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_hoja_casa.dart'
    show FilaPersonaDeLaCasa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart'
    show InsigniaEstadoCasa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_ubicacion_alternativa.dart'
    show TarjetaAlternativa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/visitas_agendadas_de_la_casa.dart'
    show FilaVisitaAgendada;
import 'package:colportores_mobile/features/notificaciones/presentation/pages/pedido_permiso_notificaciones_page.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/alquiler_arnes.dart';
import '../helpers/cuenta_arnes.dart';
import '../helpers/deuda_casa_arnes.dart';
import '../helpers/notificaciones_arnes.dart';
import '../helpers/qa_agenda_148_arnes.dart' as lista show Estado148, llegarA, usarFuentesReales;
import '../helpers/qa_agenda_campania_508_arnes.dart' show Estado508, llegarA508;
import '../helpers/qa_centro_notificaciones_156_arnes.dart' show EstadoCentro, llevarAlEstado;
import '../helpers/qa_cuotas_desde_agenda_580_arnes.dart' show Estado580, llegarA580;
import '../helpers/qa_llegada_tardia_820_estados.dart' show estados820;
import '../helpers/qa_no_se_envio_748_estados.dart' show estados748;
import '../helpers/qa_pedido_fechas_805_estados.dart' show estados805;
import '../helpers/qa_tema_oscuro_838_arnes.dart';
import '../helpers/qa_vista22_cobranza_152_arnes.dart' show estados152;
import '../helpers/qa_vista23_408_arnes.dart'
    as agendar
    show Estado408, llegarA, usarFuentesReales408;
import '../helpers/qa_vista23_409_arnes.dart' show Estado409, llegarA409;
import '../helpers/qa_vista23_455_arnes.dart' show Estado455, llegarA455;
import '../helpers/qa_vista24_alarmas_510_arnes.dart' show Estado617, llevarAlEstado617;
import '../helpers/qa_vista24_avisos_516_arnes.dart' show Estado736, llevarAlEstado736;
import '../helpers/qa_vista33_deuda_441_arnes.dart';
import '../helpers/qa_vista37_387_estados.dart' show estados37;
import '../helpers/qa_vista37_autorizado_842_estados.dart' show estados842;
import '../helpers/qa_vista39_450_arnes.dart'
    as entrevista
    show Estado39, llegar, usarFuentesReales;
import '../helpers/qa_vista39_513_arnes.dart' show Estado513, llegarA513;
import '../helpers/qa_vista40_512_arnes.dart';
import '../helpers/qa_volver_a_confirmar_813_estados.dart' show estados813;
import '../helpers/tema_oscuro_838_arnes.dart';

/// El teléfono de la guía, pero alto: todo el contenido de una pantalla larga entra a la vista.
const _alto = Size(390, 2600);

const _tamanoAlto = (nombre: '390x2600', ancho: 390.0, alto: 2600.0);

/// Las piezas del mapa que la agenda reutiliza (siguen claras hasta #840 / PR #848, lo dice el PR).
final _delMapa = find.byWidgetPredicate(
  (w) =>
      w is InsigniaEstadoCasa ||
      w is TarjetaAlternativa ||
      w is FilaVisitaAgendada ||
      w is FilaPersonaDeLaCasa,
);

bool _esDelMapa(String artboard) =>
    artboard.startsWith('22C·01') ||
    artboard.startsWith('22D·01') ||
    artboard.startsWith('22C·04 selector') ||
    artboard.startsWith('22C·04 falla');

void probarOscuroAlto(
  String pantalla,
  Future<void> Function(WidgetTester tester) montar, {
  Finder? salvo,
  bool contraste = true,
}) {
  testWidgets('QA #838: dada la pantalla $pantalla en modo oscuro y alta, cuando se ve entera, '
      'entonces no queda nada claro fijo y el texto cumple AA', (tester) async {
    usarTemaOscuroEnElTest();
    final semantica = tester.ensureSemantics();
    await montar(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(coloresClarosEnPantalla(tester, salvo: salvo), isEmpty, reason: 'colores claros fijos');
    expect(islasClaras(tester, salvo: salvo), isEmpty, reason: 'rellenos claros grandes');
    if (contraste) await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantica.dispose();
  });
}

void main() {
  lista.usarFuentesReales = false;
  agendar.usarFuentesReales408 = false;
  entrevista.usarFuentesReales = false;

  // Agenda (23, 22, 39).
  for (final e in lista.Estado148.values) {
    probarOscuroAlto(
      'agenda lista ${e.rotulo}',
      (t) => lista.llegarA(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in Estado508.values) {
    probarOscuroAlto(
      'agenda campaña ${e.rotulo}',
      (t) => llegarA508(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in agendar.Estado408.values) {
    probarOscuroAlto(
      'agendar visita ${e.rotulo}',
      (t) => agendar.llegarA(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in Estado409.values) {
    probarOscuroAlto(
      'detalle y modificar ${e.rotulo}',
      (t) => llegarA409(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in Estado455.values) {
    probarOscuroAlto(
      'cancelar agenda ${e.rotulo}',
      (t) => llegarA455(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final MapEntry(key: nombre, value: montar) in estados152.entries) {
    if (_esDelMapa(nombre)) continue;
    probarOscuroAlto('dónde se cobra $nombre', (t) => montar(t, _alto, 1), salvo: _delMapa);
  }
  for (final e in Estado513.values) {
    probarOscuroAlto(
      'fecha sugerida ${e.rotulo}',
      (t) => llegarA513(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in Estado580.values) {
    probarOscuroAlto(
      'cuota desde la agenda ${e.rotulo}',
      (t) => llegarA580(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }
  for (final e in entrevista.Estado39.values) {
    probarOscuroAlto(
      'entrevista ${e.rotulo}',
      (t) => entrevista.llegar(t, e, tamano: _alto),
      salvo: _delMapa,
    );
  }

  // Notificaciones (24).
  probarOscuroAlto('pedido del permiso 24A·01', (t) async {
    await abrirPantalla(t, Telefono(), const PedidoPermisoNotificacionesPage());
  });
  probarOscuroAlto('pedido del permiso 24A·02 esperando al sistema', (t) async {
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
  for (final e in EstadoCentro.values) {
    probarOscuroAlto(
      'centro ${e.rotulo}',
      (t) => llevarAlEstado(t, e, tamano: _tamanoAlto, escala: 1),
    );
  }
  for (final e in Estado736.values) {
    probarOscuroAlto(
      'preferencias ${e.rotulo}',
      (t) => llevarAlEstado736(t, e, tamano: _tamanoAlto, escala: 1),
    );
  }
  for (final e in Estado617.values) {
    probarOscuroAlto(
      'alarmas ${e.rotulo}',
      (t) => llevarAlEstado617(t, e, tamano: _tamanoAlto, escala: 1),
    );
  }

  // Cuenta (33, 38C).
  for (final e in EstadoQa33A.values) {
    probarOscuroAlto('cuenta ${e.name}', (t) => montarCuentaEnEstado(t, e, tamano: _alto));
  }
  probarOscuroAlto(
    'cuenta con depositado',
    (t) =>
        montarCuentaEnEstado(t, EstadoQa33A.conDeuda, tamano: _alto, resumen: resumenConDepositado),
  );
  for (final c in CategoriaDeMiPlata.values) {
    probarOscuroAlto(
      'mi plata ${c.name}',
      (t) => montarMiPlata(
        t,
        RepositorioDeDetalleControlable(inicial: detalleDelCanvas),
        abierta: c,
        tamano: _alto,
      ),
    );
  }
  // Los estados de «Mi plata» y de «Mi alquiler» que los tests del PR no recorren (33C·03 y 38C·04).
  for (final c in [CategoriaDeMiPlata.enMano, CategoriaDeMiPlata.porCobrar]) {
    probarOscuroAlto(
      'mi plata ${c.name} sin movimientos (33C·03)',
      (t) => montarMiPlata(
        t,
        RepositorioDeDetalleControlable(inicial: DetalleDeMiPlata.vacio),
        abierta: c,
        tamano: _alto,
      ),
    );
  }
  probarOscuroAlto(
    'mi plata cargando',
    (t) => montarMiPlata(t, RepositorioDeDetalleControlable(), tamano: _alto),
  );
  probarOscuroAlto(
    'mi plata con error',
    (t) =>
        montarMiPlata(t, RepositorioDeDetalleControlable()..fallaAlSuscribir = true, tamano: _alto),
  );
  probarOscuroAlto(
    'alquiler sin alquiler en la campaña (38C·04)',
    (t) => montarAlquiler(
      t,
      RepositorioDeAlquilerControlable(inicial: alquilerCon(const [])),
      tamano: _alto,
    ),
  );
  probarOscuroAlto(
    'alquiler sin conexión (38C·05)',
    (t) => montarAlquiler(
      t,
      RepositorioDeAlquilerControlable(
        inicial: alquilerCon(alquilerDelCanvas.campanias, bajadoEn: DateTime(2026, 11, 21, 21)),
      ),
      tamano: _alto,
      conexion: TipoConexion.sinConexion,
    ),
  );
  probarOscuroAlto(
    'alquiler con lo pagado de más (#753)',
    (t) => montarAlquiler(
      t,
      RepositorioDeAlquilerControlable(
        inicial: alquilerCon([
          campaniaCon(pagos: [pagoDe(6000)]),
        ], trasladado: 1500),
      ),
      tamano: _alto,
    ),
  );
  probarOscuroAlto(
    'alquiler con pagos rechazado y devuelto',
    (t) => montarAlquiler(
      t,
      RepositorioDeAlquilerControlable(
        inicial: alquilerCon([
          campaniaCon(
            pagos: [
              pagoDe(2000, estado: EstadoDePagoDeAlquiler.rechazado, motivo: 'Foto borrosa'),
              pagoDe(3000, estado: EstadoDePagoDeAlquiler.devuelto),
              pagoDe(1000, estado: EstadoDePagoDeAlquiler.porValidar),
            ],
          ),
        ]),
      ),
      tamano: _alto,
    ),
  );
  for (final e in EstadoQa33B.values) {
    probarOscuroAlto(
      'deuda ${e.name}',
      (t) => repoEnEstado(
        t,
        e,
        (repo, conexion) => montarDeuda(t, repo, tamano: _alto, conexion: conexion),
      ),
    );
  }
  final alquileres = {
    'por pagar': alquilerDelCanvas,
    'con un pago por validar': alquilerConPorValidar,
    'pagado': alquilerPagado,
    'de baja por decidir': alquilerDeBajaPorDecidir,
  };
  for (final MapEntry(key: nombre, value: alquiler) in alquileres.entries) {
    probarOscuroAlto(
      'alquiler $nombre',
      (t) => montarAlquiler(t, RepositorioDeAlquilerControlable(inicial: alquiler), tamano: _alto),
    );
  }

  // Pedidos (37).
  for (final MapEntry(key: nombre, value: montar) in estados37.entries) {
    probarOscuroAlto('pedidos $nombre', (t) => montar(t, _alto, 1));
  }
  for (final MapEntry(key: nombre, value: montar) in estados842.entries) {
    probarOscuroAlto('pedido autorizado $nombre', (t) => montar(t, _alto, 1));
  }
  for (final MapEntry(key: nombre, value: montar) in estados805.entries) {
    probarOscuroAlto('pedido con fechas $nombre', (t) => montar(t, _alto, 1));
  }
  for (final MapEntry(key: nombre, value: montar) in estados748.entries) {
    probarOscuroAlto('pedido que no se envió $nombre', (t) => montar(t, _alto, 1));
  }
  for (final MapEntry(key: nombre, value: montar) in estados813.entries) {
    probarOscuroAlto('volver a confirmar $nombre', (t) => montar(t, _alto, 1));
  }
  for (final MapEntry(key: nombre, value: montar) in estados820.entries) {
    probarOscuroAlto('llegó tarde $nombre', (t) => montar(t, _alto, 1));
  }

  // Transferencias (40 A y B).
  for (final estado in estados512) {
    probarOscuroAlto(
      'transferencias ${estado.id} ${estado.rotulo}',
      (t) => estado.armar(t, _alto, 1),
    );
  }
}
