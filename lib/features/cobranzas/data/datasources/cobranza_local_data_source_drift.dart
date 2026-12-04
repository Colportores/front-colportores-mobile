import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/domain/entities/auditoria.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../../mapa/data/datasources/audit_log_table.dart';
import '../../../mapa/domain/services/house_status_updater.dart';
import '../../../ventas/data/datasources/estado_de_devolucion.dart';
import '../../../ventas/data/models/venta_model.dart';
import '../../../ventas/domain/entities/venta_para_devolver.dart' show CuentaDeLaVenta;
import '../../../ventas/domain/services/reglas_de_venta.dart';
import '../../domain/entities/cobranza.dart';
import '../../domain/entities/cuota.dart';
import '../../domain/entities/detalle_del_cobro.dart';
import '../../domain/entities/venta_con_saldo.dart';
import '../models/cobranza_model.dart';
import 'cobranza_correcciones_table.dart';
import 'cobro_valido.dart';
import 'cuotas_local_data_source_drift.dart';

/// La persistencia rechazó el cobro: el repositorio la traduce a un `Failure`.
sealed class CobroRechazadoException implements Exception {
  const CobroRechazadoException();
}

/// El cobro es mayor que lo que debe la venta.
final class CobroMayorAlSaldoException extends CobroRechazadoException {
  const CobroMayorAlSaldoException({required this.saldoCentavos});

  final int saldoCentavos;

  @override
  String toString() => 'CobroMayorAlSaldoException';
}

/// La venta del cobro no está en el teléfono (o está dada de baja).
final class CobroSinVentaException extends CobroRechazadoException {
  const CobroSinVentaException();

  @override
  String toString() => 'CobroSinVentaException';
}

/// La fecha del cobro es anterior a la de la venta.
final class CobroFechaAnteriorException extends CobroRechazadoException {
  const CobroFechaAnteriorException();

  @override
  String toString() => 'CobroFechaAnteriorException';
}

/// El cobro que se quiere ver o anular no está en el teléfono, está dado de baja o es de otra cuenta.
final class CobroAusenteException extends CobroRechazadoException {
  const CobroAusenteException();

  @override
  String toString() => 'CobroAusenteException';
}

/// Pasaron más de 72 horas desde el cobro (HU-COB-006).
final class AnulacionFueraDePlazoException extends CobroRechazadoException {
  const AnulacionFueraDePlazoException();

  @override
  String toString() => 'AnulacionFueraDePlazoException';
}

/// El cobro ya quedó fijo: está anulado o el servidor rechazó una corrección (HU-COB-006, vista 30 C).
final class CobroFijoException extends CobroRechazadoException {
  const CobroFijoException();

  @override
  String toString() => 'CobroFijoException';
}

/// Pasaron más de 72 horas desde el cobro y ya no se corrige (HU-COB-006, 30C-11).
final class CorreccionFueraDePlazoException extends CobroRechazadoException {
  const CorreccionFueraDePlazoException();

  @override
  String toString() => 'CorreccionFueraDePlazoException';
}

/// El coordinador ya validó el ticket del cobro: no se corrige (HU-COB-006, 30C-10).
final class CorreccionConTicketValidadoException extends CobroRechazadoException {
  const CorreccionConTicketValidadoException();

  @override
  String toString() => 'CorreccionConTicketValidadoException';
}

/// El monto corregido pasa de lo que se puede cobrar en la venta (HU-COB-006, 30C-04).
final class CorreccionMayorAlSaldoException extends CobroRechazadoException {
  const CorreccionMayorAlSaldoException({required this.maximoCentavos});

  /// Este cobro más el saldo de la venta, en centavos.
  final int maximoCentavos;

  @override
  String toString() => 'CorreccionMayorAlSaldoException';
}

/// Una venta viva con sus cuentas ([CuentaDeLaVenta]) y a quién se le vendió.
final class VentaConCuenta {
  const VentaConCuenta({
    required this.ventaId,
    required this.espacioPersonaId,
    required this.fecha,
    required this.cuenta,
  });

  final String ventaId;

  /// El vínculo persona-espacio de la venta (de ahí sale el cliente).
  final String espacioPersonaId;

  /// Cuándo se hizo la venta.
  final DateTime fecha;
  final CuentaDeLaVenta cuenta;
}

/// Lee y escribe los cobros en las tablas `cobranza` y `venta` de la DB cifrada.
///
/// Cada escritura es **una transacción de Drift** (contrato-sync-engine §3: [EncoladorSync] se llama
/// adentro, así que si falla se revierte todo): el saldo se mide y el cobro se inserta en la misma
/// transacción, y Drift las serializa, así que dos cobros seguidos nunca suman más que la venta. El
/// color de la casa se recalcula también adentro (R-UB08).
final class CobranzaLocalDataSourceDrift {
  /// [_encolador] y [_estadoDeLasCasas] se pasan como `encolador:` y `estadoDeLasCasas:`.
  CobranzaLocalDataSourceDrift(
    this._db, {
    required this._encolador,
    required this._estadoDeLasCasas,
  }) : _cuotas = CuotasLocalDataSourceDrift(
         _db,
         encolador: _encolador,
         estadoDeLasCasas: _estadoDeLasCasas,
       );

  final AppDatabase _db;
  final EncoladorSync _encolador;
  final HouseStatusUpdater _estadoDeLasCasas;

  /// Las cuotas del plan de la venta: un cobro se aplica a la más próxima (HU-COB-004).
  final CuotasLocalDataSourceDrift _cuotas;

  /// Ver [CobranzaRepository.registrar]. Lanza una [CobroRechazadoException] si el cobro no entra.
  Future<CobroRegistrado> registrar(Cobranza cobro) => _db.transaction(() async {
    final existente = await (_db.select(
      _db.cobranzas,
    )..where((c) => c.id.equals(cobro.id))).getSingleOrNull();
    final venta = await (_db.select(
      _db.ventas,
    )..where((v) => v.id.equals(cobro.ventaId))).getSingleOrNull();
    if (venta == null || venta.deletedAt != null) throw const CobroSinVentaException();

    if (existente != null) {
      // Un segundo toque o un reintento con el mismo id: no se escribe nada y la respuesta dice lo
      // mismo que la primera.
      return CobroRegistrado(
        cobranza: _aCobranza(existente),
        venta: await _conSaldo(venta),
        yaEstaba: true,
      );
    }

    final antes = await _conSaldo(venta);
    if (cobro.montoCentavos > antes.saldoCentavos) {
      throw CobroMayorAlSaldoException(saldoCentavos: antes.saldoCentavos);
    }
    final diaDelCobro = ReglasDeVenta.diaDeMontevideo(cobro.fecha);
    if (diaDelCobro.isBefore(ReglasDeVenta.diaDeMontevideo(venta.fecha))) {
      throw const CobroFechaAnteriorException();
    }

    // El cobro no guarda a qué cuota va (decisión del 03/11, #608): qué cuotas cubrió se calcula con
    // los cobros y las cuotas (`RepartoDeCuotas.estadoDe`).
    await _db.into(_db.cobranzas).insert(_aFila(cobro));
    await _encolador.encolar('cobranza', OperacionSync.insert, CobranzaModel.toJson(cobro));
    // Las cuotas que este cobro cubre pasan a CUMPLIDA y suben por el motor, en la misma transacción.
    await _cuotas.cerrarLasCubiertas(venta.id, ahora: cobro.auditoria.updatedAt);
    await _recalcular(
      venta.espacioPersonaId,
      ahora: cobro.auditoria.updatedAt,
      colportorId: cobro.auditoria.createdBy ?? '',
    );

    return CobroRegistrado(cobranza: cobro, venta: await _conSaldo(venta));
  });

  // ---- Anular un cobro (HU-COB-006, #422) ---------------------------------------------------------

  /// Ver [AnulacionDeCobroRepository.detalle].
  Future<DetalleDelCobro?> detalle(String cobranzaId) async {
    final fila = await _cobroPorId(cobranzaId);
    if (fila == null || fila.deletedAt != null) return null;
    final venta = await (_db.select(
      _db.ventas,
    )..where((v) => v.id.equals(fila.ventaId))).getSingleOrNull();
    if (venta == null || venta.deletedAt != null) return null;
    return _detalleDe(fila, venta);
  }

  /// Ver [AnulacionDeCobroRepository.anular]. Lanza una [CobroRechazadoException] si no se puede.
  ///
  /// Una sola transacción (contrato-sync-engine §3): marca el cobro, lo encola con la fila entera, reabre
  /// las cuotas del plan que dejan de estar cubiertas (vuelven a `PROGRAMADA` y suben como cita), deja el
  /// evento en el `audit_log` local y recalcula el color de la casa. El saldo no se guarda: sale de
  /// [CobroValido], que ya no cuenta el cobro. Si algo falla, el cobro queda como estaba.
  Future<AnulacionHecha> anular({
    required String cobranzaId,
    required MotivoDeAnulacion motivo,
    required String colportorId,
    required DateTime ahora,
    String? justificacion,
  }) => _db.transaction(() async {
    final fila = await _cobroPorId(cobranzaId);
    if (fila == null || fila.deletedAt != null) throw const CobroAusenteException();
    final venta = await (_db.select(
      _db.ventas,
    )..where((v) => v.id.equals(fila.ventaId))).getSingleOrNull();
    if (venta == null || venta.deletedAt != null || venta.colportorId != colportorId) {
      throw const CobroAusenteException();
    }
    if (fila.anuladoAt != null) {
      // Un segundo toque o un reintento: no se escribe nada y la respuesta dice lo mismo que la primera.
      return AnulacionHecha(detalle: await _detalleDe(fila, venta), yaEstaba: true);
    }
    final instante = ahora.toUtc();
    if (instante.isAfter(fila.fecha.add(DetalleDelCobro.ventana))) {
      throw const AnulacionFueraDePlazoException();
    }

    // Las cuotas que los cobros cubren hoy, antes de que este deje de contar.
    final cubiertasAntes = await _cuotas.cubiertasPorLosCobros(venta.id);
    await (_db.update(_db.cobranzas)..where((c) => c.id.equals(cobranzaId))).write(
      CobranzasCompanion(
        anuladoAt: Value(instante),
        motivoAnulacion: Value(motivo.codigo),
        updatedAt: Value(instante),
      ),
    );
    final anulado = (await _cobroPorId(cobranzaId))!;
    await _encolador.encolar(
      'cobranza',
      OperacionSync.update,
      CobranzaModel.toJson(_aCobranza(anulado)),
    );
    // «Audit log» de la HU: solo el id del cobro y el motivo. Con «Otro» el motivo es lo que escribió la
    // colportora («Justificar»): se queda en el teléfono; nunca el monto ni el nombre del cliente.
    await _db
        .into(_db.auditLogLocal)
        .insert(
          AuditLogLocalCompanion.insert(
            evento: EventoAuditoriaLocal.cobroAnulado,
            uuid: cobranzaId,
            motivo: Value(motivo == MotivoDeAnulacion.otro ? justificacion : motivo.codigo),
            creadoEn: instante,
          ),
        );
    // Las cuotas que ese cobro cubría y ya no están cubiertas vuelven a «Programada» con su fecha y suben
    // con la anulación: la agenda y el saldo dicen lo mismo (decisión «Anular cuota», #769).
    await _cuotas.reabrirLasQueQuedaronSinCubrir(
      venta.id,
      cubiertasAntes: cubiertasAntes,
      ahora: instante,
    );
    await _recalcular(venta.espacioPersonaId, ahora: instante, colportorId: colportorId);

    return AnulacionHecha(detalle: await _detalleDe(anulado, venta));
  });

  // ---- Corregir el monto o el medio de un cobro (HU-COB-006, vista 30 C, #422 y #587) ---------------

  /// Ver [CorreccionDeCobroRepository.corregir]. Lanza una [CobroRechazadoException] si no se puede.
  ///
  /// Una sola transacción (contrato-sync-engine §3): guarda cómo estaba el cobro (`cobranza_correccion_local`),
  /// lo cambia con la hora del teléfono en `corregido_at`, lo encola con la fila entera, cierra las cuotas del
  /// plan que ahora cubre y reabre las que ya no (suben como cualquier cambio de cita), deja el evento en el
  /// `audit_log` local y recalcula el color de la casa. Si algo falla, el cobro queda como estaba.
  ///
  /// El ticket ligado al cobro (`ticket_id`) no se toca: una corrección nunca pierde un ticket.
  Future<CorreccionHecha> corregir({
    required String cobranzaId,
    required String colportorId,
    required DateTime ahora,
    required int montoCentavos,
    required MedioCobranza medio,
    TipoTarjeta? tarjetaTipo,
    String? tarjetaMarca,
    String? numeroAprobacion,
    String? referenciaTransferencia,
    String? bancoOrigen,
  }) => _db.transaction(() async {
    final fila = await _cobroPorId(cobranzaId);
    if (fila == null || fila.deletedAt != null) throw const CobroAusenteException();
    final venta = await (_db.select(
      _db.ventas,
    )..where((v) => v.id.equals(fila.ventaId))).getSingleOrNull();
    if (venta == null || venta.deletedAt != null || venta.colportorId != colportorId) {
      throw const CobroAusenteException();
    }
    // Antes de mirar la corrección de antes: si el servidor ya la confirmó, ya no es «la que falta subir».
    await _confirmarLasQueSubieron(cobranzaId: cobranzaId);
    final previa = await _correccionDe(cobranzaId);
    // Un cobro anulado, o cuya corrección rechazó el servidor, quedó fijo: ni corregirlo ni «deshacer».
    if (fila.anuladoAt != null || previa?.estado == EstadoCorreccionLocal.rechazada) {
      throw const CobroFijoException();
    }

    final tipo = medio == MedioCobranza.tarjeta ? tarjetaTipo : null;
    final codigoTipo = tipo == null ? null : CobranzaModel.codigoDelTipoDeTarjeta(tipo);
    final codigoMedio = CobranzaModel.codigoDelMedio(medio);
    final esTarjeta = medio == MedioCobranza.tarjeta;
    final esTransferencia = medio == MedioCobranza.transferencia;
    final marca = esTarjeta ? tarjetaMarca : null;
    final aprobacion = esTarjeta ? numeroAprobacion : null;
    final referencia = esTransferencia ? referenciaTransferencia : null;
    final banco = esTransferencia ? bancoOrigen : null;
    final igual =
        fila.monto == montoCentavos &&
        fila.medio == codigoMedio &&
        fila.tarjetaTipo == codigoTipo &&
        fila.tarjetaMarca == marca &&
        fila.numeroAprobacion == aprobacion &&
        fila.referenciaTransferencia == referencia &&
        fila.bancoOrigen == banco;
    if (igual) {
      // Un segundo toque o un reintento tras una falla de lectura: no se escribe nada y la respuesta dice lo
      // mismo que la primera, aunque el plazo ya haya pasado.
      return CorreccionHecha(detalle: await _detalleDe(fila, venta), yaEstaba: true);
    }

    final instante = ahora.toUtc();
    if (instante.isAfter(fila.fecha.add(DetalleDelCobro.ventana))) {
      throw const CorreccionFueraDePlazoException();
    }
    if (await ticketValidado(cobranzaId)) throw const CorreccionConTicketValidadoException();
    final antesDeLaVenta = await _conSaldo(venta);
    final maximo = DetalleDelCobro(
      cobranza: _aCobranza(fila),
      venta: antesDeLaVenta,
    ).saldoSinElCobroCentavos;
    if (montoCentavos > maximo) throw CorreccionMayorAlSaldoException(maximoCentavos: maximo);

    // Cómo estaba, para decir «Antes decía…» y para devolverlo si el servidor rechaza la corrección. Con otra
    // corrección todavía sin confirmar, lo que tiene el servidor sigue siendo lo de antes de la primera.
    final conservarElAntes = previa != null && !_estaConfirmada(previa);
    await _db
        .into(_db.correccionesDeCobro)
        .insertOnConflictUpdate(
          CorreccionesDeCobroCompanion(
            cobranzaId: Value(cobranzaId),
            antes: Value(conservarElAntes ? previa.antes : _antesComoJson(fila)),
            corregidaEn: Value(instante),
            estado: const Value(EstadoCorreccionLocal.aplicada),
            codigoRechazo: const Value(null),
          ),
        );

    // Las cuotas que los cobros cubren hoy, antes de que este cambie de monto.
    final cubiertasAntes = await _cuotas.cubiertasPorLosCobros(venta.id);
    await (_db.update(_db.cobranzas)..where((c) => c.id.equals(cobranzaId))).write(
      CobranzasCompanion(
        monto: Value(montoCentavos),
        medio: Value(codigoMedio),
        tarjetaTipo: Value(codigoTipo),
        tarjetaMarca: Value(marca),
        numeroAprobacion: Value(aprobacion),
        referenciaTransferencia: Value(referencia),
        bancoOrigen: Value(banco),
        corregidoAt: Value(instante),
        updatedAt: Value(instante),
      ),
    );
    final corregido = (await _cobroPorId(cobranzaId))!;
    await _encolador.encolar(
      'cobranza',
      OperacionSync.update,
      CobranzaModel.toJson(_aCobranza(corregido)),
    );
    // «Audit log» local: solo el id del cobro. Sin motivo (una corrección no lo lleva) ni monto.
    await _db
        .into(_db.auditLogLocal)
        .insert(
          AuditLogLocalCompanion.insert(
            evento: EventoAuditoriaLocal.cobroCorregido,
            uuid: cobranzaId,
            creadoEn: instante,
          ),
        );
    // Las cuotas que ese cobro ya no cubre vuelven a «Programada» con su fecha (la decisión de cuándo volver a
    // cobrar es de la colportora, no se reprograma sola) y las que ahora cubre se cierran; ambas suben.
    final reabiertas = await _cuotas.reabrirLasQueQuedaronSinCubrirIds(
      venta.id,
      cubiertasAntes: cubiertasAntes,
      ahora: instante,
    );
    await _cuotas.cerrarLasCubiertas(venta.id, ahora: instante);
    await _recalcular(venta.espacioPersonaId, ahora: instante, colportorId: colportorId);

    final plan = reabiertas.isEmpty ? null : await _cuotas.leerPlanDe(venta);
    return CorreccionHecha(
      detalle: await _detalleDe(corregido, venta),
      cuotasPorReprogramar: plan == null
          ? const []
          : CuotasLocalDataSourceDrift.porReprogramar(plan.cuotas, reabiertas.toSet(), instante),
    );
  });

  /// Ver [CorreccionDeCobroRepository.cuotasQueQuedanSinCubrir]. No escribe nada.
  Future<List<Cuota>> cuotasQueQuedanSinCubrir({
    required String cobranzaId,
    required int montoCentavos,
    required DateTime ahora,
  }) async {
    final fila = await _cobroPorId(cobranzaId);
    if (fila == null || fila.deletedAt != null) throw const CobroAusenteException();
    return _cuotas.cuotasQueQuedanSinCubrirSi(
      fila.ventaId,
      cobroId: cobranzaId,
      montoNuevo: montoCentavos,
      ahora: ahora,
    );
  }

  Future<CorreccionDeCobroFila?> _correccionDe(String cobranzaId) => (_db.select(
    _db.correccionesDeCobro,
  )..where((c) => c.cobranzaId.equals(cobranzaId))).getSingleOrNull();

  /// Marca como confirmadas las correcciones que el servidor ya aceptó: la que tiene un trabajo `DONE` del
  /// cobro cuyo payload lleva su misma `corregido_at` (el trabajo subió la fila entera, corrección incluida).
  /// Un trabajo `INVALID` con esa hora no dice nada: puede ser un update ajeno (un ticket) que rechazó el
  /// servidor después de aceptar la corrección. Sin [cobranzaId], todas; se llama antes de decidir qué es una
  /// corrección rechazada y cada vez que se abre la app, porque la cola borra los `DONE` a los 7 días.
  Future<void> _confirmarLasQueSubieron({String? cobranzaId}) async {
    final tabla = _db.correccionesDeCobro;
    final consulta = _db.select(tabla)
      ..where((c) => c.estado.equals(EstadoCorreccionLocal.aplicada));
    if (cobranzaId != null) consulta.where((c) => c.cobranzaId.equals(cobranzaId));
    for (final c in await consulta.get()) {
      if (_estaConfirmada(c)) continue;
      final cola = _db.syncQueue;
      final hechos =
          await (_db.select(cola)..where(
                (q) =>
                    q.entity.equals('cobranza') &
                    q.rowPk.equals(c.cobranzaId) &
                    q.state.equals(EstadoJob.done) &
                    q.payload.like('%"corregido_at":"%'),
              ))
              .get();
      final subio = hechos.any(
        (j) =>
            _corregidoAtEnElPayload(j.payload)?.millisecondsSinceEpoch ==
            c.corregidaEn.millisecondsSinceEpoch,
      );
      if (!subio) continue;
      await (_db.update(tabla)..where((f) => f.cobranzaId.equals(c.cobranzaId))).write(
        CorreccionesDeCobroCompanion(antes: Value(_conLaConfirmacion(c.antes))),
      );
    }
  }

  /// ¿El servidor ya aceptó esta corrección? La marca vive dentro de [CorreccionDeCobroFila.antes] (clave
  /// `confirmada`) para no sumar una columna a una tabla solo local.
  static bool _estaConfirmada(CorreccionDeCobroFila c) {
    try {
      final j = jsonDecode(c.antes);
      return j is Map<String, Object?> && j['confirmada'] == true;
    } on Object {
      return false;
    }
  }

  static String _conLaConfirmacion(String antes) {
    try {
      final j = jsonDecode(antes);
      if (j is! Map<String, Object?>) return antes;
      return jsonEncode({...j, 'confirmada': true});
    } on Object {
      return antes;
    }
  }

  static String _antesComoJson(CobranzaFila f) => jsonEncode({
    'monto': f.monto,
    'medio': f.medio,
    'tarjeta_tipo': f.tarjetaTipo,
    'tarjeta_marca': f.tarjetaMarca,
    'numero_aprobacion': f.numeroAprobacion,
    'referencia_transferencia': f.referenciaTransferencia,
    'banco_origen': f.bancoOrigen,
    'corregido_at': f.corregidoAt?.millisecondsSinceEpoch,
  });

  /// Lo guardado por [_antesComoJson]; `null` si no se puede leer (un dato opcional nunca tumba el detalle).
  static CobroAntesDeCorregir? _antesDesdeJson(String texto) {
    try {
      final j = jsonDecode(texto);
      if (j is! Map<String, Object?>) return null;
      final monto = j['monto'];
      final medio = j['medio'];
      if (monto is! int || medio is! String) return null;
      final corregido = j['corregido_at'];
      return CobroAntesDeCorregir(
        montoCentavos: monto,
        medio: CobranzaModel.medioDesdeCodigo(medio),
        tarjetaTipo: CobranzaModel.tipoDeTarjetaDesdeCodigo(j['tarjeta_tipo'] as String?),
        tarjetaMarca: j['tarjeta_marca'] as String?,
        numeroAprobacion: j['numero_aprobacion'] as String?,
        referenciaTransferencia: j['referencia_transferencia'] as String?,
        bancoOrigen: j['banco_origen'] as String?,
        corregidoAt: corregido is int
            ? DateTime.fromMillisecondsSinceEpoch(corregido, isUtc: true)
            : null,
      );
    } on Object {
      return null;
    }
  }

  // ---- La corrección que el servidor rechazó (30C-09) -----------------------------------------------

  /// Los trabajos `update` de `cobranza` que volvieron `INVALID` con una corrección que sigue aplicada en el
  /// teléfono, con el código del rechazo. Reactivo: emite de nuevo cuando cambia la cola o la tabla.
  Selectable<({String cobranzaId, String codigo, DateTime? corregidoAt, bool confirmada})>
  _correccionesRechazadas() {
    final cola = _db.syncQueue;
    final correcciones = _db.correccionesDeCobro;
    final consulta =
        _db.select(cola).join([
            innerJoin(correcciones, correcciones.cobranzaId.equalsExp(cola.rowPk)),
          ])
          ..where(
            cola.entity.equals('cobranza') &
                cola.op.equals(OperacionSync.update.name) &
                cola.state.equals(EstadoJob.invalid) &
                correcciones.estado.equals(EstadoCorreccionLocal.aplicada),
          )
          ..orderBy([OrderingTerm.asc(cola.createdAt), OrderingTerm.asc(cola.id)]);
    return consulta.map((f) {
      final job = f.readTable(cola);
      return (
        cobranzaId: job.rowPk!,
        codigo: job.code,
        corregidoAt: _corregidoAtDelPayload(job.payload),
        confirmada: _estaConfirmada(f.readTable(correcciones)),
      );
    });
  }

  /// Si el payload es de una corrección (lleva `corregido_at` y no `anulado_at`), la hora que mandó; si no,
  /// `null`: lo rechazado es otra cosa (una anulación, un ticket).
  static DateTime? _corregidoAtDelPayload(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is Map<String, Object?> && j['anulado_at'] != null) return null;
    } on Object {
      return null;
    }
    return _corregidoAtEnElPayload(payload);
  }

  /// La `corregido_at` que lleva el payload de un trabajo del cobro, sea de lo que sea.
  static DateTime? _corregidoAtEnElPayload(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is! Map<String, Object?>) return null;
      final c = j['corregido_at'];
      return c is String ? DateTime.tryParse(c)?.toUtc() : null;
    } on Object {
      return null;
    }
  }

  /// Cuántas correcciones hay para devolver ([deshacerCorreccionesRechazadas]), reactivo.
  /// Las ya confirmadas por el servidor no cuentan: un rechazo con su hora es de otro update.
  Stream<int> observarCorreccionesPorDeshacer() =>
      _correccionesRechazadas().watch().map((f) => f.where((r) => !r.confirmada).length).distinct();

  /// HU-COB-006, vista 30 C, 30C-09: el servidor rechazó la corrección (`CB007` el cobro ya estaba fijo,
  /// `CB008` la hora no es creíble, `CB009` subió fuera de la gracia, o cualquier otro código). El teléfono la
  /// deshace **sin borrar nada**: el cobro vuelve a como estaba (monto, medio y datos), las cuotas se
  /// reacomodan, el color de la casa se recalcula y la corrección queda `RECHAZADA` con su código, que es lo
  /// que pone el aviso en el cobro. No encola nada: el servidor nunca aplicó la corrección. El trabajo sigue
  /// `INVALID` y se ve en Sincronización. Llamarla de nuevo no hace nada de más.
  ///
  /// Solo vuelve el cobro que sigue como lo dejó esa corrección (`corregido_at` igual): si el pull ya trajo la
  /// fila del servidor, manda el servidor y solo se marca el rechazo.
  Future<List<String>> deshacerCorreccionesRechazadas({required DateTime ahora}) async {
    final deshechas = <String>[];
    await _confirmarLasQueSubieron();
    for (final r in await _correccionesRechazadas().get()) {
      // Un rechazo que no es de una corrección (un ticket, una anulación) no es de esta tabla; y si el
      // servidor ya aceptó la corrección, lo rechazado es otro update del cobro y el cobro se queda como está.
      if (r.corregidoAt == null || r.confirmada) continue;
      final hecha = await _db.transaction(() async {
        final vigente = await _correccionDe(r.cobranzaId);
        if (vigente == null ||
            vigente.estado != EstadoCorreccionLocal.aplicada ||
            _estaConfirmada(vigente)) {
          return false;
        }
        final fila = await _cobroPorId(r.cobranzaId);
        final instante = ahora.toUtc();
        final antes = _antesDesdeJson(vigente.antes);
        final sigueCorregido =
            fila != null &&
            fila.corregidoAt != null &&
            fila.corregidoAt!.millisecondsSinceEpoch == r.corregidoAt!.millisecondsSinceEpoch;
        if (fila != null && antes != null && sigueCorregido) {
          final venta = await (_db.select(
            _db.ventas,
          )..where((v) => v.id.equals(fila.ventaId))).getSingleOrNull();
          final cubiertasAntes = await _cuotas.cubiertasPorLosCobros(fila.ventaId);
          await (_db.update(_db.cobranzas)..where((c) => c.id.equals(fila.id))).write(
            CobranzasCompanion(
              monto: Value(antes.montoCentavos),
              medio: Value(CobranzaModel.codigoDelMedio(antes.medio)),
              tarjetaTipo: Value(
                antes.tarjetaTipo == null
                    ? null
                    : CobranzaModel.codigoDelTipoDeTarjeta(antes.tarjetaTipo!),
              ),
              tarjetaMarca: Value(antes.tarjetaMarca),
              numeroAprobacion: Value(antes.numeroAprobacion),
              referenciaTransferencia: Value(antes.referenciaTransferencia),
              bancoOrigen: Value(antes.bancoOrigen),
              corregidoAt: Value(antes.corregidoAt),
              updatedAt: Value(instante),
            ),
          );
          // Lo que el cobro corregido había cerrado o reabierto en el plan se acomoda al monto de antes.
          await _cuotas.reabrirLasQueQuedaronSinCubrirIds(
            fila.ventaId,
            cubiertasAntes: cubiertasAntes,
            ahora: instante,
          );
          await _cuotas.cerrarLasCubiertas(fila.ventaId, ahora: instante);
          if (venta != null && venta.deletedAt == null) {
            await _recalcular(
              venta.espacioPersonaId,
              ahora: instante,
              colportorId: venta.colportorId,
            );
          }
        }
        await (_db.update(
          _db.correccionesDeCobro,
        )..where((c) => c.cobranzaId.equals(r.cobranzaId))).write(
          CorreccionesDeCobroCompanion(
            estado: const Value(EstadoCorreccionLocal.rechazada),
            codigoRechazo: Value(r.codigo.isEmpty ? 'invalid' : r.codigo),
          ),
        );
        await _db
            .into(_db.auditLogLocal)
            .insert(
              AuditLogLocalCompanion.insert(
                evento: EventoAuditoriaLocal.cobroCorreccionRechazada,
                uuid: r.cobranzaId,
                motivo: Value(r.codigo.isEmpty ? null : r.codigo),
                creadoEn: instante,
              ),
            );
        return true;
      });
      if (hecha) deshechas.add(r.cobranzaId);
    }
    return deshechas;
  }

  /// ¿El coordinador ya validó el ticket del cobro [cobranzaId]? (30B-07, decisión «Anular 72 h»): el
  /// ticket ligado por `cobranza.ticket_id` (HU-COB-007, #426), vivo y `VALIDADO`. Sin ticket, o con el
  /// ticket por validar o rechazado, es `false`.
  Future<bool> ticketValidado(String cobranzaId) async {
    final consulta =
        _db.select(_db.cobranzas).join([
          innerJoin(_db.tickets, _db.tickets.id.equalsExp(_db.cobranzas.ticketId)),
        ])..where(
          _db.cobranzas.id.equals(cobranzaId) &
              _db.tickets.deletedAt.isNull() &
              _db.tickets.estado.equals('VALIDADO'),
        );
    return (await consulta.get()).isNotEmpty;
  }

  Future<CobranzaFila?> _cobroPorId(String id) =>
      (_db.select(_db.cobranzas)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<DetalleDelCobro> _detalleDe(CobranzaFila fila, VentaFila venta) async {
    final correccion = await _correccionDe(fila.id);
    final rechazada = correccion?.estado == EstadoCorreccionLocal.rechazada;
    return DetalleDelCobro(
      cobranza: _aCobranza(fila),
      venta: await _conSaldo(venta),
      cliente: await _clienteDe(venta.espacioPersonaId),
      // «Antes decía…» solo mientras el cobro sigue corregido; con el rechazo ya volvió a como estaba.
      antes: correccion == null || rechazada || fila.corregidoAt == null
          ? null
          : _antesDesdeJson(correccion.antes),
      rechazoDeLaCorreccion: rechazada ? (correccion?.codigoRechazo ?? 'invalid') : null,
    );
  }

  /// «María Fernández», o `null` si el vínculo o la persona no están en el teléfono.
  Future<String?> _clienteDe(String espacioPersonaId) async {
    final consulta = _db.select(_db.espacioPersonas).join([
      innerJoin(_db.personas, _db.personas.id.equalsExp(_db.espacioPersonas.personaId)),
    ])..where(_db.espacioPersonas.id.equals(espacioPersonaId));
    final fila = await consulta.getSingleOrNull();
    final persona = fila?.readTable(_db.personas);
    if (persona == null) return null;
    final nombre = '${persona.nombre} ${persona.apellido}'.trim();
    return nombre.isEmpty ? null : nombre;
  }

  /// Ver [CobranzaRepository.ventaConSaldo].
  Future<VentaConSaldo?> ventaConSaldo(String ventaId) async {
    final venta = await (_db.select(
      _db.ventas,
    )..where((v) => v.id.equals(ventaId) & v.deletedAt.isNull())).getSingleOrNull();
    return venta == null ? null : _conSaldo(venta);
  }

  /// Ver [CobranzaRepository.ventasConSaldoDe].
  Future<List<VentaConSaldo>> ventasConSaldoDe(String personaId) async {
    final vinculos = _db.selectOnly(_db.espacioPersonas)
      ..addColumns([_db.espacioPersonas.id])
      ..where(
        _db.espacioPersonas.personaId.equals(personaId) & _db.espacioPersonas.deletedAt.isNull(),
      );
    final filas =
        await (_db.select(_db.ventas)
              ..where((v) => v.espacioPersonaId.isInQuery(vinculos) & v.deletedAt.isNull())
              ..orderBy([(v) => OrderingTerm.asc(v.fecha), (v) => OrderingTerm.asc(v.id)]))
            .get();
    final salida = <VentaConSaldo>[];
    for (final fila in filas) {
      final venta = await _conSaldo(fila);
      if (venta.tieneSaldo) salida.add(venta);
    }
    return salida;
  }

  /// El saldo de cada venta viva de las personas [personaIds] que debe algo, sumado por persona.
  Future<Map<String, int>> saldosPorPersona(Iterable<String> personaIds) async {
    final salida = <String, int>{};
    for (final personaId in personaIds) {
      final deuda = await _saldoDe(_cortePersona, [Variable<String>(personaId)]);
      if (deuda > 0) salida[personaId] = deuda;
    }
    return salida;
  }

  /// El día de la cuota que toca de cada una de [personaIds] (la línea «Debe $ 1.200 · cuota sáb 26/10»
  /// de la hoja de la casa, HU-COB-005): una por persona, sumando las ventas de todos sus vínculos
  /// vivos. De las cuotas todavía sin cubrir queda la de fecha más temprana: si alguna ya venció, la
  /// vencida más vieja; si no, la abierta más próxima (decisión P2 de #402). Solo cuentan las ventas
  /// vivas que todavía se deben (con las devoluciones adentro, la misma fórmula del saldo): la cita
  /// pendiente de una venta ya saldada no es una cuota que cobrar. Quien no tiene plan, o no tiene
  /// ninguna cuota abierta, no figura.
  Future<Map<String, DateTime>> proximaCuotaPorPersona(Iterable<String> personaIds) async {
    final salida = <String, DateTime>{};
    for (final personaId in personaIds) {
      final filas = await _db
          .customSelect('$_sqlVentas$_cortePersona', variables: [Variable<String>(personaId)])
          .get();
      final saldos = await _saldoDeCadaVenta(filas);
      for (final entrada in saldos.entries) {
        if (entrada.value <= 0) continue;
        final fecha = await _cuotas.proximaCuotaAbiertaDe(entrada.key);
        if (fecha == null) continue;
        final actual = salida[personaId];
        if (actual == null || fecha.isBefore(actual)) salida[personaId] = fecha;
      }
    }
    return salida;
  }

  // ---- Saldo pendiente reactivo (HU-COB-005) ----------------------------------------------------
  //
  // `saldo = lo que el cliente se queda − lo que ya pagó`, por venta, nunca negativo, con las
  // devoluciones (HU-VEN-004) adentro: se queda con = monto de la venta − lo devuelto; ya pagó = cobros
  // válidos. Los cortes suman el saldo de cada venta viva. Una sola fórmula
  // ([CuentaDeLaVenta]) para los tres cortes, para [saldosPorPersona], para la venta suelta
  // ([_conSaldo]) y para el color de la casa. Cada `Stream` emite el valor de ahora al suscribirse y uno
  // nuevo solo si cambió, cuando se registra, se da de baja o llega por el pull cualquier venta, cobro o
  // devolución (Drift avisa por tabla), sin recargar nada.

  /// Las ventas vivas de un corte con lo que lleva cobrado cada una; las devoluciones se suman en
  /// Dart ([_saldoDe]), porque devolver un combo se cuenta por renglón.
  static const _sqlVentas =
      'SELECT v.id AS id, v.monto_total AS monto, COALESCE('
      '(SELECT SUM(c.monto) FROM cobranza c WHERE c.venta_id = v.id AND ${CobroValido.sql}), 0) '
      'AS cobrado FROM venta v WHERE v.deleted_at IS NULL AND ';

  /// Las ventas de una persona, por sus vínculos vivos con un espacio.
  static const _cortePersona =
      'v.espacio_persona_id IN (SELECT ep.id FROM espacio_persona ep '
      'WHERE ep.persona_id = ? AND ep.deleted_at IS NULL)';

  /// Las ventas de una ubicación: las de las personas de cualquiera de sus espacios (una casa tiene
  /// uno solo; un edificio, un depto por espacio).
  static const _corteUbicacion =
      'v.espacio_persona_id IN (SELECT ep.id FROM espacio_persona ep '
      'JOIN espacio e ON e.id = ep.espacio_id '
      'WHERE e.ubicacion_id = ? AND ep.deleted_at IS NULL)';

  /// Todas las ventas vivas del colportor.
  static const _corteColportor = 'v.colportor_id = ?';

  Set<ResultSetImplementation<dynamic, dynamic>> get _tablasDelSaldo => {
    _db.ventas,
    _db.cobranzas,
    _db.espacioPersonas,
    _db.espacios,
    _db.devoluciones,
    _db.ventaItems,
  };

  /// Lo que se debe en un corte: la suma del saldo de cada venta viva, `SUM(MAX(a, 0))` (una venta
  /// cobrada de más no resta de lo que deben las demás).
  Future<int> _saldoDe(String corte, List<Variable<Object>> variables) async =>
      _sumarSaldos(await _db.customSelect('$_sqlVentas$corte', variables: variables).get());

  /// Lo que le deben al colportor [colportorId] ahora, en centavos, sumando todas sus ventas vivas
  /// (una lectura; [observarSaldoTotal] es la misma cuenta cada vez que cambia).
  Future<int> saldoTotalDe(String colportorId) =>
      _saldoDe(_corteColportor, [Variable<String>(colportorId)]);

  /// Lo que le debían al colportor [colportorId] en el momento [hasta], en centavos: la misma cuenta
  /// que [observarSaldoTotal], con solo las ventas, los cobros y las devoluciones hechos hasta
  /// entonces. Es la mitad de la comparación «contra la semana pasada» de Mi Cuenta (HU-CTA-001).
  Future<int> saldoTotalHasta(String colportorId, DateTime hasta) async {
    final ms = hasta.toUtc().millisecondsSinceEpoch;
    final filas = await _db
        .customSelect(
          'SELECT v.id AS id, v.monto_total AS monto, COALESCE('
          '(SELECT SUM(c.monto) FROM cobranza c WHERE c.venta_id = v.id AND ${CobroValido.sql} '
          'AND c.fecha <= ?), 0) AS cobrado FROM venta v '
          'WHERE v.deleted_at IS NULL AND v.fecha <= ? AND $_corteColportor',
          variables: [Variable<int>(ms), Variable<int>(ms), Variable<String>(colportorId)],
        )
        .get();
    return _sumarSaldos(filas, hasta: hasta);
  }

  /// Las cuentas de cada venta viva del colportor [colportorId] (la de la fórmula [CuentaDeLaVenta]),
  /// con a quién se le vendió y cuándo: de acá salen el saldo de cada cliente y lo que se le debe en
  /// el detalle de Mi plata (HU-CTA-003). La suma de sus saldos es [saldoTotalDe].
  Future<List<VentaConCuenta>> cuentasDeLasVentasDe(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT v.id AS id, v.espacio_persona_id AS ep, v.fecha AS fecha, '
          'v.monto_total AS monto, COALESCE('
          '(SELECT SUM(c.monto) FROM cobranza c WHERE c.venta_id = v.id AND ${CobroValido.sql}), 0) '
          'AS cobrado FROM venta v WHERE v.deleted_at IS NULL AND $_corteColportor '
          'ORDER BY v.fecha, v.id',
          variables: [Variable<String>(colportorId)],
        )
        .get();
    final resumenes = await EstadoDeDevolucion.resumenesDe(_db, [
      for (final fila in filas) fila.read<String>('id'),
    ]);
    return [
      for (final fila in filas)
        VentaConCuenta(
          ventaId: fila.read<String>('id'),
          espacioPersonaId: fila.read<String>('ep'),
          fecha: DateTime.fromMillisecondsSinceEpoch(fila.read<int>('fecha'), isUtc: true),
          cuenta: (resumenes[fila.read<String>('id')] ?? ResumenDeDevoluciones.ninguna).cuentaDe(
            montoTotalCentavos: fila.read<int>('monto'),
            cobradoCentavos: fila.read<int>('cobrado'),
          ),
        ),
    ];
  }

  /// La suma del saldo de las ventas de [filas] (`id`, `monto`, `cobrado`); con [hasta], con las
  /// devoluciones de ese momento.
  Future<int> _sumarSaldos(List<QueryRow> filas, {DateTime? hasta}) async {
    final saldos = await _saldoDeCadaVenta(filas, hasta: hasta);
    return saldos.values.fold<int>(0, (suma, saldo) => suma + saldo);
  }

  /// El saldo de cada venta de [filas] (`id`, `monto`, `cobrado`), por `venta.id`.
  Future<Map<String, int>> _saldoDeCadaVenta(List<QueryRow> filas, {DateTime? hasta}) async {
    final resumenes = await EstadoDeDevolucion.resumenesDe(_db, [
      for (final fila in filas) fila.read<String>('id'),
    ], hasta: hasta);
    return {
      for (final fila in filas)
        fila.read<String>(
          'id',
        ): (resumenes[fila.read<String>('id')] ?? ResumenDeDevoluciones.ninguna)
            .cuentaDe(
              montoTotalCentavos: fila.read<int>('monto'),
              cobradoCentavos: fila.read<int>('cobrado'),
            )
            .saldoCentavos,
    };
  }

  Stream<int> _observarSaldo(String corte, String id) => _db
      .customSelect('SELECT 1 AS cambio_del_saldo', readsFrom: _tablasDelSaldo)
      .watch()
      .asyncMap((_) => _saldoDe(corte, [Variable<String>(id)]))
      .distinct();

  /// La venta [ventaId] con su saldo cada vez que cambia ella, sus cobros o lo que se vendió; `null`
  /// si no está o se dio de baja.
  Stream<VentaConSaldo?> observarVentaConSaldo(String ventaId) => _db
      .customSelect(
        'SELECT 1 AS cambio_de_lo_vendido',
        readsFrom: {..._tablasDelSaldo, _db.productos},
      )
      .watch()
      .asyncMap((_) => ventaConSaldo(ventaId))
      .distinct();

  /// Avisa, al suscribirse y cada vez que cambia una venta, un cobro, el vínculo de una persona con una
  /// casa o una cita de la agenda (las cuotas del plan lo son), que lo que se debe pudo cambiar (Drift
  /// avisa por tabla). Es la señal con la que la hoja de la casa vuelve a leer lo que debe cada persona
  /// y su próxima cuota sin que nadie recargue (HU-COB-005); no lleva datos.
  Stream<void> alCambiarLoQueSeDebe() => _db
      .customSelect(
        'SELECT 1 AS cambio_de_las_cuotas_agendadas',
        readsFrom: {..._tablasDelSaldo, _db.agendas},
      )
      .watch()
      .map((_) {});

  /// Lo que debe la persona [personaId], en centavos, sumando sus ventas vivas.
  Stream<int> observarSaldoDePersona(String personaId) => _observarSaldo(_cortePersona, personaId);

  /// Lo que se debe en la ubicación [ubicacionId], en centavos, sumando las ventas de las personas
  /// de todos sus espacios.
  Stream<int> observarSaldoDeUbicacion(String ubicacionId) =>
      _observarSaldo(_corteUbicacion, ubicacionId);

  /// Lo que le deben al colportor [colportorId], en centavos, sumando todas sus ventas vivas.
  Stream<int> observarSaldoTotal(String colportorId) =>
      _observarSaldo(_corteColportor, colportorId);

  Future<VentaConSaldo> _conSaldo(VentaFila venta) async {
    final devoluciones = await EstadoDeDevolucion.resumenDe(_db, venta.id);
    return VentaConSaldo(
      ventaId: venta.id,
      numeroTalonario: venta.numeroTalonario,
      fecha: venta.fecha,
      montoTotalCentavos: venta.montoTotal,
      cobradoCentavos: await CobroValido.cobradoDe(_db, venta.id),
      devueltoCentavos: devoluciones.todoDevuelto ? venta.montoTotal : devoluciones.valorCentavos,
      descripcion: await _descripcion(venta.id),
    );
  }

  /// Qué se vendió, en una línea (C·08 de la vista 39): «Vida Feliz × 2», «Colección de 1 libro».
  ///
  /// Un producto va con su nombre de la réplica del catálogo (#180) —con « × N» si se vendieron
  /// varias—, aunque esté dado de baja: las ventas que ya lo llevan lo siguen resolviendo. Un
  /// combo, con la cuenta de sus libros. Si el producto no está en el teléfono (el catálogo todavía
  /// no bajó) se cuenta aparte como «N productos»: la línea nunca queda sin decir algo.
  Future<String> _descripcion(String ventaId) async {
    final items =
        await (_db.select(_db.ventaItems)
              ..where((i) => i.ventaId.equals(ventaId) & i.deletedAt.isNull())
              ..orderBy([(i) => OrderingTerm.asc(i.createdAt), (i) => OrderingTerm.asc(i.id)]))
            .get();
    final productoIds = {
      for (final item in items)
        if (item.coleccionId == null && item.productoId != null) item.productoId!,
    };
    final nombres = <String, String>{};
    if (productoIds.isNotEmpty) {
      final filas = await (_db.select(_db.productos)..where((p) => p.id.isIn(productoIds))).get();
      for (final fila in filas) {
        if (fila.nombre.trim().isNotEmpty) nombres[fila.id] = fila.nombre.trim();
      }
    }
    final partes = <String>[];
    var sinNombre = 0;
    for (final item in items) {
      if (item.coleccionId != null) {
        final libros = (VentaItemModel.componentesDesdeJson(item.componentes) ?? const [])
            .fold<int>(0, (a, c) => a + c.cantidad);
        partes.add(libros == 1 ? 'Colección de 1 libro' : 'Colección de $libros libros');
        continue;
      }
      final nombre = nombres[item.productoId];
      if (nombre == null) {
        sinNombre += item.cantidad;
      } else {
        partes.add(item.cantidad == 1 ? nombre : '$nombre × ${item.cantidad}');
      }
    }
    if (sinNombre > 0) partes.add(sinNombre == 1 ? '1 producto' : '$sinNombre productos');
    return partes.join(' · ');
  }

  /// Recalcula el color de la casa del cobro. Si la ubicación del espacio no está en el teléfono no
  /// hay casa que pintar: el cobro se guarda igual, porque no se pierde un cobro por una fila que
  /// falta.
  Future<void> _recalcular(
    String espacioPersonaId, {
    required DateTime ahora,
    required String colportorId,
  }) async {
    final consulta =
        _db.selectOnly(_db.espacioPersonas).join([
            innerJoin(_db.espacios, _db.espacios.id.equalsExp(_db.espacioPersonas.espacioId)),
          ])
          ..addColumns([_db.espacios.ubicacionId])
          ..where(_db.espacioPersonas.id.equals(espacioPersonaId));
    final fila = await consulta.getSingleOrNull();
    final ubicacionId = fila?.read(_db.espacios.ubicacionId);
    if (ubicacionId == null) return;
    await _estadoDeLasCasas.recalcular(ubicacionId, ahora: ahora, colportorId: colportorId);
  }

  /// La fila como entidad: la usan los que ligan algo al cobro (el ticket, HU-COB-007) y encolan su
  /// `update` con la fila entera.
  static Cobranza aEntidad(CobranzaFila fila) => _aCobranza(fila);

  static Cobranza _aCobranza(CobranzaFila fila) => Cobranza(
    id: fila.id,
    ventaId: fila.ventaId,
    montoCentavos: fila.monto,
    medio: CobranzaModel.medioDesdeCodigo(fila.medio),
    fecha: fila.fecha,
    tarjetaTipo: CobranzaModel.tipoDeTarjetaDesdeCodigo(fila.tarjetaTipo),
    tarjetaMarca: fila.tarjetaMarca,
    numeroAprobacion: fila.numeroAprobacion,
    referenciaTransferencia: fila.referenciaTransferencia,
    bancoOrigen: fila.bancoOrigen,
    ticketId: fila.ticketId,
    anuladoAt: fila.anuladoAt,
    motivoAnulacion: MotivoDeAnulacion.desdeCodigo(fila.motivoAnulacion),
    corregidoAt: fila.corregidoAt,
    auditoria: Auditoria(
      createdAt: fila.createdAt,
      updatedAt: fila.updatedAt,
      createdBy: fila.createdBy,
      deletedAt: fila.deletedAt,
      syncVersion: fila.syncVersion,
    ),
  );

  static CobranzasCompanion _aFila(Cobranza c) => CobranzasCompanion.insert(
    id: c.id,
    ventaId: c.ventaId,
    monto: c.montoCentavos,
    medio: CobranzaModel.codigoDelMedio(c.medio),
    fecha: c.fecha,
    tarjetaTipo: Value(
      c.tarjetaTipo == null ? null : CobranzaModel.codigoDelTipoDeTarjeta(c.tarjetaTipo!),
    ),
    tarjetaMarca: Value(c.tarjetaMarca),
    numeroAprobacion: Value(c.numeroAprobacion),
    referenciaTransferencia: Value(c.referenciaTransferencia),
    bancoOrigen: Value(c.bancoOrigen),
    ticketId: Value(c.ticketId),
    anuladoAt: Value(c.anuladoAt),
    motivoAnulacion: Value(c.motivoAnulacion?.codigo),
    corregidoAt: Value(c.corregidoAt),
    createdAt: c.auditoria.createdAt,
    updatedAt: c.auditoria.updatedAt,
    createdBy: Value(c.auditoria.createdBy),
    deletedAt: Value(c.auditoria.deletedAt),
    syncVersion: Value(c.auditoria.syncVersion),
  );
}
