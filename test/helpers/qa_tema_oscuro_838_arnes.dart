// Lo que comparten los tests de QA del tema oscuro de #838: buscar en el árbol los rellenos claros grandes
// (una «isla» blanca sobre el fondo oscuro), que la lista de colores fijos del PR no ve si el color no es
// uno de los de la paleta clara.
import 'package:colportores_mobile/features/notificaciones/domain/entities/notificacion.dart';
import 'package:colportores_mobile/features/notificaciones/domain/entities/tipo_notificacion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'historial_notificaciones_falsos.dart' show aviso;
import 'tema_oscuro_837_arnes.dart' show function;

double _luminancia(Color c) => c.computeLuminance();

/// Lo que pinta Material con su propia paleta: el toast (`SnackBar`; su fondo claro en oscuro es la
/// pendiente P1 del PR, mapa §2) y el selector de hora del sistema.
final _deMaterial = find.byWidgetPredicate((w) => w is SnackBar || w is TimePickerDialog);

/// Los rellenos opacos y claros de 40 dp o más que se dibujan en oscuro: una tarjeta o un aviso con la
/// paleta clara sobre el fondo oscuro. Lo de [salvo], el toast, el selector de hora y sus hijos no se
/// mira.
List<String> islasClaras(WidgetTester tester, {Finder? salvo}) {
  final afuera = <Element>{};
  for (final f in [?salvo, _deMaterial]) {
    for (final e in f.evaluate()) {
      afuera.add(e);
      e.visitChildElements(function(afuera));
    }
  }
  final halladas = <String>[];
  for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
    if (afuera.contains(e)) continue;
    final w = e.widget;
    Color? relleno;
    if (w is DecoratedBox && w.decoration is BoxDecoration) {
      relleno = (w.decoration as BoxDecoration).color;
    } else if (w is ColoredBox) {
      relleno = w.color;
    } else if (w is Material && w.type != MaterialType.transparency) {
      relleno = w.color;
    }
    if (relleno == null || relleno.a < 0.99) continue;
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.hasSize) continue;
    if (ro.size.width < 40 || ro.size.height < 40) continue;
    if (_luminancia(relleno) > 0.5) {
      halladas.add(
        '#${relleno.toARGB32().toRadixString(16)} ${ro.size} EN ${e.debugGetCreatorChain(5)}',
      );
    }
  }
  return halladas;
}

/// Siete avisos de cuatro tipos (dos tickets validados, un pedido, tres recordatorios y una cuota): los
/// del filtro por tipo del centro (24D).
List<Notificacion> avisosDelFiltro() => [
  aviso('r1', hace: const Duration(minutes: 20), titulo: 'Cobranza a las 16:30'),
  aviso(
    't1',
    tipo: TipoNotificacion.ticketValidado,
    hace: const Duration(hours: 2),
    titulo: 'Tu ticket fue validado',
    detalle: 'Depósito del 20/10 · \$ 4.800',
    conDestino: false,
  ),
  aviso(
    'p1',
    tipo: TipoNotificacion.pedidoAutorizado,
    hace: const Duration(hours: 3),
    titulo: 'Pedido autorizado',
    detalle: '12 libros · retiro en la oficina',
    leida: true,
    conDestino: false,
  ),
  aviso('r2', hace: const Duration(hours: 5), titulo: 'Cobranza a las 11:00', leida: true),
  aviso(
    't2',
    tipo: TipoNotificacion.ticketValidado,
    hace: const Duration(days: 3),
    titulo: 'Tu ticket fue validado',
    detalle: 'Depósito del 14/10 · \$ 6.200',
    leida: true,
    conDestino: false,
  ),
  aviso(
    'c1',
    tipo: TipoNotificacion.cuotaPendiente,
    hace: const Duration(days: 4),
    titulo: 'Cuota pendiente hace 3 días',
    detalle: 'Grecia 3310',
    conDestino: false,
  ),
  aviso('r3', hace: const Duration(days: 5), titulo: 'Cobranza a las 09:00', leida: true),
];
