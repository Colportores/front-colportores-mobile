// #852 (16A·05 «Cerrar sesión» sin conexión): el login con el aviso a distintos tamaños y con el texto
// ampliado al 200 %, en claro y en oscuro, con la letra real (por eso va en su propio archivo). Nada
// se desborda ni se corta, ninguna palabra se parte y el aviso entra completo en pantalla. Capturas
// con `--dart-define=QA_CAPTURAS=true` en `.dart_tool/qa_capturas/852_*` (fuera de git).
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/cerrar_sesion_sin_conexion_852_arnes.dart';

const _matriz = <(String, Size, double)>[
  ('320x568', Size(320, 568), 2),
  ('360x640', Size(360, 640), 1),
  ('360x640', Size(360, 640), 2),
  ('412x915', Size(412, 915), 1),
  ('412x915', Size(412, 915), 2),
];

void main() {
  for (final oscuro in [false, true]) {
    for (final (nombre, tamano, escala) in _matriz) {
      final tema = oscuro ? 'oscuro' : 'claro';
      testWidgets(
        'tema $tema $nombre x$escala: el aviso de 16A·05 se lee completo, sin desbordes',
        (tester) async {
          final m = await montar852(tester, tamano: tamano, escala: escala, oscuro: oscuro);

          await cerrarSinSenal852(tester, m);

          expect(login852, findsOneWidget);
          expect(aviso852, findsOneWidget);
          sinFallos852(tester);
          sinPalabrasPartidas791(tester);
          // El aviso arriba de todo, completo y dentro de la pantalla.
          final caja = tester.getRect(aviso852);
          expect(caja.left, greaterThanOrEqualTo(0));
          expect(caja.right, lessThanOrEqualTo(tamano.width));
          expect(caja.top, greaterThanOrEqualTo(0));
          final texto = find.descendant(of: aviso852, matching: find.text(avisoSinConexion852));
          expect(texto, findsOneWidget);
          final parrafo = tester.renderObject<RenderParagraph>(texto);
          expect(parrafo.didExceedMaxLines, isFalse);
          expect(
            tester.getRect(texto).bottom,
            lessThanOrEqualTo(caja.bottom),
            reason: 'el texto cabe dentro del aviso',
          );
          await capturar852(tester, 'login_${tema}_${nombre}_x$escala');
        },
      );
    }
  }
}
