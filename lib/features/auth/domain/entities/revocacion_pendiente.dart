import 'package:equatable/equatable.dart';

/// La sesión de un cierre de sesión sin conexión que todavía falta revocar en el servidor
/// (HU-AUTH-006, «Logout sin conexión»): el token con el que se revoca y la cuenta a la que
/// pertenece (para el log). Es lo único que el teléfono guarda del cierre: ni correo ni nombre.
final class RevocacionPendiente extends Equatable {
  const RevocacionPendiente({required this.usuarioId, required this.accessToken});

  final String usuarioId;

  /// El token vigente al cerrar la sesión (secreto: solo vive en el almacén seguro).
  final String accessToken;

  @override
  List<Object?> get props => [usuarioId, accessToken];
}
