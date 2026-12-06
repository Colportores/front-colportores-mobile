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

  test('dado que no se guardó nada, cuando se lee, no hay revocación pendiente', () async {
    expect(await repo.leer(), isNull);
  });

  test('dado una revocación guardada, cuando la app se abre de nuevo, la lee igual', () async {
    await repo.guardar(pendiente);

    expect(almacen.contenido.keys, [ClaveSegura.revocacionPendiente]);
    final reabierto = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());
    expect(await reabierto.leer(), pendiente);
  });

  test('guardar otra reemplaza a la anterior', () async {
    await repo.guardar(pendiente);
    await repo.guardar(otra);

    expect(await repo.leer(), otra);
  });

  test('borrar la olvida, y borrar sin nada guardado no falla', () async {
    await repo.guardar(pendiente);
    await repo.borrar();
    expect(await repo.leer(), isNull);
    expect(almacen.contenido, isEmpty);

    await expectLater(repo.borrar(), completes);
  });

  test('no toca el correo de la última cuenta que está al lado', () async {
    await almacen.escribir(ClaveSegura.ultimoCorreo, 'ana@example.com');

    await repo.guardar(pendiente);
    await repo.borrar();

    expect(almacen.contenido, {ClaveSegura.ultimoCorreo: 'ana@example.com'});
  });

  group('un valor guardado que no se puede leer es «no hay nada pendiente»', () {
    for (final (nombre, valor) in const [
      ('en blanco', '  '),
      ('que no es JSON', 'jwt-suelto'),
      ('que no es un objeto', '["a","b"]'),
      ('sin el token', '{"usuario_id":"u-1"}'),
      ('con el token vacío', '{"usuario_id":"u-1","access_token":""}'),
      ('con el token de otro tipo', '{"usuario_id":"u-1","access_token":7}'),
      ('sin la cuenta', '{"access_token":"jwt"}'),
    ]) {
      test(nombre, () async {
        await almacen.escribir(ClaveSegura.revocacionPendiente, valor);

        expect(await repo.leer(), isNull);
      });
    }

    test('y una nueva lo reemplaza', () async {
      await almacen.escribir(ClaveSegura.revocacionPendiente, 'basura');

      await repo.guardar(pendiente);

      expect(await repo.leer(), pendiente);
    });
  });

  test('guardar y borrar sin esperar: gana el borrado, aunque el guardado tarde', () async {
    final lento = _AlmacenLento();
    final repoLento = RevocacionPendienteRepositoryImpl(lento, logger: loggerMudo());

    final guardado = repoLento.guardar(pendiente);
    final borrado = repoLento.borrar();
    await Future.wait([guardado, borrado]);

    expect(await repoLento.leer(), isNull);
  });

  group('con el almacén roto nunca lanza', () {
    setUp(() => almacen.simularFalla = true);

    test('leer devuelve null', () async {
      expect(await repo.leer(), isNull);
    });

    test('guardar y borrar terminan sin error', () async {
      await expectLater(repo.guardar(pendiente), completes);
      await expectLater(repo.borrar(), completes);
    });
  });

  test('la versión en memoria guarda, lee y borra', () async {
    final memoria = RevocacionPendienteEnMemoria();
    expect(await memoria.leer(), isNull);

    await memoria.guardar(pendiente);
    expect(await memoria.leer(), pendiente);

    await memoria.borrar();
    expect(await memoria.leer(), isNull);
  });
}
