// La cámara y la galería del recorrido de iOS (#824, P1 de #815). Solo se compila con
// `integration_test/recorrido_ios.dart` (y con el arnés de Linux): el build de tienda sigue con
// `CapturadorImagePicker`.
//
// El selector de fotos del sistema corre en otro proceso y el robot no lo opera, así que el recorrido no podía
// pasar de «Sacar foto» / «Elegir de la galería». Este capturador contesta en el acto con una imagen de la app (el
// logo de `assets/marca/`, que viaja en el .app): con eso se fotografían la vista previa («¿Se lee bien el
// ticket?»), «Subiendo» y el ticket con datos de `ticket_de_tarjeta_page` y `registrar_deposito_page`. La
// compresión, la copia local y el registro son los de la app (en iOS, `flutter_image_compress` de verdad).
import 'dart:typed_data';

import 'package:colportores_mobile/features/tickets/domain/services/captura_de_foto.dart';
import 'package:flutter/services.dart' show rootBundle;

/// El asset que hace de foto del ticket.
const imagenDelRecorrido = 'assets/marca/logo-claro.png';

/// De dónde sale la imagen que contesta el capturador.
typedef LectorDeLaImagen = Future<Uint8List> Function();

Future<Uint8List> _leerDelAppBundle() async {
  final datos = await rootBundle.load(imagenDelRecorrido);
  return datos.buffer.asUint8List(datos.offsetInBytes, datos.lengthInBytes);
}

/// [CapturadorDeFoto] del recorrido: la cámara y la galería devuelven la misma imagen de la app, siempre con
/// permiso. Nunca lanza (como pide la interfaz): si no puede leer la imagen contesta [CapturaFallida].
final class CapturadorDelRecorrido implements CapturadorDeFoto {
  /// [leer]: de dónde sale la imagen. Por defecto, el asset del .app; el arnés de Linux pasa una lectura
  /// síncrona del archivo (el reloj falso de `flutter_test` no deja terminar la lectura de un asset).
  CapturadorDelRecorrido({LectorDeLaImagen? leer}) : _leer = leer ?? _leerDelAppBundle;

  final LectorDeLaImagen _leer;

  /// Cuántas veces se abrió la cámara.
  var vecesCamara = 0;

  /// Cuántas veces se abrió la galería.
  var vecesGaleria = 0;

  Future<ResultadoDeCaptura> _imagen() async {
    try {
      return FotoCapturada(await _leer());
    } on Object {
      return const CapturaFallida();
    }
  }

  @override
  Future<ResultadoDeCaptura> sacarFoto() {
    vecesCamara++;
    return _imagen();
  }

  @override
  Future<ResultadoDeCaptura> elegirDeLaGaleria() {
    vecesGaleria++;
    return _imagen();
  }

  /// No hay permiso que activar: la cámara de este capturador siempre contesta.
  @override
  Future<void> abrirLosAjustes() async {}
}
