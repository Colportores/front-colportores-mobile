// Arnés del QA de «Corregir el monto o el medio de un cobro» (vista 30 C, HU-COB-006, #422 y #587, PR #844):
// lleva la pantalla a cada artboard del canvas (30C-01 a 30C-14) y a los estados que el canvas no dibuja,
// con cualquier tamaño y escala de texto. Las capturas solo se sacan con `--dart-define=QA_CAPTURAS=true` y
// van a `.dart_tool/qa_capturas` (fuera de git).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/detalle_del_cobro.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'agendar_visita_arnes.dart' show asentarAgendar;
import 'anular_cobro_arnes.dart';
import 'corregir_cobro_arnes.dart';
import 'qa_vista23_408_arnes.dart' show cargarFuentes408, conCapturas408;

export 'qa_vista23_408_arnes.dart' show conCapturas408, usarFuentesReales408;

const chico844 = Size(360, 640);
const grande844 = Size(412, 915);

String sufijo844(Size t, double e) => '${t.width.toInt()}x${t.height.toInt()}_x$e';

/// Cada estado al que se puede llegar: `cNN` son los artboards de la vista 30 C; el resto, los que el canvas no
/// dibuja.
enum Estado844 {
  c01Detalle('30C-01 Detalle'),
  c02SinCambios('30C-02 Sin cambios'),
  c03Monto('30C-03 Cambia el monto'),
  c04Mayor('30C-04 Mayor al saldo'),
  c05Tarjeta('30C-05 Cambia el medio'),
  c06Guardando('30C-06 Guardando'),
  c07Corregido('30C-07 Corregido'),
  c08SinConexion('30C-08 Sin conexion'),
  c09Rechazada('30C-09 No subio'),
  c10TicketValidado('30C-10 Ticket validado'),
  c11FueraDePlazo('30C-11 Pasaron las 72 h'),
  c12Error('30C-12 Error al guardar'),
  c13Cuotas('30C-13 Cobro que pago una cuota'),
  c14Cuando('30C-14 Cuando volves'),
  transferencia('Cambia a transferencia'),
  tarjetaCargada('Tarjeta ya cargada'),
  c13Vencida('Cuota que vuelve vencida'),
  c14Vencida('Cuando volves con vencida'),
  montoVacio('Monto vacio'),
  descartar('Descartar lo cambiado');

  const Estado844(this.rotulo);
  final String rotulo;

  String get archivo => rotulo.replaceAll(' ', '_');
}

class Llegada844 {
  Llegada844(this.arnes);
  final ArnesCorregir arnes;
}

/// Lleva la pantalla a [estado] y la deja asentada.
Future<Llegada844> llegarA844(
  WidgetTester tester,
  Estado844 estado,
  Size tamano,
  double escala,
) async {
  await cargarFuentes408(tester);
  final base = detalleDeEjemplo(
    cobrado: cobradoDelCanvas,
    medio: estado == Estado844.tarjetaCargada || estado == Estado844.c10TicketValidado
        ? MedioCobranza.tarjeta
        : MedioCobranza.efectivo,
    numeroAprobacion: estado == Estado844.tarjetaCargada ? '123456' : null,
  );
  final DetalleDelCobro detalle = estado == Estado844.c09Rechazada
      ? DetalleDelCobro(
          cobranza: base.cobranza,
          venta: base.venta,
          cliente: base.cliente,
          rechazoDeLaCorreccion: 'CB007',
        )
      : base;
  final a = await montarCorregir(
    tester,
    repo: AnulacionesEnMemoria(cobros: [detalle]),
    ahora: estado == Estado844.c11FueraDePlazo ? DateTime.utc(2026, 10, 27) : null,
    ticketValidado: estado == Estado844.c10TicketValidado,
    conexion: estado == Estado844.c08SinConexion ? TipoConexion.sinConexion : TipoConexion.wifi,
    escala: escala,
    tamano: tamano,
  );
  if (estado == Estado844.c12Error) a.corr.fallas.add(const FailureCobroNoCorregido());
  if (estado == Estado844.c06Guardando) a.corr.compuerta = Completer<void>();
  if (estado == Estado844.c13Cuotas || estado == Estado844.c14Cuando) {
    a.corr.cuotasQueQuedan = [cuotaParcial()];
  }
  if (estado == Estado844.c13Vencida || estado == Estado844.c14Vencida) {
    a.corr.cuotasQueQuedan = [cuotaParcial(fecha: DateTime(2026, 10, 20, 10))];
  }
  final noAbre =
      estado == Estado844.c01Detalle ||
      estado == Estado844.c09Rechazada ||
      estado == Estado844.c10TicketValidado ||
      estado == Estado844.c11FueraDePlazo;
  if (noAbre) {
    await asentarAgendar(tester, 3);
    return Llegada844(a);
  }
  await irACorregir(tester);
  switch (estado) {
    case Estado844.c02SinCambios || Estado844.c08SinConexion:
      break;
    case Estado844.c03Monto:
      await escribirMonto(tester, '1000');
    case Estado844.c04Mayor:
      await escribirMonto(tester, '2000');
    case Estado844.c05Tarjeta:
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
    case Estado844.transferencia:
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.transferencia));
    case Estado844.tarjetaCargada:
      await escribirMonto(tester, '1000');
    case Estado844.montoVacio:
      await escribirMonto(tester, '');
    case Estado844.descartar:
      await escribirMonto(tester, '1000');
      await tester.binding.handlePopRoute();
    case Estado844.c06Guardando:
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
      await escribirMonto(tester, '1000');
      await tester.tap(guardarCorreccion);
      await asentarAgendar(tester, 3);
    case Estado844.c07Corregido:
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);
    case Estado844.c12Error:
      await tocar(tester, medioDeLaCorreccion(MedioCobranza.tarjeta));
      await escribirMonto(tester, '1000');
      await tocar(tester, guardarCorreccion);
    case Estado844.c13Cuotas || Estado844.c13Vencida:
      await escribirMonto(tester, '400');
    case Estado844.c14Cuando || Estado844.c14Vencida:
      await escribirMonto(tester, '400');
      await tocar(tester, guardarCorreccion);
    case Estado844.c01Detalle ||
        Estado844.c09Rechazada ||
        Estado844.c10TicketValidado ||
        Estado844.c11FueraDePlazo:
      break;
  }
  await asentarAgendar(tester, 3);
  return Llegada844(a);
}

/// Suelta lo que dejó trabado el estado y deja correr los cuadros pendientes.
Future<void> liberar844(WidgetTester tester, Llegada844 l) async {
  final c = l.arnes.corr.compuerta;
  if (c != null && !c.isCompleted) c.complete();
  await asentarAgendar(tester, 14);
}

/// La pantalla completa como PNG, solo con `QA_CAPTURAS`.
Future<void> capturar844(WidgetTester tester, String nombre) async {
  if (!conCapturas408) return;
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size, pixelRatio: 2);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/844_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

/// Ningún texto de la pantalla se corta: ni por renglones de más ni con puntos suspensivos.
void sinTextoCortado844(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    if (e.findAncestorWidgetOfExactType<InputDecorator>() != null) continue;
    final p = e.renderObject! as RenderParagraph;
    expect(p.didExceedMaxLines, isFalse, reason: 'texto cortado: ${p.text.toPlainText()}');
  }
}
