import '../entities/borrado_por_terminar.dart';

/// La marca «baja confirmada, falta borrar el teléfono» de «Eliminar mi cuenta» (HU-AUTH-013,
/// seguimiento #806; decisión del agente de decisiones, 01/12, P2 de #791: nunca un callejón sin
/// salida), guardada en el teléfono fuera de la sesión.
///
/// La escribe el caso de uso apenas el servidor confirma la baja y **antes** de tocar el teléfono, y
/// la borra al final, con el teléfono borrado y la sesión cerrada. Con ella puesta, la app abre
/// directamente en «Terminar el borrado», que no pide conexión ni sesión.
///
/// Nunca lanza: si el almacén falla, leer devuelve `null` y guardar o borrar quedan en el log (la
/// baja ya salió: que no se pueda recordar no frena el borrado).
abstract interface class BorradoPorTerminarRepository {
  /// La marca guardada, o `null` si no hay (o no se pudo leer).
  Future<BorradoPorTerminar?> leer();

  /// Lo último que se leyó o se guardó, sin esperar: es lo que mira la raíz de la app al abrir (se
  /// lee una vez, antes de la primera pantalla). `null` si no hay o todavía no se leyó.
  BorradoPorTerminar? get ultimaConocida;

  /// Guarda la marca, reemplazando la anterior.
  Future<void> guardar(BorradoPorTerminar borrado);

  /// Olvida la marca.
  Future<void> borrar();
}
