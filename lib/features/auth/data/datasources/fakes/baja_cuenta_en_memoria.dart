import 'dart:async';

import '../../../domain/repositories/baja_cuenta_repository.dart';
import '../baja_cuenta_remote_data_source.dart';

/// [BajaCuentaRemoteDataSource] en memoria, para los tests y para correr la app sin Supabase: da
/// la baja siempre, o lanza lo que se le pida con [fallar] y [fallarSoloLaPrimera].
final class BajaCuentaEnMemoria implements BajaCuentaRemoteDataSource {
  BajaCuentaEnMemoria({DateTime Function()? ahora}) : _ahora = ahora ?? DateTime.now;

  final DateTime Function() _ahora;

  /// Lo que lanza cada pedido, hasta que se pone en `null`.
  Exception? fallar;

  /// Lo que lanza solo el próximo pedido (el siguiente ya no falla).
  Exception? fallarSoloLaPrimera;

  /// Con una demora, el pedido espera a que se complete (para ver la pantalla «dando de baja»).
  Completer<void>? demora;

  /// Con `true`, contesta que la cuenta ya estaba dada de baja.
  bool yaEstaba = false;

  /// Con qué cuenta de operaciones sin subir llegó cada pedido.
  final List<int> pedidos = [];

  @override
  Future<BajaConfirmada> darDeBaja({required int operacionesSinSubir}) async {
    pedidos.add(operacionesSinSubir);
    await demora?.future;
    final primera = fallarSoloLaPrimera;
    if (primera != null) {
      fallarSoloLaPrimera = null;
      throw primera;
    }
    final falla = fallar;
    if (falla != null) throw falla;
    return BajaConfirmada(bajaEn: _ahora().toUtc(), yaEstaba: yaEstaba);
  }
}
