import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../../../ventas/domain/entities/venta_para_devolver.dart' show CuentaDeLaVenta;
import 'cobranza.dart';
import 'cuota.dart';
import 'venta_con_saldo.dart';

/// Cómo estaba un cobro antes de corregirle el monto o el medio, mientras el servidor no confirmó la
/// corrección (vista 30 C: 30C-07, «Antes decía $ 600 en efectivo», y 30C-09, el cobro que vuelve a como
/// estaba). Solo lo que una corrección puede cambiar; sin dato del cliente.
final class CobroAntesDeCorregir extends Equatable {
  const CobroAntesDeCorregir({
    required this.montoCentavos,
    required this.medio,
    this.tarjetaTipo,
    this.tarjetaMarca,
    this.numeroAprobacion,
    this.referenciaTransferencia,
    this.bancoOrigen,
    this.corregidoAt,
  });

  final int montoCentavos;
  final MedioCobranza medio;
  final TipoTarjeta? tarjetaTipo;
  final String? tarjetaMarca;
  final String? numeroAprobacion;
  final String? referenciaTransferencia;
  final String? bancoOrigen;

  /// La hora de la corrección anterior que ya había confirmado el servidor, si la había.
  final DateTime? corregidoAt;

  @override
  List<Object?> get props => [
    montoCentavos,
    medio,
    tarjetaTipo,
    tarjetaMarca,
    numeroAprobacion,
    referenciaTransferencia,
    bancoOrigen,
    corregidoAt,
  ];
}

/// Un cobro con la venta que paga y a quién se le cobró (vista 30 B, «Detalle del cobro», HU-COB-006).
///
/// Es una lectura del teléfono: lleva el nombre del cliente, así que **no** se imprime ni va a los logs
/// (`stringify` apagado), y nunca viaja al servidor (ADR-004, R-CB03).
final class DetalleDelCobro extends Equatable {
  const DetalleDelCobro({
    required this.cobranza,
    required this.venta,
    this.cliente,
    this.antes,
    this.rechazoDeLaCorreccion,
  });

  final Cobranza cobranza;

  /// La venta, con el saldo de ahora: si el cobro está anulado, ya no lo cuenta (30B-05).
  final VentaConSaldo venta;

  /// «María Fernández», o `null` si la venta quedó sin persona o no se pudo leer.
  final String? cliente;

  /// Cómo estaba el cobro antes de la última corrección, mientras el servidor no la confirmó (30C-07);
  /// `null` si nunca se corrigió o si ya no se sabe (por ejemplo, el cobro bajó corregido del servidor).
  final CobroAntesDeCorregir? antes;

  /// El código con que el servidor rechazó la última corrección (`CB007`, `CB009`…), o `null` si no la
  /// rechazó (30C-09). Con el rechazo, el cobro ya volvió a como estaba y quedó fijo.
  final String? rechazoDeLaCorreccion;

  bool get correccionRechazada => rechazoDeLaCorreccion != null;

  /// Lo que dura la ventana para anular, desde el cobro (S40; decisión de Cristian, 23/10, «Anular 72 h»).
  static const ventana = Duration(hours: 72);

  /// Hasta cuándo se puede anular (UTC), inclusive: 72 h después de la fecha del cobro, que es desde donde
  /// el servidor cuenta.
  DateTime get puedeAnularseHasta => cobranza.fecha.add(ventana);

  /// Si en [ahora] todavía se puede anular por el plazo (no mira si ya está anulado ni el ticket).
  bool dentroDelPlazo(DateTime ahora) => !ahora.toUtc().isAfter(puedeAnularseHasta);

  /// Lo que debería la venta si este cobro no existiera: lo que se podría cobrar si se corrigiera, el monto de
  /// este cobro más el saldo de hoy, con las devoluciones adentro (la misma cuenta de la venta, nunca
  /// negativa). Es el tope del monto corregido (30C-04).
  int get saldoSinElCobroCentavos => CuentaDeLaVenta(
    montoTotalCentavos: venta.montoTotalCentavos,
    cobradoCentavos: math.max(0, venta.cobradoCentavos - cobranza.montoCentavos),
    devueltoCentavos: venta.devueltoCentavos,
  ).saldoCentavos;

  /// Hasta cuándo se puede corregir (UTC): el mismo plazo que para anular («Cobro fijo», 27/10).
  DateTime get puedeCorregirseHasta => puedeAnularseHasta;

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [cobranza, venta, cliente, antes, rechazoDeLaCorreccion];
}

/// Lo que dejó anular un cobro: cómo quedó y si ya estaba anulado (un doble toque o un reintento: no se
/// escribió nada).
final class AnulacionHecha extends Equatable {
  const AnulacionHecha({required this.detalle, this.yaEstaba = false});

  final DetalleDelCobro detalle;
  final bool yaEstaba;

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [detalle, yaEstaba];
}

/// Lo que dejó corregir un cobro: cómo quedó, si ya estaba así (un doble toque o un reintento: no se
/// escribió nada) y las cuotas del plan que la corrección dejó parciales o vencidas, para preguntar «¿Cuándo
/// volvés a cobrar?» (30C-14; decisión de Cristian, 30/11: no se reprograma nada sin que ella elija).
final class CorreccionHecha extends Equatable {
  const CorreccionHecha({
    required this.detalle,
    this.yaEstaba = false,
    this.cuotasPorReprogramar = const [],
  });

  final DetalleDelCobro detalle;
  final bool yaEstaba;

  /// Las cuotas que la corrección reabrió y quedaron parciales o vencidas, por orden de fecha.
  final List<Cuota> cuotasPorReprogramar;

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [detalle, yaEstaba, cuotasPorReprogramar];
}
