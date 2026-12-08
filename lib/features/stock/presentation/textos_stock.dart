import '../../transferencias/presentation/textos_transferencias.dart';
import '../../ventas/domain/services/reglas_de_venta.dart';
import '../domain/entities/mi_stock.dart';

/// Los textos de «Mi stock» y «Ajustar mi stock» (vista 40 C y D, HU-STK-004, HU-STK-007, #549), tal como los
/// dibuja el canvas `40 Transferencia de Materiales`. Lo que el canvas no dice va en «A confirmar (mapa §2:
/// texto)».
abstract final class TextosStock {
  // --- 40C · Mi stock --------------------------------------------------------------------------

  /// La fila de la pestaña Cuenta («junto a “Hacer un pedido” y “Transferencias”»).
  static const accionEnCuenta = 'Mi stock';
  static const eyebrow = 'MI CUENTA';
  static const titulo = 'Mi stock';
  static const ajustar = 'Ajustar';
  static const ajustarMiStock = 'Ajustar mi stock';
  static const hacerUnPedido = 'Hacer un pedido';
  static const pedirTransferencia = 'Pedir transferencia';
  static const reintentar = 'Reintentar';

  /// C·03: sin conexión el stock se ve igual, con lo que el teléfono ya descuenta.
  static const sinConexion =
      'Sin conexión. Tu stock ya descuenta lo que entregaste hoy; se confirma cuando sincronices.';

  /// C·06.
  static const cargando = 'Cargando tu stock';

  /// A confirmar (mapa §2: texto): la pestaña elegida no tiene productos (no pasa mientras haya chips).
  static const sinProductosEnLaPestana = 'No hay productos en esta categoría.';

  /// C·05: todavía no hay nada cargado.
  static const sinStockTitulo = 'Todavía no cargaste tu stock';
  static const sinStockTexto =
      'Contá los libros que tenés encima y cargalos. Así la app te avisa cuando te quedan pocos.';
  static const cargarMiStock = 'Cargar mi stock';

  static String chip(CategoriaDelStock categoria, int productos) =>
      '${categoria.rotulo} · $productos';

  /// «Actualizado hoy 14:30. Ya descuenta lo que entregaste en el teléfono.» Sin hora guardada de la última
  /// bajada no se afirma ninguna (A confirmar, mapa §2: texto).
  static String actualizado(DateTime? bajadoEn, DateTime ahora) {
    const descuenta = 'Ya descuenta lo que entregaste en el teléfono.';
    return bajadoEn == null
        ? descuenta
        : 'Actualizado ${TextosTransferencias.cuando(bajadoEn, ahora)}. $descuenta';
  }

  // --- Una fila ---------------------------------------------------------------------------------

  /// «LIBRO · BONIFICABLE», «MISIONERO», «REVISTA», «MATERIAL».
  static String deQueEs(ProductoEnMiStock p) {
    final base = switch (p.categoria) {
      CategoriaDelStock.libros => 'LIBRO',
      CategoriaDelStock.revistas => 'REVISTA',
      CategoriaDelStock.misioneros => 'MISIONERO',
      CategoriaDelStock.materiales => 'MATERIAL',
    };
    return p.esBonificable ? '$base · BONIFICABLE' : base;
  }

  /// El glifo del cuadrado de la izquierda: el libro, el misionero o el signo de exclamación del descuadre.
  static String glifo(ProductoEnMiStock p) {
    if (p.descuadre) return '!';
    return p.categoria == CategoriaDelStock.misioneros ? '✦' : '▤';
  }

  /// El número con su signo si es negativo: `6`, `−3`.
  static String cantidad(int n) => n < 0 ? '−${-n}' : '$n';

  /// `+10` o `−3`.
  static String conSigno(int n) => n > 0 ? '+$n' : cantidad(n);

  /// La etiqueta de una fila, o `null`. «Revisar» y «Sin subir» van con texto, no solo con color.
  static String? etiqueta(ProductoEnMiStock p) {
    if (p.descuadre) return revisar;
    if (p.sinSubir) return sinSubir;
    return null;
  }

  static const revisar = 'Revisar';
  static const sinSubir = 'Sin subir';

  /// El renglón de abajo del nombre. Con un ajuste de hoy, lo dice («Ajustaste hoy: +10 por stock inicial»,
  /// C·07); con un descuadre, que revise (C·04); con algo sin subir, de cuánto a cuánto bajó (C·03). Si no, lo
  /// que falta entregar y el último pedido (HU-STK-004). A confirmar (mapa §2: texto): sin «hoy» en «Bajó de 9
  /// a 6» porque lo sin subir puede ser de días atrás.
  static String? detalle(ProductoEnMiStock p) {
    if (p.ajusteDeHoy case final a?) {
      final porQue = a.motivo == null ? '' : ' por ${a.motivo!.rotulo.toLowerCase()}';
      return 'Ajustaste hoy: ${conSigno(a.conSigno)}$porQue';
    }
    if (p.descuadre) return 'Revisá: entregaste más de lo registrado';
    if (p.sinSubir) {
      final antes = p.delServidor ?? 0;
      final verbo = p.tengo < antes ? 'Bajó' : 'Subió';
      return '$verbo de $antes a ${p.tengo} · sin subir';
    }
    final partes = [
      if (p.porEntregar > 0) '${p.porEntregar} por entregar',
      if (p.ultimoPedido case final fecha?) 'Último pedido ${_diaYMes(fecha)}',
    ];
    return partes.isEmpty ? null : partes.join(' · ');
  }

  static String? lecturaDeLaFila(ProductoEnMiStock p) {
    final partes = [?detalle(p), ?etiqueta(p)];
    return partes.isEmpty ? null : partes.join('. ');
  }

  // --- C·04 · Descuadre -------------------------------------------------------------------------

  static const ajustarStock = 'Ajustar stock';

  /// Con un solo producto en descuadre. Si lo entregado sin subir explica lo que falta, lo dice como el canvas
  /// y la HU («tu stock registrado era 2 y entregaste 5»); si no (el servidor ya lo trae en negativo), dice
  /// cuánto quedó.
  static String descuadreDe(ProductoEnMiStock p) => p.entregadoSinSubir > 0
      ? '${p.nombre}: tu stock registrado era ${p.registrado} y entregaste ${p.entregadoSinSubir}. '
            'Contá cuántos tenés y ajustá tu stock.'
      : '${p.nombre}: tu stock quedó en ${cantidad(p.tengo)}. Contá cuántos tenés y ajustá tu stock.';

  /// A confirmar (mapa §2: texto): el canvas dibuja un solo producto; con varios, un aviso para todos.
  static String descuadreDeVarios(int cuantos) =>
      'Tenés $cuantos productos con el stock en rojo (marcados «$revisar»). '
      'Contá cuántos tenés de cada uno y ajustá tu stock.';

  // --- C·08 · Un libro ---------------------------------------------------------------------------

  static const eyebrowDelLibro = 'MI STOCK';
  static const movimientos = 'MOVIMIENTOS';
  static String ajustarEste(ProductoEnMiStock p) =>
      p.categoria == CategoriaDelStock.libros ? 'Ajustar este libro' : 'Ajustar este producto';

  /// A confirmar (mapa §2: texto): un libro que todavía no tiene ningún movimiento.
  static const sinMovimientos = 'Todavía no hay movimientos de este producto.';

  /// A confirmar (mapa §2: texto): el historial no se pudo leer.
  static const errorMovimientos = 'No pudimos traer los movimientos. Probá de nuevo.';

  /// «Libro bonificable · tenés 6».
  static String subtituloDelLibro(ProductoEnMiStock p) {
    final base = switch (p.categoria) {
      CategoriaDelStock.libros => 'Libro',
      CategoriaDelStock.revistas => 'Revista',
      CategoriaDelStock.misioneros => 'Misionero',
      CategoriaDelStock.materiales => 'Material',
    };
    final clase = p.esBonificable ? '$base bonificable' : base;
    return '$clase · tenés ${cantidad(p.tengo)}';
  }

  /// «HOY 14:10 · ENTREGA»: el día (hoy, ayer o 15/10) y, para hoy y ayer, la hora.
  static String lineaDeArriba(MovimientoDeStock m, DateTime ahora) {
    final cuando = TextosTransferencias.cuando(m.cuando, ahora);
    final dia = cuando.startsWith('hoy') || cuando.startsWith('ayer')
        ? cuando
        : cuando.split(' ').first;
    final clase = switch (m.clase) {
      ClaseDeMovimiento.entrega ||
      ClaseDeMovimiento.entregaAnulada ||
      ClaseDeMovimiento.entregaCorregida => 'ENTREGA',
      ClaseDeMovimiento.transferenciaQueSale ||
      ClaseDeMovimiento.transferenciaQueEntra => 'TRANSFERENCIA',
      ClaseDeMovimiento.ajuste => 'AJUSTE',
      ClaseDeMovimiento.pedidoRecibido =>
        m.numeroDePedido == null ? 'PEDIDO' : 'PEDIDO ${_cuatroCifras(m.numeroDePedido!)}',
      ClaseDeMovimiento.devolucion || ClaseDeMovimiento.devolucionAnulada => 'DEVOLUCIÓN',
      ClaseDeMovimiento.misionero || ClaseDeMovimiento.misioneroAnulado => 'MISIONERO',
      ClaseDeMovimiento.otro => 'MOVIMIENTO',
    };
    return '$dia · $clase'.toUpperCase();
  }

  /// «Venta 0042», «A Ana Pereira», «Conteo», «Recibido».
  static String tituloDelMovimiento(MovimientoDeStock m) => switch (m.clase) {
    ClaseDeMovimiento.entrega =>
      m.talonario == null ? 'Entrega de una venta' : 'Venta ${m.talonario}',
    ClaseDeMovimiento.entregaAnulada =>
      m.talonario == null ? 'Entrega anulada' : 'Venta ${m.talonario} · entrega anulada',
    ClaseDeMovimiento.entregaCorregida =>
      m.talonario == null ? 'Entrega corregida' : 'Venta ${m.talonario} · entrega corregida',
    ClaseDeMovimiento.transferenciaQueSale =>
      'A ${m.contraparte ?? TextosTransferencias.otroColportor}',
    ClaseDeMovimiento.transferenciaQueEntra =>
      'De ${m.contraparte ?? TextosTransferencias.otroColportor}',
    ClaseDeMovimiento.ajuste => m.motivo?.rotulo ?? 'Ajuste',
    ClaseDeMovimiento.pedidoRecibido => 'Recibido',
    ClaseDeMovimiento.devolucion => 'Devolución de una venta',
    ClaseDeMovimiento.devolucionAnulada => 'Devolución anulada',
    ClaseDeMovimiento.misionero => 'Lo que dejaste en una entrevista',
    ClaseDeMovimiento.misioneroAnulado => 'Entrevista corregida',
    ClaseDeMovimiento.otro => 'Movimiento',
  };

  /// A confirmar (mapa §2: texto): el servidor no aceptó el ajuste; no cuenta en lo que tenés.
  static const movimientoRechazado =
      'No se aceptó y no cuenta: si hace falta, hacé el ajuste de nuevo.';

  /// «Sin subir», «Autorizada», «Lo cargaste vos», «Casa editora».
  static String? detalleDelMovimiento(MovimientoDeStock m) {
    if (m.rechazado) return movimientoRechazado;
    if (m.sinSubir) {
      return m.clase == ClaseDeMovimiento.ajuste ? 'Lo cargaste vos · $sinSubir' : sinSubir;
    }
    return switch (m.clase) {
      ClaseDeMovimiento.transferenciaQueSale ||
      ClaseDeMovimiento.transferenciaQueEntra => 'Autorizada',
      ClaseDeMovimiento.ajuste => m.loCargoElla ? 'Lo cargaste vos' : null,
      ClaseDeMovimiento.pedidoRecibido => 'Casa editora',
      _ => null,
    };
  }

  // --- 40D · Ajustar mi stock ----------------------------------------------------------------------

  static const tituloAjustar = 'Ajustar mi stock';
  static const elegirLibro = 'Elegir libro';
  static const deTuStock = 'De tu stock';
  static const cambiar = 'Cambiar';
  static const entranOSalen = '¿ENTRAN O SALEN?';
  static const entran = 'Entran';
  static const salen = 'Salen';
  static const cuantos = 'Cuántos';
  static const motivo = 'MOTIVO';
  static const teQueda = 'Te queda';
  static const guardarAjuste = 'Guardar ajuste';
  static const guardando = 'Guardando…';
  static const volver = 'Volver';
  static const listo = 'Listo';

  /// D·03: la hoja para elegir el libro.
  static const queLibroAjustas = '¿Qué libro ajustás?';

  /// A confirmar (mapa §2: texto): la hoja sin ningún producto en el teléfono.
  static const sinCatalogo =
      'Todavía no bajó el catálogo a tu teléfono. Conectate para verlo y volvé a intentar.';

  /// Lo que dice el botón apagado, según qué falte (D·01; A confirmar, mapa §2: texto, para los otros).
  static const elegiElLibro = 'Elegí el libro para seguir.';
  static const ponCuantos = 'Poné cuántos entran o salen.';
  static const elegiElMotivo = 'Elegí el motivo para guardar.';

  /// D·08.
  static const sinConexionAjuste =
      'Sin conexión. El ajuste se guarda en el teléfono y sube solo cuando vuelva.';

  /// D·05: «Tenés 6: no pueden salir 8. …»
  static String salenMasDeLosQueTenes(int tengo, int salen) =>
      'Tenés ${cantidad(tengo)}: no pueden salir $salen. '
      'Si contaste y tenés menos, poné cuántos salen hasta llegar a lo que contaste.';

  static String tenes(int n) => 'Tenés ${cantidad(n)}';

  /// En la hoja de elegir: «Tenés 6» para un libro y «Misionero · tenés 12» para el resto.
  static String tenesEnLaHoja(ProductoEnMiStock p) {
    if (p.categoria == CategoriaDelStock.libros) return tenes(p.tengo);
    return '${p.categoria == CategoriaDelStock.misioneros ? 'Misionero' : p.categoria.rotulo} · '
        'tenés ${cantidad(p.tengo)}';
  }

  /// D·06.
  static const confirmarTitulo = '¿Guardar el ajuste?';
  static String confirmarTexto({
    required String nombre,
    required SentidoDeAjuste sentido,
    required int cantidad,
    required MotivoDeAjuste motivo,
    required int queda,
  }) {
    final verbo = sentido == SentidoDeAjuste.entran ? 'entran' : 'salen';
    return '$nombre: $verbo $cantidad por ${motivo.rotulo.toLowerCase()} y te quedan ${_n(queda)}. '
        'Después no se edita: si te equivocás, hacés otro ajuste. '
        'Tu coordinadora lo ve en tu historial.';
  }

  /// D·07: el aviso al volver a «Mi stock».
  static String ajusteGuardado(String nombre, int queda) =>
      'Ajuste guardado. $nombre quedó en ${_n(queda)}.';

  static String _n(int n) => n < 0 ? '−${-n}' : '$n';

  static String _cuatroCifras(int n) => n.toString().padLeft(4, '0');

  /// «15/10» (día de Montevideo).
  static String _diaYMes(DateTime fecha) {
    final d = ReglasDeVenta.diaDeMontevideo(fecha);
    String dd(int n) => n.toString().padLeft(2, '0');
    return '${dd(d.day)}/${dd(d.month)}';
  }
}
