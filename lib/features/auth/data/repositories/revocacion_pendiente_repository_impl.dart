import 'dart:convert';

import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/almacen_seguro.dart';
import '../../domain/entities/revocacion_pendiente.dart';
import '../../domain/repositories/revocacion_pendiente_repository.dart';

/// [RevocacionPendienteRepository] sobre el almacén seguro (`ClaveSegura.revocacionPendiente`), como
/// una lista JSON `[{"usuario_id": …, "access_token": …}, …]`. Lo que guardó #854 (un solo objeto,
/// sin lista) se lee como una lista de una.
///
/// Serializa las operaciones: cada una espera a la anterior, así un «agregar» que sigue en vuelo no
/// pisa a un «quitar» pedido después, y dos «agregar» seguidos no se pisan entre sí. Un valor mal
/// formado se trata como «no hay nada»; un almacén que falla al leer, en cambio, es «no se pudo
/// leer» (`null`). Los logs no llevan el token ni datos personales.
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

  /// Lo guardado, o `null` si el almacén falló (ya logueado).
  Future<List<RevocacionPendiente>?> _leerGuardadas() async {
    try {
      final valor = await _almacen.leer(ClaveSegura.revocacionPendiente);
      return valor == null ? const [] : _decodificar(valor);
    } on Object catch (e) {
      _log.warn(
        LogModulo.auth,
        'REVOCACION_PENDIENTE_LEER',
        'no se pudo leer las revocaciones pendientes',
        {'error': e.runtimeType.toString()},
      );
      return null;
    }
  }

  @override
  Future<List<RevocacionPendiente>?> leer() => _encolar(_leerGuardadas);

  @override
  Future<void> agregar(RevocacionPendiente pendiente) => _encolar(() async {
    // Si no se pudo leer, se guarda al menos esta: la que ya hubiera no se puede conservar sin leerla.
    final guardadas = await _leerGuardadas() ?? const <RevocacionPendiente>[];
    final lista = [
      for (final g in guardadas)
        if (g.accessToken != pendiente.accessToken) g,
      pendiente,
    ];
    await _escribir(lista, 'REVOCACION_PENDIENTE_ESCRIBIR', 'guardar');
  });

  @override
  Future<void> quitar(RevocacionPendiente pendiente) => _encolar(() async {
    final guardadas = await _leerGuardadas();
    // Sin poder leer no se sabe qué hay: se deja como está (a lo sumo se reintenta de más).
    if (guardadas == null) return;
    final lista = [
      for (final g in guardadas)
        if (g.accessToken != pendiente.accessToken) g,
    ];
    if (lista.length == guardadas.length) return;
    if (lista.isEmpty) {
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
      return;
    }
    await _escribir(lista, 'REVOCACION_PENDIENTE_ESCRIBIR', 'actualizar');
  });

  Future<void> _escribir(List<RevocacionPendiente> lista, String codigo, String verbo) async {
    try {
      await _almacen.escribir(ClaveSegura.revocacionPendiente, _codificar(lista));
    } on Object catch (e) {
      _log.warn(LogModulo.auth, codigo, 'no se pudo $verbo las revocaciones pendientes', {
        'error': e.runtimeType.toString(),
      });
    }
  }

  static String _codificar(List<RevocacionPendiente> lista) => jsonEncode([
    for (final p in lista) {'usuario_id': p.usuarioId, 'access_token': p.accessToken},
  ]);

  static List<RevocacionPendiente> _decodificar(String valor) {
    try {
      final json = jsonDecode(valor);
      // El formato de #854: un solo objeto.
      final elementos = json is List<Object?> ? json : [json];
      return [for (final e in elementos) ?_decodificarUna(e)];
    } on FormatException {
      return const [];
    }
  }

  static RevocacionPendiente? _decodificarUna(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final usuarioId = json['usuario_id'];
    final accessToken = json['access_token'];
    if (usuarioId is! String || accessToken is! String || accessToken.isEmpty) return null;
    return RevocacionPendiente(usuarioId: usuarioId, accessToken: accessToken);
  }
}

/// [RevocacionPendienteRepository] en memoria: el default de los tests y de la app sin Keystore.
/// **No es código de producción**: `main.dart` lo reemplaza por [RevocacionPendienteRepositoryImpl].
final class RevocacionPendienteEnMemoria implements RevocacionPendienteRepository {
  RevocacionPendienteEnMemoria([Iterable<RevocacionPendiente> iniciales = const []])
    : _pendientes = [...iniciales];

  final List<RevocacionPendiente> _pendientes;

  /// Si es `true`, [leer] devuelve `null`, como un almacén que no se puede leer.
  bool fallaAlLeer = false;

  @override
  Future<List<RevocacionPendiente>?> leer() async => fallaAlLeer ? null : List.of(_pendientes);

  @override
  Future<void> agregar(RevocacionPendiente pendiente) async {
    _pendientes
      ..removeWhere((p) => p.accessToken == pendiente.accessToken)
      ..add(pendiente);
  }

  @override
  Future<void> quitar(RevocacionPendiente pendiente) async =>
      _pendientes.removeWhere((p) => p.accessToken == pendiente.accessToken);
}
