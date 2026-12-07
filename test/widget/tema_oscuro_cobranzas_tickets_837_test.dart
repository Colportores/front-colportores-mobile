// Cobranzas y tickets en modo oscuro (#837): las pantallas dibujan sus tarjetas, bordes, chips y avisos
// con los tokens del tema, no con la paleta clara. Cada pantalla se monta en claro (captura) y en
// oscuro (captura + ningún color claro fijo + contraste AA del texto, con la guía de Flutter).
import 'package:colportores_mobile/core/theme/colores_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/anular_cobro_arnes.dart';
import '../helpers/cobrar_desde_la_casa_arnes.dart';
import '../helpers/cobro_arnes.dart';
import '../helpers/cuotas_arnes.dart';
import '../helpers/pregunta_al_cancelar_440_arnes.dart';
import '../helpers/qa_vista23_408_arnes.dart' show usarFuentesReales408;
import '../helpers/qa_vista38_388_arnes.dart';
import '../helpers/tema_oscuro_837_arnes.dart';
import '../helpers/ticket_tarjeta_arnes.dart';

typedef _Montar = Future<void> Function(WidgetTester tester);

void main() {
  usarFuentesReales443 = false;
  usarFuentesReales408 = false;

  // Cada pantalla de las vistas 28, 29, 29C, 30, 38B y del detalle del cobro (anular, #424).
  final pantallas = <(String, _Montar, {Finder? salvo})>[
    ('cobro_efectivo', (t) => montarCobro(t), salvo: null),
    (
      'cobro_tarjeta',
      (t) async {
        await montarCobro(t);
        await tocarCobro(t, find.byKey(const Key('cobro_medio_1')));
      },
      salvo: null,
    ),
    (
      'cobro_transferencia',
      (t) async {
        await montarCobro(t);
        await tocarCobro(t, find.byKey(const Key('cobro_medio_2')));
      },
      salvo: null,
    ),
    (
      'cobro_transferencia_hoja_del_banco',
      (t) async {
        await montarCobro(t);
        await tocarCobro(t, find.byKey(const Key('cobro_medio_2')));
        await tocarCobro(t, find.byKey(const Key('cobro_banco')));
      },
      salvo: null,
    ),
    ('cuotas_plan', (t) => montarCuotas(t), salvo: null),
    ('cuotas_lista', (t) => montarCuotas(t, pantalla: PantallaDeCuotas.lista), salvo: null),
    ('cuotas_modificar', (t) => montarCuotas(t, pantalla: PantallaDeCuotas.modificar), salvo: null),
    ('detalle_del_cobro', (t) => montarDetalleDelCobro(t), salvo: null),
    (
      'anular_cobro',
      (t) async {
        await montarDetalleDelCobro(t);
        await t.tap(botonAnularDelDetalle);
        await t.pumpAndSettle();
      },
      salvo: null,
    ),
    // C·08 «¿Qué venta?» y la pregunta «¿Pedro no te pagó?» en cada estado.
    (
      'cobrar_que_venta',
      (t) async {
        await montarQueVenta(t, repo: cobranzasConVentas([ventaDelCanvas38(), ventaDelCanvas45()]));
      },
      salvo: null,
    ),
    for (final e in EstadoPregunta440.values)
      (
        'no_te_pago_${e.name}',
        (t) async {
          await llegarAPregunta440(t, e, tamano: const Size(390, 844), escala: 1);
        },
        salvo: null,
      ),
    // El visor de la cámara es oscuro con cualquier tema: su borde y su texto blancos no cambian.
    ('ticket_encuadre', (t) => montarTicket(t), salvo: find.byKey(const Key('ticket_marco'))),
    // `cuentaConLaFila` monta la pestaña Cuenta (otra área: #838).
    for (final estado in Estado388.values.where((e) => e != Estado388.cuentaConLaFila))
      (
        'tickets_${estado.name}',
        (t) async {
          await llegarA388(t, estado, tamano: const Size(390, 844));
        },
        salvo: null,
      ),
  ];

  for (final (nombre, montar, :salvo) in pantallas) {
    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo claro, entonces se ve como antes',
      (tester) async {
        await montar(tester);
        await capturar837(tester, '${nombre}_claro');
        expect(tester.takeException(), isNull);
        // La paleta clara sigue con sus tarjetas blancas.
        expect(ColoresColportaje.unica.tarjeta, const Color(0xFFFFFFFF));
      },
    );

    testWidgets(
      'dada la pantalla $nombre, cuando el teléfono está en modo oscuro, entonces usa los tokens del tema',
      (tester) async {
        usarTemaOscuroEnElTest();
        final semantica = tester.ensureSemantics();
        await montar(tester);
        await capturar837(tester, '${nombre}_oscuro');

        expect(tester.takeException(), isNull);
        expect(
          coloresClarosEnPantalla(tester, salvo: salvo),
          isEmpty,
          reason: 'Colores de la paleta clara dibujados sobre el fondo oscuro',
        );
        if (salvo == null) await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantica.dispose();
      },
    );
  }
}
