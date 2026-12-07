import 'package:flutter/material.dart';

/// Tokens de color del diseño "Login Colportor" (paleta 1b "Crema sobria", #121, y su versión oscura,
/// #829) que [ColorScheme] no cubre.
///
/// El resto de la paleta (navy, navyHover, tinta, crema, superficie, texto secundario) sí tiene
/// lugar natural en [ColorScheme] (`primary`, `secondary`, `surface`, `onSurface`,
/// `surfaceContainerHighest`, `onSurfaceVariant`) y se define ahí, en `tema_colportaje.dart`.
///
/// Desde #837 también lleva los tokens semánticos que usan las pantallas en lugar de un `Color(0x…)`
/// propio: [tarjeta], [texto], [tinta], [navy], [azul], [exito], [error], [ambar] y sus fondos y
/// «sobre» (lo que se dibuja encima de un relleno). Cada uno tiene su versión clara (el color de
/// siempre) y su versión oscura, con contraste AA contra lo que lo rodea (lo prueba
/// `tokens_semanticos_837_test.dart`). Las pantallas los leen con `context.colores`.
@immutable
class ColoresColportaje extends ThemeExtension<ColoresColportaje> {
  const ColoresColportaje({
    required this.gris,
    required this.placeholder,
    required this.borde,
    required this.bordeInput,
    required this.rellenoSuave,
    required this.tarjeta,
    required this.texto,
    required this.tinta,
    required this.navy,
    required this.sobreNavy,
    required this.azul,
    required this.azulFondo,
    required this.seleccion,
    required this.exito,
    required this.exitoFondo,
    required this.sobreExito,
    required this.error,
    required this.errorFondo,
    required this.sobreError,
    required this.ambar,
    required this.ambarFondo,
    required this.ambarMarca,
    required this.sobreAmbarMarca,
    required this.ambarBorde,
    required this.ambarTexto,
    required this.grisFuerte,
    required this.exitoSuave,
    required this.avisoOscuro,
    required this.sobreAvisoOscuro,
    required this.esqueleto,
    required this.grisEstado,
    required this.bordeSuave,
    required this.fondoAtencion,
    required this.exitoFuerte,
    required this.errorFuerte,
    required this.errorFondoSuave,
    required this.errorSuave,
    required this.sobreNavySuave,
    required this.accionAvisoOscuro,
    required this.glifoSobreAmbar,
    required this.textoDeAviso,
    required this.exitoAviso,
    required this.ambarAviso,
    required this.ambarFuerte,
    required this.sobreAmbarFuerte,
    required this.sobreAmbarAviso,
    required this.ambarDrive,
    required this.errorFondoMapas,
    required this.errorTintaMapas,
  });

  /// Texto atenuado / labels de campo.
  final Color gris;

  /// Placeholders de input; texto de divisores y rótulos suaves.
  final Color placeholder;

  /// Líneas y bordes suaves (incluye el color de los divisores).
  final Color borde;

  /// Borde/underline de los inputs en reposo.
  final Color bordeInput;

  /// Relleno cálido, apenas más oscuro que el crema, de lo que avanza dentro de un botón apagado:
  /// la cuenta regresiva «Reenviar en Ns» (canvas 12-A03). El texto `gris` sobre él da 4,8:1.
  final Color rellenoSuave;

  /// La tarjeta, la hoja y el diálogo: lo que va sobre el fondo de la pantalla (blanco en el claro,
  /// la superficie `#17263B` en el oscuro). Es el `surfaceContainerHighest` del tema.
  final Color tarjeta;

  /// El texto principal sobre el fondo y sobre la tarjeta (`#0E1A2B` en el claro, el crema en el oscuro).
  final Color texto;

  /// El texto fuerte de segundo nivel (etiquetas de chips, nombres de filas): `onSurfaceVariant`.
  final Color tinta;

  /// El acento de la marca: el relleno de lo elegido (chip, punto del selector, casilla) y el texto o
  /// borde de lo seleccionado. En el oscuro es el azul claro del primario (el navy no se ve).
  final Color navy;

  /// Lo que se dibuja encima de un relleno [navy] (tilde, punto, texto del chip elegido).
  final Color sobreNavy;

  /// El azul de glifo y de enlace (`#13407A` en el claro); su fondo suave es [azulFondo].
  final Color azul;

  /// Fondo suave del azul: la fila elegida con borde azul, el círculo del glifo.
  final Color azulFondo;

  /// Fondo de una opción elegida dentro de una hoja o lista (apenas azulada sobre la tarjeta).
  final Color seleccion;

  /// El verde de éxito: texto, tilde, borde y relleno de lo que salió bien.
  final Color exito;

  /// Fondo suave del aviso o círculo de éxito.
  final Color exitoFondo;

  /// Lo que se dibuja encima de un relleno [exito] (la estrella, el tilde).
  final Color sobreExito;

  /// El rojo de error: texto, borde y relleno de lo que falló o venció.
  final Color error;

  /// Fondo suave del aviso de error.
  final Color errorFondo;

  /// Lo que se dibuja encima de un relleno [error] (el signo de exclamación de la cuota vencida).
  final Color sobreError;

  /// El ámbar de aviso: texto sobre [ambarFondo].
  final Color ambar;

  /// Fondo suave del aviso ámbar y de la etiqueta «Parcial».
  final Color ambarFondo;

  /// El ámbar de relleno (el círculo de la cuota con pago parcial); lo que va encima es [navy]
  /// del claro, por eso en el oscuro conserva el mismo tono.
  final Color ambarMarca;

  /// Lo que se dibuja encima de [ambarMarca] (el reloj de la cuota con pago parcial): 7:1 en las dos.
  final Color sobreAmbarMarca;

  /// El borde y el círculo de los avisos ámbar del mapa (#840): un ámbar más oscuro que [ambarMarca] en
  /// el claro (`#A98330`, 3,3:1 sobre blanco) y el mismo ámbar de relleno en el oscuro.
  final Color ambarBorde;

  /// El texto ámbar de los avisos del alta y del mapa (`#7A5A12` en el claro, 6:1 sobre blanco): un
  /// ámbar más oscuro que [ambar], que el claro ya usaba ahí. En el oscuro es el mismo [ambar].
  final Color ambarTexto;

  /// El gris de lo que dice qué es un dato o un paso («CIUDAD · OBLIGATORIA»): `#4A5A72` en el claro,
  /// más oscuro que [gris] porque va sobre fondos con color. En el oscuro es el mismo [gris].
  final Color grisFuerte;

  /// El fondo apenas verde de los avisos de éxito del alta (`#E3F0E6` en el claro) y el del
  /// aviso «Guardado» del depto; en el oscuro es [exitoFondo].
  final Color exitoSuave;

  /// El fondo de los avisos y las píldoras que flotan oscuras sobre el mapa («Guardado» con
  /// «Deshacer», el rótulo del modo de seguimiento, el aviso de la casa fuera del área; #840): el
  /// azul casi negro de siempre en el claro y un azul más alto que el fondo en el oscuro, para que se
  /// vea contra él.
  final Color avisoOscuro;

  /// El texto y los símbolos que van encima de [avisoOscuro].
  final Color sobreAvisoOscuro;

  /// Relleno de los esqueletos de carga.
  final Color esqueleto;

  /// El gris «sin respuesta» de los círculos de estado (visita que no contestó): `#6B7688` en el claro, el [gris] en el oscuro.
  final Color grisEstado;

  /// El filete más suave que [borde] (renglones de datos de la hoja de una visita): `#EEF0F3` en el claro.
  final Color bordeSuave;

  /// El fondo del aviso de atención de la hoja de la casa: `#FFFDF6` en el claro, la tarjeta en el oscuro.
  final Color fondoAtencion;

  /// El verde de texto de la píldora de una visita con entrevista o venta: `#154D29` en el claro; en el oscuro es [exito].
  final Color exitoFuerte;

  /// El rojo de texto de la píldora de una visita rechazada: `#7A241F` en el claro; en el oscuro es [error].
  final Color errorFuerte;

  /// El fondo de la píldora de una visita rechazada: `#F8E6E4` en el claro; en el oscuro es [errorFondo].
  final Color errorFondoSuave;

  /// El fondo del aviso de falla de «Posibles duplicados»: `#FDF1F1` en el claro; en el oscuro es [errorFondo].
  final Color errorSuave;

  /// Lo secundario que se dibuja encima de un relleno [navy] (la cuenta de una opción elegida): `#C9D6EA` en el claro y, en el oscuro, el [sobreNavy] al 80 %.
  final Color sobreNavySuave;

  /// El color de la acción de un aviso oscuro de «Posibles duplicados» («Deshacer»): `#C9D6EA` en el claro y `#B9D3F2` (6,4:1) en el oscuro.
  final Color accionAvisoOscuro;

  /// El glifo «◷» de «Programar entrevista» sobre [ambarMarca]: `#0E1A2B` (8,96:1) con las dos paletas.
  final Color glifoSobreAmbar;

  /// El texto de los avisos de dos líneas sin color propio (el `SnackBar` de «Guardada» y de la ficha): el
  /// crema `#FAFAF7` que el claro ya daba (`onInverseSurface`) y que también se lee sobre [avisoOscuro].
  final Color textoDeAviso;

  /// El fondo apenas verde del aviso de éxito de «Pedir pedido» (`#F3F8EF` en el claro); en el oscuro
  /// es [exitoFondo].
  final Color exitoAviso;

  /// El fondo casi blanco con un toque ámbar del aviso de advertencia de las notificaciones (`#FFFDF6`
  /// en el claro); en el oscuro es [ambarFondo].
  final Color ambarAviso;

  /// El ámbar de «hay algo pendiente»: el texto, el borde y el relleno de la marca del aviso de lo que
  /// falta subir (`#8A6A22` en el claro, 5:1 sobre blanco) y el ámbar de relleno en el oscuro.
  final Color ambarFuerte;

  /// Lo que se dibuja encima de un relleno [ambarFuerte] (el número del aviso): blanco en el claro y
  /// el fondo oscuro en el oscuro.
  final Color sobreAmbarFuerte;

  /// El fondo del aviso ámbar de Precios y lo que se dibuja encima de un relleno [ambarBorde] (su
  /// signo de exclamación y el del enlace vencido): el blanco cálido del canvas en el claro y el fondo
  /// oscuro en el oscuro.
  final Color sobreAmbarAviso;

  /// La marca del aviso ámbar de Drive (`#8A6A12` en el claro, apenas más oscura que [ambarFuerte]);
  /// en el oscuro, el ámbar de relleno (lo que va encima es [sobreAmbarFuerte]).
  final Color ambarDrive;

  /// El fondo del aviso de error de «Mapas sin conexión» (`#FBE9E6` en el claro); en el oscuro,
  /// [errorFondo].
  final Color errorFondoMapas;

  /// El texto y la acción de ese aviso (`#8A1C12` en el claro, 7,9:1 sobre [errorFondoMapas]); en el
  /// oscuro, [error].
  final Color errorTintaMapas;

  static const _gris = Color(0xFF5B6B82);
  static const _placeholder = Color(0xFF90A0B7);
  static const _borde = Color(0xFFE3E7EE);
  static const _bordeInput = Color(0xFFCFD6E1);
  static const _rellenoSuave = Color(0xFFF3F1EA);

  /// La paleta clara (la única hasta el tema oscuro, #829): también es el valor por defecto de quien
  /// lee la extensión y no la encuentra.
  static const unica = ColoresColportaje(
    gris: _gris,
    placeholder: _placeholder,
    borde: _borde,
    bordeInput: _bordeInput,
    rellenoSuave: _rellenoSuave,
    tarjeta: Color(0xFFFFFFFF),
    texto: Color(0xFF0E1A2B),
    tinta: Color(0xFF2A3A52),
    navy: Color(0xFF002856),
    sobreNavy: Color(0xFFFFFFFF),
    azul: Color(0xFF13407A),
    azulFondo: Color(0xFFE6EEF8),
    seleccion: Color(0xFFF2F6FB),
    exito: Color(0xFF1F6E3A),
    exitoFondo: Color(0xFFDDE8D3),
    sobreExito: Color(0xFFFFFFFF),
    error: Color(0xFFA8312A),
    errorFondo: Color(0xFFFBEDEC),
    sobreError: Color(0xFFFFFFFF),
    ambar: Color(0xFF6E5212),
    ambarFondo: Color(0xFFFBF1DA),
    ambarMarca: Color(0xFFE0B43C),
    sobreAmbarMarca: Color(0xFF002856),
    ambarBorde: Color(0xFFA98330),
    ambarTexto: Color(0xFF7A5A12),
    grisFuerte: Color(0xFF4A5A72),
    exitoSuave: Color(0xFFE3F0E6),
    avisoOscuro: Color(0xFF0E1A2B),
    sobreAvisoOscuro: Color(0xFFFFFFFF),
    esqueleto: Color(0xFFEDEBE4),
    grisEstado: Color(0xFF6B7688),
    bordeSuave: Color(0xFFEEF0F3),
    fondoAtencion: Color(0xFFFFFDF6),
    exitoFuerte: Color(0xFF154D29),
    errorFuerte: Color(0xFF7A241F),
    errorFondoSuave: Color(0xFFF8E6E4),
    errorSuave: Color(0xFFFDF1F1),
    sobreNavySuave: Color(0xFFC9D6EA),
    accionAvisoOscuro: Color(0xFFC9D6EA),
    glifoSobreAmbar: Color(0xFF0E1A2B),
    textoDeAviso: Color(0xFFFAFAF7),
    exitoAviso: Color(0xFFF3F8EF),
    ambarAviso: Color(0xFFFFFDF6),
    ambarFuerte: Color(0xFF8A6A22),
    sobreAmbarFuerte: Color(0xFFFFFFFF),
    sobreAmbarAviso: Color(0xFFFFFDF6),
    ambarDrive: Color(0xFF8A6A12),
    errorFondoMapas: Color(0xFFFBE9E6),
    errorTintaMapas: Color(0xFF8A1C12),
  );

  /// La paleta del tema oscuro (#829), sobre el fondo `#0E1A2B`: `gris` 8,6:1 y sobre la superficie
  /// `#17263B` 7,5:1; `bordeInput` 3,6:1 contra el fondo (la línea del campo se ve); `rellenoSuave`
  /// con el texto `gris` encima da 6,5:1.
  static const oscura = ColoresColportaje(
    gris: Color(0xFFA9B7CC),
    placeholder: Color(0xFF8394AD),
    borde: Color(0xFF2A3B54),
    bordeInput: Color(0xFF5E7391),
    rellenoSuave: Color(0xFF1F3049),
    tarjeta: Color(0xFF17263B),
    texto: Color(0xFFFAFAF7),
    tinta: Color(0xFFC4CFE0),
    navy: Color(0xFF8FB4EA),
    sobreNavy: Color(0xFF0E1A2B),
    azul: Color(0xFFB5CDF2),
    azulFondo: Color(0xFF1D3556),
    seleccion: Color(0xFF1B2F4D),
    exito: Color(0xFF7FD6A0),
    exitoFondo: Color(0xFF173B2B),
    sobreExito: Color(0xFF0E1A2B),
    error: Color(0xFFFF9E97),
    errorFondo: Color(0xFF3B2127),
    sobreError: Color(0xFF0E1A2B),
    ambar: Color(0xFFF2D07D),
    ambarFondo: Color(0xFF3A2F14),
    ambarMarca: Color(0xFFE0B43C),
    sobreAmbarMarca: Color(0xFF0E1A2B),
    ambarBorde: Color(0xFFE0B43C),
    ambarTexto: Color(0xFFF2D07D),
    grisFuerte: Color(0xFFA9B7CC),
    exitoSuave: Color(0xFF173B2B),
    avisoOscuro: Color(0xFF2F4468),
    sobreAvisoOscuro: Color(0xFFFAFAF7),
    esqueleto: Color(0xFF22344D),
    grisEstado: Color(0xFFA9B7CC),
    bordeSuave: Color(0xFF2A3B54),
    fondoAtencion: Color(0xFF17263B),
    exitoFuerte: Color(0xFF7FD6A0),
    errorFuerte: Color(0xFFFF9E97),
    errorFondoSuave: Color(0xFF3B2127),
    errorSuave: Color(0xFF3B2127),
    sobreNavySuave: Color(0xFF283951),
    accionAvisoOscuro: Color(0xFFB9D3F2),
    glifoSobreAmbar: Color(0xFF0E1A2B),
    textoDeAviso: Color(0xFFFAFAF7),
    exitoAviso: Color(0xFF173B2B),
    ambarAviso: Color(0xFF3A2F14),
    ambarFuerte: Color(0xFFE0B43C),
    sobreAmbarFuerte: Color(0xFF0E1A2B),
    sobreAmbarAviso: Color(0xFF0E1A2B),
    ambarDrive: Color(0xFFE0B43C),
    errorFondoMapas: Color(0xFF3B2127),
    errorTintaMapas: Color(0xFFFF9E97),
  );

  @override
  ColoresColportaje copyWith({
    Color? gris,
    Color? placeholder,
    Color? borde,
    Color? bordeInput,
    Color? rellenoSuave,
    Color? tarjeta,
    Color? texto,
    Color? tinta,
    Color? navy,
    Color? sobreNavy,
    Color? azul,
    Color? azulFondo,
    Color? seleccion,
    Color? exito,
    Color? exitoFondo,
    Color? sobreExito,
    Color? error,
    Color? errorFondo,
    Color? sobreError,
    Color? ambar,
    Color? ambarFondo,
    Color? ambarMarca,
    Color? sobreAmbarMarca,
    Color? ambarBorde,
    Color? ambarTexto,
    Color? grisFuerte,
    Color? exitoSuave,
    Color? avisoOscuro,
    Color? sobreAvisoOscuro,
    Color? esqueleto,
    Color? grisEstado,
    Color? bordeSuave,
    Color? fondoAtencion,
    Color? exitoFuerte,
    Color? errorFuerte,
    Color? errorFondoSuave,
    Color? errorSuave,
    Color? sobreNavySuave,
    Color? accionAvisoOscuro,
    Color? glifoSobreAmbar,
    Color? textoDeAviso,
    Color? exitoAviso,
    Color? ambarAviso,
    Color? ambarFuerte,
    Color? sobreAmbarFuerte,
    Color? sobreAmbarAviso,
    Color? ambarDrive,
    Color? errorFondoMapas,
    Color? errorTintaMapas,
  }) {
    return ColoresColportaje(
      gris: gris ?? this.gris,
      placeholder: placeholder ?? this.placeholder,
      borde: borde ?? this.borde,
      bordeInput: bordeInput ?? this.bordeInput,
      rellenoSuave: rellenoSuave ?? this.rellenoSuave,
      tarjeta: tarjeta ?? this.tarjeta,
      texto: texto ?? this.texto,
      tinta: tinta ?? this.tinta,
      navy: navy ?? this.navy,
      sobreNavy: sobreNavy ?? this.sobreNavy,
      azul: azul ?? this.azul,
      azulFondo: azulFondo ?? this.azulFondo,
      seleccion: seleccion ?? this.seleccion,
      exito: exito ?? this.exito,
      exitoFondo: exitoFondo ?? this.exitoFondo,
      sobreExito: sobreExito ?? this.sobreExito,
      error: error ?? this.error,
      errorFondo: errorFondo ?? this.errorFondo,
      sobreError: sobreError ?? this.sobreError,
      ambar: ambar ?? this.ambar,
      ambarFondo: ambarFondo ?? this.ambarFondo,
      ambarMarca: ambarMarca ?? this.ambarMarca,
      sobreAmbarMarca: sobreAmbarMarca ?? this.sobreAmbarMarca,
      ambarBorde: ambarBorde ?? this.ambarBorde,
      ambarTexto: ambarTexto ?? this.ambarTexto,
      grisFuerte: grisFuerte ?? this.grisFuerte,
      exitoSuave: exitoSuave ?? this.exitoSuave,
      avisoOscuro: avisoOscuro ?? this.avisoOscuro,
      sobreAvisoOscuro: sobreAvisoOscuro ?? this.sobreAvisoOscuro,
      esqueleto: esqueleto ?? this.esqueleto,
      grisEstado: grisEstado ?? this.grisEstado,
      bordeSuave: bordeSuave ?? this.bordeSuave,
      fondoAtencion: fondoAtencion ?? this.fondoAtencion,
      exitoFuerte: exitoFuerte ?? this.exitoFuerte,
      errorFuerte: errorFuerte ?? this.errorFuerte,
      errorFondoSuave: errorFondoSuave ?? this.errorFondoSuave,
      errorSuave: errorSuave ?? this.errorSuave,
      sobreNavySuave: sobreNavySuave ?? this.sobreNavySuave,
      accionAvisoOscuro: accionAvisoOscuro ?? this.accionAvisoOscuro,
      glifoSobreAmbar: glifoSobreAmbar ?? this.glifoSobreAmbar,
      textoDeAviso: textoDeAviso ?? this.textoDeAviso,
      exitoAviso: exitoAviso ?? this.exitoAviso,
      ambarAviso: ambarAviso ?? this.ambarAviso,
      ambarFuerte: ambarFuerte ?? this.ambarFuerte,
      sobreAmbarFuerte: sobreAmbarFuerte ?? this.sobreAmbarFuerte,
      sobreAmbarAviso: sobreAmbarAviso ?? this.sobreAmbarAviso,
      ambarDrive: ambarDrive ?? this.ambarDrive,
      errorFondoMapas: errorFondoMapas ?? this.errorFondoMapas,
      errorTintaMapas: errorTintaMapas ?? this.errorTintaMapas,
    );
  }

  @override
  ColoresColportaje lerp(ThemeExtension<ColoresColportaje>? other, double t) {
    if (other is! ColoresColportaje) return this;
    return ColoresColportaje(
      gris: Color.lerp(gris, other.gris, t)!,
      placeholder: Color.lerp(placeholder, other.placeholder, t)!,
      borde: Color.lerp(borde, other.borde, t)!,
      bordeInput: Color.lerp(bordeInput, other.bordeInput, t)!,
      rellenoSuave: Color.lerp(rellenoSuave, other.rellenoSuave, t)!,
      tarjeta: Color.lerp(tarjeta, other.tarjeta, t)!,
      texto: Color.lerp(texto, other.texto, t)!,
      tinta: Color.lerp(tinta, other.tinta, t)!,
      navy: Color.lerp(navy, other.navy, t)!,
      sobreNavy: Color.lerp(sobreNavy, other.sobreNavy, t)!,
      azul: Color.lerp(azul, other.azul, t)!,
      azulFondo: Color.lerp(azulFondo, other.azulFondo, t)!,
      seleccion: Color.lerp(seleccion, other.seleccion, t)!,
      exito: Color.lerp(exito, other.exito, t)!,
      exitoFondo: Color.lerp(exitoFondo, other.exitoFondo, t)!,
      sobreExito: Color.lerp(sobreExito, other.sobreExito, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorFondo: Color.lerp(errorFondo, other.errorFondo, t)!,
      sobreError: Color.lerp(sobreError, other.sobreError, t)!,
      ambar: Color.lerp(ambar, other.ambar, t)!,
      ambarFondo: Color.lerp(ambarFondo, other.ambarFondo, t)!,
      ambarMarca: Color.lerp(ambarMarca, other.ambarMarca, t)!,
      sobreAmbarMarca: Color.lerp(sobreAmbarMarca, other.sobreAmbarMarca, t)!,
      ambarBorde: Color.lerp(ambarBorde, other.ambarBorde, t)!,
      ambarTexto: Color.lerp(ambarTexto, other.ambarTexto, t)!,
      grisFuerte: Color.lerp(grisFuerte, other.grisFuerte, t)!,
      exitoSuave: Color.lerp(exitoSuave, other.exitoSuave, t)!,
      avisoOscuro: Color.lerp(avisoOscuro, other.avisoOscuro, t)!,
      sobreAvisoOscuro: Color.lerp(sobreAvisoOscuro, other.sobreAvisoOscuro, t)!,
      esqueleto: Color.lerp(esqueleto, other.esqueleto, t)!,
      grisEstado: Color.lerp(grisEstado, other.grisEstado, t)!,
      bordeSuave: Color.lerp(bordeSuave, other.bordeSuave, t)!,
      fondoAtencion: Color.lerp(fondoAtencion, other.fondoAtencion, t)!,
      exitoFuerte: Color.lerp(exitoFuerte, other.exitoFuerte, t)!,
      errorFuerte: Color.lerp(errorFuerte, other.errorFuerte, t)!,
      errorFondoSuave: Color.lerp(errorFondoSuave, other.errorFondoSuave, t)!,
      errorSuave: Color.lerp(errorSuave, other.errorSuave, t)!,
      sobreNavySuave: Color.lerp(sobreNavySuave, other.sobreNavySuave, t)!,
      accionAvisoOscuro: Color.lerp(accionAvisoOscuro, other.accionAvisoOscuro, t)!,
      glifoSobreAmbar: Color.lerp(glifoSobreAmbar, other.glifoSobreAmbar, t)!,
      textoDeAviso: Color.lerp(textoDeAviso, other.textoDeAviso, t)!,
      exitoAviso: Color.lerp(exitoAviso, other.exitoAviso, t)!,
      ambarAviso: Color.lerp(ambarAviso, other.ambarAviso, t)!,
      ambarFuerte: Color.lerp(ambarFuerte, other.ambarFuerte, t)!,
      sobreAmbarFuerte: Color.lerp(sobreAmbarFuerte, other.sobreAmbarFuerte, t)!,
      sobreAmbarAviso: Color.lerp(sobreAmbarAviso, other.sobreAmbarAviso, t)!,
      ambarDrive: Color.lerp(ambarDrive, other.ambarDrive, t)!,
      errorFondoMapas: Color.lerp(errorFondoMapas, other.errorFondoMapas, t)!,
      errorTintaMapas: Color.lerp(errorTintaMapas, other.errorTintaMapas, t)!,
    );
  }
}

/// Los tokens de color del tema en uso: `context.colores`. Sin la extensión en el tema (un `MaterialApp`
/// suelto) devuelve la paleta clara, la misma de antes del tema oscuro.
extension ColoresDelTema on BuildContext {
  ColoresColportaje get colores =>
      Theme.of(this).extension<ColoresColportaje>() ?? ColoresColportaje.unica;
}
