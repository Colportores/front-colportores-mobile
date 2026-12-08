// La hoja «¿Cerrar sesión?» en modo oscuro (#839): cada estado (fotos sin subir, operaciones sin
// subir, cerrando, error al cerrar, cuenta activa) en claro (captura) y en oscuro (captura + ningún
// color claro fijo + contraste AA).
import 'package:flutter/material.dart';

import '../helpers/qa_cerrar_sesion_828_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

void main() {
  usarFuentesReales408 = false;

  probarClaroYOscuro839('cerrar_sesion', [
    for (final e in Estado828.values)
      Pantalla839('cerrar_sesion_${e.name}', (tester) async {
        final hoja = await llegarA828(tester, e, tamano: const Size(390, 844));
        return () => liberar828(tester, hoja);
      }),
  ]);
}
