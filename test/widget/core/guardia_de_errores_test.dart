// La guarda de errores del arranque (#780): un error sin atrapar no cierra la app ni deja un recuadro
// gris; queda en el log sin datos de nadie y, donde un `build` lanzó, se ve un aviso que guía.
import 'dart:ui' show ErrorCallback, PlatformDispatcher;

import 'package:colportores_mobile/core/arranque/guardia_de_errores.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

class _Lineas extends LogOutput {
  final lineas = <String>[];

  @override
  void output(OutputEvent event) => lineas.addAll(event.lines);
}

class _Rota extends StatelessWidget {
  const _Rota();

  @override
  Widget build(BuildContext context) => throw StateError('María Pérez, Rivera 1234');
}

void main() {
  late _Lineas salida;
  late AppLogger log;
  late FlutterExceptionHandler? onErrorDeAntes;
  late ErrorCallback? onErrorDePlataformaDeAntes;
  late ErrorWidgetBuilder builderDeAntes;

  setUp(() {
    salida = _Lineas();
    log = AppLogger(output: salida);
    onErrorDeAntes = FlutterError.onError;
    onErrorDePlataformaDeAntes = PlatformDispatcher.instance.onError;
    builderDeAntes = ErrorWidget.builder;
  });

  tearDown(() {
    FlutterError.onError = onErrorDeAntes;
    PlatformDispatcher.instance.onError = onErrorDePlataformaDeAntes;
    ErrorWidget.builder = builderDeAntes;
  });

  test('un error del framework queda en el log con su tipo y sin su mensaje', () {
    GuardiaDeErrores.instalar(log: log, reemplazarPantallaDeError: false);
    // Como en release: sin el volcado de debug del manejador anterior.
    final propio = FlutterError.onError!;
    FlutterError.onError = (d) {
      final debugPrintDeAntes = debugPrint;
      debugPrint = (String? _, {int? wrapWidth}) {};
      try {
        propio(d);
      } finally {
        debugPrint = debugPrintDeAntes;
      }
    };

    FlutterError.onError!(
      FlutterErrorDetails(
        exception: StateError('María Pérez, Rivera 1234'),
        stack: StackTrace.current,
        library: 'widgets library',
      ),
    );

    final todo = salida.lineas.join('\n');
    expect(todo, contains('[ERROR]'));
    expect(todo, contains('ERROR_SIN_ATRAPAR'));
    expect(todo, contains('"origen":"FLUTTER"'));
    expect(todo, contains('"tipo":"StateError"'));
    expect(todo, contains('"lugar":"widgets library"'));
    expect(todo, isNot(contains('María')));
    expect(todo, isNot(contains('Rivera')));
  });

  test(
    'un error del motor (asincrónico, canal nativo) se da por atendido: la app no se cierra',
    () {
      GuardiaDeErrores.instalar(log: log, reemplazarPantallaDeError: false);

      final atendido = PlatformDispatcher.instance.onError!(
        Exception('Rivera 1234'),
        StackTrace.current,
      );

      expect(atendido, isTrue);
      final todo = salida.lineas.join('\n');
      expect(todo, contains('"origen":"PLATAFORMA"'));
      expect(todo, isNot(contains('Rivera')));
    },
  );

  test('el error de la zona de main() se registra igual', () {
    GuardiaDeErrores.registrar(log, 'ZONA', ArgumentError('Rivera 1234'), StackTrace.current);
    final todo = salida.lineas.join('\n');
    expect(todo, contains('"origen":"ZONA"'));
    expect(todo, contains('"tipo":"ArgumentError"'));
    expect(todo, isNot(contains('Rivera')));
    expect(todo, isNot(contains('"lugar"')));
  });

  testWidgets(
    'fuera de debug, un `build` que lanza muestra el aviso que guía, no un recuadro gris',
    (tester) async {
      // El arnés de tests pone su `onError` y exige que el test lo deje (y a `ErrorWidget.builder`)
      // como estaba antes de terminar: se restauran acá, no en el `tearDown`.
      final onErrorDelArnes = FlutterError.onError;
      final builderDelArnes = ErrorWidget.builder;
      try {
        GuardiaDeErrores.instalar(log: log, reemplazarPantallaDeError: true);
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: _Rota())));
        // El manejador de antes (acá, el del arnés) sigue recibiendo el error en debug.
        expect(tester.takeException(), isStateError);

        expect(find.byType(AvisoPantallaRota), findsOneWidget);
        expect(find.text(AvisoPantallaRota.texto), findsOneWidget);
        // El mensaje de la excepción no se muestra ni queda en el log.
        expect(find.textContaining('María'), findsNothing);
        expect(salida.lineas.join('\n'), contains('"origen":"FLUTTER"'));
        expect(salida.lineas.join('\n'), isNot(contains('María')));
      } finally {
        FlutterError.onError = onErrorDelArnes;
        ErrorWidget.builder = builderDelArnes;
      }
    },
  );

  test('en debug queda la pantalla de error de Flutter (la que ve quien desarrolla)', () {
    GuardiaDeErrores.instalar(log: log, reemplazarPantallaDeError: false);
    expect(ErrorWidget.builder, same(builderDeAntes));
  });

  for (final tamano in const [Size(320, 568), Size(412, 915)]) {
    for (final escala in const [1.0, 2.0]) {
      testWidgets(
        'el aviso entra en ${tamano.width.toInt()}×${tamano.height.toInt()} con texto ×$escala, '
        'aun fuera de MaterialApp',
        (tester) async {
          tester.view.physicalSize = tamano;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = escala;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await tester.pumpWidget(const AvisoPantallaRota());

          expect(tester.takeException(), isNull);
          expect(find.text(AvisoPantallaRota.texto), findsOneWidget);
          final caja = tester.getRect(find.text(AvisoPantallaRota.texto));
          expect(caja.left, greaterThanOrEqualTo(0));
          expect(caja.right, lessThanOrEqualTo(tamano.width));
          expect(caja.top, greaterThanOrEqualTo(0));
          expect(caja.bottom, lessThanOrEqualTo(tamano.height));
        },
      );
    }
  }
}
