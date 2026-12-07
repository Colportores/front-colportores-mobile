import 'package:equatable/equatable.dart';

import '../../../../core/domain/entities/auditoria.dart';
import 'mi_stock.dart';

/// Un ajuste del stock propio (vista 40 D, HU-STK-004): la colportora carga su stock inicial o lo corrige
/// con una entrada o una salida y un motivo de la lista. Es un movimiento de `movimiento_stock` que sube por
/// el motor y **no se edita**: un ajuste equivocado se corrige con otro (decisión de Cristian, 28/10).
final class AjusteDeStock extends Equatable {
  const AjusteDeStock({
    required this.id,
    required this.colportorId,
    required this.productoId,
    required this.sentido,
    required this.cantidad,
    required this.motivo,
    required this.auditoria,
  });

  /// UUID del movimiento: lo genera quien abre la pantalla y se repite en los reintentos, así un doble toque o
  /// un reintento tras una falla no ajusta dos veces.
  final String id;

  /// La dueña del stock (el `usuario_id` que pone el servidor al subir).
  final String colportorId;

  final String productoId;
  final SentidoDeAjuste sentido;

  /// Siempre mayor que cero: el sentido dice para qué lado va.
  final int cantidad;
  final MotivoDeAjuste motivo;
  final Auditoria auditoria;

  /// Lo que suma o resta al stock: `+10` o `−3`.
  int get conSigno => sentido == SentidoDeAjuste.entran ? cantidad : -cantidad;

  @override
  List<Object?> get props => [id, colportorId, productoId, sentido, cantidad, motivo, auditoria];
}

/// Lo que devuelve guardar un ajuste: el ajuste y si ya estaba guardado (un segundo toque o un reintento con el
/// mismo id no escribe nada y responde lo mismo).
final class AjusteGuardado extends Equatable {
  const AjusteGuardado({required this.ajuste, this.yaEstaba = false});

  final AjusteDeStock ajuste;
  final bool yaEstaba;

  @override
  List<Object?> get props => [ajuste, yaEstaba];
}
