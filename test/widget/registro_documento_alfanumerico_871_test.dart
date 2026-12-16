// El documento de la ficha acepta letras y dígitos (#871, seguimiento de backend-supabase#371):
// de 5 a 20 caracteres, sin espacios, puntos ni guiones y en mayúsculas. Cubre el campo «CÉDULA»
// del artboard «1a · Registro» de `disenio-vistas/mobile/Login Colportor.dc.html`.
import 'dart:async';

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
}) async {
  fijarPantalla(tester, tamano);
  final remoto = RemotoQueFalla();
  await montarAcceso(tester, home: const LoginPage(), remoto: remoto, escala: escala);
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
  group('Registro — el documento acepta letras y dígitos (#871)', () {
    testWidgets(
      'dado el campo, cuando se mira, entonces el teclado es de texto y pide mayúsculas',
      (tester) async {
        await _abrirRegistro(tester);

        final campo = tester.widget<TextField>(find.byKey(_cedula));
        expect(campo.keyboardType, TextInputType.text);
        expect(campo.textCapitalization, TextCapitalization.characters);
      },
    );

    for (final (escrito, enviado) in [
      ('a9999999', 'A9999999'),
      ('AA 999.99', 'AA99999'),
      ('4.812.309-2', '48123092'),
      ('12345', '12345'),
      ('12345678901234567890', '12345678901234567890'),
    ]) {
      testWidgets('dado «$escrito», cuando se envía, entonces el servidor recibe «$enviado»', (
        tester,
      ) async {
        final remoto = await _abrirRegistro(tester);

        await _completar(tester, escrito);
        await _enviar(tester);

        expect(find.text(_aviso), findsNothing);
        expect(remoto.llamadasRegistrar, 1);
        expect(remoto.ultimaCedulaRegistrada, enviado);
      });
    }

    for (final invalido in ['1234', 'AB-1', '123456789012345678901', 'ABC12345!', 'ÑANDÚ123']) {
      testWidgets('dado «$invalido», cuando se envía, entonces dice qué hacer y no se envía', (
        tester,
      ) async {
        final remoto = await _abrirRegistro(tester);

        await _completar(tester, invalido);
        await _enviar(tester);

        expect(find.text(_aviso), findsOneWidget);
        expect(remoto.llamadasRegistrar, 0);
      });
    }

    testWidgets('dado el aviso, cuando se corrige el documento y se reenvía, entonces se registra '
        'y lo escrito no se pierde', (tester) async {
      final remoto = await _abrirRegistro(tester);
      await _completar(tester, 'AB-1');
      await _enviar(tester);
      expect(find.text(_aviso), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byKey(const Key('registro_email'))).controller!.text,
        'lucia.silva@correo.com',
      );

      await _escribir(tester, 'registro_cedula', 'ab12345');
      await _enviar(tester);

      expect(remoto.llamadasRegistrar, 1);
      expect(remoto.ultimaCedulaRegistrada, 'AB12345');
    });

    testWidgets('dado un documento con letras, cuando se toca dos veces «Continuar» con el envío '
        'en vuelo, entonces se registra una sola vez', (tester) async {
      final remoto = await _abrirRegistro(tester);
      remoto.demora = Completer<void>();
      await _completar(tester, 'a9999999');

      await _tocar(tester, _continuar);
      await tester.tap(find.byKey(_continuar), warnIfMissed: false);
      await tester.pump();

      expect(remoto.llamadasRegistrar, 1);
      remoto.demora!.complete();
      await tester.pumpAndSettle();
      expect(remoto.llamadasRegistrar, 1);
      expect(remoto.ultimaCedulaRegistrada, 'A9999999');
    });

    testWidgets('dado un documento con letras, cuando falla el servidor a mitad, entonces el botón '
        'vuelve a habilitarse y el reintento manda el mismo documento', (tester) async {
      final remoto = await _abrirRegistro(tester);
      remoto.demora = Completer<void>();
      remoto.falla = const SinConexionException();
      await _completar(tester, 'aa 99999');
      await _tocar(tester, _continuar);

      remoto.demora!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(_continuar)).onPressed, isNotNull);
      expect(find.byKey(_errorGeneral), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(_cedula)).controller!.text, 'aa 99999');

      remoto.falla = null;
      remoto.demora = null;
      await _escribir(tester, 'registro_password', 'Secreto123');
      await _enviar(tester);

      expect(remoto.llamadasRegistrar, 2);
      expect(remoto.ultimaCedulaRegistrada, 'AA99999');
    });
  });
}
