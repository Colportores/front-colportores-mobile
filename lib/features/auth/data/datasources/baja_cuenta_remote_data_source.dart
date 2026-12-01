import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/logging/app_logger.dart';
import '../../domain/repositories/baja_cuenta_repository.dart';
import 'auth_remote_data_source.dart';

/// El servidor rechazó la baja con uno de sus códigos propios (`BA001`, `BA002` o `BA003`).
final class BajaRechazadaException implements Exception {
  const BajaRechazadaException(this.codigo);

  /// `BA001` (operaciones sin subir), `BA002` (coordina una campaña que no terminó) o `BA003` (es
  /// administrador).
  final String codigo;

  @override
  String toString() => 'BajaRechazadaException($codigo)';
}

/// De dónde sale la baja de la cuenta (HU-AUTH-013): la RPC `dar_de_baja_mi_cuenta` de Supabase
/// (backend-supabase#330, migración 0214; ADR-013: sin BFF). Identifica a la persona por el JWT.
///
/// Lanza [SinConexionException] sin red, [SesionRevocadaException] si la sesión no vale,
/// [BajaRechazadaException] con un `BA00x` y [ServidorException] con cualquier otra cosa.
abstract interface class BajaCuentaRemoteDataSource {
  Future<BajaConfirmada> darDeBaja({required int operacionesSinSubir});
}

/// [BajaCuentaRemoteDataSource] real, sobre el cliente de Supabase de la app. Traduce sin PII en el
/// log: solo códigos.
final class BajaCuentaSupabase implements BajaCuentaRemoteDataSource {
  /// [llamarRpc] es la costura de los tests: devuelve lo que contesta la RPC.
  BajaCuentaSupabase(this._llamarRpc, {AppLogger? logger, this.tope = topeDeLaBaja})
    : _log = logger ?? AppLogger.instance;

  /// Cuánto se espera la respuesta del servidor. El cliente de Supabase no trae tope propio y el
  /// pedido no se reintenta: sin esto, un servidor que no contesta dejaría «Dando de baja» sin salida.
  static const topeDeLaBaja = Duration(seconds: 20);

  final Duration tope;

  /// Sobre el cliente de Supabase de la app.
  BajaCuentaSupabase.conCliente(SupabaseClient cliente, {AppLogger? logger})
    : this(
        (n) async => await cliente.rpc<Object?>(
          'dar_de_baja_mi_cuenta',
          params: {'p_operaciones_sin_subir': n},
        ),
        logger: logger,
      );

  final Future<Object?> Function(int operacionesSinSubir) _llamarRpc;
  final AppLogger _log;

  @override
  Future<BajaConfirmada> darDeBaja({required int operacionesSinSubir}) async {
    final Object? respuesta;
    try {
      respuesta = await _llamarRpc(operacionesSinSubir).timeout(
        tope,
        // No se sabe si el servidor llegó a darla: se dice que no se pudo confirmar. Reintentar es
        // seguro (la RPC es idempotente) y el teléfono no se toca.
        onTimeout: () {
          _log.warn(LogModulo.auth, 'BAJA_CUENTA_FAIL', 'el servidor no contestó a tiempo');
          throw const ServidorException();
        },
      );
    } on PostgrestException catch (e) {
      throw _traducir(e);
    } on AuthException catch (e) {
      if (e is AuthRetryableFetchException) throw const SinConexionException();
      _log.warn(LogModulo.auth, 'BAJA_CUENTA_FAIL', 'la sesión no sirvió para pedir la baja', {
        'code': e.code,
      });
      throw const SesionRevocadaException();
    } on Object catch (e) {
      if (_esFallaDeRed(e)) throw const SinConexionException();
      rethrow;
    }
    return _aBaja(respuesta);
  }

  /// La RPC devuelve una fila `(baja_en, ya_estaba)`: PostgREST la entrega como un objeto o, según
  /// la versión, como una lista de un elemento.
  BajaConfirmada _aBaja(Object? respuesta) {
    final fila = respuesta is List && respuesta.length == 1 ? respuesta.first : respuesta;
    if (fila is Map) {
      final bajaEn = DateTime.tryParse('${fila['baja_en']}');
      final yaEstaba = fila['ya_estaba'];
      if (bajaEn != null && yaEstaba is bool) {
        return BajaConfirmada(bajaEn: bajaEn.toUtc(), yaEstaba: yaEstaba);
      }
    }
    // Sin una baja confirmada con todas las letras no se borra el teléfono.
    _log.warn(LogModulo.auth, 'BAJA_CUENTA_FAIL', 'la RPC contestó algo que la app no entiende', {
      'tipo': respuesta.runtimeType.toString(),
    });
    throw const ServidorException(status: 200);
  }

  Exception _traducir(PostgrestException e) {
    _log.warn(LogModulo.auth, 'BAJA_CUENTA_FAIL', 'la RPC dar_de_baja_mi_cuenta rechazó', {
      'code': e.code,
    });
    return switch (e.code) {
      'BA001' || 'BA002' || 'BA003' => BajaRechazadaException(e.code!),
      '42501' => const SesionRevocadaException(),
      final String codigo => ServidorException(status: _statusHttp(codigo)),
      null => const ServidorException(),
    };
  }

  /// Un SQLSTATE no es un status: solo un código de 3 dígitos (cuerpo que no es JSON) lo es.
  static final _statusDeTresDigitos = RegExp(r'^[1-5]\d\d$');

  static int? _statusHttp(String codigo) =>
      _statusDeTresDigitos.hasMatch(codigo) ? int.parse(codigo) : null;

  static bool _esFallaDeRed(Object e) =>
      e is IOException || e is http.ClientException || e is TimeoutException;
}
