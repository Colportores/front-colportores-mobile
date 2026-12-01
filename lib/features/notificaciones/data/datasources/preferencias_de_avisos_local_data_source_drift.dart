import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../../domain/entities/avisos_del_servidor.dart';

/// Lee y escribe las preferencias de avisos de la colportora en `preferencia_de_avisos` de la DB cifrada
/// (backend-supabase 0207, #313, «Avisos s/red» de Cristian, 24/11, HU-NOT-004).
///
/// Una fila por persona, que baja con el pull y sube con el push: **cambiar un aviso no necesita conexión**. El
/// cambio queda en el teléfono al instante y su `update` queda en la cola de sync (contrato-sync-engine §3:
/// [EncoladorSync] se llama adentro de la transacción, así que la fila y su job entran juntos o ninguno).
/// El servidor mantiene la misma copia en `usuario.notif_preferences`, que es lo que lee para mandar los avisos.
///
/// - La fila es la de [_usuarioId]; si la sesión no la da (`null`), la única fila que tenga el teléfono (el pull
///   baja solo la propia).
/// - **Si la fila todavía no bajó** (el teléfono no terminó su primera sincronización) el cambio se guarda igual,
///   **a la espera**, en `preferencia_de_avisos_pendiente`: qué interruptor y a qué valor, uno por clave (el último
///   gana). No se encola nada todavía: en el servidor la fila existe siempre (se crea con la persona, backend 0207),
///   pero un `insert` se descarta y un `update` con la versión 0 lo pisa el motor (§5.4), así que se espera a la
///   versión que baje. [leer] muestra lo que la persona dejó (los valores de siempre con sus cambios encima) y
///   [aplicarPendientes], cuando baja la fila, los aplica encima de lo que trajo el servidor y encola un `update`
///   normal (decisión de Cristian, 30/11, «Avisos antes»: «Guardar y aplicar después»; #783).
/// - Con dos cambios seguidos, cada uno encola su `update` con la versión que la fila tenía.
final class PreferenciasDeAvisosLocalDataSourceDrift {
  PreferenciasDeAvisosLocalDataSourceDrift(
    this._db, {
    required this._encolador,
    required this._usuarioId,
    DateTime Function()? ahora,
  }) : _ahora = ahora ?? DateTime.now;

  final AppDatabase _db;
  final EncoladorSync _encolador;

  /// El id de la persona con la sesión iniciada, o `null` si no se sabe.
  final String? Function() _usuarioId;
  final DateTime Function() _ahora;

  /// Lo guardado: el objeto de las preferencias, o `null` si la fila no existe todavía o no tiene nada
  /// guardado (valores de siempre).
  ///
  /// Con cambios a la espera de que baje la fila ([_pendientes]), van encima: lo que la persona dejó es lo que ve.
  Future<Map<String, Object?>?> leer() async {
    final fila = await _fila();
    final pendientes = await _pendientes();
    if (pendientes.isEmpty) return fila?.notifPreferences;
    return {...?fila?.notifPreferences, ...pendientes};
  }

  /// Reemplaza lo guardado por [preferencias] entero y encola el cambio. Si la fila de la persona todavía no bajó,
  /// guarda a la espera lo que la persona cambió respecto de lo que [leer] le muestra (sin encolar nada).
  Future<void> guardar(Map<String, Object?> preferencias) => _db.transaction(() async {
    final ahora = _ahora().toUtc();
    final existente = await _fila();
    if (existente != null) {
      await (_db.update(_db.preferenciasDeAvisos)..where((f) => f.id.equals(existente.id))).write(
        PreferenciasDeAvisosCompanion(
          notifPreferences: Value(preferencias),
          updatedAt: Value(ahora),
        ),
      );
      await _encolador.encolar(
        'preferencia_de_avisos',
        OperacionSync.update,
        _payload(
          id: existente.id,
          preferencias: preferencias,
          creada: existente.createdAt,
          actualizada: ahora,
          creadaPor: existente.createdBy,
          version: existente.syncVersion,
        ),
      );
      // Lo que quedara a la espera (la fila bajó y todavía no se aplicó) ya va en [preferencias]: salió de [leer].
      await _db.delete(_db.preferenciasDeAvisosPendientes).go();
      return;
    }
    await _guardarAlaEspera(preferencias, ahora);
  });

  /// Cuando baja la fila de la persona: aplica los cambios a la espera encima de lo que trajo el servidor, deja
  /// la fila resultante y encola un `update` normal sobre la versión que bajó; después borra los pendientes.
  /// Todo en una transacción (la fila, su trabajo y el borrado entran juntos o ninguno). Devuelve `true` si había
  /// algo a la espera y la fila ya está; sin fila todavía, no toca nada y los pendientes siguen esperando.
  ///
  /// Solo se aplica lo que la persona cambió (cada clave a su último valor): ni los valores del servidor que no
  /// tocó ni las claves que esta versión no conoce se pierden. Si lo que la persona dejó ya es lo que trajo el
  /// servidor, no hay nada que subir.
  Future<bool> aplicarPendientes() => _db.transaction(() async {
    final pendientes = await _pendientes();
    final aLaEspera = await _db.select(_db.preferenciasDeAvisosPendientes).get();
    if (aLaEspera.isEmpty) return false;
    final existente = await _fila();
    if (existente == null) return false;
    final actuales = existente.notifPreferences ?? const <String, Object?>{};
    final nuevas = {...actuales, ...pendientes};
    if (pendientes.isNotEmpty && !_iguales(actuales, nuevas)) {
      final ahora = _ahora().toUtc();
      await (_db.update(_db.preferenciasDeAvisos)..where((f) => f.id.equals(existente.id))).write(
        PreferenciasDeAvisosCompanion(notifPreferences: Value(nuevas), updatedAt: Value(ahora)),
      );
      await _encolador.encolar(
        'preferencia_de_avisos',
        OperacionSync.update,
        _payload(
          id: existente.id,
          preferencias: nuevas,
          creada: existente.createdAt,
          actualizada: ahora,
          creadaPor: existente.createdBy,
          version: existente.syncVersion,
        ),
      );
    }
    await _db.delete(_db.preferenciasDeAvisosPendientes).go();
    return true;
  });

  /// Deja a la espera lo que [preferencias] cambió respecto de lo que [leer] muestra: una fila por clave conocida
  /// (el último valor gana). Compara contra lo que la persona ve, así volver un interruptor a su valor de siempre
  /// también queda guardado (el servidor puede tenerlo en otro).
  Future<void> _guardarAlaEspera(Map<String, Object?> preferencias, DateTime ahora) async {
    final visto = AvisosDelServidor.desdeJson(await leer()).aJson();
    for (final MapEntry(key: clave, value: valor) in preferencias.entries) {
      if (!AvisosDelServidor.esCambioValido(clave, valor) || visto[clave] == valor) continue;
      await _db
          .into(_db.preferenciasDeAvisosPendientes)
          .insertOnConflictUpdate(
            PreferenciasDeAvisosPendientesCompanion.insert(
              clave: clave,
              valor: jsonEncode(valor),
              updatedAt: ahora,
            ),
          );
    }
  }

  /// Lo que está a la espera, ya validado: clave → valor. Una fila que no se entiende (otra versión de la app,
  /// un valor que no es de esa clave) se ignora y se borra al aplicar: nunca se sube algo que no se sabe leer.
  Future<Map<String, Object?>> _pendientes() async {
    final filas = await _db.select(_db.preferenciasDeAvisosPendientes).get();
    final salida = <String, Object?>{};
    for (final f in filas) {
      try {
        final valor = jsonDecode(f.valor);
        if (AvisosDelServidor.esCambioValido(f.clave, valor)) salida[f.clave] = valor;
      } on FormatException {
        continue;
      }
    }
    return salida;
  }

  static bool _iguales(Map<String, Object?> a, Map<String, Object?> b) =>
      a.length == b.length && a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);

  Future<PreferenciaDeAvisosFila?> _fila() async {
    final id = _usuarioId();
    final consulta = _db.select(_db.preferenciasDeAvisos)..where((f) => f.deletedAt.isNull());
    if (id != null && id.isNotEmpty) {
      return (consulta..where((f) => f.id.equals(id))).getSingleOrNull();
    }
    final filas = await consulta.get();
    return filas.length == 1 ? filas.single : null;
  }

  /// La fila entera con los nombres del cloud (la `sync_version` esperada de un `update` sale de acá).
  static Map<String, Object?> _payload({
    required String id,
    required Map<String, Object?> preferencias,
    required DateTime creada,
    required DateTime actualizada,
    required String? creadaPor,
    required int version,
  }) => {
    'id': id,
    'notif_preferences': preferencias,
    'created_at': creada.toUtc().toIso8601String(),
    'updated_at': actualizada.toUtc().toIso8601String(),
    'created_by': creadaPor,
    'deleted_at': null,
    'sync_version': version,
  };
}
