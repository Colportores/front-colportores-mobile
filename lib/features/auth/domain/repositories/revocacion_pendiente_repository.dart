import '../entities/revocacion_pendiente.dart';

/// Las revocaciones del JWT que los cierres de sesión sin conexión dejaron pendientes (HU-AUTH-006,
/// front-colportores-mobile#854 y #856): viven en el almacén seguro para sobrevivir a que se cierre la
/// app, y cada una se quita cuando el servidor la atiende (o la rechaza, porque reintentar no cambia
/// nada). Es una **lista**: dos cierres sin señal seguidos, de cuentas distintas, dejan dos.
///
/// Nunca lanza: si el almacén falla, leer devuelve `null` y agregar o quitar quedan en el log.
/// Las operaciones se ejecutan **en el orden en que se piden**: un agregado seguido de un quitado
/// deja la revocación quitada, aunque el agregado no haya terminado.
abstract interface class RevocacionPendienteRepository {
  /// Las revocaciones guardadas. Una lista vacía es «no hay ninguna» (o el valor guardado está mal
  /// formado y no hay nada que recuperar de él). **`null` es «no se pudo leer»**: el almacén falló
  /// y puede haber alguna guardada, así que quien llama tiene que volver a mirar más tarde.
  Future<List<RevocacionPendiente>?> leer();

  /// Suma [pendiente] a las guardadas. Si ya hay una con el mismo token no la repite.
  Future<void> agregar(RevocacionPendiente pendiente);

  /// Quita [pendiente] (la que tiene su mismo token) de las guardadas.
  Future<void> quitar(RevocacionPendiente pendiente);
}
