import 'package:equatable/equatable.dart';

/// Qué dice el almacén seguro sobre la inicialización de la DB local (HU-AUTH-009).
enum MarcaDbLocal {
  /// El dispositivo completó la creación de la DB.
  puesta,

  /// No hay marca: primer login, una inicialización que quedó a mitad de camino, o un almacén que
  /// perdió todo (ver `InicializarDbLocalUseCase` para cómo se distinguen con la DB en disco).
  ausente,

  /// El almacén no respondió o lo guardado no se puede interpretar. Con la DB en disco no se sabe
  /// si tiene datos: rige la recuperación guiada de ADR-006, nunca "dispositivo nuevo".
  ilegible,
}

/// Lo que hay en este dispositivo antes de abrir la DB local cifrada (HU-AUTH-009, ADR-006).
///
/// Junta cosas que se guardan en lugares distintos y **se desincronizan**: la marca de
/// inicialización vive en el almacén seguro, el archivo SQLCipher y el envoltorio por contraseña en
/// disco. En iOS el Keychain sobrevive a la desinstalación de la app y los archivos no, así que
/// tras reinstalar puede haber marca sin archivo. Por eso el flujo mira todo antes de elegir camino.
final class EstadoDbLocal extends Equatable {
  const EstadoDbLocal({
    required this.marca,
    required this.archivoExiste,
    required this.envoltorioExiste,
    this.envoltorioDesactualizadoPara,
    this.abierta = false,
    this.envoltorioDanado = false,
  });

  final MarcaDbLocal marca;

  /// Si el archivo SQLCipher existe en disco. No dice nada de si la DEK lo abre.
  final bool archivoExiste;

  /// Si hay una DEK envuelta con la contraseña en este equipo. No dice si se puede abrir.
  final bool envoltorioExiste;

  /// Con envoltorio: el `usuario_id` de un cambio de contraseña (HU-AUTH-005) que empezó y no
  /// llegó a re-envolver la DEK (#125), así que el envoltorio puede estar hecho con una contraseña
  /// que ya no es la de esa cuenta. Lo renueva el próximo login con contraseña **de esa cuenta**.
  /// `null` si no hay envoltorio o no está desactualizado.
  final String? envoltorioDesactualizadoPara;

  /// Si la DB ya está abierta en esta sesión: otro flujo la inicializó antes (ver `TurnoDbLocal`).
  final bool abierta;

  /// Con [envoltorioExiste]: el archivo del envoltorio no se puede leer del disco o no es un
  /// envoltorio válido (ADR-006, «Qué cuenta como copia dañada»). Uno de una versión posterior de
  /// la app **no** cuenta como dañado. Sin la contraseña no se sabe más: si abre con ella recién se
  /// sabe al pedirla.
  final bool envoltorioDanado;

  /// Si el envoltorio quedó desactualizado ([envoltorioDesactualizadoPara]).
  bool get envoltorioDesactualizado => envoltorioDesactualizadoPara != null;

  /// La copia de la llave (el envoltorio por contraseña) falta o está dañada (HU-AUTH-009, «Copia
  /// llave» y «Base cerrada»; ADR-006). Con la DB abierta se rehace con la contraseña confirmada
  /// por el servidor (`RehacerCopiaDeLaLlaveUseCase`); con el almacén sin la DEK, la base no abre
  /// con la copia del teléfono y la recuperación prueba la que viaja con el respaldo de Drive.
  bool get copiaDeLaLlaveCaida => !envoltorioExiste || envoltorioDanado;

  @override
  List<Object?> get props => [
    marca,
    archivoExiste,
    envoltorioExiste,
    envoltorioDesactualizadoPara,
    abierta,
    envoltorioDanado,
  ];
}
