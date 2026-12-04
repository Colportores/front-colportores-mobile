import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/database/database_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/sync/sync_providers.dart';
import '../../../agenda/domain/entities/franja_horaria.dart';
import '../../../agenda/domain/entities/tipo_agenda.dart';
import '../../../agenda/domain/usecases/modificar_agenda_use_case.dart';
import '../../../agenda/presentation/providers/agenda_providers.dart';
import '../../../agenda/presentation/providers/detalle_agenda_providers.dart';
import '../../../agenda/presentation/providers/recordatorios_providers.dart';
import '../../../mapa/domain/services/cuotas_de_personas.dart';
import '../../../mapa/domain/services/saldos_de_personas.dart';
import '../../../mapa/presentation/providers/house_status_providers.dart';
import '../../data/datasources/cobranza_local_data_source_drift.dart';
import '../../data/datasources/cuotas_local_data_source_drift.dart';
import '../../data/repositories/anulacion_de_cobro_repository_impl.dart';
import '../../data/repositories/cobranza_repository_impl.dart';
import '../../data/repositories/correccion_de_cobro_repository_impl.dart';
import '../../data/repositories/plan_de_cuotas_repository_impl.dart';
import '../../data/repositories/saldo_pendiente_repository_impl.dart';
import '../../domain/entities/cuota.dart';
import '../../domain/entities/venta_con_saldo.dart';
import '../../domain/repositories/anulacion_de_cobro_repository.dart';
import '../../domain/repositories/cobranza_repository.dart';
import '../../domain/repositories/correccion_de_cobro_repository.dart';
import '../../domain/repositories/plan_de_cuotas_repository.dart';
import '../../domain/repositories/saldo_pendiente_repository.dart';
import '../../domain/usecases/anular_cobro_use_case.dart';
import '../../domain/usecases/armar_plan_de_cuotas_use_case.dart';
import '../../domain/usecases/corregir_cobro_use_case.dart';
import '../../domain/usecases/modificar_cuotas_use_case.dart';
import '../../domain/usecases/registrar_cobro_use_case.dart';

// Cableado de los cobros (BACK-HU-COB-001, #436). Presentation conoce domain; data se inyecta acá.

/// La fuente de datos de los cobros: las tablas `cobranza` y `venta` de la DB local cifrada. Sin DB
/// abierta no hay dónde leer ni guardar: lanza, y quien lo lee lo traduce a un error de la pantalla.
final cobranzaLocalProvider = Provider<CobranzaLocalDataSourceDrift>((ref) {
  final db = ref.watch(dbLocalProvider);
  if (db == null) throw StateError('La base de datos local no está abierta');
  return CobranzaLocalDataSourceDrift(
    db,
    encolador: ref.watch(encoladorSyncProvider),
    estadoDeLasCasas: ref.watch(houseStatusUpdaterProvider),
  );
});

/// Persistencia de los cobros: encola el sync y recalcula el color de la casa en la misma
/// transacción.
final cobranzaRepositoryProvider = Provider<CobranzaRepository>(
  (ref) => CobranzaRepositoryImpl(ref.watch(cobranzaLocalProvider)),
);

/// Generador de UUID v7 del cobro; un test lo reemplaza para fijar los ids.
final generadorIdCobroProvider = Provider<String Function()>((ref) => const Uuid().v7);

/// El reloj del cobro («hoy» y la fecha máxima); un test lo reemplaza.
final relojCobroProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Registra el cobro de una venta, en efectivo, con tarjeta o por transferencia (HU-COB-001, HU-COB-002 y
/// HU-COB-003).
final registrarCobroUseCaseProvider = Provider<RegistrarCobroUseCase>(
  (ref) => RegistrarCobroUseCase(
    ref.watch(cobranzaRepositoryProvider),
    ahora: ref.watch(relojCobroProvider),
  ),
);

/// Leer un cobro y anularlo (HU-COB-006, #422): la anulación marca el cobro, lo encola, deja el
/// `audit_log` y recalcula el color de la casa en la misma transacción.
final anulacionDeCobroRepositoryProvider = Provider<AnulacionDeCobroRepository>(
  (ref) => AnulacionDeCobroRepositoryImpl(ref.watch(cobranzaLocalProvider)),
);

/// Anula un cobro con la hora del teléfono (el reloj es [relojCobroProvider]).
final anularCobroUseCaseProvider = Provider<AnularCobroUseCase>(
  (ref) => AnularCobroUseCase(
    ref.watch(anulacionDeCobroRepositoryProvider),
    ahora: ref.watch(relojCobroProvider),
  ),
);

/// Corregir el monto o el medio de un cobro (HU-COB-006, vista 30 C, #422 y #587): cambia el cobro, lo encola,
/// guarda cómo estaba, acomoda las cuotas y recalcula el color de la casa en la misma transacción.
final correccionDeCobroRepositoryProvider = Provider<CorreccionDeCobroRepository>(
  (ref) => CorreccionDeCobroRepositoryImpl(ref.watch(cobranzaLocalProvider)),
);

/// Corrige el monto o el medio de un cobro con la hora del teléfono (el reloj es [relojCobroProvider]).
final corregirCobroUseCaseProvider = Provider<CorregirCobroUseCase>(
  (ref) => CorregirCobroUseCase(
    ref.watch(correccionDeCobroRepositoryProvider),
    ahora: ref.watch(relojCobroProvider),
  ),
);

/// Cambia el día y la hora de la cobranza de una cuota (30C-14, «¿Cuándo volvés a cobrar?»): la modifica como
/// cualquier cita de la agenda (sube, reprograma su recordatorio y conserva su nota). Devuelve `false` si no se
/// pudo: la cuota queda con su fecha de antes y no se pierde nada. Un test lo reemplaza.
final reprogramarCuotaProvider = Provider<Future<bool> Function(Cuota cuota, DateTime fecha)>((
  ref,
) {
  return (cuota, fecha) async {
    try {
      final detalle = await ref.read(agendaRepositoryProvider).obtenerDetalle(cuota.agendaId);
      final nota = detalle.fold((_) => '', (d) => d?.nota ?? '');
      final respuesta = await ref.read(modificarAgendaUseCaseProvider)(
        ModificarAgendaParams(
          agendaId: cuota.agendaId,
          idNota: ref.read(generadorIdCobroProvider)(),
          tipo: TipoAgenda.cobranza,
          fechaProgramada: fecha,
          franja: FranjaHoraria.sugeridaPara(fecha.hour * 60 + fecha.minute),
          nota: nota,
          // Elegir el día es elegir una hora de más adelante, y quien lo eligió ya lo vio.
          confirmoHoraPasada: true,
        ),
      );
      return respuesta.isRight();
    } on Object {
      return false;
    }
  };
});

/// HU-COB-006, 30C-09: con la app abierta, cada vez que el servidor rechaza la corrección de un cobro (el trabajo
/// vuelve `INVALID`, lo marque el motor en esta app o en segundo plano), el cobro vuelve en el teléfono a como
/// estaba y queda fijo, con el aviso que dice qué pasó. Al abrir la app se deshace lo que haya quedado
/// pendiente.
///
/// Las vueltas no se pisan: si llega otro aviso mientras corre una, se corre otra al terminar. Si deshacer
/// falla, queda en el log y se reintenta la próxima vez que cambie la cola o se abra la app.
final correccionesRechazadasProvider = Provider.autoDispose<void>((ref) {
  final db = ref.watch(dbLocalProvider);
  if (db == null) return;
  final fuente = ref.watch(cobranzaLocalProvider);
  final reloj = ref.watch(relojCobroProvider);
  final log = AppLogger.instance;
  var corriendo = false;
  var otraVez = false;
  var vivo = true;
  ref.onDispose(() => vivo = false);

  Future<void> deshacer() async {
    if (corriendo) {
      otraVez = true;
      return;
    }
    corriendo = true;
    try {
      do {
        otraVez = false;
        for (final id in await fuente.deshacerCorreccionesRechazadas(ahora: reloj())) {
          log.info(
            LogModulo.db,
            'COBRO_CORRECCION_RECHAZADA',
            'el servidor rechazó la corrección',
            {'cobranza_id': id},
          );
        }
      } while (otraVez && vivo);
    } on Object catch (e, st) {
      // Nunca la excepción al log (una `SqliteException` imprime la sentencia): solo su tipo.
      log.error(
        LogModulo.db,
        'COBRO_CORRECCION_DESHACER_FAIL',
        'no se pudo deshacer la corrección rechazada',
        {'tipo': e.runtimeType.toString()},
        null,
        st,
      );
    } finally {
      corriendo = false;
    }
  }

  // La primera vez, aunque no haya nada que deshacer: anota las correcciones que el servidor ya confirmó
  // antes de que la cola borre sus trabajos terminados.
  var primera = true;
  final suscripcion = fuente.observarCorreccionesPorDeshacer().listen(
    (cantidad) {
      if (cantidad > 0 || primera) unawaited(deshacer());
      primera = false;
    },
    onError: (Object e) => log.error(
      LogModulo.db,
      'COBRO_CORRECCION_DESHACER_FAIL',
      'no se pudo leer qué correcciones deshacer',
      {'tipo': e.runtimeType.toString()},
    ),
  );
  ref.onDispose(suscripcion.cancel);
});

/// ¿El coordinador ya validó el ticket de este cobro? (30B-07). Con el ticket validado la colportora no
/// anula sola: se lo pide al coordinador. Sale del ticket local ligado al cobro (HU-COB-007, #426); si no
/// se puede leer, la respuesta es «no» y lo cuida el servidor igual (`CB002`).
final ticketValidadoDelCobroProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  cobranzaId,
) async {
  try {
    return await ref.watch(cobranzaLocalProvider).ticketValidado(cobranzaId);
  } on Object {
    return false;
  }
});

/// Lo que debe cada persona, sumando el saldo de sus ventas vivas (la línea «Saldo» de «¿Con quién?»
/// y el monto de «$ Cobrar»). Local: sale de las ventas y cobros del teléfono, nunca del servidor.
final class SaldosDePersonasLocal implements SaldosDePersonas {
  const SaldosDePersonasLocal(this._local);

  final CobranzaLocalDataSourceDrift _local;

  @override
  Future<Map<String, int>> saldosPendientes(Iterable<String> personaIds) =>
      _local.saldosPorPersona(personaIds);
}

/// El día de la cuota que toca de cada persona que debe (la línea «Debe $ 1.200 · cuota sáb 26/10» de
/// la hoja de la casa): de las citas de cobranza de sus ventas, la vencida más vieja o, si no hay, la
/// abierta más próxima. Local: sale de la agenda del teléfono, nunca del servidor.
final class CuotasDePersonasLocal implements CuotasDePersonas {
  const CuotasDePersonasLocal(this._local);

  final CobranzaLocalDataSourceDrift _local;

  @override
  Future<Map<String, DateTime>> proximaCuotaDe(Iterable<String> personaIds) =>
      _local.proximaCuotaPorPersona(personaIds);
}

// Saldo pendiente reactivo (HU-COB-005): lo que se debe por venta, por persona, por ubicación y en
// total, al día solo después de cada cobro.

/// Sin reintentos: un `Stream` que falla (la base no se pudo leer) deja el error a la vista en vez de
/// quedarse en «cargando» (Riverpod 3 reintenta 10 veces).
Duration? _sinReintentos(int intento, Object error) => null;

/// De dónde sale el saldo: las tablas `venta` y `cobranza` de la DB local. Sin DB abierta, sus
/// `Stream` fallan con `FailureSaldoNoDisponible`.
final saldoPendienteRepositoryProvider = Provider<SaldoPendienteRepository>((ref) {
  if (ref.watch(dbLocalProvider) == null) return const SaldoPendienteSinBase();
  return SaldoPendienteRepositoryImpl(ref.watch(cobranzaLocalProvider));
});

/// La venta con lo cobrado y lo que debe; `null` si no está o se dio de baja.
final saldoDeLaVentaProvider = StreamProvider.autoDispose.family<VentaConSaldo?, String>(
  (ref, ventaId) => ref.watch(saldoPendienteRepositoryProvider).observarVenta(ventaId),
  retry: _sinReintentos,
);

/// Lo que debe la persona (centavos), sumando sus ventas vivas.
final saldoDeLaPersonaProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, personaId) => ref.watch(saldoPendienteRepositoryProvider).observarDePersona(personaId),
  retry: _sinReintentos,
);

/// Lo que se debe en la ubicación (centavos), sumando las ventas de las personas de todos sus
/// espacios.
final saldoDeLaUbicacionProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, ubicacionId) =>
      ref.watch(saldoPendienteRepositoryProvider).observarDeUbicacion(ubicacionId),
  retry: _sinReintentos,
);

/// Lo que le deben al colportor (centavos) en total, sumando todas sus ventas vivas.
final saldoTotalDelColportorProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, colportorId) => ref.watch(saldoPendienteRepositoryProvider).observarTotal(colportorId),
  retry: _sinReintentos,
);

// Plan de cuotas (HU-COB-004, #399): cada cuota es una cita de cobranza con su venta y su monto.

/// El plan de cuotas de una venta en la DB local: las citas de cobranza con monto, sus cobros y su
/// saldo. Sin DB abierta no hay dónde leer ni guardar: lanza, y quien lo lee lo traduce a un error de
/// la pantalla.
final planDeCuotasRepositoryProvider = Provider<PlanDeCuotasRepository>((ref) {
  final db = ref.watch(dbLocalProvider);
  if (db == null) throw StateError('La base de datos local no está abierta');
  return PlanDeCuotasRepositoryImpl(
    CuotasLocalDataSourceDrift(
      db,
      encolador: ref.watch(encoladorSyncProvider),
      estadoDeLasCasas: ref.watch(houseStatusUpdaterProvider),
    ),
  );
});

/// Arma el plan de cuotas de una venta (vista 30 A, 30A-01 a 30A-08).
final armarPlanDeCuotasUseCaseProvider = Provider<ArmarPlanDeCuotasUseCase>(
  (ref) => ArmarPlanDeCuotasUseCase(
    ref.watch(planDeCuotasRepositoryProvider),
    ref.watch(recordatoriosProvider),
    ahora: ref.watch(relojCobroProvider),
  ),
);

/// Modifica las cuotas que no están cerradas (30A-09).
final modificarCuotasUseCaseProvider = Provider<ModificarCuotasUseCase>(
  (ref) => ModificarCuotasUseCase(
    ref.watch(planDeCuotasRepositoryProvider),
    ahora: ref.watch(relojCobroProvider),
  ),
);

/// El plan de la venta con sus cuotas al día después de cada cobro, cada alta y cada cancelación;
/// `null` si la venta no está o se dio de baja. Si no se puede leer, falla con
/// `FailureCuotasNoDisponibles` (no se lee como «sin plan»).
final planDeLaVentaProvider = StreamProvider.autoDispose.family<PlanDeCuotas?, String>((
  ref,
  ventaId,
) {
  final PlanDeCuotasRepository repositorio;
  try {
    repositorio = ref.watch(planDeCuotasRepositoryProvider);
  } on StateError {
    return Stream<PlanDeCuotas?>.error(const FailureCuotasNoDisponibles());
  }
  return repositorio.observar(ventaId);
}, retry: _sinReintentos);
