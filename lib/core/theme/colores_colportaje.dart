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
    required this.esqueleto,
    required this.ambarFuerte,
    required this.sobreAmbarFuerte,
    required this.ambarAviso,
    required this.sobreAmbarAviso,
    required this.grisAyuda,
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

  /// Relleno de los esqueletos de carga.
  final Color esqueleto;

  /// El ámbar de «hay algo pendiente»: el texto, el borde y el relleno de la marca del aviso de lo que
  /// falta subir (`#8A6A22` en el claro, 5:1 sobre blanco) y el ámbar de relleno en el oscuro.
  final Color ambarFuerte;

  /// Lo que se dibuja encima de un relleno [ambarFuerte] (el número del aviso): blanco en el claro y
  /// el fondo oscuro en el oscuro.
  final Color sobreAmbarFuerte;

  /// El borde y el círculo de los avisos ámbar de la consulta de precios y de la recuperación
  /// (`#A98330` en el claro); en el oscuro, el ámbar de relleno.
  final Color ambarAviso;

  /// Lo que se dibuja encima de un relleno [ambarAviso] (el signo de exclamación): el blanco cálido
  /// del canvas en el claro y el fondo oscuro en el oscuro.
  final Color sobreAmbarAviso;

  /// El texto de ayuda del campo de búsqueda de Precios (`#6B7688` en el claro); en el oscuro, el
  /// mismo [gris].
  final Color grisAyuda;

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
    esqueleto: Color(0xFFEDEBE4),
    ambarFuerte: Color(0xFF8A6A22),
    sobreAmbarFuerte: Color(0xFFFFFFFF),
    ambarAviso: Color(0xFFA98330),
    sobreAmbarAviso: Color(0xFFFFFDF6),
    grisAyuda: Color(0xFF6B7688),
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
    esqueleto: Color(0xFF22344D),
    ambarFuerte: Color(0xFFE0B43C),
    sobreAmbarFuerte: Color(0xFF0E1A2B),
    ambarAviso: Color(0xFFE0B43C),
    sobreAmbarAviso: Color(0xFF0E1A2B),
    grisAyuda: Color(0xFFA9B7CC),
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
    Color? esqueleto,
    Color? ambarFuerte,
    Color? sobreAmbarFuerte,
    Color? ambarAviso,
    Color? sobreAmbarAviso,
    Color? grisAyuda,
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
      esqueleto: esqueleto ?? this.esqueleto,
      ambarFuerte: ambarFuerte ?? this.ambarFuerte,
      sobreAmbarFuerte: sobreAmbarFuerte ?? this.sobreAmbarFuerte,
      ambarAviso: ambarAviso ?? this.ambarAviso,
      sobreAmbarAviso: sobreAmbarAviso ?? this.sobreAmbarAviso,
      grisAyuda: grisAyuda ?? this.grisAyuda,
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
      esqueleto: Color.lerp(esqueleto, other.esqueleto, t)!,
      ambarFuerte: Color.lerp(ambarFuerte, other.ambarFuerte, t)!,
      sobreAmbarFuerte: Color.lerp(sobreAmbarFuerte, other.sobreAmbarFuerte, t)!,
      ambarAviso: Color.lerp(ambarAviso, other.ambarAviso, t)!,
      sobreAmbarAviso: Color.lerp(sobreAmbarAviso, other.sobreAmbarAviso, t)!,
      grisAyuda: Color.lerp(grisAyuda, other.grisAyuda, t)!,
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
