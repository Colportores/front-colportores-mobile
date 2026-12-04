import '../../catalogo/presentation/formato_precios.dart';
import '../domain/entities/armado_del_pedido.dart';
import '../domain/entities/pedido.dart';

/// Los textos de «Solicitar un pedido» y «Mis pedidos» (vista 37, HU-STK-009). Los del canvas van tal cual;
/// los que el canvas no dibuja llevan arriba por qué y el origen («mapa §2: texto»: a confirmar).
abstract final class TextosPedidos {
  // --- 37A: armar el pedido ---
  static const eyebrowArmar = 'SOLICITAR PEDIDO';
  static const tituloArmar = 'Nuevo pedido';
  static const subtituloArmar = 'A la casa editora';
  static const quePedis = 'QUÉ PEDÍS · PRECIO DE COMPRA';
  static const tuSituacion = 'TU SITUACIÓN';
  static const deudaActual = 'Deuda actual';
  static const estePedido = 'Este pedido';
  static const deudaConEstePedido = 'Deuda con este pedido';
  static const porCobrar = 'Por cobrar';
  static const librosPorEntregar = 'Libros por entregar';
  static const enviar = 'Enviar a mi coordinador';
  static const enviando = 'Enviando…';
  static const enviarCuandoHayConexion = 'Enviar cuando haya conexión';
  static const reintentar = 'Reintentar';
  static const sumaUnProducto = 'Sumá al menos un producto.';
  static const cerrar = 'Cerrar';

  /// El aviso del límite (37A·02): solo avisa, no bloquea.
  static String superaElLimite(int limiteCentavos) =>
      'Con este pedido tu deuda pasa el límite de ${FormatoPrecios.monto(limiteCentavos)} que fijó tu '
      'coordinador. Lo podés enviar igual: tu coordinador decide al autorizar.';

  /// 37A·07. El canvas dice «Quedó guardado acá», que solo es cierto si la falla es posterior al guardado;
  /// cuando falla la escritura no se guardó nada, así que el texto es el de la falla (mapa §2: texto).
  static const errorAlEnviar = 'No pudimos enviar el pedido. No se envió nada: probá de nuevo.';

  /// 37A·06: lo que se ve sin conexión es lo último que se sincronizó.
  static String sinConexion(DateTime? bajadoEn, DateTime ahora) => bajadoEn == null
      ? 'Sin conexión. Tu deuda y lo que tenés por cobrar todavía no se bajaron: pueden no estar al día.'
      : 'Sin conexión. Tu deuda y lo que tenés por cobrar son ${_cuandoYHora(bajadoEn, ahora)}.';

  static String _cuandoYHora(DateTime instante, DateTime ahora) {
    final momento = instante.toLocal();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final dia = DateTime(momento.year, momento.month, momento.day);
    String dos(int n) => n.toString().padLeft(2, '0');
    final cuando = switch (hoy.difference(dia).inDays) {
      0 => 'de hoy',
      1 => 'de ayer',
      _ => 'del ${dos(dia.day)}/${dos(dia.month)}',
    };
    return '$cuando a las ${dos(momento.hour)}:${dos(momento.minute)}';
  }

  /// Lo que se ve de cada producto: «Tenés 2 · $ 1.870 c/u».
  static String tenesYPrecio(ProductoPedible p) =>
      'Tenés ${p.stock} · ${FormatoPrecios.monto(p.precioDeCompraCentavos)} c/u';

  /// El chip de una categoría con cuántas unidades lleva pedidas: «Libros · 6».
  static String chip(CategoriaDelPedido categoria, int unidades) =>
      unidades > 0 ? '${categoria.rotulo} · $unidades' : categoria.rotulo;

  static String quitar(String producto) => 'Quitar uno de $producto';
  static String sumar(String producto) => 'Sumar uno de $producto';
  static String cantidadDe(String producto, int n) =>
      '$producto: $n ${n == 1 ? 'unidad' : 'unidades'}';

  /// El catálogo todavía no bajó o ninguna categoría tiene productos con costo (el canvas no lo dibuja; mapa
  /// §2: texto).
  static const sinProductosEnCategoria = 'No hay productos para pedir en esta categoría.';
  static const sinCatalogo =
      'Todavía no bajamos el catálogo. Conectate para poder armar un pedido.';

  /// El teléfono no pudo leer los productos (el canvas no lo dibuja; mapa §2: texto).
  /// La situación no se pudo leer de la base del teléfono (el canvas no lo dibuja; mapa §2: texto). El
  /// pedido se puede enviar igual: el servidor mide el límite al recibirlo.
  static const errorSituacion =
      'No pudimos leer tu situación. Podés enviar el pedido igual: tu coordinador ve tu deuda.';
  static const errorProductos = 'No pudimos traer los productos para pedir.';

  /// Salir de armar con algo armado (mapa §2: texto): se pierde, y avisa antes.
  static const descartarTitulo = '¿Salir sin enviar?';
  static const descartarTexto = 'Lo que armaste se pierde.';
  static const descartar = 'Salir y descartar';
  static const seguirArmando = 'Seguir armando';

  // --- 37A·05: enviado ---
  static const tituloEnviado = 'Pedido enviado';
  static const heroEnviado = 'Tu coordinador lo tiene que autorizar';
  static const detalleEnviado = 'Te avisamos cuando lo autorice.';

  /// Enviado sin conexión: no llegó todavía (el canvas dibuja solo el éxito con red; mapa §2: texto).
  static const heroEnCola = 'Tu pedido quedó guardado';
  static const detalleEnCola =
      'Se envía solo cuando haya conexión. Después tu coordinador lo tiene que autorizar.';
  static const pedido = 'Pedido';
  static const monto = 'Monto';
  static const verMisPedidos = 'Ver mis pedidos';

  static String productos(int n) => '$n ${n == 1 ? 'producto' : 'productos'}';

  // --- 37B: mis pedidos ---
  static const eyebrowMis = 'MI CUENTA';
  static const tituloMis = 'Mis pedidos';
  static const nuevoPedido = '+ Nuevo pedido';
  static const volver = 'Volver';
  static const filtroTodos = 'Todos';
  static const filtroPorAutorizar = 'Por autorizar';
  static const filtroAutorizados = 'Autorizados';
  static const filtroRecibidos = 'Recibidos';
  static const sinPedidosTitulo = 'Todavía no pediste nada';
  static const sinPedidosTexto = 'Armá un pedido y tu coordinador lo autoriza.';

  /// Un filtro sin pedidos (el canvas no lo dibuja; mapa §2: texto).
  static const sinPedidosEnElFiltro = 'No hay pedidos en esta lista.';
  static const errorTraer = 'No pudimos traer tus pedidos.';
  static const cargando = 'Cargando tus pedidos';

  /// La etiqueta de cada estado en la lista y el detalle (37B·01 y 37B·03).
  static String estado(EstadoDelPedido e) => switch (e) {
    EstadoDelPedido.porAutorizar => 'Por autorizar',
    EstadoDelPedido.autorizado => 'Autorizado',
    EstadoDelPedido.despachado => 'Despachado',
    EstadoDelPedido.recibido => 'Recibido',
    EstadoDelPedido.rechazado => 'No autorizado',
    EstadoDelPedido.cancelado => 'Cancelado',
    EstadoDelPedido.noSeEnvio => 'No se envió',
    EstadoDelPedido.noSePudoConfirmar => 'No se pudo confirmar',
  };

  /// La fecha de la tarjeta: «HOY» o «15/10».
  static String fechaCorta(DateTime fecha, DateTime ahora) {
    final f = fecha.toLocal();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final dia = DateTime(f.year, f.month, f.day);
    if (hoy == dia) return 'HOY';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}';
  }

  /// El pedido todavía no llegó al servidor (le falta el número).
  static const sinLlegar = 'Esperando conexión para enviarse';

  // --- 37B·02/03: detalle ---
  static String eyebrowDetalle(Pedido p, DateTime ahora) {
    final f = p.fecha.toLocal();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    String dos(int n) => n.toString().padLeft(2, '0');
    if (hoy == DateTime(f.year, f.month, f.day)) return 'PEDIDO DE HOY';
    return 'PEDIDO DEL ${dos(f.day)}/${dos(f.month)}';
  }

  /// «Por autorizar · enviado hoy 14:35». Sin llegar todavía, «guardado» y no «enviado».
  static String subtituloDetalle(Pedido p, DateTime ahora) {
    final f = p.fecha.toLocal();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    String dos(int n) => n.toString().padLeft(2, '0');
    final cuando = hoy == DateTime(f.year, f.month, f.day)
        ? 'hoy ${dos(f.hour)}:${dos(f.minute)}'
        : 'el ${dos(f.day)}/${dos(f.month)}';
    return switch (p.estado) {
      EstadoDelPedido.porAutorizar =>
        '${estado(p.estado)} · ${p.llego ? 'enviado' : 'guardado'} $cuando',
      // Autorizado: sin despacho (decisión de Cristian, 03/12), «Autorizado · 26 productos».
      EstadoDelPedido.autorizado => '${estado(p.estado)} · ${productos(p.unidades)}',
      // Un `DESPACHADO` viejo (37C·02): «Despachado el 18/10 · 26 productos», con la fecha real que baja del
      // servidor (#805). Un pedido que bajó sin ella dice lo que sabe: «Despachado · 26 productos».
      EstadoDelPedido.despachado =>
        p.despachadoEn == null
            ? '${estado(p.estado)} · ${productos(p.unidades)}'
            : '${estado(p.estado)} el ${_diaYMes(p.despachadoEn!)} · ${productos(p.unidades)}',
      // 37C·06: «Recibido hoy 14:40» solo cuando hay una recepción confirmada con su cantidad; la hora es la
      // de la confirmación en el teléfono (#805), aunque haya subido días después. Mientras el pedido no trae esa
      // hora, la de la última actualización (mapa §2: texto).
      EstadoDelPedido.recibido when p.unidadesRecibidas != null =>
        '${estado(p.estado)} ${_cuandoRecibido(p.recibidoEn ?? p.auditoria.updatedAt, ahora)}',
      _ => estado(p.estado),
    };
  }

  static String _diaYMes(DateTime instante) {
    final f = instante.toLocal();
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}';
  }

  static String _cuandoRecibido(DateTime instante, DateTime ahora) {
    final f = instante.toLocal();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    String dos(int n) => n.toString().padLeft(2, '0');
    return hoy == DateTime(f.year, f.month, f.day)
        ? 'hoy ${dos(f.hour)}:${dos(f.minute)}'
        : 'el ${dos(f.day)}/${dos(f.month)} ${dos(f.hour)}:${dos(f.minute)}';
  }

  static const excedioElLimite =
      'Lo enviaste pasando el límite de deuda. Tu coordinador lo va a tener en cuenta.';

  /// 37B·03. Sin motivo, el aviso dice qué hacer igual (mapa §2: texto).
  static String noAutorizado(String? motivo) {
    final m = motivo?.trim() ?? '';
    return m.isEmpty
        ? 'Tu coordinador no lo autorizó. Hablá con él y armá un pedido nuevo si hace falta.'
        : 'Tu coordinador no lo autorizó: «$m».';
  }

  /// 37B, pedido que el servidor rechazó al sincronizar (#748, decisión del 23/11 «una operación rechazada
  /// nunca se descarta»): la causa concreta y qué hacer. El de la fecha es el del issue; el otro es provisorio
  /// y no afirma lo que el teléfono no sabe (mapa §2: texto).
  static String noSeEnvio(CausaDelRechazoAlEnviar? causa) => switch (causa) {
    CausaDelRechazoAlEnviar.fueraDeLaCampania =>
      'Tu pedido no se envió: la fecha queda fuera de tu campaña. Armalo de nuevo o hablá con tu '
          'coordinador.',
    _ =>
      'Tu pedido no se envió: el servidor no lo aceptó. Armalo de nuevo o hablá con tu coordinador.',
  };

  /// 37B, pedido que el teléfono tiene recibido y cuya confirmación el servidor rechazó al sincronizar (#805,
  /// decisión del 01/12: «No se pudo confirmar» con la causa y qué hacer; la confirmación no se descarta). El
  /// canvas no lo dibuja; un texto por código de backend-supabase 0216, todos dicen qué hacer: avisarle al
  /// coordinador (mapa §2: texto).
  ///
  /// Con [conBoton] (#812, el detalle ofrece «Volver a confirmar») `RC003` y `RC004` dicen cómo corregirlo y
  /// tocar el botón, en vez de mandar al coordinador: son errores que la colportora arregla sola. `RC004` lleva
  /// a los ajustes de fecha y hora: en Android con el botón [abrirAjustesDeFechaYHora] (decisión del 01/12, P2
  /// del QA de #813) y en iOS, que no deja abrir esa pantalla, con la ruta en el texto ([rutaDeFechaYHora]).
  static String noSePudoConfirmar(
    CausaDelRechazoAlConfirmar? causa, {
    bool conBoton = false,
    String? rutaDeFechaYHora,
  }) => switch (causa) {
    CausaDelRechazoAlConfirmar.masDeLoDespachado when conBoton =>
      'No se pudo confirmar lo recibido: contaste más de lo que te autorizaron. Revisá lo que '
          'te llegó y tocá «$volverAConfirmar».',
    CausaDelRechazoAlConfirmar.horaNoValida when conBoton =>
      'No se pudo confirmar lo recibido: la fecha u hora de tu teléfono no coincide con las del pedido. '
          '${_corregirLaHora(rutaDeFechaYHora)} y tocá «$volverAConfirmar».',
    CausaDelRechazoAlConfirmar.yaNoEstaDespachado =>
      'No se pudo confirmar lo recibido: para el servidor este pedido ya no está para recibir (lo pueden '
          'haber cancelado o ya figura recibido). Avisale a tu coordinador.',
    CausaDelRechazoAlConfirmar.faltoContar =>
      'No se pudo confirmar lo recibido: faltó contar algún producto del pedido. Avisale a tu coordinador '
          'para confirmarlo juntos.',
    CausaDelRechazoAlConfirmar.masDeLoDespachado =>
      'No se pudo confirmar lo recibido: contaste más de lo que te autorizaron. Revisá lo que '
          'te llegó y avisale a tu coordinador.',
    CausaDelRechazoAlConfirmar.horaNoValida =>
      'No se pudo confirmar lo recibido: la fecha u hora de tu teléfono no coincide con las del pedido. '
          'Revisá que estén bien y avisale a tu coordinador.',
    CausaDelRechazoAlConfirmar.noPermitido =>
      'No se pudo confirmar lo recibido: el servidor no dejó confirmar este pedido (por ejemplo, porque '
          'ya estaba confirmado). Avisale a tu coordinador.',
    _ => 'No se pudo confirmar lo recibido: el servidor no lo aceptó. Avisale a tu coordinador.',
  };

  static String _corregirLaHora(String? ruta) => ruta == null
      ? 'Corregí la fecha y la hora en los ajustes del teléfono'
      : 'Corregí la fecha y la hora ($ruta)';

  static const pedidoCancelado = 'Cancelaste este pedido. Ya no le llega a tu coordinador.';
  static const cancelarPedido = 'Cancelar pedido';
  static const cancelando = 'Cancelando…';
  static const armarUnoNuevo = 'Armar uno nuevo';

  /// Cancelar no vuelve atrás (decisión «Cancelar ped»): se confirma (mapa §2: texto).
  static const cancelarTitulo = '¿Cancelar este pedido?';
  static const cancelarTexto =
      'Deja de llegarle a tu coordinador y no se puede deshacer. Si lo necesitás, armás uno nuevo.';
  static const cancelarConfirmar = 'Sí, cancelar';
  static const noCancelar = 'No, dejarlo';

  /// El pedido que se abrió ya no está en el teléfono (mapa §2: texto).
  static const pedidoNoEncontrado = 'No encontramos este pedido.';
  static const montoAutorizado = 'Autorizado';
  static const montoPedido = 'Pedido';
  static String lineaAutorizada(int pedidas, int autorizadas) =>
      '× $autorizadas (pediste $pedidas)';
  static String linea(int n) => '× $n';
  static const productoSinNombre = 'Producto';

  // --- 37C: confirmar lo recibido (HU-STK-009, #790) ---
  /// 37C·01: la fila del pedido por confirmar dice qué hacer; «EN CAMINO» solo en un `DESPACHADO` viejo.
  static const enCaminoEnLaFila = 'EN CAMINO';
  static const teLlego = '¿Te llegó? Tocá para confirmarlo';

  /// 37C·02.
  static const avisoPorRecibir =
      'Cuando te lleguen, contalos y confirmá lo que recibiste. Recién ahí se suman a tu stock.';
  static const confirmarLoRecibido = 'Confirmar lo recibido';

  /// El botón del detalle cuando el servidor rechazó la confirmación por algo que ella corrige (#812,
  /// `RC003` y `RC004`): reabre el conteo.
  static const volverAConfirmar = 'Volver a confirmar';

  /// Lleva a los ajustes de fecha y hora cuando el rechazo es por la hora del teléfono (`RC004`, #812); solo
  /// en Android (mapa §2: texto).
  static const abrirAjustesDeFechaYHora = 'Abrir ajustes de fecha y hora';
  static const noPudimosAbrirAjustesDeFechaYHora =
      'No pudimos abrir los ajustes. Abrilos desde el teléfono y corregí la fecha y la hora.';

  /// El aviso de «¿Qué te llegó?» al volver a confirmar: dice qué corregir antes de tocar (#812).
  static String avisoVolverAConfirmar(CausaDelRechazoAlConfirmar? causa) => switch (causa) {
    CausaDelRechazoAlConfirmar.horaNoValida =>
      'La vez anterior el servidor no aceptó la hora de tu teléfono. Antes de confirmar, revisá que la '
          'fecha y la hora estén bien. Lo que contaste ya está guardado y no se cambia.',
    _ =>
      'La vez anterior contaste más de lo que te autorizaron en algún producto. Corregí '
          'solo ese: lo demás ya está confirmado y no se cambia.',
  };

  /// 37C·03.
  static const tituloRecibir = '¿Qué te llegó?';
  static const subtituloRecibir = 'Contá los libros de la caja. Si llegó menos, bajá la cantidad.';
  static const seSumanAlStock = 'Se suman a tu stock';
  static const avisoNoPedido =
      '¿Llegó algo que no pediste? No lo sumes acá: avisale a tu coordinador.';
  static String autorizaron(int autorizado, int recibido) =>
      'Autorizaron $autorizado${recibido < autorizado ? ' · faltan ${autorizado - recibido}' : ''}';
  static String deTotal(int n, int total) => '$n de $total';
  static String quitarRecibido(String producto) => 'Quitar uno de $producto recibido';
  static String sumarRecibido(String producto) => 'Sumar uno de $producto recibido';
  static String recibidoDe(String producto, int n, int despachado) =>
      '$producto: llegaron $n de $despachado';

  /// 37C·04: la deuda de lo que no llegó no se descuenta sola (decisión de Cristian, 30/11). [faltantes] son
  /// «cuántas faltan» y «de qué» (el canvas dibuja una sola; con varias se nombran todas, mapa §2: texto).
  static String faltante(List<({int cuantas, String producto})> faltantes, int sumadas) {
    final partes = [for (final f in faltantes) '${f.cuantas} de ${f.producto}'];
    final quienes = partes.length == 1
        ? 'Falta ${partes.single}.'
        : 'Faltan ${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}.';
    return '$quienes Se suman $sumadas a tu stock. Tu coordinador ve la diferencia y arregla la deuda '
        'con la casa editora.';
  }

  // --- Llegó tarde (HU-STK-009, #820; decisión de Cristian, 02/12) ---
  // El canvas 37C no dibuja esta pantalla: los textos son de mapa §2 (texto), a revisar con el diseño.

  /// «Falta llegar: N» del pedido recibido al que le falta algo (decisión de Cristian, 02/12).
  static String faltaLlegar(int n) => 'Falta llegar: $n';
  static const confirmarLoQueLlego = 'Confirmar lo que llegó';
  static const tituloLlego = '¿Qué te llegó ahora?';
  static const subtituloLlego =
      'Contá solo lo que faltaba. Si llegó menos, bajá la cantidad: lo demás sigue faltando.';

  /// El renglón de una línea al contar lo que llegó tarde.
  static String faltabaLlegar(int faltaba, int llego) =>
      'Faltaba llegar $faltaba${llego < faltaba ? ' · siguen faltando ${faltaba - llego}' : ''}';

  /// «Falta llegar: 2» en la fila de «Mis pedidos» de un pedido recibido al que le falta algo (#823): junto a la
  /// cantidad de productos, como la fila en camino dice qué hacer (37C·01).
  static String productosYFaltaLlegar(int unidades, int faltaLlegar) =>
      '${productos(unidades)} · ${TextosPedidos.faltaLlegar(faltaLlegar)}';

  /// El servidor no aceptó lo que llegó tarde (#823). La línea queda como la tiene el servidor: se puede volver a
  /// confirmar. `RC005` es «todavía no hay nada que cerrar»: el pedido no terminó de subir o la línea no estaba
  /// contada. Con backend-supabase#344 ya no es «todavía no decidió la coordinadora» (decisión de Cristian,
  /// 03/12, «Llegó antes», #830), así que el aviso no la nombra y sirve para las dos causas; el resto dice qué
  /// hacer (mapa §2: texto, #832).
  static String noSePudoConfirmarLoQueLlego(CausaDelRechazoDeLaLlegada? causa) => switch (causa) {
    CausaDelRechazoDeLaLlegada.sinDecisionDeLaCoordinadora =>
      'Todavía no se pudo confirmar lo que llegó: el pedido no terminó de sincronizar. Esperá a tener señal '
          'y volvé a confirmarlo. No perdiste nada.',
    CausaDelRechazoDeLaLlegada.masDeLoQueFaltaba =>
      'No se pudo confirmar lo que llegó: contaste más de lo que faltaba. Revisá lo que te llegó y volvé a '
          'confirmarlo.',
    CausaDelRechazoDeLaLlegada.horaNoValida =>
      'No se pudo confirmar lo que llegó: la fecha u hora de tu teléfono no coincide con las del pedido. '
          'Revisá que estén bien y volvé a confirmarlo.',
    CausaDelRechazoDeLaLlegada.noPermitido =>
      'No se pudo confirmar lo que llegó: el servidor no lo dejó confirmar (por ejemplo, porque ya estaba '
          'confirmado). Avisale a tu coordinador.',
    _ =>
      'No se pudo confirmar lo que llegó: el servidor no lo aceptó. Volvé a confirmarlo y, si sigue igual, '
          'avisale a tu coordinador.',
  };

  /// Lo que se cuenta es menos de lo que faltaba: lo que sigue sin llegar queda como estaba.
  static String sigueFaltando(List<({int cuantas, String producto})> faltantes, int sumadas) {
    final partes = [for (final f in faltantes) '${f.cuantas} de ${f.producto}'];
    final quienes = partes.length == 1
        ? 'Sigue faltando ${partes.single}.'
        : 'Siguen faltando ${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}.';
    return '$quienes Se suman $sumadas a tu stock.';
  }

  /// El aviso de lo recibido después de confirmar lo que llegó tarde.
  static String sumamosLoQueLlego(int unidades, int sigueFaltando) =>
      '${sumamos(unidades)} ${sigueFaltando > 0 ? 'Todavía falta llegar: $sigueFaltando.' : 'Ya llegó todo el pedido.'}';

  /// Si no llegó nada no hay qué confirmar: «después no se cambia» (mapa §2: caso límite).
  static const nadaLlego = 'Sumá lo que llegó para poder confirmarlo. Si no llegó nada, esperá.';

  /// 37C·05.
  static const confirmarTitulo = '¿Confirmar lo recibido?';

  /// El canvas manda a «Mi stock» para corregir; esa pantalla no existe todavía (#549), así que la hoja no la
  /// nombra y dice a quién avisar (decisión del orquestador, mapa §2: coherencia entre pantallas; vuelve con
  /// #549).
  static String confirmarTexto(int unidades) =>
      'Se suman ${productos(unidades)} a tu stock. Después no se cambia: si contaste mal, avisale a tu '
      'coordinador.';
  static const confirmar = 'Confirmar';
  static const guardando = 'Guardando…';

  /// 37C·07.
  static const sinConexionRecibir =
      'Sin conexión. Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva.';

  /// 37C·06.
  static String sumamos(int unidades) => 'Sumamos $unidades a tu stock.';
  static String sumamosConFalta(int unidades, List<({int cuantas, String producto})> faltantes) {
    final partes = [for (final f in faltantes) '${f.cuantas} de ${f.producto}'];
    final quienes = partes.length == 1
        ? 'Falta ${partes.single}'
        : 'Faltan ${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}';
    return '${sumamos(unidades)} $quienes: tu coordinador ya lo ve.';
  }

  static const verMiStock = 'Ver mi stock';

  /// El pedido que se abrió para confirmar ya no está por recibir (otro teléfono o el servidor ya lo
  /// recibieron; el canvas no lo dibuja, mapa §2: texto).
  static const yaNoSePuedeConfirmar =
      'Este pedido ya no está por recibir: no hace falta confirmarlo. Volvé a Mis pedidos para verlo.';

  // --- Mi Cuenta ---
  static const hacerUnPedido = '+ Hacer un pedido';
  static const misPedidos = 'Mis pedidos';
  static String porAutorizar(int n) => n == 1 ? '1 por autorizar' : '$n por autorizar';

  /// Los que el servidor rechazó al sincronizar, para que Mi Cuenta no los esconda (mapa §2: texto).
  static String noSeEnviaron(int n) => n == 1 ? '1 no se envió' : '$n no se enviaron';

  /// Los recibidos que el servidor no aceptó al sincronizar (#805), por lo mismo (mapa §2: texto).
  static String noSePudieronConfirmar(int n) =>
      n == 1 ? '1 no se pudo confirmar' : '$n no se pudieron confirmar';

  /// El resumen de la fila «Mis pedidos» de Mi Cuenta: lo que sigue en juego y lo que no se envió; `null` si
  /// no hay ni una cosa ni la otra.
  static String? resumenDePedidos({
    required int porAutorizar,
    required int noSeEnviaron,
    int noSePudieronConfirmar = 0,
  }) {
    final partes = [
      if (porAutorizar > 0) TextosPedidos.porAutorizar(porAutorizar),
      if (noSeEnviaron > 0) TextosPedidos.noSeEnviaron(noSeEnviaron),
      if (noSePudieronConfirmar > 0) TextosPedidos.noSePudieronConfirmar(noSePudieronConfirmar),
    ];
    return partes.isEmpty ? null : partes.join(' · ');
  }
}
