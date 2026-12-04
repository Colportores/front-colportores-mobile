// Sincronización y respaldo en modo oscuro (#839, vista 25): cada estado del canvas se monta en claro
// (captura, se ve como antes) y en oscuro (captura + ningún color claro fijo + contraste AA).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_vista25_174_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

void main() {
  probarClaroYOscuro839('sincronizacion', [
    for (final e in Estado25.values)
      Pantalla839(
        '25_${e.name}',
        (tester) async {
          await llegar25(tester, e);
          return null;
        },
        // El aviso «Listo» es de color inverso al tema (oscuro en el claro, crema en el oscuro): su
        // tilde es el verde del tema claro a propósito, y sale o no según el momento en que se mida.
        salvo: e == Estado25.a04Actualizado ? find.byType(SnackBar) : null,
      ),
  ]);
}
