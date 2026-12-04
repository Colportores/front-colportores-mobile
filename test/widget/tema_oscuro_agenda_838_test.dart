// La agenda en modo oscuro (#838, vistas 22, 23 y 39): la lista, el detalle, «Modificar», «Agendar»,
// «Cancelar», «Dónde se cobra», las cuotas y la entrevista dibujan sus tarjetas, bordes, chips y avisos
// con los tokens del tema, no con la paleta clara. Se recorren los estados de cada canvas.
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_hoja_casa.dart'
    show FilaPersonaDeLaCasa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart'
    show InsigniaEstadoCasa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_ubicacion_alternativa.dart'
    show TarjetaAlternativa;
import 'package:colportores_mobile/features/mapa/presentation/widgets/visitas_agendadas_de_la_casa.dart'
    show FilaVisitaAgendada;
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

/// Las piezas del mapa que la agenda reutiliza (la insignia de la casa, la tarjeta de «Dónde se cobra» y
/// las filas de la casa): su tema oscuro es el de #840 (vista 39, 22A y 05), no el de la agenda.
final _delMapa = find.byWidgetPredicate(
  (w) =>
      w is InsigniaEstadoCasa ||
      w is TarjetaAlternativa ||
      w is FilaVisitaAgendada ||
      w is FilaPersonaDeLaCasa,
);

/// Los artboards de «Dónde se cobra» que son pantallas del mapa (la hoja de la casa y el selector de la
/// ubicación alternativa): su tema oscuro es el de #840.
bool _esDelMapa(String artboard) =>
    artboard.startsWith('22C·01') ||
    artboard.startsWith('22D·01') ||
    artboard.startsWith('22C·04 selector') ||
    artboard.startsWith('22C·04 falla');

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
      salvo: _delMapa,
    );
  }
  // Y la lista de la campaña con «Ver más», filtros y la hoja «Estado».
  for (final e in Estado508.values) {
    probarClaroYOscuro838(
      'agenda campaña ${e.rotulo}',
      (t) => llegarA508(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 23 A: agendar una visita.
  for (final e in agendar.Estado408.values) {
    probarClaroYOscuro838(
      'agendar visita ${e.rotulo}',
      (t) => agendar.llegarA(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 23 C: el detalle y «Modificar agenda».
  for (final e in Estado409.values) {
    probarClaroYOscuro838(
      'detalle y modificar ${e.rotulo}',
      (t) => llegarA409(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 23 C: cancelar la agenda.
  for (final e in Estado455.values) {
    probarClaroYOscuro838(
      'cancelar agenda ${e.rotulo}',
      (t) => llegarA455(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 22 B, C y D: «Dónde se cobra» y la cobranza agendada desde la casa.
  for (final MapEntry(key: nombre, value: montar) in estados152.entries) {
    if (_esDelMapa(nombre)) continue;
    probarClaroYOscuro838(
      'dónde se cobra $nombre',
      (t) => montar(t, telefono838, 1),
      salvo: _delMapa,
    );
  }
  // Vista 39 R·02 y R·03: la fecha sugerida y la hora acordada.
  for (final e in Estado513.values) {
    probarClaroYOscuro838(
      'fecha sugerida ${e.rotulo}',
      (t) => llegarA513(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 23 C: el detalle de una cuota, con «Ver las cuotas».
  for (final e in Estado580.values) {
    probarClaroYOscuro838(
      'cuota desde la agenda ${e.rotulo}',
      (t) => llegarA580(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
  // Vista 39 R·05, R·06 y R·07: la entrevista en curso y cómo terminó.
  for (final e in entrevista.Estado39.values) {
    probarClaroYOscuro838(
      'entrevista ${e.rotulo}',
      (t) => entrevista.llegar(t, e, tamano: telefono838),
      salvo: _delMapa,
    );
  }
}
