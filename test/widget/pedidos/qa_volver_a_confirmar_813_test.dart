// QA de #813 («Volver a confirmar», HU-STK-009): los casos límite que el implementador no probó, uno por test.
// El canvas 37 no dibuja «No se pudo confirmar»; la salida se compara con 37B·03 y 37C. Los hallazgos van con
// `skip`.
import 'dart:async';

import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/presentation/textos_pedidos.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';
import '../../helpers/qa_volver_a_confirmar_813_estados.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;

void main() {
  group('el aviso de la falla al guardar, a la vista', () {
    for (final (nombre, tamano) in [
      ('360×640', telefonoChico813),
      ('412×915', telefonoGrande813),
    ]) {
      for (final escala in [1.0, 2.0]) {
        testWidgets(
          'con doce líneas, $nombre, texto $escala×: el aviso rojo y «Reintentar» quedan dentro de la pantalla',
          (tester) async {
            final a = arnes813(pedido: rechazado813(lineas: 12));
            a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
            await montarDetalle(tester, a, 'ped-1', tamano: tamano, escala: escala);
            await abrirConteo813(tester);
            await confirmar813(tester);
            await tester.pump(const Duration(milliseconds: 400));

            final aviso = _t(const FailureRecepcionNoGuardada().mensaje);
            expect(aviso, findsOneWidget);
            final caja = tester.getRect(aviso);
            final pantalla = Offset.zero & tamano;
            expect(
              pantalla.contains(caja.topLeft) && pantalla.contains(caja.bottomRight),
              isTrue,
              reason: 'el aviso quedó en $caja, fuera de $pantalla',
            );
            final boton = tester.getRect(find.byKey(ctaPedidos813).last);
            expect(
              caja.bottom <= boton.top + 0.5,
              isTrue,
              reason: 'el aviso queda tapado por el pie',
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('el aviso de la falla se anuncia al lector de pantalla (región viva)', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      final a = arnes813();
      a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarDetalle(tester, a, 'ped-1');
      await abrirConteo813(tester);
      await confirmar813(tester);

      expect(
        tester.getSemantics(_t(const FailureRecepcionNoGuardada().mensaje)),
        isSemantics(isLiveRegion: true),
      );
      manejador.dispose();
    });
  });

  group('acciones superpuestas y reentrada', () {
    testWidgets(
      'salir con «atrás» mientras guarda y que termine después: sin excepción y una sola vez',
      (tester) async {
        final a = arnes813();
        final espera = a.recepcion!.espera = Completer<void>();
        await montarDetalle(tester, a, 'ped-1');
        await abrirConteo813(tester);
        await tocar(tester, find.byKey(ctaPedidos813).last, cuadros: 8);
        await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
        expect(_t('Guardando…'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        espera.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(a.recepcion!.llamadas, 1);
        // Termine donde termine la colportora, el detalle no vuelve a ofrecer el botón si ya se guardó.
        expect(find.text('Volver a confirmar'), findsNothing);
      },
    );

    testWidgets(
      'la falla, salir y reentrar: el conteo vuelve a lo contado la vez anterior y no queda el error',
      (tester) async {
        final a = arnes813();
        a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
        await montarDetalle(tester, a, 'ped-1');
        await abrirConteo813(tester);
        await tocar(tester, find.byKey(const Key('recibido_menos_l3')), cuadros: 1);
        await confirmar813(tester);
        expect(_t(const FailureRecepcionNoGuardada().mensaje), findsOneWidget);

        await volver813(tester);
        expect(_t('Volver a confirmar'), findsOneWidget);
        await abrirConteo813(tester);
        expect(_t(const FailureRecepcionNoGuardada().mensaje), findsNothing);
        expect(_cantidad(tester, 'l3'), '20');
        expect(tester.widget<FilledButton>(find.byKey(ctaPedidos813).last).onPressed, isNotNull);
      },
    );

    testWidgets('después de la falla el aviso de qué revisar sigue a la vista, una sola vez', (
      tester,
    ) async {
      final a = arnes813();
      a.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
      await montarDetalle(tester, a, 'ped-1');
      await abrirConteo813(tester);
      await confirmar813(tester);

      final aviso = TextosPedidos.avisoVolverAConfirmar(CausaDelRechazoAlConfirmar.horaNoValida);
      expect(_t(aviso), findsOneWidget);
      expect(find.textContaining('La vez anterior', skipOffstage: false), findsOneWidget);
    });

    testWidgets(
      'el servidor rechaza la segunda con otro código: el detalle ofrece repetir y el conteo parte del último',
      (tester) async {
        final a = arnes813();
        await montarDetalle(tester, a, 'ped-1');
        await abrirConteo813(tester);
        await tocar(tester, find.byKey(const Key('recibido_menos_l3')), cuadros: 1);
        await confirmar813(tester);
        await volver813(tester);
        expect(_t('Recibido hoy 14:40'), findsOneWidget);

        // El servidor la rechazó con RC003: el teléfono vuelve a «No se pudo confirmar» con lo último contado.
        a.pedidos.pedidos[0] = sinConfirmarConCuenta(
          causa: CausaDelRechazoAlConfirmar.masDeLoDespachado,
          cuenta: const [4, 1, 19],
        );
        a.pedidos.cambiar();
        await tester.pump();
        await tester.pump();

        expect(
          _t(
            TextosPedidos.noSePudoConfirmar(
              CausaDelRechazoAlConfirmar.masDeLoDespachado,
              conBoton: true,
            ),
          ),
          findsOneWidget,
        );
        expect(_t('Volver a confirmar'), findsOneWidget);
        await abrirConteo813(tester);
        expect(_cantidad(tester, 'l3'), '19');
        expect(
          _t(TextosPedidos.avisoVolverAConfirmar(CausaDelRechazoAlConfirmar.masDeLoDespachado)),
          findsOneWidget,
        );
      },
    );
  });

  group('las líneas que el servidor ya aceptó quedan firmes', () {
    bool habilitado(WidgetTester tester, String clave) =>
        tester.widget<IconButton>(find.byKey(Key(clave))).onPressed != null;

    testWidgets('con RC004 todas están firmes: los − y + quedan apagados y se confirma igual', (
      tester,
    ) async {
      final a = arnes813();
      await montarDetalle(tester, a, 'ped-1');
      await abrirConteo813(tester);

      for (final l in ['l1', 'l2', 'l3']) {
        expect(habilitado(tester, 'recibido_menos_$l'), isFalse, reason: l);
        expect(habilitado(tester, 'recibido_mas_$l'), isFalse, reason: l);
      }
      expect(_cantidad(tester, 'l2'), '1');
      expect(find.textContaining('ya está guardado y no se cambia'), findsOneWidget);

      await confirmar813(tester);
      expect(a.recepcion!.confirmadas.single.recibidoPorLinea, {'l1': 4, 'l2': 1, 'l3': 20});
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
    });

    testWidgets('con RC003 solo se puede cambiar la línea que rechazó el servidor', (tester) async {
      final a = arnes813(pedido: rechazado813(causa: CausaDelRechazoAlConfirmar.masDeLoDespachado));
      await montarDetalle(tester, a, 'ped-1');
      await abrirConteo813(tester);

      for (final l in ['l1', 'l2']) {
        expect(habilitado(tester, 'recibido_menos_$l'), isFalse, reason: l);
      }
      expect(habilitado(tester, 'recibido_menos_l3'), isTrue);
      expect(_cantidad(tester, 'l3'), '20');
      expect(find.textContaining('en algún producto'), findsOneWidget);

      await tocar(tester, find.byKey(const Key('recibido_menos_l3')), cuadros: 1);
      await confirmar813(tester);
      expect(a.recepcion!.confirmadas.single.recibidoPorLinea, {'l1': 4, 'l2': 1, 'l3': 19});
    });

    testWidgets(
      'con RC003 y todas firmes (la línea ya no se puede corregir) no hay «Volver a confirmar»',
      (tester) async {
        final todasFirmes = pedidoDe(
          id: 'ped-1',
          estado: EstadoDelPedido.noSePudoConfirmar,
          rechazoAlConfirmar: CausaDelRechazoAlConfirmar.masDeLoDespachado,
          numero: 200,
          lineas: const [
            LineaDelPedido(
              id: 'l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
          ],
        );
        await montarDetalle(tester, arnes813(pedido: todasFirmes), 'ped-1');

        expect(find.byKey(ctaPedidos813), findsNothing);
        expect(find.textContaining('«Volver a confirmar»'), findsNothing);
        // Sin salida propia, el aviso manda al coordinador: nunca un error sin salida.
        expect(find.textContaining('coordinador'), findsOneWidget);
      },
    );
  });

  group('«Abrir ajustes de fecha y hora» (RC004)', () {
    const boton = Key('pedido_abrir_ajustes_hora');

    testWidgets(
      'en Android el botón abre los ajustes una sola vez aunque se toque dos veces seguidas',
      (tester) async {
        final aj = AjustesQA813()..espera = Completer<void>();
        await montarDetalle(tester, arnes813(ajustes: aj), 'ped-1');
        await tocar(tester, find.byKey(boton), cuadros: 1);
        await tester.tap(find.byKey(boton), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
        expect(aj.fechaYHoraAbiertos, 1);

        aj.espera!.complete();
        await tester.pumpAndSettle();
        expect(aj.fechaYHoraAbiertos, 1);
        expect(tester.widget<FilledButton>(find.byKey(ctaPedidos813)).onPressed, isNotNull);
        expect(find.byKey(boton), findsOneWidget);
      },
    );

    testWidgets(
      'si no se pudieron abrir, un aviso dice cómo llegar a mano y el botón sigue a mano',
      (tester) async {
        final aj = AjustesQA813()..abre = false;
        await montarDetalle(tester, arnes813(ajustes: aj), 'ped-1');
        await tocar(tester, find.byKey(boton), cuadros: 8);

        expect(_t(TextosPedidos.noPudimosAbrirAjustesDeFechaYHora), findsOneWidget);
        await tocar(tester, find.byKey(boton), cuadros: 8);
        expect(aj.fechaYHoraAbiertos, 2, reason: 'se puede reintentar');
      },
    );

    testWidgets('si abrirlos lanza una excepción no queda trabado', (tester) async {
      final aj = _AjustesQueLanzan();
      await montarDetalle(tester, arnes813(ajustes: aj), 'ped-1');
      await tocar(tester, find.byKey(boton), cuadros: 8);
      expect(tester.takeException(), isNull);
      expect(_t(TextosPedidos.noPudimosAbrirAjustesDeFechaYHora), findsOneWidget);
    });

    testWidgets('salir de la pantalla mientras se abren los ajustes no deja una excepción', (
      tester,
    ) async {
      final aj = AjustesQA813()..espera = Completer<void>();
      await montarDetalle(tester, arnes813(ajustes: aj), 'ped-1');
      await tocar(tester, find.byKey(boton), cuadros: 1);
      await tester.pumpWidget(const SizedBox());
      aj.espera!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('en iOS no hay botón y el texto trae la ruta de fecha y hora', (tester) async {
      await montarDetalle(tester, arnes813(ios: true), 'ped-1');
      expect(find.byKey(boton), findsNothing);
      expect(find.textContaining(RutasDeAjustesEnIos.fechaYHora), findsOneWidget);
      expect(_t('Volver a confirmar'), findsOneWidget);
    });

    testWidgets('sin el flujo de confirmar el aviso no manda a los ajustes ni hay botón', (
      tester,
    ) async {
      await montarDetalle(tester, arnes813(conFlujo: false), 'ped-1');
      expect(find.byKey(boton), findsNothing);
      expect(find.textContaining('Abrir ajustes'), findsNothing);
    });
  });

  group('sin conexión', () {
    testWidgets('volver a confirmar sin señal no se bloquea: guarda y dice «Recibido»', (
      tester,
    ) async {
      final a = arnes813();
      await montarRecibir(tester, a, 'ped-1', conexion: TipoConexion.sinConexion);
      expect(find.textContaining('Sin conexión'), findsWidgets);
      expect(
        _t(TextosPedidos.avisoVolverAConfirmar(CausaDelRechazoAlConfirmar.horaNoValida)),
        findsOneWidget,
      );

      await confirmar813(tester);

      expect(a.recepcion!.llamadas, 1);
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
    });
  });

  group('el botón del detalle, a mano en todos los tamaños', () {
    for (final (nombre, tamano) in [
      ('320×568', const Size(320, 568)),
      ('360×640', telefonoChico813),
    ]) {
      testWidgets(
        'con texto al 200 % a $nombre y doce líneas: «Volver a confirmar» se alcanza con el scroll y se toca',
        (tester) async {
          await montarDetalle(
            tester,
            arnes813(pedido: rechazado813(lineas: 12)),
            'ped-1',
            tamano: tamano,
            escala: 2,
          );
          await tester.ensureVisible(find.byKey(ctaPedidos813));
          await tester.pump();
          final boton = tester.getRect(find.byKey(ctaPedidos813));
          expect(boton.bottom <= tamano.height, isTrue, reason: 'el botón queda en $boton');
          expect(boton.height >= 48, isTrue);
          await tester.tap(find.byKey(ctaPedidos813));
          await tester.pumpAndSettle();
          expect(_t('¿Qué te llegó?'), findsOneWidget);
        },
      );
    }
  });
}

/// El pedido rechazado con otra cuenta por línea (`l1`, `l2`, `l3`).
Pedido sinConfirmarConCuenta({
  required CausaDelRechazoAlConfirmar causa,
  required List<int> cuenta,
}) => pedidoDe(
  id: 'ped-1',
  estado: EstadoDelPedido.noSePudoConfirmar,
  rechazoAlConfirmar: causa,
  fecha: DateTime(2026, 11, 20, 9, 30),
  numero: 200,
  recibidoEn: DateTime(2026, 11, 23, 14, 40),
  lineas: [
    LineaDelPedido(id: 'l1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: cuenta[0]),
    LineaDelPedido(id: 'l2', productoId: 'p-hijos', cantidad: 2, cantidadRecibida: cuenta[1]),
    LineaDelPedido(id: 'l3', productoId: 'p-vida', cantidad: 20, cantidadRecibida: cuenta[2]),
  ],
);

/// Un abridor de ajustes que se cae.
final class _AjustesQueLanzan extends AjustesQA813 {
  @override
  Future<bool> abrirFechaYHora() async => throw StateError('sin canal');
}
