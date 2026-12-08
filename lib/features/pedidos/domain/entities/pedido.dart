import 'package:equatable/equatable.dart';

import '../../../../core/domain/entities/auditoria.dart';

/// En qué punto está un pedido a la casa editora (`pedido_casa_editora.estado`, HU-STK-003 y HU-STK-009).
enum EstadoDelPedido {
  /// Armado en el teléfono; todavía no lo decidió el coordinador (`PENDIENTE_AUTORIZACION`).
  porAutorizar('PENDIENTE_AUTORIZACION'),
  autorizado('AUTORIZADO'),
  despachado('DESPACHADO'),
  recibido('RECIBIDO'),

  /// El coordinador no lo autorizó (`RECHAZADO`, con su motivo): en pantalla es «No autorizado».
  rechazado('RECHAZADO'),

  /// Lo canceló la colportora antes de que lo autorizaran. No se borra (HU-STK-009).
  cancelado('CANCELADO'),

  /// El servidor no aceptó el pedido al sincronizar (el alta quedó `INVALID` en la cola de sync, #748): no
  /// llegó y no hay quien lo decida. **No es un estado del servidor**: se deriva de la cola al leer, nunca se
  /// guarda ni viaja, y por eso no tiene código. Si la cola lo reintenta y el servidor lo acepta, vuelve a
  /// «por autorizar» solo. No se borra nada (una operación rechazada nunca se descarta).
  noSeEnvio(''),

  /// El servidor no aceptó la confirmación de lo recibido (el `update` a `RECIBIDO` quedó `INVALID` en la cola
  /// de sync, #805): el teléfono lo tiene recibido pero el servidor no. **No es un estado del servidor**: se
  /// deriva de la cola al leer, nunca se guarda ni viaja. La confirmación no se descarta ni se reintenta sola.
  noSePudoConfirmar('');

  const EstadoDelPedido(this.codigo);

  /// Lo que viaja al servidor y baja de él.
  final String codigo;

  /// Un código que esta versión no conoce se deja como «por autorizar»: el pedido no desaparece y, como
  /// mucho, la colportora ve que todavía no se decidió.
  static EstadoDelPedido desdeCodigo(String codigo) => values.firstWhere(
    (e) => e != noSeEnvio && e != noSePudoConfirmar && e.codigo == codigo,
    orElse: () => porAutorizar,
  );

  /// Mientras está por autorizar la colportora lo puede cancelar; después lo decide el coordinador.
  bool get sePuedeCancelar => this == porAutorizar;

  /// Un pedido autorizado se confirma como recibido: el despacho va por fuera de la app (decisión de Cristian,
  /// 03/12, docs-organizacion#249), así que no hay que esperar a que nadie lo marque. Uno que ya venga
  /// `DESPACHADO` (datos viejos) se confirma igual. Antes de que lo autoricen no hay nada que recibir y después
  /// ya se confirmó (37C, HU-STK-009).
  bool get sePuedeConfirmarLoRecibido => this == autorizado || this == despachado;

  /// El coordinador ya dijo que sí y todavía no se confirmó lo recibido: el filtro «Autorizados» de «Mis
  /// pedidos». Un `DESPACHADO` viejo cuenta igual.
  bool get estaAutorizado => this == autorizado || this == despachado;
}

/// Por qué el servidor no aceptó el alta de un pedido al sincronizar (el código del rechazo de la cola, en
/// contrato-sync-engine §2 «Pedido a la casa editora»).
enum CausaDelRechazoAlEnviar {
  /// `42501`: la fecha del pedido no cae en la ventana de su inscripción a una campaña.
  fueraDeLaCampania,

  /// Cualquier otro código: el servidor no lo aceptó y el teléfono no sabe decir por qué.
  otra;

  /// El código con que el servidor rechazó el alta (`sync_queue.code`).
  static CausaDelRechazoAlEnviar desdeCodigo(String codigo) =>
      codigo == '42501' ? fueraDeLaCampania : otra;
}

/// Por qué el servidor no aceptó la confirmación de lo recibido (el código del rechazo de la cola, en
/// contrato-sync-engine §2 «Pedido a la casa editora», backend-supabase 0216).
enum CausaDelRechazoAlConfirmar {
  /// `RC001`: el pedido ya no está para recibir según el servidor (lo cancelaron o ya figura recibido; hasta
  /// que entre backend-supabase#350 también si estaba solo autorizado).
  yaNoEstaDespachado,

  /// `RC002`: faltó contar alguna línea del pedido.
  faltoContar,

  /// `RC003`: se contó más de lo que despachó la casa editora.
  masDeLoDespachado,

  /// `RC004`: la hora de la confirmación no es creíble (futura o anterior al despacho).
  horaNoValida,

  /// `42501`: el servidor no deja confirmar este pedido o esta línea (no es suyo, ya estaba confirmado).
  noPermitido,

  /// Cualquier otro código: el servidor no lo aceptó y el teléfono no sabe decir por qué.
  otra;

  /// La colportora lo puede corregir sola y confirmar de nuevo (#812): contó de más (`RC003`) o la hora de su
  /// teléfono no era creíble (`RC004`). `RC003` lo levanta el servidor sobre la **línea** (y el pedido, que sube
  /// después, vuelve `RC002` porque la línea quedó sin contar): el teléfono lo lee de la línea. Con el resto (el pedido ya no está despachado, faltó contar, el
  /// servidor no lo deja, un código que no se conoce) la sale por su coordinador: no hay nada que ella corrija.
  bool get laColportoraLoPuedeCorregir => this == masDeLoDespachado || this == horaNoValida;

  /// El código con que el servidor rechazó la confirmación (`sync_queue.code`).
  static CausaDelRechazoAlConfirmar desdeCodigo(String codigo) => switch (codigo) {
    'RC001' => yaNoEstaDespachado,
    'RC002' => faltoContar,
    'RC003' => masDeLoDespachado,
    'RC004' => horaNoValida,
    '42501' => noPermitido,
    _ => otra,
  };
}

/// Por qué el servidor no aceptó lo que llegó tarde (el código del rechazo de la cola, en
/// contrato-sync-engine §2 «Pedido a la casa editora», backend-supabase 0217).
enum CausaDelRechazoDeLaLlegada {
  /// `RC005`: todavía no hay nada que cerrar: el pedido no figura recibido para el servidor, la línea no
  /// estaba contada o, en la versión vieja del servidor, la coordinadora todavía no decidió qué hacer con lo
  /// que faltó. Desde backend-supabase#344 (decisión de Cristian, 03/12, «Llegó antes») el servidor deja de
  /// pedir esa decisión: lo que llega antes de que decida también se confirma, y la deuda no cambia. El aviso
  /// no nombra a la coordinadora: sirve para las dos causas.
  sinDecisionDeLaCoordinadora,

  /// `RC003`: se contó más de lo que faltaba llegar.
  masDeLoQueFaltaba,

  /// `RC004`: la hora de lo que llegó no es creíble (futura o anterior al despacho).
  horaNoValida,

  /// `42501`: el servidor no deja confirmarlo (no es suyo, o ya tenía más de lo que se mandó).
  noPermitido,

  /// Cualquier otro código: el servidor no lo aceptó y el teléfono no sabe decir por qué.
  otra;

  /// El código con que el servidor rechazó lo que llegó tarde (`sync_queue.code`).
  static CausaDelRechazoDeLaLlegada desdeCodigo(String codigo) => switch (codigo) {
    'RC005' => sinDecisionDeLaCoordinadora,
    'RC003' => masDeLoQueFaltaba,
    'RC004' => horaNoValida,
    '42501' => noPermitido,
    _ => otra,
  };
}

/// Una línea de un pedido: qué producto y cuántas unidades.
final class LineaDelPedido extends Equatable {
  const LineaDelPedido({
    required this.id,
    required this.productoId,
    required this.cantidad,
    this.cantidadAutorizada,
    this.precioUnitarioCentavos,
    this.cantidadRecibida,
    this.cantidadFirme = false,
    this.faltaLlegar = 0,
    this.cantidadRecibidaTarde = 0,
  }) : assert(faltaLlegar >= 0, 'lo que falta llegar no es negativo'),
       assert(cantidadRecibidaTarde >= 0, 'lo que llegó tarde no es negativo');

  final String id;
  final String productoId;

  /// Lo que pidió la colportora.
  final int cantidad;

  /// Lo que autorizó el coordinador si redujo la línea; `null` = se autorizó lo pedido.
  final int? cantidadAutorizada;

  /// El costo de la casa editora que fijó el servidor al llegar el pedido; `null` mientras no llegó.
  final int? precioUnitarioCentavos;

  /// Lo que la colportora confirmó haber recibido (37C); `null` mientras el pedido no se recibió.
  final int? cantidadRecibida;

  /// El servidor ya aceptó lo contado de esta línea y **después no se cambia** (backend-supabase 0216: una
  /// línea confirmada con otra cantidad vuelve `42501`). Solo se marca en un pedido «No se pudo confirmar»
  /// (#812): al volver a confirmar, estas líneas quedan como están y solo se cuentan las que el servidor
  /// rechazó. Se deriva de la cola al leer, nunca se guarda ni viaja.
  final bool cantidadFirme;

  /// Lo que sigue sin llegar de la línea en un pedido ya `RECIBIDO` cuya diferencia la coordinadora dejó en
  /// espera o descontó («Falta llegar: N», #820; decisión de Cristian, 02/12, «Llegó tarde»). `0` = nada por
  /// llegar. Lo trae el pull del servidor (nombre y columna en backend-supabase#341); si la línea se contó
  /// en este teléfono y esa recepción todavía no subió, la calcula el teléfono igual que el servidor (#835).
  final int faltaLlegar;

  /// El total que llegó **después** de la primera recepción (#823): lo que bajó del servidor y lo que la
  /// colportora confirmó en este teléfono y todavía no bajó. `0` = nada llegó después.
  final int cantidadRecibidaTarde;

  /// Todo lo que llegó de la línea: la primera recepción más lo que llegó después.
  int get recibidaEnTotal => (cantidadRecibida ?? 0) + cantidadRecibidaTarde;

  /// Lo que vale la línea para quien la mira: lo autorizado si el coordinador la redujo. Es también lo que la
  /// casa editora despachó: «Despacharon 4» (37C·03).
  int get cantidadVigente => cantidadAutorizada ?? cantidad;

  @override
  List<Object?> get props => [
    id,
    productoId,
    cantidad,
    cantidadAutorizada,
    precioUnitarioCentavos,
    cantidadRecibida,
    cantidadFirme,
    faltaLlegar,
    cantidadRecibidaTarde,
  ];
}

/// Un pedido a la casa editora de la colportora (HU-STK-009).
final class Pedido extends Equatable {
  Pedido({
    required this.id,
    required this.colportorId,
    required this.estado,
    required List<LineaDelPedido> lineas,
    required this.fecha,
    required this.montoCentavos,
    required this.auditoria,
    this.excedeLimite = false,
    this.montoAutorizadoCentavos,
    this.motivoRechazo,
    this.numero,
    this.rechazoAlEnviar,
    this.rechazoAlConfirmar,
    this.despachadoEn,
    this.recibidoEn,
    this.rechazoDeLaLlegada,
  }) : lineas = List.unmodifiable(lineas);

  final String id;
  final String colportorId;
  final EstadoDelPedido estado;
  final List<LineaDelPedido> lineas;

  /// Cuándo se armó (hora de este teléfono) o, si el servidor ya lo recibió, cuándo **llegó**.
  final DateTime fecha;

  /// Lo que pidió (centavos): la estimación local hasta que el servidor lo suma.
  final int montoCentavos;

  /// El servidor avisó que con este pedido la deuda pasaba el límite de la campaña.
  final bool excedeLimite;

  /// Lo que autorizó el coordinador (centavos); `null` mientras no decidió.
  final int? montoAutorizadoCentavos;

  /// El motivo del coordinador si no lo autorizó.
  final String? motivoRechazo;

  /// El «Pedido #231» del servidor; `null` hasta que el pedido llega.
  final int? numero;

  /// Por qué el servidor no aceptó el alta: solo con [EstadoDelPedido.noSeEnvio].
  final CausaDelRechazoAlEnviar? rechazoAlEnviar;

  /// Por qué el servidor no aceptó la confirmación de lo recibido: solo con [EstadoDelPedido.noSePudoConfirmar].
  final CausaDelRechazoAlConfirmar? rechazoAlConfirmar;

  /// Cuándo despachó la casa editora (la fecha real que baja del servidor); `null` si no se sabe.
  final DateTime? despachadoEn;

  /// Cuándo confirmó lo recibido la colportora (la hora de su teléfono, que el servidor guarda tal cual);
  /// `null` si no se sabe.
  final DateTime? recibidoEn;

  /// Por qué el servidor no aceptó lo que llegó tarde (#823): el último `update` de una línea con lo que llegó
  /// después quedó `INVALID` en la cola y el servidor no tiene ese total. Solo en un pedido recibido. La línea
  /// queda como la tiene el servidor, así que se puede volver a confirmar.
  final CausaDelRechazoDeLaLlegada? rechazoDeLaLlegada;

  final Auditoria auditoria;

  /// Lo que muestra el pedido: lo autorizado si ya se decidió, y si no lo pedido.
  int get montoVigenteCentavos => montoAutorizadoCentavos ?? montoCentavos;

  /// Cuántas unidades lleva (la suma de las líneas vigentes).
  int get unidades => lineas.fold(0, (s, l) => s + l.cantidadVigente);

  /// El pedido llegó al servidor (le puso número).
  bool get llego => numero != null;

  /// La colportora puede confirmar lo recibido de este pedido: está autorizado, o el servidor rechazó su
  /// confirmación por algo que ella puede corregir y entonces la repite (#812).
  bool get sePuedeConfirmar => estado.sePuedeConfirmarLoRecibido || sePuedeVolverAConfirmar;

  /// El servidor rechazó la confirmación por algo que la colportora puede corregir (`RC003` o `RC004`):
  /// «Volver a confirmar» reabre el conteo y encola una confirmación nueva, sin descartar la rechazada.
  ///
  /// El servidor no deja cambiar una línea ya confirmada, así que con `RC004` (la hora) las cantidades quedan
  /// como estaban y solo se vuelve a mandar la hora; con `RC003` solo se corrigen las líneas que el servidor
  /// rechazó ([LineaDelPedido.cantidadFirme] `false`), y tiene que haber alguna.
  bool get sePuedeVolverAConfirmar =>
      estado == EstadoDelPedido.noSePudoConfirmar &&
      switch (rechazoAlConfirmar) {
        CausaDelRechazoAlConfirmar.horaNoValida => true,
        CausaDelRechazoAlConfirmar.masDeLoDespachado => lineas.any((l) => !l.cantidadFirme),
        _ => false,
      };

  /// Cuántas unidades se confirmaron como recibidas (37C·06); `null` si ninguna línea trae lo recibido.
  int? get unidadesRecibidas {
    if (lineas.every((l) => l.cantidadRecibida == null)) return null;
    return lineas.fold<int>(0, (s, l) => s + l.recibidaEnTotal);
  }

  /// Las líneas donde llegó menos de lo despachado (37C·04 y 37C·06). Si el pedido trae lo recibido de
  /// algunas líneas y de otras no (un dato que no sale de este teléfono), la que no trae cuenta como cero:
  /// la fila la dice «0 de N» y el aviso la nombra. Sin nada recibido, ninguna.
  List<LineaDelPedido> get lineasConFaltante => unidadesRecibidas == null
      ? const []
      : [
          for (final l in lineas)
            if (l.recibidaEnTotal < l.cantidadVigente) l,
        ];

  /// Las líneas de un pedido recibido a las que todavía les falta llegar algo (#820).
  List<LineaDelPedido> get lineasPorLlegar => estado == EstadoDelPedido.recibido
      ? [
          for (final l in lineas)
            if (l.faltaLlegar > 0) l,
        ]
      : const [];

  /// Cuántas unidades siguen sin llegar de un pedido recibido (#820); `0` si no falta nada.
  int get faltaLlegar => lineasPorLlegar.fold(0, (s, l) => s + l.faltaLlegar);

  /// La colportora puede confirmar lo que llegó después de un pedido recibido (#820, «Llegó tarde»): hay una
  /// diferencia y todavía falta algo. Es una segunda recepción, solo por esa diferencia. No depende de que la
  /// coordinadora haya decidido qué hacer con lo que faltó (#830, «Llegó antes»): si llega antes, se suma al
  /// stock igual y la deuda no cambia.
  bool get sePuedeConfirmarLoQueLlego => lineasPorLlegar.isNotEmpty;

  @override
  List<Object?> get props => [
    id,
    colportorId,
    estado,
    lineas,
    fecha,
    montoCentavos,
    excedeLimite,
    montoAutorizadoCentavos,
    motivoRechazo,
    numero,
    rechazoAlEnviar,
    rechazoAlConfirmar,
    despachadoEn,
    recibidoEn,
    rechazoDeLaLlegada,
    auditoria,
  ];
}

/// Lo que devuelve enviar un pedido.
final class PedidoEnviado extends Equatable {
  const PedidoEnviado({required this.pedido, this.yaEstaba = false});

  final Pedido pedido;

  /// El pedido ya estaba guardado con ese id (un segundo toque o un reintento): no se escribió nada.
  final bool yaEstaba;

  @override
  List<Object?> get props => [pedido, yaEstaba];
}
