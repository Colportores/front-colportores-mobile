import '../../../mapa/data/models/auditoria_json.dart';
import '../../domain/entities/ajuste_de_stock.dart';

/// DTO del ajuste de stock: la fila que se encola para el sync, con los nombres de columna de
/// `public.movimiento_stock` (backend-supabase 0148) y las fechas en ISO-8601 UTC.
///
/// El teléfono manda solo `id`, `producto_id`, `tipo`, `cantidad` y `motivo` (más la auditoría): `usuario_id`
/// (el del JWT), `fecha` (el momento en que llega) y los ids de origen los pone el servidor y el push los
/// descartaría. Un test fija la lista exacta de claves. **Sin dato de ninguna persona**: el motivo es un
/// código de una lista, nunca texto libre.
abstract final class MovimientoStockModel {
  static Map<String, Object?> ajusteAJson(AjusteDeStock a) => {
    'id': a.id,
    'producto_id': a.productoId,
    'tipo': a.sentido.tipo,
    'cantidad': a.cantidad,
    'motivo': a.motivo.codigo,
    ...auditoriaAJson(a.auditoria),
  };
}
