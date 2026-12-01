/// Qué trabajos de la cola de sync son de una confirmación de lo recibido (HU-STK-009) que el servidor
/// rechazó y que la colportora ya **reemplazó por una nueva** con «Volver a confirmar» (#812). Siguen
/// rechazados y a la vista, pero **no se reintentan**: mandarían de nuevo la hora y el conteo de antes, que
/// el servidor rechaza otra vez (o `RC001` si la nueva ya entró). Es lo mismo que se decidió para las uniones
/// deshechas (#688 P1: lo superado no vuelve a la cola); decisión del 01/12 sobre el QA de #813 (P1).
abstract interface class ConfirmacionesSuperadasRepository {
  /// Los `id` de trabajo (los de `sync_queue`) de las confirmaciones rechazadas y superadas.
  Future<Set<String>> trabajos();
}

/// Sin confirmaciones que cuidar (no hay DB local abierta, o un test que no las usa).
final class SinConfirmacionesSuperadas implements ConfirmacionesSuperadasRepository {
  const SinConfirmacionesSuperadas();

  @override
  Future<Set<String>> trabajos() async => const <String>{};
}
