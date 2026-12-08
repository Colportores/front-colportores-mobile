// Contraste de las pantallas de #806 (`textContrastGuideline`). Va aparte: con las fuentes reales la
// guía da falsos negativos, así que acá se usa la fuente de prueba de Flutter.
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_terminar_el_borrado_806_arnes.dart';

void main() {
  setUpAll(() => usarFuentesReales408 = false);
  tearDownAll(() => usarFuentesReales408 = true);

  for (final e in Est806.values) {
    testWidgets('el texto de «${e.name}» tiene contraste suficiente', (tester) async {
      final handle = tester.ensureSemantics();
      final m = await llegarA806(tester, e);

      await expectLater(tester, meetsGuideline(textContrastGuideline));

      await liberar806(tester, m);
      handle.dispose();
    });
  }

  test('la marca sin Drive tampoco lleva datos personales', () {
    expect(const BorradoPorTerminar(incluirBackupDrive: false).toString(), isNot(contains('@')));
  });
}
