import '../../../../core/domain/entities/auditoria.dart';
import '../../../mapa/data/models/auditoria_json.dart';
import '../../domain/entities/pedido.dart';

/// DTO de [Pedido]: lo que se encola para el sync. [encabezadoAJson] y [lineaAJson] usan los nombres de
/// columna de `public.pedido_casa_editora` y `public.pedido_item` (backend-supabase, migración 0124) y las
/// fechas en ISO-8601 UTC.
///
/// El teléfono manda solo `id` y `estado` del pedido (nace `PENDIENTE_AUTORIZACION`; al cancelar, `CANCELADO`)
/// y `id`, `pedido_id`, `producto_id` y `cantidad` de cada línea, más la auditoría. Todo lo demás
/// (`colportor_id`, `coordinador_id`, `fecha_pedido`, `monto_total`, `origen`, `excede_limite`, `numero`,
/// `precio_unitario`…) lo pone el servidor y el push lo descartaría: **el precio de cada línea lo copia el
/// servidor del costo de la casa editora, nadie lo tipea**. Un test fija la lista exacta de claves.
///
/// Al confirmar lo recibido (HU-STK-009, 37C; backend-supabase 0216) suben dos cosas más: [recepcionDeLineaAJson]
/// (`id` y `cantidad_recibida` de cada línea, **antes**) y [recepcionDelPedidoAJson] (`id`, `estado` `RECIBIDO` y
/// `recibido_en`, **al final**).
///
/// Al confirmar lo que llegó después (HU-STK-009, «Llegó tarde», backend-supabase 0217) sube solo
/// [llegadaTardiaDeLineaAJson]: un `update` por línea, sin tocar el pedido.
abstract final class PedidoModel {
  static Map<String, Object?> encabezadoAJson(String id, EstadoDelPedido estado, Auditoria a) => {
    'id': id,
    'estado': estado.codigo,
    ...auditoriaAJson(a),
  };

  static Map<String, Object?> lineaAJson(LineaDelPedido l, String pedidoId, Auditoria a) => {
    'id': l.id,
    'pedido_id': pedidoId,
    'producto_id': l.productoId,
    'cantidad': l.cantidad,
    ...auditoriaAJson(a),
  };

  /// Lo que sube de una línea al confirmar lo recibido: cuántas unidades contó la colportora (0 a lo despachado).
  /// Va **antes** que el pedido: el servidor al pasar a `RECIBIDO` exige todas las líneas contadas (`RC002`).
  static Map<String, Object?> recepcionDeLineaAJson(String id, int cantidadRecibida, Auditoria a) =>
      {'id': id, 'cantidad_recibida': cantidadRecibida, ...auditoriaAJson(a)};

  /// Lo que sube del pedido al confirmar lo recibido: `RECIBIDO` y la hora de este teléfono en que la
  /// colportora confirmó (`recibido_en`, UTC; el servidor la valida: ni futura ni anterior al despacho, `RC004`).
  static Map<String, Object?> recepcionDelPedidoAJson(
    String id,
    DateTime recibidoEn,
    Auditoria a,
  ) => {
    'id': id,
    'estado': EstadoDelPedido.recibido.codigo,
    'recibido_en': recibidoEn.toUtc().toIso8601String(),
    ...auditoriaAJson(a),
  };

  /// Lo que sube de una línea al confirmar lo que llegó después de la primera recepción (0217): el **total**
  /// que llegó tarde (`cantidad_recibida_tarde`, no lo de esta vez, así un reintento no suma dos veces; va de 0
  /// a lo que faltó y no baja) y la hora de este teléfono en que la colportora lo confirmó (`recibido_tarde_en`,
  /// UTC; el servidor la valida como `recibido_en`: ni futura ni anterior al despacho, `RC004`). El pedido no se
  /// vuelve a subir.
  static Map<String, Object?> llegadaTardiaDeLineaAJson(
    String id,
    int totalLlegadoTarde,
    DateTime recibidoTardeEn,
    Auditoria a,
  ) => {
    'id': id,
    'cantidad_recibida_tarde': totalLlegadoTarde,
    'recibido_tarde_en': recibidoTardeEn.toUtc().toIso8601String(),
    ...auditoriaAJson(a),
  };
}
