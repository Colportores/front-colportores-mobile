import 'package:equatable/equatable.dart';

/// Lo que hay guardado en este teléfono, para el resumen previo al borrado (HU-AUTH-010) y la
/// advertencia previa al cierre de sesión (HU-AUTH-006). Solo cantidades: nunca datos de clientes.
final class ResumenDatosLocales extends Equatable {
  const ResumenDatosLocales({
    required this.personas,
    required this.visitas,
    required this.operacionesSinSincronizar,
    required this.hayBackupEnDrive,
    this.fotosDeTicketsSinSubir = 0,
  });

  /// Personas registradas localmente.
  final int personas;

  /// Visitas registradas localmente.
  final int visitas;

  /// Cambios que todavía no se subieron al servidor: borrar los pierde (HU-AUTH-010: "las
  /// operaciones encoladas no se subirán"). `null` si no se pudo contar (la DB existe pero no se
  /// puede leer): **bloquea el borrado igual que si hubiera pendientes** (decisión de Cristian del
  /// 29/09, vista 19): sin saber si se pierde algo, no se borra; se reintenta el conteo.
  final int? operacionesSinSincronizar;

  /// Si existe un backup en Drive (`appDataFolder`) que el borrado podría incluir.
  final bool hayBackupEnDrive;

  /// Fotos de tickets que todavía no subieron (la cola de fotos las sube sola con conexión). Hoy solo
  /// las mira «Eliminar mi cuenta» (HU-AUTH-013): sin la foto, la coordinadora rechaza el ticket.
  final int fotosDeTicketsSinSubir;

  @override
  List<Object?> get props => [
    personas,
    visitas,
    operacionesSinSincronizar,
    hayBackupEnDrive,
    fotosDeTicketsSinSubir,
  ];
}

/// Cómo terminó un borrado de datos locales que llegó a borrar lo del teléfono (HU-AUTH-010).
/// Los datos locales **nunca** se restauran por una falla en Drive.
enum ResultadoBorradoDatosLocales {
  /// Se borró todo lo pedido.
  completo,

  /// Se borraron los datos locales, pero Drive no respondió por falta de red.
  backupDriveNoBorradoSinConexion,

  /// Se borraron los datos locales, pero Drive falló por otro motivo.
  backupDriveNoBorrado,
}
