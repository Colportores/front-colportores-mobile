// «Volver a confirmar» (vista 37B·03 y 37C, HU-STK-009, #812, seguimiento de #805): el servidor rechazó la
// confirmación de lo recibido por algo que la colportora corrige (`RC003`, contó de más; `RC004`, la hora de
// su teléfono). El detalle ofrece «Volver a confirmar», que reabre el conteo; con el resto de los códigos
// sigue «Avisale a tu coordinador», sin botón. Los casos límite del flujo: doble toque, falla a mitad de
// guardar, dos acciones seguidas, volver atrás y reentrar, y datos límite (texto al 200 %, lista larga).
import 'dart:async';

import 'package:colportores_mobile/core/dispositivo/abridor_ajustes_sistema.dart';
import 'package:colportores_mobile/core/dispositivo/ajustes_en_esta_plataforma.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/presentation/textos_pedidos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pedidos_arnes.dart';
import '../../helpers/pedidos_falsos.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'sc-l1'; // Salud y Hogar: 4, contó 4
const _l2 = 'sc-l2'; // Nuestros Hijos: 2, contó 1
const _l3 = 'sc-l3'; // Vida Feliz: 20, contó 20

Pedido _sinConfirmar({
  CausaDelRechazoAlConfirmar causa = CausaDelRechazoAlConfirmar.horaNoValida,
  List<LineaDelPedido>? lineas,
}) => pedidoDe(
  id: 'sc',
  estado: EstadoDelPedido.noSePudoConfirmar,
  rechazoAlConfirmar: causa,
  fecha: DateTime(2026, 11, 20, 9, 30),
  numero: 200,
  recibidoEn: DateTime(2026, 11, 21, 14, 40),
  lineas:
      lineas ??
      const [
        LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
        LineaDelPedido(id: _l2, productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 1),
        LineaDelPedido(id: _l3, productoId: 'p-vida', cantidad: 20, cantidadRecibida: 20),
      ],
);

ArnesDePedidos _arnes({
  Pedido? pedido,
  bool conFlujo = true,
  _AjustesFalsos? ajustes,
  bool puedeAbrirAjustes = true,
}) {
  final p = PedidosFalsos([pedido ?? _sinConfirmar()]);
  return ArnesDePedidos(
    pedidos: p,
    recepcion: conFlujo ? RecepcionFalsa(p) : null,
    extras: [
      abridorAjustesSistemaProvider.overrideWithValue(ajustes ?? _AjustesFalsos()),
      puedeAbrirAjustesDelSistemaProvider.overrideWithValue(puedeAbrirAjustes),
    ],
  );
}

/// El abridor de ajustes del sistema: cuenta cuántas veces abrió la fecha y la hora y puede fallar o esperar.
final class _AjustesFalsos implements AbridorAjustesSistema {
  var fechaYHoraAbiertos = 0;
  var abre = true;
  Completer<void>? espera;

  @override
  Future<bool> abrirFechaYHora() async {
    fechaYHoraAbiertos++;
    await espera?.future;
    return abre;
  }

  @override
  Future<bool> abrirSeguridad() async => true;

  @override
  Future<bool> abrirAlmacenamiento() async => true;

  @override
  Future<bool> abrirRed() async => true;
}

String _cantidad(WidgetTester tester, String linea) =>
    tester.widget<Text>(find.byKey(Key('recibido_cantidad_$linea'))).data!;

Future<void> _abrirDesdeElDetalle(WidgetTester tester) async {
  // Con el texto grande el botón queda abajo de la lista: se lleva a la vista antes de tocarlo.
  await tester.ensureVisible(find.byKey(_cta));
  await tester.pump();
  await tester.tap(find.byKey(_cta));
  await tester.pumpAndSettle();
}

Future<void> _confirmar(WidgetTester tester) async {
  await tocar(tester, find.byKey(_cta).last, cuadros: 8);
  await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
  await tester.pumpAndSettle();
}

Future<void> _volver(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  group('37B·03 · el detalle de «No se pudo confirmar»', () {
    for (final causa in [
      CausaDelRechazoAlConfirmar.masDeLoDespachado,
      CausaDelRechazoAlConfirmar.horaNoValida,
    ]) {
      testWidgets('con $causa ofrece «Volver a confirmar» y el aviso manda a tocarlo', (
        tester,
      ) async {
        await montarDetalle(tester, _arnes(pedido: _sinConfirmar(causa: causa)), 'sc');

        final texto = TextosPedidos.noSePudoConfirmar(causa, conBoton: true);
        expect(_t(texto), findsOneWidget);
        expect(texto, contains('«Volver a confirmar»'));
        expect(texto.toLowerCase(), isNot(contains('coordinador')));
        expect(_t('Volver a confirmar'), findsOneWidget);
        expect(find.byKey(_cta), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
        // El estado y lo que contó, igual que antes; sin los botones de otros estados.
        expect(_t('No se pudo confirmar'), findsOneWidget);
        expect(_t('4 de 4'), findsOneWidget);
        expect(_t('1 de 2'), findsOneWidget);
        expect(find.text('Confirmar lo recibido'), findsNothing);
        expect(find.text('Cancelar pedido'), findsNothing);
        expect(find.text('Armar uno nuevo'), findsNothing);
      });
    }

    testWidgets('RC004 dice cómo corregir la hora; RC003, qué revisar', (tester) async {
      expect(
        TextosPedidos.noSePudoConfirmar(CausaDelRechazoAlConfirmar.horaNoValida, conBoton: true),
        contains('Corregí la fecha y la hora'),
      );
      expect(
        TextosPedidos.noSePudoConfirmar(
          CausaDelRechazoAlConfirmar.masDeLoDespachado,
          conBoton: true,
        ),
        contains('Revisá lo que te llegó'),
      );
    });

    for (final causa in [
      CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
      CausaDelRechazoAlConfirmar.faltoContar,
      CausaDelRechazoAlConfirmar.noPermitido,
      CausaDelRechazoAlConfirmar.otra,
    ]) {
      testWidgets('con $causa sigue «Avisale a tu coordinador», sin botón', (tester) async {
        await montarDetalle(tester, _arnes(pedido: _sinConfirmar(causa: causa)), 'sc');

        final texto = TextosPedidos.noSePudoConfirmar(causa);
        expect(_t(texto), findsOneWidget);
        expect(texto.toLowerCase(), contains('avisale a tu coordinador'));
        expect(_t('Volver a confirmar'), findsNothing);
        expect(find.byKey(_cta), findsNothing);
      });
    }

    testWidgets('sin el flujo de confirmar disponible no hay botón y el aviso no manda a tocarlo', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(conFlujo: false), 'sc');

      expect(_t('Volver a confirmar'), findsNothing);
      expect(find.byKey(_cta), findsNothing);
      expect(
        _t(TextosPedidos.noSePudoConfirmar(CausaDelRechazoAlConfirmar.horaNoValida)),
        findsOneWidget,
      );
      expect(find.textContaining('«Volver a confirmar»'), findsNothing);
    });
  });

  group('37C · reabrir el conteo', () {
    testWidgets(
      'arranca con lo que contó la vez anterior (no con lo despachado) y dice qué revisar',
      (tester) async {
        await montarDetalle(tester, _arnes(), 'sc');
        await _abrirDesdeElDetalle(tester);

        expect(_t('¿Qué te llegó?'), findsOneWidget);
        expect(_cantidad(tester, _l1), '4');
        expect(_cantidad(tester, _l2), '1');
        expect(_cantidad(tester, _l3), '20');
        expect(_t('Autorizaron 2 · faltan 1'), findsOneWidget);
        expect(_t('25 de 26'), findsOneWidget);
        expect(
          _t(TextosPedidos.avisoVolverAConfirmar(CausaDelRechazoAlConfirmar.horaNoValida)),
          findsOneWidget,
        );
        expect(find.text('Confirmar lo recibido'), findsOneWidget);
      },
    );

    testWidgets(
      'con RC004 las líneas que el servidor ya aceptó quedan fijas: no se pueden cambiar y el aviso lo dice',
      (tester) async {
        final p = _sinConfirmar(
          lineas: const [
            LineaDelPedido(
              id: _l1,
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
            LineaDelPedido(
              id: _l2,
              productoId: 'p-hijos',
              cantidad: 2,
              cantidadRecibida: 1,
              cantidadFirme: true,
            ),
          ],
        );
        final arnes = _arnes(pedido: p);
        await montarDetalle(tester, arnes, 'sc');
        await _abrirDesdeElDetalle(tester);

        for (final l in [_l1, _l2]) {
          expect(tester.widget<IconButton>(find.byKey(Key('recibido_mas_$l'))).onPressed, isNull);
          expect(tester.widget<IconButton>(find.byKey(Key('recibido_menos_$l'))).onPressed, isNull);
        }
        expect(_cantidad(tester, _l2), '1');
        expect(find.textContaining('ya está guardado y no se cambia'), findsOneWidget);

        await _confirmar(tester);
        expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 1});
      },
    );

    testWidgets(
      'con RC003 solo se puede corregir la línea que el servidor rechazó; las otras quedan fijas',
      (tester) async {
        final p = _sinConfirmar(
          causa: CausaDelRechazoAlConfirmar.masDeLoDespachado,
          lineas: const [
            LineaDelPedido(
              id: _l1,
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
            LineaDelPedido(
              id: _l3,
              productoId: 'p-vida',
              cantidad: 20,
              cantidadAutorizada: 15,
              cantidadRecibida: 20,
            ),
          ],
        );
        final arnes = _arnes(pedido: p);
        await montarDetalle(tester, arnes, 'sc');
        await _abrirDesdeElDetalle(tester);

        expect(
          tester.widget<IconButton>(find.byKey(const Key('recibido_menos_$_l1'))).onPressed,
          isNull,
        );
        // La rechazada arranca en el tope vigente (15, no los 20 que había contado) y se puede bajar.
        expect(_cantidad(tester, _l3), '15');
        expect(
          tester.widget<IconButton>(find.byKey(const Key('recibido_menos_$_l3'))).onPressed,
          isNotNull,
        );
        await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')), cuadros: 1);
        await _confirmar(tester);
        expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l3: 14});
      },
    );

    testWidgets('con RC003 el aviso habla de la cantidad, no de la hora', (tester) async {
      await montarDetalle(
        tester,
        _arnes(pedido: _sinConfirmar(causa: CausaDelRechazoAlConfirmar.masDeLoDespachado)),
        'sc',
      );
      await _abrirDesdeElDetalle(tester);

      final aviso = TextosPedidos.avisoVolverAConfirmar(
        CausaDelRechazoAlConfirmar.masDeLoDespachado,
      );
      expect(_t(aviso), findsOneWidget);
      expect(aviso, contains('más de lo que te autorizaron'));
    });

    testWidgets('lo contado de más (más de lo despachado) arranca en el tope y no pasa de ahí', (
      tester,
    ) async {
      final p = _sinConfirmar(
        causa: CausaDelRechazoAlConfirmar.masDeLoDespachado,
        lineas: const [
          LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4, cantidadRecibida: 9),
          LineaDelPedido(id: _l2, productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 1),
        ],
      );
      await montarDetalle(tester, _arnes(pedido: p), 'sc');
      await _abrirDesdeElDetalle(tester);

      expect(_cantidad(tester, _l1), '4');
      expect(
        tester.widget<IconButton>(find.byKey(const Key('recibido_mas_$_l1'))).onPressed,
        isNull,
      );
    });

    testWidgets('corrige una cantidad, confirma y manda el conteo nuevo; muestra «Recibido»', (
      tester,
    ) async {
      final arnes = _arnes(
        pedido: _sinConfirmar(causa: CausaDelRechazoAlConfirmar.masDeLoDespachado),
      );
      await montarDetalle(tester, arnes, 'sc');
      await _abrirDesdeElDetalle(tester);
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')), cuadros: 1);
      await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')), cuadros: 1);

      await _confirmar(tester);

      expect(arnes.recepcion!.llamadas, 1);
      expect(arnes.recepcion!.confirmadas.single.pedidoId, 'sc');
      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 1, _l3: 18});
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(_t('18 de 20'), findsOneWidget);
      expect(find.textContaining('No se pudo confirmar'), findsNothing);
    });

    testWidgets('con RC004 se confirma lo mismo que contó, con la hora de ahora', (tester) async {
      final arnes = _arnes();
      await montarDetalle(tester, arnes, 'sc');
      await _abrirDesdeElDetalle(tester);

      await _confirmar(tester);

      expect(arnes.recepcion!.confirmadas.single.recibidoPorLinea, {_l1: 4, _l2: 1, _l3: 20});
    });

    testWidgets('al volver al detalle ya no muestra el rechazo ni el botón: está por subir', (
      tester,
    ) async {
      await montarDetalle(tester, _arnes(), 'sc');
      await _abrirDesdeElDetalle(tester);
      await _confirmar(tester);
      await _volver(tester);

      expect(_t('Recibido hoy 14:40'), findsOneWidget);
      expect(find.textContaining('No se pudo confirmar'), findsNothing);
      expect(find.text('Volver a confirmar'), findsNothing);
    });
  });

  group('RC004 · «Abrir ajustes de fecha y hora» (decisión del 01/12, P2 del QA de #813)', () {
    const boton = Key('pedido_abrir_ajustes_hora');

    testWidgets(
      'en Android el aviso de RC004 lleva el botón que abre los ajustes de fecha y hora',
      (tester) async {
        final ajustes = _AjustesFalsos();
        await montarDetalle(tester, _arnes(ajustes: ajustes), 'sc');

        expect(find.byKey(boton), findsOneWidget);
        expect(_t('Abrir ajustes de fecha y hora'), findsOneWidget);
        expect(
          _t(
            TextosPedidos.noSePudoConfirmar(
              CausaDelRechazoAlConfirmar.horaNoValida,
              conBoton: true,
            ),
          ),
          findsOneWidget,
        );
        // El botón de abajo sigue siendo «Volver a confirmar».
        expect(_t('Volver a confirmar'), findsOneWidget);

        await tocar(tester, find.byKey(boton), cuadros: 4);
        expect(ajustes.fechaYHoraAbiertos, 1);
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets(
      'si la plataforma no los pudo abrir, un aviso dice cómo llegar a mano y el botón sigue',
      (tester) async {
        final ajustes = _AjustesFalsos()..abre = false;
        await montarDetalle(tester, _arnes(ajustes: ajustes), 'sc');

        await tocar(tester, find.byKey(boton), cuadros: 4);

        expect(_t(TextosPedidos.noPudimosAbrirAjustesDeFechaYHora), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('pedidos_boton_secundario')))
              .onPressed,
          isNotNull,
        );
        await tocar(tester, find.byKey(boton), cuadros: 4);
        expect(ajustes.fechaYHoraAbiertos, 2);
      },
    );

    testWidgets('doble toque: se abren una sola vez, y el botón se vuelve a habilitar', (
      tester,
    ) async {
      final ajustes = _AjustesFalsos();
      final espera = ajustes.espera = Completer<void>();
      await montarDetalle(tester, _arnes(ajustes: ajustes), 'sc');

      await tester.tap(find.byKey(boton));
      await tester.tap(find.byKey(boton), warnIfMissed: false);
      await tester.pump();
      expect(ajustes.fechaYHoraAbiertos, 1);

      espera.complete();
      await tester.pumpAndSettle();
      expect(ajustes.fechaYHoraAbiertos, 1);
      await tocar(tester, find.byKey(boton), cuadros: 4);
      expect(ajustes.fechaYHoraAbiertos, 2);
    });

    testWidgets('en iOS no hay botón: iOS no deja abrir esa pantalla, y el texto dice la ruta', (
      tester,
    ) async {
      final ajustes = _AjustesFalsos();
      await montarDetalle(tester, _arnes(ajustes: ajustes, puedeAbrirAjustes: false), 'sc');

      expect(find.byKey(boton), findsNothing);
      final texto = TextosPedidos.noSePudoConfirmar(
        CausaDelRechazoAlConfirmar.horaNoValida,
        conBoton: true,
        rutaDeFechaYHora: RutasDeAjustesEnIos.fechaYHora,
      );
      expect(texto, contains('Ajustes › General › Fecha y hora'));
      expect(_t(texto), findsOneWidget);
      expect(_t('Volver a confirmar'), findsOneWidget);
      expect(ajustes.fechaYHoraAbiertos, 0);
    });

    for (final causa in [
      CausaDelRechazoAlConfirmar.masDeLoDespachado,
      CausaDelRechazoAlConfirmar.faltoContar,
      CausaDelRechazoAlConfirmar.otra,
    ]) {
      testWidgets('con $causa no hay botón de ajustes de fecha y hora', (tester) async {
        await montarDetalle(tester, _arnes(pedido: _sinConfirmar(causa: causa)), 'sc');
        expect(find.byKey(boton), findsNothing);
      });
    }

    testWidgets('sin el flujo de confirmar disponible no hay botón de ajustes', (tester) async {
      await montarDetalle(tester, _arnes(conFlujo: false), 'sc');
      expect(find.byKey(boton), findsNothing);
    });

    testWidgets('con el texto al 200 % a 320×568 el botón y el aviso no desbordan', (tester) async {
      await montarDetalle(tester, _arnes(), 'sc', tamano: const Size(320, 568), escala: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(boton));
      expect(find.byKey(boton), findsOneWidget);
    });
  });

  group('casos límite del flujo', () {
    testWidgets('doble toque en «Volver a confirmar»: se abre una sola pantalla', (tester) async {
      await montarDetalle(tester, _arnes(), 'sc');

      final boton = find.byKey(_cta);
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(_t('¿Qué te llegó?'), findsOneWidget);
      await _volver(tester);
      expect(_t('Volver a confirmar'), findsOneWidget, reason: 'una sola pantalla encima');
      expect(_t('¿Qué te llegó?'), findsNothing);
    });

    testWidgets(
      'falla a mitad de guardar: aparece el aviso, el botón vuelve a habilitarse con el mismo conteo y se '
      'puede reintentar',
      (tester) async {
        final arnes = _arnes();
        arnes.recepcion!.fallas.add(const FailureRecepcionNoGuardada());
        await montarDetalle(tester, arnes, 'sc');
        await _abrirDesdeElDetalle(tester);
        await tocar(tester, find.byKey(const Key('recibido_menos_$_l3')), cuadros: 1);

        await _confirmar(tester);

        expect(arnes.recepcion!.llamadas, 1);
        expect(_t(const FailureRecepcionNoGuardada().mensaje), findsOneWidget);
        expect(_t('Guardando…'), findsNothing);
        expect(_cantidad(tester, _l3), '19');
        expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
        expect(_t('Reintentar'), findsOneWidget);

        await _confirmar(tester);
        expect(arnes.recepcion!.llamadas, 2);
        expect(arnes.recepcion!.confirmadas.last.recibidoPorLinea, {_l1: 4, _l2: 1, _l3: 19});
        expect(_t('Recibido hoy 14:40'), findsOneWidget);
      },
    );

    testWidgets('una excepción al guardar tampoco deja el botón trabado en «Guardando…»', (
      tester,
    ) async {
      final arnes = _arnes();
      arnes.recepcion!.lanzarLaProxima = true;
      await montarDetalle(tester, arnes, 'sc');
      await _abrirDesdeElDetalle(tester);

      await _confirmar(tester);

      expect(_t('Guardando…'), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(_cta)).onPressed, isNotNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('dos acciones seguidas antes de que termine la primera: se guarda una sola vez', (
      tester,
    ) async {
      final arnes = _arnes();
      final espera = arnes.recepcion!.espera = Completer<void>();
      await montarDetalle(tester, arnes, 'sc');
      await _abrirDesdeElDetalle(tester);

      await tocar(tester, find.byKey(_cta).last, cuadros: 8);
      await tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')), cuadros: 8);
      // Mientras guarda, otro toque al botón no hace nada.
      await tester.tap(find.byKey(_cta).last, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_t('Guardando…'), findsOneWidget);
      expect(find.byKey(const Key('recibido_hoja')), findsNothing);

      espera.complete();
      await tester.pumpAndSettle();
      expect(arnes.recepcion!.llamadas, 1);
      expect(_t('Recibido hoy 14:40'), findsOneWidget);
    });

    testWidgets(
      'volver atrás sin confirmar y reentrar: el conteo arranca de nuevo de lo anterior',
      (tester) async {
        final arnes = _arnes();
        await montarDetalle(tester, arnes, 'sc');
        for (var vuelta = 0; vuelta < 2; vuelta++) {
          await _abrirDesdeElDetalle(tester);
          expect(_cantidad(tester, _l2), '1', reason: 'vuelta $vuelta');
          await tocar(tester, find.byKey(const Key('recibido_menos_$_l2')), cuadros: 1);
          expect(_cantidad(tester, _l2), '0', reason: 'vuelta $vuelta');
          await _volver(tester);
          expect(_t('Volver a confirmar'), findsOneWidget, reason: 'vuelta $vuelta');
        }
        expect(arnes.recepcion!.llamadas, 0, reason: 'salir sin confirmar no guarda nada');
      },
    );

    testWidgets(
      'si el servidor cambia el pedido mientras se cuenta (vuelve a despachado), se cuenta desde lo despachado',
      (tester) async {
        final arnes = _arnes();
        await montarDetalle(tester, arnes, 'sc');
        await _abrirDesdeElDetalle(tester);
        expect(_cantidad(tester, _l2), '1');

        arnes.pedidos.pedidos[0] = pedidoDe(
          id: 'sc',
          estado: EstadoDelPedido.despachado,
          numero: 200,
          lineas: const [
            LineaDelPedido(id: _l1, productoId: 'p-salud', cantidad: 4),
            LineaDelPedido(id: _l2, productoId: 'p-hijos', cantidad: 2),
            LineaDelPedido(id: _l3, productoId: 'p-vida', cantidad: 20),
          ],
        );
        arnes.pedidos.cambiar();
        await tester.pump();
        await tester.pump();

        expect(_t('¿Qué te llegó?'), findsOneWidget);
        expect(_cantidad(tester, _l2), '2');
        expect(find.textContaining('La vez anterior'), findsNothing);
      },
    );

    testWidgets(
      'si el servidor ya lo tiene recibido mientras tanto, la pantalla dice que ya no hace falta',
      (tester) async {
        final arnes = _arnes();
        await montarDetalle(tester, arnes, 'sc');
        await _abrirDesdeElDetalle(tester);

        arnes.pedidos.pedidos[0] = pedidoDe(
          id: 'sc',
          estado: EstadoDelPedido.cancelado,
          numero: 200,
        );
        arnes.pedidos.cambiar();
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const Key('recibido_ya_no')), findsOneWidget);
      },
    );
  });

  group('datos límite', () {
    for (final (nombre, tamano) in [
      ('360×640', const Size(360, 640)),
      ('320×568', const Size(320, 568)),
    ]) {
      testWidgets('con el texto al 200 % a $nombre, el detalle y el conteo no desbordan', (
        tester,
      ) async {
        final largo = _sinConfirmar(
          causa: CausaDelRechazoAlConfirmar.horaNoValida,
          lineas: [
            for (var i = 0; i < 12; i++)
              LineaDelPedido(id: 'sc-x$i', productoId: 'p$i', cantidad: 999, cantidadRecibida: 999),
          ],
        );
        await montarDetalle(tester, _arnes(pedido: largo), 'sc', tamano: tamano, escala: 2);
        expect(tester.takeException(), isNull);
        expect(find.byKey(_cta), findsOneWidget);
        expect(_t('Volver a confirmar'), findsOneWidget);

        await _abrirDesdeElDetalle(tester);
        expect(tester.takeException(), isNull);
        expect(_t('¿Qué te llegó?'), findsOneWidget);
        expect(find.textContaining('La vez anterior', skipOffstage: false), findsOneWidget);
        expect(find.text('999', skipOffstage: false), findsWidgets);
      });
    }

    testWidgets('el botón se lee como botón con su nombre para el lector de pantalla', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await montarDetalle(tester, _arnes(), 'sc');
      expect(find.bySemanticsLabel('Volver a confirmar'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(_cta)),
        isSemantics(
          label: 'Volver a confirmar',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      manejador.dispose();
    });
  });
}
