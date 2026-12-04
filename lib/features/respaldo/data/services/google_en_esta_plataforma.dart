import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../../core/config/config_google.dart';
import '../../../../core/dispositivo/seguridad_dispositivo_canal.dart';
import 'servicio_google.dart';
import 'servicio_google_sign_in.dart';

/// Si este build puede abrir la pantalla de Google (el respaldo en Drive, HU-SYNC-004) sin romperse.
///
/// En Android alcanza con los identificadores de la compilación ([ConfigGoogle.configurada]). En iOS
/// además hace falta que el ID de cliente de iOS y su «esquema URL invertido» estén en el build
/// (`docs/ios-deploy.md`): si falta cualquiera de los dos, el SDK de Google lanza una excepción
/// nativa al conectar, que cierra la app y que Dart no puede atrapar (#780). Por eso se pregunta
/// antes, por el canal propio (`googleConfigurado` en `AppDelegate.swift`), y sin eso la app usa
/// [ServicioGoogleSinConfigurar]: «Conectar» termina en «No pudimos conectar tu Drive», como en
/// cualquier build sin Google.
final class GoogleEnEstaPlataforma {
  GoogleEnEstaPlataforma({
    MethodChannel? canal,
    TargetPlatform? plataforma,
    bool? configurada,
    String? clienteIos,
    this.tiempoMaximo = const Duration(seconds: 5),
  }) : _canal = canal ?? const MethodChannel(SeguridadDispositivoCanal.nombre),
       _plataforma = plataforma ?? defaultTargetPlatform,
       _configurada = configurada ?? ConfigGoogle.configurada,
       _clienteIos = clienteIos ?? ConfigGoogle.iosClientId;

  /// Cuánto se espera la respuesta de la plataforma antes de dar a Google por no disponible.
  final Duration tiempoMaximo;

  final MethodChannel _canal;
  final TargetPlatform _plataforma;
  final bool _configurada;
  final String _clienteIos;

  /// `true` si se puede usar Google en este build. Ante la duda (la plataforma no contesta, o
  /// contesta otra cosa) es `false`: no conectar es un aviso; una excepción nativa es la app cerrada.
  Future<bool> disponible() async {
    if (!_configurada) return false;
    if (_plataforma != TargetPlatform.iOS) return true;
    try {
      final listo = await _canal
          .invokeMethod<bool>('googleConfigurado', {'clienteIos': _clienteIos})
          .timeout(tiempoMaximo);
      return listo ?? false;
    } on Exception {
      // `PlatformException`, `MissingPluginException` o `TimeoutException`.
      return false;
    }
  }

  /// El servicio de Google que le toca a este build: el real o el que no conecta.
  Future<ServicioGoogle> servicio() async =>
      await disponible() ? ServicioGoogleSignIn() : const ServicioGoogleSinConfigurar();
}
