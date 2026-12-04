import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/almacen_seguro.dart';
import '../../domain/entities/borrado_por_terminar.dart';
import '../../domain/repositories/borrado_por_terminar_repository.dart';

/// [BorradoPorTerminarRepository] sobre el almacén seguro (`ClaveSegura.borradoPorTerminar`), como
/// `drive=1` o `drive=0`.
///
/// Serializa las operaciones: cada una espera a la anterior, así un «guardar» que sigue en vuelo no
/// pisa a un «borrar» pedido después. Un valor que no se reconoce cuenta igual como marca (la baja
/// ya salió: ante la duda se ofrece terminar el borrado) y sin tocar el backup de Drive. Sin datos
/// personales en logs.
final class BorradoPorTerminarRepositoryImpl implements BorradoPorTerminarRepository {
  BorradoPorTerminarRepositoryImpl(this._almacen, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final AlmacenSeguro _almacen;
  final AppLogger _log;

  Future<void> _cola = Future<void>.value();
  BorradoPorTerminar? _ultima;

  Future<T> _encolar<T>(Future<T> Function() operacion) {
    final resultado = _cola.then((_) => operacion());
    _cola = resultado.then<void>((_) {}, onError: (Object _) {});
    return resultado;
  }

  @override
  BorradoPorTerminar? get ultimaConocida => _ultima;

  @override
  Future<BorradoPorTerminar?> leer() => _encolar(() async {
    try {
      final valor = await _almacen.leer(ClaveSegura.borradoPorTerminar);
      return _ultima = valor == null ? null : _decodificar(valor);
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'BORRADO_POR_TERMINAR_LEER',
        'no se pudo leer la marca de la baja',
        {'error': e.runtimeType.toString()},
      );
      return null;
    }
  });

  @override
  Future<void> guardar(BorradoPorTerminar borrado) => _encolar(() async {
    try {
      await _almacen.escribir(ClaveSegura.borradoPorTerminar, _codificar(borrado));
      _ultima = borrado;
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'BORRADO_POR_TERMINAR_ESCRIBIR',
        'no se pudo guardar la marca de la baja',
        {'error': e.runtimeType.toString()},
      );
    }
  });

  @override
  Future<void> borrar() => _encolar(() async {
    // Se olvida primero lo que se sabe: si el almacén falla, esta app ya no la ofrece hasta que se
    // vuelva a leer (la marca que quedó en disco se sigue ofreciendo en el próximo arranque, y
    // terminar el borrado es idempotente).
    _ultima = null;
    try {
      await _almacen.borrar(ClaveSegura.borradoPorTerminar);
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'BORRADO_POR_TERMINAR_BORRAR',
        'no se pudo borrar la marca de la baja',
        {'error': e.runtimeType.toString()},
      );
    }
  });

  static String _codificar(BorradoPorTerminar b) => b.incluirBackupDrive ? 'drive=1' : 'drive=0';

  static BorradoPorTerminar _decodificar(String valor) =>
      BorradoPorTerminar(incluirBackupDrive: valor.trim() == 'drive=1');
}

/// [BorradoPorTerminarRepository] en memoria: el default de los tests y de la app sin Keystore.
/// **No es código de producción**: `main.dart` lo reemplaza por [BorradoPorTerminarRepositoryImpl].
final class BorradoPorTerminarEnMemoria implements BorradoPorTerminarRepository {
  BorradoPorTerminarEnMemoria([this._marca]);

  BorradoPorTerminar? _marca;

  @override
  BorradoPorTerminar? get ultimaConocida => _marca;

  @override
  Future<BorradoPorTerminar?> leer() async => _marca;

  @override
  Future<void> guardar(BorradoPorTerminar borrado) async => _marca = borrado;

  @override
  Future<void> borrar() async => _marca = null;
}
