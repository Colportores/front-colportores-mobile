// Los pedidos en modo oscuro (#838, vista 37): pedir, «Mis pedidos», el detalle, «Confirmar lo recibido»
// y «Falta llegar» dibujan sus tarjetas, bordes, chips y avisos con los tokens del tema, no con la
// paleta clara. Se recorren los estados de cada canvas.

import '../helpers/qa_llegada_tardia_820_estados.dart' show estados820;
import '../helpers/qa_llegada_tardia_823_arnes.dart' show con823;
import '../helpers/qa_llegada_tardia_823_estados.dart' show estados823;
import '../helpers/qa_no_se_envio_748_estados.dart' show estados748;
import '../helpers/qa_pedido_fechas_805_estados.dart' show estados805;
import '../helpers/qa_vista37_387_estados.dart' show estados37;
import '../helpers/qa_vista37_autorizado_842_estados.dart' show estados842;
import '../helpers/qa_volver_a_confirmar_813_estados.dart' show estados813;
import '../helpers/tema_oscuro_838_arnes.dart';

void main() {
  // Vista 37 A, B y C: armar, enviar, lista, detalle y confirmar.
  for (final MapEntry(key: nombre, value: montar) in estados37.entries) {
    probarClaroYOscuro838('pedidos $nombre', (t) => montar(t, telefono838, 1));
  }
  // Un pedido autorizado se confirma sin «En camino» (#842).
  for (final MapEntry(key: nombre, value: montar) in estados842.entries) {
    probarClaroYOscuro838('pedido autorizado $nombre', (t) => montar(t, telefono838, 1));
  }
  // Fechas y rechazo del pedido (#805).
  for (final MapEntry(key: nombre, value: montar) in estados805.entries) {
    probarClaroYOscuro838('pedido con fechas $nombre', (t) => montar(t, telefono838, 1));
  }
  // «No se envió» (#748).
  for (final MapEntry(key: nombre, value: montar) in estados748.entries) {
    probarClaroYOscuro838('pedido que no se envió $nombre', (t) => montar(t, telefono838, 1));
  }
  // «Volver a confirmar» (#813).
  for (final MapEntry(key: nombre, value: montar) in estados813.entries) {
    probarClaroYOscuro838('volver a confirmar $nombre', (t) => montar(t, telefono838, 1));
  }
  // «Llegó tarde» (#820).
  for (final MapEntry(key: nombre, value: montar) in estados820.entries) {
    probarClaroYOscuro838('llegó tarde $nombre', (t) => montar(t, telefono838, 1));
  }
  // «Falta llegar» cableado (#823): sobre una base real.
  for (final MapEntry(key: nombre, value: estado) in estados823.entries) {
    probarConEntorno838('falta llegar $nombre', (t, comprobar) async {
      await con823(
        t,
        estado.pantalla,
        (m) async {
          await estado.preparar?.call(t);
          await t.pump(const Duration(milliseconds: 600));
          await comprobar();
        },
        tamano: telefono838,
        sembrar: estado.sembrar,
      );
    });
  }
}
