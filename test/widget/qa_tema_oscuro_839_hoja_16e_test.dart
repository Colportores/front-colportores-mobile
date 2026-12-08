// La hoja de «otra cuenta de Drive» (16E) en modo oscuro y claro (#839, casilla de la P3 de QA #847):
// la tarjeta de las dos cuentas y el fondo de la hoja se ven con los colores del tema (en claro, el
// blanco de siempre; en oscuro, la tarjeta oscura) y todo texto e ícono de la hoja contrasta con su
// fondo. A diferencia de `qa_tema_oscuro_839_test`, acá se mide el contraste dentro de la hoja.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_tema_oscuro_839_auditoria.dart';
import '../helpers/qa_vista16_550_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

const _tarjetaClara = 0xFFFFFF;
const _tarjetaOscura = 0x17263B;

int _rgb(Captura839 c, Offset p) => c.rgb(p.dx.round(), p.dy.round());

void main() {
  setUpAll(cargarFuentes839QA);

  const hojas = [
    Estado550.hoja01,
    Estado550.hoja02,
    Estado550.hoja04,
    Estado550.hojaError,
    Estado550.hojaCorreoLargo,
  ];

  for (final e in hojas) {
    for (final oscuro in [false, true]) {
      final modo = oscuro ? 'oscuro' : 'claro';
      testWidgets(
        'dada la hoja de 16E · ${e.rotulo}, cuando el teléfono está en modo $modo, entonces la tarjeta '
        'de las cuentas y la hoja usan el color de la tarjeta del tema y el texto contrasta',
        (tester) async {
          if (oscuro) {
            usarTemaOscuroEnElTest();
            telefonoEnModoOscuro(tester);
          }
          await armarEstado550(tester, e);
          await tester.pump(const Duration(milliseconds: 500));
          final captura = await tomarCaptura839(tester, guardarComo: '16E_${e.name}_$modo');

          // La hoja: el fondo a la izquierda del rótulo de la primera fila de cuentas.
          final hoja = tester.getRect(find.byType(BottomSheet));
          final esperado = oscuro ? _tarjetaOscura : _tarjetaClara;
          expect(
            _rgb(captura, Offset(hoja.left + 4, hoja.top + 60)),
            esperado,
            reason: 'fondo de la hoja en $modo',
          );
          // La tarjeta con las dos cuentas (`_FilasDeCuentas`), si el estado la muestra.
          final tarjeta = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).borderRadius == BorderRadius.circular(14) &&
                  (w.decoration as BoxDecoration).border != null,
            ),
          );
          if (tarjeta.evaluate().isNotEmpty) {
            final caja = tester.getRect(tarjeta.first);
            expect(
              _rgb(captura, Offset(caja.left + 8, caja.top + 3)),
              esperado,
              reason: 'fondo de la tarjeta de cuentas en $modo',
            );
          }

          final res = auditar839(tester, captura);
          if (oscuro) {
            expect(res.limpia, isTrue, reason: res.toString());
          } else {
            // En claro solo se pide la guía de contraste de siempre (el auditor es de la paleta oscura).
            expect(res.contrastes, isEmpty, reason: res.toString());
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
