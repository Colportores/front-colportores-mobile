import '../../../../core/database/app_database.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../datasources/preferencias_de_avisos_local_data_source_drift.dart';

/// Aplica los cambios de avisos que la colportora hizo **antes de que bajara su fila** de
/// `preferencia_de_avisos` (decisión de Cristian, 30/11, «Avisos antes»: «Guardar y aplicar después»; #783,
/// seguimiento de #769).
///
/// Caso: Diego instala la app, se queda sin señal antes de que termine la primera sincronización y apaga
/// «Tickets» en Configuración › Notificaciones. El cambio queda guardado en el teléfono, a la espera. Cuando el
/// pull baja su fila, este paso aplica el cambio encima de lo que trajo el servidor (sin tocar lo que Diego no
/// cambió) y encola un `update` normal sobre la versión que bajó.
///
/// Corre **después** de que el delta se confirmó (`DriftLocalStore`) y en cada delta con filas, no solo en el que
/// trae la fila de avisos: si una vez no pudo (la base ocupada), la próxima sincronización lo reintenta y los
/// cambios siguen a la espera (y a la vista de la persona) hasta entonces.
///
/// **No lanza**: si algo falla el delta ya está aplicado y el watermark avanzó. Se anota en el log, sin datos.
final class AvisosPendientesAlBajar {
  /// [_encolador] se pasa como `encolador:`.
  AvisosPendientesAlBajar(this._db, {required this._encolador});

  final AppDatabase _db;
  final EncoladorSync _encolador;

  /// Recibe las filas del delta; no las necesita: mira si hay algo a la espera y si la fila de la persona ya está.
  Future<void> call(Map<String, List<Map<String, Object?>>> filas) async {
    try {
      // La fila es la única que tiene el teléfono (el pull baja solo la propia): sin sesión a mano alcanza.
      await PreferenciasDeAvisosLocalDataSourceDrift(
        _db,
        encolador: _encolador,
        usuarioId: () => null,
      ).aplicarPendientes();
    } on Object catch (e, st) {
      AppLogger.instance.error(
        LogModulo.sync,
        'AVISOS_PENDIENTES_FAIL',
        'no se pudieron aplicar los cambios de avisos a la espera de que baje la fila',
        const {},
        e,
        st,
      );
    }
  }
}
