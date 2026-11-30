// Si este build puede abrir la pantalla de Google sin romperse (#780): en iOS, sin el ID de cliente
// y su esquema URL invertido el SDK de Google cierra la app con una excepción nativa; la app
// pregunta antes y, ante la duda, no conecta.
import 'dart:async';

import 'package:colportores_mobile/core/dispositivo/seguridad_dispositivo_canal.dart';
import 'package:colportores_mobile/features/respaldo/data/services/google_en_esta_plataforma.dart';
import 'package:colportores_mobile/features/respaldo/data/services/servicio_google.dart';
import 'package:colportores_mobile/features/respaldo/data/services/servicio_google_sign_in.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel(SeguridadDispositivoCanal.nombre);
  final llamadas = <MethodCall>[];

  void responder(Future<Object?> Function(MethodCall llamada)? respuesta) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      respuesta == null
          ? null
          : (llamada) {
              llamadas.add(llamada);
              return respuesta(llamada);
            },
    );
  }

  setUp(llamadas.clear);
  tearDown(() => responder(null));

  GoogleEnEstaPlataforma google({
    required TargetPlatform plataforma,
    bool configurada = true,
    String clienteIos = '',
  }) => GoogleEnEstaPlataforma(
    plataforma: plataforma,
    configurada: configurada,
    clienteIos: clienteIos,
    tiempoMaximo: const Duration(milliseconds: 50),
  );

  test('sin los identificadores de la compilación no hay Google, en ninguna plataforma', () async {
    responder((_) async => true);
    for (final plataforma in [TargetPlatform.android, TargetPlatform.iOS]) {
      final g = google(plataforma: plataforma, configurada: false);
      expect(await g.disponible(), isFalse);
      expect(await g.servicio(), isA<ServicioGoogleSinConfigurar>());
    }
    expect(llamadas, isEmpty);
  });

  test('en Android alcanza con los identificadores: no se pregunta nada a la plataforma', () async {
    responder((_) async => false);
    final g = google(plataforma: TargetPlatform.android);
    expect(await g.disponible(), isTrue);
    expect(await g.servicio(), isA<ServicioGoogleSignIn>());
    expect(llamadas, isEmpty);
  });

  test('en iOS pregunta por el canal, con el ID de cliente de iOS de la compilación', () async {
    responder((_) async => true);
    final g = google(
      plataforma: TargetPlatform.iOS,
      clienteIos: '1234-abc.apps.googleusercontent.com',
    );
    expect(await g.disponible(), isTrue);
    expect(llamadas.single.method, 'googleConfigurado');
    expect(llamadas.single.arguments, {'clienteIos': '1234-abc.apps.googleusercontent.com'});
    expect(await g.servicio(), isA<ServicioGoogleSignIn>());
  });

  test('en iOS, si el build no trae el cliente o su esquema invertido, no se conecta', () async {
    responder((_) async => false);
    final g = google(plataforma: TargetPlatform.iOS);
    expect(await g.disponible(), isFalse);
    expect(await g.servicio(), isA<ServicioGoogleSinConfigurar>());
  });

  test('en iOS, ante la duda no se conecta: sin respuesta, con error o sin canal', () async {
    responder((_) async => null);
    expect(await google(plataforma: TargetPlatform.iOS).disponible(), isFalse);

    responder((_) async => throw PlatformException(code: 'X'));
    expect(await google(plataforma: TargetPlatform.iOS).disponible(), isFalse);

    // Sin nadie del otro lado del canal (`MissingPluginException`).
    responder(null);
    expect(await google(plataforma: TargetPlatform.iOS).disponible(), isFalse);
  });

  test('en iOS, una plataforma que no contesta no deja el arranque esperando', () async {
    responder((_) => Completer<Object?>().future);
    expect(await google(plataforma: TargetPlatform.iOS).disponible(), isFalse);
  });
}
