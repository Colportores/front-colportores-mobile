import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Dice cuánto mide de alto su hijo, cada vez que cambia (#789). No cambia el dibujo ni el tamaño
/// del hijo.
///
/// Sirve para que una pantalla le diga al mapa cuánto tapa lo que puso encima y de alto variable
/// (un aviso que crece con el texto grande), así el aviso del mapa se acomoda en lo que sobra. El
/// valor llega al terminar el cuadro: avisar en medio del layout pediría armar otro widget en pleno
/// armado.
class MedirAlto extends SingleChildRenderObjectWidget {
  const MedirAlto({super.key, required this.alMedir, super.child});

  /// El alto nuevo del hijo, en dp. `0` si el hijo no ocupa lugar.
  final ValueChanged<double> alMedir;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMedirAlto(alMedir);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) {
    (renderObject as _RenderMedirAlto).alMedir = alMedir;
  }
}

class _RenderMedirAlto extends RenderProxyBox {
  _RenderMedirAlto(this.alMedir);

  ValueChanged<double> alMedir;
  double? _ultimo;

  @override
  void performLayout() {
    super.performLayout();
    final alto = size.height;
    if (alto == _ultimo) return;
    _ultimo = alto;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached && _ultimo == alto) alMedir(alto);
    });
  }
}
