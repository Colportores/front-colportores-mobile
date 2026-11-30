// Los recursos del mapa cuando lo que falla es leer el estilo (#780): no hay mapa que armar, así que
// el proveedor queda en error (la vista lo dice con «Reintentar»), no reintenta solo, y volver a
// prepararlo lee el estilo otra vez en vez de recibir la falla guardada.
//
// En un archivo aparte porque reemplaza el canal de los assets del test entero.
import 'dart:convert';
import 'dart:io';

import 'package:colportores_mobile/features/mapa/data/services/preparador_recursos_mapa.dart';
import 'package:colportores_mobile/features/mapa/presentation/mapa_base/recursos_mapa_providers.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PreparadorFalso extends PreparadorRecursosMapa {
  _PreparadorFalso() : super(directorioBase: () async => Directory.systemTemp);

  var llamadas = 0;

  @override
  Future<String> preparar() async {
    llamadas++;
    return '/data/user/0/uy.colportores/files/mapa/v1';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const estilo = '{"version":8,"layers":[]}';

  /// El estilo se puede leer del paquete de la app.
  var hayEstilo = false;
  var lecturas = 0;
  late _PreparadorFalso preparador;
  late ProviderContainer contenedor;

  setUp(() {
    hayEstilo = false;
    lecturas = 0;
    final mensajero = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    mensajero.setMockMessageHandler('flutter/assets', (mensaje) async {
      lecturas++;
      return hayEstilo ? ByteData.sublistView(utf8.encode(estilo)) : null;
    });
    addTearDown(() => mensajero.setMockMessageHandler('flutter/assets', null));
    preparador = _PreparadorFalso();
    contenedor = ProviderContainer(
      overrides: [preparadorRecursosMapaProvider.overrideWithValue(preparador)],
    );
    addTearDown(contenedor.dispose);
  });

  test(
    'dado que el estilo no se puede leer, cuando se abre un mapa, los recursos quedan en error y '
    'no se reintentan solos',
    () async {
      final abierto = contenedor.listen(recursosMapaProvider, (_, _) {});
      addTearDown(abierto.close);

      await expectLater(contenedor.read(recursosMapaProvider.future), throwsA(isA<FlutterError>()));

      final estado = contenedor.read(recursosMapaProvider);
      expect(estado.hasError, isTrue);
      expect(estado.hasValue, isFalse);
      expect(estado.isLoading, isFalse, reason: 'si reintentara solo seguiría «cargando»');
      expect(estado.retrying, isFalse);

      // Pasa el tiempo del primer reintento automático de Riverpod (200 ms): no hubo otra lectura.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(lecturas, 1);
      expect(preparador.llamadas, 1);
    },
  );

  test(
    'dado que falló leer el estilo, cuando se reintenta (se invalida) y ya se puede leer, lo lee '
    'de nuevo y los recursos salen',
    () async {
      final abierto = contenedor.listen(recursosMapaProvider, (_, _) {});
      addTearDown(abierto.close);
      await expectLater(contenedor.read(recursosMapaProvider.future), throwsA(isA<FlutterError>()));

      hayEstilo = true;
      contenedor.invalidate(recursosMapaProvider);
      final recursos = await contenedor.read(recursosMapaProvider.future);

      expect(recursos.estiloBase, estilo);
      expect(recursos.directorio, '/data/user/0/uy.colportores/files/mapa/v1');
      expect(lecturas, 2, reason: 'no devuelve la lectura fallida que guardó el bundle');
    },
  );

  test('dado que falló leer el estilo, cuando se reintenta y vuelve a fallar, queda otra vez en '
      'error, sin cargar', () async {
    final abierto = contenedor.listen(recursosMapaProvider, (_, _) {});
    addTearDown(abierto.close);
    await expectLater(contenedor.read(recursosMapaProvider.future), throwsA(isA<FlutterError>()));

    contenedor.invalidate(recursosMapaProvider);
    await expectLater(contenedor.read(recursosMapaProvider.future), throwsA(isA<FlutterError>()));

    final estado = contenedor.read(recursosMapaProvider);
    expect(estado.hasError, isTrue);
    expect(estado.isLoading, isFalse);
    expect(lecturas, 2);
  });
}
