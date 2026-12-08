import '../domain/entities/motivo_rechazo_agenda.dart';

/// Los textos de agendar una cobranza en la ubicación alternativa (HU-VIS-006, vista 22 grupos B, C y
/// D). Los rótulos y los avisos son los del canvas, tal cual; el canvas manda sobre el texto de la HU
/// cuando difieren. Los que el canvas no dibuja (la lectura que falla, el cargando) son provisorios:
/// dicen qué pasó y qué hacer.
abstract final class TextosCobranzaAlternativa {
  /// Escenario «Agendar cobranza alternativa»: confirma el destino, p. ej. «Ubicación B (alternativa
  /// de María)». Lleva el nombre de la persona: se arma al dibujarlo y no se guarda ni se loguea.
  static String destino({required String ubicacion, required String persona}) =>
      '$ubicacion (alternativa de $persona)';

  /// Escenario «Edge - alternativa dada de baja».
  static final alternativaInactiva = MotivoRechazoAgenda.alternativaInactiva.mensaje;

  /// Regla de negocio: el indicador del marcador de la alternativa en el mapa. El canvas lo resolvió el
  /// 10/11: el marcador es el de cualquier cobranza pendiente y lo dice la hoja ([deOtraCasa]).
  static const indicadorEnElMapa = 'Cobranza pendiente proveniente de otra ubicación';

  // ---- La tarjeta «DÓNDE» del formulario (22B·01 a 22B·04, 22C·02, 23C·02).

  /// El rótulo con la alternativa propuesta y sin que la persona haya elegido.
  static const rotuloSugerida = 'DÓNDE · SUGERIDA';
  static const rotuloDonde = 'DÓNDE';
  static const suCasa = 'Su casa';
  static const cambiar = 'Cambiar';

  /// Cargando dónde se le cobra a la persona (el canvas no lo dibuja).
  static const buscando = 'Buscando dónde se le cobra…';

  /// 22B·01: debajo de la dirección de la alternativa.
  static String suUbicacionAlternativa(String direccion, {required bool conNombre}) =>
      conNombre ? '$direccion · su ubicación alternativa' : 'Su ubicación alternativa';

  /// La lectura de dónde se le cobra falló: el formulario sigue y, si se agenda igual, se cobra en la
  /// casa (el canvas no lo dibuja).
  static const noPudimosLeer =
      'No pudimos leer dónde se le cobra. Si agendás igual, se cobra en su casa.';
  static const reintentar = 'Reintentar';

  /// 22B·04: la alternativa se dio de baja y se propone la casa.
  static String bajaProponemosLaCasa(String ubicacion) =>
      '$ubicacion está dada de baja. Proponemos su casa; actualizá la alternativa en su ficha.';

  /// La alternativa no está en el teléfono: no se afirma que esté de baja.
  static const faltanteProponemosLaCasa =
      'No encontramos la ubicación alternativa en tu teléfono. Proponemos su casa; actualizá la '
      'alternativa en su ficha.';

  static const bajaSinNombre = 'La ubicación alternativa';

  // ---- La hoja «¿Dónde le cobrás?» (22B·02).

  static const hojaTitulo = '¿Dónde le cobrás?';
  static const listo = 'Listo';
  static const alternativa = 'alternativa';

  // ---- Lector de pantalla.

  static String semanticaTarjeta(String rotulo, String titulo, String detalle) =>
      '$rotulo: $titulo, $detalle';
  static String semanticaCambiar(String titulo) => 'Cambiar dónde se cobra, ahora $titulo';
  static String semanticaOpcion(String titulo, String detalle, {required bool elegida}) =>
      elegida ? 'Elegida: $titulo, $detalle' : '$titulo, $detalle';

  // ---- «Agendar cobranza» desde la casa (22C·02 a 22C·04).

  static const desdeLaCasaRotulo = 'AGENDAR COBRANZA';
  static const desdeLaCasaTitulo = 'Agendar cobranza';
  static const agendar = 'Agendar';
  static const agendando = 'Agendando…';
  static const cancelar = 'Cancelar';

  /// 22C·04: el atajo sin alternativa, que abre el selector 22A·02.
  static const cobrarEnOtroLugar = '+ Cobrar en otro lugar';

  /// No se pudo vincular la ubicación elegida (el canvas no lo dibuja).
  static const noPudimosVincular =
      'No pudimos guardar la ubicación alternativa en tu teléfono. Probá de nuevo.';

  /// «Venta 0038» y «saldo \$ 1.200»: lo que dice el subtítulo de 22C·02.
  static String venta(String talonario) => 'Venta $talonario';
  static String saldo(String monto) => 'saldo $monto';

  // ---- El mapa libre y la hoja de la alternativa (22C·03, 22D).

  /// 22C·03 sin alternativa: se cobra en la casa.
  static String cobranzaAgendada(String cuando) => 'Cobranza agendada: $cuando.';

  /// 22C·03: tras guardar, el aviso dice dónde se cobra.
  static String cobranzaAgendadaEn(String cuando, String donde) =>
      'Cobranza agendada: $cuando en $donde.';

  /// 22C·01: en la tarjeta de la cobranza, dónde se va a cobrar.
  static String enLaUbicacion(String donde) => 'En $donde';

  /// 22D·01: la etiqueta de la cobranza de alguien que vive en otra casa.
  static const deOtraCasa = 'De otra casa';

  /// 22D·01: dónde vive la persona.
  static String viveEn(String donde) => 'Vive en $donde';
}
