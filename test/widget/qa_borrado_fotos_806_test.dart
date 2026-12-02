// QA del seguimiento #806 en las pantallas que ya existían (HU-AUTH-010, HU-AUTH-006 y HU-AUTH-013):
// el aviso de fotos de tickets sin subir en «Borrar datos locales» y en la hoja «Cerrar sesión», la
// cuenta suspendida con pendientes y «Ir al estado de sincronización». Cada estado en 360×640 y
// 412×915 a 1,0× y 2,0×, con las guías de toque y de etiqueta. Capturas: `QA_CAPTURAS=true`.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/sincronizacion/presentation/providers/sincronizacion_providers.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/qa_eliminar_cuenta_791_arnes.dart';
import '../helpers/qa_terminar_el_borrado_806_arnes.dart' show capturar806, chico806, grande806;
import '../helpers/sincronizacion_falsos.dart';

const _verHallazgos = bool.fromEnvironment('QA_HALLAZGOS');

enum _Est {
  borrarConFotos,
  borrarConOperacionesYMuchasFotos,
  borrarSinFotos,
  cerrarSesionConFotos,
  eliminarSuspendidaConFotos,
  eliminarConRechazadas,
  borrarConRechazadas,
}

Mundo791 _mundo({int pendientes = 0, int fotos = 0, EstadoCuenta cuenta = EstadoCuenta.activa}) {
  final m = Mundo791(cuenta: cuenta);
  m.datos.respuestas
    ..clear()
    ..add(Right(resumen791(pendientes: pendientes, fotos: fotos)));
  return m;
}

Future<Mundo791> _llegar(WidgetTester tester, _Est e, Size tamano, double escala) async {
  final m = switch (e) {
    _Est.borrarConFotos => _mundo(fotos: 2),
    _Est.borrarConOperacionesYMuchasFotos => _mundo(pendientes: 3, fotos: 4500),
    _Est.borrarSinFotos => _mundo(),
    _Est.cerrarSesionConFotos => _mundo(fotos: 3),
    _Est.eliminarSuspendidaConFotos => _mundo(fotos: 2, cuenta: EstadoCuenta.suspendida),
    _Est.eliminarConRechazadas || _Est.borrarConRechazadas => _mundo(pendientes: 2),
  };
  final conRechazadas = e == _Est.eliminarConRechazadas || e == _Est.borrarConRechazadas;
  final telefono = TelefonoSync();
  await montar791(
    tester,
    m,
    tamano: tamano,
    escala: escala,
    extra: conRechazadas
        ? [
            servicioSincronizacionProvider.overrideWithValue(telefono.servicio),
            ...telefono.overridesSinConexion,
          ]
        : const [],
  );
  switch (e) {
    case _Est.borrarConFotos || _Est.borrarConOperacionesYMuchasFotos || _Est.borrarSinFotos:
      await tocar791(tester, k791('configuracion_borrar_datos'));
      await marcarCasillas791(tester);
    case _Est.cerrarSesionConFotos:
      await tocar791(tester, k791('configuracion_cerrar_sesion'));
    case _Est.eliminarSuspendidaConFotos:
      await abrir791(tester, m);
      await marcarCasillas791(tester);
    case _Est.eliminarConRechazadas:
      await abrir791(tester, m);
      await tocar791(tester, k791('borrar_datos_sincronizar'));
    case _Est.borrarConRechazadas:
      await tocar791(tester, k791('configuracion_borrar_datos'));
      await tocar791(tester, k791('borrar_datos_sincronizar'));
  }
  return m;
}

void main() {
  group('cada estado cabe en pantalla (360×640 y 412×915, 1,0× y 2,0×)', () {
    for (final e in _Est.values) {
      for (final tamano in [chico806, grande806]) {
        for (final escala in [1.0, 2.0]) {
          testWidgets('${e.name} a ${sufijo791(tamano, escala)}', (tester) async {
            await _llegar(tester, e, tamano, escala);

            sinFallos791(tester);
            sinTextoCortado791(tester);
            sinPalabrasPartidas791(tester);
            await capturar806(tester, 'fotos_${e.name}_${sufijo791(tamano, escala)}');
          });
        }
      }
    }
  });

  group('guías de accesibilidad (toque, etiqueta e iOS)', () {
    for (final e in _Est.values) {
      for (final tamano in [chico806, grande806]) {
        testWidgets('${e.name} a ${sufijo791(tamano, 1)}', (tester) async {
          final handle = tester.ensureSemantics();
          await _llegar(tester, e, tamano, 1);

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          handle.dispose();
        });
      }
    }
  });
  group('hoja «Cerrar sesión»: el recuento que falla', () {
    // skip: QA #806 — «Reintentar» con el recuento fallido pone las fotos en 0: `_contarSinSubir`
    // devuelve `(operaciones: null, fotos: 0)` y la hoja las pisa; las 3 fotos que ya se conocían
    // dejan de frenar el cierre. Arreglo: con `operaciones == null` conservar el `_fotos` anterior.
    testWidgets('dado que se sabían 3 fotos sin subir, cuando el recuento falla, siguen frenando', (
      tester,
    ) async {
      final m = _mundo(fotos: 3);
      await montar791(tester, m, tamano: chico806, escala: 1);
      await tocar791(tester, k791('configuracion_cerrar_sesion'));
      expect(k791('configuracion_aviso_fotos'), findsOneWidget);

      m.datos.respuestas
        ..clear()
        ..add(const Left(FailureDatosLocalesIlegibles()));
      await tocar791(tester, k791('configuracion_reintentar_conteo'));

      expect(k791('configuracion_aviso_fotos'), findsOneWidget);
    }, skip: !_verHallazgos);
  });
}
