// «Eliminar mi cuenta» (HU-AUTH-013, seguimiento #806): la marca «baja confirmada, falta borrar el
// teléfono» vive en el almacén seguro, dice si había que borrar también el backup en Drive, nunca
// lanza y las operaciones salen en el orden en que se piden.
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/borrado_por_terminar_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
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
  late AlmacenSeguroEnMemoria almacen;
  late BorradoPorTerminarRepositoryImpl repo;

  setUp(() {
    almacen = AlmacenSeguroEnMemoria();
    repo = BorradoPorTerminarRepositoryImpl(almacen, logger: loggerMudo());
  });

  test('sin nada guardado, no hay nada que terminar', () async {
    expect(await repo.leer(), isNull);
    expect(repo.ultimaConocida, isNull);
  });

  test('guarda solo si hay que borrar Drive, con la clave propia, y una app que se abre de nuevo '
      'lo lee', () async {
    await repo.guardar(const BorradoPorTerminar(incluirBackupDrive: true));

    expect(almacen.contenido, {ClaveSegura.borradoPorTerminar: 'drive=1'});
    final reabierta = BorradoPorTerminarRepositoryImpl(almacen, logger: loggerMudo());
    expect(reabierta.ultimaConocida, isNull, reason: 'hasta que se lee, no se sabe');
    expect(await reabierta.leer(), const BorradoPorTerminar(incluirBackupDrive: true));
    expect(reabierta.ultimaConocida, const BorradoPorTerminar(incluirBackupDrive: true));
  });

  test('sin Drive queda como drive=0', () async {
    await repo.guardar(const BorradoPorTerminar(incluirBackupDrive: false));

    expect(almacen.contenido[ClaveSegura.borradoPorTerminar], 'drive=0');
    expect(await repo.leer(), const BorradoPorTerminar(incluirBackupDrive: false));
  });

  test('un valor que no se reconoce cuenta como baja confirmada, sin tocar el backup', () async {
    await almacen.escribir(ClaveSegura.borradoPorTerminar, 'cualquier cosa');

    expect(await repo.leer(), const BorradoPorTerminar(incluirBackupDrive: false));
  });

  test('borrar la olvida, también para quien la mira sin esperar', () async {
    await repo.guardar(const BorradoPorTerminar(incluirBackupDrive: true));

    await repo.borrar();

    expect(almacen.contenido, isEmpty);
    expect(repo.ultimaConocida, isNull);
    expect(await repo.leer(), isNull);
  });

  test(
    'un guardado seguido de un borrado deja la marca borrada, aunque el guardado tarde',
    () async {
      final lento = _AlmacenLento();
      final repoLento = BorradoPorTerminarRepositoryImpl(lento, logger: loggerMudo());

      final guardado = repoLento.guardar(const BorradoPorTerminar(incluirBackupDrive: true));
      final borrado = repoLento.borrar();
      await Future.wait([guardado, borrado]);

      expect(await repoLento.leer(), isNull);
    },
  );

  group('dado que el almacén falla, nunca lanza', () {
    setUp(() => almacen.simularFalla = true);

    test('leer devuelve null: ante lo que no se puede saber, la app sigue como siempre', () async {
      expect(await repo.leer(), isNull);
    });

    test('guardar y borrar no lanzan (la baja ya salió: que no se pueda recordar no frena el '
        'borrado)', () async {
      await repo.guardar(const BorradoPorTerminar(incluirBackupDrive: true));
      await repo.borrar();

      expect(repo.ultimaConocida, isNull);
    });
  });

  test('la versión en memoria hace lo mismo, para los tests', () async {
    final memoria = BorradoPorTerminarEnMemoria();
    expect(await memoria.leer(), isNull);

    await memoria.guardar(const BorradoPorTerminar(incluirBackupDrive: true));
    expect(memoria.ultimaConocida, const BorradoPorTerminar(incluirBackupDrive: true));

    await memoria.borrar();
    expect(await memoria.leer(), isNull);
  });
}
