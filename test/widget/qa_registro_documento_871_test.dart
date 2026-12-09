// QA de «el documento de la ficha acepta letras y dígitos» (#871, PR #873; seguimiento de
// backend-supabase#371): lo que no cubre `registro_documento_alfanumerico_871_test.dart`. Límites
// de largo, separadores raros (NBSP, tabulador), pegados largos, emoji,
// caracteres invisibles, foco y anuncio del aviso, guías de accesibilidad en claro y oscuro, falla
// del servidor con el documento escrito y el camino feliz.
//
// Los casos con `skip` documentan un hallazgo: el implementador saca la marca al arreglarlo.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';

const _continuar = Key('registro_continuar');
const _errorGeneral = Key('registro_error_general');
const _cedula = Key('registro_cedula');

const _aviso = 'Revisá el documento: usá solo letras y números, de 5 a 20. Ej.: AB12345.';

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.ensureVisible(find.byKey(Key(clave)));
  await tester.enterText(find.byKey(Key(clave)), texto);
}

Future<void> _tocar(WidgetTester tester, Key k) async {
  await tester.ensureVisible(find.byKey(k));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(k));
  await tester.pump();
}

Future<RemotoQueFalla> _abrirRegistro(
  WidgetTester tester, {
  double escala = 1,
  Size tamano = const Size(390, 844),
  ThemeData? tema,
}) async {
  fijarPantalla(tester, tamano);
  final remoto = RemotoQueFalla();
  await montarAcceso(tester, home: const LoginPage(), remoto: remoto, escala: escala, tema: tema);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('login_ir_a_registro')));
  await tester.tap(find.byKey(const Key('login_ir_a_registro')));
  await tester.pumpAndSettle();
  return remoto;
}

Future<void> _completar(WidgetTester tester, String documento) async {
  await _escribir(tester, 'registro_nombre', 'Lucía');
  await _escribir(tester, 'registro_apellido', 'Silva');
  await _escribir(tester, 'registro_cedula', documento);
  await _escribir(tester, 'registro_email', 'lucia.silva@correo.com');
  await _escribir(tester, 'registro_password', 'Secreto123');
  await _tocar(tester, const Key('registro_terminos'));
  await _tocar(tester, const Key('registro_trade_off'));
}

Future<void> _enviar(WidgetTester tester) async {
  await _tocar(tester, _continuar);
  await tester.pumpAndSettle();
}

void main() {
  group('QA #871 · largo y forma del documento', () {
    // Después de normalizar: 4 no, 5 sí, 20 sí, 21 no.
    for (final (escrito, enviado) in [
      ('AB123', 'AB123'),
      ('1.234.567.890.123.456.789-0', '12345678901234567890'),
      ('A-B 1.2 3', 'AB123'),
      ('ab 123 45', 'AB12345'), // espacio de no separación (copiado de la web o del chat)
      ('ab\t12345', 'AB12345'), // tabulador
      ('  ab12345  ', 'AB12345'),
    ]) {
      testWidgets('dado «${escrito.replaceAll('\t', '\\t')}», cuando se envía, entonces llega '
          '«$enviado»', (tester) async {
        final remoto = await _abrirRegistro(tester);

        await _completar(tester, escrito);
        await _enviar(tester);

        expect(find.text(_aviso), findsNothing);
        expect(remoto.llamadasRegistrar, 1);
        expect(remoto.ultimaCedulaRegistrada, enviado);
      });
    }

    for (final invalido in [
      'AB12', // 4 caracteres
      '1.2-3.4', // 4 después de normalizar
      '123456789012345678901', // 21
      '...---', // solo separadores
      'AB12345😀', // emoji
      'AB12345́', // acento combinante
      '１２３４５６７', // dígitos de ancho completo
      'AB_12345',
      'AB/12345',
      'AB12345;DROP TABLE',
      '<b>12345</b>',
      'ßß123', // la ß no sube a «SS» en Dart: sigue siendo una letra que el servidor no acepta
      'ﬁ12345', // ligadura
    ]) {
      testWidgets('dado «$invalido», cuando se envía, entonces dice qué hacer y no se manda', (
        tester,
      ) async {
        final remoto = await _abrirRegistro(tester);

        await _completar(tester, invalido);
        await _enviar(tester);

        expect(find.text(_aviso), findsOneWidget);
        expect(remoto.llamadasRegistrar, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('dado solo espacios, cuando se envía, entonces dice «Ingresá tu cédula» y no se '
        'manda', (tester) async {
      final remoto = await _abrirRegistro(tester);

      await _completar(tester, '     ');
      await _enviar(tester);

      expect(find.text('Ingresá tu cédula'), findsOneWidget);
      expect(find.text(_aviso), findsNothing);
      expect(remoto.llamadasRegistrar, 0);
    });

    testWidgets('dado un texto pegado de 20.000 caracteres, cuando se envía, entonces el aviso '
        'sale y la pantalla no se traba', (tester) async {
      final remoto = await _abrirRegistro(tester);

      await _completar(tester, 'A1' * 10000);
      await _enviar(tester);

      expect(find.text(_aviso), findsOneWidget);
      expect(remoto.llamadasRegistrar, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'dado «a9999999» y un servidor que lo rechaza con 400, cuando se envía, entonces el '
      'botón vuelve a habilitarse y no se pierde lo escrito',
      (tester) async {
        final remoto = await _abrirRegistro(tester);
        remoto.falla = const ServidorException(status: 400);
        await _completar(tester, 'a9999999');

        await _enviar(tester);

        expect(find.byKey(_errorGeneral), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byKey(_continuar)).onPressed, isNotNull);
        expect(tester.widget<TextField>(find.byKey(_cedula)).controller!.text, 'a9999999');
        expect(
          tester.widget<TextField>(find.byKey(const Key('registro_email'))).controller!.text,
          'lucia.silva@correo.com',
        );
      },
    );

    testWidgets('dado un servidor caído (500) con un documento con letras, cuando se envía, '
        'entonces ofrece «Reintentar» y el reintento manda el mismo documento', (tester) async {
      final remoto = await _abrirRegistro(tester);
      remoto.falla = const ServidorException(status: 503);
      await _completar(tester, 'aa 99999');

      await _enviar(tester);

      expect(find.text('Reintentar'), findsOneWidget);
      expect(
        find.text('Servicio temporalmente no disponible, reintentá en unos minutos'),
        findsOneWidget,
      );

      remoto.falla = null;
      await _tocar(tester, const Key('registro_error_general'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(remoto.llamadasRegistrar, 2);
      expect(remoto.ultimaCedulaRegistrada, 'AA99999');
    });

    testWidgets('dado un documento con letras válido, cuando se registra, entonces la cuenta se '
        'crea', (tester) async {
      await _abrirRegistro(tester);

      await _completar(tester, 'a9999999');
      await _enviar(tester);

      expect(find.text('Cuenta creada'), findsOneWidget);
    });
  });

  group('QA #871 · pegado desde el chat', () {
    testWidgets(
      'dado un documento pegado con un espacio de ancho cero en el medio, cuando se envía, '
      'entonces se acepta como el correo (que sí borra los caracteres invisibles)',
      (tester) async {
        final remoto = await _abrirRegistro(tester);

        await _completar(tester, 'AB12​345');
        await _enviar(tester);

        expect(find.text(_aviso), findsNothing);
        expect(remoto.ultimaCedulaRegistrada, 'AB12345');
      },
      // skip: QA #871: con un carácter invisible (U+200B, U+FEFF, marcas de dirección) el aviso dice
      // «usá solo letras y números» sobre un texto que se ve bien: no hay cómo saber qué corregir.
      skip: true,
    );
  });

  group('QA #871 · aviso del documento: foco y lector de pantalla', () {
    testWidgets('dado que solo el documento está mal, cuando se envía, entonces el foco va al '
        'campo y el aviso queda a la vista', (tester) async {
      await _abrirRegistro(tester);
      await _completar(tester, 'AB-1');

      await _enviar(tester);
      await tester.pumpAndSettle();

      final campo = tester.widget<TextField>(find.byKey(_cedula));
      expect(campo.focusNode!.hasFocus, isTrue);
      expect(find.text(_aviso), findsOneWidget);
      final aviso = tester.getRect(find.text(_aviso));
      expect(aviso.top, greaterThanOrEqualTo(0));
      expect(aviso.bottom, lessThanOrEqualTo(844));
    });

    testWidgets('dado el aviso, cuando lo lee el lector de pantalla, entonces es parte del campo '
        'o una región viva', (tester) async {
      final semantica = tester.ensureSemantics();
      await _abrirRegistro(tester);
      await _completar(tester, 'AB-1');
      await _enviar(tester);
      await tester.pumpAndSettle();

      final nodoCampo = tester.getSemantics(find.byKey(_cedula));
      final dentroDelCampo = nodoCampo.label.contains(_aviso) || nodoCampo.value.contains(_aviso);
      final regionViva = tester.getSemantics(find.text(_aviso));
      expect(
        dentroDelCampo || regionViva.label.contains(_aviso),
        isTrue,
        reason: 'el aviso debe estar en el árbol de semántica',
      );
      semantica.dispose();
    });

    testWidgets('dado el aviso, cuando se empieza a corregir, entonces la pantalla no se '
        'desborda', (tester) async {
      await _abrirRegistro(tester, tamano: const Size(360, 740), escala: 2.0);
      await _completar(tester, 'AB-1');
      await _enviar(tester);
      await _escribir(tester, 'registro_cedula', 'AB-12');

      expect(tester.takeException(), isNull);
    });
  });

  group('QA #871 · accesibilidad con el aviso a la vista', () {
    for (final (nombre, tema) in [('claro', temaClaro()), ('oscuro', temaOscuro())]) {
      testWidgets('dado el aviso del documento, en tema $nombre a 390x844, entonces cumple las '
          'guías de toque, etiqueta y contraste', (tester) async {
        await _abrirRegistro(tester, tema: tema);
        await _completar(tester, 'AB-1');
        await _enviar(tester);
        await tester.ensureVisible(find.byKey(_cedula));
        await tester.pumpAndSettle();

        expect(find.text(_aviso), findsOneWidget);
        await guiasDeAccesibilidad(tester);
      });
    }

    testWidgets('dado el documento con letras, cuando se navega con el teclado, entonces el '
        'foco pasa por el campo en orden', (tester) async {
      await _abrirRegistro(tester);
      await _escribir(tester, 'registro_apellido', 'Silva');
      final apellido = tester.widget<TextField>(find.byKey(const Key('registro_apellido')));
      expect(apellido.textInputAction, TextInputAction.next);
      final cedula = tester.widget<TextField>(find.byKey(_cedula));
      expect(cedula.textInputAction, TextInputAction.next);
      expect(cedula.keyboardType, TextInputType.text);
    });

    testWidgets(
      'dado el documento (un código, no una palabra), cuando se escribe con el teclado del '
      'teléfono, entonces no se autocorrige ni sugiere',
      (tester) async {
        await _abrirRegistro(tester);

        final campo = tester.widget<TextField>(find.byKey(_cedula));
        expect(campo.autocorrect, isFalse);
        expect(campo.enableSuggestions, isFalse);
      },
      // skip: QA #871: el campo del documento deja `autocorrect` y `enableSuggestions` en true; con
      // el teclado de texto el corrector puede cambiar «AB12345» o ensuciar el diccionario (no se
      // puede probar el teclado real en Docker).
      skip: true,
    );
  });
}
