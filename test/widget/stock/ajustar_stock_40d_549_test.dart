// «Ajustar mi stock» (vista 40 D, HU-STK-004, #549): cada artboard D·01 a D·09 con sus casos límite.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/stock/presentation/widgets/piezas_stock.dart'
    show HojaDeProductos;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/mi_stock_arnes.dart';

/// El stock de 40D: Salud y Hogar con 6 (y 0 de «sin cargar» para el caso del stock inicial).
MiStockEnMemoria _repo({int saludYHogar = 6}) => MiStockEnMemoria(
  productos: [
    productoDeStock('p-1', 'Salud y Hogar', saludYHogar, esBonificable: true),
    productoDeStock('p-2', 'Nuestros Hijos', 2, esBonificable: true),
  ],
  ajustables: [
    productoDeStock('p-1', 'Salud y Hogar', saludYHogar, esBonificable: true),
    productoDeStock('p-2', 'Nuestros Hijos', 2, esBonificable: true),
    productoDeStock('p-3', 'El Deseado de Todas las Gentes', 4),
    productoDeStock('m-1', 'La Gran Esperanza', 12, categoria: CategoriaDelStock.misioneros),
  ],
);

void main() {
  group('40D·01 · Ajustar: falta el motivo', () {
    testWidgets(
      'dado que abro desde el libro, cuando falta el motivo, el botón apagado dice qué falta y abajo cómo queda',
      (tester) async {
        await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');

        expect(find.text('MI STOCK'), findsOneWidget);
        expect(find.text('Ajustar mi stock'), findsOneWidget);
        expect(find.text('LIBRO · BONIFICABLE'), findsOneWidget);
        expect(find.text('Salud y Hogar'), findsOneWidget);
        expect(find.text('Tenés 6'), findsWidgets);
        expect(find.text('¿ENTRAN O SALEN?'), findsOneWidget);
        expect(find.text('Entran'), findsOneWidget);
        expect(find.text('Salen'), findsOneWidget);
        expect(find.text('MOTIVO'), findsOneWidget);
        expect(find.text('Stock inicial'), findsOneWidget);
        expect(find.text('Libros dañados'), findsOneWidget);
        expect(find.text('Conteo'), findsOneWidget);
        // Sin cantidad todavía: lo dice.
        expect(find.text('Poné cuántos entran o salen.'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNull);

        await sumarCantidad(tester, 4);
        expect(find.text('Elegí el motivo para guardar.'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNull);
        expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '10');
        expect(find.text('Te queda'), findsOneWidget);
      },
    );

    testWidgets('dado que no elegí el libro, cuando abro desde Mi stock, pide elegirlo', (
      tester,
    ) async {
      await montarMiStock(tester, repo: _repo(), abrir: 'ajustar');

      expect(find.text('Elegir libro'), findsOneWidget);
      expect(find.text('De tu stock'), findsOneWidget);
      expect(find.text('Elegí el libro para seguir.'), findsOneWidget);
      expect(find.byKey(const Key('ajustar_te_queda')), findsNothing);
      expect(elBotonDeStock(tester).onPressed, isNull);
    });

    testWidgets(
      'dado que los tres motivos son la única forma de explicar, cuando miro, no hay texto libre',
      (tester) async {
        await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');

        expect(find.byType(TextField), findsNothing);
        expect(find.byType(TextFormField), findsNothing);
      },
    );
  });

  group('40D·02 · Stock inicial: «tengo 10»', () {
    testWidgets(
      'dado que no tengo nada cargado, cuando cargo 10 por stock inicial, queda guardado y subo con el motor',
      (tester) async {
        final repo = _repo(saludYHogar: 0);
        final arnes = await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');

        expect(find.text('Tenés 0'), findsWidgets);
        await armarAjuste(tester);
        expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '10');
        expect(find.text('Guardar ajuste'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNotNull);

        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(repo.ajustes, hasLength(1));
        final ajuste = repo.ajustes.single;
        expect((ajuste.id, ajuste.colportorId, ajuste.productoId), ('ajuste-1', 'juan', 'p-1'));
        expect(
          (ajuste.sentido, ajuste.cantidad, ajuste.motivo),
          (SentidoDeAjuste.entran, 10, MotivoDeAjuste.stockInicial),
        );
        expect(arnes.ajustar, ['Ajuste guardado. Salud y Hogar quedó en 10.']);
      },
    );
  });

  group('40D·03 · Elegir el libro', () {
    testWidgets(
      'dado que toco el libro, cuando se abre la hoja, veo lo que tengo de cada uno y elijo con «Listo»',
      (tester) async {
        await montarMiStock(tester, repo: _repo(), abrir: 'ajustar');

        await tocarEnStock(tester, tarjetaDelLibro);
        expect(find.text('¿Qué libro ajustás?'), findsOneWidget);
        expect(find.text('Tenés 6'), findsOneWidget);
        expect(find.text('Tenés 2'), findsOneWidget);
        expect(find.text('Misionero · tenés 12'), findsOneWidget);

        await tocarEnStock(tester, find.text('Nuestros Hijos'));
        await tocarEnStock(tester, hojaListo);

        expect(find.text('¿Qué libro ajustás?'), findsNothing);
        expect(find.text('Nuestros Hijos'), findsOneWidget);
        expect(find.text('Tenés 2'), findsWidgets);
      },
    );

    testWidgets('dado que cierro la hoja sin elegir, cuando vuelvo, queda el libro de antes', (
      tester,
    ) async {
      await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');

      await tocarEnStock(tester, tarjetaDelLibro);
      await tester.tapAt(const Offset(10, 10));
      await asentarAgendar(tester);

      expect(find.text('¿Qué libro ajustás?'), findsNothing);
      expect(find.text('Salud y Hogar'), findsOneWidget);
    });

    testWidgets('dado que el teléfono no tiene catálogo, cuando abro la hoja, lo dice', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(productos: [], ajustables: []);
      await montarMiStock(tester, repo: repo, abrir: 'ajustar');

      await tocarEnStock(tester, tarjetaDelLibro);

      expect(find.byKey(const Key('ajustar_hoja_vacia')), findsOneWidget);
    });

    testWidgets('dado una lista larga de libros, cuando la recorro, llego al último', (
      tester,
    ) async {
      final repo = MiStockEnMemoria(
        productos: [],
        ajustables: [for (var i = 0; i < 60; i++) productoDeStock('p-$i', 'Libro $i', i)],
      );
      await montarMiStock(tester, repo: repo, abrir: 'ajustar');

      await tocarEnStock(tester, tarjetaDelLibro);
      final enLaHoja = find.descendant(
        of: find.byType(HojaDeProductos),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('ajustar_hoja_producto_p-59')),
        300,
        scrollable: enLaHoja.first,
        maxScrolls: 400,
      );
      await tester.pump();
      await tocarEnStock(tester, find.text('Libro 59'));
      await tocarEnStock(tester, hojaListo);

      expect(find.text('Libro 59'), findsOneWidget);
      expect(find.text('Tenés 59'), findsWidgets);
    });
  });

  group('40D·04 · Salen: libros dañados', () {
    testWidgets('dado que salen 2 por libros dañados, cuando miro, dice que me quedan 4', (
      tester,
    ) async {
      final repo = _repo();
      await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');

      await armarAjuste(tester, cantidad: 2, motivo: 'Libros dañados', salen: true);

      expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '4');
      await tocarEnStock(tester, botonPrincipalDeStock);
      expect(
        find.text(
          'Salud y Hogar: salen 2 por libros dañados y te quedan 4. Después no se edita: si te equivocás, hacés otro ajuste. Tu coordinadora lo ve en tu historial.',
        ),
        findsOneWidget,
      );
      await tocarEnStock(tester, confirmarSi);

      expect(repo.ajustes.single.sentido, SentidoDeAjuste.salen);
      expect(repo.ajustes.single.cantidad, 2);
      expect(repo.ajustes.single.motivo, MotivoDeAjuste.librosDaniados);
    });
  });

  group('40D·05 · Salen más de los que tenés', () {
    testWidgets('dado que salen 8 y tengo 6, cuando miro, el aviso me guía y no se puede guardar', (
      tester,
    ) async {
      await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');

      await armarAjuste(tester, cantidad: 8, motivo: 'Conteo', salen: true);

      expect(
        find.text(
          'Tenés 6: no pueden salir 8. Si contaste y tenés menos, poné cuántos salen hasta llegar a lo que contaste.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ajustar_te_queda')), findsNothing);
      expect(elBotonDeStock(tester).onPressed, isNull);
    });

    testWidgets('dado el aviso, cuando bajo a lo que tengo, se puede guardar', (tester) async {
      await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');
      await armarAjuste(tester, cantidad: 8, motivo: 'Conteo', salen: true);

      await restarCantidad(tester, 2);

      expect(find.byKey(const Key('ajustar_excede')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '0');
      expect(elBotonDeStock(tester).onPressed, isNotNull);
    });

    testWidgets('dado que mi stock está en negativo, cuando saco algo, no se puede', (
      tester,
    ) async {
      final repo = _repo(saludYHogar: -3);
      await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');

      await armarAjuste(tester, cantidad: 1, motivo: 'Conteo', salen: true);

      expect(find.textContaining('Tenés −3: no pueden salir 1'), findsOneWidget);
      expect(elBotonDeStock(tester).onPressed, isNull);
    });

    testWidgets(
      'dado que entran libros con el stock en negativo, cuando corrijo, queda como se cuenta',
      (tester) async {
        final repo = _repo(saludYHogar: -3);
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');

        await armarAjuste(tester, cantidad: 8, motivo: 'Conteo');

        expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '5');
      },
    );
  });

  group('40D·06 · Confirmar', () {
    testWidgets(
      'dado un ajuste listo, cuando toco guardar, una sola hoja me pregunta y «Volver» no guarda',
      (tester) async {
        final repo = _repo(saludYHogar: 0);
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);

        await tocarEnStock(tester, botonPrincipalDeStock);

        expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
        expect(
          find.text(
            'Salud y Hogar: entran 10 por stock inicial y te quedan 10. Después no se edita: si te equivocás, hacés otro ajuste. Tu coordinadora lo ve en tu historial.',
          ),
          findsOneWidget,
        );
        await tocarEnStock(tester, confirmarNo);

        expect(find.text('¿Guardar el ajuste?'), findsNothing);
        expect(repo.ajustes, isEmpty);
        expect(repo.intentos, 0);
        expect(paginaAjustar, findsOneWidget);
        expect(find.text('10'), findsWidgets);
      },
    );

    testWidgets('dado un doble toque en «Guardar ajuste», cuando se abre la hoja, hay una sola', (
      tester,
    ) async {
      final repo = _repo(saludYHogar: 0);
      await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
      await armarAjuste(tester);

      await tester.ensureVisible(botonPrincipalDeStock);
      await tester.tap(botonPrincipalDeStock);
      await tester.tap(botonPrincipalDeStock, warnIfMissed: false);
      await asentarAgendar(tester);

      expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
      await tocarEnStock(tester, confirmarSi);
      expect(repo.ajustes, hasLength(1));
      expect(repo.intentos, 1);
    });

    testWidgets(
      'dado un doble toque en «Guardar ajuste» de la hoja, cuando guarda, ajusta una sola vez',
      (tester) async {
        final repo = _repo(saludYHogar: 0);
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);
        await tocarEnStock(tester, botonPrincipalDeStock);

        await tester.tap(confirmarSi);
        await tester.tap(confirmarSi, warnIfMissed: false);
        await asentarAgendar(tester);

        expect(repo.intentos, 1);
        expect(repo.ajustes, hasLength(1));
      },
    );
  });

  group('40D·07 · Guardado', () {
    testWidgets(
      'dado que guardé, cuando vuelvo a Mi stock, veo el aviso y el libro con su ajuste de hoy',
      (tester) async {
        final repo = _repo(saludYHogar: 0);
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');

        await tocarEnStock(tester, find.byKey(const Key('mi_stock_ajustar')));
        await armarAjuste(tester, libro: 'Salud y Hogar');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(paginaMiStock, findsOneWidget);
        expect(find.text('Ajuste guardado. Salud y Hogar quedó en 10.'), findsOneWidget);
        expect(find.text('Ajustaste hoy: +10 por stock inicial'), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('mi_stock_cantidad_p-1'))).data, '10');
      },
    );

    testWidgets('dado un ajuste de salida, cuando guardo, el libro dice «−2 por libros dañados»', (
      tester,
    ) async {
      final repo = _repo();
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');

      await tocarEnStock(tester, find.byKey(const Key('mi_stock_ajustar')));
      await armarAjuste(
        tester,
        libro: 'Salud y Hogar',
        cantidad: 2,
        motivo: 'Libros dañados',
        salen: true,
      );
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);

      expect(find.text('Ajustaste hoy: −2 por libros dañados'), findsOneWidget);
      expect(find.text('Ajuste guardado. Salud y Hogar quedó en 4.'), findsOneWidget);
    });
  });

  group('40D·08 · Sin conexión', () {
    testWidgets(
      'dado que no hay señal, cuando ajusto, el aviso dice que se guarda en el teléfono y guarda igual',
      (tester) async {
        final repo = _repo(saludYHogar: 0);
        await montarMiStock(tester, repo: repo, sinConexion: true, abrir: 'ajustar libro');

        expect(
          find.text('Sin conexión. El ajuste se guarda en el teléfono y sube solo cuando vuelva.'),
          findsOneWidget,
        );
        await armarAjuste(tester);
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(repo.ajustes, hasLength(1));
      },
    );
  });

  group('40D·09 · Error al guardar', () {
    testWidgets(
      'dado que falla, cuando guardo, el aviso dice que mi stock no cambió y el botón pasa a «Reintentar»',
      (tester) async {
        final repo = _repo(saludYHogar: 0)..falloAlAjustar = const FailureAjusteDeStockNoGuardado();
        final arnes = await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);

        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(
          find.text('No pudimos guardar el ajuste. Tu stock no cambió: probá de nuevo.'),
          findsOneWidget,
        );
        expect(find.text('Reintentar'), findsOneWidget);
        expect(paginaAjustar, findsOneWidget);
        expect(arnes.ajustar, isEmpty);
        // El control vuelve a habilitarse: nada queda «Guardando…».
        expect(elBotonDeStock(tester).onPressed, isNotNull);
        expect(find.text('Guardando…'), findsNothing);
      },
    );

    testWidgets(
      'dado que reintento sin volver a preguntar, cuando sale bien, el ajuste se guarda una sola vez con el mismo id',
      (tester) async {
        final repo = _repo(saludYHogar: 0)..falloAlAjustar = const FailureAjusteDeStockNoGuardado();
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        repo.falloAlAjustar = null;
        await tocarEnStock(tester, botonPrincipalDeStock);

        expect(find.text('¿Guardar el ajuste?'), findsNothing);
        expect(repo.intentos, 2);
        expect(repo.ajustes.map((a) => a.id), ['ajuste-1']);
        expect(paginaAjustar, findsNothing);
      },
    );

    testWidgets(
      'dado que cambio algo tras el error, cuando guardo de nuevo, vuelve a confirmar y el aviso se va',
      (tester) async {
        final repo = _repo(saludYHogar: 0)..falloAlAjustar = const FailureAjusteDeStockNoGuardado();
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);
        expect(find.byKey(const Key('ajustar_error')), findsOneWidget);

        await sumarCantidad(tester);

        expect(find.byKey(const Key('ajustar_error')), findsNothing);
        repo.falloAlAjustar = null;
        await tocarEnStock(tester, botonPrincipalDeStock);
        expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
        await tocarEnStock(tester, confirmarSi);
        expect(repo.ajustes.single.cantidad, 11);
      },
    );

    testWidgets(
      'dado que el guardado rompe con una excepción, cuando pasa, la pantalla dice lo mismo y no se traba',
      (tester) async {
        final repo = _repo(saludYHogar: 0)..ajustarLanza = true;
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);

        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(find.byKey(const Key('ajustar_error')), findsOneWidget);
        expect(find.text('Guardando…'), findsNothing);
        expect(elBotonDeStock(tester).onPressed, isNotNull);
      },
    );
  });

  group('Casos límite de Ajustar', () {
    testWidgets(
      'dado un guardado en vuelo, cuando toco de nuevo o intento salir, no hace nada y no se pierde el ajuste',
      (tester) async {
        final repo = _repo(saludYHogar: 0)..ajusteDemorado = Completer<void>();
        final arnes = await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester);
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(find.text('Guardando…'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNull);
        // Salir no se puede mientras guarda.
        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        expect(paginaAjustar, findsOneWidget);
        expect(find.text('¿Descartar lo que escribiste?'), findsNothing);
        // Tampoco se puede cambiar lo que se guarda.
        expect(repo.intentos, 1);

        repo.ajusteDemorado!.complete();
        await asentarAgendar(tester);

        expect(paginaAjustar, findsNothing);
        expect(repo.ajustes, hasLength(1));
        expect(arnes.ajustar, ['Ajuste guardado. Salud y Hogar quedó en 10.']);
      },
    );

    testWidgets(
      'dado que escribí algo, cuando salgo con «atrás», pregunta si descarto y puedo seguir',
      (tester) async {
        final repo = _repo();
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await sumarCantidad(tester, 3);

        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        expect(find.text('Seguir escribiendo'), findsOneWidget);
        await tester.tap(find.text('Seguir escribiendo'));
        await asentarAgendar(tester);

        expect(paginaAjustar, findsOneWidget);
        expect(repo.ajustes, isEmpty);

        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        await tester.tap(find.text('Descartar'));
        await asentarAgendar(tester);
        expect(paginaAjustar, findsNothing);
        expect(repo.ajustes, isEmpty);
      },
    );

    testWidgets('dado que no escribí nada, cuando salgo con «✕», vuelve directo', (tester) async {
      final arnes = await montarMiStock(tester, repo: _repo(), abrir: 'ajustar libro');

      await tocarEnStock(tester, find.byKey(const Key('venta_atras')));

      expect(paginaAjustar, findsNothing);
      expect(arnes.ajustar, [null]);
    });

    testWidgets(
      'dado dos ajustes seguidos, cuando termino el primero y abro otro, cada uno tiene su id',
      (tester) async {
        final repo = _repo();
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');
        await armarAjuste(tester, cantidad: 1, motivo: 'Conteo');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        await abrirPantallaDeStock(tester, 'ajustar libro');
        await armarAjuste(tester, cantidad: 2, motivo: 'Conteo');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);

        expect(repo.ajustes.map((a) => (a.id, a.cantidad)), [('ajuste-1', 1), ('ajuste-2', 2)]);
        expect(repo.productos.first.tengo, 9);
      },
    );

    testWidgets(
      'dado que no se puede leer la lista de libros, cuando abro, lo dice y deja reintentar',
      (tester) async {
        final repo = _repo()..falloAlLeer = const FailureMiStockNoDisponible();
        await montarMiStock(tester, repo: repo, abrir: 'ajustar');

        expect(find.byKey(const Key('ajustar_lista_error')), findsOneWidget);
        repo.falloAlLeer = null;
        await tocarEnStock(tester, find.text('Reintentar'));
        expect(find.byKey(const Key('ajustar_lista_error')), findsNothing);
      },
    );

    testWidgets(
      'dado que el libro de «Ajustar este libro» ya no está, cuando abro, vuelve a pedir elegirlo',
      (tester) async {
        final repo = MiStockEnMemoria(
          productos: [],
          ajustables: [productoDeStock('p-9', 'Otro', 1)],
        );
        await montarMiStock(tester, repo: repo, abrir: 'ajustar libro');

        expect(find.text('Elegir libro'), findsOneWidget);
      },
    );

    for (final tamano in [const Size(320, 640), const Size(390, 844)]) {
      testWidgets(
        'dado el texto al 200 % a ${tamano.width.toInt()} dp, cuando recorro el ajuste, nada desborda',
        (tester) async {
          await montarMiStock(
            tester,
            repo: _repo(),
            escala: 2,
            tamano: tamano,
            abrir: 'ajustar libro',
          );
          await armarAjuste(tester, cantidad: 8, motivo: 'Libros dañados', salen: true);

          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('ajustar_excede')), findsOneWidget);
          await restarCantidad(tester, 2);
          await tocarEnStock(tester, botonPrincipalDeStock);
          expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
