import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../entities/cobranza.dart';
import '../entities/cuota.dart';
import '../entities/detalle_del_cobro.dart';

/// Corregir el monto o el medio de un cobro (HU-COB-006, vista 30 C, #422 y #587). La corrección es **todo o
/// nada**, en una transacción local: cambia el cobro con la hora del teléfono (`corregido_at`), lo encola para
/// el sync, guarda cómo estaba, reabre o cierra las cuotas del plan que dejan de estar cubiertas o pasan a
/// estarlo, deja el `audit_log` y recalcula el color de la casa.
abstract interface class CorreccionDeCobroRepository {
  /// Corrige el cobro [cobranzaId] con la hora [ahora] del teléfono.
  ///
  /// - Si el cobro ya está como se pide (un doble toque o un reintento tras una falla), no escribe nada y
  ///   devuelve cómo está (`yaEstaba`), aunque la ventana ya haya pasado.
  /// - Pasadas las 72 h es [FailureCorreccionFueraDePlazo]; con el ticket validado,
  ///   [FailureCorreccionConTicketValidado]; ya anulado o rechazado por el servidor,
  ///   [FailureCorreccionDeCobroFijo]; un monto mayor a lo que se puede cobrar,
  ///   [FailureCorreccionMayorAlSaldo]; un cobro que no está, [FailureCobroAusente]; cualquier otra falla,
  ///   [FailureCobroNoCorregido]. Si falla, el cobro sigue como estaba.
  Future<Either<Failure, CorreccionHecha>> corregir({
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
  });

  /// Las cuotas del plan de la venta que quedarían **parciales o vencidas** si el cobro [cobranzaId] pasara a
  /// valer [montoCentavos] (30C-13): las que hoy están cubiertas y dejarían de estarlo. Sin plan, o si no
  /// queda ninguna así, la lista es vacía. No escribe nada.
  Future<Either<Failure, List<Cuota>>> cuotasQueQuedanSinCubrir({
    required String cobranzaId,
    required int montoCentavos,
    required DateTime ahora,
  });
}
