// Arnés de los tests de «Corregir cobro» (vista 30 C, HU-COB-006, #422 y #587): un repositorio de correcciones
// en memoria que respeta las reglas del real (idempotente, ventana de 72 h, ticket validado, tope del monto,
// saldo que se mueve y «cómo estaba antes»), con compuertas y fallas que el test dispara, montado sobre el
// arnés del detalle del cobro (`anular_cobro_arnes.dart`) para que el detalle lea lo corregido.
import 'dart:async';

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/estado_agenda.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cuota.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/detalle_del_cobro.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/venta_con_saldo.dart';
import 'package:colportores_mobile/features/cobranzas/domain/repositories/correccion_de_cobro_repository.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'agendar_visita_arnes.dart' show asentarAgendar;
import 'anular_cobro_arnes.dart';

/// Lo que le llegó a [CorreccionesEnMemoria.corregir].
typedef CorreccionPedida = ({
  String id,
  int monto,
  MedioCobranza medio,
  TipoTarjeta? tipo,
  String? marca,
  String? aprobacion,
  String? referencia,
  String? banco,
  DateTime ahora,
});

/// La cuota de la 30C-13: la 2, parcial, con $ 433 por cobrar (de $ 833), para mañana a las 16:00.
Cuota cuotaParcial({
  DateTime? fecha,
  int numero = 2,
  int monto = 83300,
  int pagado = 40000,
  String id = 'q-2',
}) => Cuota(
  agendaId: id,
  numero: numero,
  fecha: fecha ?? DateTime(2026, 10, 26, 16),
  montoCentavos: monto,
  estado: EstadoAgenda.programada,
  pagadoCentavos: pagado,
);

/// [CorreccionDeCobroRepository] en memoria con las reglas del real. Cada [corregir] toma la siguiente de
/// [fallas]; si hay [compuerta], espera a que se complete (una corrección «en curso»).
final class CorreccionesEnMemoria implements CorreccionDeCobroRepository {
  CorreccionesEnMemoria(this.cobros, {this.ticketValidado = false});

  /// El repositorio del detalle: la corrección escribe ahí lo que el detalle después lee.
  final AnulacionesEnMemoria cobros;

  /// El coordinador ya validó el ticket: no se corrige.
  bool ticketValidado;

  final recibidos = <CorreccionPedida>[];

  /// Cada [corregir] toma la siguiente (`null` o sin más: éxito).
  final fallas = <Failure?>[];

  /// Si no es `null`, [corregir] espera a que se complete.
  Completer<void>? compuerta;

  /// Si no es `null`, el próximo [corregir] lanza esto en vez de devolver un `Either`.
  Object? lanzar;

  /// Las cuotas que un monto más bajo que el del cobro dejaría parciales o vencidas (30C-13): lo que contesta
  /// [cuotasQueQuedanSinCubrir] y lo que devuelve [corregir] como cuotas por reprogramar.
  List<Cuota> cuotasQueQuedan = const [];

  /// Cada monto por el que se preguntó qué cuotas quedan.
  final previas = <int>[];

  /// Si no es `null`, [cuotasQueQuedanSinCubrir] falla con esto.
  Failure? fallaDeLaCuenta;

  /// Si no es `null`, [cuotasQueQuedanSinCubrir] espera a que se complete.
  Completer<void>? compuertaDeLaCuenta;

  @override
  Future<Either<Failure, CorreccionHecha>> corregir({
    required String cobranzaId,
    required String colportorId,
    required DateTime ahora,
    required int montoCentavos,
    required MedioCobranza medio,
    TipoTarjeta? tarjetaTipo,
    String? tarjetaMarca,
    String? numeroAprobacion,
    String? referenciaTransferencia,
    String? bancoOrigen,
  }) async {
    recibidos.add((
      id: cobranzaId,
      monto: montoCentavos,
      medio: medio,
      tipo: tarjetaTipo,
      marca: tarjetaMarca,
      aprobacion: numeroAprobacion,
      referencia: referenciaTransferencia,
      banco: bancoOrigen,
      ahora: ahora,
    ));
    await compuerta?.future;
    final error = lanzar;
    if (error != null) {
      lanzar = null;
      throw error;
    }
    final falla = fallas.isEmpty ? null : fallas.removeAt(0);
    if (falla != null) return Left(falla);
    final actual = cobros.detalles[cobranzaId];
    if (actual == null) return const Left(FailureCobroAusente());
    final c = actual.cobranza;
    if (c.estaAnulado || actual.correccionRechazada) {
      return const Left(FailureCorreccionDeCobroFijo());
    }
    final conTarjeta = medio == MedioCobranza.tarjeta;
    final conTransferencia = medio == MedioCobranza.transferencia;
    final igual =
        c.montoCentavos == montoCentavos &&
        c.medio == medio &&
        c.tarjetaTipo == (conTarjeta ? tarjetaTipo : null) &&
        c.tarjetaMarca == (conTarjeta ? tarjetaMarca : null) &&
        c.numeroAprobacion == (conTarjeta ? numeroAprobacion : null) &&
        c.referenciaTransferencia == (conTransferencia ? referenciaTransferencia : null) &&
        c.bancoOrigen == (conTransferencia ? bancoOrigen : null);
    if (igual) return Right(CorreccionHecha(detalle: actual, yaEstaba: true));
    if (!actual.dentroDelPlazo(ahora)) return const Left(FailureCorreccionFueraDePlazo());
    if (ticketValidado) return const Left(FailureCorreccionConTicketValidado());
    final maximo = actual.saldoSinElCobroCentavos;
    if (montoCentavos > maximo) {
      return Left(FailureCorreccionMayorAlSaldo(maximoCentavos: maximo));
    }
    final nuevo = DetalleDelCobro(
      cobranza: Cobranza(
        id: c.id,
        ventaId: c.ventaId,
        montoCentavos: montoCentavos,
        medio: medio,
        fecha: c.fecha,
        ticketId: c.ticketId,
        tarjetaTipo: conTarjeta ? tarjetaTipo : null,
        tarjetaMarca: conTarjeta ? tarjetaMarca : null,
        numeroAprobacion: conTarjeta ? numeroAprobacion : null,
        referenciaTransferencia: conTransferencia ? referenciaTransferencia : null,
        bancoOrigen: conTransferencia ? bancoOrigen : null,
        corregidoAt: ahora,
        auditoria: c.auditoria,
      ),
      venta: VentaConSaldo(
        ventaId: actual.venta.ventaId,
        numeroTalonario: actual.venta.numeroTalonario,
        fecha: actual.venta.fecha,
        montoTotalCentavos: actual.venta.montoTotalCentavos,
        cobradoCentavos: actual.venta.cobradoCentavos - c.montoCentavos + montoCentavos,
        devueltoCentavos: actual.venta.devueltoCentavos,
      ),
      cliente: actual.cliente,
      antes:
          actual.antes ??
          CobroAntesDeCorregir(
            montoCentavos: c.montoCentavos,
            medio: c.medio,
            tarjetaTipo: c.tarjetaTipo,
            tarjetaMarca: c.tarjetaMarca,
            numeroAprobacion: c.numeroAprobacion,
            referenciaTransferencia: c.referenciaTransferencia,
            bancoOrigen: c.bancoOrigen,
            corregidoAt: c.corregidoAt,
          ),
    );
    cobros.detalles[cobranzaId] = nuevo;
    return Right(
      CorreccionHecha(
        detalle: nuevo,
        cuotasPorReprogramar: montoCentavos < c.montoCentavos ? cuotasQueQuedan : const [],
      ),
    );
  }

  @override
  Future<Either<Failure, List<Cuota>>> cuotasQueQuedanSinCubrir({
    required String cobranzaId,
    required int montoCentavos,
    required DateTime ahora,
  }) async {
    previas.add(montoCentavos);
    await compuertaDeLaCuenta?.future;
    final falla = fallaDeLaCuenta;
    if (falla != null) return Left(falla);
    final actual = cobros.detalles[cobranzaId];
    final menor = actual != null && montoCentavos < actual.cobranza.montoCentavos;
    return Right(menor ? cuotasQueQuedan : const []);
  }
}

class ArnesCorregir {
  ArnesCorregir({required this.cobros, required this.corr, required this.base});

  final AnulacionesEnMemoria cobros;
  final CorreccionesEnMemoria corr;
  final ArnesAnular base;

  /// Las cuotas a las que se les cambió el día desde «¿Cuándo volvés a cobrar?».
  final reprogramadas = <({String id, DateTime fecha})>[];

  /// Si `false`, mover una cuota falla.
  var seMueve = true;

  /// Cada vez que `DetalleDelCobroPage.abrir` terminó: lo que devolvió.
  List<bool> get resultados => base.resultados;

  /// El reloj de las pantallas; se mueve cambiando este campo.
  DateTime get ahora => base.ahora;
  set ahora(DateTime v) => base.ahora = v;
}

/// Monta el detalle del cobro con la corrección en memoria y, si [abrir], abre el detalle.
Future<ArnesCorregir> montarCorregir(
  WidgetTester tester, {
  AnulacionesEnMemoria? repo,
  DateTime? ahora,
  bool ticketValidado = false,
  TipoConexion conexion = TipoConexion.wifi,
  double escala = 1,
  Size tamano = const Size(390, 844),
  bool abrir = true,
}) async {
  final cobros =
      repo ?? AnulacionesEnMemoria(cobros: [detalleDeEjemplo(cobrado: cobradoDelCanvas)]);
  final corr = CorreccionesEnMemoria(cobros, ticketValidado: ticketValidado);
  late ArnesCorregir arnes;
  final base = await montarDetalleDelCobro(
    tester,
    repo: cobros,
    ahora: ahora,
    ticketValidado: ticketValidado,
    escala: escala,
    tamano: tamano,
    abrir: false,
    overrides: [
      correccionDeCobroRepositoryProvider.overrideWithValue(corr),
      conexionProvider.overrideWith((ref) => Stream.value(conexion)),
      reprogramarCuotaProvider.overrideWith(
        (ref) => (cuota, fecha) async {
          if (!arnes.seMueve) return false;
          arnes.reprogramadas.add((id: cuota.agendaId, fecha: fecha));
          return true;
        },
      ),
    ],
  );
  arnes = ArnesCorregir(cobros: cobros, corr: corr, base: base);
  if (abrir) await abrirDetalle(tester);
  return arnes;
}

/// Lo pagado de la venta del canvas contando el cobro de $ 600: pagado $ 3.300 de $ 4.500, saldo $ 1.200 (la
/// 30C-02 dice «Hasta $ 1.800»: este cobro más el saldo).
const cobradoDelCanvas = 330000;

final paginaCorregir = find.byKey(const Key('corregir_cobro_pagina'));
final botonCorregirDelDetalle = find.byKey(const Key('detalle_cobro_corregir'));
final campoMonto = find.descendant(
  of: find.byKey(const Key('corregir_monto')),
  matching: find.byType(TextField),
);
final guardarCorreccion = find.byKey(const Key('venta_cta'));
final avisoDeError = find.byKey(const Key('corregir_cobro_error'));
final avisoSinConexion = find.byKey(const Key('corregir_cobro_sin_conexion'));
final avisoDelMonto = find.byKey(const Key('corregir_cobro_aviso_monto'));
final avisoDelMedio = find.byKey(const Key('corregir_cobro_aviso_medio'));
final avisoDeCuotas = find.byKey(const Key('corregir_cobro_aviso_cuotas'));

Finder medioDeLaCorreccion(MedioCobranza m) => find.byKey(Key('corregir_medio_${m.index}'));

/// El texto del aviso con la [clave] (los `Text` que tiene adentro, juntos).
String textoDelAviso(String clave) => [
  for (final e
      in find.descendant(of: find.byKey(Key(clave)), matching: find.byType(Text)).evaluate())
    (e.widget as Text).data ?? '',
].join(' ');

/// Detalle → «Corregir monto o medio».
Future<void> irACorregir(WidgetTester tester) => tocar(tester, botonCorregirDelDetalle);

/// Escribe el [texto] en el monto y deja que corran la validación y la cuenta de las cuotas.
Future<void> escribirMonto(WidgetTester tester, String texto) async {
  await traerAlAlcance(tester, campoMonto);
  await tester.enterText(campoMonto, texto);
  await asentarAgendar(tester, 3);
}

FilledButton elBotonDeCorregir(WidgetTester tester) =>
    tester.widget<FilledButton>(guardarCorreccion);
