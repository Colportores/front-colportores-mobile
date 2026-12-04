// La agenda en modo oscuro (#838, vistas 22, 23 y 39): la lista, el detalle, «Modificar», «Agendar»,
// «Cancelar», «Dónde se cobra», las cuotas y la entrevista dibujan sus tarjetas, bordes, chips y avisos
// con los tokens del tema, no con la paleta clara. Se recorren los estados de cada canvas.
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart'
    show InsigniaEstadoCasa;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_agenda_148_arnes.dart' as lista show Estado148, llegarA, usarFuentesReales;
import '../helpers/qa_agenda_campania_508_arnes.dart' show Estado508, llegarA508;
import '../helpers/qa_cuotas_desde_agenda_580_arnes.dart' show Estado580, llegarA580;
import '../helpers/qa_vista22_cobranza_152_arnes.dart' show estados152;
import '../helpers/qa_vista23_408_arnes.dart'
    as agendar
    show Estado408, llegarA, usarFuentesReales408;
import '../helpers/qa_vista23_409_arnes.dart' show Estado409, llegarA409;
import '../helpers/qa_vista23_455_arnes.dart' show Estado455, llegarA455;
import '../helpers/qa_vista39_450_arnes.dart'
    as entrevista
    show Estado39, llegar, usarFuentesReales;
import '../helpers/qa_vista39_513_arnes.dart' show Estado513, llegarA513;
import '../helpers/tema_oscuro_838_arnes.dart';

/// La insignia del estado de la casa copia el marcador del mapa (navy con el `$` de «cobranza
/// pendiente»): lo dibujado como la cartografía no cambia con el tema (decisión de #840).
final _insigniaDelMapa = find.byType(InsigniaEstadoCasa);

void main() {
  // La guía de contraste de Flutter lee la captura: con las fuentes reales da falsos negativos.
  lista.usarFuentesReales = false;
  agendar.usarFuentesReales408 = false;
  entrevista.usarFuentesReales = false;

  // Vista 23 B: la lista de la pestaña «Agenda» (23B·01 a 23B·09 y los estados que el canvas no dibuja).
  for (final e in lista.Estado148.values) {
    probarClaroYOscuro838(
      'agenda lista ${e.rotulo}',
      (t) => lista.llegarA(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Y la lista de la campaña con «Ver más», filtros y la hoja «Estado».
  for (final e in Estado508.values) {
    probarClaroYOscuro838(
      'agenda campaña ${e.rotulo}',
      (t) => llegarA508(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 23 A: agendar una visita.
  for (final e in agendar.Estado408.values) {
    probarClaroYOscuro838(
      'agendar visita ${e.rotulo}',
      (t) => agendar.llegarA(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 23 C: el detalle y «Modificar agenda».
  for (final e in Estado409.values) {
    probarClaroYOscuro838(
      'detalle y modificar ${e.rotulo}',
      (t) => llegarA409(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 23 C: cancelar la agenda.
  for (final e in Estado455.values) {
    probarClaroYOscuro838(
      'cancelar agenda ${e.rotulo}',
      (t) => llegarA455(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 22 B, C y D: «Dónde se cobra» y la cobranza agendada desde la casa.
  for (final MapEntry(key: nombre, value: montar) in estados152.entries) {
    probarClaroYOscuro838(
      'dónde se cobra $nombre',
      (t) => montar(t, telefono838, 1),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 39 R·02 y R·03: la fecha sugerida y la hora acordada.
  for (final e in Estado513.values) {
    probarClaroYOscuro838(
      'fecha sugerida ${e.rotulo}',
      (t) => llegarA513(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 23 C: el detalle de una cuota, con «Ver las cuotas».
  for (final e in Estado580.values) {
    probarClaroYOscuro838(
      'cuota desde la agenda ${e.rotulo}',
      (t) => llegarA580(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
  // Vista 39 R·05, R·06 y R·07: la entrevista en curso y cómo terminó.
  for (final e in entrevista.Estado39.values) {
    probarClaroYOscuro838(
      'entrevista ${e.rotulo}',
      (t) => entrevista.llegar(t, e, tamano: telefono838),
      salvo: _insigniaDelMapa,
    );
  }
}
