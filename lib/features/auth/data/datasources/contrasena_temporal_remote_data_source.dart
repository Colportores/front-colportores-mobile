import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/logging/app_logger.dart';
import 'auth_remote_data_source.dart';

/// Si la cuenta entró con una contraseña temporal y tiene que cambiarla antes de seguir (#861,
/// backend-supabase#359: columna `usuario.debe_cambiar_contrasena`). La escribe el servidor y se
/// apaga sola cuando la contraseña cambia: la app solo la lee.
///
/// Como los otros orígenes remotos de auth, **lanza** [AuthRemoteException] y el repositorio las
/// traduce: [SinConexionException] sin red o sin respuesta a tiempo, [ServidorException] si el
/// servidor contestó con error.
abstract interface class ContrasenaTemporalRemoteDataSource {
  /// `true` si la cuenta [usuarioId] tiene que cambiar la contraseña. Sin fila (la política solo deja
  /// leer la propia) cuenta como `false`: no se frena a nadie por una duda.
  Future<bool> debeCambiar(String usuarioId);
}

/// [ContrasenaTemporalRemoteDataSource] real: lee la fila propia de `public.usuario` con la sesión
/// de `supabase_flutter` (la política `usuario_select_propio_o_admin` ya lo permite; sin RPC y sin
/// el motor de sync, que no lleva `usuario`).
final class ContrasenaTemporalSupabase implements ContrasenaTemporalRemoteDataSource {
  /// [leerFila] es la costura de los tests: devuelve la fila (o `null`) que contesta Supabase.
  ContrasenaTemporalSupabase(this._leerFila, {AppLogger? logger, this.tope = topePorDefecto})
    : _log = logger ?? AppLogger.instance;

  /// Sobre el cliente de Supabase de la app.
  ContrasenaTemporalSupabase.conCliente(SupabaseClient cliente, {AppLogger? logger})
    : this(
        (usuarioId) => cliente
            .from('usuario')
            .select('debe_cambiar_contrasena')
            .eq('id', usuarioId)
            .maybeSingle(),
        logger: logger,
      );

  /// Lo que se espera la respuesta: el mismo tope que el resto de auth (15 s).
  static const topePorDefecto = Duration(seconds: 15);

  final Future<Map<String, dynamic>?> Function(String usuarioId) _leerFila;
  final AppLogger _log;
  final Duration tope;

  @override
  Future<bool> debeCambiar(String usuarioId) async {
    final Map<String, dynamic>? fila;
    try {
      fila = await _leerFila(usuarioId).timeout(tope);
    } on PostgrestException catch (e) {
      // La base todavía no tiene la columna (migración 0225 sin aplicar): no hay a quién pedirle el
      // cambio, no se frena (decisión del orquestador, 09/12, en #870).
      if (e.code == '42703') {
        _log.warn(LogModulo.auth, 'CONTRASENA_TEMPORAL_SIN_COLUMNA', 'la base no tiene la marca');
        return false;
      }
      _log.warn(LogModulo.auth, 'CONTRASENA_TEMPORAL_FAIL', 'no se pudo leer la marca', {
        'code': e.code,
      });
      throw const ServidorException();
    } on AuthException catch (e) {
      if (e is AuthRetryableFetchException) throw const SinConexionException();
      throw const ServidorException(status: 401);
    } on Object catch (e) {
      if (e is IOException || e is http.ClientException || e is TimeoutException) {
        throw const SinConexionException();
      }
      rethrow;
    }
    return fila?['debe_cambiar_contrasena'] == true;
  }
}
