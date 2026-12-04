// El mapa en modo oscuro (#840, 4 de 4 del tema oscuro): las hojas, las fichas, las listas y los avisos
// del área dibujan sus tarjetas, bordes, chips y avisos con los tokens del tema, no con la paleta
// clara. Cada pantalla y cada estado de los canvas de las vistas 03, 04, 05, 06, 09, 10, 11, 22A, 32B,
// 32E, 39 y 41 se monta en claro (captura) y en oscuro (captura + ningún color claro fijo + contraste
// AA del texto, con la guía de Flutter).
//
// Lo que queda fijo a propósito es lo que se dibuja sobre la cartografía, que sigue clara hasta la
// decisión «Mapa oscuro»: los marcadores y sus insignias de estado (lib-mapa), las zonas, la leyenda
// de «Referencias» y el aro de «fuera del área».
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_fuera_del_area.dart'
    show AroFueraDelArea;
import 'package:colportores_mobile/features/mapa/presentation/widgets/piezas_lista_ubicaciones.dart'
    show InsigniaEstadoCasa;
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/alta_ubicacion_qa_317_arnes.dart' as alta317;
import '../helpers/mapa_descargas_arnes.dart' as descargas;
import '../helpers/modificar_ubicacion_qa_307_arnes.dart' as modificar307;
import '../helpers/qa_agenda_148_arnes.dart' as agenda148 show usarFuentesReales;
import '../helpers/qa_depto_151_arnes.dart' as depto151;
import '../helpers/qa_ficha_persona_563_arnes.dart' as ficha563;
import '../helpers/qa_mapa_fuera_del_area_715_arnes.dart' as fuera715;
import '../helpers/qa_ubicacion_alternativa_145_arnes.dart' as alt145;
import '../helpers/qa_vista11_211_arnes.dart' as v211;
import '../helpers/qa_vista11_bajas_473_arnes.dart' as bajas473;
import '../helpers/qa_vista11_nota_depto_290_arnes.dart' as nota290;
import '../helpers/qa_vista39_411_arnes.dart' as quepaso411;
import '../helpers/qa_vista39_445_arnes.dart' as casa445;
import '../helpers/qa_vista39_446_arnes.dart' as historial446;
import '../helpers/qa_vista39_447_arnes.dart' as notas447;
import '../helpers/qa_vista39_452_arnes.dart' as deptos452;
import '../helpers/qa_vista39_591_arnes.dart' as cuota591;
import '../helpers/qa_vista39_661_arnes.dart' as conquien661;
import '../helpers/qa_vista39_669_arnes.dart' as alta669;
import '../helpers/qa_vista41_655_arnes.dart' as alta655;
import '../helpers/tema_oscuro_837_arnes.dart';
import 'mapa/baja_persona_arnes.dart' as bajapersona;
import 'mapa/hoja_con_quien_arnes.dart' as conquien;
import 'mapa/lista_ubicaciones_arnes.dart' as lista;
import 'mapa/mapa_agendados_407_arnes.dart' as agendados;
import 'mapa/mapa_ubicaciones_arnes.dart' as mapa;
import 'mapa/notas_persona_arnes.dart' as notaspersona;
import 'mapa/personas_arnes.dart' as personas;

typedef _Montar = Future<void> Function(WidgetTester tester);

/// Lo que a propósito no cambia con el tema: las insignias de estado de la casa (los colores y la
/// forma del mapa, de lib-mapa), la leyenda de «Referencias» (muestras de lo que el mapa dibuja) y el
/// aro de «fuera del área».
final _fijoDelMapa = find.byWidgetPredicate((w) {
  final nombre = w.runtimeType.toString();
  return w is InsigniaEstadoCasa || w is AroFueraDelArea || nombre.startsWith('_Muestra');
});

void main() {
  // El contraste se mide con la letra de prueba: con las fuentes reales da falsos negativos.
  alta655.usarFuentesReales655 = false;
  v211.usarFuentesReales211 = false;
  depto151.usarFuentesReales151 = false;
  deptos452.usarFuentesReales452 = false;
  ficha563.usarFuentesReales563 = false;
  agenda148.usarFuentesReales = false;

  final pantallas = <(String, _Montar)>[
    // Hoja «¿Qué pasó?» y los avisos «Guardado» con «Deshacer» (vista 39, C·06 y R·01).
    for (final e in quepaso411.Estado411.values)
      (
        'quepaso_${e.name}',
        (t) async {
          await quepaso411.llegarA411(t, e);
        },
      ),
    // La hoja de la casa arriba (C·02): persona, notas, avisos.
    for (final e in casa445.Estado445.values)
      (
        'casa_${e.name}',
        (t) async {
          await casa445.llegarA445(t, e);
        },
      ),
    // El historial (C·03 y C·04).
    for (final e in historial446.Estado446.values)
      (
        'historial_${e.name}',
        (t) async {
          await historial446.llegarA446(t, e);
        },
      ),
    // Las notas de la casa (C·05).
    for (final e in notas447.Estado447.values)
      (
        'notas_${e.name}',
        (t) async {
          await notas447.llegarA447(t, e);
        },
      ),
    // Los deptos de la casa (N·04, N·06, C·09 y C·10).
    for (final e in deptos452.Estado452.values)
      (
        'deptos_${e.name}',
        (t) async {
          await deptos452.llegarA452(t, e);
        },
      ),
    // La próxima visita y la cuota de la hoja, en el mapa (C·01) y arriba (C·02).
    for (final arriba in [false, true])
      for (final e in cuota591.Estado591.values)
        (
          'cuota_${arriba ? 'c02' : 'c01'}_${e.name}',
          (t) async {
            await cuota591.llegarA591(
              t,
              e,
              tamano: const Size(412, 915),
              escala: 1,
              arriba: arriba,
            );
          },
        ),
    // «¿A quién le vendés?» (R·04) y el alta de la persona desde la entrevista.
    // (Los estados con «otra entrevista en curso» muestran el aviso de la agenda: son de #838.)
    for (final e in conquien661.Estado661.values.where(
      (e) =>
          e != conquien661.Estado661.quePasoOtraEnCurso &&
          e != conquien661.Estado661.r05DesdeElAviso &&
          e != conquien661.Estado661.quePasoOtraVolvio,
    ))
      (
        'conquien_${e.name}',
        (t) async {
          await conquien661.llegarA661(t, e);
        },
      ),
    for (final e in [
      alta669.Estado669.altaDesdeR06,
      alta669.Estado669.altaDesdeR07,
      alta669.Estado669.altaConFalla,
      alta669.Estado669.altaConErrorDeNombre,
    ])
      (
        'altapersona_${e.name}',
        (t) async {
          await alta669.llegarA669(t, e);
        },
      ),
    // Los deptos de la vista 11: lista, alta, edición, baja y notas.
    for (final e in v211.EstadoV11.values)
      (
        'depto11_${e.name}',
        (t) async {
          await v211.llegarA(t, e);
        },
      ),
    for (final e in bajas473.EstadoBajas.values)
      (
        'bajas_${e.name}',
        (t) async {
          await bajas473.llegarABajas(t, e);
        },
      ),
    for (final e in nota290.Estado290.values)
      (
        'notadepto_${e.name}',
        (t) async {
          await nota290.llegarA290(t, e);
        },
      ),
    for (final e in depto151.Estado151.values)
      (
        'registrar_depto_${e.name}',
        (t) async {
          await depto151.llegar151(t, e);
        },
      ),
    // La ficha de la persona (32B).
    for (final e in ficha563.EstadoFicha.values)
      (
        'ficha_${e.name}',
        (t) async {
          await ficha563.llegarAFicha(t, e);
        },
      ),
    // El alta de la ubicación (vistas 03 y 41).
    for (final e in alta317.EstadoAlta.values)
      (
        'alta_${e.name}',
        (t) async {
          await alta317.abrirEn(t, e);
        },
      ),
    for (final e in alta655.Artboard655.values)
      (
        'alta41_${e.name}',
        (t) async {
          await alta655.llegarA655(t, e);
        },
      ),
    // La lista y el mapa (vistas 05 y 06), con sus hojas de filtros.
    ('lista', (t) => lista.montarLista(t)),
    (
      'lista_filtros',
      (t) async {
        await lista.montarLista(t);
        await lista.abrirHojaFiltros(t);
      },
    ),
    ('mapa', (t) => mapa.montarMapaUbicaciones(t)),
    // Los avisos del mapa: sin conexión y con datos móviles (vista 06C).
    (
      'aviso_sin_conexion',
      (t) async {
        await descargas.montarAviso(t, conexion: TipoConexion.sinConexion);
      },
    ),
    (
      'aviso_datos_moviles',
      (t) async {
        await descargas.montarAviso(t, conexion: TipoConexion.datosMoviles);
      },
    ),
    // «Dónde se le cobra» de la ficha (vista 22A): vigente, selector, baja, errores.
    for (final e in alt145.estados145.entries)
      (
        'alternativa_${e.key}',
        (t) async {
          await e.value(t, const Size(412, 915), 1);
        },
      ),
    // La hoja «Agendados» del mapa (06C·03).
    (
      'agendados',
      (t) async {
        await agendados.montarAgendados(t);
        await agendados.abrirAgendados(t);
      },
    ),
    // Notas de la persona (32E): lista y formulario. El alta y la edición de la persona y sus clientes.
    ('notas_de_persona', (t) => notaspersona.montarNotas(t)),
    (
      'notas_de_persona_formulario',
      (t) async {
        await notaspersona.montarFormulario(t);
      },
    ),
    (
      'persona_alta',
      (t) async {
        await personas.montarAlta(t);
      },
    ),
    (
      'persona_edicion',
      (t) async {
        await personas.montarEdicion(t);
      },
    ),
    ('personas_del_espacio', (t) => personas.montarClientes(t)),
    // Editar la ubicación (vista 04) y las casas fuera del área (#713).
    (
      'modificar_ubicacion',
      (t) async {
        await modificar307.abrirEdicion(t);
      },
    ),
    (
      'fuera_del_area_referencias',
      (t) async {
        await fuera715.montar715(t, fuera715.FueraDelAreaFalsas715({'u1', 'u3'}));
        await fuera715.abrirReferencias715(t);
      },
    ),
    // La baja de la persona y «¿Con quién?» de la hoja.
    (
      'baja_persona',
      (t) async {
        await bajapersona.montarHojaBaja(t);
      },
    ),
    (
      'con_quien',
      (t) async {
        await conquien.montarConQuien(t);
      },
    ),
  ];

  for (final (nombre, montar) in pantallas) {
    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo claro, entonces se monta y se captura sin errores',
      (tester) async {
        await montar(tester);
        await capturar837(tester, 'mapa_${nombre}_claro');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo oscuro, entonces usa los tokens del tema',
      (tester) async {
        usarTemaOscuroEnElTest();
        final semantica = tester.ensureSemantics();
        await montar(tester);
        await capturar837(tester, 'mapa_${nombre}_oscuro');

        expect(tester.takeException(), isNull);
        expect(
          coloresClarosEnPantalla(tester, salvo: _fijoDelMapa),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );
  }
}
