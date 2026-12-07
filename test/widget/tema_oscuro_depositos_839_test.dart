// «Registrar depósito» y la foto del ticket en modo oscuro (#839, vistas 33 D y 38 A): cada estado se
// monta en claro (captura, se ve como antes) y en oscuro (captura + ningún color claro fijo + AA).
import 'package:flutter/material.dart';

import '../helpers/qa_vista33_deposito_443_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

void main() {
  usarFuentesReales443 = false;

  probarClaroYOscuro839('depositos', [
    for (final e in Estado443.values)
      Pantalla839('33D_${e.name}', (tester) async {
        final arnes = await llegarA443(tester, e, tamano: const Size(390, 844));
        return () => soltar443(tester, arnes);
      }),
  ]);
}
