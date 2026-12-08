// QA del delta de #728 (decisión del 07/12, P1 opción b): «Alquiler · retiró Marta Pérez» en la fila de
// «Mis tickets» (38B·01) y «Retiró Marta Pérez · se acreditó al alquiler» en los pagos de «Mi alquiler»
// (38C·03), pintados de verdad a 360×640 y 412×915 con el texto al 100 y al 200 %, con las guías de
// toque y de rótulo, sin overflow ni texto cortado. Con `--dart-define=QA_CAPTURAS=true` guarda capturas.
import 'package:colportores_mobile/features/tickets/domain/entities/item_del_historial.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/alquiler_arnes.dart';
import '../../helpers/qa_vista38_validado_por_728_arnes.dart';

const _largo = 'María de los Ángeles Fernández de Santa Cruz y Rodríguez de la Vega Inchausti';

Finder _texto(String t) => find.text(t, findRichText: true);

void _sinTextoCortado(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    expect(p.didExceedMaxLines, isFalse, reason: 'texto cortado: ${p.text.toPlainText()}');
  }
}

Future<void> _lista(WidgetTester tester, String? nombre, Size tamano, double escala) async {
  await cargarFuentes443(tester);
  final repo = HistorialControlable(
    inicial: historialCon([
      itemValidadoConNombre(nombre),
      itemDePrueba('d2', fecha: DateTime.utc(2026, 10, 8, 15), estado: EstadoDelItem.validado),
    ]),
  );
  await montarHistorial(tester, repo, tamano: tamano, escala: escala);
}

ItemDelHistorial itemValidadoConNombre(String? nombre) {
  final base = itemValidado728(Validado728.retiro);
  return itemDePrueba(
    'v1',
    fecha: base.fecha,
    pesos: 6000,
    lugar: LugarDelTicket.retiro,
    concepto: base.concepto,
    estado: EstadoDelItem.validado,
    autorizacion: null,
    tarjeta: null,
    validadoEn: base.validadoEn,
    validadoPorNombre: nombre,
  );
}

Future<void> _alquiler(WidgetTester tester, String? nombre, Size tamano, double escala) async {
  await cargarFuentes443(tester);
  final repo = RepositorioDeAlquilerControlable(
    inicial: alquilerCon([
      campaniaCon(pagos: [pagoDe(6000, retiroNombre: nombre)]),
    ]),
  );
  await montarAlquiler(tester, repo, tamano: tamano, escala: escala);
  await tester.pumpAndSettle();
}

void main() {
  group('38B·01 · la fila del retiro en «Mis tickets»', () {
    testWidgets('el canvas: «Alquiler · retiró Marta Pérez» en la fila, entera', (tester) async {
      await _lista(tester, 'Marta Pérez', t412x915, 1);
      expect(
        find.descendant(of: fila('v1'), matching: _texto('Alquiler · retiró Marta Pérez')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin nombre: «Alquiler» solo (no se inventa)', (tester) async {
      await _lista(tester, null, t412x915, 1);
      expect(find.descendant(of: fila('v1'), matching: _texto('Alquiler')), findsOneWidget);
      expect(find.textContaining('retiró', findRichText: true), findsNothing);
    });

    for (final nombre in ['Marta Pérez', _largo, 'Ñ' * 48]) {
      for (final tamano in tamanos388) {
        for (final escala in escalas388) {
          final id = '${nombre.length}ch_${sufijo388(tamano, escala)}';
          testWidgets('fila y guías, sin overflow ni texto cortado: $id', (tester) async {
            final semantica = tester.ensureSemantics();
            await _lista(tester, nombre, tamano, escala);
            expect(tester.takeException(), isNull, reason: 'overflow en $id');
            _sinTextoCortado(tester);
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await capturar388(tester, '728_lista_$id');
            expect(
              find.bySemanticsLabel(RegExp('retiró ${RegExp.escape(nombre)}')),
              findsWidgets,
              reason: 'el lector dice quién retiró',
            );
            semantica.dispose();
          });
        }
      }
    }
  });

  group('38C·03 · los pagos de «Mi alquiler»', () {
    testWidgets('el canvas: «Retiró Marta Pérez» en la fila del retiro validado', (tester) async {
      await _alquiler(tester, 'Marta Pérez', t412x915, 1);
      expect(find.textContaining('Retiró Marta Pérez', findRichText: true), findsOneWidget);
    });

    testWidgets('sin nombre: «Se acreditó al alquiler» como antes', (tester) async {
      await _alquiler(tester, null, t412x915, 1);
      expect(_texto('Se acreditó al alquiler'), findsOneWidget);
      expect(find.textContaining('Retiró', findRichText: true), findsNothing);
    });

    for (final nombre in ['Marta Pérez', _largo, 'Ñ' * 48]) {
      for (final tamano in tamanos388) {
        for (final escala in escalas388) {
          final id = '${nombre.length}ch_${sufijo388(tamano, escala)}';
          testWidgets('pago y guías, sin overflow ni texto cortado: $id', (tester) async {
            final semantica = tester.ensureSemantics();
            await _alquiler(tester, nombre, tamano, escala);
            expect(tester.takeException(), isNull, reason: 'overflow en $id');
            _sinTextoCortado(tester);
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await capturar388(tester, '728_alquiler_$id');
            semantica.dispose();
          });
        }
      }
    }
  });
}
