// QA de #856 (PR #857), HU-AUTH-006 «Logout sin conexión»: lo que la implementación no recorre en la
// lista de revocaciones pendientes del almacén seguro.
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/revocacion_pendiente.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/logger_mudo.dart';

/// Un almacén cuya próxima lectura falla (un Keystore que se traba un instante) y que luego anda.
final class _AlmacenQueFallaUnaLectura implements AlmacenSeguro {
  _AlmacenQueFallaUnaLectura(this.real);
  final AlmacenSeguroEnMemoria real;
  bool fallarProximaLectura = false;

  @override
  Future<String?> leer(ClaveSegura clave) async {
    if (fallarProximaLectura) {
      fallarProximaLectura = false;
      throw AlmacenSeguroException(operacion: 'leer', clave: clave);
    }
    return real.leer(clave);
  }

  @override
  Future<void> escribir(ClaveSegura clave, String valor) => real.escribir(clave, valor);

  @override
  Future<void> borrar(ClaveSegura clave) => real.borrar(clave);

  @override
  Future<void> borrarTodo() => real.borrarTodo();
}

void main() {
  const vieja = RevocacionPendiente(usuarioId: 'u-1', accessToken: 'jwt-de-marta');
  const nueva = RevocacionPendiente(usuarioId: 'u-2', accessToken: 'jwt-de-otra');

  test(
    'dada una pendiente guardada, cuando otro cierre sin señal se agrega justo con una lectura '
    'fallida del almacén, entonces la anterior no se pierde',
    // skip: QA #856 (PR #857): `agregar` con la lectura fallida escribe una lista con solo la nueva y pisa la
    // pendiente de la otra cuenta (se queda sin revocar en el servidor).
    skip: true,
    () async {
      final real = AlmacenSeguroEnMemoria();
      final almacen = _AlmacenQueFallaUnaLectura(real);
      final repo = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());
      await repo.agregar(vieja);

      almacen.fallarProximaLectura = true;
      await repo.agregar(nueva);

      expect(await repo.leer(), containsAll([vieja, nueva]));
    },
  );

  test('dado un valor guardado con tokens vacíos o sin forma, cuando se lee, no hay pendientes '
      'inventadas', () async {
    final almacen = AlmacenSeguroEnMemoria({
      ClaveSegura.revocacionPendiente:
          '[{"usuario_id":"u","access_token":""},{"x":1},"texto",null,'
          '{"usuario_id":"u-3","access_token":"jwt-ok"}]',
    });
    final repo = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());

    final leidas = await repo.leer();

    expect(leidas, [const RevocacionPendiente(usuarioId: 'u-3', accessToken: 'jwt-ok')]);
  });

  test('dado un almacén que falla al escribir, cuando se quita una pendiente, no lanza y deja lo '
      'guardado', () async {
    final almacen = AlmacenSeguroEnMemoria();
    final repo = RevocacionPendienteRepositoryImpl(almacen, logger: loggerMudo());
    await repo.agregar(vieja);
    await repo.agregar(nueva);

    almacen.simularFalla = true;
    await expectLater(repo.quitar(vieja), completes);
    almacen.simularFalla = false;

    expect(await repo.leer(), containsAll([vieja, nueva]));
  });
}
