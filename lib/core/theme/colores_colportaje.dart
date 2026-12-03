import 'package:flutter/material.dart';

/// Tokens de color del diseño "Login Colportor" (paleta 1b "Crema sobria", #121, y su versión oscura,
/// #829) que [ColorScheme] no cubre.
///
/// El resto de la paleta (navy, navyHover, tinta, crema, superficie, texto secundario) sí tiene
/// lugar natural en [ColorScheme] (`primary`, `secondary`, `surface`, `onSurface`,
/// `surfaceContainerHighest`, `onSurfaceVariant`) y se define ahí, en `tema_colportaje.dart`.
@immutable
class ColoresColportaje extends ThemeExtension<ColoresColportaje> {
  const ColoresColportaje({
    required this.gris,
    required this.placeholder,
    required this.borde,
    required this.bordeInput,
    required this.rellenoSuave,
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
  );

  @override
  ColoresColportaje copyWith({
    Color? gris,
    Color? placeholder,
    Color? borde,
    Color? bordeInput,
    Color? rellenoSuave,
  }) {
    return ColoresColportaje(
      gris: gris ?? this.gris,
      placeholder: placeholder ?? this.placeholder,
      borde: borde ?? this.borde,
      bordeInput: bordeInput ?? this.bordeInput,
      rellenoSuave: rellenoSuave ?? this.rellenoSuave,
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
    );
  }
}
