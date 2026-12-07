import '../../../../core/secure_storage/envoltorio_dek.dart';

/// Trae del Drive de la persona **solo** las copias de la llave que viajan con el respaldo (los
/// envoltorios de la DEK, ADR-006), no el respaldo (HU-AUTH-009, «Base cerrada»; vista 13 B·03).
///
/// Lo usa «Recuperar mis datos» cuando el almacén seguro perdió la DEK y la copia del teléfono falta
/// o está dañada: como la DEK se perdió no se sabe cuál es la llave de este teléfono, así que trae
/// **todas** las copias que hay; quien llama las prueba con la contraseña contra la base del
/// teléfono. No necesita la DB abierta. Nunca lanza: todo lo que puede pasar sale como un resultado.
abstract interface class BuscadorDeLaCopiaDeLaLlave {
  Future<BusquedaDeLaCopia> buscar();
}

/// Qué encontró la búsqueda de la copia de la llave.
sealed class BusquedaDeLaCopia {
  const BusquedaDeLaCopia();
}

/// Las copias que se pudieron leer ([copias], puede estar vacía si todas están dañadas) y cuántas se
/// descartaron por dañadas o por ser de una versión más nueva de la app ([descartadas]).
final class CopiasDeLaLlaveEnDrive extends BusquedaDeLaCopia {
  const CopiasDeLaLlaveEnDrive(this.copias, {this.descartadas = 0});

  final List<EnvoltorioDek> copias;
  final int descartadas;
}

/// No hay un permiso de Drive vigente: hay que conectarlo (vista 13 B·04).
final class CopiaSinPermisoDeDrive extends BusquedaDeLaCopia {
  const CopiaSinPermisoDeDrive();
}

/// Sin conexión (vista 13 B·11).
final class CopiaSinConexion extends BusquedaDeLaCopia {
  const CopiaSinConexion();
}

/// Falló por otra razón; se puede reintentar.
final class CopiaBusquedaFallida extends BusquedaDeLaCopia {
  const CopiaBusquedaFallida();
}
