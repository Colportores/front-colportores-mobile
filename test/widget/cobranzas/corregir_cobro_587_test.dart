// «Detalle del cobro» y «Corregir cobro» (vista 30 C, HU-COB-006, #422 y #587): un grupo por artboard
// (30C-01 a 30C-14) y los casos límite de cada flujo: doble toque, falla a mitad de la acción, dos acciones
// seguidas, volver atrás y reentrar, y datos límite (textos largos, textScaler 2.0).
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cuota.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/detalle_del_cobro.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:colportores_mobile/features/ventas/presentation/pages/cuando_cobrar_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/anular_cobro_arnes.dart';
import '../../helpers/corregir_cobro_arnes.dart';

/// Lo que pasó entre la corrección y la hora que marca el reloj de las pantallas: el viernes 23/10 a las 15:00
/// en Montevideo.
const _corregidoAHoraDe = 'hoy 15:00';

void main() {
  group('30C-01 · Detalle: corregir o anular', () {
    testWidgets(
      'dado el cobro en plazo, entonces ofrece «Corregir monto o medio» primero y «Anular» abajo',
      (tester) async {
        await montarCorregir(tester);

        expect(paginaDetalle, findsOneWidget);
        expect(find.text('Corregir monto o medio'), findsOneWidget);
        expect(find.text('Anular cobro'), findsOneWidget);
        expect(
          tester.getTopLeft(botonCorregirDelDetalle).dy,
          lessThan(tester.getTopLeft(botonAnularDelDetalle).dy),
          reason: 'lo más común es corregir; anular queda abajo',
        );
        expect(
          textoDe('detalle_cobro_plazo'),
          'Podés corregirlo o anularlo hasta el lunes 26/10 a las 14:10.',
        );
        expect(
          find.byKey(const Key('cobro_aviso_ok')),
          findsNothing,
          reason: 'sin corregir todavía',
        );
      },
    );

    testWidgets(
      '«Corregir monto o medio» abre la corrección y atrás vuelve al detalle sin tocar nada',
      (tester) async {
        final a = await montarCorregir(tester);

        await irACorregir(tester);
        expect(paginaCorregir, findsOneWidget);
        await tocar(tester, find.byKey(const Key('venta_atras')));

        expect(paginaCorregir, findsNothing);
        expect(paginaDetalle, findsOneWidget);
        expect(a.corr.recibidos, isEmpty);
      },
    );
  });

  group('30C-02 · Corregir: sin cambios', () {
    testWidgets('arriba queda lo que dice el cobro y el botón está apagado y dice por qué', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      expect(find.text('CORREGIR COBRO'), findsOneWidget);
      expect(find.text('¿Qué estaba mal?'), findsOneWidget);
      expect(find.text('María Fernández · venta 0042'), findsOneWidget);
      expect(find.text('Ahora dice'), findsOneWidget);
      expect(textoDe('corregir_cobro_ahora_dice'), r'$ 600 · efectivo · hoy 14:10');
      expect(find.text('MEDIO'), findsOneWidget);
      expect(find.text('MONTO'), findsOneWidget);
      expect(tester.widget<TextField>(campoMonto).controller!.text, '600');
      expect(find.text(r'Hasta $ 1.800: este cobro más el saldo de la venta.'), findsOneWidget);
      expect(find.text('Guardar corrección'), findsOneWidget);
      expect(find.text('Cambiá el monto o el medio para guardar.'), findsOneWidget);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
      expect(avisoDelMonto, findsNothing);
      expect(avisoDelMedio, findsNothing);
      expect(avisoSinConexion, findsNothing);
    });

    testWidgets('tocar el botón apagado no hace nada', (tester) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);

      await tester.tap(guardarCorreccion, warnIfMissed: false);
      await asentarAgendar(tester);

      expect(a.corr.recibidos, isEmpty);
      expect(paginaCorregir, findsOneWidget);
    });

    testWidgets('escribir el mismo monto no cuenta como cambio', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '600');

      expect(elBotonDeCorregir(tester).onPressed, isNull);
      expect(find.text('Cambiá el monto o el medio para guardar.'), findsOneWidget);
    });

    testWidgets('el medio y el monto del cobro vienen marcados', (tester) async {
      await montarCorregir(
        tester,
        repo: AnulacionesEnMemoria(
          cobros: [
            detalleDeEjemplo(
              medio: MedioCobranza.tarjeta,
              cobrado: cobradoDelCanvas,
              numeroAprobacion: '4471',
            ),
          ],
        ),
      );
      await irACorregir(tester);

      expect(textoDe('corregir_cobro_ahora_dice'), r'$ 600 · tarjeta · hoy 14:10');
      expect(find.text('Nº DE APROBACIÓN (OPCIONAL)'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('cobro_aprobacion')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '4471',
        reason: 'el número de aprobación que ya tenía',
      );
      expect(elBotonDeCorregir(tester).onPressed, isNull, reason: 'sin tocar nada no hay cambio');
    });
  });

  group('30C-03 · Cambia el monto', () {
    testWidgets('al subirlo, el botón se enciende y el aviso dice el saldo y el dinero en mano', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '1000');

      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      expect(find.text('Cambiá el monto o el medio para guardar.'), findsNothing);
      expect(
        textoDelAviso('corregir_cobro_aviso_monto'),
        r'El saldo de la venta pasa de $ 1.200 a $ 800 y tu dinero en mano sube $ 400.',
      );
    });

    testWidgets('al bajarlo, el saldo sube y el dinero en mano baja', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '200');

      expect(
        textoDelAviso('corregir_cobro_aviso_monto'),
        r'El saldo de la venta pasa de $ 1.200 a $ 1.600 y tu dinero en mano baja $ 400.',
      );
    });

    testWidgets('con tarjeta el dinero que se mueve es el depositado', (tester) async {
      await montarCorregir(
        tester,
        repo: AnulacionesEnMemoria(
          cobros: [detalleDeEjemplo(medio: MedioCobranza.tarjeta, cobrado: cobradoDelCanvas)],
        ),
      );
      await irACorregir(tester);

      await escribirMonto(tester, '1000');

      expect(textoDelAviso('corregir_cobro_aviso_monto'), contains('tu dinero depositado sube'));
    });

    testWidgets(
      '«Guardar corrección» corrige con la hora del teléfono y vuelve al detalle (30C-07)',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await escribirMonto(tester, '1000');

        await tocar(tester, guardarCorreccion);

        final pedido = a.corr.recibidos.single;
        expect(pedido.id, 'c-1');
        expect(pedido.monto, 100000);
        expect(pedido.medio, MedioCobranza.efectivo);
        expect(pedido.ahora, ahoraDeLaAnulacion, reason: 'vale la hora del teléfono');
        expect(paginaCorregir, findsNothing);
        expect(paginaDetalle, findsOneWidget);
      },
    );
  });

  group('30C-04 · Monto mayor a lo que se debe', () {
    testWidgets('dice hasta cuánto puede ser y no deja guardar', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '2000');

      expect(
        find.text(r'Puede ser hasta $ 1.800: este cobro más el saldo de la venta.'),
        findsOneWidget,
      );
      expect(elBotonDeCorregir(tester).onPressed, isNull);
      expect(avisoDelMonto, findsNothing, reason: 'con el monto mal no se promete un saldo');
    });

    testWidgets('el tope es inclusive: justo \$ 1.800 se puede', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '1800');

      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      expect(
        textoDelAviso('corregir_cobro_aviso_monto'),
        contains(r'a $ 0 y tu dinero en mano sube $ 1.200'),
      );
    });

    testWidgets('un monto que no es un monto, o vacío, tampoco deja guardar y lo dice', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '0');
      expect(find.text('Escribí un monto válido, por ejemplo 600.'), findsOneWidget);
      expect(elBotonDeCorregir(tester).onPressed, isNull);

      await escribirMonto(tester, '');
      expect(find.text('Ingresá el monto que te pagaron.'), findsOneWidget);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets('si el saldo cambió mientras tanto, el rechazo pone el tope de ahora y no cierra', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.corr.fallas.add(const FailureCorreccionMayorAlSaldo(maximoCentavos: 70000));
      await irACorregir(tester);
      await escribirMonto(tester, '1000');

      await tocar(tester, guardarCorreccion);

      expect(paginaCorregir, findsOneWidget);
      expect(
        find.text(r'Puede ser hasta $ 700: este cobro más el saldo de la venta.'),
        findsOneWidget,
      );
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });
  });

  group('30C-05 · Cambia el medio', () {
    testWidgets('a tarjeta muestra los campos de la tarjeta y el aviso del dinero y el ticket', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

      expect(find.text('Débito'), findsOneWidget);
      expect(find.text('Crédito'), findsOneWidget);
      expect(find.text('MARCA (OPCIONAL)'), findsOneWidget);
      expect(find.text('Nº DE APROBACIÓN (OPCIONAL)'), findsOneWidget);
      await traerAlAlcance(tester, avisoDelMedio);
      expect(
        textoDelAviso('corregir_cobro_aviso_medio'),
        'Pasa de tu dinero en mano a tu dinero depositado. Guardá el ticket de la tarjeta.',
      );
      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      expect(avisoDelMonto, findsNothing, reason: 'el monto no cambió');
    });

    testWidgets('a transferencia muestra la referencia y el banco, sin lo del ticket', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await tocar(tester, medioDeLaCorreccion(MedioCobranza.transferencia));

      expect(find.text('REFERENCIA (OPCIONAL)'), findsOneWidget);
      expect(find.text('BANCO DE ORIGEN (OPCIONAL)'), findsOneWidget);
      await traerAlAlcance(tester, avisoDelMedio);
      expect(
        textoDelAviso('corregir_cobro_aviso_medio'),
        'Pasa de tu dinero en mano a tu dinero depositado.',
      );
    });

    testWidgets('de tarjeta a efectivo el dinero vuelve a la mano y los campos se van', (
      tester,
    ) async {
      await montarCorregir(
        tester,
        repo: AnulacionesEnMemoria(
          cobros: [detalleDeEjemplo(medio: MedioCobranza.tarjeta, cobrado: cobradoDelCanvas)],
        ),
      );
      await irACorregir(tester);

      await tocar(tester, medioDeLaCorreccion(MedioCobranza.efectivo));

      await traerAlAlcance(tester, avisoDelMedio);
      expect(
        textoDelAviso('corregir_cobro_aviso_medio'),
        'Pasa de tu dinero depositado a tu dinero en mano.',
      );
      expect(find.text('MARCA (OPCIONAL)'), findsNothing);
    });

    testWidgets('volver al medio de antes deja otra vez sin cambios', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

      await tocar(tester, medioDeLaCorreccion(MedioCobranza.efectivo));

      expect(avisoDelMedio, findsNothing);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets(
      'guarda el medio con lo que cargó de la tarjeta, y el caso del issue: era tarjeta',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
        await tocar(tester, find.byKey(const Key('cobro_tipo_1')));
        await tocar(tester, find.byKey(const Key('cobro_marca_Visa')));
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('cobro_aprobacion')),
            matching: find.byType(TextField),
          ),
          '  4471  ',
        );
        await asentarAgendar(tester, 3);

        await tocar(tester, guardarCorreccion);

        final p = a.corr.recibidos.single;
        expect(p.medio, MedioCobranza.tarjeta);
        expect(p.monto, 60000);
        expect(p.tipo, TipoTarjeta.credito);
        expect(p.marca, 'Visa');
        expect(p.aprobacion, '4471');
        expect(textoDe('detalle_cobro_medio'), 'Tarjeta · crédito');
        expect(find.text(r'$ 600 con tarjeta'), findsOneWidget);
      },
    );

    testWidgets(
      'de efectivo a tarjeta sin tocar el tipo guarda «Débito», el que muestra el control',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

        await tocar(tester, guardarCorreccion);

        expect(a.corr.recibidos.single.tipo, TipoTarjeta.debito);
      },
    );

    testWidgets('con tarjeta ya cargada, cambiar solo la marca cuenta como cambio y se guarda', (
      tester,
    ) async {
      final a = await montarCorregir(
        tester,
        repo: AnulacionesEnMemoria(
          cobros: [detalleDeEjemplo(medio: MedioCobranza.tarjeta, cobrado: cobradoDelCanvas)],
        ),
      );
      await irACorregir(tester);
      expect(elBotonDeCorregir(tester).onPressed, isNull);

      await tocar(tester, find.byKey(const Key('cobro_marca_OCA')));

      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      await tocar(tester, guardarCorreccion);
      expect(a.corr.recibidos.single.marca, 'OCA');
      expect(
        a.corr.recibidos.single.tipo,
        isNull,
        reason: 'el cobro no tenía tipo y no se tocó: no se inventa uno',
      );
    });

    testWidgets(
      'con dos cambios a la vez, el aviso del monto no promete el dinero de un medio que se va',
      (tester) async {
        await montarCorregir(tester);
        await irACorregir(tester);
        await escribirMonto(tester, '1000');
        await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

        await traerAlAlcance(tester, avisoDelMonto);
        expect(
          textoDelAviso('corregir_cobro_aviso_monto'),
          r'El saldo de la venta pasa de $ 1.200 a $ 800.',
        );
        await traerAlAlcance(tester, avisoDelMedio);
        expect(avisoDelMedio, findsOneWidget);
      },
    );
  });

  group('30C-06 · Guardando', () {
    testWidgets('el botón queda ocupado, los campos y la ✕ no responden y no se cierra', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.corr.compuerta = Completer<void>();
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

      await tester.tap(guardarCorreccion);
      await asentarAgendar(tester, 2);

      expect(find.text('Guardando…'), findsOneWidget);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
      expect(tester.widget<TextField>(campoMonto).enabled, isFalse);
      expect(find.byKey(const Key('venta_atras')), findsNothing, reason: 'la ✕ no admite salir');
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 2);
      expect(paginaCorregir, findsOneWidget, reason: 'el atrás del sistema tampoco');

      a.corr.compuerta!.complete();
      await asentarAgendar(tester);
      expect(paginaCorregir, findsNothing);
    });

    testWidgets('un doble toque no guarda dos veces', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.compuerta = Completer<void>();
      await irACorregir(tester);
      await escribirMonto(tester, '1000');

      await tester.tap(guardarCorreccion);
      await tester.tap(guardarCorreccion, warnIfMissed: false);
      await asentarAgendar(tester, 2);
      a.corr.compuerta!.complete();
      await asentarAgendar(tester);

      expect(a.corr.recibidos, hasLength(1));
    });
  });

  group('30C-07 · Corregido', () {
    testWidgets(
      'el detalle avisa cuándo se corrigió y cómo decía antes, y se puede volver a corregir',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await escribirMonto(tester, '1000');
        await tocar(tester, guardarCorreccion);

        expect(find.text(r'$ 1.000 en efectivo'), findsOneWidget);
        expect(
          find.text('Corregido $_corregidoAHoraDe. Antes decía \$ 600 en efectivo.'),
          findsOneWidget,
        );
        expect(botonCorregirDelDetalle, findsOneWidget);
        expect(botonAnularDelDetalle, findsOneWidget);
        expect(a.resultados, isEmpty, reason: 'el detalle sigue abierto');
      },
    );

    testWidgets('corregir otra vez conserva cómo decía la primera vez', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      await irACorregir(tester);
      expect(textoDe('corregir_cobro_ahora_dice'), r'$ 1.000 · efectivo · hoy 14:10');
      await escribirMonto(tester, '900');
      await tocar(tester, guardarCorreccion);

      expect(find.text(r'$ 900 en efectivo'), findsOneWidget);
      expect(
        find.text('Corregido $_corregidoAHoraDe. Antes decía \$ 600 en efectivo.'),
        findsOneWidget,
      );
    });

    testWidgets('un cobro que ya viene corregido del servidor, sin «antes», dice solo cuándo', (
      tester,
    ) async {
      final base = detalleDeEjemplo(cobrado: cobradoDelCanvas);
      final corregido = DetalleDelCobro(
        cobranza: Cobranza(
          id: 'c-1',
          ventaId: 'v-42',
          montoCentavos: 60000,
          medio: MedioCobranza.efectivo,
          fecha: base.cobranza.fecha,
          corregidoAt: ahoraDeLaAnulacion,
          auditoria: base.cobranza.auditoria,
        ),
        venta: base.venta,
        cliente: base.cliente,
      );
      await montarCorregir(tester, repo: AnulacionesEnMemoria(cobros: [corregido]));

      expect(find.text('Corregido $_corregidoAHoraDe.'), findsOneWidget);
    });

    testWidgets('corregir y después anular: el cobro queda anulado y el aviso de corregido se va', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      await tocar(tester, botonAnularDelDetalle);
      await tocar(tester, motivo(MotivoDeAnulacion.montoEquivocado));
      await tocar(tester, botonPrincipal);
      await tocar(tester, siAnular);

      expect(textoDe('detalle_cobro_estado'), 'Anulado · Monto equivocado');
      expect(find.textContaining('Corregido'), findsNothing);
      expect(a.cobros.detalles['c-1']!.cobranza.estaAnulado, isTrue);
    });
  });

  group('30C-08 · Sin conexión', () {
    testWidgets('dice que la corrección se guarda en el teléfono y sube sola, y se guarda igual', (
      tester,
    ) async {
      final a = await montarCorregir(tester, conexion: TipoConexion.sinConexion);
      await irACorregir(tester);

      expect(
        find.text(
          'Sin conexión. La corrección se guarda en el teléfono y sube sola cuando vuelva.',
        ),
        findsOneWidget,
      );
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      expect(a.corr.recibidos.single.ahora, ahoraDeLaAnulacion);
      expect(paginaCorregir, findsNothing);
    });

    testWidgets('con conexión no sale el aviso', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      expect(avisoSinConexion, findsNothing);
    });
  });

  group('30C-09 · No subió: el cobro ya estaba fijo', () {
    DetalleDelCobro rechazada(String codigo) {
      final base = detalleDeEjemplo(cobrado: cobradoDelCanvas);
      return DetalleDelCobro(
        cobranza: base.cobranza,
        venta: base.venta,
        cliente: base.cliente,
        rechazoDeLaCorreccion: codigo,
      );
    }

    testWidgets('el aviso dice qué pasó y a quién hablarle, y no hay botones', (tester) async {
      await montarCorregir(tester, repo: AnulacionesEnMemoria(cobros: [rechazada('CB007')]));

      expect(
        find.text(
          r'Tu corrección no se aplicó: cuando subió, el cobro ya estaba fijo. Sigue como $ 600 en '
          'efectivo. Si está mal, hablá con tu coordinador.',
        ),
        findsOneWidget,
      );
      expect(botonCorregirDelDetalle, findsNothing);
      expect(botonAnularDelDetalle, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_plazo')), findsNothing);
      expect(find.textContaining('Corregido'), findsNothing);
    });

    testWidgets('con CB009 (subió fuera de la gracia) dice lo mismo que el canvas', (tester) async {
      await montarCorregir(tester, repo: AnulacionesEnMemoria(cobros: [rechazada('CB009')]));

      expect(find.textContaining('cuando subió, el cobro ya estaba fijo'), findsOneWidget);
    });

    testWidgets('con CB008 dice que la hora no coincidía, y con otro código no inventa la causa', (
      tester,
    ) async {
      await montarCorregir(tester, repo: AnulacionesEnMemoria(cobros: [rechazada('CB008')]));
      expect(
        find.textContaining('la hora del teléfono no coincidía con la del cobro'),
        findsOneWidget,
      );
    });

    testWidgets('con un código que no se conoce, el aviso igual dice qué hacer', (tester) async {
      await montarCorregir(tester, repo: AnulacionesEnMemoria(cobros: [rechazada('42501')]));

      expect(
        find.text(
          r'Tu corrección no se aplicó. Sigue como $ 600 en efectivo. Si está mal, hablá con tu '
          'coordinador.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('si se rechaza mientras tenía abierta la corrección, al guardar vuelve y lo dice', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      a.corr.fallas.add(const FailureCorreccionDeCobroFijo());
      a.cobros.detalles['c-1'] = rechazada('CB007');

      await tocar(tester, guardarCorreccion);

      expect(paginaCorregir, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_correccion_rechazada')), findsOneWidget);
      expect(botonCorregirDelDetalle, findsNothing);
    });
  });

  group('30C-10 · Ticket validado: ya no se corrige', () {
    testWidgets('dice que se hable con el coordinador y no ofrece corregir ni anular', (
      tester,
    ) async {
      await montarCorregir(
        tester,
        ticketValidado: true,
        repo: AnulacionesEnMemoria(
          cobros: [detalleDeEjemplo(medio: MedioCobranza.tarjeta, cobrado: cobradoDelCanvas)],
        ),
      );

      expect(
        textoDelAviso('detalle_cobro_ticket_validado'),
        'Tu coordinador ya validó el ticket de este cobro: no se puede corregir. Si algo está mal, '
        'hablale.',
      );
      expect(botonCorregirDelDetalle, findsNothing);
      expect(botonAnularDelDetalle, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_plazo')), findsNothing);
    });
  });

  group('30C-11 · Pasaron las 72 h', () {
    testWidgets('nombra las dos acciones y no ofrece ninguna', (tester) async {
      await montarCorregir(tester, ahora: DateTime.utc(2026, 10, 26, 18));

      expect(
        textoDelAviso('detalle_cobro_aviso_info'),
        'Pasaron más de 72 h desde el cobro: quedó fijo y ya no se puede corregir ni anular desde '
        'la app.',
      );
      expect(botonCorregirDelDetalle, findsNothing);
      expect(botonAnularDelDetalle, findsNothing);
    });

    testWidgets('si pasan mientras tiene el detalle abierto, «Corregir» lo redibuja como 30C-11', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.ahora = DateTime.utc(2026, 10, 26, 18);

      await tocar(tester, botonCorregirDelDetalle);

      expect(paginaCorregir, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_aviso_info')), findsOneWidget);
      expect(botonCorregirDelDetalle, findsNothing);
    });

    testWidgets('si pasan mientras corrige, el rechazo vuelve al detalle y lo dice', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      a.ahora = DateTime.utc(2026, 10, 26, 18);

      await tocar(tester, guardarCorreccion);

      expect(paginaCorregir, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_aviso_info')), findsOneWidget);
      expect(a.cobros.detalles['c-1']!.cobranza.corregidoAt, isNull, reason: 'no cambió nada');
    });

    testWidgets('el plazo es de 72 h inclusive: a las 72 h justas todavía se corrige', (
      tester,
    ) async {
      await montarCorregir(tester, ahora: DateTime.utc(2026, 10, 26, 17, 10));

      expect(botonCorregirDelDetalle, findsOneWidget);
    });
  });

  group('30C-12 · Error al guardar', () {
    testWidgets('el cobro sigue como estaba, lo cargado queda y el botón pasa a «Reintentar»', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.corr.fallas.add(const FailureCobroNoCorregido());
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));

      await tocar(tester, guardarCorreccion);

      expect(
        find.text('No pudimos guardar la corrección. El cobro sigue como estaba: probá de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
      expect(tester.widget<TextField>(campoMonto).controller!.text, '1000');
      expect(
        elBotonDeCorregir(tester).onPressed,
        isNotNull,
        reason: 'el botón vuelve a habilitarse',
      );
      expect(tester.widget<TextField>(campoMonto).enabled, isTrue);
      expect(a.cobros.detalles['c-1']!.cobranza.corregidoAt, isNull);
    });

    testWidgets('«Reintentar» guarda y vuelve al detalle', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.fallas.add(const FailureCobroNoCorregido());
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      await tocar(tester, guardarCorreccion);

      expect(a.corr.recibidos, hasLength(2));
      expect(a.corr.recibidos.last.monto, 100000);
      expect(paginaCorregir, findsNothing);
      expect(find.text(r'$ 1.000 en efectivo'), findsOneWidget);
    });

    testWidgets('una excepción a mitad de la acción tampoco deja el botón trabado', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.lanzar = StateError('se cayó');
      await irACorregir(tester);
      await escribirMonto(tester, '1000');

      await tocar(tester, guardarCorreccion);

      expect(avisoDeError, findsOneWidget);
      expect(find.text('Guardando…'), findsNothing);
      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      expect(tester.widget<TextField>(campoMonto).enabled, isTrue);
    });

    testWidgets('escribir de nuevo saca el aviso de error', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.fallas.add(const FailureCobroNoCorregido());
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);
      expect(avisoDeError, findsOneWidget);

      await escribirMonto(tester, '900');

      expect(avisoDeError, findsNothing);
      expect(find.text('Guardar corrección'), findsOneWidget);
    });
  });

  group('30C-13 · Cobro que pagó una cuota', () {
    testWidgets('bajar el monto avisa qué cuota queda parcial y que se va a preguntar', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = [cuotaParcial()];
      await irACorregir(tester);

      await escribirMonto(tester, '400');

      expect(
        textoDelAviso('corregir_cobro_aviso_cuotas'),
        r'La cuota 2 vuelve a quedar parcial: faltan $ 433. Al guardar te preguntamos cuándo volvés a '
        'cobrar.',
      );
      expect(avisoDelMonto, findsOneWidget, reason: 'además de lo que pasa con el saldo');
      expect(a.corr.previas.last, 40000);
    });

    testWidgets('una cuota que vuelve vencida lo dice', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = [cuotaParcial(fecha: DateTime(2026, 10, 20, 10))];
      await irACorregir(tester);

      await escribirMonto(tester, '400');

      expect(textoDelAviso('corregir_cobro_aviso_cuotas'), contains('vuelve a quedar vencida'));
    });

    testWidgets('con varias cuotas las nombra a todas', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = [
        cuotaParcial(numero: 1, id: 'q-1', pagado: 0, fecha: DateTime(2026, 10, 20, 10)),
        cuotaParcial(),
      ];
      await irACorregir(tester);

      await escribirMonto(tester, '100');

      final texto = textoDelAviso('corregir_cobro_aviso_cuotas');
      expect(texto, contains('La cuota 1 vuelve a quedar vencida'));
      expect(texto, contains('La cuota 2 vuelve a quedar parcial'));
    });

    testWidgets('subir el monto, o dejarlo igual, no avisa nada de cuotas', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = [cuotaParcial()];
      await irACorregir(tester);
      await escribirMonto(tester, '400');
      expect(avisoDeCuotas, findsOneWidget);

      await escribirMonto(tester, '1000');
      expect(avisoDeCuotas, findsNothing);
      await escribirMonto(tester, '600');
      expect(avisoDeCuotas, findsNothing);
    });

    testWidgets('una respuesta vieja de la cuenta no pisa a la nueva', (tester) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = [cuotaParcial()];
      final lenta = Completer<void>();
      a.corr.compuertaDeLaCuenta = lenta;
      await irACorregir(tester);
      await escribirMonto(tester, '400');
      // Antes de que conteste la cuenta de $ 400 el monto pasa a uno más alto que el del cobro.
      await escribirMonto(tester, '1000');
      lenta.complete();
      await asentarAgendar(tester);

      expect(avisoDeCuotas, findsNothing, reason: 'la respuesta vieja llegó tarde y no cuenta');
    });

    testWidgets('si la cuenta falla no se muestra el aviso y se puede guardar igual', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      a.corr.fallaDeLaCuenta = const FailureCobroNoCorregido();
      await irACorregir(tester);

      await escribirMonto(tester, '400');

      expect(avisoDeCuotas, findsNothing);
      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
    });
  });

  group('30C-14 · Cuota parcial: ¿cuándo volvés?', () {
    Future<ArnesCorregir> hastaLaPregunta(
      WidgetTester tester, {
      List<Cuota> cuotas = const [],
      bool vencida = false,
    }) async {
      final a = await montarCorregir(tester);
      a.corr.cuotasQueQuedan = cuotas.isEmpty
          ? [cuotaParcial(fecha: vencida ? DateTime(2026, 10, 20, 10) : null)]
          : cuotas;
      await irACorregir(tester);
      await escribirMonto(tester, '400');
      await tocar(tester, guardarCorreccion);
      return a;
    }

    testWidgets(
      'al guardar, pregunta con el encabezado de la corrección y la cobranza que ya estaba marcada',
      (tester) async {
        await hastaLaPregunta(tester);

        expect(find.byKey(ClavesCuandoCobrar.pagina), findsOneWidget);
        expect(find.text('COBRO CORREGIDO'), findsOneWidget);
        expect(find.text('¿Cuándo volvés a cobrar?'), findsOneWidget);
        expect(find.text(r'María Fernández · cuota 2 · faltan $ 433'), findsOneWidget);
        expect(find.text('La que ya estaba'), findsOneWidget);
        expect(find.text('Lunes 26/10 a las 16:00'), findsOneWidget);
        expect(find.text('Mañana'), findsOneWidget);
        expect(find.text('Otro día'), findsOneWidget);
        expect(find.text('Sin fecha'), findsOneWidget);
        expect(find.text('Hoy'), findsNothing, reason: 'el canvas no la ofrece');
        expect(find.byKey(const Key('venta_atras')), findsNothing, reason: 'sin flecha de atrás');
        final guardar = tester.widget<FilledButton>(
          find.descendant(
            of: find.byKey(ClavesCuandoCobrar.guardar),
            matching: find.byType(FilledButton),
          ),
        );
        expect(guardar.onPressed, isNotNull, reason: '«La que ya estaba» viene marcada');
      },
    );

    testWidgets('«Guardar» con la que ya estaba no reprograma nada y vuelve al detalle corregido', (
      tester,
    ) async {
      final a = await hastaLaPregunta(tester);

      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(a.reprogramadas, isEmpty);
      expect(find.byKey(ClavesCuandoCobrar.pagina), findsNothing);
      expect(paginaDetalle, findsOneWidget);
      expect(find.text(r'$ 400 en efectivo'), findsOneWidget);
    });

    testWidgets('«Mañana» mueve la cobranza de la cuota a ese día', (tester) async {
      final a = await hastaLaPregunta(tester);

      await tocar(tester, find.byKey(ClavesCuandoCobrar.opcion(CuandoCobrar.manana)));
      await tocar(tester, find.byKey(const Key('agendar_hoja_listo')));
      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(a.reprogramadas.single.id, 'q-2');
      expect(a.reprogramadas.single.fecha, DateTime(2026, 10, 24, 10));
      expect(paginaDetalle, findsOneWidget);
    });

    testWidgets('«Sin fecha» tampoco reprograma nada', (tester) async {
      final a = await hastaLaPregunta(tester);

      await tocar(tester, find.byKey(ClavesCuandoCobrar.opcion(CuandoCobrar.sinFecha)));
      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(a.reprogramadas, isEmpty);
      expect(paginaDetalle, findsOneWidget);
    });

    testWidgets('el atrás del sistema deja la cobranza como estaba', (tester) async {
      final a = await hastaLaPregunta(tester);

      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);

      expect(a.reprogramadas, isEmpty);
      expect(paginaDetalle, findsOneWidget);
      expect(find.text(r'$ 400 en efectivo'), findsOneWidget);
    });

    testWidgets(
      'si la cuota quedó vencida, «La que ya estaba» no aparece y no hay ninguna marcada',
      (tester) async {
        final a = await hastaLaPregunta(tester, vencida: true);

        expect(find.text('La que ya estaba'), findsNothing);
        final guardar = tester.widget<FilledButton>(
          find.descendant(
            of: find.byKey(ClavesCuandoCobrar.guardar),
            matching: find.byType(FilledButton),
          ),
        );
        expect(guardar.onPressed, isNull, reason: 'hasta que elija, no se guarda');

        await tocar(tester, find.byKey(ClavesCuandoCobrar.opcion(CuandoCobrar.manana)));
        await tocar(tester, find.byKey(const Key('agendar_hoja_listo')));
        await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));
        expect(a.reprogramadas.single.id, 'q-2');
      },
    );

    testWidgets('con vencida, el atrás del sistema tampoco reprograma', (tester) async {
      final a = await hastaLaPregunta(tester, vencida: true);

      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);

      expect(a.reprogramadas, isEmpty);
      expect(paginaDetalle, findsOneWidget);
    });

    testWidgets('con dos cuotas pregunta por cada una, en orden', (tester) async {
      final a = await hastaLaPregunta(
        tester,
        cuotas: [
          cuotaParcial(numero: 1, id: 'q-1', pagado: 0, fecha: DateTime(2026, 10, 20, 10)),
          cuotaParcial(),
        ],
      );
      expect(find.text(r'María Fernández · cuota 1 · faltan $ 833'), findsOneWidget);
      await tocar(tester, find.byKey(ClavesCuandoCobrar.opcion(CuandoCobrar.sinFecha)));
      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(find.text(r'María Fernández · cuota 2 · faltan $ 433'), findsOneWidget);
      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(find.byKey(ClavesCuandoCobrar.pagina), findsNothing);
      expect(a.reprogramadas, isEmpty);
      expect(paginaDetalle, findsOneWidget);
    });

    testWidgets('si no se pudo mover la cobranza lo dice y la cuota queda como estaba', (
      tester,
    ) async {
      final a = await hastaLaPregunta(tester);
      a.seMueve = false;

      await tocar(tester, find.byKey(ClavesCuandoCobrar.opcion(CuandoCobrar.manana)));
      await tocar(tester, find.byKey(const Key('agendar_hoja_listo')));
      await tocar(tester, find.byKey(ClavesCuandoCobrar.guardar));

      expect(
        find.text(
          'No pudimos cambiar el día de la cuota 2. Sigue con su fecha de antes: cambiala desde la '
          'Agenda.',
        ),
        findsOneWidget,
      );
      expect(a.reprogramadas, isEmpty);
      expect(paginaDetalle, findsOneWidget);
    });

    testWidgets('sin cuotas por reprogramar no pregunta nada', (tester) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '400');

      await tocar(tester, guardarCorreccion);

      expect(find.byKey(ClavesCuandoCobrar.pagina), findsNothing);
      expect(a.reprogramadas, isEmpty);
    });
  });

  group('casos límite', () {
    testWidgets(
      'volver atrás con cambios pregunta: «Seguir escribiendo» se queda y «Descartar» sale',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await escribirMonto(tester, '1000');

        await tocar(tester, find.byKey(const Key('venta_atras')));
        expect(find.text('Descartar'), findsOneWidget);
        await tocar(tester, find.text('Seguir escribiendo'));
        expect(paginaCorregir, findsOneWidget);
        expect(tester.widget<TextField>(campoMonto).controller!.text, '1000');

        await tocar(tester, find.byKey(const Key('venta_atras')));
        await tocar(tester, find.text('Descartar'));

        expect(paginaCorregir, findsNothing);
        expect(a.corr.recibidos, isEmpty);
      },
    );

    testWidgets('volver atrás sin cambios cierra directo', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await tocar(tester, find.byKey(const Key('venta_atras')));

      expect(find.text('Descartar'), findsNothing);
      expect(paginaCorregir, findsNothing);
    });

    testWidgets('volver y reentrar abre con el cobro como está, sin lo que se descartó', (
      tester,
    ) async {
      await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
      await tocar(tester, find.byKey(const Key('venta_atras')));
      await tocar(tester, find.text('Descartar'));

      await irACorregir(tester);

      expect(tester.widget<TextField>(campoMonto).controller!.text, '600');
      expect(find.text('MARCA (OPCIONAL)'), findsNothing);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets('corregir, volver y reentrar muestra lo corregido', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      await irACorregir(tester);

      expect(tester.widget<TextField>(campoMonto).controller!.text, '1.000');
      expect(textoDe('corregir_cobro_ahora_dice'), r'$ 1.000 · efectivo · hoy 14:10');
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets('dos correcciones seguidas se guardan las dos, en orden, sin pisarse', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);
      await irACorregir(tester);
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.transferencia));
      await tocar(tester, guardarCorreccion);

      expect(a.corr.recibidos.map((p) => (p.monto, p.medio)), [
        (100000, MedioCobranza.efectivo),
        (100000, MedioCobranza.transferencia),
      ]);
      expect(textoDe('detalle_cobro_medio'), 'Transferencia');
    });

    testWidgets(
      'una corrección que ya estaba hecha (reintento tras una falla de lectura) no se duplica',
      (tester) async {
        final a = await montarCorregir(tester);
        await irACorregir(tester);
        await escribirMonto(tester, '1000');
        await tocar(tester, guardarCorreccion);
        // El cobro ya tiene $ 1.000: el mismo pedido otra vez dice que ya estaba y no escribe de nuevo.
        final otra = await a.corr.corregir(
          cobranzaId: 'c-1',
          colportorId: 'col-1',
          ahora: ahoraDeLaAnulacion,
          montoCentavos: 100000,
          medio: MedioCobranza.efectivo,
        );

        expect(otra.fold((_) => false, (h) => h.yaEstaba), isTrue);
      },
    );

    testWidgets('un monto muy largo no pasa del tope del campo (14 caracteres)', (tester) async {
      await montarCorregir(tester);
      await irACorregir(tester);

      await escribirMonto(tester, '9' * 30);

      expect(tester.widget<TextField>(campoMonto).controller!.text.length, 14);
      expect(
        elBotonDeCorregir(tester).onPressed,
        isNull,
        reason: 'un monto que no entra no se guarda',
      );
    });

    testWidgets('los datos de la tarjeta tienen tope: marca y aprobación de 40 caracteres', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
      await tocar(tester, find.byKey(const Key('cobro_marca_Otra')));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('cobro_marca_otra')),
          matching: find.byType(TextField),
        ),
        'ñ' * 60,
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('cobro_aprobacion')),
          matching: find.byType(TextField),
        ),
        '7' * 60,
      );
      await asentarAgendar(tester, 3);

      await tocar(tester, guardarCorreccion);

      expect(a.corr.recibidos.single.marca!.runes.length, 40);
      expect(a.corr.recibidos.single.aprobacion!.length, 40);
    });

    testWidgets('con el texto al 200 % en un teléfono chico no se desborda nada', (tester) async {
      await montarCorregir(tester, escala: 2, tamano: const Size(320, 640));
      await irACorregir(tester);
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
      await escribirMonto(tester, '1000');

      expect(tester.takeException(), isNull);
      expect(find.text('Guardar corrección'), findsOneWidget);
      await traerAlAlcance(tester, avisoDelMedio);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el detalle con el aviso de corregido al 200 % tampoco se desborda', (
      tester,
    ) async {
      await montarCorregir(tester, escala: 2, tamano: const Size(320, 640));
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);

      expect(tester.takeException(), isNull);
      await traerAlAlcance(tester, botonAnularDelDetalle);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un cobro que ya no está al guardar vuelve al detalle, que lo dice', (
      tester,
    ) async {
      final a = await montarCorregir(tester);
      await irACorregir(tester);
      await escribirMonto(tester, '1000');
      a.corr.fallas.add(const FailureCobroAusente());
      a.cobros.detalles.remove('c-1');

      await tocar(tester, guardarCorreccion);

      expect(paginaCorregir, findsNothing);
      expect(find.byKey(const Key('detalle_cobro_ausente')), findsOneWidget);
    });
  });
}
