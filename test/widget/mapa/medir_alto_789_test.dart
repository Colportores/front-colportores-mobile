// `MedirAlto` (#789): dice cuánto mide de alto su hijo, al terminar el cuadro, cada vez que cambia.
import 'package:colportores_mobile/features/mapa/presentation/widgets/medir_alto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(ValueNotifier<double> alto, void Function(double) alMedir) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: ValueListenableBuilder<double>(
        valueListenable: alto,
        builder: (context, valor, _) => MedirAlto(
          alMedir: alMedir,
          child: SizedBox(width: 40, height: valor),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('avisa el alto del hijo y cada cambio, una sola vez por alto', (tester) async {
    final alto = ValueNotifier<double>(50);
    addTearDown(alto.dispose);
    final medidas = <double>[];
    await tester.pumpWidget(_app(alto, medidas.add));
    await tester.pump();
    expect(medidas, [50]);

    // Otro cuadro con el mismo alto no avisa de nuevo.
    await tester.pump();
    expect(medidas, [50]);

    alto.value = 80;
    await tester.pump();
    await tester.pump();
    expect(medidas, [50, 80]);

    // Sin hijo que ocupe lugar, avisa 0.
    alto.value = 0;
    await tester.pump();
    await tester.pump();
    expect(medidas, [50, 80, 0]);
  });

  testWidgets('sacarlo del árbol no avisa de más ni lanza', (tester) async {
    final alto = ValueNotifier<double>(50);
    addTearDown(alto.dispose);
    final medidas = <double>[];
    await tester.pumpWidget(_app(alto, medidas.add));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(medidas, [50]);
    expect(tester.takeException(), isNull);
  });
}
