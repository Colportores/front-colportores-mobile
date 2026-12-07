// QA de «Validado por» y «Retiró» (vista 38B·03, HU-COB-009, #728): el detalle con el nombre de quien
// validó, con el texto del canvas, a los dos teléfonos de la matriz × texto 1,0 y 2,0 con las guías de
// toque y de rótulo; el nombre contra la base real (Drift en memoria) con la lista de coordinadores que
// baja después; y que el nombre no sale en ningún log.
// Con `--dart-define=QA_CAPTURAS=true` guarda una captura de cada celda en `.dart_tool/qa_capturas/`.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/features/tickets/data/datasources/historial_de_tickets_drift.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/logger_mudo.dart';
import '../../helpers/qa_vista38_validado_por_728_arnes.dart';
import '../../helpers/tickets_falsos.dart';

Finder _texto(String t) => find.text(t, findRichText: true);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('38B·03 · el canvas, con su texto', () {
    testWidgets(
      'Dado que Ana abre el retiro del 15/10, entonces ve «Validado por Marta Pérez el 16/10. Se '
      'acreditó al alquiler.» y la fila «Retiró · Marta Pérez», con el título, el rótulo y la '
      'subleyenda del canvas',
      (tester) async {
        await llegarA728(tester, Validado728.retiro);

        expect(_texto('TICKET DEL 15/10'), findsOneWidget);
        expect(_texto(r'$ 6.000'), findsOneWidget);
        expect(_texto('Retiro por el coordinador · alquiler'), findsOneWidget);
        expect(
          _texto('Validado por Marta Pérez el 16/10. Se acreditó al alquiler.'),
          findsOneWidget,
        );
        expect(_texto('Fecha'), findsOneWidget);
        expect(_texto('15/10'), findsOneWidget);
        expect(_texto('Retiró'), findsOneWidget);
        expect(_texto('Marta Pérez'), findsOneWidget);
      },
    );

    testWidgets('el orden del canvas: aviso, «Fecha» y después «Retiró» (de arriba abajo)', (
      tester,
    ) async {
      await llegarA728(tester, Validado728.retiro);

      final aviso = tester.getTopLeft(find.byKey(const Key('ticket_aviso_validado'))).dy;
      final fecha = tester.getTopLeft(_texto('Fecha')).dy;
      final retiro = tester.getTopLeft(_texto('Retiró')).dy;
      expect(aviso, lessThan(fecha));
      expect(fecha, lessThan(retiro));
    });

    testWidgets('sin el nombre: «Validado el 16/10. Se acreditó al alquiler.» y sin «Retiró»', (
      tester,
    ) async {
      await llegarA728(tester, Validado728.sinNombre);

      expect(_texto('Validado el 16/10. Se acreditó al alquiler.'), findsOneWidget);
      expect(_texto('Retiró'), findsNothing);
      expect(find.textContaining('Validado por', findRichText: true), findsNothing);
    });

    testWidgets('el depósito del banco dice quién lo validó pero no tiene «Retiró»', (
      tester,
    ) async {
      await llegarA728(tester, Validado728.banco);

      expect(
        _texto('Validado por Marta Pérez el 09/10. Se acreditó a tu deuda con la casa editora.'),
        findsOneWidget,
      );
      expect(_texto('Retiró'), findsNothing);
    });
  });

  group('38B·03 · matriz de tamaños y de letra', () {
    for (final estado in Validado728.values) {
      for (final tamano in tamanos388) {
        for (final escala in escalas388) {
          final nombre = '728_${estado.name}_${sufijo388(tamano, escala)}';
          testWidgets('guías de toque y rótulo, sin overflow: $nombre', (tester) async {
            final semantica = tester.ensureSemantics();
            await llegarA728(tester, estado, tamano: tamano, escala: escala);
            expect(tester.takeException(), isNull, reason: 'overflow en $nombre');

            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await capturar388(tester, nombre);

            // El nombre entero está en el árbol (no se corta con «…» ni se pierde): el lector lo dice.
            if (estado == Validado728.retiro) {
              expect(find.bySemanticsLabel('Retiró: Marta Pérez'), findsOneWidget);
            }
            expect(tester.takeException(), isNull);
            semantica.dispose();
          });
        }
      }
    }
  });

  group('38B·03 · la fila «Retiró» no se pierde con letra grande', () {
    testWidgets('a 360×640 al 200 % se llega a «Retiró» con el scroll y sin quedar tapada', (
      tester,
    ) async {
      await llegarA728(tester, Validado728.retiro, escala: 2);
      await tester.scrollUntilVisible(
        _texto('Retiró'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      final pantalla = tester.view.physicalSize;
      final caja = tester.getRect(_texto('Retiró'));
      expect(caja.bottom, lessThanOrEqualTo(pantalla.height));
      expect(caja.top, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    });
  });

  group('38B·03 · con la base real (Drift) y la lista de coordinadores que baja', () {
    late AppDatabase db;

    Future<void> coordinador(String usuarioId, String nombre, String apellido) => db
        .into(db.campaniaCoordinadores)
        .insert(
          CampaniaCoordinadoresCompanion.insert(
            id: 'cc-$usuarioId',
            campaniaId: 'camp-1',
            usuarioId: usuarioId,
            nombre: nombre,
            apellido: apellido,
            createdAt: ahoraTicket,
            updatedAt: ahoraTicket,
          ),
        );

    Future<void> retiroValidado(String id, String? validadoPor) => db
        .into(db.depositos)
        .insert(
          DepositosCompanion.insert(
            id: id,
            monto: 600000,
            fecha: DateTime.utc(2026, 10, 15, 15),
            destino: 'RETIRO_COORDINADOR',
            concepto: 'ALQUILER',
            createdAt: ahoraTicket,
            updatedAt: ahoraTicket,
            campaniaId: const Value('camp-1'),
            validadoEn: Value(DateTime.utc(2026, 10, 16, 15)),
            validadoPor: Value(validadoPor),
            syncVersion: const Value(3),
          ),
        );

    Future<void> montar(WidgetTester tester) async {
      db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
      await montarConRepo728(tester, HistorialDeTicketsDrift(db));
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(db.close);
    }

    Future<void> abrirRetiro(WidgetTester tester) async {
      await abrirHistorial(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(fila('r1')) + const Offset(30, 30));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'el nombre aparece solo en el detalle ya abierto cuando baja la lista de coordinadores',
      (tester) async {
        await montar(tester);
        await tester.runAsync(() => retiroValidado('r1', 'u-marta'));

        await abrirRetiro(tester);
        expect(_texto('Validado el 16/10. Se acreditó al alquiler.'), findsOneWidget);
        expect(_texto('Retiró'), findsNothing);

        // Baja la sincronización con la lista de coordinadores de la campaña.
        await tester.runAsync(() async {
          await coordinador('u-marta', 'Marta', 'Pérez');
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
        await tester.pumpAndSettle();

        expect(
          _texto('Validado por Marta Pérez el 16/10. Se acreditó al alquiler.'),
          findsOneWidget,
        );
        expect(_texto('Retiró'), findsOneWidget);
        expect(_texto('Marta Pérez'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await cerrar(tester);
      },
    );

    testWidgets(
      'si el nombre cambia en la lista, el detalle muestra el nuevo (no queda el viejo)',
      (tester) async {
        await montar(tester);
        await tester.runAsync(() async {
          await coordinador('u-marta', 'Marta', 'Pérez');
          await retiroValidado('r1', 'u-marta');
        });
        await abrirRetiro(tester);
        expect(_texto('Marta Pérez'), findsOneWidget);

        await tester.runAsync(() async {
          await (db.update(db.campaniaCoordinadores)..where((c) => c.usuarioId.equals('u-marta')))
              .write(const CampaniaCoordinadoresCompanion(apellido: Value('Pérez Gómez')));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
        await tester.pumpAndSettle();

        expect(
          _texto('Validado por Marta Pérez Gómez el 16/10. Se acreditó al alquiler.'),
          findsOneWidget,
        );
        expect(_texto('Marta Pérez'), findsNothing);
        await cerrar(tester);
      },
    );

    testWidgets('el nombre no sale en ningún log ni en el toString del ítem', (tester) async {
      final lineas = <String>[];
      final anterior = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lineas.add(m ?? '');
      try {
        await montar(tester);
        await tester.runAsync(() async {
          await coordinador('u-marta', 'Marta', 'Pérez');
          await retiroValidado('r1', 'u-marta');
        });
        await abrirRetiro(tester);
        expect(_texto('Marta Pérez'), findsOneWidget);

        final item = (await tester.runAsync(
          () => HistorialDeTicketsDrift(db).leer(),
        ))!.items.single;
        expect(item.validadoPorNombre, 'Marta Pérez');
        expect(item.toString(), isNot(contains('Marta')));
        expect(item.toString(), isNot(contains('Pérez')));
        expect(lineas.join('\n'), isNot(contains('Marta')));
        await cerrar(tester);
      } finally {
        debugPrint = anterior;
      }
    });
  });
}
