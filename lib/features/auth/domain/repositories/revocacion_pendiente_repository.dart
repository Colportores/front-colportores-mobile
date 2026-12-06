import '../entities/revocacion_pendiente.dart';

/// La revocación del JWT que un cierre de sesión sin conexión dejó pendiente (HU-AUTH-006,
/// front-colportores-mobile#854): vive en el almacén seguro para sobrevivir a que se cierre la app, y
/// se borra cuando el servidor la atiende (o la rechaza, porque reintentar no cambia nada).
///
/// Nunca lanza: si el almacén falla, leer devuelve `null` y escribir o borrar quedan en el log.
/// Las operaciones se ejecutan **en el orden en que se piden**: un guardado seguido de un borrado
/// deja la revocación borrada, aunque el guardado no haya terminado.
abstract interface class RevocacionPendienteRepository {
  /// La revocación guardada, o `null` si no hay (o no se pudo leer, o el valor está mal formado).
  Future<RevocacionPendiente?> leer();

  /// Guarda [pendiente], reemplazando la anterior.
  Future<void> guardar(RevocacionPendiente pendiente);

  /// Olvida la revocación.
  Future<void> borrar();
}
