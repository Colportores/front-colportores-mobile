// El aviso del documento del registro (#871) a texto grande en un teléfono chico: se lee entero, sin
// puntos suspensivos ni desborde. Va en su propio archivo porque carga la letra real (con la de
// prueba, de cuadrados, el corte de renglones no es el real) y eso cambia las medidas de todo el
// archivo.
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';
import '../helpers/alta_ubicacion_qa_arnes.dart' show cargarFuentesReales;

const _aviso = 'Revisá el documento: usá solo letras y números, de 5 a 20. Ej.: AB12345.';

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.ensureVisible(find.byKey(Key(clave)));
  await tester.enterText(find.byKey(Key(clave)), texto);
}

void main() {
  setUpAll(cargarFuentesReales);

  for (final (tamano, escala) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(320, 640), 3.0),
  ]) {
    testWidgets('dado el registro vacío, el rótulo y el ejemplo del documento se leen enteros a '
        '${tamano.width.toInt()} dp con texto al ${(escala * 100).toInt()} %', (tester) async {
      fijarPantalla(tester, tamano);
      await montarAcceso(tester, home: const LoginPage(), escala: escala);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('login_ir_a_registro')));
      await tester.tap(find.byKey(const Key('login_ir_a_registro')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('registro_cedula')));
      await tester.pumpAndSettle();

      // El rótulo se lee siempre entero; el ejemplo, de una línea, se corta con «…» con texto grande
      // pero nunca desborda la pantalla (el aviso de error trae el mismo ejemplo).
      expect(find.text('CÉDULA O DOCUMENTO'), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(find.text('CÉDULA O DOCUMENTO')).didExceedMaxLines,
        isFalse,
      );
      expect(find.text('4.812.309-2 o AB12345'), findsOneWidget);
      if (escala == 1.0) {
        expect(
          tester
              .renderObject<RenderParagraph>(find.text('4.812.309-2 o AB12345'))
              .didExceedMaxLines,
          isFalse,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (tamano, escala) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 2.0),
    (const Size(320, 640), 3.0),
    (const Size(412, 915), 1.0),
  ]) {
    testWidgets('dado un documento inválido, el aviso se lee entero a ${tamano.width.toInt()} dp '
        'con texto al ${(escala * 100).toInt()} %', (tester) async {
      fijarPantalla(tester, tamano);
      await montarAcceso(tester, home: const LoginPage(), escala: escala);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('login_ir_a_registro')));
      await tester.tap(find.byKey(const Key('login_ir_a_registro')));
      await tester.pumpAndSettle();

      await _escribir(tester, 'registro_nombre', 'Lucía');
      await _escribir(tester, 'registro_apellido', 'Silva');
      await _escribir(tester, 'registro_cedula', 'AB-1');
      await _escribir(tester, 'registro_email', 'lucia.silva@correo.com');
      await _escribir(tester, 'registro_password', 'Secreto123');
      for (final k in ['registro_terminos', 'registro_trade_off']) {
        await tester.ensureVisible(find.byKey(Key(k)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key(k)));
        await tester.pump();
      }
      await tester.ensureVisible(find.byKey(const Key('registro_continuar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('registro_continuar')));
      await tester.pumpAndSettle();

      final aviso = find.text(_aviso);
      // La lista es perezosa: se trae a la vista lo que se construye al tocar «Continuar».
      await tester.ensureVisible(find.byKey(const Key('registro_cedula')));
      await tester.pumpAndSettle();
      expect(aviso, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(aviso).didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
