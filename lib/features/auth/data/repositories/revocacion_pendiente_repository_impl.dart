import 'dart:convert';

import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/almacen_seguro.dart';
import '../../domain/entities/revocacion_pendiente.dart';
import '../../domain/repositories/revocacion_pendiente_repository.dart';

/// [RevocacionPendienteRepository] sobre el almacén seguro (`ClaveSegura.revocacionPendiente`), como
/// un JSON `{"usuario_id": …, "access_token": …}`.
///
/// Serializa las operaciones: cada una espera a la anterior, así un «guardar» que sigue en vuelo no
/// pisa a un «borrar» pedido después. Un valor que no se puede leer se trata como «no hay nada
/// pendiente»: no se inventa un token. Los logs no llevan el token ni datos personales.
final class RevocacionPendienteRepositoryImpl implements RevocacionPendienteRepository {
  RevocacionPendienteRepositoryImpl(this._almacen, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final AlmacenSeguro _almacen;
  final AppLogger _log;

  Future<void> _cola = Future<void>.value();

  Future<T> _encolar<T>(Future<T> Function() operacion) {
    final resultado = _cola.then((_) => operacion());
    _cola = resultado.then<void>((_) {}, onError: (Object _) {});
    return resultado;
  }

  @override
  Future<RevocacionPendiente?> leer() => _encolar(() async {
    try {
      final valor = await _almacen.leer(ClaveSegura.revocacionPendiente);
      return valor == null ? null : _decodificar(valor);
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'REVOCACION_PENDIENTE_LEER',
        'no se pudo leer la revocación pendiente',
        {'error': e.runtimeType.toString()},
      );
      return null;
    }
  });

  @override
  Future<void> guardar(RevocacionPendiente pendiente) => _encolar(() async {
    try {
      await _almacen.escribir(ClaveSegura.revocacionPendiente, _codificar(pendiente));
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'REVOCACION_PENDIENTE_ESCRIBIR',
        'no se pudo guardar la revocación pendiente',
        {'error': e.runtimeType.toString()},
      );
    }
  });

  @override
  Future<void> borrar() => _encolar(() async {
    try {
      await _almacen.borrar(ClaveSegura.revocacionPendiente);
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'REVOCACION_PENDIENTE_BORRAR',
        'no se pudo borrar la revocación pendiente',
        {'error': e.runtimeType.toString()},
      );
    }
  });

  static String _codificar(RevocacionPendiente pendiente) =>
      jsonEncode({'usuario_id': pendiente.usuarioId, 'access_token': pendiente.accessToken});

  static RevocacionPendiente? _decodificar(String valor) {
    try {
      final json = jsonDecode(valor);
      if (json is! Map<String, Object?>) return null;
      final usuarioId = json['usuario_id'];
      final accessToken = json['access_token'];
      if (usuarioId is! String || accessToken is! String || accessToken.isEmpty) return null;
      return RevocacionPendiente(usuarioId: usuarioId, accessToken: accessToken);
    } on FormatException {
      return null;
    }
  }
}

/// [RevocacionPendienteRepository] en memoria: el default de los tests y de la app sin Keystore.
/// **No es código de producción**: `main.dart` lo reemplaza por [RevocacionPendienteRepositoryImpl].
final class RevocacionPendienteEnMemoria implements RevocacionPendienteRepository {
  RevocacionPendienteEnMemoria([this._pendiente]);

  RevocacionPendiente? _pendiente;

  @override
  Future<RevocacionPendiente?> leer() async => _pendiente;

  @override
  Future<void> guardar(RevocacionPendiente pendiente) async => _pendiente = pendiente;

  @override
  Future<void> borrar() async => _pendiente = null;
}
