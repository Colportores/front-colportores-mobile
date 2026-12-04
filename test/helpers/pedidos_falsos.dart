// Falsos de los pedidos a la casa editora (HU-STK-009, #387): productos del canvas 37A, situaciones y un
// repositorio que el test maneja.
import 'dart:async';

import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/armado_del_pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/armado_del_pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/llegada_tardia_del_pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/pedido_repository.dart';
import 'package:colportores_mobile/features/pedidos/domain/repositories/recepcion_del_pedido_repository.dart';
import 'package:dartz/dartz.dart';

/// Los productos del canvas 37A·01: dos libros bonificables, dos revistas y un misionero.
const saludYHogar = ProductoPedible(
  id: 'p-salud',
  nombre: 'Salud y Hogar',
  categoriaDelCatalogo: CategoriaDeProducto.bonificables,
  precioDeCompraCentavos: 187000,
  stock: 2,
  esBonificable: true,
);
const nuestrosHijos = ProductoPedible(
  id: 'p-hijos',
  nombre: 'Nuestros Hijos',
  categoriaDelCatalogo: CategoriaDeProducto.bonificables,
  precioDeCompraCentavos: 133000,
  esBonificable: true,
);
const vidaFeliz = ProductoPedible(
  id: 'p-vida',
  nombre: 'Vida Feliz',
  categoriaDelCatalogo: CategoriaDeProducto.revistas,
  precioDeCompraCentavos: 8500,
  stock: 8,
);
const nuestraSalud = ProductoPedible(
  id: 'p-nsalud',
  nombre: 'Nuestra Salud',
  categoriaDelCatalogo: CategoriaDeProducto.revistas,
  precioDeCompraCentavos: 8500,
  stock: 3,
);
const elCamino = ProductoPedible(
  id: 'p-camino',
  nombre: 'El camino a Cristo',
  categoriaDelCatalogo: CategoriaDeProducto.misioneros,
  precioDeCompraCentavos: 6000,
  stock: 5,
);

const productosDelCanvas = [saludYHogar, nuestrosHijos, vidaFeliz, nuestraSalud, elCamino];

/// 23/11/2026 12:00 en Montevideo.
final ahoraPedidos = DateTime.utc(2026, 11, 23, 15);

/// La situación del canvas 37A·01: debe $ 18.400, tiene $ 9.700 por cobrar y 4 libros por entregar. Con
/// [limitePesos] la campaña tiene límite (37A·02: $ 30.000).
SituacionDelColportor situacionDelCanvas({int? limitePesos, DateTime? bajadoEn}) =>
    SituacionDelColportor(
      deudaActualCentavos: 1840000,
      porCobrarCentavos: 970000,
      librosPorEntregar: 4,
      limiteDeudaCentavos: limitePesos == null ? null : limitePesos * 100,
      deudaLeidaEn: bajadoEn ?? DateTime.utc(2026, 11, 23, 14),
    );

Pedido pedidoDe({
  String id = 'ped-1',
  EstadoDelPedido estado = EstadoDelPedido.porAutorizar,
  List<LineaDelPedido>? lineas,
  DateTime? fecha,
  int montoCentavos = 1184000,
  bool excedeLimite = false,
  int? montoAutorizadoCentavos,
  String? motivoRechazo,
  int? numero,
  CausaDelRechazoAlEnviar? rechazoAlEnviar,
  CausaDelRechazoAlConfirmar? rechazoAlConfirmar,
  DateTime? despachadoEn,
  DateTime? recibidoEn,
  CausaDelRechazoDeLaLlegada? rechazoDeLaLlegada,
}) {
  final f = fecha ?? ahoraPedidos;
  return Pedido(
    id: id,
    colportorId: 'col-1',
    estado: estado,
    lineas:
        lineas ??
        [
          LineaDelPedido(id: '$id-l1', productoId: 'p-salud', cantidad: 4),
          LineaDelPedido(id: '$id-l2', productoId: 'p-hijos', cantidad: 2),
          LineaDelPedido(id: '$id-l3', productoId: 'p-vida', cantidad: 20),
        ],
    fecha: f,
    montoCentavos: montoCentavos,
    excedeLimite: excedeLimite,
    montoAutorizadoCentavos: montoAutorizadoCentavos,
    motivoRechazo: motivoRechazo,
    numero: numero,
    rechazoAlEnviar: rechazoAlEnviar,
    rechazoAlConfirmar: rechazoAlConfirmar,
    despachadoEn: despachadoEn,
    recibidoEn: recibidoEn,
    rechazoDeLaLlegada: rechazoDeLaLlegada,
    auditoria: Auditoria(createdAt: f, updatedAt: f, createdBy: 'col-1'),
  );
}

/// Un repositorio de pedidos que el test maneja: guarda lo que se envía, puede fallar o quedarse esperando.
final class PedidosFalsos implements PedidoRepository {
  PedidosFalsos([List<Pedido> iniciales = const []]) {
    pedidos.addAll(iniciales);
  }

  final pedidos = <Pedido>[];
  final enviados = <Pedido>[];
  final cancelados = <String>[];
  final _cambios = StreamController<void>.broadcast();

  /// Las próximas respuestas de [enviar] son estas fallas, de a una.
  final fallasAlEnviar = <Failure>[];

  /// Las próximas respuestas de [cancelar] son estas fallas, de a una.
  final fallasAlCancelar = <Failure>[];

  /// Si no es `null`, [enviar] espera a que se complete.
  Completer<void>? esperaAlEnviar;

  /// Si no es `null`, [cancelar] espera a que se complete.
  Completer<void>? esperaAlCancelar;

  /// Si no es `null`, [observar] espera a que se complete antes de emitir (la carga de 37B·05).
  Completer<void>? esperaLectura;

  /// Si es `true`, [observar] falla.
  bool fallaAlLeer = false;

  var llamadasAEnviar = 0;
  var llamadasACancelar = 0;
  var lecturas = 0;

  void cambiar() => _cambios.add(null);

  @override
  Future<Either<Failure, PedidoEnviado>> enviar(Pedido pedido) async {
    llamadasAEnviar++;
    enviados.add(pedido);
    await esperaAlEnviar?.future;
    if (fallasAlEnviar.isNotEmpty) return Left(fallasAlEnviar.removeAt(0));
    final ya = pedidos.any((p) => p.id == pedido.id);
    if (!ya) pedidos.insert(0, pedido);
    cambiar();
    return Right(PedidoEnviado(pedido: pedido, yaEstaba: ya));
  }

  @override
  Future<Either<Failure, Pedido>> cancelar({
    required String id,
    required String colportorId,
    required DateTime ahora,
  }) async {
    llamadasACancelar++;
    cancelados.add(id);
    await esperaAlCancelar?.future;
    if (fallasAlCancelar.isNotEmpty) return Left(fallasAlCancelar.removeAt(0));
    final i = pedidos.indexWhere((p) => p.id == id);
    if (i < 0) return const Left(FailurePedidoNoCancelable());
    final actual = pedidos[i];
    final cancelado = Pedido(
      id: actual.id,
      colportorId: actual.colportorId,
      estado: EstadoDelPedido.cancelado,
      lineas: actual.lineas,
      fecha: actual.fecha,
      montoCentavos: actual.montoCentavos,
      excedeLimite: actual.excedeLimite,
      auditoria: actual.auditoria,
    );
    pedidos[i] = cancelado;
    cambiar();
    return Right(cancelado);
  }

  @override
  Stream<List<Pedido>> observar(String colportorId) async* {
    lecturas++;
    await esperaLectura?.future;
    if (fallaAlLeer) throw const FailurePedidosNoDisponibles();
    yield List.of(pedidos);
    await for (final _ in _cambios.stream) {
      yield List.of(pedidos);
    }
  }
}

/// Un pedido despachado con las líneas del canvas 37C (4 Salud y Hogar, 2 Nuestros Hijos, 20 Vida Feliz).
Pedido despachadoDe({String id = 'desp-1', List<LineaDelPedido>? lineas}) => pedidoDe(
  id: id,
  estado: EstadoDelPedido.despachado,
  fecha: DateTime(2026, 10, 15, 12),
  montoCentavos: 1184000,
  montoAutorizadoCentavos: 1184000,
  numero: 200,
  lineas: lineas,
);

/// Un pedido Autorizado (sin pasar por «En camino»), con el mismo contenido que [despachadoDe]: 4 + 2 + 20
/// unidades (#842, docs-organizacion#249). `numero` 201, sin `despachadoEn`.
Pedido autorizadoDe({String id = 'aut-1', List<LineaDelPedido>? lineas}) => pedidoDe(
  id: id,
  estado: EstadoDelPedido.autorizado,
  fecha: DateTime(2026, 10, 15, 12),
  montoCentavos: 1184000,
  montoAutorizadoCentavos: 1184000,
  numero: 201,
  lineas: lineas,
);

/// Lo despachado, para componer casos: `LineaDelPedido(id: '$id-l1', …)`.
List<LineaDelPedido> lineasDespachadas(String id, List<int> cantidades) => [
  for (var i = 0; i < cantidades.length; i++)
    LineaDelPedido(
      id: '$id-l${i + 1}',
      productoId: const ['p-salud', 'p-hijos', 'p-vida', 'p-nsalud', 'p-camino'][i % 5],
      cantidad: cantidades[i],
    ),
];

/// El repositorio de «confirmar lo recibido» que el test maneja (#790): pasa el pedido a recibido en
/// [pedidos], puede fallar, lanzar o quedarse esperando.
final class RecepcionFalsa implements RecepcionDelPedidoRepository {
  RecepcionFalsa(this.pedidos);

  final PedidosFalsos pedidos;
  final confirmadas = <RecepcionDelPedido>[];

  /// Las próximas respuestas de [confirmar] son estas fallas, de a una.
  final fallas = <Failure>[];

  /// Si es `true`, la próxima llamada a [confirmar] lanza (una excepción que no es una [Failure]).
  bool lanzarLaProxima = false;

  /// Si no es `null`, [confirmar] espera a que se complete.
  Completer<void>? espera;

  /// Cuándo se guardó lo recibido en el pedido que devuelve.
  DateTime cuando = DateTime(2026, 11, 23, 14, 40);

  var llamadas = 0;

  @override
  Future<Either<Failure, Pedido>> confirmar(
    RecepcionDelPedido recepcion, {
    required DateTime ahora,
  }) async {
    llamadas++;
    confirmadas.add(recepcion);
    await espera?.future;
    if (lanzarLaProxima) {
      lanzarLaProxima = false;
      throw StateError('se cayó');
    }
    if (fallas.isNotEmpty) return Left(fallas.removeAt(0));
    final i = pedidos.pedidos.indexWhere((p) => p.id == recepcion.pedidoId);
    if (i < 0) return const Left(FailureRecepcionInvalida());
    final actual = pedidos.pedidos[i];
    final recibido = Pedido(
      id: actual.id,
      colportorId: actual.colportorId,
      estado: EstadoDelPedido.recibido,
      lineas: [
        for (final l in actual.lineas)
          LineaDelPedido(
            id: l.id,
            productoId: l.productoId,
            cantidad: l.cantidad,
            cantidadAutorizada: l.cantidadAutorizada,
            precioUnitarioCentavos: l.precioUnitarioCentavos,
            cantidadRecibida: recepcion.recibidoPorLinea[l.id],
          ),
      ],
      fecha: actual.fecha,
      montoCentavos: actual.montoCentavos,
      montoAutorizadoCentavos: actual.montoAutorizadoCentavos,
      numero: actual.numero,
      auditoria: Auditoria(createdAt: actual.fecha, updatedAt: cuando, createdBy: 'col-1'),
    );
    pedidos.pedidos[i] = recibido;
    pedidos.cambiar();
    return Right(recibido);
  }
}

/// Un pedido ya recibido al que le falta llegar algo (#820, «Llegó tarde»): 4 de Salud y Hogar (llegaron 4),
/// 2 de Nuestros Hijos (llegó 1, falta 1) y 20 de Vida Feliz (llegaron 19, falta 1). [faltan] pisa lo que falta
/// de cada línea, en ese orden.
Pedido recibidoConFaltaDe({
  String id = 'rec-1',
  List<int> faltan = const [0, 1, 1],
  CausaDelRechazoDeLaLlegada? rechazoDeLaLlegada,
}) {
  const cantidades = [4, 2, 20];
  return pedidoDe(
    id: id,
    estado: EstadoDelPedido.recibido,
    fecha: DateTime(2026, 10, 15, 12),
    montoAutorizadoCentavos: 1184000,
    numero: 201,
    recibidoEn: DateTime(2026, 11, 20, 14, 40),
    rechazoDeLaLlegada: rechazoDeLaLlegada,
    lineas: [
      for (var i = 0; i < cantidades.length; i++)
        LineaDelPedido(
          id: '$id-l${i + 1}',
          productoId: const ['p-salud', 'p-hijos', 'p-vida'][i],
          cantidad: cantidades[i],
          cantidadRecibida: cantidades[i] - faltan[i],
          faltaLlegar: faltan[i],
        ),
    ],
  );
}

/// El repositorio de «confirmar lo que llegó» que el test maneja (#820): suma lo que llegó a lo recibido de
/// cada línea y baja lo que falta, en [pedidos].
base class LlegadaTardiaFalsa implements LlegadaTardiaDelPedidoRepository {
  LlegadaTardiaFalsa(this.pedidos);

  final PedidosFalsos pedidos;
  final confirmadas = <LlegadaTardiaDelPedido>[];

  /// Las próximas respuestas de [confirmar] son estas fallas, de a una.
  final fallas = <Failure>[];

  /// Si no es `null`, [confirmar] espera a que se complete.
  Completer<void>? espera;

  var llamadas = 0;

  @override
  Future<Either<Failure, Pedido>> confirmar(
    LlegadaTardiaDelPedido llegada, {
    required DateTime ahora,
  }) async {
    llamadas++;
    confirmadas.add(llegada);
    await espera?.future;
    if (fallas.isNotEmpty) return Left(fallas.removeAt(0));
    final i = pedidos.pedidos.indexWhere((p) => p.id == llegada.pedidoId);
    if (i < 0) return const Left(FailureRecepcionInvalida());
    final actual = pedidos.pedidos[i];
    final nuevo = Pedido(
      id: actual.id,
      colportorId: actual.colportorId,
      estado: actual.estado,
      lineas: [
        for (final l in actual.lineas)
          LineaDelPedido(
            id: l.id,
            productoId: l.productoId,
            cantidad: l.cantidad,
            cantidadAutorizada: l.cantidadAutorizada,
            precioUnitarioCentavos: l.precioUnitarioCentavos,
            cantidadRecibida: l.cantidadRecibida,
            cantidadRecibidaTarde: l.cantidadRecibidaTarde + (llegada.llegoPorLinea[l.id] ?? 0),
            faltaLlegar: l.faltaLlegar - (llegada.llegoPorLinea[l.id] ?? 0),
          ),
      ],
      fecha: actual.fecha,
      montoCentavos: actual.montoCentavos,
      montoAutorizadoCentavos: actual.montoAutorizadoCentavos,
      numero: actual.numero,
      recibidoEn: actual.recibidoEn,
      auditoria: actual.auditoria,
    );
    pedidos.pedidos[i] = nuevo;
    pedidos.cambiar();
    return Right(nuevo);
  }
}

/// De dónde salen los productos y el contexto en los tests de pantalla.
final class ArmadoFalso implements ArmadoDelPedidoRepository {
  ArmadoFalso({
    this.productos = productosDelCanvas,
    this.contexto = const ContextoLocalDelPedido(librosPorEntregar: 4),
    this.fallaProductos = false,
    this.nombres = const {
      'p-salud': 'Salud y Hogar',
      'p-hijos': 'Nuestros Hijos',
      'p-vida': 'Vida Feliz',
    },
  });

  List<ProductoPedible> productos;
  ContextoLocalDelPedido contexto;
  bool fallaProductos;
  Map<String, String> nombres;

  @override
  Stream<List<ProductoPedible>> observarProductos(String colportorId) {
    if (fallaProductos) return Stream.error(const FailurePedidosNoDisponibles());
    return Stream.value(productos);
  }

  @override
  Stream<Map<String, String>> observarNombres() => Stream.value(nombres);

  @override
  Stream<ContextoLocalDelPedido> observarContexto(String colportorId, DateTime hoy) =>
      Stream.value(contexto);
}
