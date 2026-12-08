import 'package:equatable/equatable.dart';

/// Las pestañas de «Mi stock» (vista 40 C·01 y C·02): los libros, las revistas y los misioneros. Los
/// materiales de trabajo (`MATERIAL`) tienen su pestaña solo si la colportora tiene alguno.
enum CategoriaDelStock {
  libros('Libros'),
  revistas('Revistas'),
  misioneros('Misioneros'),
  materiales('Materiales');

  const CategoriaDelStock(this.rotulo);

  final String rotulo;
}

/// Por qué se ajusta el stock: una lista cerrada, sin texto libre (decisión de Cristian, 28/10, «Ajuste
/// stock»; backend-supabase 0148). El [codigo] es el que sube al servidor.
enum MotivoDeAjuste {
  stockInicial('STOCK_INICIAL', 'Stock inicial'),
  librosDaniados('LIBROS_DANIADOS', 'Libros dañados'),
  conteo('CONTEO', 'Conteo');

  const MotivoDeAjuste(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  /// El motivo de un código del servidor, o `null` si esta versión no lo conoce.
  static MotivoDeAjuste? desdeCodigo(String? codigo) {
    for (final m in values) {
      if (m.codigo == codigo) return m;
    }
    return null;
  }
}

/// Para qué lado va un ajuste: «Entran» suma al stock y «Salen» resta (`AJUSTE_ENTRADA` o `AJUSTE_SALIDA`).
enum SentidoDeAjuste {
  entran('AJUSTE_ENTRADA'),
  salen('AJUSTE_SALIDA');

  const SentidoDeAjuste(this.tipo);

  /// El `tipo` de `movimiento_stock` que sube al servidor.
  final String tipo;
}

/// El ajuste que la colportora hizo hoy a un producto, para el renglón «Ajustaste hoy: +10 por stock
/// inicial» (vista 40 D·07).
final class AjusteDeHoy extends Equatable {
  const AjusteDeHoy({required this.sentido, required this.cantidad, required this.motivo});

  final SentidoDeAjuste sentido;
  final int cantidad;

  /// `null` si el motivo no es de la lista que esta versión conoce.
  final MotivoDeAjuste? motivo;

  /// `+10` o `−3`.
  int get conSigno => sentido == SentidoDeAjuste.entran ? cantidad : -cantidad;

  @override
  List<Object?> get props => [sentido, cantidad, motivo];
}

/// Un producto en «Mi stock» (vista 40 C·01): cuánto tiene la colportora hoy y de dónde sale ese número.
final class ProductoEnMiStock extends Equatable {
  const ProductoEnMiStock({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.tengo,
    this.esBonificable = false,
    this.delServidor,
    this.entregadoSinSubir = 0,
    this.porEntregar = 0,
    this.ultimoPedido,
    this.ajusteDeHoy,
  });

  final String id;
  final String nombre;
  final CategoriaDelStock categoria;

  /// Cuenta para la beca: la etiqueta «Bonificable».
  final bool esBonificable;

  /// Lo que tiene **ahora**: lo que dice el servidor menos lo que la colportora entregó y el servidor todavía
  /// no descontó, más lo recibido, devuelto y ajustado que todavía no volvió en el pull (HU-STK-004,
  /// HU-STK-007). Puede ser negativo: el descuadre (S46).
  final int tengo;

  /// Lo que dice la última bajada del servidor, o `null` si todavía no le registra stock de este producto.
  final int? delServidor;

  /// Las unidades entregadas desde este teléfono que el servidor todavía no descontó (nunca negativo): con
  /// ellas se dice «tu stock registrado era N y entregaste M» (vista 40 C·04).
  final int entregadoSinSubir;

  /// Las unidades vendidas que todavía hay que entregar (HU-VEN-003).
  final int porEntregar;

  /// Cuándo fue el último pedido a la casa editora (autorizado o recibido) que incluyó este producto.
  final DateTime? ultimoPedido;

  /// El último ajuste que la colportora hizo hoy a este producto, si hizo.
  final AjusteDeHoy? ajusteDeHoy;

  /// Hay algo que el servidor todavía no reflejó: lo que se ve no es lo que bajó del servidor (C·03).
  bool get sinSubir => tengo != (delServidor ?? 0);

  /// Tiene menos de cero: entregó más de lo que tenía registrado (C·04).
  bool get descuadre => tengo < 0;

  /// Lo que decía el stock antes de las entregas sin subir: «tu stock registrado era N».
  int get registrado => tengo + entregadoSinSubir;

  @override
  List<Object?> get props => [
    id,
    nombre,
    categoria,
    esBonificable,
    tengo,
    delServidor,
    entregadoSinSubir,
    porEntregar,
    ultimoPedido,
    ajusteDeHoy,
  ];
}

/// Qué clase de movimiento es un renglón del historial de un producto (vista 40 C·08).
enum ClaseDeMovimiento {
  entrega,
  entregaAnulada,
  entregaCorregida,
  transferenciaQueSale,
  transferenciaQueEntra,
  ajuste,
  pedidoRecibido,
  devolucion,
  devolucionAnulada,
  misionero,
  misioneroAnulado,

  /// Un tipo que esta versión de la app no conoce: se muestra como «Movimiento».
  otro,
}

/// Un renglón del historial de un libro: cuándo, de qué clase, cuánto entró o salió y si el servidor ya lo
/// tiene (vista 40 C·08). El historial no se edita: un ajuste equivocado se corrige con otro ajuste. Los textos
/// los arma la pantalla; acá solo están los datos.
final class MovimientoDeStock extends Equatable {
  const MovimientoDeStock({
    required this.id,
    required this.clase,
    required this.cuando,
    required this.unidades,
    this.contraparte,
    this.talonario,
    this.numeroDePedido,
    this.motivo,
    this.loCargoElla = false,
    this.autorizada = false,
    this.sinSubir = false,
    this.rechazado = false,
  });

  final String id;
  final ClaseDeMovimiento clase;
  final DateTime cuando;

  /// Con signo: `+10` entró, `−3` salió.
  final int unidades;

  /// El nombre de la otra colportora de una transferencia, si el teléfono lo sabe.
  final String? contraparte;

  /// El número del talonario de la venta de una entrega («Venta 0042»).
  final String? talonario;

  /// El número del pedido recibido («PEDIDO 0139»).
  final int? numeroDePedido;

  /// El motivo de un ajuste, si es de la lista que esta versión conoce.
  final MotivoDeAjuste? motivo;

  /// El ajuste lo cargó ella (y no otra persona).
  final bool loCargoElla;

  /// La transferencia que movió el stock estaba autorizada.
  final bool autorizada;

  /// El servidor todavía no lo tiene: sube con la próxima sincronización.
  final bool sinSubir;

  /// El servidor no lo aceptó: no cuenta en lo que tiene y hay que hacerlo de nuevo si hace falta.
  final bool rechazado;

  @override
  List<Object?> get props => [
    id,
    clase,
    cuando,
    unidades,
    contraparte,
    talonario,
    numeroDePedido,
    motivo,
    loCargoElla,
    autorizada,
    sinSubir,
    rechazado,
  ];
}
