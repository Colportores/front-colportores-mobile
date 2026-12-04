import 'package:equatable/equatable.dart';

/// «Eliminar mi cuenta» (HU-AUTH-013) cuando el servidor ya confirmó la baja y el teléfono todavía no
/// terminó de borrarse (seguimiento #806): la persona ya no puede entrar con esa cuenta, así que lo
/// único que le queda es terminar el borrado de este teléfono.
final class BorradoPorTerminar extends Equatable {
  const BorradoPorTerminar({required this.incluirBackupDrive});

  /// La persona pidió borrar también el backup en Drive al confirmar la baja. Se recuerda para no
  /// decidir por ella después de que la app se cerró: sin esta elección el backup no se toca.
  final bool incluirBackupDrive;

  @override
  List<Object?> get props => [incluirBackupDrive];
}
