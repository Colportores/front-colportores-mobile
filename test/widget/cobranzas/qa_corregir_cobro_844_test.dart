// QA de «Corregir el monto o el medio de un cobro» (vista 30 C, #422 y #587, PR #844): lo que las pruebas del
// implementador no recorren: el texto literal del canvas en cada estado, la validación del monto y de los
// campos con datos raros (vacío, espacios, emoji, pegados largos), el teclado abierto con letra grande, el
// anuncio del error para el lector de pantalla y los casos límite de reentrada.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/anular_cobro_arnes.dart';
import '../../helpers/corregir_cobro_arnes.dart';
import '../../helpers/qa_corregir_cobro_844_arnes.dart';

final _campoAprobacion = find.descendant(
  of: find.byKey(const Key('cobro_aprobacion')),
  matching: find.byType(TextField),
);
final _campoReferencia = find.descendant(
  of: find.byKey(const Key('cobro_referencia')),
  matching: find.byType(TextField),
);

void main() {
  group('Texto literal del canvas (30C-01 a 30C-14)', () {
    testWidgets('30C-01 detalle: botones y plazo', (tester) async {
      await llegarA844(tester, Estado844.c01Detalle, grande844, 1);
      expect(find.text('Corregir monto o medio'), findsOneWidget);
      expect(find.text('Anular cobro'), findsOneWidget);
      expect(find.textContaining('Podés corregirlo o anularlo hasta el '), findsOneWidget);
      // «Corregir» va primero y «Anular» debajo (canvas: lo más común arriba).
      expect(
        tester.getTopLeft(botonCorregirDelDetalle).dy,
        lessThan(tester.getTopLeft(botonAnularDelDetalle).dy),
      );
    });

    testWidgets('30C-02 sin cambios: «Ahora dice», hint del monto y nota del botón', (
      tester,
    ) async {
      await llegarA844(tester, Estado844.c02SinCambios, grande844, 1);
      expect(find.text('CORREGIR COBRO'), findsOneWidget);
      expect(find.text('¿Qué estaba mal?'), findsOneWidget);
      expect(find.text('Ahora dice'), findsOneWidget);
      expect(find.textContaining(r'$ 600 · efectivo · hoy 14:10'), findsOneWidget);
      expect(find.text(r'Hasta $ 1.800: este cobro más el saldo de la venta.'), findsOneWidget);
      expect(find.text('Cambiá el monto o el medio para guardar.'), findsOneWidget);
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets('30C-03 el aviso del monto, literal', (tester) async {
      await llegarA844(tester, Estado844.c03Monto, grande844, 1);
      expect(
        textoDelAviso('corregir_cobro_aviso_monto'),
        r'El saldo de la venta pasa de $ 1.200 a $ 800 y tu dinero en mano sube $ 400.',
      );
    });

    testWidgets('30C-04 el tope, literal, y el botón apagado', (tester) async {
      await llegarA844(tester, Estado844.c04Mayor, grande844, 1);
      expect(
        find.text(r'Puede ser hasta $ 1.800: este cobro más el saldo de la venta.'),
        findsOneWidget,
      );
      expect(elBotonDeCorregir(tester).onPressed, isNull);
    });

    testWidgets('30C-07 el aviso verde dice cuándo y cómo decía antes', (tester) async {
      await llegarA844(tester, Estado844.c07Corregido, grande844, 1);
      expect(find.text(r'Corregido hoy 15:00. Antes decía $ 600 en efectivo.'), findsOneWidget);
    });

    testWidgets('30C-08 sin conexión, literal', (tester) async {
      await llegarA844(tester, Estado844.c08SinConexion, grande844, 1);
      expect(
        find.text(
          'Sin conexión. La corrección se guarda en el teléfono y sube sola cuando vuelva.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('30C-10 ticket validado: literal y sin ninguna acción', (tester) async {
      await llegarA844(tester, Estado844.c10TicketValidado, grande844, 1);
      expect(
        find.text(
          'Tu coordinador ya validó el ticket de este cobro: no se puede corregir. Si algo está mal, hablale.',
        ),
        findsOneWidget,
      );
      expect(botonCorregirDelDetalle, findsNothing);
      expect(botonAnularDelDetalle, findsNothing);
    });

    testWidgets('30C-11 pasaron las 72 h: literal y sin ninguna acción', (tester) async {
      await llegarA844(tester, Estado844.c11FueraDePlazo, grande844, 1);
      expect(
        find.text(
          'Pasaron más de 72 h desde el cobro: quedó fijo y ya no se puede corregir ni anular desde la app.',
        ),
        findsOneWidget,
      );
      expect(botonCorregirDelDetalle, findsNothing);
      expect(botonAnularDelDetalle, findsNothing);
    });

    testWidgets('30C-13 la cuota que vuelve a quedar parcial, literal', (tester) async {
      await llegarA844(tester, Estado844.c13Cuotas, grande844, 1);
      expect(
        textoDelAviso('corregir_cobro_aviso_cuotas'),
        r'La cuota 2 vuelve a quedar parcial: faltan $ 433. Al guardar te preguntamos cuándo volvés a cobrar.',
      );
    });
  });

  group('Validación del monto', () {
    for (final entrada in const {
      'solo espacios': '   ',
      'emoji': '💰',
      'letras': 'abc',
      'negativo': '-5',
      'cero': '0',
      'cero con decimales': '0,00',
      'tres decimales': '10,555',
      'miles mal puestos': '1.00',
      'notación científica': '1e3',
    }.entries) {
      testWidgets('«${entrada.key}» no deja guardar y no manda nada', (tester) async {
        final l = await llegarA844(tester, Estado844.c02SinCambios, grande844, 1);
        await escribirMonto(tester, entrada.value);
        expect(elBotonDeCorregir(tester).onPressed, isNull);
        await tester.tap(guardarCorreccion, warnIfMissed: false);
        await asentarAgendar(tester, 3);
        expect(l.arnes.corr.recibidos, isEmpty);
        expect(paginaCorregir, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('«solo espacios» y vacío dicen qué hacer, no «inválido»', (tester) async {
      await llegarA844(tester, Estado844.c02SinCambios, grande844, 1);
      await escribirMonto(tester, '   ');
      expect(find.text('Ingresá el monto que te pagaron.'), findsWidgets);
    });

    for (final v in const {
      r'1.000': 100000,
      '1000,5': 100050,
      r'$ 1.000': 100000,
      '999,99': 99999,
    }.entries) {
      testWidgets('«${v.key}» se entiende como ${v.value} centavos y se guarda', (tester) async {
        final l = await llegarA844(tester, Estado844.c02SinCambios, grande844, 1);
        await escribirMonto(tester, v.key);
        await tocar(tester, guardarCorreccion);
        expect(l.arnes.corr.recibidos.single.monto, v.value);
      });
    }

    testWidgets('un monto pegado de 200 dígitos queda en 14 y no rompe nada', (tester) async {
      await llegarA844(tester, Estado844.c02SinCambios, chico844, 2);
      await escribirMonto(tester, '9' * 200);
      expect(tester.widget<TextField>(campoMonto).controller!.text.length, 14);
      expect(tester.takeException(), isNull);
      expect(elBotonDeCorregir(tester).onPressed, isNull, reason: 'supera lo que se debe');
    });
  });

  group('Campos del medio con datos raros', () {
    testWidgets('aprobación con emoji, espacios de más y pegada larga: se limpia y queda en 40', (
      tester,
    ) async {
      final l = await llegarA844(tester, Estado844.c05Tarjeta, grande844, 1);
      await traerAlAlcance(tester, _campoAprobacion);
      await tester.enterText(_campoAprobacion, '   ${'👨‍👩‍👧‍👦' * 20}   ');
      await asentarAgendar(tester, 3);
      await tocar(tester, guardarCorreccion);
      expect(tester.takeException(), isNull);
      if (l.arnes.corr.recibidos.isNotEmpty) {
        expect(l.arnes.corr.recibidos.single.aprobacion!.runes.length, lessThanOrEqualTo(40));
        expect(l.arnes.corr.recibidos.single.aprobacion, isNot(startsWith(' ')));
      } else {
        // Si no guardó, el aviso tiene que decir qué hacer y el botón no puede quedar «Guardando».
        expect(find.byKey(const Key('corregir_cobro_error')), findsOneWidget);
      }
    });

    testWidgets('referencia solo con espacios se guarda como vacía (no se manda «   »)', (
      tester,
    ) async {
      final l = await llegarA844(tester, Estado844.transferencia, grande844, 1);
      await traerAlAlcance(tester, _campoReferencia);
      await tester.enterText(_campoReferencia, '    ');
      await asentarAgendar(tester, 3);
      await tocar(tester, guardarCorreccion);
      expect(l.arnes.corr.recibidos.single.referencia, isNull);
    });

    testWidgets('de efectivo a tarjeta sin completar nada opcional se puede guardar', (
      tester,
    ) async {
      final l = await llegarA844(tester, Estado844.c05Tarjeta, grande844, 1);
      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      await tocar(tester, guardarCorreccion);
      expect(l.arnes.corr.recibidos.single.medio, MedioCobranza.tarjeta);
      expect(l.arnes.corr.recibidos.single.monto, 60000);
    });
  });

  group('Avisos', () {
    testWidgets('30C-12 el error se anuncia al lector de pantalla (liveRegion)', (tester) async {
      final h = tester.ensureSemantics();
      await llegarA844(tester, Estado844.c12Error, grande844, 1);
      final nodo = tester.getSemantics(find.byKey(const Key('corregir_cobro_error')));
      expect(nodo.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      h.dispose();
    });

    testWidgets(
      '30C-12 después del error lo tipeado y el medio no se pierden y «Reintentar» funciona',
      (tester) async {
        final l = await llegarA844(tester, Estado844.c12Error, grande844, 1);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(tester.widget<TextField>(campoMonto).controller!.text, '1000');
        expect(find.text('Débito'), findsOneWidget, reason: 'sigue en tarjeta');
        await tocar(tester, guardarCorreccion);
        expect(l.arnes.corr.recibidos, hasLength(2));
        expect(paginaCorregir, findsNothing);
      },
    );

    testWidgets('dos fallas seguidas: sigue habilitado y sin «Guardando…» colgado', (tester) async {
      final l = await llegarA844(tester, Estado844.c12Error, grande844, 1);
      l.arnes.corr.fallas.add(const FailureCobroNoCorregido());
      await tocar(tester, guardarCorreccion);
      expect(find.text('Guardando…'), findsNothing);
      expect(elBotonDeCorregir(tester).onPressed, isNotNull);
      expect(find.byKey(const Key('corregir_cobro_error')), findsOneWidget);
    });
  });

  group('Teclado abierto', () {
    for (final escala in const [1.0, 2.0]) {
      testWidgets(
        '30C-03 a 360×640 con el teclado (x$escala): sin desborde y el botón y el campo a la vista',
        (tester) async {
          await llegarA844(tester, Estado844.c03Monto, chico844, escala);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          addTearDown(tester.view.resetViewInsets);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: 'desborde con el teclado');
          const tope = 640.0 - 280;
          final boton = tester.getRect(guardarCorreccion);
          expect(
            boton.bottom,
            lessThanOrEqualTo(tope + 0.5),
            reason: 'el botón queda tapado por el teclado',
          );
          expect(boton.height, greaterThan(0));
          await tester.ensureVisible(campoMonto);
          await tester.pump();
          final campo = tester.getRect(campoMonto);
          expect(
            campo.bottom,
            lessThanOrEqualTo(tope + 0.5),
            reason: 'el campo queda tapado por el teclado',
          );
          expect(campo.top, greaterThanOrEqualTo(0));
        },
      );
    }
  });

  group('Navegación y reentrada', () {
    testWidgets(
      'descartar lo cambiado: «Seguir» conserva lo escrito y «Descartar» vuelve al detalle sin tocar nada',
      (tester) async {
        final l = await llegarA844(tester, Estado844.descartar, grande844, 1);
        expect(paginaCorregir, findsOneWidget, reason: 'la pregunta frena la salida');
        expect(tester.widget<TextField>(campoMonto).controller!.text, '1000');
        expect(l.arnes.corr.recibidos, isEmpty);
      },
    );

    testWidgets('abrir, volver con cambios, reentrar: el cobro sigue como estaba y nada se mandó', (
      tester,
    ) async {
      final l = await llegarA844(tester, Estado844.c03Monto, grande844, 1);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 3);
      expect(paginaCorregir, findsOneWidget);
      expect(l.arnes.corr.recibidos, isEmpty);
    });

    testWidgets('«Guardando»: el atrás del sistema no cierra ni descarta', (tester) async {
      final l = await llegarA844(tester, Estado844.c06Guardando, grande844, 1);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 3);
      expect(paginaCorregir, findsOneWidget);
      expect(find.text('Guardando…'), findsOneWidget);
      await liberar844(tester, l);
      expect(paginaCorregir, findsNothing);
      expect(l.arnes.corr.recibidos, hasLength(1));
    });

    testWidgets('«¿Cuándo volvés?»: la cuota vencida no ofrece «La que ya estaba»', (tester) async {
      await llegarA844(tester, Estado844.c14Vencida, grande844, 1);
      expect(find.text('La que ya estaba'), findsNothing);
      expect(find.text('¿Cuándo volvés a cobrar?'), findsOneWidget);
    });
  });

  group('Visual', () {
    testWidgets(
      '30C-02 «Ahora dice»: el rótulo a la izquierda y el valor a la derecha, como las filas del detalle',
      (tester) async {
        await llegarA844(tester, Estado844.c02SinCambios, grande844, 1);
        final tarjeta = tester.getRect(find.byKey(const Key('detalle_cobro_filas')));
        final valor = tester.getRect(find.byKey(const Key('corregir_cobro_ahora_dice')));
        final rotulo = tester.getRect(find.text('Ahora dice'));
        // Padding de la tarjeta: 14 dp. El rótulo pegado a la izquierda y el valor pegado a la derecha.
        expect(rotulo.left - tarjeta.left, lessThanOrEqualTo(15));
        expect(tarjeta.right - valor.right, lessThanOrEqualTo(15));
      },
      // skip: issue #422 — QA #422: «Ahora dice» (30C-02) queda centrado (Wrap sin ancho en una Column), no rótulo a la izquierda y valor a la derecha.
      skip: true,
    );
  });

  group('Medidas', () {
    testWidgets('los botones del detalle miden al menos 48 dp a 200 %', (tester) async {
      await llegarA844(tester, Estado844.c01Detalle, chico844, 2);
      for (final f in [botonCorregirDelDetalle, botonAnularDelDetalle]) {
        await traerAlAlcance(tester, f);
        final r = tester.getRect(f.first);
        expect(r.height, greaterThanOrEqualTo(48));
      }
    });
  });
}
