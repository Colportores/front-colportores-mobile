import 'package:flutter/material.dart';

import 'colores_colportaje.dart';

/// El tema del diseño "Login Colportor": paleta 1b "Crema sobria" (#121, decisión de Cristian), que es
/// el tema claro. Desde el 03/12 (#829) la app también tiene tema oscuro ([temaOscuro]), que se aplica
/// solo cuando el teléfono está en modo oscuro (`MaterialApp.themeMode` = sistema, sin interruptor).
/// Sobre el fondo «Texto» `#0E1A2B` de la marca, con el crema `#FAFAF7` como texto; no hay canvas:
/// lo diseñó el carril, sin revisión de Cristian (precedente del 10/11). Todavía no cubre toda la app
/// (ver el aviso «Modo oscuro en desarrollo»).
///
/// Ninguna pantalla debería tener un `Color(0x...)` propio: todo sale de `Theme.of(context)`.

const _navy = Color(0xFF002856);
const _navyHover = Color(0xFF13407A);
const _tinta = Color(0xFF0E1A2B);
const _textoSecundario = Color(0xFF2A3A52);
const _crema = Color(0xFFFAFAF7);
const _superficie = Color(0xFFFFFFFF);

ThemeData temaClaro() {
  const colores = ColoresColportaje.unica;
  final colorScheme = ColorScheme.light(
    primary: _navy,
    onPrimary: Colors.white,
    secondary: _navyHover,
    onSecondary: Colors.white,
    surface: _crema,
    onSurface: _tinta,
    surfaceContainerHighest: _superficie,
    onSurfaceVariant: _textoSecundario,
    outline: colores.bordeInput,
  );
  return _construir(colorScheme, colores);
}

// La paleta oscura. El fondo es el «Texto» de la marca, el mismo de la pantalla de arranque nativa
// (`flutter_native_splash.yaml`, `color_dark`), así entre una y otra no hay salto. El primario pasa a un
// azul claro (el navy sobre el fondo oscuro no se ve) y el oro del manual de marca queda para los
// avisos. Todos los pares texto/fondo y de elementos de interfaz cumplen WCAG AA (lo prueba
// `test/unit/core/theme/tema_oscuro_829_test.dart`).
const _fondoOscuro = Color(0xFF0E1A2B);
const _superficieOscura = Color(0xFF17263B);
const _textoOscuro = Color(0xFFFAFAF7);
const _textoSecundarioOscuro = Color(0xFFC4CFE0);
const _primarioOscuro = Color(0xFF8FB4EA);
const _secundarioOscuro = Color(0xFFB5CDF2);
const _errorOscuro = Color(0xFFFF9E97);

/// El tema oscuro: el mismo en componentes que [temaClaro], con la paleta oscura. Se aplica solo
/// cuando el teléfono está en modo oscuro (`MaterialApp.darkTheme`).
ThemeData temaOscuro() {
  const colores = ColoresColportaje.oscura;
  final colorScheme = ColorScheme.dark(
    primary: _primarioOscuro,
    onPrimary: _fondoOscuro,
    secondary: _secundarioOscuro,
    onSecondary: _fondoOscuro,
    surface: _fondoOscuro,
    onSurface: _textoOscuro,
    surfaceContainerHighest: _superficieOscura,
    onSurfaceVariant: _textoSecundarioOscuro,
    outline: colores.bordeInput,
    error: _errorOscuro,
    onError: _fondoOscuro,
  );
  return _construir(colorScheme, colores);
}

/// Los componentes, iguales en las dos paletas: solo cambian los colores que entran.
ThemeData _construir(ColorScheme colorScheme, ColoresColportaje colores) {
  final oscuro = colorScheme.brightness == Brightness.dark;
  final textTheme = _textTheme(colorScheme.onSurface);

  return ThemeData(
    useMaterial3: true,
    brightness: colorScheme.brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    fontFamily: 'Inter',
    textTheme: textTheme,
    dividerTheme: DividerThemeData(color: colores.borde, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      // No `colores.placeholder` acá: a 2,5:1 contra el fondo no llega al 4,5:1 que pide WCAG para
      // texto chico y el hint queda visible en cualquier campo vacío (#121).
      hintStyle: textTheme.bodyLarge?.copyWith(color: colores.gris),
      errorStyle: TextStyle(color: colorScheme.error, fontSize: 12),
      border: UnderlineInputBorder(borderSide: BorderSide(color: colores.bordeInput, width: 1.5)),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: colores.bordeInput, width: 1.5),
      ),
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
      errorBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: colorScheme.error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        disabledBackgroundColor: colorScheme.primary.withValues(alpha: .5),
        // Sobre el primario claro del tema oscuro, el `onSurface` al 38 % de Material (claro) no se
        // lee: el texto apagado sigue siendo el oscuro de `onPrimary`.
        disabledForegroundColor: oscuro ? colorScheme.onPrimary.withValues(alpha: .7) : null,
        shape: const StadiumBorder(),
        // El relleno horizontal de Material (24): con la etiqueta en dos renglones (texto al 200 %)
        // la primera letra de cada renglón no cae sobre la curva de la píldora.
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 17),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: colorScheme.surfaceContainerHighest,
        foregroundColor: colorScheme.onSurfaceVariant,
        side: BorderSide(color: colores.borde, width: 1.5),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(vertical: 14),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      // Relleno solo con la casilla marcada: sin marcar es caja vacía con borde (canvas A04).
      fillColor: WidgetStateProperty.resolveWith(
        (estados) =>
            estados.contains(WidgetState.selected) ? colorScheme.primary : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(colorScheme.onPrimary),
      // Sin marcar el borde es lo único que se ve de la casilla: `gris` (5,19:1 contra el crema; el
      // `bordeInput` daba 1,4:1) para cumplir WCAG 1.4.11. Marcada, el borde sigue del color del
      // relleno (lo mismo que dibuja Flutter si `side` no depende del estado).
      side: WidgetStateBorderSide.resolveWith(
        (estados) => BorderSide(
          color: estados.contains(WidgetState.selected) ? colorScheme.primary : colores.gris,
          width: 1.5,
        ),
      ),
    ),
    // Interruptor apagado: el borde y el pulgar por defecto salen de `outline` (`bordeInput`, 1,46:1
    // contra la hoja blanca). Van en el `gris` de la paleta (~5,4:1) para cumplir WCAG 1.4.11
    // (decisión del 17/11, P2 del QA de #715). Encendido y deshabilitado, lo de Material.
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((e) => _delApagado(e, colores)),
      trackOutlineColor: WidgetStateProperty.resolveWith((e) => _delApagado(e, colores)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    extensions: [colores],
  );
}

/// El borde y el pulgar del interruptor apagado y habilitado: el `gris` de la paleta (`#5B6B82`,
/// ~5,4:1 contra el blanco y el crema). Encendido o deshabilitado, `null` (lo de Material).
Color? _delApagado(Set<WidgetState> estados, ColoresColportaje colores) =>
    estados.contains(WidgetState.selected) || estados.contains(WidgetState.disabled)
    ? null
    : colores.gris;

TextTheme _textTheme(Color colorTexto) {
  return TextTheme(
    // Kicker: "COLPORTAJE · URUGUAY".
    labelSmall: TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: 10,
      letterSpacing: 2.0,
      fontWeight: FontWeight.w600,
      color: colorTexto,
    ),
    // Título: "Iniciá tu jornada". Serif 600 (#121): Source Serif 4.
    headlineMedium: TextStyle(
      fontFamily: 'SourceSerif4',
      fontSize: 30,
      fontWeight: FontWeight.w600,
      height: 1.15,
      color: colorTexto,
    ),
    // Label de campo en mayúsculas: "CORREO".
    labelMedium: TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: 10.5,
      letterSpacing: 1.3,
      fontWeight: FontWeight.w600,
      color: colorTexto,
    ),
    // Texto de input.
    bodyLarge: TextStyle(fontFamily: 'Inter', fontSize: 15, color: colorTexto),
    // Pie, línea grande: "¿No tenés cuenta? Registrate".
    bodyMedium: TextStyle(fontFamily: 'Inter', fontSize: 13.5, color: colorTexto),
    // Pie, línea chica / divisor: "O CONTINUAR CON".
    bodySmall: TextStyle(fontFamily: 'Inter', fontSize: 11, color: colorTexto),
  );
}
