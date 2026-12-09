// QA del documento del registro (#871, PR #873) con la letra real: el aviso y el campo en tres
// teléfonos, texto al 100 y 200 %, tema claro y oscuro, sin desborde ni puntos suspensivos, y la
// pantalla recorrible hasta el final. Con `--dart-define=QA_CAPTURAS=true` deja las capturas en
// `.dart_tool/qa_capturas/` (gitignored). Va aparte porque la letra real cambia las medidas de todo
// el archivo.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/acceso_qa_arnes.dart';
import '../helpers/alta_ubicacion_qa_arnes.dart' show cargarFuentesReales;

const _aviso = 'Revisá el documento: usá solo letras y números, de 5 a 20. Ej.: AB12345.';
const _conCapturas = bool.fromEnvironment('QA_CAPTURAS');

Future<void> _iconos() async {
  final raiz = Platform.environment['FLUTTER_ROOT'];
  if (raiz == null) return;
  final f = File('$raiz/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!f.existsSync()) return;
  final c = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  await c.load();
}

Future<void> _capturar(WidgetTester tester, String nombre) async {
  if (!_conCapturas) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 2);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/871_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.ensureVisible(find.byKey(Key(clave)));
  await tester.enterText(find.byKey(Key(clave)), texto);
}

Future<RemotoQueFalla> _abrir(
  WidgetTester tester,
  Size tamano,
  double escala,
  ThemeData tema,
) async {
  fijarPantalla(tester, tamano);
  final remoto = RemotoQueFalla();
  await montarAcceso(tester, home: const LoginPage(), remoto: remoto, escala: escala, tema: tema);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('login_ir_a_registro')));
  await tester.tap(find.byKey(const Key('login_ir_a_registro')));
  await tester.pumpAndSettle();
  return remoto;
}

Future<void> _llenar(WidgetTester tester, String doc) async {
  await _escribir(tester, 'registro_nombre', 'Lucía');
  await _escribir(tester, 'registro_apellido', 'Silva');
  await _escribir(tester, 'registro_cedula', doc);
  await _escribir(tester, 'registro_email', 'lucia.silva@correo.com');
  await _escribir(tester, 'registro_password', 'Secreto123');
  for (final k in ['registro_terminos', 'registro_trade_off']) {
    await tester.ensureVisible(find.byKey(Key(k)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(k)));
    await tester.pump();
  }
}

Future<void> _continuar(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('registro_continuar')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('registro_continuar')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await cargarFuentesReales();
    await _iconos();
  });

  for (final (nombreTema, tema) in [('claro', temaClaro()), ('oscuro', temaOscuro())]) {
    for (final tamano in const [Size(360, 640), Size(390, 844), Size(412, 915)]) {
      for (final escala in const [1.0, 2.0]) {
        final id = '${nombreTema}_${tamano.width.toInt()}x${tamano.height.toInt()}_${escala}x';

        testWidgets('dado el aviso del documento, en tema $nombreTema a ${tamano.width.toInt()}x'
            '${tamano.height.toInt()} con texto ${(escala * 100).toInt()} %, entonces se lee '
            'entero y la pantalla no se desborda', (tester) async {
          final remoto = await _abrir(tester, tamano, escala, tema);
          await _capturar(tester, 'vacio_$id');

          await _llenar(tester, 'AB-1');
          await _continuar(tester);
          await tester.ensureVisible(find.byKey(const Key('registro_cedula')));
          await tester.pumpAndSettle();

          final aviso = find.text(_aviso);
          expect(aviso, findsOneWidget);
          expect(tester.renderObject<RenderParagraph>(aviso).didExceedMaxLines, isFalse);
          expect(remoto.llamadasRegistrar, 0);
          await _capturar(tester, 'aviso_$id');

          await _escribir(tester, 'registro_cedula', 'ab 12345');
          await tester.pumpAndSettle();
          await _capturar(tester, 'con_letras_$id');
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('dado un documento con letras y un servidor caído, el aviso general y el campo '
      'se ven juntos a 360x640 al 200 %', (tester) async {
    final remoto = await _abrir(tester, const Size(360, 640), 2.0, temaClaro());
    remoto.falla = const ServidorException(status: 503);
    await _llenar(tester, 'aa 99999');
    await _continuar(tester);
    await tester.pumpAndSettle();

    await _capturar(tester, 'servidor_caido_360x640_2x');
    expect(find.byKey(const Key('registro_error_general')), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
