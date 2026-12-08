// «Mi stock» (vista 40 C, HU-STK-004 y HU-STK-007, #549): cada artboard C·01 a C·08 con sus casos límite.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/mi_stock_arnes.dart';

void main() {
  group('40C·01 · Mi stock', () {
    testWidgets(
      'dado el stock, cuando abro Mi stock, veo cada libro con lo que tengo y de dónde sale',
      (tester) async {
        await montarMiStock(tester, abrir: 'mi stock');

        expect(paginaMiStock, findsOneWidget);
        expect(find.text('MI CUENTA'), findsOneWidget);
        expect(find.text('Mi stock'), findsWidgets);
        expect(find.text('Ajustar'), findsOneWidget);
        // Las pestañas, con cuántos productos tiene cada una.
        expect(find.text('Libros · 4'), findsOneWidget);
        expect(find.text('Revistas · 2'), findsOneWidget);
        expect(find.text('Misioneros · 1'), findsOneWidget);
        // Los libros: de qué son, su nombre, lo que dice debajo y lo que tengo.
        expect(find.text('LIBRO · BONIFICABLE'), findsNWidgets(2));
        expect(find.text('Salud y Hogar'), findsOneWidget);
        expect(find.text('2 por entregar · Último pedido 15/10'), findsOneWidget);
        expect(find.text('Nuestros Hijos'), findsOneWidget);
        expect(find.text('El Deseado de Todas las Gentes'), findsOneWidget);
        expect(find.text('Último pedido 15/10'), findsNWidgets(2));
        expect(find.byKey(const Key('mi_stock_cantidad_p-1')), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('mi_stock_cantidad_p-1'))).data, '6');
        // Solo los libros: lo de otra pestaña no está.
        expect(find.text('La Gran Esperanza'), findsNothing);
        expect(find.text('Revista Señales'), findsNothing);
        // Lo que ya descuenta el teléfono y desde cuándo.
        expect(
          find.text('Actualizado hoy 14:30. Ya descuenta lo que entregaste en el teléfono.'),
          findsOneWidget,
        );
        expect(find.text('Hacer un pedido'), findsOneWidget);
        expect(find.text('Pedir transferencia'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que no hay pedido ni nada por entregar, cuando miro el libro, no dice nada debajo',
      (tester) async {
        await montarMiStock(tester, abrir: 'mi stock');

        final fila = find.byKey(const Key('mi_stock_fila_p-2'));
        expect(find.descendant(of: fila, matching: find.text('Nuestros Hijos')), findsOneWidget);
        expect(
          find.descendant(of: fila, matching: find.textContaining('Último pedido')),
          findsNothing,
        );
        expect(
          find.descendant(of: fila, matching: find.textContaining('por entregar')),
          findsNothing,
        );
      },
    );
  });

  group('40C·02 · Misioneros y revistas', () {
    testWidgets('dado que toco una pestaña, cuando cambia, veo sus productos con su etiqueta', (
      tester,
    ) async {
      await montarMiStock(tester, abrir: 'mi stock');

      await tocarEnStock(tester, find.byKey(const Key('mi_stock_chip_misioneros')));
      expect(find.text('La Gran Esperanza'), findsOneWidget);
      expect(find.text('MISIONERO'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Salud y Hogar'), findsNothing);

      await tocarEnStock(tester, find.byKey(const Key('mi_stock_chip_revistas')));
      expect(find.text('Revista Señales'), findsOneWidget);
      expect(find.text('REVISTA'), findsNWidgets(2));
      expect(find.text('La Gran Esperanza'), findsNothing);
    });

    testWidgets('dado que no tengo misioneros, cuando miro las pestañas, no hay una vacía', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(productos: [productoDeStock('p-1', 'Salud y Hogar', 6)]);
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.text('Libros · 1'), findsOneWidget);
      expect(find.textContaining('Misioneros'), findsNothing);
      expect(find.textContaining('Revistas'), findsNothing);
    });
  });

  group('40C·03 · Sin conexión: baja al instante', () {
    testWidgets('dado que entregué 3 sin señal, cuando miro Mi stock, veo 6 con «Sin subir»', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(
        productos: [
          productoDeStock('p-1', 'Salud y Hogar', 6, esBonificable: true, delServidor: 9),
        ],
      );
      await montarMiStock(tester, repo: repo, sinConexion: true, abrir: 'mi stock');

      expect(
        find.text(
          'Sin conexión. Tu stock ya descuenta lo que entregaste hoy; se confirma cuando sincronices.',
        ),
        findsOneWidget,
      );
      expect(find.text('Bajó de 9 a 6 · sin subir'), findsOneWidget);
      expect(find.text('Sin subir'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('mi_stock_cantidad_p-1'))).data, '6');
    });

    testWidgets('dado que vuelve la conexión, cuando sube, el aviso se va y el número queda', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(
        productos: [productoDeStock('p-1', 'Salud y Hogar', 6, delServidor: 9)],
      );
      final arnes = await montarMiStock(tester, repo: repo, sinConexion: true, abrir: 'mi stock');
      expect(find.byKey(const Key('mi_stock_sin_conexion')), findsOneWidget);

      arnes.conexion.cambiarA(TipoConexion.wifi);
      repo.cambiar(() => repo.productos = [productoDeStock('p-1', 'Salud y Hogar', 6)]);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('mi_stock_sin_conexion')), findsNothing);
      expect(find.text('Sin subir'), findsNothing);
      expect(find.textContaining('sin subir'), findsNothing);
    });

    testWidgets('dado lo recibido sin subir, cuando subió más de lo que había, dice «Subió de»', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(
        productos: [productoDeStock('p-1', 'Salud y Hogar', 16, delServidor: 6)],
      );
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.text('Subió de 6 a 16 · sin subir'), findsOneWidget);
    });
  });

  group('40C·04 · Descuadre', () {
    ProductoEnMiStock descuadrado() => productoDeStock(
      'p-2',
      'Nuestros Hijos',
      -3,
      esBonificable: true,
      delServidor: 2,
      entregadoSinSubir: 5,
    );

    testWidgets(
      'dado que entregué más de lo que tenía, cuando miro, el libro dice «Revisar» con −3 y el aviso me guía',
      (tester) async {
        final repo = MiStockEnMemoria(
          productos: [
            productoDeStock('p-1', 'Salud y Hogar', 6, esBonificable: true),
            descuadrado(),
          ],
        );
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        expect(
          find.text(
            'Nuestros Hijos: tu stock registrado era 2 y entregaste 5. Contá cuántos tenés y ajustá tu stock.',
          ),
          findsOneWidget,
        );
        expect(find.text('Ajustar stock'), findsOneWidget);
        expect(find.text('Revisar'), findsOneWidget);
        expect(find.text('Revisá: entregaste más de lo registrado'), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('mi_stock_cantidad_p-2'))).data, '−3');
        expect(find.text('!'), findsOneWidget);
      },
    );

    testWidgets('dado el aviso, cuando toco «Ajustar stock», se abre el ajuste', (tester) async {
      final repo = MiStockEnMemoria(productos: [descuadrado()]);
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      await tocarEnStock(tester, find.text('Ajustar stock'));

      expect(paginaAjustar, findsOneWidget);
    });

    // #859 (P2 del QA de #549): como 40D·01, el libro en descuadre llega elegido.
    group('«Ajustar stock» desde el aviso (#859)', () {
      testWidgets(
        'dado un solo libro en descuadre, cuando toco «Ajustar stock», el ajuste ya trae ese libro elegido',
        (tester) async {
          final repo = MiStockEnMemoria(
            productos: [productoDeStock('p-1', 'Salud y Hogar', 6), descuadrado()],
          );
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          await tocarEnStock(tester, find.text('Ajustar stock'));

          expect(paginaAjustar, findsOneWidget);
          expect(
            find.descendant(of: tarjetaDelLibro, matching: find.text('Nuestros Hijos')),
            findsOneWidget,
          );
          expect(find.text('Elegir libro'), findsNothing);
          // Sin tener que elegir: pone cuántos y el motivo, y guarda.
          await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
          await tocarEnStock(tester, botonPrincipalDeStock);
          await tocarEnStock(tester, confirmarSi);

          expect(paginaAjustar, findsNothing);
          expect(find.text('Ajuste guardado. Nuestros Hijos quedó en 2.'), findsOneWidget);
        },
      );

      testWidgets(
        'dado varios libros en descuadre, cuando toco «Ajustar stock», hay que elegir cuál',
        (tester) async {
          final repo = MiStockEnMemoria(
            productos: [
              productoDeStock('p-1', 'Salud y Hogar', -1, delServidor: -1),
              descuadrado(),
            ],
          );
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          await tocarEnStock(tester, find.text('Ajustar stock'));

          expect(paginaAjustar, findsOneWidget);
          expect(find.text('Elegir libro'), findsOneWidget);
          expect(
            find.descendant(of: tarjetaDelLibro, matching: find.text('Nuestros Hijos')),
            findsNothing,
          );
        },
      );

      testWidgets(
        'dado un solo libro en descuadre, cuando toco «Ajustar» de arriba, sigue sin libro elegido',
        (tester) async {
          final repo = MiStockEnMemoria(productos: [descuadrado()]);
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          await tocarEnStock(tester, find.text('Ajustar'));

          expect(paginaAjustar, findsOneWidget);
          expect(find.text('Elegir libro'), findsOneWidget);
        },
      );

      testWidgets(
        'dado un solo toque doble sobre «Ajustar stock», cuando abre, se abre una sola pantalla',
        (tester) async {
          final repo = MiStockEnMemoria(productos: [descuadrado()]);
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          final aviso = find.text('Ajustar stock');
          await traerAlAlcanceDeStock(tester, aviso);
          await tester.tap(aviso.first);
          await tester.tap(aviso.first, warnIfMissed: false);
          await asentarAgendar(tester);

          expect(paginaAjustar, findsOneWidget);
          await tester.binding.handlePopRoute();
          await asentarAgendar(tester);
          expect(paginaAjustar, findsNothing);
          expect(paginaMiStock, findsOneWidget);
        },
      );

      testWidgets(
        'dado que salí del ajuste sin guardar, cuando vuelvo a tocar «Ajustar stock», el libro vuelve elegido',
        (tester) async {
          final repo = MiStockEnMemoria(productos: [descuadrado()]);
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          await tocarEnStock(tester, find.text('Ajustar stock'));
          await tester.binding.handlePopRoute();
          await asentarAgendar(tester);
          expect(paginaAjustar, findsNothing);

          await tocarEnStock(tester, find.text('Ajustar stock'));

          expect(paginaAjustar, findsOneWidget);
          expect(
            find.descendant(of: tarjetaDelLibro, matching: find.text('Nuestros Hijos')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'dado que el libro en descuadre no está entre los que se pueden ajustar, cuando abro, pide elegirlo',
        (tester) async {
          final repo = MiStockEnMemoria(
            productos: [descuadrado()],
            ajustables: [productoDeStock('p-9', 'Otro', 1)],
          );
          await montarMiStock(tester, repo: repo, abrir: 'mi stock');

          await tocarEnStock(tester, find.text('Ajustar stock'));

          expect(find.text('Elegir libro'), findsOneWidget);
        },
      );
    });

    testWidgets(
      'dado que el servidor ya lo trae en negativo, cuando miro, el aviso dice cuánto quedó',
      (tester) async {
        final repo = MiStockEnMemoria(
          productos: [productoDeStock('p-2', 'Nuestros Hijos', -3, delServidor: -3)],
        );
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        expect(
          find.text('Nuestros Hijos: tu stock quedó en −3. Contá cuántos tenés y ajustá tu stock.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'dado que son varios los productos en negativo, cuando miro, un solo aviso los junta',
      (tester) async {
        final repo = MiStockEnMemoria(
          productos: [
            productoDeStock('p-1', 'Salud y Hogar', -1, delServidor: -1),
            productoDeStock('p-2', 'Nuestros Hijos', -3, delServidor: -3),
          ],
        );
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        expect(find.byKey(const Key('mi_stock_descuadre')), findsOneWidget);
        expect(
          find.text(
            'Tenés 2 productos con el stock en rojo (marcados «Revisar»). Contá cuántos tenés de cada uno y ajustá tu stock.',
          ),
          findsOneWidget,
        );
        expect(find.text('Revisar'), findsNWidgets(2));
      },
    );
  });

  group('40C·05 · Todavía no cargaste tu stock', () {
    testWidgets('dado que no hay stock, cuando abro, la acción principal es cargarlo', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(productos: []);
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.text('Todavía no cargaste tu stock'), findsOneWidget);
      expect(
        find.text(
          'Contá los libros que tenés encima y cargalos. Así la app te avisa cuando te quedan pocos.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cargar mi stock'), findsOneWidget);
      expect(find.text('Hacer un pedido'), findsOneWidget);
      expect(find.text('Ajustar'), findsNothing);
      expect(find.text('Pedir transferencia'), findsNothing);
    });

    testWidgets(
      'dado «Cargar mi stock», cuando lo toco, se abre el ajuste y al guardar aparece el libro',
      (tester) async {
        final repo = MiStockEnMemoria(
          productos: [],
          ajustables: [productoDeStock('p-1', 'Salud y Hogar', 0, esBonificable: true)],
        );
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        await tocarEnStock(tester, find.text('Cargar mi stock'));
        expect(paginaAjustar, findsOneWidget);
        await armarAjuste(tester, libro: 'Salud y Hogar');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(paginaAjustar, findsNothing);
        expect(find.text('Ajuste guardado. Salud y Hogar quedó en 10.'), findsOneWidget);
        expect(find.text('Todavía no cargaste tu stock'), findsNothing);
        expect(find.text('Ajustaste hoy: +10 por stock inicial'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que no hay stock y estoy sin conexión, cuando miro, el aviso de red no tapa lo que hacer',
      (tester) async {
        final repo = MiStockEnMemoria(productos: []);
        await montarMiStock(tester, repo: repo, sinConexion: true, abrir: 'mi stock');

        expect(find.byKey(const Key('mi_stock_sin_conexion')), findsOneWidget);
        expect(find.text('Cargar mi stock'), findsOneWidget);
      },
    );
  });

  group('40C·06 y 40C·07 · Cargando y error', () {
    testWidgets('dado que se está leyendo, cuando abro, veo bloques grises y después la lista', (
      tester,
    ) async {
      final repo = MiStockEnMemoria()..lecturaPendiente = Completer<void>();
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.byKey(const Key('mi_stock_cargando')), findsOneWidget);
      expect(find.text('Todavía no cargaste tu stock'), findsNothing);
      expect(find.text('Hacer un pedido'), findsOneWidget);

      repo.lecturaPendiente!.complete();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('mi_stock_cargando')), findsNothing);
      expect(find.text('Salud y Hogar'), findsOneWidget);
    });

    testWidgets(
      'dado que no se puede leer, cuando abro, dice que mis datos están guardados y deja reintentar',
      (tester) async {
        final repo = MiStockEnMemoria()..falloAlLeer = const FailureMiStockNoDisponible();
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        expect(
          find.text('No pudimos mostrar tu stock. Tus datos están guardados: probá de nuevo.'),
          findsOneWidget,
        );
        expect(find.text('Todavía no cargaste tu stock'), findsNothing);
        expect(find.text('Hacer un pedido'), findsOneWidget);

        repo.falloAlLeer = null;
        await tocarEnStock(tester, find.text('Reintentar'));

        expect(find.byKey(const Key('mi_stock_error')), findsNothing);
        expect(find.text('Salud y Hogar'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que falla otra vez, cuando reintento, el aviso sigue y la pantalla no se traba',
      (tester) async {
        final repo = MiStockEnMemoria()..falloAlLeer = const FailureMiStockNoDisponible();
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        await tocarEnStock(tester, find.text('Reintentar'));
        await tocarEnStock(tester, find.text('Reintentar'));

        expect(find.byKey(const Key('mi_stock_error')), findsOneWidget);
        expect(find.byKey(const Key('mi_stock_cargando')), findsNothing);
      },
    );
  });

  group('40C·08 · Un libro: sus movimientos', () {
    final hoy = DateTime.utc(2026, 12, 3, 17, 10);

    MiStockEnMemoria repoConHistorial() {
      final repo = MiStockEnMemoria();
      repo.movimientos['p-1'] = [
        movimientoDeStock(
          'm-0',
          ClaseDeMovimiento.entrega,
          hoy,
          -3,
          talonario: '0042',
          sinSubir: true,
        ),
        movimientoDeStock(
          'm-1',
          ClaseDeMovimiento.transferenciaQueSale,
          DateTime.utc(2026, 10, 22, 15),
          -2,
          contraparte: 'Ana Pereira',
        ),
        movimientoDeStock(
          'm-2',
          ClaseDeMovimiento.ajuste,
          DateTime.utc(2026, 10, 20, 15),
          -1,
          motivo: MotivoDeAjuste.conteo,
          loCargoElla: true,
        ),
        movimientoDeStock(
          'm-3',
          ClaseDeMovimiento.pedidoRecibido,
          DateTime.utc(2026, 10, 15, 15),
          10,
          numeroDePedido: 139,
        ),
      ];
      return repo;
    }

    testWidgets(
      'dado un libro, cuando toco su fila, veo qué entró y qué salió, con lo que no subió marcado',
      (tester) async {
        await montarMiStock(tester, repo: repoConHistorial(), abrir: 'mi stock');

        await tocarEnStock(tester, find.byKey(const Key('mi_stock_fila_p-1')));

        expect(paginaMovimientos, findsOneWidget);
        expect(find.text('MI STOCK'), findsOneWidget);
        expect(find.text('Libro bonificable · tenés 6'), findsOneWidget);
        expect(find.text('MOVIMIENTOS'), findsOneWidget);
        expect(find.text('HOY 14:10 · ENTREGA'), findsOneWidget);
        expect(find.text('Venta 0042'), findsOneWidget);
        expect(find.text('Sin subir'), findsOneWidget);
        expect(find.text('−3'), findsOneWidget);
        expect(find.text('22/10 · TRANSFERENCIA'), findsOneWidget);
        expect(find.text('A Ana Pereira'), findsOneWidget);
        expect(find.text('Autorizada'), findsOneWidget);
        expect(find.text('20/10 · AJUSTE'), findsOneWidget);
        expect(find.text('Conteo'), findsOneWidget);
        expect(find.text('Lo cargaste vos'), findsOneWidget);
        expect(find.text('15/10 · PEDIDO 0139'), findsOneWidget);
        expect(find.text('Recibido'), findsOneWidget);
        expect(find.text('Casa editora'), findsOneWidget);
        expect(find.text('+10'), findsOneWidget);
        expect(find.text('Ajustar este libro'), findsOneWidget);
      },
    );

    testWidgets('dado un libro sin movimientos, cuando lo abro, dice que todavía no hay', (
      tester,
    ) async {
      await montarMiStock(tester, abrir: 'movimientos');

      expect(find.text('Todavía no hay movimientos de este producto.'), findsOneWidget);
    });

    testWidgets('dado que no se puede leer el historial, cuando lo abro, deja reintentar', (
      tester,
    ) async {
      final repo = MiStockEnMemoria()..falloAlLeer = const FailureMiStockNoDisponible();
      await montarMiStock(tester, repo: repo, abrir: 'movimientos');

      expect(find.byKey(const Key('movimientos_error')), findsOneWidget);
      repo.falloAlLeer = null;
      await tocarEnStock(tester, find.text('Reintentar'));
      expect(find.byKey(const Key('movimientos_error')), findsNothing);
    });

    testWidgets(
      'dado el historial, cuando toco «Ajustar este libro», el ajuste ya trae el libro elegido',
      (tester) async {
        await montarMiStock(tester, repo: repoConHistorial(), abrir: 'mi stock');
        await tocarEnStock(tester, find.byKey(const Key('mi_stock_fila_p-1')));

        await tocarEnStock(tester, find.text('Ajustar este libro'));

        expect(paginaAjustar, findsOneWidget);
        expect(find.text('Tenés 6'), findsWidgets);
        await armarAjuste(tester, cantidad: 4, motivo: 'Conteo');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        // Vuelve al historial con el aviso y con el stock nuevo.
        expect(paginaAjustar, findsNothing);
        expect(paginaMovimientos, findsOneWidget);
        expect(find.text('Ajuste guardado. Salud y Hogar quedó en 10.'), findsOneWidget);
        expect(find.text('Libro bonificable · tenés 10'), findsOneWidget);
      },
    );

    testWidgets(
      'dado que sigo en el historial, cuando entra algo nuevo, aparece sin cerrar la pantalla',
      (tester) async {
        final repo = repoConHistorial();
        await montarMiStock(tester, repo: repo, abrir: 'movimientos');
        expect(find.text('A Ana Pereira'), findsOneWidget);

        repo.cambiar(
          () => repo.movimientos['p-1'] = [
            movimientoDeStock('m-9', ClaseDeMovimiento.devolucion, hoy, 1, sinSubir: true),
            ...repo.movimientos['p-1']!,
          ],
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Devolución de una venta'), findsOneWidget);
        expect(find.text('+1'), findsOneWidget);
      },
    );
  });

  group('Casos límite de Mi stock', () {
    testWidgets(
      'dado un doble toque en un libro, cuando abre el historial, se abre una sola pantalla',
      (tester) async {
        await montarMiStock(tester, abrir: 'mi stock');

        final fila = find.byKey(const Key('mi_stock_fila_p-1'));
        await tester.tap(fila);
        await tester.tap(fila, warnIfMissed: false);
        await asentarAgendar(tester);

        expect(paginaMovimientos, findsOneWidget);
        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        expect(paginaMovimientos, findsNothing);
        expect(paginaMiStock, findsOneWidget);
      },
    );

    testWidgets('dado un doble toque en «Ajustar», cuando abre, se abre una sola pantalla', (
      tester,
    ) async {
      await montarMiStock(tester, abrir: 'mi stock');

      final ajustar = find.byKey(const Key('mi_stock_ajustar'));
      await tester.tap(ajustar);
      await tester.tap(ajustar, warnIfMissed: false);
      await asentarAgendar(tester);

      expect(paginaAjustar, findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      // Pregunta si descarta solo si escribió algo: no escribió nada, vuelve directo.
      expect(paginaAjustar, findsNothing);
      expect(paginaMiStock, findsOneWidget);
    });

    testWidgets(
      'dado que vuelvo atrás y reentro, cuando abro de nuevo, veo lo mismo sin pérdidas',
      (tester) async {
        await montarMiStock(tester, abrir: 'mi stock');
        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        expect(paginaMiStock, findsNothing);

        await abrirPantallaDeStock(tester, 'mi stock');

        expect(find.text('Salud y Hogar'), findsOneWidget);
        expect(find.text('Libros · 4'), findsOneWidget);
      },
    );

    testWidgets('dado una lista larga, cuando recorro, todos los libros se ven y se pueden tocar', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(
        productos: [
          for (var i = 0; i < 80; i++)
            productoDeStock('p-$i', 'Libro número $i de la colección', i, esBonificable: i.isEven),
        ],
      );
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.text('Libros · 80'), findsOneWidget);
      await traerAlAlcanceDeStock(tester, find.byKey(const Key('mi_stock_fila_p-79')));
      expect(find.text('Libro número 79 de la colección'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dado un nombre larguísimo, cuando lo miro, el texto se parte y no se corta', (
      tester,
    ) async {
      const nombre =
          'La historia completa de la esperanza de todas las generaciones, tomo uno de la serie ilustrada para toda la familia';
      final repo = MiStockEnMemoria(productos: [productoDeStock('p-1', nombre, 3)]);
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      expect(find.text(nombre), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final tamano in [const Size(320, 640), const Size(390, 844)]) {
      testWidgets(
        'dado el texto al 200 % a ${tamano.width.toInt()} dp, cuando miro, nada desborda',
        (tester) async {
          final repo = MiStockEnMemoria(
            productos: [
              productoDeStock('p-1', 'Salud y Hogar', 6, esBonificable: true, delServidor: 9),
              productoDeStock(
                'p-2',
                'Nuestros Hijos',
                -3,
                esBonificable: true,
                delServidor: 2,
                entregadoSinSubir: 5,
              ),
            ],
          );
          await montarMiStock(tester, repo: repo, escala: 2, tamano: tamano, abrir: 'mi stock');

          expect(tester.takeException(), isNull);
          expect(find.text('Ajustar'), findsOneWidget);
          await tocarEnStock(tester, find.byKey(const Key('mi_stock_ajustar')));
          expect(paginaAjustar, findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
