// Visitas del grupo C del recorrido de iOS (#815): la cuenta del colportor (mi plata, pedidos, tickets,
// depósitos, transferencias, alquiler) y la jornada (sin cerrar, corregir, resumen), con los datos que deja
// `semilla.dart`.
//
// El orden importa (las visitas de un grupo comparten datos y corren una detrás de otra):
//
//   1. Lo que solo mira: las listas con datos, cada detalle (pedido, ticket, transferencia), el formulario del
//      depósito en sus variantes, «Mi alquiler» con deuda, y las pantallas de jornada que se empujan directo
//      (no tocan la base, salvo una fila de acompañante con id propio).
//   2. Lo que cambia algo y lo devuelve (`_dejarComoEstaba…`): pedidos rechazados al sincronizar (ids
//      `ped-c-*`), un depósito devuelto (`dep-c-devuelto`) y el alquiler pagado, pagado de más y sin cobrar
//      (la campaña y la cuenta de la semilla). Cada visita siembra al principio y deshace al final.
//   3. Lo destructivo, al final y por orden: confirmar lo recibido de `ped-demo-despachado-2` (el otro
//      despachado queda intacto), cancelar el pedido `ped-demo-autorizar`, cancelar la transferencia `tr-demo-1`,
//      registrar dos depósitos por retiro del coordinador ($ 800 y, para el alquiler, $ 400: la semilla deja
//      $ 1.700 en mano) y, la última de todas, la jornada: cierra la jornada vieja que abre
//      `sembrarJornadaVieja` (la «en curso» de antes ya la cierra esa función) y deja la cuenta sin jornada
//      abierta. Antes de esa última, lo que sube una foto de ticket (#824): el ticket de tarjeta de `tk7` y
//      un depósito de $ 300 en el banco (la semilla deja $ 1.700 en mano: 800 + 400 + 300).
//
// Lo que no se alcanza en el simulador, con el porqué:
//   - El selector del sistema de la cámara y la galería corre en otro proceso y el robot no lo opera: el punto de
//     entrada del recorrido pone un capturador de mentira (`CapturadorDelRecorrido`, `foto_falsa.dart`, #824) que
//     contesta con el logo de la app. Con eso se fotografían, ya al final (lo que registra algo va en la parte
//     destructiva), la vista previa, los datos y «Subiendo» del ticket de tarjeta y el depósito con foto, ticket
//     con datos y registrado.
//   - Sin red, error al guardar y cargando: la red del simulador anda y la base local responde al instante.
//   - Las campañas de baja del alquiler y las decisiones del coordinador (38C, `alquiler_decision`).
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart' show dbLocalProvider;
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart' show EstadoJob;
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart'
    show sesionProvider;
import 'package:colportores_mobile/features/jornada/domain/entities/jornada.dart';
import 'package:colportores_mobile/features/jornada/domain/usecases/jornadas_por_cerrar_use_case.dart'
    show JornadaPorCerrar;
import 'package:colportores_mobile/features/jornada/presentation/pages/jornadas_por_cerrar_page.dart';
import 'package:colportores_mobile/features/jornada/presentation/pages/resumen_jornada_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show MaterialPageRoute;

import 'pasos.dart';
import 'semilla.dart';

/// Una clave que `lib/` arma con una variable (`Key('tickets_fila_$id')`): no se puede comprobar escrita
/// completa en `lib/` (el test de claves solo mira las literales), así que se pasa por acá. Las comprueba el
/// arnés de Linux al correr la visita.
String _d(String clave) => clave;

// ---- Llegadas reales, desde la pestaña Cuenta ---------------------------------------------------------

const _aMisPedidos = <Paso>[K('cuenta_mis_pedidos'), Espera('pedidos_lista')];
const _aMisTickets = <Paso>[K('cuenta_mis_tickets'), Espera('tickets_lista')];
const _aTransferencias = <Paso>[K('cuenta_ver_transferencias'), Espera('transferencias_pagina')];
const _aMiAlquiler = <Paso>[K('cuenta_fila_alquiler'), Espera('alquiler_lista')];

/// El detalle de un pedido de la semilla (Cuenta → Mis pedidos → la fila), con lo que se fotografía ahí.
Visita _detalleDePedido(String nombre, String pedidoId, List<Paso> enElDetalle) =>
    Visita(nombre, 'cuenta', [
      ..._aMisPedidos,
      K('pedido_$pedidoId'),
      const Espera('pedido_detalle'),
      const Pausa(Duration(seconds: 1)),
      ...enElDetalle,
    ]);

/// El detalle de una fila de Mis tickets (`tickets_fila_<id>`: el id del depósito, o el del ticket suelto).
Visita _detalleDeTicket(String nombre, String filaId, List<Paso> enElDetalle) =>
    Visita(nombre, 'cuenta', [
      ..._aMisTickets,
      K(_d('tickets_fila_$filaId')),
      const Espera('ticket_detalle'),
      const Pausa(Duration(seconds: 1)),
      ...enElDetalle,
    ]);

/// El detalle de una transferencia de la semilla (Cuenta → Transferencias → la fila).
Visita _detalleDeTransferencia(String nombre, String transferenciaId, List<Paso> enElDetalle) =>
    Visita(nombre, 'cuenta', [
      ..._aTransferencias,
      K(_d('transferencia_$transferenciaId')),
      const Espera('detalle_transferencia_pagina'),
      const Pausa(Duration(seconds: 1)),
      ...enElDetalle,
    ]);

// ---- Las visitas ---------------------------------------------------------------------------------------

final visitasC = <Visita>[
  // =========== 1. Lo que solo mira ===========================================================================

  // Cuenta y Mi plata con datos (las mismas pantallas que el recorrido ya fotografió vacías).
  const Visita('cuenta-con-datos', 'cuenta', [
    Espera('cuenta_mis_tickets'),
    Espera('cuenta_depositado'),
    Pausa(Duration(seconds: 1)),
    C('cuenta-con-datos'),
  ]),
  Visita('mi-plata-en-mano-con-datos', 'cuenta', [
    const K('cuenta_enMano'),
    const Espera('mi_plata_lista'),
    Espera(_d('mi_plata_fila_enMano_0')),
    const Pausa(Duration(seconds: 1)),
    const C('mi-plata-en-mano-con-datos'),
    // Con «Por cobrar» abierto además, los dos juntos.
    K(_d('mi_plata_categoria_porCobrar'), navega: false),
    Espera(_d('mi_plata_fila_porCobrar_0')),
    const C('mi-plata-en-mano-y-por-cobrar-abiertos'),
  ]),
  Visita('mi-plata-por-cobrar-con-datos', 'cuenta', [
    const K('cuenta_porCobrar'),
    const Espera('mi_plata_lista'),
    Espera(_d('mi_plata_fila_porCobrar_0')),
    const Pausa(Duration(seconds: 1)),
    const C('mi-plata-por-cobrar-con-datos'),
  ]),
  Visita('mi-plata-depositado-con-datos', 'cuenta', [
    const K('cuenta_depositado'),
    const Espera('mi_plata_lista'),
    Espera(_d('mi_plata_fila_depositado_0')),
    const Espera('mi_plata_por_validar'),
    const Pausa(Duration(seconds: 1)),
    const C('mi-plata-depositado-con-datos'),
  ]),

  // Mis pedidos con sus cuatro filtros (el vacío del filtro no se alcanza: cada uno tiene pedidos).
  Visita('mis-pedidos-con-datos', 'cuenta', [
    ..._aMisPedidos,
    const Espera('pedido_${IdsDemo.pedDespachado}'),
    const Pausa(Duration(seconds: 1)),
    const C('mis-pedidos-con-datos'),
    K(_d('pedidos_filtro_porAutorizar'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-pedidos-por-autorizar'),
    K(_d('pedidos_filtro_autorizados'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-pedidos-autorizados'),
    K(_d('pedidos_filtro_recibidos'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-pedidos-recibidos'),
  ]),

  // El detalle de un pedido en cada estado (37B·02, 37B·03, 37C·02 y 37C·06).
  _detalleDePedido('pedido-despachado', IdsDemo.pedDespachado, const [C('pedido-despachado')]),
  _detalleDePedido('pedido-por-autorizar', IdsDemo.pedAutorizar, [
    const C('pedido-por-autorizar'),
    // «Cancelar pedido» pregunta antes (un diálogo: no apila pantalla). Se fotografía y se dice que no.
    const K('pedidos_boton_secundario', navega: false, ultimo: true),
    const Espera('pedido_no_cancelar'),
    const C('pedido-cancelar-pregunta'),
    const K('pedido_no_cancelar', navega: false),
    const Pausa(Duration(milliseconds: 800)),
  ]),
  _detalleDePedido('pedido-no-autorizado', IdsDemo.pedRechazado, const [C('pedido-no-autorizado')]),
  _detalleDePedido('pedido-recibido', IdsDemo.pedRecibido, const [C('pedido-recibido')]),
  _detalleDePedido('pedido-autorizado-con-menos', IdsDemo.pedAutorizado, const [
    C('pedido-autorizado-con-menos'),
  ]),

  // Confirmar lo recibido (37C): todo lo despachado, llegó menos, nada llegó y la hoja. Sin confirmar nada
  // (el pedido queda como estaba); la confirmación de verdad va al final, sobre el otro despachado.
  const Visita('confirmar-recibido', 'cuenta', [
    ..._aMisPedidos,
    K('pedido_${IdsDemo.pedDespachado}'),
    Espera('pedido_detalle'),
    K('pedidos_boton_principal', ultimo: true),
    Espera('pedido_recibir'),
    Espera('recibido_total'),
    Pausa(Duration(seconds: 1)),
    C('confirmar-recibido-todo'),
    K('recibido_menos_${IdsDemo.pedD2}', navega: false),
    Pausa(Duration(milliseconds: 600)),
    C('confirmar-recibido-llego-menos'),
    Fn('contar cero unidades de cada línea', _contarCero),
    Espera('recibido_nada_llego'),
    Pausa(Duration(milliseconds: 600)),
    C('confirmar-recibido-nada-llego'),
    // Con una unidad de una línea ya se puede confirmar: la hoja pregunta antes de guardar.
    K('recibido_mas_${IdsDemo.pedD2}', navega: false),
    K('pedidos_boton_principal', navega: false, ultimo: true),
    Espera('recibido_hoja'),
    Pausa(Duration(seconds: 1)),
    C('confirmar-recibido-hoja'),
    K('recibido_hoja_volver', navega: false),
    Pausa(Duration(milliseconds: 800)),
  ]),

  // Mis tickets con datos y sus filtros (38B·01).
  Visita('mis-tickets-con-datos', 'cuenta', [
    ..._aMisTickets,
    Espera(_d('tickets_fila_${IdsDemo.dep1}')),
    const Pausa(Duration(seconds: 1)),
    const C('mis-tickets-con-datos'),
    K(_d('tickets_filtro_porValidar'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-tickets-por-validar'),
    K(_d('tickets_filtro_rechazados'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-tickets-rechazados'),
    K(_d('tickets_filtro_alquiler'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('mis-tickets-de-alquiler'),
  ]),

  // El detalle de un ticket en cada estado (38B·02 y 38B·03). La foto dice «Foto sin enviar»: la semilla no
  // tiene fotos y el teléfono de demostración no tiene dónde pedirlas.
  _detalleDeTicket('ticket-por-validar', IdsDemo.dep1, const [C('ticket-por-validar')]),
  _detalleDeTicket('ticket-validado', IdsDemo.dep2, const [C('ticket-validado')]),
  _detalleDeTicket('ticket-rechazado', IdsDemo.dep3, const [C('ticket-rechazado')]),
  _detalleDeTicket('ticket-retiro-del-coordinador', IdsDemo.dep4, const [
    C('ticket-retiro-del-coordinador'),
  ]),
  _detalleDeTicket('ticket-en-cola', IdsDemo.dep6, const [C('ticket-en-cola')]),
  _detalleDeTicket('ticket-de-alquiler-validado', IdsDemo.dep5, const [
    C('ticket-de-alquiler-validado'),
  ]),
  _detalleDeTicket('ticket-de-cobro-con-tarjeta-rechazado', IdsDemo.tk7, const [
    C('ticket-de-cobro-con-tarjeta-rechazado'),
  ]),

  // La foto del ticket de un cobro con tarjeta (29C): llega desde el ticket rechazado con «Cargar de nuevo».
  // Se queda en el primer paso, la cámara (ver la cabecera: «Sacar foto» abre la cámara del sistema).
  _detalleDeTicket('ticket-de-tarjeta', IdsDemo.tk7, const [
    K('ticket_cargar_de_nuevo'),
    Espera('ticket_pagina'),
    Espera('ticket_sacar_foto'),
    Pausa(Duration(seconds: 1)),
    C('ticket-de-tarjeta-camara'),
  ]),

  // Registrar depósito: el formulario desde cada puerta y en cada variante que se alcanza sin foto.
  Visita('registrar-deposito', 'cuenta', [
    const K('cuenta_registrar_deposito'),
    const Espera('deposito_pagina'),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-banco'),
    const Fn('elegir tarjeta de débito', _tarjetaDeDebito),
    K(_d('deposito_destino_1'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-oficina'),
    K(_d('deposito_destino_2'), navega: false),
    const Espera('deposito_retiro_sin_foto'),
    const C('registrar-deposito-retiro'),
    K(_d('deposito_destino_0'), navega: false),
    K(_d('deposito_concepto_1'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-de-alquiler'),
    K(_d('deposito_concepto_0'), navega: false),
    // Más de lo que hay en mano (33D-02).
    const W('deposito_monto', '999999'),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-mas-de-lo-que-tenes'),
    // Un monto bien y sin foto: el botón apagado marca qué falta (38A-04).
    const W('deposito_monto', '800'),
    const K('deposito_cta', navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-falta-la-foto'),
    // La hoja de dónde sacar la foto (si el teléfono tiene cámara: en el simulador sí).
    const Fn('abrir la hoja de la foto del ticket', _hojaDeLaFoto),
  ]),
  const Visita('registrar-deposito-desde-cargar-ticket', 'cuenta', [
    K('cuenta_cargar_ticket'),
    Espera('deposito_pagina'),
    Pausa(Duration(seconds: 1)),
    C('registrar-deposito-desde-cargar-ticket'),
  ]),
  const Visita('registrar-deposito-desde-mis-tickets', 'cuenta', [
    K('cuenta_mis_tickets'),
    Espera('tickets_lista'),
    K('tickets_cargar'),
    Espera('deposito_pagina'),
    Pausa(Duration(seconds: 1)),
    C('registrar-deposito-desde-mis-tickets'),
  ]),
  const Visita('registrar-deposito-desde-mi-plata', 'cuenta', [
    K('cuenta_enMano'),
    Espera('mi_plata_lista'),
    K('mi_plata_registrar_deposito'),
    Espera('deposito_pagina'),
    Pausa(Duration(seconds: 1)),
    C('registrar-deposito-desde-mi-plata'),
  ]),
  // «Cargar de nuevo» un depósito rechazado: el monto, el destino y el concepto vienen cargados; la foto no.
  _detalleDeTicket('registrar-deposito-cargar-de-nuevo', IdsDemo.dep3, const [
    K('ticket_cargar_de_nuevo'),
    Espera('deposito_pagina'),
    Pausa(Duration(seconds: 1)),
    C('registrar-deposito-cargar-de-nuevo'),
  ]),

  // Mi alquiler con deuda y, desde ahí, el pago de alquiler (la campaña ya viene decidida).
  Visita('alquiler', 'cuenta', [
    ..._aMiAlquiler,
    Espera(_d('alquiler_bloque_0')),
    const Pausa(Duration(seconds: 1)),
    const C('alquiler-con-deuda'),
    K(_d('alquiler_cargar_pago_0')),
    const Espera('deposito_campania_decidida'),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-desde-mi-alquiler'),
    const Atras(),
    const Pausa(Duration(seconds: 1)),
    const C('alquiler-con-el-pago-al-final'),
  ]),

  // Transferencias con datos y el detalle de cada una (40B).
  Visita('transferencias-con-datos', 'cuenta', [
    ..._aTransferencias,
    Espera(_d('transferencia_${IdsDemo.tr1}')),
    const Pausa(Duration(seconds: 1)),
    const C('transferencias-con-datos'),
    K(_d('transferencias_filtro_porAutorizar'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('transferencias-por-autorizar'),
    K(_d('transferencias_filtro_autorizadas'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('transferencias-autorizadas'),
    K(_d('transferencias_filtro_cerradas'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('transferencias-cerradas'),
  ]),
  _detalleDeTransferencia('transferencia-pedida-por-autorizar', IdsDemo.tr1, const [
    C('transferencia-pedida-por-autorizar'),
    // «Cancelar transferencia» pregunta en una hoja; se fotografía y se dice que no.
    K('detalle_transferencia_cancelar', navega: false),
    Espera('transferencia_cancelar_no'),
    Pausa(Duration(seconds: 1)),
    C('transferencia-cancelar-pregunta'),
    K('transferencia_cancelar_no', navega: false),
    Pausa(Duration(milliseconds: 800)),
  ]),
  _detalleDeTransferencia('transferencia-te-la-piden', IdsDemo.tr2, const [
    C('transferencia-te-la-piden'),
  ]),
  _detalleDeTransferencia('transferencia-rechazada', IdsDemo.tr3, const [
    C('transferencia-rechazada'),
  ]),
  _detalleDeTransferencia('transferencia-autorizada', IdsDemo.tr4, const [
    C('transferencia-autorizada'),
  ]),

  // Jornada: «¿A qué hora terminaste?» de una jornada que quedó abierta con otra después. La pantalla se
  // empuja directo con una jornada fabricada (con la raíz de la app real reemplazaría Inicio): al montarse
  // abre sola la pantalla de corregir. La hora cae al día siguiente (la nota de 21A). Cerrar no se toca: la
  // jornada no existe en la base.
  const Visita('jornadas-por-cerrar', 'hoy', [
    Fn('empujar la pantalla de jornadas por cerrar', _empujarJornadasPorCerrar),
    Espera('corregir_jornada_mensaje'),
    Pausa(Duration(seconds: 1)),
    C('jornadas-por-cerrar-corregir'),
    K('corregir_jornada_elegir_hora', navega: false),
    Espera('hoja_hora_ajuste'),
    Pausa(Duration(seconds: 1)),
    C('jornadas-por-cerrar-hoja-de-hora'),
    K('hoja_hora_valor', navega: false),
    Espera('hoja_hora_campo'),
    W('hoja_hora_campo', '01:30'),
    Pausa(Duration(milliseconds: 800)),
    C('jornadas-por-cerrar-otra-hora'),
    K('hoja_hora_usar_escrita', navega: false),
    Pausa(Duration(seconds: 1)),
    Espera('corregir_jornada_cerrar'),
    C('jornadas-por-cerrar-hora-elegida'),
    // Corregir no tiene atrás (tiene una hora válida que elegir): se la cierra por el navegador.
    Fn('cerrar la pantalla de corregir', _cerrarLaDeArriba),
    Espera('jornadas_por_cerrar_explicacion'),
    Pausa(Duration(seconds: 1)),
    C('jornadas-por-cerrar'),
  ]),

  // El cierre del día (21J·03), empujado con jornadas fabricadas de hoy: la primera sin quien la acompañe
  // (con el aviso para el coordinador) y la segunda con «Te acompañó: Daniel Rojas». La tendencia contra la
  // jornada de hace tres días sale sola.
  const Visita('resumen-jornada-sin-acompaniante', 'hoy', [
    Fn('empujar el resumen de una jornada', _empujarResumenSinAcompaniante),
    Espera('jornada_resumen'),
    Pausa(Duration(seconds: 1)),
    C('resumen-jornada-sin-acompaniante'),
  ]),
  const Visita('resumen-jornada-con-acompaniante', 'hoy', [
    Fn('empujar el resumen de una jornada acompañada', _empujarResumenConAcompaniante),
    Espera('jornada_resumen'),
    Pausa(Duration(seconds: 1)),
    C('resumen-jornada-con-acompaniante'),
  ]),

  // =========== 2. Lo que cambia algo y lo devuelve ======================================================

  // Pedidos que el servidor rechazó al sincronizar: «No se envió» (#748) y «No se pudo confirmar» (#805, con
  // y sin «Volver a confirmar»). Salen de la cola de sync con un job en INVALID; al final se borran con su cola.
  const Visita('pedidos-rechazados-al-sincronizar', 'cuenta', [
    Fn('sembrar los pedidos rechazados', _sembrarPedidosRechazados),
    ..._aMisPedidos,
    Espera('pedido_$_noSeEnvio'),
    Pausa(Duration(seconds: 1)),
    C('mis-pedidos-con-rechazados'),
    K('pedido_$_noSeEnvio'),
    Espera('pedido_detalle'),
    Pausa(Duration(seconds: 1)),
    C('pedido-no-se-envio'),
    Atras(),
    K('pedido_$_noSePudoConfirmar'),
    Espera('pedido_detalle'),
    Pausa(Duration(seconds: 1)),
    C('pedido-no-se-pudo-confirmar'),
    // «Volver a confirmar» reabre el conteo, que arranca de lo que había contado.
    K('pedidos_boton_principal', ultimo: true),
    Espera('pedido_recibir'),
    Pausa(Duration(seconds: 1)),
    C('confirmar-recibido-volver-a-confirmar'),
    Atras(),
    Atras(),
    K('pedido_$_horaNoValida'),
    Espera('pedido_detalle'),
    Pausa(Duration(seconds: 1)),
    C('pedido-no-se-pudo-confirmar-por-la-hora'),
    Fn('borrar los pedidos rechazados', _borrarPedidosRechazados),
  ]),

  // Un depósito que el coordinador devolvió (38B, «Devuelto»).
  Visita('ticket-devuelto', 'cuenta', [
    const Fn('sembrar el depósito devuelto', _sembrarDepositoDevuelto),
    ..._aMisTickets,
    K(_d('tickets_fila_$_depositoDevuelto')),
    const Espera('ticket_detalle'),
    const Pausa(Duration(seconds: 1)),
    const C('ticket-devuelto'),
    const Fn('borrar el depósito devuelto', _borrarDepositoDevuelto),
  ]),

  // Mi alquiler pagado (38C·03), con lo pagado de más que bajó la deuda con la casa y, por último, cuando la
  // campaña deja de cobrar mientras la pantalla está abierta (38C·04).
  const Visita('alquiler-pagado', 'cuenta', [
    Fn('pagar el resto del alquiler', _pagarElRestoDelAlquiler),
    ..._aMiAlquiler,
    Pausa(Duration(seconds: 1)),
    C('alquiler-pagado'),
    Fn('trasladar lo pagado de más', _trasladarLoPagadoDeMas),
    Espera('alquiler_de_mas'),
    Pausa(Duration(seconds: 1)),
    C('alquiler-pagado-de-mas'),
    Fn('quitar el alquiler de la campaña', _quitarElAlquiler),
    Espera('alquiler_sin_alquiler'),
    Pausa(Duration(seconds: 1)),
    C('alquiler-la-campania-no-cobra'),
    Fn('dejar el alquiler como estaba', _dejarElAlquilerComoEstaba),
  ]),

  // =========== 3. Lo destructivo, en este orden ==========================================================

  // Confirmar lo recibido de verdad, sobre el segundo despachado (#233): lo guardado cambia a «Recibido».
  const Visita('confirmar-recibido-listo', 'cuenta', [
    ..._aMisPedidos,
    K('pedido_${IdsDemo.pedDespachado2}'),
    Espera('pedido_detalle'),
    K('pedidos_boton_principal', ultimo: true),
    Espera('pedido_recibir'),
    // Llegó una unidad menos de las revistas: el aviso de que la deuda no se descuenta sola (37C·04).
    K('recibido_menos_ped-d2-l2', navega: false),
    Pausa(Duration(seconds: 1)),
    C('confirmar-recibido-faltante'),
    K('pedidos_boton_principal', navega: false, ultimo: true),
    Espera('recibido_hoja'),
    K('recibido_hoja_confirmar', navega: false),
    Pausa(Duration(seconds: 3)),
    C('confirmar-recibido-listo'),
  ]),

  // Cancelar un pedido por autorizar (37B·03): el diálogo, el sí, y el pedido cancelado en el detalle.
  const Visita('pedido-cancelado', 'cuenta', [
    ..._aMisPedidos,
    K('pedido_${IdsDemo.pedAutorizar}'),
    Espera('pedido_detalle'),
    K('pedidos_boton_secundario', navega: false, ultimo: true),
    Espera('pedido_si_cancelar'),
    K('pedido_si_cancelar', navega: false),
    Pausa(Duration(seconds: 3)),
    C('pedido-cancelado'),
  ]),

  // Cancelar la transferencia pedida (40B·03): la hoja, el sí (cierra el detalle) y la lista con la cancelada.
  const Visita('transferencia-cancelada', 'cuenta', [
    ..._aTransferencias,
    K('transferencia_${IdsDemo.tr1}'),
    Espera('detalle_transferencia_pagina'),
    K('detalle_transferencia_cancelar', navega: false),
    Espera('transferencia_cancelar_si'),
    K('transferencia_cancelar_si', navega: false),
    Espera('transferencias_pagina'),
    Pausa(Duration(seconds: 3)),
    C('transferencias-con-la-cancelada'),
    K('transferencia_${IdsDemo.tr1}'),
    Espera('detalle_transferencia_aviso'),
    Pausa(Duration(seconds: 1)),
    C('transferencia-cancelada'),
  ]),

  // Registrar un depósito por retiro del coordinador (no pide foto): el antes y el después, y «Ver mis
  // tickets» con el depósito nuevo «En cola» (no hay red que lo suba).
  Visita('registrar-deposito-registrado', 'cuenta', [
    const K('cuenta_registrar_deposito'),
    const Espera('deposito_pagina'),
    const W('deposito_monto', '800'),
    K(_d('deposito_destino_2'), navega: false),
    const Espera('deposito_retiro_sin_foto'),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-completo'),
    const K('deposito_cta', navega: false),
    const Espera('deposito_listo'),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-registrado'),
    const K('deposito_ver_mis_tickets'),
    const Espera('tickets_lista'),
    const Pausa(Duration(seconds: 2)),
    const C('mis-tickets-con-el-deposito-nuevo'),
  ]),

  // Pagar el alquiler (también por retiro): al volver, Mi alquiler dice que hay un pago por validar (38C·02).
  Visita('alquiler-con-pago-por-validar', 'cuenta', [
    ..._aMiAlquiler,
    K(_d('alquiler_cargar_pago_0')),
    const Espera('deposito_campania_decidida'),
    const W('deposito_monto', '400'),
    K(_d('deposito_destino_2'), navega: false),
    const Espera('deposito_retiro_sin_foto'),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-de-alquiler-completo'),
    const K('deposito_cta', navega: false),
    const Espera('deposito_listo'),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-de-alquiler-registrado'),
    const K('deposito_listo'),
    Espera(_d('alquiler_por_validar_0')),
    const Pausa(Duration(seconds: 2)),
    const C('alquiler-con-pago-por-validar'),
  ]),

  // La foto del ticket de un cobro con tarjeta, de punta a punta (29C-01 a 29C-03 y los datos de 38A-01): «Cargar de
  // nuevo» desde el ticket rechazado (`tk7`), «Sacar foto» con la cámara del recorrido, la vista previa, «Sacar otra»
  // y «Elegir de la galería» (la misma vista previa por el otro camino), los datos vacíos y llenos, y «Enviar ticket»:
  // sin servidor de fotos el ticket queda «Subiendo» (la foto sube cuando la fila llega al servidor).
  _detalleDeTicket('ticket-de-tarjeta-con-foto', IdsDemo.tk7, const [
    K('ticket_cargar_de_nuevo'),
    Espera('ticket_sacar_foto'),
    K('ticket_sacar_foto', navega: false),
    Espera('ticket_se_lee_bien'),
    Pausa(Duration(seconds: 1)),
    C('ticket-de-tarjeta-vista-previa'),
    K('ticket_sacar_otra', navega: false),
    Espera('ticket_galeria'),
    K('ticket_galeria', navega: false),
    Espera('ticket_se_lee_bien'),
    Pausa(Duration(seconds: 1)),
    C('ticket-de-tarjeta-vista-previa-de-la-galeria'),
    K('ticket_se_lee_bien', navega: false),
    Espera('ticket_monto'),
    Pausa(Duration(seconds: 1)),
    C('ticket-de-tarjeta-datos-vacios'),
    W('ticket_monto', '1500'),
    W('ticket_autorizacion', '847213'),
    Pausa(Duration(milliseconds: 600)),
    C('ticket-de-tarjeta-con-datos'),
    K('ticket_enviar', navega: false),
    Espera('ticket_subiendo', tope: Duration(seconds: 60)),
    Pausa(Duration(seconds: 1)),
    C('ticket-de-tarjeta-subiendo'),
  ]),

  // Un depósito en el banco con la foto de su ticket (38A-01 y 38A-06): «Sacar foto del ticket» → la hoja → «Elegir de
  // la galería» (la galería del recorrido), el ticket con la foto, la referencia y la tarjeta, el registro con su
  // antes y después, y «Ver mis tickets» con el depósito nuevo.
  Visita('registrar-deposito-con-ticket', 'cuenta', [
    const K('cuenta_registrar_deposito'),
    const Espera('deposito_pagina'),
    const W('deposito_monto', '300'),
    const K('deposito_foto', navega: false),
    const Espera('deposito_foto_galeria'),
    const K('deposito_foto_galeria', navega: false),
    const Espera('deposito_foto_miniatura'),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-con-la-foto'),
    const W('deposito_referencia', '847213'),
    K(_d('deposito_tarjeta_0'), navega: false),
    const Pausa(Duration(milliseconds: 600)),
    const C('registrar-deposito-ticket-con-datos'),
    const K('deposito_cta', navega: false),
    const Espera('deposito_listo', tope: Duration(seconds: 60)),
    const Pausa(Duration(seconds: 1)),
    const C('registrar-deposito-con-ticket-registrado'),
    const K('deposito_ver_mis_tickets'),
    const Espera('tickets_lista'),
    const Pausa(Duration(seconds: 2)),
    const C('mis-tickets-con-el-deposito-con-foto'),
  ]),

  // La jornada, lo último de todo: la jornada vieja sin cerrar (la que deja `sembrarJornadaVieja`) por el camino
  // real de Hoy → Finalizar → «¿A qué hora terminaste?» → el cierre del día. Cierra la jornada vieja y deja la
  // cuenta sin jornada abierta.
  const Visita('corregir-jornada', 'hoy', [
    Fn('dejar una jornada vieja sin cerrar', sembrarJornadaVieja),
    Pausa(Duration(seconds: 3)),
    Espera('jornada_finalizar'),
    C('hoy-con-la-jornada-sin-cerrar'),
    K('jornada_finalizar'),
    Espera('finalizar_cerrar'),
    Pausa(Duration(seconds: 1)),
    C('finalizar-la-jornada-sin-cerrar'),
    K('finalizar_cerrar'),
    Espera('corregir_jornada_mensaje'),
    Pausa(Duration(seconds: 1)),
    C('corregir-jornada'),
    K('corregir_jornada_elegir_hora', navega: false),
    Espera('hoja_hora_ajuste'),
    Pausa(Duration(seconds: 1)),
    C('corregir-jornada-hoja-de-hora'),
    K('hoja_hora_valor', navega: false),
    Espera('hoja_hora_campo'),
    W('hoja_hora_campo', '19:40'),
    Pausa(Duration(milliseconds: 800)),
    C('corregir-jornada-otra-hora'),
    K('hoja_hora_usar_escrita', navega: false),
    Pausa(Duration(seconds: 1)),
    C('corregir-jornada-hora-elegida'),
    // Cierra la jornada vieja: «Finalizar» se reemplaza por el cierre del día.
    K('corregir_jornada_cerrar'),
    Espera('jornada_resumen'),
    Pausa(Duration(seconds: 2)),
    C('resumen-jornada'),
  ]),
];

// ---- Pasos con código propio -------------------------------------------------------------------------------

/// Baja a cero las unidades de cada línea del pedido despachado (la de las revistas ya bajó una). Con eso
/// «Confirmar lo recibido» se apaga y la pantalla dice «Nada llegó» (37C).
Future<void> _contarCero(ManosDelRobot robot) async {
  for (final (linea, unidades) in [(IdsDemo.pedD2, 1), (IdsDemo.pedD1, 4), (IdsDemo.pedD3, 20)]) {
    for (var i = 0; i < unidades; i++) {
      await robot.tocarClave('recibido_menos_$linea');
    }
  }
}

/// Abre la hoja de dónde sacar la foto del depósito, la fotografía y la cierra (el botón no existe en un teléfono
/// sin cámara: el arnés de Linux no tiene capturador y no la ve; el simulador sí).
Future<void> _hojaDeLaFoto(ManosDelRobot robot) async {
  if (!robot.hayClave('deposito_foto')) return;
  await robot.tocarClave('deposito_foto');
  await robot.esperar(() => robot.hayClave('deposito_foto_camara'), 'la hoja de la foto');
  await robot.pausa(const Duration(seconds: 1));
  await robot.capturar('registrar-deposito-hoja-de-la-foto');
  await robot.navegador.maybePop();
  await robot.pausa(const Duration(seconds: 1));
}

/// Marca «Débito» en «Tarjeta» y fotografía el formulario (esa parte es del ticket del banco, que solo se dibuja
/// si el teléfono tiene cámara: el arnés de Linux no la tiene y se salta el paso; el simulador sí).
Future<void> _tarjetaDeDebito(ManosDelRobot robot) async {
  if (!robot.hayClave('deposito_tarjeta_0')) return;
  await robot.tocarClave('deposito_tarjeta_0');
  await robot.pausa(const Duration(milliseconds: 600));
  await robot.capturar('registrar-deposito-con-tarjeta');
}

/// Cierra la pantalla de más arriba por el navegador (las que tienen un `PopScope` no se cierran con el atrás).
Future<void> _cerrarLaDeArriba(ManosDelRobot robot) async {
  robot.navegador.pop();
  await robot.pausa(const Duration(seconds: 2));
}

DateTime _hace(int dias, int hora, [int minuto = 0]) {
  final ahora = DateTime.now();
  return DateTime(ahora.year, ahora.month, ahora.day - dias, hora, minuto).toUtc();
}

Jornada _jornada(String id, String colportorId, DateTime inicio, [DateTime? fin]) => Jornada(
  id: id,
  colportorId: colportorId,
  inicio: inicio,
  fin: fin,
  auditoria: Auditoria(createdAt: inicio, updatedAt: fin ?? inicio),
);

/// «Jornadas por cerrar» con una jornada de hace tres días (20:30) y la siguiente de hace dos (9:00): el fin
/// cae al día siguiente.
Future<void> _empujarJornadasPorCerrar(ManosDelRobot robot) async {
  final sesion = robot.contenedor.read(sesionProvider).value!;
  final pendiente = JornadaPorCerrar(
    jornada: _jornada('jor-c-por-cerrar', sesion.usuarioId, _hace(3, 20, 30)),
    inicioSiguiente: _hace(2, 9),
  );
  await robot.empujar(
    MaterialPageRoute<void>(
      builder: (_) => JornadasPorCerrarPage(sesion: sesion, pendientes: [pendiente]),
    ),
  );
}

Future<void> _empujarResumenSinAcompaniante(ManosDelRobot robot) async {
  final jornada = _jornada(
    'jor-c-resumen-1',
    sembrado.colportorId,
    _hace(0, 10, 30),
    _hace(0, 14, 5),
  );
  await robot.empujar(
    MaterialPageRoute<void>(builder: (_) => ResumenJornadaPage(jornada: jornada)),
  );
}

Future<void> _empujarResumenConAcompaniante(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  final jornada = _jornada(
    'jor-c-resumen-2',
    sembrado.colportorId,
    _hace(0, 9, 15),
    _hace(0, 13, 40),
  );
  final ahora = DateTime.now().toUtc();
  await db
      .into(db.jornadaAcompaniantes)
      .insertOnConflictUpdate(
        JornadaAcompaniantesCompanion.insert(
          id: 'jac-c-1',
          jornadaId: jornada.id,
          acompanianteId: 'coord-demo',
          createdAt: ahora,
          updatedAt: ahora,
          createdBy: Value(sembrado.colportorId),
          syncVersion: const Value(1),
        ),
      );
  await robot.empujar(
    MaterialPageRoute<void>(builder: (_) => ResumenJornadaPage(jornada: jornada)),
  );
}

// ---- Pedidos rechazados al sincronizar ------------------------------------------------------------------------

const _noSeEnvio = 'ped-c-no-envio';
const _noSePudoConfirmar = 'ped-c-cont-de-mas';
const _horaNoValida = 'ped-c-hora';
const _pedidosRechazados = [_noSeEnvio, _noSePudoConfirmar, _horaNoValida];

Future<void> _sembrarPedidosRechazados(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  final yo = sembrado.colportorId;

  Future<void> pedido(
    String id,
    String estado,
    int dias,
    int numero, {
    DateTime? despachado,
    DateTime? recibido,
    int? recibidas,
  }) async {
    await db
        .into(db.pedidosCasaEditora)
        .insertOnConflictUpdate(
          PedidosCasaEditoraCompanion.insert(
            id: id,
            colportorId: yo,
            fechaPedido: _hace(dias, 12),
            estado: estado,
            createdAt: _hace(dias, 12),
            updatedAt: _hace(dias, 12),
            createdBy: Value(yo),
            montoTotal: const Value(400000),
            numero: Value(estado == 'PENDIENTE_AUTORIZACION' ? null : numero),
            despachadoEn: Value(despachado),
            recibidoEn: Value(recibido),
            syncVersion: const Value(7),
          ),
        );
    await db
        .into(db.pedidoItems)
        .insertOnConflictUpdate(
          PedidoItemsCompanion.insert(
            id: '$id-l1',
            pedidoId: id,
            productoId: IdsDemo.pJovenes,
            cantidad: 4,
            cantidadRecibida: Value(recibidas),
            precioUnitario: const Value(100000),
            createdAt: _hace(dias, 12),
            updatedAt: _hace(dias, 12),
            createdBy: Value(yo),
            syncVersion: const Value(3),
          ),
        );
  }

  Future<void> rechazo(
    String id,
    String op,
    String codigo,
    int n, {
    String entidad = 'pedido_casa_editora',
  }) => db
      .into(db.syncQueue)
      .insertOnConflictUpdate(
        SyncQueueCompanion.insert(
          id: 'job-c-$n',
          clientOpId: 'op-c-$n',
          entity: entidad,
          op: op,
          payload: '{}',
          createdAt: DateTime.now().toUtc(),
          state: EstadoJob.invalid,
          code: Value(codigo),
          rowPk: Value(id),
        ),
      );

  // Sin número: nunca llegó. El alta quedó rechazada por la fecha fuera de la campaña (42501).
  await pedido(_noSeEnvio, 'PENDIENTE_AUTORIZACION', 1, 0);
  await rechazo(_noSeEnvio, 'insert', '42501', 1);
  // Lo recibido: contó 5 de 4 (RC003, se corrige) y la hora del teléfono no vale (RC004, en iOS sin botón).
  await pedido(
    _noSePudoConfirmar,
    'RECIBIDO',
    3,
    234,
    despachado: _hace(2, 10),
    recibido: _hace(1, 9),
    recibidas: 5,
  );
  // El servidor levanta RC003 sobre la línea que pasa de lo despachado y el pedido vuelve RC002 por consecuencia.
  await rechazo(_noSePudoConfirmar, 'update', 'RC002', 2);
  await rechazo('$_noSePudoConfirmar-l1', 'update', 'RC003', 4, entidad: 'pedido_item');
  await pedido(
    _horaNoValida,
    'RECIBIDO',
    4,
    235,
    despachado: _hace(3, 10),
    recibido: _hace(2, 9),
    recibidas: 4,
  );
  await rechazo(_horaNoValida, 'update', 'RC004', 3);
}

Future<void> _borrarPedidosRechazados(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await (db.delete(
    db.syncQueue,
  )..where((j) => j.id.isIn(['job-c-1', 'job-c-2', 'job-c-3', 'job-c-4']))).go();
  await (db.delete(db.pedidoItems)..where((l) => l.pedidoId.isIn(_pedidosRechazados))).go();
  await (db.delete(db.pedidosCasaEditora)..where((p) => p.id.isIn(_pedidosRechazados))).go();
}

// ---- Un depósito devuelto -----------------------------------------------------------------------------------------

const _depositoDevuelto = 'dep-c-devuelto';

Future<void> _sembrarDepositoDevuelto(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await db
      .into(db.depositos)
      .insertOnConflictUpdate(
        DepositosCompanion.insert(
          id: _depositoDevuelto,
          monto: 15000,
          fecha: _hace(2, 12),
          destino: 'RETIRO_COORDINADOR',
          concepto: 'CASA_EDITORA',
          createdAt: _hace(2, 12),
          updatedAt: _hace(1, 12),
          createdBy: Value(sembrado.colportorId),
          anuladoAt: Value(_hace(1, 12)),
          syncVersion: const Value(1),
        ),
      );
}

Future<void> _borrarDepositoDevuelto(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await (db.delete(db.depositos)..where((d) => d.id.equals(_depositoDevuelto))).go();
}

// ---- Mi alquiler pagado -------------------------------------------------------------------------------------------

const _pagoDelResto = 'dep-c-alquiler-resto';

/// Lo que le falta al alquiler de la semilla ($ 1.850 menos los $ 600 que ya validó el coordinador), validado.
Future<void> _pagarElRestoDelAlquiler(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await db
      .into(db.depositos)
      .insertOnConflictUpdate(
        DepositosCompanion.insert(
          id: _pagoDelResto,
          monto: 125000,
          fecha: _hace(2, 12),
          destino: 'RETIRO_COORDINADOR',
          concepto: 'ALQUILER',
          campaniaId: const Value(IdsDemo.campania),
          createdAt: _hace(2, 12),
          updatedAt: _hace(1, 12),
          createdBy: Value(sembrado.colportorId),
          validadoEn: Value(_hace(1, 12)),
          validadoPor: const Value('coord-demo'),
          syncVersion: const Value(1),
        ),
      );
}

/// La cuenta del colportor dice que el servidor pasó $ 300 de alquiler pagado de más a la deuda con la casa.
Future<void> _trasladarLoPagadoDeMas(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await (db.update(db.cuentasColportor)..where((c) => c.id.equals(IdsDemo.cuentaDemo))).write(
    const CuentasColportorCompanion(alquilerTrasladado: Value(30000)),
  );
}

Future<void> _quitarElAlquiler(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await (db.update(db.campanias)..where((c) => c.id.equals(IdsDemo.campania))).write(
    const CampaniasCompanion(alquilerMonto: Value(0)),
  );
}

/// Deshace los tres cambios de arriba (el alquiler de la semilla es 185000 centavos).
Future<void> _dejarElAlquilerComoEstaba(ManosDelRobot robot) async {
  final db = robot.contenedor.read(dbLocalProvider)!;
  await (db.update(db.campanias)..where((c) => c.id.equals(IdsDemo.campania))).write(
    const CampaniasCompanion(alquilerMonto: Value(185000)),
  );
  await (db.update(db.cuentasColportor)..where((c) => c.id.equals(IdsDemo.cuentaDemo))).write(
    const CuentasColportorCompanion(alquilerTrasladado: Value(0)),
  );
  await (db.delete(db.depositos)..where((d) => d.id.equals(_pagoDelResto))).go();
}
