// Las medidas del aviso «Modo oscuro en desarrollo» (#829) con la letra real de la app: en su propio
// archivo porque cargar las fuentes reales las deja cargadas para todo el archivo.
import 'package:colportores_mobile/core/theme/aviso_modo_oscuro.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/qa_vista33_deuda_441_arnes.dart' show cargarFuentesReales;

Widget _app({double escala = 1}) => MaterialApp(
  theme: temaClaro(),
  darkTheme: temaOscuro(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
    child: AvisoModoOscuroHost(child: child!),
  ),
  home: const Scaffold(body: Center(child: Text('el trabajo de la persona'))),
);

void main() {
  for (final (ancho, alto, escala) in [
    (320.0, 640.0, 1.0),
    (320.0, 640.0, 2.0),
    (390.0, 844.0, 2.0),
  ]) {
    testWidgets(
      'dado ${ancho.toInt()}x${alto.toInt()} con texto al ${(escala * 100).toInt()} %, cuando se ve el aviso, '
      'entonces ocupa menos de la mitad y el trabajo queda a la vista',
      (tester) async {
        await cargarFuentesReales(tester);
        tester.view.physicalSize = Size(ancho, alto);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        await tester.pumpWidget(_app(escala: escala));
        expect(tester.takeException(), isNull);
        final aviso = tester.getRect(find.byKey(const Key('aviso_modo_oscuro')));
        expect(aviso.height, lessThan(alto / 2));
        expect(aviso.width, ancho);
        expect(find.text('el trabajo de la persona'), findsOneWidget);
        expect(
          tester.getRect(find.text('el trabajo de la persona')).top,
          greaterThanOrEqualTo(aviso.bottom),
        );
      },
    );
  }
}
