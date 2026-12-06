// El respaldo en Google Drive en modo oscuro (#839): la fila y las hojas de Configuración (vista 16D),
// «otra cuenta» y la franja de Hoy (16E y 16F), «Recuperar mi respaldo» (16G) y el asistente de
// recuperación (vista 34). Cada estado se monta en claro (captura) y en oscuro (captura + ningún color
// claro fijo + contraste AA).
import 'package:flutter/material.dart';

import '../helpers/qa_drive_184_arnes.dart';
import '../helpers/qa_recuperacion_175_arnes.dart';
import '../helpers/qa_recuperacion_610_arnes.dart';
import '../helpers/qa_vista16_550_arnes.dart';
import '../helpers/qa_vista16g_691_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

void main() {
  usarFuentesReales408 = false;
  const tamano = Size(390, 844);

  probarClaroYOscuro839('respaldo', [
    for (final e in Estado184.values)
      Pantalla839('16D_${e.name}', (tester) async {
        await montar184(tester, e, tamano: tamano);
        return null;
      }),
    for (final e in Estado550.values)
      Pantalla839('16EF_${e.name}', (tester) async {
        await armarEstado550(tester, e);
        return null;
      }),
    for (final e in Estado16G.values)
      Pantalla839('16G_${e.name}', (tester) async {
        final arnes = ArnesRecuperacion();
        await abrirApp(tester, arnes, fuentesReales: false);
        await armarEstado(tester, arnes, e);
        await tester.pump(const Duration(milliseconds: 400));
        return null;
      }),
    for (final e in Estado175.values)
      Pantalla839('34_${e.name}', (tester) async {
        await llegarA175(tester, e, tamano: tamano);
        return null;
      }),
    for (final e in Estado610.values)
      Pantalla839('34_${e.name}', (tester) async {
        await llegarA610(tester, e, tamano: tamano);
        return null;
      }),
  ]);
}
