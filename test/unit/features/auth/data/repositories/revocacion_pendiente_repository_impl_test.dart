// La revocación del JWT que un cierre de sesión sin conexión dejó pendiente vive en el almacén
// seguro (HU-AUTH-006, «Logout sin conexión»; front-colportores-mobile#854): sobrevive a que se
// cierre la app y las operaciones salen en el orden en que se piden.
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/revocacion_pendiente.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/logger_mudo.dart';

/// Almacén donde escribir tarda, para probar el orden.
final class _AlmacenLento implements AlmacenSeguro {
  final AlmacenSeguroEnMemoria _real = AlmacenSeguroEnMemoria();

  @override
  Future<String?> leer(ClaveSegura clave) => _real.leer(clave);

  @override
  Future<void> escribir(ClaveSegura clave, String valor) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return _real.escribir(clave, valor);
  }

  @override
  Future<void> borrar(ClaveSegura clave) => _real.borrar(clave);

  @override
  Future<void> borrarTodo() => _real.borrarTodo();
}

void main() {
  const pendiente = RevocacionPendiente(usuarioId: 'u-1', accessToken: 'jwt-de-marta');
  const otra = RevocacionPendiente(usuarioId: 'u-2', accessToken: 'jwt-de-otra');

  late AlmacenSeguroEnMemoria almacen;
  late RevocacionPendienteRepositoryImpl repo;

  setUp(() {
    almacen = AlmacenSeguroEnMemoria();
    repo = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());
  });

  test(
    'dado que no se guardó nada, cuando se lee, no hay ninguna pendiente (y no es una falla)',
    () async {
      expect(await repo.leer(), isEmpty);
    },
  );

  test('dado una revocación guardada, cuando la app se abre de nuevo, la lee igual', () async {
    await repo.agregar(pendiente);

    expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
    final reabierto = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());
    expect(await reabierto.leer(), [pendiente]);
  });

  test('agregar otra de otra cuenta no pisa a la anterior: quedan las dos (#856)', () async {
    await repo.agregar(pendiente);
    await repo.agregar(otra);

    expect(await repo.leer(), [pendiente, otra]);
  });

  test('agregar la misma (el mismo token) dos veces no la repite', () async {
    await repo.agregar(pendiente);
    await repo.agregar(pendiente);

    expect(await repo.leer(), [pendiente]);
  });

  test('quitar saca solo esa, y al quitar la última no queda nada guardado', () async {
    await repo.agregar(pendiente);
    await repo.agregar(otra);

    await repo.quitar(pendiente);
    expect(await repo.leer(), [otra]);

    await repo.quitar(otra);
    expect(await repo.leer(), isEmpty);
    expect(almacen.contenido, isEmpty);
  });

  test('quitar una que no está, o sin nada guardado, no falla ni toca lo demás', () async {
    await expectLater(repo.quitar(pendiente), completes);

    await repo.agregar(otra);
    await repo.quitar(pendiente);

    expect(await repo.leer(), [otra]);
  });

  test('no toca el correo de la última cuenta que está al lado', () async {
    await almacen.escribir(ClaveSegura.ultimoCorreo, 'ana@example.com');

    await repo.agregar(pendiente);
    await repo.quitar(pendiente);

    expect(almacen.contenido, {ClaveSegura.ultimoCorreo: 'ana@example.com'});
  });

  test('lo que guardó #854 (un solo objeto, sin lista) se lee como una pendiente', () async {
    await almacen.escribir(
      ClaveSegura.revocacionPendiente,
      '{"usuario_id":"u-1","access_token":"jwt-de-marta"}',
    );

    expect(await repo.leer(), [pendiente]);

    await repo.agregar(otra);
    expect(await repo.leer(), [pendiente, otra], reason: 'se pasa a la lista sin perder la vieja');
  });

  group('un valor guardado que no se puede leer es «no hay nada pendiente»', () {
    for (final (nombre, valor) in const [
      ('en blanco', '  '),
      ('que no es JSON', 'jwt-suelto'),
      ('que no es una lista de objetos', '["a","b"]'),
      ('sin el token', '{"usuario_id":"u-1"}'),
      ('con el token vacío', '{"usuario_id":"u-1","access_token":""}'),
      ('con el token de otro tipo', '{"usuario_id":"u-1","access_token":7}'),
      ('sin la cuenta', '{"access_token":"jwt"}'),
    ]) {
      test(nombre, () async {
        await almacen.escribir(ClaveSegura.revocacionPendiente, valor);

        expect(await repo.leer(), isEmpty);
      });
    }

    test('y de una lista se descartan los elementos rotos y se conservan los buenos', () async {
      await almacen.escribir(
        ClaveSegura.revocacionPendiente,
        '[{"usuario_id":"u-1"},{"usuario_id":"u-2","access_token":"jwt-de-otra"}]',
      );

      expect(await repo.leer(), [otra]);
    });

    test('y una nueva lo reemplaza', () async {
      await almacen.escribir(ClaveSegura.revocacionPendiente, 'basura');

      await repo.agregar(pendiente);

      expect(await repo.leer(), [pendiente]);
    });
  });

  test('agregar y quitar sin esperar: gana el quitado, aunque el agregado tarde', () async {
    final lento = _AlmacenLento();
    final repoLento = RevocacionPendienteRepositoryImpl(lento, logger: loggerMudo());

    final agregado = repoLento.agregar(pendiente);
    final quitado = repoLento.quitar(pendiente);
    await Future.wait([agregado, quitado]);

    expect(await repoLento.leer(), isEmpty);
  });

  test('dos agregados sin esperar no se pisan: quedan las dos', () async {
    final lento = _AlmacenLento();
    final repoLento = RevocacionPendienteRepositoryImpl(lento, logger: loggerMudo());

    await Future.wait([repoLento.agregar(pendiente), repoLento.agregar(otra)]);

    expect(await repoLento.leer(), [pendiente, otra]);
  });

  group('con el almacén roto nunca lanza', () {
    setUp(() => almacen.simularFalla = true);

    test('leer devuelve null: «no se pudo leer» no es «no hay nada» (#856)', () async {
      expect(await repo.leer(), isNull);
    });

    test('agregar y quitar terminan sin error', () async {
      await expectLater(repo.agregar(pendiente), completes);
      await expectLater(repo.quitar(pendiente), completes);
    });

    test('quitar con el almacén que no se puede leer no borra lo que hubiera', () async {
      almacen.simularFalla = false;
      await repo.agregar(pendiente);
      almacen.simularFalla = true;
      await repo.quitar(pendiente);
      almacen.simularFalla = false;

      expect(await repo.leer(), [pendiente]);
    });
  });

  test('la versión en memoria agrega, lee y quita', () async {
    final memoria = RevocacionPendienteEnMemoria();
    expect(await memoria.leer(), isEmpty);

    await memoria.agregar(pendiente);
    await memoria.agregar(otra);
    expect(await memoria.leer(), [pendiente, otra]);

    await memoria.quitar(pendiente);
    expect(await memoria.leer(), [otra]);

    memoria.fallaAlLeer = true;
    expect(await memoria.leer(), isNull);
  });
}
