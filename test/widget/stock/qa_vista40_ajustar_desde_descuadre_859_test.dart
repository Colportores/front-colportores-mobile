// QA de «Ajustar stock» desde el aviso de descuadre (vista 40 C·04 → 40 D·01, HU-STK-004 y HU-STK-007, #859, PR #860):
// con un solo libro en descuadre el aviso abre «Ajustar mi stock» con ese libro ya elegido; con varios o desde
// «Ajustar» de arriba, sin libro. Matriz 360×640 y 412×915 × 1,0× y 2,0×; casos límite (guardar a medias,
// reintento, corregir en dos veces, descuadres que cambian, otra pestaña, nombres largos, sin conexión).
// Capturas solo con `--dart-define=QA_CAPTURAS=true` (van a `.dart_tool/qa_capturas/859_*.png`).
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

final _aviso = find.byKey(const Key('mi_stock_descuadre'));
final _teQueda = find.byKey(const Key('ajustar_te_queda_valor'));

/// El número de «Te queda»: la lista es perezosa y a veces está bajo el pliegue.
Future<String?> _valorTeQueda(WidgetTester tester) async {
  await traerAlAlcanceDeStock(tester, _teQueda);
  return tester.widget<Text>(_teQueda).data;
}

Finder _enLaTarjeta(String texto) =>
    find.descendant(of: tarjetaDelLibro, matching: find.text(texto));

/// Abre «Mi stock» con «Nuestros Hijos» en descuadre (40C·04) y toca «Ajustar stock» del aviso.
Future<ArnesMiStock> _desdeElAviso(
  WidgetTester tester, {
  Size tamano = telefonoChico858,
  double escala = 1,
  MiStockEnMemoria? repo,
}) async {
  final a = await montarEstado858(tester, '40C·04', tamano: tamano, escala: escala, repo: repo);
  await tocarEnStock(tester, find.text('Ajustar stock'));
  return a;
}

/// Dos libros en descuadre: «Salud y Hogar» −1 y «Nuestros Hijos» −3.
MiStockEnMemoria _dosEnDescuadre() => repo858(
  descuadre: true,
  productos: [
    productoDeStock('p-1', 'Salud y Hogar', -1, esBonificable: true, delServidor: 0),
    productoDeStock(
      'p-2',
      'Nuestros Hijos',
      -3,
      esBonificable: true,
      delServidor: 2,
      entregadoSinSubir: 5,
    ),
    productoDeStock('p-3', 'El Deseado de Todas las Gentes', 4),
  ],
);

/// Un stock cuyo listado de libros ajustables tarda en llegar (Mi stock ya se leyó).
class _AjustablesLentos extends MiStockEnMemoria {
  _AjustablesLentos({super.productos});

  final llegan = Completer<void>();

  @override
  Stream<List<ProductoEnMiStock>> observarAjustables(String colportorId) async* {
    await llegan.future;
    yield* super.observarAjustables(colportorId);
  }
}

void main() {
  group('Matriz: del aviso al ajuste con el libro elegido, sin desbordes', () {
    for (final t in _tamanos) {
      for (final escala in [1.0, 2.0]) {
        testWidgets('40C·04 → 40D·01 · ${t.nombre} · ${escala}x', (tester) async {
          await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: 'el aviso al abrir');
          await capturar858(tester, '859_aviso_${t.nombre}_${escala}x');

          await tocarEnStock(tester, find.text('Ajustar stock'));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: 'el ajuste con el libro elegido');
          expect(paginaAjustar, findsOneWidget);
          expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
          expect(find.text('Elegir libro'), findsNothing);
          expect(find.text('Tenés −3'), findsWidgets);
          await capturar858(tester, '859_ajustar_${t.nombre}_${escala}x');

          await recorrerHastaElFinal858(tester);
          expect(tester.takeException(), isNull, reason: 'al recorrer el ajuste hasta el final');
        });

        testWidgets('con el ajuste armado (entran 5, «Conteo») · ${t.nombre} · ${escala}x', (
          tester,
        ) async {
          await _desdeElAviso(tester, tamano: t.tamano, escala: escala);
          await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          expect(find.text('2'), findsWidgets);
          await capturar858(tester, '859_armado_${t.nombre}_${escala}x');
          await recorrerHastaElFinal858(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Lo que dice el issue y el canvas', () {
    testWidgets(
      '40C·04 → 40D·01: llega con «Nuestros Hijos» elegido y «Tenés −3», sin pedir el libro',
      (tester) async {
        await _desdeElAviso(tester);
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(find.text('Tenés −3'), findsWidgets);
        // La nota del botón pide lo que falta (cuántos), no el libro.
        expect(find.text('Elegí el libro para seguir.'), findsNothing);
        expect(find.text('Poné cuántos entran o salen.'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNull);
        // «Te queda» ya dibuja el punto de partida: −3.
        expect((await _valorTeQueda(tester)), '−3');
      },
    );

    testWidgets('«Entran 5» por «Conteo»: te queda 2, se guarda y el aviso dice cómo quedó', (
      tester,
    ) async {
      final a = await _desdeElAviso(tester);
      await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
      expect((await _valorTeQueda(tester)), '2');
      expect(elBotonDeStock(tester).onPressed, isNotNull);
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 20);

      expect(paginaAjustar, findsNothing);
      expect(paginaMiStock, findsOneWidget);
      expect(find.text('Ajuste guardado. Nuestros Hijos quedó en 2.'), findsOneWidget);
      expect(a.repo.ajustes, hasLength(1));
      final ajuste = a.repo.ajustes.single;
      expect(ajuste.productoId, 'p-2');
      expect(ajuste.cantidad, 5);
      expect(ajuste.conSigno, 5);
      // Ya no hay descuadre: el aviso se va.
      expect(_aviso, findsNothing);
    });

    testWidgets(
      '«Salen» desde un libro en descuadre: no deja guardar y el aviso no se contradice',
      (tester) async {
        await _desdeElAviso(tester);
        await armarAjuste(tester, cantidad: 1, motivo: 'Conteo', salen: true);
        expect(elBotonDeStock(tester).onPressed, isNull);
        final excede = find.byKey(const Key('ajustar_excede'));
        expect(excede, findsOneWidget);
        // Dice cuánto tiene (con signo) y qué hacer.
        expect(find.textContaining('Tenés −3: no pueden salir 1.'), findsOneWidget);
        expect(find.textContaining('Si contaste y tenés menos'), findsOneWidget);
      },
    );

    testWidgets('«Ajustar» de arriba, con un solo libro en descuadre, sigue sin libro elegido', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·04');
      await tocarEnStock(tester, find.text('Ajustar'));
      expect(paginaAjustar, findsOneWidget);
      expect(find.text('Elegir libro'), findsOneWidget);
      expect(find.text('Elegí el libro para seguir.'), findsOneWidget);
    });

    testWidgets('«Ajustar este libro» del historial sigue llegando con el libro (40D·01)', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·08');
      await tocarEnStock(tester, find.text('Ajustar este libro'));
      expect(paginaAjustar, findsOneWidget);
      expect(_enLaTarjeta('Salud y Hogar'), findsOneWidget);
    });

    testWidgets('40C·05: sin stock cargado, «Cargar mi stock» sigue sin libro elegido', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·05');
      await tocarEnStock(tester, botonPrincipalDeStock);
      expect(paginaAjustar, findsOneWidget);
      expect(find.text('Elegir libro'), findsOneWidget);
    });
  });

  group('Varios libros en descuadre', () {
    testWidgets('el aviso habla de todos y «Ajustar stock» deja elegir cuál', (tester) async {
      await montarEstado858(tester, '40C·04', repo: _dosEnDescuadre());
      expect(find.textContaining('Tenés 2 productos con el stock en rojo'), findsOneWidget);
      await tocarEnStock(tester, find.text('Ajustar stock'));
      expect(paginaAjustar, findsOneWidget);
      expect(find.text('Elegir libro'), findsOneWidget);
      await tocarEnStock(tester, tarjetaDelLibro);
      expect(find.text('¿Qué libro ajustás?'), findsOneWidget);
      expect(find.text('Tenés −3'), findsWidgets);
      expect(find.text('Tenés −1'), findsWidgets);
    });

    testWidgets(
      'corregir uno por uno: tras el primero el aviso pasa a hablar de un solo libro y lo trae elegido',
      (tester) async {
        final a = await montarEstado858(tester, '40C·04', repo: _dosEnDescuadre());
        await tocarEnStock(tester, find.text('Ajustar stock'));
        await armarAjuste(tester, libro: 'Salud y Hogar', cantidad: 1, motivo: 'Conteo');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);
        await asentarAgendar(tester, 20);
        expect(find.text('Ajuste guardado. Salud y Hogar quedó en 0.'), findsOneWidget);

        // Queda uno solo en descuadre: el aviso nombra a «Nuestros Hijos» y trae su libro.
        expect(
          find.textContaining('Nuestros Hijos: tu stock registrado era 2 y entregaste 5'),
          findsOneWidget,
        );
        await tocarEnStock(tester, find.text('Ajustar stock'));
        expect(paginaAjustar, findsOneWidget);
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(a.repo.ajustes, hasLength(1));
      },
    );

    testWidgets(
      'mientras el ajuste está abierto, el segundo libro entra en descuadre: no cambia el libro elegido',
      (tester) async {
        final a = await _desdeElAviso(tester);
        a.repo.cambiar(() {
          a.repo.productos = [
            for (final p in a.repo.productos)
              if (p.id == 'p-1') productoDeStock('p-1', 'Salud y Hogar', -2) else p,
          ];
        });
        await tester.pump(const Duration(milliseconds: 300));
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Casos límite del guardado desde el aviso', () {
    testWidgets(
      'falla a mitad de guardar: el libro y lo escrito quedan, el botón vuelve a «Reintentar»',
      (tester) async {
        final a = await _desdeElAviso(tester);
        await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
        a.repo.falloAlAjustar = const FailureAjusteDeStockNoGuardado(causa: 'qa');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);
        await asentarAgendar(tester, 20);

        expect(paginaAjustar, findsOneWidget);
        expect(find.byKey(const Key('ajustar_error')), findsOneWidget);
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(find.text('Tenés −3'), findsWidgets);
        expect((await _valorTeQueda(tester)), '2');
        expect(find.text('Reintentar'), findsOneWidget);
        expect(elBotonDeStock(tester).onPressed, isNotNull);

        // Vuelve la señal: reintenta con el mismo ajuste y se guarda una sola vez.
        a.repo.falloAlAjustar = null;
        await tocarEnStock(tester, botonPrincipalDeStock);
        await asentarAgendar(tester, 20);
        expect(paginaAjustar, findsNothing);
        expect(a.repo.ajustes, hasLength(1));
        expect(find.text('Ajuste guardado. Nuestros Hijos quedó en 2.'), findsOneWidget);
      },
    );

    testWidgets('un guardado en vuelo: el segundo toque no guarda dos veces ni deja salir', (
      tester,
    ) async {
      final a = await _desdeElAviso(tester);
      await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
      a.repo.ajusteDemorado = Completer<void>();
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Guardando…'), findsOneWidget);
      await tester.tap(botonPrincipalDeStock, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(paginaAjustar, findsOneWidget, reason: 'con el guardado en vuelo no sale');
      expect(a.repo.intentos, 1);

      a.repo.ajusteDemorado!.complete();
      await asentarAgendar(tester, 20);
      expect(paginaAjustar, findsNothing);
      expect(a.repo.ajustes, hasLength(1));
    });

    testWidgets(
      'corregir en dos veces: tras «+1» el aviso sigue y vuelve a traer el libro con «Tenés −2»',
      (tester) async {
        await _desdeElAviso(tester);
        await armarAjuste(tester, cantidad: 1, motivo: 'Conteo');
        await tocarEnStock(tester, botonPrincipalDeStock);
        await tocarEnStock(tester, confirmarSi);
        await asentarAgendar(tester, 20);
        expect(find.text('Ajuste guardado. Nuestros Hijos quedó en −2.'), findsOneWidget);
        expect(_aviso, findsOneWidget, reason: 'sigue en negativo');

        await tocarEnStock(tester, find.text('Ajustar stock'));
        expect(paginaAjustar, findsOneWidget);
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(find.text('Tenés −2'), findsWidgets);
      },
    );

    testWidgets('salir sin guardar pregunta si descarta lo escrito y deja el aviso como estaba', (
      tester,
    ) async {
      await _desdeElAviso(tester);
      await armarAjuste(tester, cantidad: 2, motivo: 'Conteo');
      await tester.binding.handlePopRoute();
      await asentarAgendar(tester);
      expect(find.text('¿Descartar lo que escribiste?'), findsOneWidget);
      expect(paginaAjustar, findsOneWidget);
    });

    testWidgets(
      'sin escribir nada, el «atrás» del sistema vuelve a «Mi stock» con el aviso y sin avisos nuevos',
      (tester) async {
        await _desdeElAviso(tester);
        await tester.binding.handlePopRoute();
        await asentarAgendar(tester);
        expect(paginaAjustar, findsNothing);
        expect(paginaMiStock, findsOneWidget);
        expect(_aviso, findsOneWidget);
        expect(find.textContaining('Ajuste guardado'), findsNothing);
      },
    );

    testWidgets(
      'el ajuste de otro libro desde la hoja: se puede cambiar el libro elegido por el aviso',
      (tester) async {
        await _desdeElAviso(tester);
        await armarAjuste(tester, libro: 'Salud y Hogar', cantidad: 1, motivo: 'Conteo');
        expect(_enLaTarjeta('Salud y Hogar'), findsOneWidget);
        expect(find.text('Tenés 6'), findsWidgets);
        expect((await _valorTeQueda(tester)), '7');
      },
    );

    testWidgets('sin conexión: llega con el libro elegido y avisa que sube solo cuando vuelva', (
      tester,
    ) async {
      final a = await montarMiStock(
        tester,
        repo: repo858(descuadre: true),
        sinConexion: true,
        abrir: 'mi stock',
      );
      expect(find.textContaining('Sin conexión'), findsWidgets);
      await tocarEnStock(tester, find.text('Ajustar stock'));
      expect(find.byKey(const Key('ajustar_sin_conexion')), findsOneWidget);
      expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
      await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
      await tocarEnStock(tester, botonPrincipalDeStock);
      await tocarEnStock(tester, confirmarSi);
      await asentarAgendar(tester, 20);
      expect(a.repo.ajustes, hasLength(1));
      expect(find.text('Ajuste guardado. Nuestros Hijos quedó en 2.'), findsOneWidget);
    });
  });

  group('Datos límite', () {
    testWidgets(
      'un libro de otra pestaña (revista) en descuadre: el aviso y el ajuste lo traen igual',
      (tester) async {
        final repo = repo858(
          productos: [
            productoDeStock('p-1', 'Salud y Hogar', 6),
            productoDeStock(
              'r-1',
              'Revista Señales',
              -2,
              categoria: CategoriaDelStock.revistas,
              delServidor: 3,
              entregadoSinSubir: 5,
            ),
          ],
        );
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');
        expect(find.textContaining('Revista Señales: tu stock registrado era 3'), findsOneWidget);
        await tocarEnStock(tester, find.text('Ajustar stock'));
        expect(_enLaTarjeta('Revista Señales'), findsOneWidget);
        expect(find.text('Tenés −2'), findsWidgets);
      },
    );

    testWidgets('un libro misionero en descuadre lo trae elegido con su rótulo', (tester) async {
      final repo = repo858(
        productos: [
          productoDeStock('p-1', 'Salud y Hogar', 6),
          productoDeStock(
            'm-1',
            'La Gran Esperanza',
            -1,
            categoria: CategoriaDelStock.misioneros,
            delServidor: 0,
            entregadoSinSubir: 1,
          ),
        ],
      );
      await montarMiStock(tester, repo: repo, abrir: 'mi stock');
      await tocarEnStock(tester, find.text('Ajustar stock'));
      expect(_enLaTarjeta('La Gran Esperanza'), findsOneWidget);
    });

    for (final t in _tamanos) {
      for (final escala in [1.0, 2.0]) {
        testWidgets('nombre de libro muy largo y descuadre grande · ${t.nombre} · ${escala}x', (
          tester,
        ) async {
          const largo =
              'Los Grandes Acontecimientos de los Últimos Días y la Esperanza de la Humanidad · Edición Ilustrada';
          final repo = repo858(
            productos: [
              productoDeStock('p-1', 'Salud y Hogar', 6),
              productoDeStock('p-2', largo, -12345, delServidor: 2, entregadoSinSubir: 12347),
            ],
          );
          await montarEstado858(tester, '40C·04', tamano: t.tamano, escala: escala, repo: repo);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: 'el aviso');
          await tocarEnStock(tester, find.text('Ajustar stock'));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: 'el ajuste');
          expect(_enLaTarjeta(largo), findsOneWidget);
          await capturar858(tester, '859_largo_${t.nombre}_${escala}x');
          await recorrerHastaElFinal858(tester);
          expect(tester.takeException(), isNull, reason: 'al final');
        });
      }
    }

    testWidgets(
      'el libro deja de estar entre los ajustables con el ajuste abierto: pide elegirlo y no se traba',
      (tester) async {
        final a = await _desdeElAviso(tester);
        a.repo.ajustables = [productoDeStock('p-9', 'Otro', 1)];
        a.repo.cambiar(() {});
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Elegir libro'), findsOneWidget);
        await tocarEnStock(tester, tarjetaDelLibro);
        expect(find.text('¿Qué libro ajustás?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Mientras llega la lista de libros ajustables', () {
    testWidgets(
      'el libro elegido no se pierde: la tarjeta se completa cuando llega y nada se traba',
      (tester) async {
        final repo = _AjustablesLentos(productos: repo858(descuadre: true).productos);
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');
        await tocarEnStock(tester, find.text('Ajustar stock'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(paginaAjustar, findsOneWidget);
        await capturar858(tester, '859_lista_lenta');
        expect(tester.takeException(), isNull);

        repo.llegan.complete();
        await asentarAgendar(tester, 10);
        expect(_enLaTarjeta('Nuestros Hijos'), findsOneWidget);
        expect(find.text('Poné cuántos entran o salen.'), findsOneWidget);
      },
    );

    // skip: QA #859 H1 — con el libro ya elegido desde el aviso, mientras llega la lista la tarjeta dice «Elegir libro»
    // y la nota «Elegí el libro para seguir.» (un parpadeo que contradice lo que se tocó). Corre con QA_HALLAZGOS=true.
    testWidgets(
      'QA #859 H1 · mientras tanto no dice «Elegir libro» ni «Elegí el libro para seguir» con el libro ya decidido',
      (tester) async {
        final repo = _AjustablesLentos(productos: repo858(descuadre: true).productos);
        await montarMiStock(tester, repo: repo, abrir: 'mi stock');
        await tocarEnStock(tester, find.text('Ajustar stock'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Elegir libro'), findsNothing);
        expect(find.text('Elegí el libro para seguir.'), findsNothing);
      },
      skip: !conHallazgos858,
    );
  });

  group('Lector de pantalla', () {
    testWidgets('el aviso de descuadre se anuncia y su acción «Ajustar stock» se puede activar', (
      tester,
    ) async {
      await montarEstado858(tester, '40C·04', tamano: telefonoGrande858);
      final handle = tester.ensureSemantics();
      final acciones = find.bySemanticsLabel('Ajustar stock');
      expect(acciones, findsWidgets);
      expect(
        tester.semantics.find(acciones.first),
        isSemantics(hasTapAction: true),
        reason: 'la acción del aviso se activa con el lector',
      );
      handle.dispose();
    });

    testWidgets('la tarjeta del libro elegido se anuncia con su nombre y cuánto tiene', (
      tester,
    ) async {
      await _desdeElAviso(tester, tamano: telefonoGrande858);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp(r'Nuestros Hijos')), findsWidgets);
      expect(find.bySemanticsLabel('Te queda: −3'), findsOneWidget);
      handle.dispose();
    });
  });

  group('Privacidad', () {
    testWidgets('el flujo no imprime nada (sin nombres ni datos en consola)', (tester) async {
      final lineas = <String>[];
      await runZoned(
        () async {
          await _desdeElAviso(tester);
          await armarAjuste(tester, cantidad: 5, motivo: 'Conteo');
          await tocarEnStock(tester, botonPrincipalDeStock);
          await tocarEnStock(tester, confirmarSi);
          await asentarAgendar(tester, 20);
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, linea) => lineas.add(linea),
        ),
      );
      expect(lineas.where((l) => l.contains('Nuestros Hijos')), isEmpty);
    });
  });
}
