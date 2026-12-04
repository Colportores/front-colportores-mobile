import '../../agenda/presentation/formato_agendar_visita.dart';
import '../../ventas/presentation/formato_venta.dart';
import '../domain/entities/cobranza.dart';
import '../domain/entities/cuota.dart';
import '../domain/entities/detalle_del_cobro.dart';
import 'textos_anular_cobro.dart';
import 'textos_medio_de_cobro.dart';

/// Los textos de la vista 30 C (Corregir el monto o el medio de un cobro, HU-COB-006, #422 y #587): los del canvas
/// tal cual (artboards 30C-01 a 30C-14, aprobados por Cristian el 30/11), y los que el canvas no dibuja marcados
/// «A confirmar» (mapa §2: texto).
abstract final class TextosCorregirCobro {
  // --- Del canvas (30C-01 a 30C-14) ---
  static const eyebrow = 'CORREGIR COBRO';
  static const titulo = '¿Qué estaba mal?';
  static const ahoraDice = 'Ahora dice';
  static const corregirMontoOMedio = 'Corregir monto o medio';
  static const guardarCorreccion = 'Guardar corrección';
  static const guardando = 'Guardando…';
  static const reintentar = 'Reintentar';
  static const cambiaElMontoOElMedio = 'Cambiá el monto o el medio para guardar.';
  static const sinConexion =
      'Sin conexión. La corrección se guarda en el teléfono y sube sola cuando vuelva.';
  static const errorAlGuardar =
      'No pudimos guardar la corrección. El cobro sigue como estaba: probá de nuevo.';
  static const eyebrowCuando = 'COBRO CORREGIDO';

  /// 30C-10: con el ticket validado ya no se corrige (reemplaza al aviso de 30B-07). «Podés corregirlo o
  /// anularlo hasta…» de 30C-01 y el texto de 30C-11 los arma [TextosAnularCobro].
  static const ticketValidado =
      'Tu coordinador ya validó el ticket de este cobro: no se puede corregir. Si algo está mal, '
      'hablale.';

  /// El hint del campo MONTO (30C-02).
  static String ayudaDelMonto(String maximo) =>
      'Hasta $maximo: este cobro más el saldo de la venta.';

  /// 30C-04: el monto pasa de lo que se puede cobrar.
  static String puedeSerHasta(String maximo) =>
      'Puede ser hasta $maximo: este cobro más el saldo de la venta.';

  /// 30C-02: «$ 600 · efectivo · hoy 14:10».
  static String ahoraDiceValor(String monto, MedioCobranza medio, String cuando) =>
      '$monto · ${TextosAnularCobro.medioDe(medio).toLowerCase()} · $cuando';

  /// 30C-03: «El saldo de la venta pasa de $ 1.200 a $ 800 y tu dinero en mano sube $ 400.» Con otro medio,
  /// «tu dinero depositado» (A confirmar: el canvas solo dibuja el cobro en efectivo).
  static String avisoDelMonto({
    required int saldoAntesCentavos,
    required int saldoDespuesCentavos,
    required int diferenciaCentavos,
    required MedioCobranza medio,
  }) {
    final dinero = medio == MedioCobranza.efectivo ? 'en mano' : 'depositado';
    final verbo = diferenciaCentavos >= 0 ? 'sube' : 'baja';
    return 'El saldo de la venta pasa de ${FormatoVenta.monto(saldoAntesCentavos)} a '
        '${FormatoVenta.monto(saldoDespuesCentavos)} y tu dinero $dinero $verbo '
        '${FormatoVenta.monto(diferenciaCentavos.abs())}.';
  }

  /// Cuando cambian el monto y el medio a la vez, el dinero lo dice el aviso del medio (A confirmar).
  static String avisoDelSaldo({
    required int saldoAntesCentavos,
    required int saldoDespuesCentavos,
  }) =>
      'El saldo de la venta pasa de ${FormatoVenta.monto(saldoAntesCentavos)} a '
      '${FormatoVenta.monto(saldoDespuesCentavos)}.';

  /// 30C-05: «Pasa de tu dinero en mano a tu dinero depositado. Guardá el ticket de la tarjeta.» Los demás
  /// cambios de medio son A confirmar; entre tarjeta y transferencia el dinero sigue depositado y solo se
  /// recuerda el ticket si pasa a tarjeta. `null` si no hay nada que avisar.
  static String? avisoDelMedio({required MedioCobranza de, required MedioCobranza a}) {
    if (de == a) return null;
    final partes = <String>[];
    if (de == MedioCobranza.efectivo) {
      partes.add('Pasa de tu dinero en mano a tu dinero depositado.');
    } else if (a == MedioCobranza.efectivo) {
      partes.add('Pasa de tu dinero depositado a tu dinero en mano.');
    }
    if (a == MedioCobranza.tarjeta) partes.add(TextosMedioDeCobro.guardaElTicketCorto);
    return partes.isEmpty ? null : partes.join(' ');
  }

  /// 30C-13: «La cuota 2 vuelve a quedar parcial: faltan $ 433. Al guardar te preguntamos cuándo volvés a
  /// cobrar.» Una vencida dice «vencida» (la decisión del 30/11 pide preguntar por las dos).
  static String avisoDeLasCuotas(List<Cuota> cuotas, DateTime ahora) {
    final local = ahora.toLocal();
    final frases = [
      for (final c in cuotas)
        'La cuota ${c.numero} vuelve a quedar '
            '${c.situacion(local) == SituacionDeCuota.vencida ? 'vencida' : 'parcial'}: '
            'faltan ${FormatoVenta.monto(c.faltanCentavos)}.',
    ];
    return '${frases.join(' ')} Al guardar te preguntamos cuándo volvés a cobrar.';
  }

  // --- 30C-07 y 30C-09: el detalle del cobro ---

  /// 30C-07: «Corregido hoy 14:40. Antes decía $ 600 en efectivo.» Sin lo que decía antes (el cobro bajó
  /// corregido del servidor), solo la primera frase (A confirmar).
  static String corregido(DetalleDelCobro d, DateTime ahora) {
    final cuando = TextosAnularCobro.fechaEnLaLinea(d.cobranza.corregidoAt!, ahora);
    final antes = d.antes;
    final primera = 'Corregido $cuando.';
    if (antes == null) return primera;
    return '$primera Antes decía ${TextosAnularCobro.titulo(FormatoVenta.monto(antes.montoCentavos), antes.medio)}.';
  }

  /// 30C-09: «Tu corrección no se aplicó: cuando subió, el cobro ya estaba fijo. Sigue como $ 600 en efectivo.
  /// Si está mal, hablá con tu coordinador.» `CB007` (fijo) y `CB009` (fuera de la gracia) son los del canvas;
  /// los demás códigos son A confirmar.
  static String correccionRechazada(String codigo, String monto, MedioCobranza medio) {
    final causa = switch (codigo) {
      'CB007' || 'CB009' => ': cuando subió, el cobro ya estaba fijo',
      'CB008' => ': la hora del teléfono no coincidía con la del cobro',
      _ => '',
    };
    return 'Tu corrección no se aplicó$causa. Sigue como ${TextosAnularCobro.titulo(monto, medio)}. '
        'Si está mal, hablá con tu coordinador.';
  }

  // --- «¿Cuándo volvés a cobrar?» de la cuota (30C-14) ---

  /// «María Fernández · cuota 2 · faltan $ 433».
  static String subtituloDeLaCuota(String? cliente, Cuota cuota) =>
      '${cliente == null || cliente.trim().isEmpty ? '' : '${cliente.trim()} · '}'
      'cuota ${cuota.numero} · faltan ${FormatoVenta.monto(cuota.faltanCentavos)}';

  /// «Sábado 26/10 a las 16:00»: la cobranza que ya estaba.
  static String yaEstaba(DateTime fecha) =>
      '${FormatoAgendarVisita.diaLargo(fecha)} a las ${FormatoAgendarVisita.hora(fecha)}';

  /// No se pudo mover la cobranza de la cuota (A confirmar): la cuota sigue como estaba y no se pierde nada.
  static String noSePudoReprogramar(int numero) =>
      'No pudimos cambiar el día de la cuota $numero. Sigue con su fecha de antes: cambiala desde la Agenda.';
}
