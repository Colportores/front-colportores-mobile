// Transferencias de materiales en modo oscuro (#838, vista 40): pedir, lista y detalle dibujan sus
// tarjetas, bordes, chips y avisos con los tokens del tema, no con la paleta clara. Se recorren los 20
// estados del canvas (40A·01 a 40A·09 y 40B·01 a 40B·11).

import '../helpers/qa_vista40_512_arnes.dart';
import '../helpers/tema_oscuro_838_arnes.dart';

void main() {
  for (final estado in estados512) {
    probarClaroYOscuro838(
      'transferencias ${estado.id} ${estado.rotulo}',
      (t) => estado.armar(t, telefono838, 1),
    );
  }
}
