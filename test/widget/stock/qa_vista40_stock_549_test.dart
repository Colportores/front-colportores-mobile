// QA de «Mi stock» y «Ajustar mi stock» (vista 40 C y D, HU-STK-004 y HU-STK-007, #549): los 17 artboards a
// 360×640 y 412×915, a 1,0× y 2,0× de letra, sin desbordes; los casos límite de cada flujo (doble toque, falla
// a mitad de guardar, guardado en vuelo, reentrada, nombres y números largos, lista larga) y lo que se vio
// mal. Los `skip` documentan un hallazgo: se corren con `--dart-define=QA_HALLAZGOS=true`.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agendar_visita_arnes.dart' show asentarAgendar;
import '../../helpers/qa_vista40_549_arnes.dart';

const _tamanos = <({String nombre, Size tamano})>[
  (nombre: '360x640', tamano: telefonoChico858),
  (nombre: '412x915', tamano: telefonoGrande858),
];

/// Un hallazgo abierto: corre solo con `QA_HALLAZGOS=true`.
bool get _omitirHallazgos => !conHallazgos858;

void main() {
  group('Los 17 artboards, sin desbordes ni excepciones', () {
    for (final t in _tamanos) {
      for (final escala in [1.0, 2.0]) {
        for (final id in estados858) {
          testWidgets('$id · ${t.nombre} · ${escala}x', (tester) async {
            await montarEstado858(tester, id, tamano: t.tamano, escala: escala);
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull, reason: '$id al abrir');
            await capturar858(tester, '${id}_${t.nombre}_${escala}x');
            await recorrerHastaElFinal858(tester);
            expect(tester.takeException(), isNull, reason: '$id al recorrer hasta el final');
          });
        }
      }
    }
  });

  group('Mi stock · lo que la HU y el canvas dicen', () {
    testWidgets('HU-STK-004: cada producto con cantidad y categorización', (tester) async {
      await montarEstado858(tester, '40C·01');
      for (final n in ['Salud y Hogar', 'Nuestros Hijos', 'El Deseado de Todas las Gentes']) {
        expect(find.text(n), findsOneWidget);
      }
      expect(find.text('LIBRO · BONIFICABLE'), findsNWidgets(2));
      expect(find.text('LIBRO'), findsNWidgets(2));
      expect(find.text('Libros · 4'), findsOneWidget);
      expect(find.text('Revistas · 2'), findsOneWidget);
      expect(find.text('Misioneros · 1'), findsOneWidget);
      expect(find.byKey(const Key('mi_stock_cantidad_p-1')), findsOneWidget);
      expect(find.text('Hacer un pedido'), findsOneWidget);
      expect(find.text('Pedir transferencia'), findsOneWidget);
      expect(find.text('Ajustar'), findsOneWidget);
    });

    testWidgets('40C·03: el canvas dice «Bajó de 9 a 6 · sin subir» y la etiqueta «Sin subir»', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·03');
      expect(
        find.text(
          'Sin conexión. Tu stock ya descuenta lo que entregaste hoy; se confirma cuando sincronices.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Bajó de 9 a 6'), findsOneWidget);
      expect(find.text('Sin subir'), findsOneWidget);
    });

    testWidgets('40C·04: HU-STK-007 «Tu stock registrado era 2», el −3 con «Revisar» y la salida', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·04');
      expect(
        find.textContaining('Nuestros Hijos: tu stock registrado era 2 y entregaste 5'),
        findsOneWidget,
      );
      expect(find.text('−3'), findsOneWidget);
      expect(find.text('Revisar'), findsOneWidget);
      // El aviso del descuadre lleva a «Ajustar mi stock».
      await tocarEnStock(tester, find.text('Ajustar stock'));
      expect(paginaAjustar, findsOneWidget);
    });

    testWidgets('40C·05: sin nada cargado, la acción principal es «Cargar mi stock»', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·05');
      expect(find.text('Todavía no cargaste tu stock'), findsOneWidget);
      expect(find.text('Cargar mi stock'), findsOneWidget);
      expect(find.text('Ajustar'), findsNothing, reason: 'el canvas no dibuja «Ajustar» sin stock');
      await tocarEnStock(tester, botonPrincipalDeStock);
      expect(paginaAjustar, findsOneWidget);
    });

    testWidgets(
      '40C·07: el error dice qué hacer y «Reintentar» recupera cuando vuelve la lectura',
      (tester) async {
        final a = await montarEstado858(tester, '40C·07');
        expect(find.textContaining('No pudimos mostrar tu stock'), findsOneWidget);
        expect(find.text('No hay productos en esta categoría.'), findsNothing);
        expect(find.text('Todavía no cargaste tu stock'), findsNothing);
        a.repo.falloAlLeer = null;
        await tocarEnStock(tester, find.text('Reintentar'));
        expect(find.byKey(const Key('mi_stock_error')), findsNothing);
        expect(find.text('Salud y Hogar'), findsOneWidget);
      },
    );

    testWidgets('40C·06: el cargando tiene su texto para el lector y se resuelve', (tester) async {
      final a = await montarEstado858(tester, '40C·06');
      expect(find.byKey(const Key('mi_stock_cargando')), findsOneWidget);
      a.repo.lecturaPendiente!.complete();
      await asentarAgendar(tester);
      expect(find.byKey(const Key('mi_stock_cargando')), findsNothing);
      expect(find.text('Salud y Hogar'), findsOneWidget);
    });

    testWidgets('40C·08: el historial no se edita y dice «Sin subir» en lo que no subió', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·08');
      expect(find.text('Venta 0042'), findsOneWidget);
      expect(find.text('A Ana Pereira'), findsOneWidget);
      expect(find.text('Conteo'), findsOneWidget);
      expect(find.text('Sin subir'), findsWidgets);
      expect(find.text('−3'), findsWidgets);
      expect(find.text('+10'), findsOneWidget);
      expect(find.text('Ajustar este libro'), findsOneWidget);
    });

    testWidgets('el negativo lleva el signo en la lista, en la hoja y en «Tenés»', (tester) async {
      await montarEstado858(tester, '40C·04');
      expect(find.text('−3'), findsOneWidget);
      await tocarEnStock(tester, find.byKey(const Key('mi_stock_fila_p-2')));
      expect(find.textContaining('tenés −3'), findsOneWidget);
    });
  });

  group('Ajustar mi stock · casos límite', () {
    testWidgets('40D·02: «tengo 10» baja a «Salud y Hogar quedó en 10» y sube un solo ajuste', (
      tester,
    ) async {
      final a = await montarEstado858(tester, '40D·02');
      expect(find.text('Te queda'), findsOneWidget);
      expect(find.text('10'), findsWidgets);
      await tocarEnStock(tester, botonPrincipalDeStock);
      expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      expect(a.repo.ajustes, hasLength(1));
      expect(a.repo.ajustes.single.cantidad, 10);
      expect(a.repo.ajustes.single.motivo, MotivoDeAjuste.stockInicial);
      expect(a.ajustar.single, 'Ajuste guardado. Salud y Hogar quedó en 10.');
    });

    testWidgets('doble toque en «Guardar ajuste» de la hoja: un solo ajuste', (tester) async {
      final a = await montarEstado858(tester, '40D·06');
      final si = find.byKey(const Key('ajustar_confirmar_si'));
      await tester.tap(si);
      await tester.tap(si, warnIfMissed: false);
      await asentarAgendar(tester, 30);
      expect(a.repo.ajustes, hasLength(1));
      expect(a.repo.intentos, 1);
    });

    testWidgets('doble toque en «Guardar ajuste» de la pantalla: una sola hoja de confirmar', (
      tester,
    ) async {
      await montarEstado858(tester, '40D·02');
      await tester.ensureVisible(botonPrincipalDeStock);
      await tester.tap(botonPrincipalDeStock);
      await tester.tap(botonPrincipalDeStock, warnIfMissed: false);
      await asentarAgendar(tester);
      expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
    });

    testWidgets(
      'falla a mitad de guardar: «Reintentar» se habilita, lo elegido queda y no ajusta dos veces',
      (tester) async {
        final a = await montarEstado858(tester, '40D·09');
        expect(find.textContaining('No pudimos guardar el ajuste'), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Guardando…'), findsNothing, reason: 'nada queda trabado en «Guardando…»');
        expect(elBotonDeStock(tester).onPressed, isNotNull);
        await traerAlAlcanceDeStock(tester, find.byKey(const Key('ajustar_te_queda_valor')));
        expect(find.byKey(const Key('ajustar_te_queda_valor')), findsOneWidget);
        expect(a.repo.ajustes, isEmpty);
        // Vuelve el teléfono a andar: el reintento no vuelve a preguntar y usa el mismo id.
        a.repo.falloAlAjustar = null;
        await tocarEnStock(tester, botonPrincipalDeStock);
        await asentarAgendar(tester, 30);
        expect(find.text('¿Guardar el ajuste?'), findsNothing);
        expect(a.repo.ajustes.map((e) => e.id), ['ajuste-1']);
        expect(a.ajustar.single, 'Ajuste guardado. Salud y Hogar quedó en 10.');
      },
    );

    testWidgets('una excepción al guardar no deja el botón trabado en «Guardando…»', (
      tester,
    ) async {
      final a = await montarEstado858(tester, '40D·02');
      a.repo.ajustarLanza = true;
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 20);
      expect(find.text('Guardando…'), findsNothing);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(elBotonDeStock(tester).onPressed, isNotNull);
      expect(find.byKey(const Key('ajustar_error')), findsOneWidget);
    });

    testWidgets('si cambia lo elegido tras una falla, el aviso se va y vuelve a confirmar', (
      tester,
    ) async {
      final a = await montarEstado858(tester, '40D·09');
      expect(find.byKey(const Key('ajustar_error')), findsOneWidget);
      await sumarCantidad(tester);
      expect(find.byKey(const Key('ajustar_error')), findsNothing);
      a.repo.falloAlAjustar = null;
      await tocarEnStock(tester, botonPrincipalDeStock);
      expect(find.text('¿Guardar el ajuste?'), findsOneWidget);
      expect(find.textContaining('entran 11'), findsOneWidget);
    });

    testWidgets('guardado en vuelo: ni «atrás» ni cambiar lo elegido ni otro guardado', (
      tester,
    ) async {
      final a = await montarEstado858(tester, '40D·02');
      a.repo.ajusteDemorado = Completer<void>();
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      expect(find.text('Guardando…'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      expect(paginaAjustar, findsOneWidget, reason: 'no deja salir mientras guarda');
      expect(find.text('¿Descartar lo que escribiste?'), findsNothing);
      await tester.tap(find.byKey(const Key('ajustar_sentido_salen')), warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(const Key('ajustar_te_queda_valor')), findsOneWidget);
      expect(a.repo.intentos, 1);
      a.repo.ajusteDemorado!.complete();
      await asentarAgendar(tester, 30);
      expect(paginaAjustar, findsNothing);
      expect(a.repo.ajustes, hasLength(1));
    });

    testWidgets('reentrar tras guardar: formulario vacío y un id nuevo', (tester) async {
      final a = await montarEstado858(tester, '40D·02');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      expect(paginaAjustar, findsNothing);
      await abrirPantallaDeStock(tester, 'ajustar libro');
      expect(find.text('Elegí el motivo para guardar.'), findsNothing);
      expect(find.text('Poné cuántos entran o salen.'), findsOneWidget);
      a.repo.falloAlAjustar = null;
      await armarAjuste(tester, cantidad: 1, motivo: 'Conteo');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      expect(a.repo.ajustes.map((e) => e.id), ['ajuste-1', 'ajuste-2']);
    });

    testWidgets('«atrás» con algo escrito pregunta; sin escribir sale directo', (tester) async {
      await montarEstado858(tester, '40D·02');
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      expect(
        find.text('Seguir escribiendo'),
        findsOneWidget,
        reason: 'con algo escrito pregunta antes de perderlo',
      );
      await tocarEnStock(tester, find.text('Seguir escribiendo'));
      expect(paginaAjustar, findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      await tocarEnStock(tester, find.text('Descartar'));
      expect(paginaAjustar, findsNothing);
      // Sin escribir nada: sale directo, sin preguntar.
      await abrirPantallaDeStock(tester, 'ajustar libro');
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      expect(find.text('Seguir escribiendo'), findsNothing);
      expect(paginaAjustar, findsNothing);
    });

    testWidgets(
      '«Salen» con stock en cero: no se puede y el aviso guía; pasar a «Entran» lo habilita',
      (tester) async {
        await montarEstado858(tester, '40D·01', repo: repoSinCargar858());
        await tocarEnStock(tester, find.byKey(const Key('ajustar_sentido_salen')));
        await sumarCantidad(tester);
        await tocarEnStock(tester, find.text('Conteo'));
        expect(find.byKey(const Key('ajustar_excede')), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNull);
        await tocarEnStock(tester, find.byKey(const Key('ajustar_sentido_entran')));
        expect(find.byKey(const Key('ajustar_excede')), findsNothing);
        expect(elBotonDeStock(tester).onPressed, isNotNull);
      },
    );

    testWidgets('el tope de 999 en «Cuántos»: el «+» no pasa y el ajuste sube con 999', (
      tester,
    ) async {
      final a = await montarEstado858(tester, '40D·01', repo: repoSinCargar858());
      await tocarEnStock(tester, find.text('Conteo'));
      final fila = find.byKey(const Key('ajustar_cantidad'));
      final mas = find.descendant(of: fila, matching: find.byIcon(Icons.add_circle_outline));
      for (var i = 0; i < 1003; i++) {
        await tester.tap(mas);
        await tester.pump();
      }
      expect(find.text('999'), findsWidgets);
      expect(find.text('1000'), findsNothing);
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      expect(a.repo.ajustes.single.cantidad, 999);
    });

    testWidgets(
      'con un descuadre y un stock de −3, «Entran 5» dice «Te queda 2» y se puede guardar',
      (tester) async {
        final repo = repo858(descuadre: true);
        await montarEstado858(tester, '40D·01', repo: repo);
        await elegirLibro(tester, 'Nuestros Hijos');
        expect(find.text('Tenés −3'), findsWidgets);
        await sumarCantidad(tester, 5);
        await tocarEnStock(tester, find.text('Conteo'));
        expect(find.byKey(const Key('ajustar_te_queda_valor')), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('ajustar_te_queda_valor'))).data, '2');
        expect(elBotonDeStock(tester).onPressed, isNotNull);
      },
    );

    testWidgets(
      'hoja de libros: cerrar sin elegir deja el libro de antes y una lista de 60 llega al «Listo»',
      (tester) async {
        final muchos = [for (var i = 0; i < 60; i++) productoDeStock('x-$i', 'Libro número $i', i)];
        await montarEstado858(
          tester,
          '40D·01',
          repo: repo858(productos: muchos, ajustables: muchos),
          tamano: telefonoChico858,
          escala: 2,
        );
        await tocarEnStock(tester, tarjetaDelLibro);
        expect(find.byKey(const Key('ajustar_hoja_listo')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ajustar_hoja_listo')));
        await asentarAgendar(tester);
        expect(
          find.text('Elegir libro'),
          findsOneWidget,
          reason: 'sin elegir nada sigue sin libro',
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Nombres y números largos', () {
    final largo = 'Una-obra-con-un-nombre-larguísimo-sin-espacios-' * 3;
    for (final t in _tamanos) {
      testWidgets(
        '${t.nombre} · 2,0× · el nombre largo no desborda en lista, historial, ajustar ni hoja',
        (tester) async {
          final p = [
            productoDeStock('p-1', largo, 123456, esBonificable: true, porEntregar: 12),
            productoDeStock('p-2', 'Nuestros Hijos', -1234, esBonificable: true, delServidor: 5),
          ];
          final repo = repo858(productos: p, ajustables: p);
          final a = await montarEstado858(
            tester,
            '40C·01',
            repo: repo,
            tamano: t.tamano,
            escala: 2,
          );
          expect(tester.takeException(), isNull, reason: 'Mi stock');
          await capturar858(tester, 'largo_mi_stock_${t.nombre}');
          final fila = find.byKey(const Key('mi_stock_fila_p-1'));
          await traerAlAlcanceDeStock(tester, fila);
          await tester.tapAt(tester.getTopLeft(fila) + const Offset(30, 20));
          await asentarAgendar(tester);
          expect(paginaMovimientos, findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'historial');
          await capturar858(tester, 'largo_historial_${t.nombre}');
          await tocarEnStock(tester, find.text('Ajustar este libro'));
          expect(tester.takeException(), isNull, reason: 'ajustar');
          await sumarCantidad(tester, 3);
          await tocarEnStock(tester, find.text('Conteo'));
          await capturar858(tester, 'largo_ajustar_${t.nombre}');
          await traerAlAlcanceDeStock(tester, tarjetaDelLibro);
          await tester.tapAt(tester.getTopLeft(tarjetaDelLibro) + const Offset(30, 20));
          await asentarAgendar(tester);
          expect(tester.takeException(), isNull, reason: 'hoja de libros');
          await tocarEnStock(tester, hojaListo);
          await tocarEnStock(tester, botonPrincipalDeStock);
          expect(tester.takeException(), isNull, reason: 'hoja de confirmar');
          await capturar858(tester, 'largo_confirmar_${t.nombre}');
          expect(a.repo.intentos, 0);
        },
      );
    }
  });

  group('Navegación y doble toque', () {
    testWidgets('doble toque en «Ajustar» y en «Hacer un pedido»: una sola pantalla encima', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·01');
      final ajustar = find.byKey(const Key('mi_stock_ajustar'));
      await tester.tap(ajustar);
      await tester.tap(ajustar, warnIfMissed: false);
      await asentarAgendar(tester, 30);
      expect(paginaAjustar, findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 30);
      expect(paginaAjustar, findsNothing);
      expect(paginaMiStock, findsOneWidget);
    });

    testWidgets('volver desde el historial y desde Mi stock deja lo que había (pestaña incluida)', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·02');
      await tocarEnStock(tester, find.byKey(const Key('mi_stock_fila_m-1')));
      expect(paginaMovimientos, findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 30);
      expect(find.text('La Gran Esperanza'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester, 30);
      expect(paginaMiStock, findsNothing);
    });

    testWidgets('el ajuste hecho desde el historial refresca el «tenés» y avisa ahí mismo', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·08');
      expect(find.textContaining('tenés 6'), findsOneWidget);
      await tocarEnStock(tester, find.text('Ajustar este libro'));
      await armarAjuste(tester, cantidad: 4, motivo: 'Conteo');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 30);
      expect(paginaAjustar, findsNothing);
      expect(find.text('Ajuste guardado. Salud y Hogar quedó en 10.'), findsOneWidget);
      expect(find.textContaining('tenés 10'), findsOneWidget);
    });

    testWidgets('sin conexión y sin stock: el aviso y «Cargar mi stock» conviven', (tester) async {
      await montarMiStock(
        tester,
        repo: MiStockEnMemoria(productos: const []),
        sinConexion: true,
        abrir: 'mi stock',
      );
      expect(find.byKey(const Key('mi_stock_sin_conexion')), findsOneWidget);
      expect(find.text('Cargar mi stock'), findsOneWidget);
    });

    testWidgets('varios productos en descuadre: un solo aviso con la cuenta', (tester) async {
      final p = [
        productoDeStock('p-1', 'A', -1),
        productoDeStock('p-2', 'B', -2),
        productoDeStock('p-3', 'C', 4),
      ];
      await montarMiStock(
        tester,
        repo: MiStockEnMemoria(productos: p),
        abrir: 'mi stock',
      );
      expect(find.byKey(const Key('mi_stock_descuadre')), findsOneWidget);
      expect(find.textContaining('Tenés 2 productos'), findsOneWidget);
      expect(find.text('Revisar'), findsNWidgets(2));
    });
  });

  group('Barrido de letra a 360×640 (hojas y formulario)', () {
    for (final escala in [1.5, 2.0, 2.5, 3.0]) {
      for (final id in ['40C·04', '40D·01', '40D·03', '40D·05', '40D·06', '40D·09']) {
        testWidgets('$id · $escala×', (tester) async {
          await montarEstado858(tester, id, escala: escala);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: '$id a $escala×');
          await recorrerHastaElFinal858(tester);
          expect(tester.takeException(), isNull, reason: '$id a $escala× al recorrer');
        });
      }
    }
  });

  group('Hallazgos de QA #549 (corren con QA_HALLAZGOS=true)', () {
    testWidgets(
      'QA #549 H2 · si la lista de libros no se pudo leer, la hoja no dice que «no bajó el catálogo»',
      (tester) async {
        // El aviso de arriba ya dice que falló la lectura; abrir la hoja cuenta otra cosa (que falta conectarse).
        await montarMiStock(
          tester,
          repo: repo858()..falloAlLeer = const FailureMiStockNoDisponible(),
          abrir: 'ajustar',
        );
        expect(find.byKey(const Key('ajustar_lista_error')), findsOneWidget);
        await tocarEnStock(tester, tarjetaDelLibro);
        expect(find.byKey(const Key('ajustar_hoja_vacia')), findsNothing);
      },
      skip: _omitirHallazgos,
    );

    for (final t in _tamanos.take(1)) {
      testWidgets(
        'QA #549 H1 · ${t.nombre} · 2,0×: el aviso «No pudimos guardar el ajuste» queda a la vista tras fallar',
        (tester) async {
          // Con la letra grande el formulario es más alto que la pantalla: quien eligió el motivo está abajo
          // y el aviso rojo va arriba de todo, fuera de vista; solo cambia el botón a «Reintentar».
          await montarEstado858(tester, '40D·09', tamano: t.tamano, escala: 2);
          await tester.pump(const Duration(milliseconds: 300));
          final aviso = find.byKey(const Key('ajustar_error'));
          // Si ni siquiera está armado (la lista es perezosa) es que quedó muy por encima de lo que se ve.
          expect(
            aviso,
            findsOneWidget,
            reason: 'el aviso no está en pantalla (fuera del área que se ve)',
          );
          final r = tester.getRect(aviso);
          final alto = t.tamano.height - 100; // lo de arriba de la barra del botón
          expect(
            r.top >= 0 && r.bottom <= alto,
            isTrue,
            reason: 'aviso en $r, pantalla ${t.tamano}',
          );
        },
        skip: _omitirHallazgos,
      );
    }
  });
}
