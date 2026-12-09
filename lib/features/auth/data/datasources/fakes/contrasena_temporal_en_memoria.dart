import '../auth_remote_data_source.dart';
import '../contrasena_temporal_remote_data_source.dart';

/// [ContrasenaTemporalRemoteDataSource] para tests y demo sin backend: ninguna cuenta tiene que
/// cambiar la contraseña salvo las de [debenCambiar]. Con [falla] puesta, [debeCambiar] la lanza.
final class ContrasenaTemporalEnMemoria implements ContrasenaTemporalRemoteDataSource {
  ContrasenaTemporalEnMemoria({Set<String>? debenCambiar}) : debenCambiar = {...?debenCambiar};

  /// Las cuentas con la marca puesta.
  final Set<String> debenCambiar;

  /// Lo que lanza la próxima lectura (y las siguientes), si no es `null`.
  AuthRemoteException? falla;

  /// Cuántas veces se leyó.
  int lecturas = 0;

  @override
  Future<bool> debeCambiar(String usuarioId) async {
    lecturas++;
    if (falla case final f?) throw f;
    return debenCambiar.contains(usuarioId);
  }
}
