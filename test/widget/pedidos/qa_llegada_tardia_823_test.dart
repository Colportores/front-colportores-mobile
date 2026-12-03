// QA de #823 (HU-STK-009, «Llegó tarde» cableado): lo que vive la colportora de punta a punta sobre la base real.
// Un test por escenario de la HU (con su texto literal), más los casos que el cableado agrega: el servidor
// rechaza o acepta mientras la pantalla está abierta, el pull llega antes que el «ok» del push, un rechazo en una
// línea y no en la otra, el stock que vuelve a lo del servidor, datos límite y privacidad. Con la pantalla de
// «Mis pedidos» como puerta de entrada, igual que la usa la persona.
import 'dart:convert';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:colportores_mobile/features/pedidos/data/datasources/pedido_local_data_source_drift.dart';
import 'package:colportores_mobile/features/pedidos/data/repositories/llegada_tardia_del_pedido_repository_impl.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/llegada_tardia_del_pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/detalle_de_pedido_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/mis_pedidos_page.dart';
import 'package:colportores_mobile/features/stock/data/datasources/stock_local_data_source.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

import '../../helpers/logger_mudo.dart';
import '../../helpers/qa_llegada_tardia_823_arnes.dart';

Finder _t(String texto) => find.text(texto, findRichText: true);

const _detalle = DetalleDePedidoPage(colportorId: 'col-1', pedidoId: 'ped-1');
const _lista = MisPedidosPage(colportorId: 'col-1');

Future<void> _contar(WidgetTester tester) => tocar823(tester, find.byKey(confirmarDelDetalle823));

Future<void> _confirmar(WidgetTester tester) async {
  await tocar823(tester, find.text('Confirmar lo que llegó').last);
  await tocar823(tester, find.byKey(const Key('recibido_hoja_confirmar')));
}

/// Un cambio del servidor sobre la base, de a uno y dejando que las pantallas abiertas lo lean: dos escrituras
/// seguidas dentro de un solo `runAsync` se traban con la lectura en curso de un stream de Drift.
Future<void> _servidor(WidgetTester tester, Future<void> Function() cambio) async {
  await tester.runAsync(cambio);
  await asentar823(tester);
}

Future<Map<String, int>> _stock(WidgetTester tester, Mundo823 m) async {
  final filas = await tester.runAsync(() => StockLocalDataSource(m.db).observarDe('col-1').first);
  return {for (final f in filas!) f.productoId: f.cantidadDisponible};
}

Future<void> _conStock(AppDatabase db, Mundo823 m) async {
  await sembrarPedido823(db);
  await sembrarStock823(db, 'p-salud', 4);
  await sembrarStock823(db, 'p-hijos', 1);
  await sembrarStock823(db, 'p-vida', 18);
}

void main() {
  group('HU-STK-009 · escenarios de «Llegó tarde», desde «Mis pedidos»', () {
    testWidgets(
      'Escenario: llegó lo que faltaba, sin conexión: el stock suma en el teléfono, el pedido ya no muestra lo '
      'que falta llegar y queda para subir',
      (tester) async {
        await con823(
          tester,
          _lista,
          (m) async {
            expect(find.textContaining('Falta llegar: 3'), findsOneWidget);
            await tocar823(tester, find.byKey(const Key('pedido_ped-1')));
            expect(_t('Falta llegar: 3'), findsWidgets);
            await _contar(tester);
            await _confirmar(tester);
            expect(tester.takeException(), isNull);
            expect(_t('Sumamos 3 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);

            expect(await tester.runAsync(m.totales), [1, 2], reason: 'el total por línea sube');
            expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});

            await tester.binding.handlePopRoute();
            await asentar823(tester);
            await tester.binding.handlePopRoute();
            await asentar823(tester);
            expect(find.textContaining('Falta llegar'), findsNothing);
            expect(find.textContaining('26 productos'), findsOneWidget);
          },
          conexion: TipoConexion.sinConexion,
          sembrar: _conStock,
        );
      },
    );

    testWidgets(
      'Escenario: llega una parte de lo que faltaba: el stock suma 1 y el pedido sigue mostrando «Falta llegar: '
      '2», en el detalle y en la fila',
      (tester) async {
        await con823(tester, _lista, (m) async {
          await tocar823(tester, find.byKey(const Key('pedido_ped-1')));
          await _contar(tester);
          // Llega lo de Hijos y nada de Vida Feliz.
          await tocar823(tester, find.byKey(const Key('recibido_menos_$linea3')));
          await tocar823(tester, find.byKey(const Key('recibido_menos_$linea3')));
          await _confirmar(tester);
          expect(tester.takeException(), isNull);
          expect(_t('Sumamos 1 a tu stock. Todavía falta llegar: 2.'), findsOneWidget);
          expect(await tester.runAsync(m.totales), [1]);
          expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 18});

          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(find.textContaining('Falta llegar: 2'), findsWidgets);
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(find.textContaining('26 productos · Falta llegar: 2'), findsOneWidget);
        }, sembrar: _conStock);
      },
    );

    testWidgets(
      'Escenario: la segunda recepción no vuelve atrás: al reabrir el pedido no hay forma de cambiar lo que se '
      'confirmó',
      (tester) async {
        await con823(tester, _lista, (m) async {
          await tocar823(tester, find.byKey(const Key('pedido_ped-1')));
          await _contar(tester);
          await _confirmar(tester);
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          await tocar823(tester, find.byKey(const Key('pedido_ped-1')));
          expect(find.byKey(confirmarDelDetalle823), findsNothing);
          expect(find.textContaining('Falta llegar'), findsNothing);
          expect(_t('4 de 4'), findsOneWidget);
          expect(_t('2 de 2'), findsOneWidget);
          expect(_t('20 de 20'), findsOneWidget);
          expect(await tester.runAsync(m.totales), [1, 2], reason: 'nada se encoló de nuevo');
        });
      },
    );

    testWidgets('Escenario (estado): otro pedido recibido sin faltante no dice «Falta llegar»', (
      tester,
    ) async {
      await con823(
        tester,
        _lista,
        (m) async {
          expect(find.textContaining('Falta llegar: 3'), findsOneWidget, reason: 'solo el primero');
          expect(find.textContaining('Falta llegar'), findsOneWidget);
          expect(find.textContaining('4 productos'), findsOneWidget);
        },
        sembrar: (db, m) async {
          await sembrarPedido823(db);
          await sembrarPedido823(
            db,
            id: 'ped-2',
            numero: 232,
            fecha: DateTime.utc(2026, 10, 20),
            lineas: const [('ped-2-l1', 'p-salud', 4, 4, 0)],
          );
        },
      );
    });
  });

  group('el servidor responde con la pantalla abierta', () {
    testWidgets(
      'un job que el servidor rechaza (RC005) con el detalle abierto: aparece el aviso y «Falta llegar» vuelve '
      'a lo que dice el servidor, sin recargar',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          await _contar(tester);
          await _confirmar(tester);
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(find.byKey(confirmarDelDetalle823), findsNothing, reason: 'ya llegó todo');
          expect(find.byKey(const Key('pedido_llegada_rechazada')), findsNothing);

          // El push sube y el servidor rechaza la línea 3 con RC005 (todavía no hay nada que cerrar).
          await _servidor(tester, () => m.rechazar('q-002', 'RC005'));

          expect(find.byKey(const Key('pedido_llegada_rechazada')), findsOneWidget);
          expect(find.textContaining('el pedido no terminó de sincronizar'), findsOneWidget);
          expect(
            _t('Falta llegar: 2'),
            findsWidgets,
            reason: 'la línea 3 quedó como la tiene el servidor',
          );
          expect(
            find.byKey(confirmarDelDetalle823),
            findsOneWidget,
            reason: 'se puede volver a confirmar',
          );
        });
      },
    );

    testWidgets(
      'el rechazo en una línea y no en la otra: el aviso sale, la línea aceptada no vuelve a pedirse y solo se '
      'cuenta lo rechazado',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          await _contar(tester);
          await _confirmar(tester);
          await tester.binding.handlePopRoute();
          await asentar823(tester);

          await _servidor(tester, () => m.rechazar('q-001', 'RC003'));

          expect(find.byKey(const Key('pedido_llegada_rechazada')), findsOneWidget);
          expect(_t('Falta llegar: 1'), findsWidgets, reason: 'solo la línea 2 volvió a faltar');
          await _contar(tester);
          expect(_t('Nuestros Hijos'), findsWidgets);
          expect(_t('Vida Feliz'), findsNothing, reason: 'la línea 3 ya está confirmada');
          await _confirmar(tester);
          expect(tester.takeException(), isNull);
          expect(await tester.runAsync(m.totales), [1, 2, 1]);
        });
      },
    );

    testWidgets(
      'el pull llega con la pantalla abierta y antes del «ok» del push: no se cuenta dos veces',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          await _contar(tester);
          await tocar823(tester, find.byKey(const Key('recibido_menos_$linea3')));
          await tocar823(tester, find.byKey(const Key('recibido_menos_$linea3')));
          await _confirmar(tester);
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(_t('Falta llegar: 2'), findsWidgets);

          // El servidor ya aplicó lo de la línea 2 y el pull lo trajo; el job todavía figura pendiente.
          await _servidor(tester, () => m.pull(linea2, tarde: 1, falta: 0));
          expect(_t('Falta llegar: 2'), findsWidgets, reason: 'no baja a 1 ni sube a 3');
          expect(_t('Falta llegar: 1'), findsNothing);
          expect(_t('2 de 2'), findsOneWidget);
        });
      },
    );

    testWidgets(
      'el «ok» del push llega antes que el pull: el pedido y el stock no cambian cuando el pull llega después',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          await _contar(tester);
          await _confirmar(tester);
          expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});

          await _servidor(tester, () => m.subio('q-001'));
          await _servidor(tester, () => m.subio('q-002'));
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(find.byKey(confirmarDelDetalle823), findsNothing);
          expect(_t('20 de 20'), findsOneWidget);

          // El pull trae lo mismo que el teléfono ya mostraba, y el stock del servidor.
          await _servidor(tester, () => m.pull(linea2, tarde: 1, falta: 0));
          await _servidor(tester, () => m.pull(linea3, tarde: 2, falta: 0));
          expect(_t('20 de 20'), findsOneWidget);
          expect(find.textContaining('Falta llegar'), findsNothing);
          expect(find.byKey(const Key('pedido_llegada_rechazada')), findsNothing);
        }, sembrar: _conStock);
      },
    );

    testWidgets(
      'el stock del teléfono vuelve a lo del servidor cuando el servidor rechaza lo que llegó («No perdiste '
      'nada» dice la verdad)',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 1, 'p-vida': 18});
          await _contar(tester);
          await _confirmar(tester);
          expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 2, 'p-vida': 20});

          await _servidor(tester, () => m.rechazar('q-001', 'RC005'));
          await _servidor(tester, () => m.rechazar('q-002', 'RC005'));
          await tester.binding.handlePopRoute();
          await asentar823(tester);
          expect(await _stock(tester, m), {'p-salud': 4, 'p-hijos': 1, 'p-vida': 18});
          expect(find.textContaining('No perdiste nada'), findsOneWidget);
        }, sembrar: _conStock);
      },
    );
  });

  group('avisos del servidor: qué pasó y qué hacer', () {
    for (final (codigo, pistas) in [
      ('RC005', ['no terminó de sincronizar', 'Esperá a tener señal', 'volvé a confirmarlo']),
      ('RC003', ['contaste más', 'volvé a confirmarlo']),
      ('RC004', ['fecha u hora de tu teléfono', 'volvé a confirmarlo']),
      ('42501', ['Avisale a tu coordinador']),
      ('XX999', ['Volvé a confirmarlo', 'avisale a tu coordinador']),
    ]) {
      testWidgets('$codigo: el aviso dice qué pasó y qué hacer, sin mostrar el código ni jerga', (
        tester,
      ) async {
        await con823(
          tester,
          _detalle,
          (m) async {
            final aviso = find.byKey(const Key('pedido_llegada_rechazada'));
            expect(aviso, findsOneWidget);
            final texto = tester
                .widgetList<Text>(find.descendant(of: aviso, matching: find.byType(Text)))
                .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
                .join(' ');
            for (final pista in pistas) {
              expect(texto, contains(pista));
            }
            expect(texto, contains(RegExp('[Nn]o se pudo confirmar lo que llegó')));
            for (final jerga in [
              codigo,
              'RC00',
              'sync',
              'INVALID',
              'servidor rechaz',
              'Exception',
            ]) {
              expect(texto, isNot(contains(jerga)));
            }
            // La acción está a mano: el botón para volver a confirmar sigue en la pantalla.
            expect(find.byKey(confirmarDelDetalle823), findsOneWidget);
            // El aviso se anuncia al lector de pantalla.
            final manejador = tester.ensureSemantics();
            expect(
              tester.getSemantics(aviso),
              isSemantics(isLiveRegion: true),
              reason: 'un aviso que aparece solo debe anunciarse',
            );
            manejador.dispose();
          },
          sembrar: (db, m) async {
            await sembrarPedido823(db);
            await m.encolarRechazado(linea3, 2, codigo);
          },
        );
      });
    }

    testWidgets(
      'el aviso también está en «¿Qué te llegó ahora?», y lo tipeado/contado no se pierde al volver a contar',
      (tester) async {
        await con823(
          tester,
          _detalle,
          (m) async {
            await _contar(tester);
            expect(find.byKey(const Key('recibido_llegada_rechazada')), findsOneWidget);
            await tocar823(tester, find.byKey(const Key('recibido_menos_$linea3')));
            expect(_t('Sumamos 2').evaluate(), isEmpty);
            expect(find.byKey(const Key('recibido_llegada_rechazada')), findsOneWidget);
            await _confirmar(tester);
            expect(tester.takeException(), isNull);
            expect(await tester.runAsync(m.totales), [
              2,
              1,
              1,
            ], reason: 'el rechazo viejo no se pisa ni se borra');
          },
          sembrar: (db, m) async {
            await sembrarPedido823(db);
            await m.encolarRechazado(linea3, 2, 'RC005');
          },
        );
      },
    );
  });

  group('datos límite', () {
    testWidgets('40 líneas con 999 por llegar cada una: la fila lo dice entero y no se desborda', (
      tester,
    ) async {
      await con823(
        tester,
        _lista,
        (m) async {
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Falta llegar: 39960'), findsOneWidget);
        },
        escala: 2,
        sembrar: (db, m) => sembrarPedido823(
          db,
          lineas: [for (var i = 1; i <= 40; i++) ('ped-1-l$i', 'p-largo-$i', 1000, 1, 999)],
        ),
      );
    });

    testWidgets('una línea con un solo libro que falta: «Falta llegar: 1» (el uno)', (
      tester,
    ) async {
      await con823(
        tester,
        _lista,
        (m) async {
          expect(find.textContaining('6 productos · Falta llegar: 1'), findsOneWidget);
        },
        sembrar: (db, m) => sembrarPedido823(db, lineas: const [('ped-1-l1', 'p-salud', 6, 5, 1)]),
      );
    });

    testWidgets('el semántico de la fila lee lo que falta llegar', (tester) async {
      final manejador = tester.ensureSemantics();
      await con823(tester, _lista, (m) async {
        final fila = tester.getSemantics(find.byKey(const Key('pedido_ped-1')));
        expect(fila.label, contains('Falta llegar: 3'));
        expect(fila.label, contains('Recibido'));
      });
      manejador.dispose();
    });
  });

  group('lo que llegó tarde y la hora', () {
    testWidgets('el payload sube el total y la hora de este teléfono en UTC, sin tocar el pedido', (
      tester,
    ) async {
      await con823(tester, _detalle, (m) async {
        await _contar(tester);
        await _confirmar(tester);
        final payloads = (await tester.runAsync(m.payloads))!;
        expect(payloads, hasLength(2));
        for (final p in payloads) {
          expect(p['recibido_tarde_en'], isA<String>());
          expect(p['recibido_tarde_en'] as String, endsWith('Z'), reason: 'UTC, como recibido_en');
          expect(DateTime.parse(p['recibido_tarde_en']! as String).isUtc, isTrue);
          expect(p.keys, containsAll(['id', 'cantidad_recibida_tarde']));
          expect(
            p.containsKey('cantidad_recibida'),
            isFalse,
            reason: '42501: nunca los dos en el mismo update',
          );
          expect(p.containsKey('estado'), isFalse);
        }
        final trabajos = (await tester.runAsync(m.trabajos))!;
        expect({for (final j in trabajos) j.entity}, {'pedido_item'});
      });
    });

    testWidgets('una hora local (no UTC) del reloj también sube en UTC', (tester) async {
      await con823(tester, _detalle, (m) async {
        final repo = LlegadaTardiaDelPedidoRepositoryImpl(
          PedidoLocalDataSourceDrift(m.db, encolador: m.cola),
          logger: loggerMudo(),
        );
        final local = DateTime(2026, 12, 2, 11, 40);
        final r = await tester.runAsync(
          () => repo.confirmar(
            LlegadaTardiaDelPedido(
              pedidoId: 'ped-1',
              colportorId: 'col-1',
              llegoPorLinea: const {linea2: 1, linea3: 0},
            ),
            ahora: local,
          ),
        );
        expect(r!.isRight(), isTrue);
        final p = (await tester.runAsync(m.payloads))!.single;
        expect(p['recibido_tarde_en'], local.toUtc().toIso8601String());
        expect(p['recibido_tarde_en'] as String, endsWith('Z'));
      });
    });
  });

  group('privacidad: lo que se loguea al fallar', () {
    testWidgets(
      'el log de una falla al guardar no lleva cantidades, productos ni el mensaje de la excepción',
      (tester) async {
        await con823(tester, _detalle, (m) async {
          final salida = _Salida();
          final logger = AppLogger(
            logger: Logger(printer: SimplePrinter(), output: salida),
          );
          final repo = LlegadaTardiaDelPedidoRepositoryImpl(
            PedidoLocalDataSourceDrift(m.db, encolador: m.cola),
            logger: logger,
          );
          m.cola.fallarCon = StateError('SECRETO cantidad_recibida_tarde=2 p-vida Mariela');
          final r = await tester.runAsync(
            () => repo.confirmar(
              LlegadaTardiaDelPedido(
                pedidoId: 'ped-1',
                colportorId: 'col-1',
                llegoPorLinea: const {linea2: 1, linea3: 2},
              ),
              ahora: DateTime.utc(2026, 12, 2, 14, 40),
            ),
          );
          expect(r!.isLeft(), isTrue);
          final todo = salida.lineas.join('\n');
          expect(todo, contains('PEDIDO_LLEGADA_TARDIA_FAIL'));
          for (final privado in [
            'SECRETO',
            'Mariela',
            'p-vida',
            'cantidad_recibida_tarde',
            'llegoPorLinea',
          ]) {
            expect(todo, isNot(contains(privado)));
          }
          expect(jsonEncode(await tester.runAsync(m.payloads)), '[]', reason: 'todo o nada');
        });
      },
    );
  });
}

class _Salida extends LogOutput {
  final lineas = <String>[];

  @override
  void output(OutputEvent event) => lineas.addAll(event.lines);
}
