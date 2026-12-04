import 'package:drift/drift.dart';

import '../../../../core/database/fecha_utc_converter.dart';

/// Eventos del `audit_log` local. La baja de una ubicación (HU-UBI-005), la edición de una persona
/// (HU-UBI-010); «marcar como duplicado»
/// (`duplicado_de_A`, HU-UBI-006) y la justificación de «Crear igual» (HU-UBI-001, #282) escriben acá
/// con su propio evento.
abstract final class EventoAuditoriaLocal {
  /// La baja de una ubicación, con el motivo que eligió el colportor.
  static const ubicacionBaja = 'ubicacion_baja';

  /// Se modificó el nombre, el apellido o el teléfono de una persona (HU-UBI-010). Lleva solo el `uuid`
  /// de la persona: nunca el valor viejo ni el nuevo (son datos personales, R-UB01) y sin motivo.
  static const personaModificada = 'persona_modificada';

  /// La unión de duplicados que puso la baja `duplicado_de_<A>` de esta ubicación (B) se deshizo
  /// porque el servidor rechazó su trabajo (#679): `uuid` es B, `motivo` el código del rechazo
  /// (`UB003`…) y `creado_en` el instante en que se deshizo. Desde ahí la marca de la unión ya no
  /// cuenta como motivo de una baja de B.
  static const ubicacionUnionDeshecha = 'ubicacion_union_deshecha';

  /// La justificación de «Crear igual» (HU-UBI-001, #282): `uuid` es el `id` de la ubicación nueva
  /// (o la que se está editando y se deja igual, HU-UBI-004), `motivo` lo que escribió el colportor y
  /// `creado_en` el `updated_at` con que quedó guardada. Solo local: no se sincroniza.
  static const ubicacionCrearIgual = 'ubicacion_crear_igual';

  /// La baja de una persona (HU-UBI-011), con su motivo si lo hay. `uuid` es el `id` de la persona y
  /// `creado_en` el mismo instante que su `deleted_at`.
  static const personaBaja = 'persona_baja';

  /// El toque en «Llamar» de la ficha de una persona (HU-UBI-009, `click_to_call`). `uuid` es el `id`
  /// de la persona; **nunca** el número ni nada de sus datos. Sin motivo. Solo local.
  static const clickToCall = 'click_to_call';

  /// Una agenda modificada (HU-VIS-003, «Audit log local»): `uuid` es el `id` de la agenda y
  /// `creado_en` el instante del cambio. Sin motivo: la nota y la hora son datos de la persona y no
  /// se copian acá.
  static const agendaModificada = 'agenda_modificada';

  /// Una venta con el total cambiado a mano (HU-VEN-001, S38): `uuid` es el `id` de la venta,
  /// `creado_en` el instante de la venta y `motivo` la diferencia (`diferencia_centavos:-40000`, el
  /// cobrado menos el calculado). El texto que escribió la colportora no se copia acá: viaja con la
  /// venta (`motivo_monto_manual`).
  static const ventaMontoManual = 'venta_monto_manual';

  /// Una devolución registrada (HU-VEN-004, «`audit_log_local` con el motivo siempre»): `uuid` es el
  /// `id` de la devolución, `creado_en` su `fecha_devolucion` y `motivo` el que escribió la colportora
  /// (`null` si no lo dijo, el campo es opcional). La fila se escribe **siempre**, con o sin motivo,
  /// en la misma transacción que la devolución. Solo local: el `audit_log` de la nube deja su propio
  /// evento (`devolucion_registrada`, migración 0121) y no copia el texto.
  static const devolucionRegistrada = 'devolucion_registrada';

  /// Un depósito de efectivo registrado (HU-CTA-004, «Audit log local»): `uuid` es el `id` del depósito
  /// y `creado_en` el instante en que se registró. Sin motivo: el monto, el destino y el ticket viajan
  /// en el depósito mismo y no se copian acá.
  static const depositoRegistrado = 'deposito_registrado';

  /// Un ticket de tarjeta o de depósito registrado (HU-COB-007, «Audit log local»): `uuid` es el `id` del
  /// ticket y `creado_en` el instante en que se registró. Sin motivo: el monto, la autorización y la
  /// tarjeta viajan en el ticket mismo y no se copian acá.
  static const ticketRegistrado = 'ticket_registrado';

  /// La verificación semanal del backup en Drive encontró la cadena entera (HU-SYNC-009). `uuid` es
  /// [uuidBackup] y `creado_en` el instante de la verificación. Sin motivo.
  static const backupIntegridadOk = 'backup_integrity_ok';

  /// La verificación encontró un problema y se regenera la base (HU-SYNC-009). `motivo` son los
  /// problemas por nombre (`corrupt`, `brokenLink`…), nunca contenido del backup.
  static const backupIntegridadProblema = 'backup_integrity_problem';

  /// Un cobro anulado (HU-COB-006, «Audit log»): `uuid` es el `id` del cobro, `creado_en` la hora de la
  /// anulación (el mismo `anulado_at` del cobro) y `motivo` lo que se eligió: el texto que escribió la
  /// colportora con «Otro» («Justificar», solo local) o, con otro motivo, el de la lista. Nunca el monto
  /// ni el nombre del cliente.
  static const cobroAnulado = 'cobro_anulado';

  /// Un cobro corregido (HU-COB-006, vista 30 C, «Audit log»): `uuid` es el `id` del cobro y `creado_en` la hora
  /// de la corrección (el mismo `corregido_at` del cobro). Sin motivo (una corrección no lo lleva, decisión
  /// «Cobro fijo» de Cristian, 27/10) y sin monto ni nombre del cliente.
  static const cobroCorregido = 'cobro_corregido';

  /// El servidor rechazó la corrección de un cobro y el teléfono lo devolvió a como estaba (HU-COB-006, 30C-09):
  /// `uuid` es el `id` del cobro, `creado_en` el instante en que se deshizo y `motivo` el código del rechazo
  /// (`CB007`, `CB008`, `CB009`…). Solo local.
  static const cobroCorreccionRechazada = 'cobro_correccion_rechazada';

  /// El `uuid` de los eventos del backup: no hay una fila afectada, es el backup en su conjunto.
  static const uuidBackup = 'backup';

  /// Una push remota se descartó porque traía un campo que no es un tipo de evento ni un UUID
  /// (HU-NOT-003, R-NO02). `uuid` es [uuidPush] y `motivo` los NOMBRES de los campos separados por
  /// coma, nunca sus valores. Solo local.
  static const pushDatosPersonales = 'push_pii_detected';

  /// El `uuid` de los eventos de las push: no hay una fila afectada, es la push recibida.
  static const uuidPush = 'push';
}

/// Tabla `audit_log` de la DB local cifrada: la auditoría del dispositivo (R-UB09; las HU la llaman
/// `audit_log_local` para distinguirla del `audit_log` cloud de HU-ADM-007).
///
/// **Solo local**: no tiene tabla en el cloud ni entra al sync, y no se borra con las ubicaciones.
/// [motivo] puede ser texto libre del colportor, así que **nunca** va a los logs ni a la telemetría
/// (esquema-datos, «`audit_log` local»). Una fila por evento: [evento] dice qué pasó, [uuid] a qué fila
/// ([Ubicaciones.id], por ejemplo) y [creadoEn] cuándo, con la misma marca que la columna de la fila
/// afectada (la de la baja es `ubicacion.deleted_at`): así la Lista encuentra el motivo de la baja
/// vigente sin confundirlo con el de una baja anterior ya reactivada.
@DataClassName('AuditLogFila')
@TableIndex(name: 'audit_log_evento_uuid_idx', columns: {#evento, #uuid})
class AuditLogLocal extends Table {
  @override
  String get tableName => 'audit_log';

  IntColumn get id => integer().autoIncrement()();

  /// Qué pasó: ver [EventoAuditoriaLocal].
  TextColumn get evento => text()();

  /// El `id` de la fila afectada.
  TextColumn get uuid => text()();

  /// El motivo, si el evento lo tiene. Texto del colportor: no sale de la DB hacia logs ni telemetría.
  TextColumn get motivo => text().nullable()();

  IntColumn get creadoEn => integer().map(const FechaUtcConverter())();
}
