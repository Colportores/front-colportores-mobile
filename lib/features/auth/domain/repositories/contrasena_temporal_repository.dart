import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';

/// Si la cuenta tiene que cambiar la contraseña temporal antes de usar la app (#861).
///
/// La autoridad es el servidor (`usuario.debe_cambiar_contrasena`). El teléfono guarda una copia
/// para que cerrar y reabrir la app sin conexión no saltee el cambio.
abstract interface class ContrasenaTemporalRepository {
  /// La copia guardada en el teléfono: `true` (tiene que cambiarla), `false` (el servidor ya dijo
  /// que no hace falta) o `null` (no se sabe: nunca contestó para esta cuenta, o no se puede leer).
  /// Nunca falla.
  Future<bool?> marcaLocal(String usuarioId);

  /// Le pregunta al servidor y, si contesta, deja la copia del teléfono igual a lo que dijo.
  Future<Either<Failure, bool>> consultarServidor(String usuarioId);

  /// La contraseña ya cambió: la copia del teléfono pasa a «no hace falta» (el servidor apaga la
  /// suya solo). Nunca falla: si no se puede escribir, la próxima consulta al servidor la corrige.
  Future<void> olvidarMarca(String usuarioId);
}
