// Visitas del grupo A (ventas y cobranzas) del recorrido de iOS (#815).
//
// Cubren: elegir persona (con filas), nueva venta, agregar productos, armar la colección (y su hoja de elegir
// libro), ¿cuándo cobrar?, así quedó la venta (01D-01G), venta registrada, entregar ahora, entregar otro día,
// marcar entregado, devolución, cuotas de la venta, plan de cuotas, modificar cuotas, cobro, detalle del cobro,
// anular el cobro y la deuda con la casa.
//
// Qué toca cada visita (las visitas corren en el orden de la lista y comparten datos):
// - Las primeras (hasta «deuda») y las de «solo mira» no escriben nada de la semilla; «venta-campania-terminada»
//   termina la campaña un momento y la deja como estaba (`try/finally`).
// - Todo lo que escribe lo hace sobre ventas PROPIAS (ids `v815-…`, talonarios `A815…` y `A81xx`, de Lucía Techera,
//   la persona del depto 3B que ningún otro grupo usa para vender): una venta nueva por cada visita que escribe.
//   Cada visita se arma sus ventas (ids fijos: repetirla no duplica) y no depende de otra, así que el arnés de
//   Linux (`test/widget/recorrido_visitas_test.dart`) las corre una por una.
// - Lo destructivo (marcar entregado, devolución confirmada, anular un cobro) va AL FINAL y también sobre ventas y
//   cobros propios: no se anula ningún cobro ni se entrega ninguna venta de la semilla.
// - Efectos que ven las visitas de los otros grupos: Lucía Techera queda con ventas (su ficha y la casa del edificio
//   dejan de estar vacías), la Agenda suma citas de entrega y de cobranza de mañana y de pasado mañana, «Entregas
//   pendientes» suma entregas de Lucía y «Mi cuenta» suma cobros en efectivo (el dinero en mano sube unos $ 4.000).
import 'dart:async';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart' show dbLocalProvider;
import 'package:colportores_mobile/features/cobranzas/domain/usecases/registrar_cobro_use_case.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/pages/cobro_efectivo_page.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/pages/cuotas_de_la_venta_page.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/pages/detalle_del_cobro_page.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/pages/plan_de_cuotas_page.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/cliente_de_la_venta.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/componente_vendido.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/linea_de_venta.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/nueva_venta.dart';
import 'package:colportores_mobile/features/ventas/domain/usecases/diferir_entrega_use_case.dart';
import 'package:colportores_mobile/features/ventas/domain/usecases/registrar_venta_use_case.dart';
import 'package:colportores_mobile/features/ventas/presentation/flujo_cuando_cobrar.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/asi_quedo_la_venta_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/devolucion_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/entregar_ahora_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/marcar_entregado_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/pages/nueva_venta_page.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/entrega_providers.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/nueva_venta_notifier.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import 'pasos.dart';
import 'semilla.dart';

// ---------------------------------------------------------------------------------------------------------
// Claves que la app arma con una variable (`Key('cuando_cobrar_${o.name}')`, `Key('${prefijo}_$i')`…): no están
// escritas completas en `lib/`, así que van como constantes (el test de claves solo mira los literales).

const _cuandoCobrarManana = 'cuando_cobrar_manana';
const _cuandoCobrarOtroDia = 'cuando_cobrar_otroDia';
const _cuandoCobrarSinFecha = 'cuando_cobrar_sinFecha';
const _motivoOtro = 'anular_cobro_motivo_otro';
const _motivoRegistreDosVeces = 'anular_cobro_motivo_registreDosVeces';
const _medioTarjeta = 'cobro_medio_1';
const _medioTransferencia = 'cobro_medio_2';
const _marcaVisa = 'cobro_marca_Visa';
const _tipoCredito = 'cobro_tipo_1';
const _bancoBrou = 'cobro_banco_BROU';
const _cuotaUno = 'cuota_1';
const _armarLibro1 = 'armar_libro_1';
const _armarLibro2 = 'armar_libro_2';

/// Las filas del plan de cuotas (`cuotas_fila_<i>`, desde 0) y de modificar cuotas (desde 1).
const _planFila0 = 'cuotas_fila_0';
const _modificarFila1 = 'cuotas_fila_1';

/// La fila de una persona en «¿A quién le vendés?».
const _filaMaria = 'persona_para_vender_${IdsDemo.epMaria}';
const _filaLucia = 'persona_para_vender_${IdsDemo.epLucia}';

/// A quién se le vende en las visitas que escriben (la del depto 3B del edificio: ningún otro grupo le vende).
const _nombreLucia = 'Lucía Techera';
const _direccionLucia = 'Av. Brasil 2700 · Depto 3B';

const _unSegundo = Duration(seconds: 1);

// ---------------------------------------------------------------------------------------------------------
// Ayudas

/// Abre una pantalla de `lib/` por su `abrir(...)` sin esperar a que se cierre y espera a ver [clave].
Future<void> _abrir(
  ManosDelRobot robot,
  Future<Object?> Function(BuildContext contexto) abrir,
  String clave,
) async {
  unawaited(abrir(robot.navegador.context));
  await robot.esperar(() => robot.hayClave(clave), 'la pantalla con la clave $clave');
  await robot.pausa(const Duration(milliseconds: 2500));
}

/// Un renglón de una venta de prueba: producto, cantidad y precio en centavos.
typedef _Linea = (String producto, int cantidad, int centavos);

const _conflicto = (IdsDemo.pConflicto, 1, 150000);
const _medico = (IdsDemo.pMedico, 1, 120000);
const _deseado = (IdsDemo.pDeseado, 1, 180000);
const _hijos = (IdsDemo.pHijos, 1, 85000);

/// Registra una venta propia a Lucía (con el caso de uso de la app). El id es fijo: si ya está, devuelve la misma.
Future<VentaGuardada> _venta(
  ManosDelRobot robot,
  String id,
  String talonario,
  List<_Linea> lineas,
) async {
  final resultado = await robot.contenedor.read(registrarVentaUseCaseProvider)(
    RegistrarVentaParams(
      venta: NuevaVenta(
        ventaId: id,
        colportorId: sembrado.colportorId,
        espacioPersonaId: IdsDemo.epLucia,
        numeroTalonario: talonario,
        lineas: [
          for (final (producto, cantidad, centavos) in lineas)
            LineaDeProducto(productoId: producto, cantidad: cantidad, precioCentavos: centavos),
        ],
      ),
    ),
  );
  return resultado.fold(
    (falla) => throw StateError('No se pudo registrar la venta de prueba $id: $falla'),
    (guardada) => guardada,
  );
}

/// Un cobro en efectivo propio sobre una venta propia.
Future<void> _cobro(ManosDelRobot robot, String id, String ventaId, int centavos) async {
  final resultado = await robot.contenedor.read(registrarCobroUseCaseProvider)(
    RegistrarCobroParams(
      cobroId: id,
      ventaId: ventaId,
      montoCentavos: centavos,
      colportorId: sembrado.colportorId,
    ),
  );
  resultado.fold(
    (falla) => throw StateError('No se pudo registrar el cobro de prueba $id: $falla'),
    (_) {},
  );
}

/// Deja pendiente la entrega de [productos] de una venta propia para mañana a las 10.
Future<void> _entregaParaManana(
  ManosDelRobot robot,
  String ventaId,
  List<ComponenteVendido> productos,
) async {
  final manana = DateTime.now().add(const Duration(days: 1));
  final resultado = await robot.contenedor.read(diferirEntregaUseCaseProvider)(
    DiferirEntregaParams(
      ventaId: ventaId,
      colportorId: sembrado.colportorId,
      fechaPrevista: DateTime(manana.year, manana.month, manana.day, 10),
      productos: productos,
    ),
  );
  resultado.fold(
    (falla) => throw StateError('No se pudo dejar la entrega de $ventaId para mañana: $falla'),
    (_) {},
  );
}

/// «AAAA-MM-DD» como lo guarda la base.
String _dia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------------------------------------
// Lo que solo mira (no escribe nada de la semilla)

/// «¿A quién le vendés?» con las personas de la semilla, la búsqueda y la búsqueda sin resultados.
const _elegirPersona = Visita('venta-elegir-persona', 'ventas', [
  K('ventas_registrar'),
  Espera('elegir_persona_pagina'),
  Espera(_filaMaria),
  Pausa(_unSegundo),
  C('venta-elegir-persona-con-filas'),
  W('personas_busqueda', 'Pedro'),
  Pausa(_unSegundo),
  C('venta-elegir-persona-buscando'),
  W('personas_busqueda', 'zzz'),
  Pausa(_unSegundo),
  C('venta-elegir-persona-sin-resultados'),
]);

/// Nueva venta vacía: las cuatro categorías (colecciones, libros, misioneros y revistas) y una cantidad elegida.
const _nuevaVentaCategorias = Visita('venta-nueva-venta-categorias', 'ventas', [
  K('ventas_registrar'),
  K(_filaLucia),
  Espera('venta_ubicacion'),
  Pausa(_unSegundo),
  C('venta-nueva-venta-colecciones'),
  T('Colección Básica'),
  C('venta-nueva-venta-coleccion-elegida'),
  T('Libros'),
  C('venta-nueva-venta-libros'),
  T('Misioneros'),
  C('venta-nueva-venta-misioneros'),
  T('Revistas'),
  C('venta-nueva-venta-revistas'),
  Tip('Uno más de Vida y Salud'),
  C('venta-nueva-venta-revista-con-cantidad'),
]);

/// 27A·10: la campaña terminó y no se vende. Se termina la campaña un momento (se deja como estaba aunque algo
/// falle) y se abre la venta directo.
final _campaniaTerminada = Visita('venta-campania-terminada', 'ventas', [
  Fn('terminar la campaña un momento y abrir la venta', (robot) async {
    final db = robot.contenedor.read(dbLocalProvider)!;
    final campania = db.update(db.campanias)..where((c) => c.id.equals(IdsDemo.campania));
    // Anteayer y no ayer: la app cuenta el día en la hora de Montevideo (UTC-3) y el arnés de Linux corre en UTC, así
    // que «ayer» de la máquina puede ser «hoy» de Montevideo entre las 21 y las 24 h.
    final anteayer = DateTime.now().subtract(const Duration(days: 2));
    await campania.write(CampaniasCompanion(fechaFin: Value(_dia(anteayer))));
    try {
      await robot.empujar(
        NuevaVentaPage.ruta(
          argumentos: ArgumentosDeVenta(
            colportorId: sembrado.colportorId,
            cliente: const ClienteDeLaVenta(
              espacioPersonaId: IdsDemo.epLucia,
              nombre: _nombreLucia,
              direccion: _direccionLucia,
            ),
          ),
        ),
      );
      await robot.esperar(
        () => robot.hayClave('venta_campania_terminada'),
        'el aviso de la campaña terminada',
      );
      await robot.pausa(_unSegundo);
      await robot.capturar('venta-campania-terminada');
    } finally {
      await (db.update(db.campanias)..where((c) => c.id.equals(IdsDemo.campania))).write(
        const CampaniasCompanion(fechaFin: Value(null)),
      );
    }
  }),
]);

/// Armar una colección de dos libros: la colección sin libros, la hoja de elegir libro (con y sin resultados), un
/// libro elegido, el segundo y «Cambiar el libro». No registra nada.
const _armarColeccion = Visita('venta-armar-coleccion', 'ventas', [
  K('ventas_registrar'),
  K(_filaLucia),
  Espera('venta_ubicacion'),
  T('Colección Familia'),
  K('venta_cta', ultimo: true),
  Espera('armar_coleccion_pagina'),
  Pausa(_unSegundo),
  C('venta-armar-coleccion-sin-libros'),
  K(_armarLibro1, navega: false),
  Espera('venta_hoja_libro_titulo'),
  Pausa(_unSegundo),
  C('venta-elegir-libro'),
  W('venta_hoja_libro_busqueda', 'zzz'),
  Pausa(_unSegundo),
  C('venta-elegir-libro-sin-resultados'),
  W('venta_hoja_libro_busqueda', 'Curación'),
  Pausa(_unSegundo),
  C('venta-elegir-libro-buscando'),
  T('El Ministerio de Curación'),
  C('venta-elegir-libro-con-libro'),
  K('venta_cta', ultimo: true, navega: false),
  Pausa(_unSegundo),
  C('venta-armar-coleccion-con-un-libro'),
  K(_armarLibro2, navega: false),
  Espera('venta_hoja_libro_titulo'),
  Pausa(_unSegundo),
  T('El Conflicto de los Siglos'),
  K('venta_cta', ultimo: true, navega: false),
  Pausa(_unSegundo),
  C('venta-armar-coleccion-completa'),
  K(_armarLibro1, navega: false),
  Espera('venta_hoja_libro_titulo'),
  Pausa(_unSegundo),
  C('venta-cambiar-libro'),
  Atras(),
]);

/// Agregar productos a una venta, el monto a mano con su motivo y el aviso de «Esta venta todavía no se registró».
const _agregarProductos = Visita('venta-agregar-productos', 'ventas', [
  K('ventas_registrar'),
  K(_filaLucia),
  Espera('venta_ubicacion'),
  T('Libros'),
  Tip('Uno más de El Conflicto de los Siglos'),
  K('venta_cta', ultimo: true, navega: false),
  Espera('venta_agregar'),
  Pausa(_unSegundo),
  C('venta-nueva-venta-con-un-libro'),
  W('venta_talonario', 'A8150'),
  Pausa(_unSegundo),
  C('venta-nueva-venta-con-talonario'),
  K('venta_agregar'),
  Espera('agregar_productos_pagina'),
  Pausa(_unSegundo),
  C('venta-agregar-productos'),
  T('Revistas'),
  Tip('Uno más de Vida y Salud'),
  T('Misioneros'),
  Tip('Uno más de El Camino a Cristo'),
  C('venta-agregar-productos-con-cantidades'),
  K('venta_cta', ultimo: true),
  Pausa(_unSegundo),
  C('venta-nueva-venta-con-varios-renglones'),
  K('venta_cambiar_monto', navega: false),
  Espera('venta_monto'),
  C('venta-cambiar-el-monto'),
  W('venta_monto', '1.000'),
  W('venta_motivo', 'Descuento por pago al contado'),
  Pausa(_unSegundo),
  C('venta-cambiar-el-monto-con-motivo'),
  Atras(),
  Pausa(_unSegundo),
  C('venta-salir-sin-registrar'),
  T('Salir', navega: true),
]);

/// 01D: entregó todo y está pagada. La pantalla se arma con valores (no toca la base).
final _asiQuedoCompleta = Visita('venta-asi-quedo-completa', 'ventas', [
  Fn(
    'abrir Así quedó la venta (completa)',
    (robot) => robot.empujar(
      MaterialPageRoute<void>(
        builder: (_) => const AsiQuedoLaVentaPage(
          numeroTalonario: '0101',
          persona: 'María Fernández',
          direccion: 'Mataojo 2044',
          descripcion: 'Colección de 1 libro',
          totalCentavos: 450000,
          entrega: EntregaDelCierre.completa,
          cobradoCentavos: 450000,
          saldoCentavos: 0,
          cobranza: SinSaldoQueCobrar(),
        ),
      ),
    ),
  ),
  const C('venta-asi-quedo-completa'),
]);

/// 01F: pagada, con la entrega agendada para mañana (con recordatorio).
final _asiQuedoEntregaAgendada = Visita('venta-asi-quedo-entrega-agendada', 'ventas', [
  Fn(
    'abrir Así quedó la venta (entrega agendada)',
    (robot) => robot.empujar(
      MaterialPageRoute<void>(
        builder: (_) => AsiQuedoLaVentaPage(
          numeroTalonario: '0102',
          persona: 'Pedro Gómez',
          direccion: 'Grecia 3307',
          descripcion: '2 libros',
          totalCentavos: 300000,
          entrega: EntregaDelCierre.otroDia,
          cobradoCentavos: 300000,
          saldoCentavos: 0,
          cobranza: const SinSaldoQueCobrar(),
          entregaAgendada: (
            fecha: DateTime.now().add(const Duration(days: 1)).copyWith(hour: 10, minute: 0),
            conRecordatorio: true,
          ),
        ),
      ),
    ),
  ),
  const C('venta-asi-quedo-entrega-agendada'),
]);

/// 01G con «Poner fecha» que no pudo guardar la cita (`cierre_venta_cobranza_falla`): entrega parcial, saldo sin
/// fecha y el aviso de la tarjeta.
final _asiQuedoPonerFechaFallida = Visita('venta-asi-quedo-poner-fecha-fallida', 'ventas', [
  Fn(
    'abrir Así quedó la venta (cobranza sin fecha)',
    (robot) => robot.empujar(
      MaterialPageRoute<void>(
        builder: (_) => AsiQuedoLaVentaPage(
          numeroTalonario: '0103',
          persona: 'María Fernández',
          direccion: 'Mataojo 2044',
          descripcion: 'Colección de 2 libros',
          totalCentavos: 780000,
          entrega: EntregaDelCierre.parcial,
          cobradoCentavos: 100000,
          saldoCentavos: 680000,
          cobranza: const CobranzaSinFecha(),
          alPonerFecha: () async => const CobranzaNoAgendada(),
        ),
      ),
    ),
  ),
  const C('venta-asi-quedo-parcial-sin-fecha'),
  const K('cierre_venta_cobranza_accion', navega: false),
  const Espera('cierre_venta_cobranza_falla'),
  const C('venta-asi-quedo-poner-fecha-fallida'),
]);

/// «Deuda con la casa editora» desde Mi cuenta (la semilla trae deuda y dos pedidos con saldo).
const _deuda = Visita('cuenta-deuda-con-la-casa', 'cuenta', [
  K('cuenta_deuda'),
  Espera('deuda_lista'),
  Pausa(_unSegundo),
  C('cuenta-deuda-con-la-casa'),
]);

/// Cuotas de una venta con plan (la de Pedro) y «Modificar cuotas» con una cuota cambiada sin guardar.
final _cuotasConPlan = Visita('cuotas-venta-con-plan', 'ventas', [
  Fn(
    'abrir las cuotas de la venta',
    (robot) => _abrir(
      robot,
      (contexto) => CuotasDeLaVentaPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaCuotas,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
        espacioPersonaId: IdsDemo.epPedro,
      ),
      _cuotaUno,
    ),
  ),
  const C('cuotas-de-la-venta'),
  const K('venta_cta', ultimo: true),
  const Espera('cuotas_modificar_pagina'),
  const Espera(_modificarFila1),
  const Pausa(_unSegundo),
  const C('cuotas-modificar'),
  const W(_modificarFila1, '1.200'),
  const Pausa(_unSegundo),
  const C('cuotas-modificar-con-una-cuota-cambiada'),
]);

/// El plan de cuotas de una venta que ya tiene plan («Ya hay un plan armado») y su cobro: «Ver las cuotas» y el
/// aviso de a qué cuota se aplica lo que se escribe. No escribe nada.
final _planYaArmado = Visita('cuotas-plan-ya-armado', 'ventas', [
  Fn(
    'abrir el plan de la venta que ya tiene plan',
    (robot) => _abrir(
      robot,
      (contexto) => PlanDeCuotasPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaCuotas,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
        espacioPersonaId: IdsDemo.epPedro,
      ),
      'cuotas_ya_armado',
    ),
  ),
  const C('cuotas-plan-ya-armado'),
  const Atras(),
  Fn(
    'abrir el cobro de la venta con plan',
    (robot) => _abrir(
      robot,
      (contexto) => CobroEfectivoPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaCuotas,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
        espacioPersonaId: IdsDemo.epPedro,
      ),
      'cobro_resumen',
    ),
  ),
  const W('cobro_monto', '500'),
  const Espera('cobro_aviso_cuota'),
  const Pausa(_unSegundo),
  const C('cobro-con-plan-de-cuotas'),
]);

/// El cobro de una venta de Pedro sin cobros: el formulario, el monto de más, tarjeta, transferencia con el
/// banco y la fecha. No registra nada.
final _cobroFormulario = Visita('cobro-formulario', 'ventas', [
  Fn(
    'abrir el cobro de la venta con saldo',
    (robot) => _abrir(
      robot,
      (contexto) => CobroEfectivoPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaSaldo,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
        espacioPersonaId: IdsDemo.epPedro,
      ),
      'cobro_resumen',
    ),
  ),
  const C('cobro-efectivo'),
  const W('cobro_monto', '99999'),
  const Pausa(_unSegundo),
  const C('cobro-monto-mayor-al-saldo'),
  const W('cobro_monto', '1000'),
  const Pausa(_unSegundo),
  const C('cobro-efectivo-con-monto'),
  const K(_medioTarjeta, navega: false),
  const C('cobro-tarjeta'),
  const K(_marcaVisa, navega: false),
  const K(_tipoCredito, navega: false),
  const W('cobro_aprobacion', '483920'),
  const Pausa(_unSegundo),
  const C('cobro-tarjeta-con-datos'),
  const K(_medioTransferencia, navega: false),
  const W('cobro_referencia', 'TR-20481'),
  const C('cobro-transferencia'),
  const K('cobro_banco', navega: false),
  const Espera('cobro_banco_listo'),
  const Pausa(_unSegundo),
  const C('cobro-banco-de-origen'),
  const K(_bancoBrou, navega: false),
  const K('cobro_banco_listo', navega: false),
  const Pausa(_unSegundo),
  const C('cobro-transferencia-con-banco'),
  const K('cobro_fecha', navega: false),
  const Espera('cobro_hoja_listo'),
  const Pausa(_unSegundo),
  const C('cobro-fecha-de-otro-dia'),
  const K('cobro_hoja_listo', navega: false),
]);

/// El cobro de una venta que ya no está.
final _cobroSinVenta = Visita('cobro-sin-venta', 'ventas', [
  Fn(
    'abrir el cobro de una venta que no existe',
    (robot) => _abrir(
      robot,
      (contexto) => CobroEfectivoPage.abrir(
        contexto,
        ventaId: 'v815-no-existe',
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
      ),
      'cobro_sin_venta',
    ),
  ),
  const C('cobro-sin-venta'),
]);

/// El detalle de un cobro de tarjeta con ticket rechazado, uno fuera del plazo de 72 h y uno que no existe.
final _detallesDelCobro = Visita('cobro-detalles', 'ventas', [
  Fn(
    'abrir el detalle del cobro con tarjeta',
    (robot) => _abrir(
      robot,
      (contexto) => DetalleDelCobroPage.abrir(
        contexto,
        cobranzaId: IdsDemo.cobroTarjeta,
        colportorId: sembrado.colportorId,
      ),
      'detalle_cobro_filas',
    ),
  ),
  const C('cobro-detalle-tarjeta'),
  const Atras(),
  Fn(
    'abrir el detalle del cobro fuera del plazo',
    (robot) => _abrir(
      robot,
      (contexto) => DetalleDelCobroPage.abrir(
        contexto,
        cobranzaId: IdsDemo.cobroViejo,
        colportorId: sembrado.colportorId,
      ),
      'detalle_cobro_filas',
    ),
  ),
  const C('cobro-detalle-fuera-de-plazo'),
  const Atras(),
  Fn(
    'abrir el detalle de un cobro que no existe',
    (robot) => _abrir(
      robot,
      (contexto) => DetalleDelCobroPage.abrir(
        contexto,
        cobranzaId: 'c815-no-existe',
        colportorId: sembrado.colportorId,
      ),
      'detalle_cobro_ausente',
    ),
  ),
  const C('cobro-detalle-sin-cobro'),
]);

/// El detalle del cobro en efectivo (en plazo) y «Anular cobro» hasta la hoja de confirmar, sin confirmar.
final _anularSinConfirmar = Visita('cobro-anular-sin-confirmar', 'ventas', [
  Fn(
    'abrir el detalle del cobro en efectivo',
    (robot) => _abrir(
      robot,
      (contexto) => DetalleDelCobroPage.abrir(
        contexto,
        cobranzaId: IdsDemo.cobroParcial,
        colportorId: sembrado.colportorId,
      ),
      'detalle_cobro_anular',
    ),
  ),
  const C('cobro-detalle-en-efectivo'),
  const K('detalle_cobro_anular'),
  const Espera('anular_cobro_pagina'),
  const Pausa(_unSegundo),
  const C('cobro-anular'),
  const K(_motivoOtro, navega: false),
  const Espera('anular_cobro_otro'),
  const C('cobro-anular-otro-motivo'),
  const W('anular_cobro_otro', 'Me confundí de cliente'),
  const Pausa(_unSegundo),
  const C('cobro-anular-con-motivo-escrito'),
  const K('venta_cta', ultimo: true, navega: false),
  const Espera('anular_cobro_si'),
  const Pausa(_unSegundo),
  const C('cobro-anular-confirmar'),
  const K('anular_cobro_no', navega: false),
]);

/// La devolución de una venta ya saldada, de una fuera del plazo y de una que no existe.
final _devolucionEstados = Visita('devolucion-estados', 'ventas', [
  Fn(
    'abrir la devolución de la venta saldada',
    (robot) => _abrir(
      robot,
      (contexto) => DevolucionPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaPagada,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espMataojo,
        personaId: IdsDemo.perMaria,
      ),
      'devolucion_saldada',
    ),
  ),
  const C('devolucion-venta-saldada'),
  const Atras(),
  Fn(
    'abrir la devolución de la venta fuera del plazo',
    (robot) => _abrir(
      robot,
      (contexto) => DevolucionPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaVieja,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
        personaId: IdsDemo.perPedro,
      ),
      'devolucion_fuera_de_plazo',
    ),
  ),
  const C('devolucion-fuera-de-plazo'),
  const Atras(),
  Fn(
    'abrir la devolución de una venta que no existe',
    (robot) => _abrir(
      robot,
      (contexto) => DevolucionPage.abrir(
        contexto,
        ventaId: 'v815-no-existe',
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espGrecia,
      ),
      'devolucion_sin_venta',
    ),
  ),
  const C('devolucion-sin-venta'),
]);

/// La devolución de una venta con un cobro parcial («Ya pagó»): elegir, seguir, el motivo y la hoja de confirmar,
/// sin confirmar.
final _devolucionFormulario = Visita('devolucion-formulario', 'ventas', [
  Fn(
    'abrir la devolución de la venta con un cobro',
    (robot) => _abrir(
      robot,
      (contexto) => DevolucionPage.abrir(
        contexto,
        ventaId: IdsDemo.ventaParcial,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espMataojo,
        personaId: IdsDemo.perMaria,
      ),
      'devolucion_plazo',
    ),
  ),
  const C('devolucion-formulario'),
  const Tip('Uno más de El Conflicto de los Siglos'),
  const C('devolucion-con-un-libro-elegido'),
  const K('venta_cta', ultimo: true, navega: false),
  const Espera('devolucion_cuentas'),
  const C('devolucion-cuentas-ya-pago'),
  const W('devolucion_motivo', 'El cliente no lo quería'),
  const Pausa(_unSegundo),
  const C('devolucion-con-motivo'),
  const K('venta_cta', ultimo: true, navega: false),
  const Espera('devolucion_hoja_registrar'),
  const Pausa(_unSegundo),
  const C('devolucion-confirmar'),
  const K('devolucion_hoja_volver', navega: false),
]);

// ---------------------------------------------------------------------------------------------------------
// Lo que escribe (sobre ventas propias de Lucía)

/// El hilo de una venta de colección: elegir, armar, registrar, entregar solo una parte, cobrar una parte, la fecha
/// de lo que quedó, ¿cuándo cobrar? mañana y «Así quedó» con la entrega y la cobranza agendadas.
const _hiloColeccion = Visita('venta-hilo-coleccion', 'ventas', [
  K('ventas_registrar'),
  K(_filaLucia),
  Espera('venta_ubicacion'),
  T('Colección Básica'),
  K('venta_cta', ultimo: true),
  Espera('armar_coleccion_pagina'),
  K(_armarLibro1, navega: false),
  Espera('venta_hoja_libro_titulo'),
  T('El Ministerio de Curación'),
  K('venta_cta', ultimo: true, navega: false),
  Pausa(_unSegundo),
  K('venta_cta', ultimo: true),
  Espera('venta_agregar'),
  W('venta_talonario', 'A8151'),
  Pausa(_unSegundo),
  C('hilo-a-nueva-venta-con-coleccion'),
  K('venta_cta', ultimo: true),
  Espera('venta_registrada_pagina'),
  Pausa(_unSegundo),
  C('hilo-a-venta-registrada'),
  T('Entregar ahora'),
  T('Cobrar ahora'),
  C('hilo-a-venta-registrada-con-eleccion'),
  K('venta_cta', ultimo: true),
  Espera('entrega_casilla'),
  Pausa(_unSegundo),
  C('hilo-a-entregar-ahora'),
  K('entrega_casilla', navega: false),
  C('hilo-a-entregar-ahora-una-parte'),
  K('venta_cta', ultimo: true),
  Espera('cobro_resumen'),
  Pausa(_unSegundo),
  C('hilo-a-cobro'),
  W('cobro_monto', '1000'),
  Pausa(_unSegundo),
  K('venta_cta', ultimo: true, navega: false),
  Espera('cobro_listo'),
  C('hilo-a-cobro-registrado'),
  K('cobro_listo'),
  Espera('entrega_campo_fecha'),
  Pausa(_unSegundo),
  C('hilo-a-entregar-otro-dia-de-lo-que-quedo'),
  K('entrega_campo_fecha', navega: false),
  Espera('agendar_hoja_listo'),
  Pausa(_unSegundo),
  C('hilo-a-hoja-dia-y-hora'),
  K('agendar_hoja_listo', navega: false),
  C('hilo-a-entregar-otro-dia-con-fecha'),
  K('venta_cta', ultimo: true),
  Espera('cuando_cobrar_pagina'),
  Pausa(_unSegundo),
  C('hilo-a-cuando-cobrar'),
  K(_cuandoCobrarManana, navega: false),
  Espera('agendar_hoja_listo'),
  Pausa(_unSegundo),
  C('hilo-a-cuando-cobrar-la-hora'),
  K('agendar_hoja_listo', navega: false),
  C('hilo-a-cuando-cobrar-con-hora'),
  K('cuando_cobrar_guardar'),
  Espera('cierre_venta_pagina'),
  Pausa(_unSegundo),
  C('hilo-a-asi-quedo-entrega-y-cobranza'),
  K('cierre_venta_volver'),
]);

/// El hilo de una venta de libros sueltos que se entrega otro día, sin fecha de cobro: «Poner fecha» desde «Así
/// quedó» vuelve a preguntar (con la hoja de «Otro día», sin Hoy ni Mañana) y la cobranza queda agendada.
const _hiloSueltos = Visita('venta-hilo-libros-sueltos', 'ventas', [
  K('ventas_registrar'),
  K(_filaLucia),
  Espera('venta_ubicacion'),
  T('Libros'),
  Tip('Uno más de El Conflicto de los Siglos'),
  Tip('Uno más de Nuestros Hijos'),
  C('hilo-b-libros-con-cantidad'),
  K('venta_cta', ultimo: true, navega: false),
  Espera('venta_agregar'),
  W('venta_talonario', 'A8152'),
  Pausa(_unSegundo),
  C('hilo-b-nueva-venta-con-libros'),
  K('venta_cta', ultimo: true),
  Espera('venta_registrada_pagina'),
  T('Entregar otro día'),
  C('hilo-b-venta-registrada-entregar-otro-dia'),
  K('venta_cta', ultimo: true),
  Espera('entrega_campo_fecha'),
  Pausa(_unSegundo),
  C('hilo-b-entregar-otro-dia'),
  K('entrega_campo_fecha', navega: false),
  Espera('agendar_hoja_listo'),
  K('agendar_hoja_listo', navega: false),
  C('hilo-b-entregar-otro-dia-con-fecha'),
  K('venta_cta', ultimo: true),
  Espera('cuando_cobrar_pagina'),
  K(_cuandoCobrarSinFecha, navega: false),
  C('hilo-b-cuando-cobrar-sin-fecha'),
  K('cuando_cobrar_guardar'),
  Espera('cierre_venta_cobranza_accion'),
  Pausa(_unSegundo),
  C('hilo-b-asi-quedo-sin-fecha-de-cobro'),
  K('cierre_venta_cobranza_accion'),
  Espera('cuando_cobrar_pagina'),
  K(_cuandoCobrarOtroDia, navega: false),
  Espera('agendar_hoja_listo'),
  Pausa(_unSegundo),
  C('hilo-b-cuando-cobrar-otro-dia'),
  K('agendar_hoja_listo', navega: false),
  K('cuando_cobrar_guardar'),
  Pausa(_unSegundo),
  C('hilo-b-asi-quedo-cobranza-agendada'),
  K('cierre_venta_volver'),
]);

/// Entregar ahora (27B·01) con dos libros, uno destildado, y el resultado con material pendiente y saldo (27B·04).
final _entregarAhoraUnaParte = () {
  late VentaGuardada guardada;
  return Visita('entrega-ahora-una-parte', 'ventas', [
    Fn('registrar la venta y abrir Entregar ahora', (robot) async {
      guardada = await _venta(robot, 'v815-entrega-parcial', 'A815-3', [_conflicto, _medico]);
      await robot.empujar(
        EntregarAhoraPage.ruta(
          guardada: guardada,
          nombreDelCliente: _nombreLucia,
          saldoCentavos: guardada.totalCentavos,
          alCobrar: (_) {},
          alAgendarCobranza: (_) {},
        ),
      );
    }),
    const Espera('entrega_casilla'),
    const C('entrega-ahora'),
    const K('entrega_casilla', navega: false),
    const C('entrega-ahora-una-parte'),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('entrega_resultado'),
    const Pausa(_unSegundo),
    const C('entrega-ahora-resultado-con-pendiente'),
  ]);
}();

/// Entregar ahora todo: el resultado con saldo (27B·04, con «Cobrar ahora» y «Agendar la cobranza») y, al volver a
/// abrirla sin saldo, la venta completa (27B·03).
final _entregarAhoraTodo = () {
  late VentaGuardada guardada;
  Route<void> ruta({required int saldo}) => EntregarAhoraPage.ruta(
    guardada: guardada,
    nombreDelCliente: _nombreLucia,
    saldoCentavos: saldo,
    alCobrar: (_) {},
    alAgendarCobranza: (_) {},
  );
  return Visita('entrega-ahora-todo', 'ventas', [
    Fn('registrar la venta y abrir Entregar ahora', (robot) async {
      guardada = await _venta(robot, 'v815-entrega-todo', 'A815-4', [_hijos]);
      await robot.empujar(ruta(saldo: guardada.totalCentavos));
    }),
    const Espera('entrega_casilla'),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('entrega_resultado'),
    const Pausa(_unSegundo),
    const C('entrega-ahora-resultado-con-saldo'),
    const Atras(),
    Fn('abrir la entrega ya hecha, sin saldo', (robot) => robot.empujar(ruta(saldo: 0))),
    const Espera('entrega_resultado'),
    const Pausa(_unSegundo),
    const C('entrega-ahora-venta-completa'),
  ]);
}();

/// Una venta sin plan de cuotas: «Pagar en cuotas», el plan (cantidad, mensual, una cuota cambiada y una de más),
/// crearlo, la lista con el aviso y «Modificar cuotas» guardado.
final _cuotasPlanNuevo = Visita('cuotas-plan-nuevo', 'ventas', [
  Fn('registrar la venta y abrir sus cuotas', (robot) async {
    final guardada = await _venta(robot, 'v815-cuotas', 'A815-5', [_deseado, _conflicto]);
    await _abrir(
      robot,
      (contexto) => CuotasDeLaVentaPage.abrir(
        contexto,
        ventaId: guardada.venta.id,
        colportorId: sembrado.colportorId,
        espacioId: IdsDemo.espEdificio3B,
        espacioPersonaId: IdsDemo.epLucia,
      ),
      'cuotas_sin_plan',
    );
  }),
  const C('cuotas-sin-plan'),
  const K('venta_cta', ultimo: true),
  const Espera('cuotas_cantidad'),
  const Espera(_planFila0),
  const Pausa(_unSegundo),
  const C('cuotas-plan'),
  const K('cuotas_mas', navega: false),
  const C('cuotas-plan-con-una-mas'),
  const K('cuotas_menos', navega: false),
  const T('Mensual'),
  const C('cuotas-plan-mensual'),
  const W(_planFila0, '500'),
  const Pausa(_unSegundo),
  const C('cuotas-plan-con-una-cuota-cambiada'),
  const W(_planFila0, '99999'),
  const Pausa(_unSegundo),
  const C('cuotas-plan-con-una-cuota-de-mas'),
  const K('cuotas_menos', navega: false),
  const K('cuotas_mas', navega: false),
  const Pausa(_unSegundo),
  const C('cuotas-plan-repartido-de-nuevo'),
  const K('venta_cta', ultimo: true),
  const Espera(_cuotaUno),
  const Pausa(_unSegundo),
  const C('cuotas-plan-creado'),
  const K('venta_cta', ultimo: true),
  const Espera('cuotas_modificar_pagina'),
  const Espera(_modificarFila1),
  const Pausa(_unSegundo),
  const C('cuotas-modificar-del-plan-nuevo'),
  const W(_modificarFila1, '1.200'),
  const Pausa(_unSegundo),
  const C('cuotas-modificar-con-una-cuota-cambiada-del-plan-nuevo'),
  const K('venta_cta', ultimo: true),
  const Pausa(_unSegundo),
  const C('cuotas-modificadas'),
]);

/// El cobro registrado de una venta propia: efectivo parcial (con «Agendar la próxima cobranza»), tarjeta (el
/// ticket queda para después: NO se toca «Sacar foto del ticket», el simulador no tiene cámara), el resto en
/// efectivo (venta pagada) y el cobro de una venta que ya no debe nada.
final _cobroRegistrado = () {
  late VentaGuardada guardada;
  Future<void> abrirElCobro(ManosDelRobot robot) => _abrir(
    robot,
    (contexto) => CobroEfectivoPage.abrir(
      contexto,
      ventaId: guardada.venta.id,
      colportorId: sembrado.colportorId,
      espacioId: IdsDemo.espEdificio3B,
      espacioPersonaId: IdsDemo.epLucia,
    ),
    'cobro_resumen',
  );
  return Visita('cobro-registrado', 'ventas', [
    Fn('registrar la venta y abrir el cobro', (robot) async {
      guardada = await _venta(robot, 'v815-cobro', 'A815-6', [(IdsDemo.pConflicto, 2, 150000)]);
      await abrirElCobro(robot);
    }),
    const W('cobro_monto', '1000'),
    const Pausa(_unSegundo),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('cobro_listo'),
    const Pausa(_unSegundo),
    const C('cobro-registrado-parcial'),
    const K('cobro_listo'),
    Fn('abrir el cobro otra vez', abrirElCobro),
    const K(_medioTarjeta, navega: false),
    const K(_marcaVisa, navega: false),
    const W('cobro_monto', '500'),
    const W('cobro_aprobacion', '483920'),
    const Pausa(_unSegundo),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('cobro_listo'),
    const Pausa(_unSegundo),
    const C('cobro-registrado-con-tarjeta'),
    const K('cobro_listo'),
    Fn('abrir el cobro por tercera vez', abrirElCobro),
    const W('cobro_monto', '1500'),
    const Pausa(_unSegundo),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('cobro_volver_al_mapa'),
    const Pausa(_unSegundo),
    const C('cobro-venta-pagada'),
    const K('cobro_volver_al_mapa'),
    Fn('abrir el cobro de la venta ya pagada', abrirElCobro),
    const C('cobro-sin-saldo'),
  ]);
}();

/// «Entregas pendientes» con lo de la semilla (una para mañana y una sin fecha) y lo que dejaron los hilos: «Poner
/// fecha» (sin guardar) y «Marcar entregado» de una sola línea (sin guardar).
const _entregasPendientes = Visita('entregas-pendientes-con-datos', 'ventas', [
  K('ventas_entregas'),
  Espera('entregas_lista'),
  Pausa(_unSegundo),
  C('entregas-pendientes-con-datos'),
  K('entrega_poner_fecha'),
  Espera('otro_dia_pagina'),
  Espera('entrega_campo_fecha'),
  Pausa(_unSegundo),
  C('entregar-otro-dia-poner-fecha'),
  K('entrega_campo_fecha', navega: false),
  Espera('agendar_hoja_listo'),
  Pausa(_unSegundo),
  C('entregar-otro-dia-poner-fecha-hoja'),
  K('agendar_hoja_listo', navega: false),
  C('entregar-otro-dia-poner-fecha-con-fecha'),
  Atras(),
  T('María Fernández', navega: true),
  Espera('marcar_pagina'),
  Espera('entrega_casilla'),
  Pausa(_unSegundo),
  C('marcar-entregado'),
  K('entrega_casilla', navega: false),
  C('marcar-entregado-sin-nada-elegido'),
]);

// ---------------------------------------------------------------------------------------------------------
// Lo destructivo, al final y sobre ventas y cobros propios

/// Marcar entregado una venta de dos libros: uno destildado (sigue pendiente, con su «Nueva fecha»), y se marca el
/// otro. Escribe: entrega una línea de una venta propia.
final _marcarEntregado = () {
  late VentaGuardada guardada;
  return Visita('marcar-entregado-una-parte', 'ventas', [
    Fn('registrar la venta con la entrega para mañana y abrir Marcar entregado', (robot) async {
      guardada = await _venta(robot, 'v815-marcar', 'A815-7', [_conflicto, _medico]);
      await _entregaParaManana(robot, guardada.venta.id, const [
        ComponenteVendido(productoId: IdsDemo.pConflicto),
        ComponenteVendido(productoId: IdsDemo.pMedico),
      ]);
      await robot.empujar(MarcarEntregadoPage.ruta(ventaId: guardada.venta.id));
    }),
    const Espera('entrega_casilla'),
    const Pausa(_unSegundo),
    const C('marcar-entregado-dos-libros'),
    const K('entrega_casilla', navega: false),
    const Espera('marcar_sigue_pendiente'),
    const Pausa(_unSegundo),
    const C('marcar-entregado-sigue-pendiente'),
    const K('entrega_campo_fecha', navega: false),
    const Espera('agendar_hoja_listo'),
    const Pausa(_unSegundo),
    const C('marcar-entregado-nueva-fecha'),
    const K('agendar_hoja_listo', navega: false),
    const C('marcar-entregado-con-nueva-fecha'),
    const K('venta_cta', ultimo: true),
    const Pausa(_unSegundo),
    const C('marcar-entregado-hecho'),
  ]);
}();

/// Registrar una devolución total de una venta propia (el resumen) y volver a abrirla: ya volvió entera.
final _devolucionRegistrada = () {
  late VentaGuardada guardada;
  Future<void> abrirLaDevolucion(ManosDelRobot robot, String clave) => _abrir(
    robot,
    (contexto) => DevolucionPage.abrir(
      contexto,
      ventaId: guardada.venta.id,
      colportorId: sembrado.colportorId,
      espacioId: IdsDemo.espEdificio3B,
      personaId: IdsDemo.perLucia,
    ),
    clave,
  );
  return Visita('devolucion-registrada', 'ventas', [
    Fn('registrar la venta y abrir la devolución', (robot) async {
      guardada = await _venta(robot, 'v815-devolucion', 'A815-8', [_conflicto, _medico]);
      await abrirLaDevolucion(robot, 'devolucion_plazo');
    }),
    const Tip('Uno más de El Conflicto de los Siglos'),
    const Tip('Uno más de El Ministerio de Curación'),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('devolucion_cuentas'),
    const W('devolucion_motivo', 'La familia ya los tenía'),
    const Pausa(_unSegundo),
    const C('devolucion-total-con-motivo'),
    const K('venta_cta', ultimo: true, navega: false),
    const Espera('devolucion_hoja_registrar'),
    const K('devolucion_hoja_registrar', navega: false),
    const Espera('devolucion_resumen'),
    const Pausa(_unSegundo),
    const C('devolucion-registrada'),
    const K('devolucion_listo'),
    Fn(
      'abrir la devolución de la venta devuelta',
      (robot) => abrirLaDevolucion(robot, 'devolucion_ya_devuelta'),
    ),
    const C('devolucion-ya-devuelta'),
  ]);
}();

/// Anular un cobro: el detalle de un cobro en efectivo propio, el motivo, la hoja de confirmar, «Sí, anular» y el
/// detalle con el cobro anulado.
final _anularConfirmado = Visita('cobro-anulado', 'ventas', [
  Fn('registrar la venta con su cobro y abrir el detalle', (robot) async {
    final guardada = await _venta(robot, 'v815-anular', 'A815-9', [_hijos, _medico]);
    await _cobro(robot, 'c815-anular', guardada.venta.id, 100000);
    await _abrir(
      robot,
      (contexto) => DetalleDelCobroPage.abrir(
        contexto,
        cobranzaId: 'c815-anular',
        colportorId: sembrado.colportorId,
      ),
      'detalle_cobro_anular',
    );
  }),
  const C('cobro-detalle-propio'),
  const K('detalle_cobro_anular'),
  const Espera('anular_cobro_pagina'),
  const K(_motivoRegistreDosVeces, navega: false),
  const Pausa(_unSegundo),
  const C('cobro-anular-con-motivo'),
  const K('venta_cta', ultimo: true, navega: false),
  const Espera('anular_cobro_si'),
  const K('anular_cobro_si'),
  const Espera('cobro_aviso_ok'),
  const Pausa(_unSegundo),
  const C('cobro-anulado'),
]);

// ---------------------------------------------------------------------------------------------------------

/// Las visitas del grupo A, en el orden en que corren (lo que solo mira, lo que escribe sobre ventas propias y lo
/// destructivo al final).
final visitasA = <Visita>[
  _elegirPersona,
  _nuevaVentaCategorias,
  _campaniaTerminada,
  _armarColeccion,
  _agregarProductos,
  _asiQuedoCompleta,
  _asiQuedoEntregaAgendada,
  _asiQuedoPonerFechaFallida,
  _deuda,
  _cuotasConPlan,
  _planYaArmado,
  _cobroFormulario,
  _cobroSinVenta,
  _detallesDelCobro,
  _anularSinConfirmar,
  _devolucionEstados,
  _devolucionFormulario,
  _hiloColeccion,
  _hiloSueltos,
  _entregarAhoraUnaParte,
  _entregarAhoraTodo,
  _cuotasPlanNuevo,
  _cobroRegistrado,
  _entregasPendientes,
  _marcarEntregado,
  _devolucionRegistrada,
  _anularConfirmado,
];
