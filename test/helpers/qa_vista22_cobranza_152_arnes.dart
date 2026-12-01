// Arnés de QA de #152 (HU-VIS-006, vista 22 grupos B, C y D): lleva cada artboard al estado que dibuja
// el canvas, con el tamaño de pantalla y la escala de texto que se pidan. Lo usan las guías de
// accesibilidad, las pruebas de escenarios y las capturas.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/detalle_de_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/item_agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/detalle_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/pages/modificar_agenda_page.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/consulta_agenda_providers.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_donde_cobrar.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/estado_ubicacion_alternativa.dart';
import 'package:colportores_mobile/features/mapa/domain/entities/ubicacion.dart';
import 'package:colportores_mobile/features/mapa/presentation/pages/elegir_ubicacion_alternativa_page.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/cobranza_recien_agendada_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/hoja_casa_providers.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/hoja_casa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'agenda_items_falsos.dart';
import 'agendar_visita_arnes.dart';
import 'deptos_falsos.dart';
import 'detalle_agenda_arnes.dart';
import 'hoja_casa_falsos.dart';
import 'lista_ubicaciones_falsos.dart' show ahoraLista;
import 'ubicacion_alternativa_falsos.dart';

export 'agendar_visita_arnes.dart' show asentarAgendar;
export 'detalle_agenda_arnes.dart' show asentarDetalle;

const tamanos152 = [Size(360, 640), Size(412, 915)];
const escalas152 = [1.0, 2.0];

final farmacia152 = ubicacionParaAlternativa('ub-farmacia', nombre: 'Farmacia Italia');
final farmaciaDeBaja152 = ubicacionParaAlternativa(
  'ub-farmacia',
  nombre: 'Farmacia Italia',
  deletedAt: DateTime(2026, 10, 20),
);

UbicacionAlternativaRepositorioFalso conFarmacia152() =>
    UbicacionAlternativaRepositorioFalso(inicial: UbicacionAlternativaVigente(farmacia152));

typedef Preparar152 = Future<void> Function(WidgetTester tester, Size tamano, double escala);

Future<void> tocar152(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await asentarAgendar(tester);
}

Future<ArnesAgendar> agendarCobranza152(
  WidgetTester tester,
  Size tamano,
  double escala, {
  UbicacionAlternativaRepositorioFalso? alternativas,
}) => montarAgendar(
  tester,
  alternativas: alternativas ?? conFarmacia152(),
  tamano: tamano,
  escala: escala,
  tipo: TipoAgenda.cobranza,
);

Future<ArnesDetalle> abrirDesdeLaCasa152(
  WidgetTester tester,
  Size tamano,
  double escala, {
  UbicacionAlternativaRepositorioFalso? alternativas,
  AgendaRepositorioDetalle? repo,
}) async {
  final arnes = await montarDetalle(
    tester,
    detalle: DetalleDeAgenda(agenda: agendaDelDetalle(tipo: TipoAgenda.cobranza)),
    repo: repo,
    alternativas: alternativas ?? conFarmacia152(),
    tamano: tamano,
    escala: escala,
    cambiarCobranza: true,
    abrir: false,
  );
  await tester.tap(find.text('abrir detalle'));
  await asentarDetalle(tester);
  return arnes;
}

/// «Modificar» (23C·02) de una entrevista que pasa a cobranza.
Future<ArnesDetalle> modificarAPasarACobranza152(
  WidgetTester tester,
  Size tamano,
  double escala, {
  UbicacionAlternativaRepositorioFalso? alternativas,
}) async {
  final arnes = await montarDetalle(
    tester,
    detalle: DetalleDeAgenda(agenda: agendaDelDetalle()),
    alternativas: alternativas ?? conFarmacia152(),
    tamano: tamano,
    escala: escala,
  );
  await tester.ensureVisible(find.byKey(ClavesDetalleAgenda.modificar));
  await tester.tap(find.byKey(ClavesDetalleAgenda.modificar));
  await asentarDetalle(tester);
  await tester.tap(find.text('Cobranza'));
  await asentarDetalle(tester);
  return arnes;
}

/// La cobranza de María, que vive en Mataojo 2044 · Depto 3B y paga en la farmacia.
final jueves152 = DateTime(2026, 10, 8, 12, 30);

const direccionFarmacia152 = DireccionDeAgenda(
  ubicacionId: 'ub-farmacia',
  tipo: TipoUbicacion.negocio,
  calle: 'Av. Italia',
  numero: '2810',
  nombre: 'Farmacia Italia',
);

ItemAgenda cobranzaDeMaria152({
  String id = 'cob',
  String? personaId = 'per-maria',
  DateTime? cuando,
  DireccionDeAgenda alternativa = direccionFarmacia152,
}) => itemAgenda(
  id,
  cuando ?? jueves152,
  tipo: TipoAgenda.cobranza,
  nombre: 'María',
  apellido: 'Fernández',
  calle: 'Mataojo',
  numero: '2044',
  tipoUbicacion: TipoUbicacion.edificio,
  numeroDepto: '3B',
  ubicacionId: 'ub-casa-maria',
  ubicacionAltId: alternativa.ubicacionId,
  alternativa: alternativa,
  personaId: personaId,
);

final class _ConCobranza extends CobranzaRecienAgendadaNotifier {
  _ConCobranza(this.inicial);

  final CobranzaRecienAgendada inicial;

  @override
  CobranzaRecienAgendada? build() => inicial;
}

final class MontajeHoja152 {
  final cobros = <ContextoDeCobro>[];
  final detalles = <String>[];
  final cambios = <String>[];
  var cierres = 0;
}

/// La hoja de una ubicación con las agendas dadas (22C·01 en la casa de María, 22D·01 en la farmacia).
Future<MontajeHoja152> montarHoja152(
  WidgetTester tester,
  List<ItemAgenda> agendas, {
  String ubicacionId = 'ub-farmacia',
  bool conCobro = true,
  FutureOr<Object?> Function(ContextoDeCobro)? cobrar,
  bool conRecien = false,
  FutureOr<Object?> Function(String agendaId)? cambiar,
  Size tamano = const Size(390, 1400),
  double escala = 1,
}) async {
  final m = MontajeHoja152();
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final overrides = <Override>[
    if (conRecien)
      cobranzaRecienAgendadaProvider.overrideWith(
        () => _ConCobranza((ubicacionId: ubicacionId, agendaId: 'cob', persona: 'María')),
      ),
    ...overridesDeptos(),
    ...overridesHojaCasa(
      agendas: ConsultaAgendaFalsa(agendas),
      cobrar: conCobro
          ? (c) async {
              m.cobros.add(c);
              await cobrar?.call(c);
            }
          : null,
    ),
    cambiarCobranzaDeLaCasaProvider.overrideWithValue(
      cambiar == null
          ? null
          : (id) async {
              m.cambios.add(id);
              return cambiar(id);
            },
    ),
    abrirDetalleDeAgendaProvider.overrideWithValue((id) async {
      m.detalles.add(id);
      return null;
    }),
  ];
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        theme: temaClaro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: HojaCasa(
              item: itemDeLaHoja(
                id: ubicacionId,
                calle: ubicacionId == 'ub-farmacia' ? 'Av. Italia' : 'Mataojo',
                numero: ubicacionId == 'ub-farmacia' ? '2810' : '2044',
                tipo: ubicacionId == 'ub-farmacia' ? TipoUbicacion.negocio : TipoUbicacion.casa,
              ),
              ahora: ahoraLista,
              alCerrar: () => m.cierres += 1,
              colportorId: 'col-1',
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return m;
}

/// Los artboards del grupo B, C y D (más los estados que el canvas no dibuja), cada uno con cómo se
/// llega a él.
final estados152 = <String, Preparar152>{
  '22B·01 sugerida': (t, tam, esc) => agendarCobranza152(t, tam, esc),
  '22B·02 cambiar dónde (hoja)': (t, tam, esc) async {
    await agendarCobranza152(t, tam, esc);
    await tocar152(t, find.byKey(ClavesDondeCobrar.cambiar));
  },
  '22B·02 elegida la casa': (t, tam, esc) async {
    await agendarCobranza152(t, tam, esc);
    await tocar152(t, find.byKey(ClavesDondeCobrar.cambiar));
    await tocar152(t, find.byKey(ClavesDondeCobrar.opcionCasa));
    await tocar152(t, find.byKey(ClavesDondeCobrar.hojaListo));
  },
  '22B·03 sin alternativa': (t, tam, esc) =>
      agendarCobranza152(t, tam, esc, alternativas: UbicacionAlternativaRepositorioFalso()),
  '22B·04 alternativa en baja': (t, tam, esc) => agendarCobranza152(
    t,
    tam,
    esc,
    alternativas: UbicacionAlternativaRepositorioFalso(
      inicial: UbicacionAlternativaDeBaja('ub-farmacia', ubicacion: farmaciaDeBaja152),
    ),
  ),
  'alternativa que no está en el teléfono': (t, tam, esc) => agendarCobranza152(
    t,
    tam,
    esc,
    alternativas: UbicacionAlternativaRepositorioFalso(
      inicial: const UbicacionAlternativaFaltante('ub-9'),
    ),
  ),
  'leyendo dónde se cobra': (t, tam, esc) =>
      agendarCobranza152(t, tam, esc, alternativas: conFarmacia152()..sinLectura()),
  'falla la lectura de dónde se cobra': (t, tam, esc) => agendarCobranza152(
    t,
    tam,
    esc,
    alternativas: conFarmacia152()..errorAlObservar = StateError('sin db'),
  ),
  '23C·02 modificar: pasa a cobranza': (t, tam, esc) => modificarAPasarACobranza152(t, tam, esc),
  '22C·02 agendar cobranza desde la casa': (t, tam, esc) => abrirDesdeLaCasa152(t, tam, esc),
  '22C·02 cambiar dónde (hoja)': (t, tam, esc) async {
    await abrirDesdeLaCasa152(t, tam, esc);
    await tocar152(t, find.byKey(ClavesDondeCobrar.cambiar));
  },
  '22C·03 agendada (aviso)': (t, tam, esc) async {
    await abrirDesdeLaCasa152(t, tam, esc);
    await tocar152(t, find.byKey(ClavesModificarAgenda.guardar));
  },
  '22C·04 sin alternativa con atajo': (t, tam, esc) =>
      abrirDesdeLaCasa152(t, tam, esc, alternativas: UbicacionAlternativaRepositorioFalso()),
  '22C·04 selector 22A·02': (t, tam, esc) async {
    await abrirDesdeLaCasa152(
      t,
      tam,
      esc,
      alternativas: UbicacionAlternativaRepositorioFalso(candidatas: [farmacia152]),
    );
    await tocar152(t, find.byKey(ClavesModificarAgenda.cobrarEnOtroLugar));
  },
  '22C·04 falla al vincular': (t, tam, esc) async {
    final alternativas = UbicacionAlternativaRepositorioFalso(candidatas: [farmacia152])
      ..resultadosEstablecer.add(const FailureInesperado());
    await abrirDesdeLaCasa152(t, tam, esc, alternativas: alternativas);
    await tocar152(t, find.byKey(ClavesModificarAgenda.cobrarEnOtroLugar));
    // La lista del selector es perezosa: a texto 2.0 y 360×640 la farmacia queda bajo el pliegue.
    if (find.text('Farmacia Italia').evaluate().isEmpty) {
      await t.scrollUntilVisible(
        find.text('Farmacia Italia'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ElegirUbicacionAlternativaPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tocar152(t, find.text('Farmacia Italia'));
  },
  '22C·01 hoja del depto con la cobranza': (t, tam, esc) async {
    await montarHoja152(
      t,
      [cobranzaDeMaria152()],
      ubicacionId: 'ub-casa-maria',
      conRecien: true,
      cambiar: (_) => false,
      tamano: tam,
      escala: esc,
    );
  },
  '22D·01 hoja de la farmacia: de otra casa': (t, tam, esc) async {
    await montarHoja152(t, [cobranzaDeMaria152()], tamano: tam, escala: esc);
  },
  '22D·01 dos cobranzas de otras casas': (t, tam, esc) async {
    await montarHoja152(
      t,
      [
        cobranzaDeMaria152(id: 'uno'),
        cobranzaDeMaria152(
          id: 'dos',
          personaId: 'per-pedro',
          cuando: jueves152.add(const Duration(days: 1)),
        ),
      ],
      tamano: tam,
      escala: esc,
    );
  },
};
