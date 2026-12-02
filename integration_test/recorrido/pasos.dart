// El vocabulario del recorrido de iOS (#789, #801, #815): los pasos de una visita y lo que el robot le
// ofrece a los pasos que hacen algo propio ([Fn]). Solo se compila con `integration_test/recorrido_ios.dart`
// (el build de tienda arranca `lib/main.dart`).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Un paso de una visita.
sealed class Paso {
  const Paso();
}

/// Toca el widget con esa clave exacta. [navega]: el toque tiene que abrir una pantalla (`MaterialPageRoute`:
/// el contador del observador de navegación sube); `false` para los que abren una hoja o un diálogo o
/// cambian algo en la misma pantalla. [ultimo]: si la clave está en varias pantallas apiladas (las rutas de
/// abajo siguen en el árbol), toca la de más arriba (la última en el árbol) y no la primera.
final class K extends Paso {
  const K(this.clave, {this.navega = true, this.ultimo = false});
  final String clave;
  final bool navega;
  final bool ultimo;
}

/// Toca el primer `Text` que dice exactamente [texto] (la última coincidencia: la pantalla de más arriba).
final class T extends Paso {
  const T(this.texto, {this.navega = false});
  final String texto;
  final bool navega;
}

/// Toca el botón con ese `tooltip` (los `IconButton` sin clave: «Uno más de …»).
final class Tip extends Paso {
  const Tip(this.mensaje, {this.navega = false});
  final String mensaje;
  final bool navega;
}

/// Escribe [texto] en el campo con esa clave (por el mismo camino que el teclado).
final class W extends Paso {
  const W(this.clave, this.texto);
  final String clave;
  final String texto;
}

/// Saca una captura con ese nombre.
final class C extends Paso {
  const C(this.nombre);
  final String nombre;
}

/// El atrás del sistema, una pantalla.
final class Atras extends Paso {
  const Atras();
}

/// Espera (hasta [tope]) a que haya un widget con esa clave.
final class Espera extends Paso {
  const Espera(this.clave, {this.tope = const Duration(seconds: 30)});
  final String clave;
  final Duration tope;
}

/// Una pausa fija.
final class Pausa extends Paso {
  const Pausa(this.duracion);
  final Duration duracion;
}

/// Un paso con código propio (empujar una pantalla directo, mover el estado de un fake, sembrar algo):
/// [nombre] es lo que se ve en `omitidas` si falla.
final class Fn extends Paso {
  const Fn(this.nombre, this.accion);
  final String nombre;
  final Future<void> Function(ManosDelRobot robot) accion;
}

/// Una visita: se pasa a [pestana] (de las de `PestanaInicio`; `null` si no hay sesión o no hace falta) y se
/// hacen los pasos; al terminar se vuelve a Inicio (o al inicio de sesión), pase lo que pase.
final class Visita {
  const Visita(this.nombre, this.pestana, this.pasos);
  final String nombre;
  final String? pestana;
  final List<Paso> pasos;
}

/// Lo que el robot le deja usar a un [Fn].
abstract interface class ManosDelRobot {
  /// El contenedor de Riverpod de la app real (`ProviderScope.containerOf`).
  ProviderContainer get contenedor;

  /// El navegador de la app.
  NavigatorState get navegador;

  Future<void> pausa(Duration duracion);

  Future<void> esperar(
    bool Function() condicion,
    String que, {
    Duration tope = const Duration(seconds: 90),
  });

  /// ¿Hay un widget con esa clave en el árbol?
  bool hayClave(String clave);

  /// ¿Hay un `Text` que dice exactamente [texto]?
  bool hayTexto(String texto);

  Future<void> tocarClave(String clave, {bool ultimo = false});

  Future<void> tocarTexto(String texto);

  Future<void> tocarTooltip(String mensaje);

  Future<void> escribir(String clave, String texto);

  Future<void> capturar(String nombre);

  /// Empuja [ruta] sobre lo que haya y espera a que se apile. Se vuelve con `popUntil(isFirst)`.
  Future<void> empujar(Route<void> ruta);

  /// Cierra todo lo que esté encima de Inicio y espera a verlo.
  Future<void> volverAInicio();
}
