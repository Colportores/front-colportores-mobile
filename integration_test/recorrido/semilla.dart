// La semilla de la cuenta de demostración del recorrido de iOS (#815).
//
// La app del recorrido corre sin backend (`TransporteSinBackend`: el pull no baja nada) y con la base local
// vacía. Esta semilla deja en esa base lo que una cuenta con unos días de uso tendría, para que las pantallas
// que cuelgan de datos (ficha de persona, venta, cobro, cuotas, pedidos, tickets, alquiler, jornada…) se
// puedan fotografiar. Se corre UNA vez, después de las visitas de la cuenta vacía y antes de las visitas de los
// carriles A-D (`recorrido_ios.dart`: `_sembrar`). Es idempotente (ids fijos, `insertOnConflictUpdate`, y los
// casos de uso solo se llaman si la fila no existe), así que repetirla no duplica nada.
//
// Una sola campaña, una sola ciudad, las mismas casas y personas para todos: lo que pide cada carril comparte
// los ids de abajo. Todo lo que cae en la base lleva `created_by` = el colportor de la sesión (`yo`), porque es
// el filtro de casi todas las lecturas.
//
// ## Cómo se usa desde una visita
//
//   `IdsDemo.xxx`   ids fijos (constantes: se pueden usar en `const Key(...)`, p. ej.
//                   `K('persona_para_vender_${IdsDemo.epMaria}')`).
//   `sembrado`      lo que se sabe recién al sembrar (ids que arma la app: los renglones de una venta, las filas
//                   de entrega) y el colportor (`sembrado.colportorId`, sirve para los `abrir(colportorId: …)`).
//
// ## El mundo sembrado
//
// Catálogo (`_sembrarCatalogo`): ciudad `ciudadMvd` (Montevideo); campaña en curso «Campaña Primavera 2026»
// (`campania`, fin null, alquiler $ 1.850, límite de deuda $ 20.000) con su ciudad `campaniaCiudad` y la
// inscripción del colportor; `last_pull_at` = ahora (sin eso casi toda lectura dice «hace falta conexión»).
// Libros (precio general, centavos): `pConflicto` 1.500, `pDeseado` 1.800 (bonificable), `pHijos` 900 (en
// Montevideo 850: precio por ciudad), `pMedico` 1.200 (el que se elige en las colecciones), `pCamino` 50
// (misionero), `pRevista` 350; `pJovenes` está en los pedidos pero no tiene precio (no aparece al vender).
// Colecciones: `colBasica` (1 libro a elegir, base = pConflicto) 4.500 y `colFamilia` (2 a elegir, base =
// pDeseado + pHijos) 7.800. Compañeros de campaña `colOtro1` «Lucía Pereira» y `colOtro2` «Martín Silva»;
// coordinador «Daniel Rojas».
//
// Mapa (`_sembrarMapa`), todo propio del colportor:
//   `ubMataojo`  CASA «Mataojo 2044»        espacio `espMataojo`  persona `perMaria` «María Fernández»
//                (tel. 099 123 456; vínculo `epMaria`). Única persona de la casa. Con visita de entrevista
//                `visitaMaria` (hace 3 días), 3 notas (`notaMaria1..3`) + 1 borrada (`notaMariaBorrada`),
//                1 nota del lugar (`notaLugar`) + 1 borrada (`notaLugarBorrada`), y la cita de mañana 10:00
//                `agendaMaria` (con la nota «Llevar el catálogo.»).
//   `ubGrecia`   CASA «Grecia 3307»         espacio `espGrecia`   persona `perPedro` «Pedro Gómez»
//                (`epPedro`): el de las ventas con saldo, plan de cuotas, entrega sin fecha y venta vieja.
//   `ubItalia`   CASA «Av. Italia 1234»     espacio `espItalia`   persona `perJorge` «Jorge Pereira»
//                (`epJorge`): SIN teléfono, SIN notas, SIN historial (ficha vacía 32B·05; «Agregar teléfono»).
//   `ubEdificio` EDIFICIO «Av. Brasil 2700» deptos `espEdificio3B` (piso 3, persona `perLucia` «Lucía Techera»,
//                vínculo `epLucia`) y `espEdificio4A` (piso 4, sin personas).
//   `ubArtigas1/2` (CASA «Bulevar Artigas 1520», a ~170 m una de otra, con `espArtigas1/2`): el par de posibles
//                duplicados. NO los siembra `sembrarRecorrido`: la franja «posibles duplicados» sale en la Lista
//                para todo lo que se saque después. La visita de duplicados llama a `sembrarDuplicados(robot)`
//                justo antes de entrar (`Fn('sembrar duplicados', sembrarDuplicados)`), y va última entre las de
//                la Lista. La clave del par: `IdsDemo.parDuplicados` (`par_`/`revisar_` + esa clave).
//
// Ventas (`_sembrarVentas`; hechas con los casos de uso de la app, así que tienen su `house_status`, sus
// renglones y sus citas; los precios son los de arriba). Talonarios `D1001…`.
//   `ventaSaldo`    Pedro, 2 × El Conflicto de los Siglos = $ 3.000, SIN cobros, hace 1 día: cobro, plan de
//                   cuotas, devolución (nada que devolver «Ya pagó»: no), «¿Cuándo cobrar?».
//   `ventaParcial`  María, Conflicto + Deseado + Médico = $ 4.500, hace 2 días: cobro en efectivo `cobroParcial`
//                   ($ 1.500, hace 1 día, anulable) + cobro con tarjeta `cobroTarjeta` ($ 450, débito Visa, con
//                   `ticketTarjeta` RECHAZADO: «Falta/Cargar de nuevo»); saldo $ 2.550. Entregada.
//   `ventaCuotas`   Pedro, Deseado + Médico = $ 3.000 con plan semanal de 3 cuotas de $ 1.000 (citas
//                   `citaCuota1..3`; la 1.ª es hoy): cuotas de la venta y modificar cuotas.
//   `ventaEntrega`  María, 2 × Nuestros Hijos = $ 1.700 con entrega pendiente mañana 10:00 (fila de
//                   `sembrado.entregaIdsDe(ventaEntrega)`, cita de entrega en la Agenda).
//   `ventaSinFecha` Pedro, 1 × El Ministerio de Curación = $ 1.200 con entrega pendiente SIN fecha
//                   (`entregaSinFecha`; «Poner fecha»).
//   `ventaVieja`    Pedro, El Deseado = $ 1.800, hace 5 días (fuera del plazo de 72 h: no se anula ni se
//                   devuelve), con `cobroViejo` ($ 1.000 efectivo, hace 5 días). Entregada.
//   `ventaPagada`   María, 1 × Nuestros Hijos = $ 850, saldada con `cobroPagado` ($ 850), hace 2 días. Entregada.
//   Los renglones de cada venta: `sembrado.itemDe(venta, producto)` (id del `venta_item`, la clave de
//   `devolucion_fila_<id>`).
//
// Cuenta (`_sembrarCuenta`): «En mano» $ 1.700 (cobros en efectivo $ 3.400 − depósitos que restan $ 1.700),
// «Por cobrar» > 0, deuda con la casa $ 18.400 (`cuentaDemo`; en su historial hace 9 días eran $ 21.000).
//   Depósitos/tickets (`tickets_fila_<id>`): `dep1` por validar (banco, con `tk1`), `dep2` validado (oficina),
//   `dep3` RECHAZADO con motivo (banco: «Cargar de nuevo»), `dep4` retiro por el coordinador (sin foto),
//   `dep5` pago de ALQUILER validado ($ 600), `dep6` «En cola» (sync_version 0); `tk7` = ticket de tarjeta
//   rechazado (fila suelta, `tickets_fila_tk-demo-7`). Alquiler: la fila de Cuenta sale sola.
//   Pedidos (`pedido_<id>`): `pedDespachado` (#231, «¿Te llegó?», líneas `pedD_l1..3`), `pedDespachado2`
//   (#233, para confirmar sin gastar el anterior), `pedAutorizar` (#232, excede el límite, cancelable),
//   `pedRechazado` (#228, con motivo), `pedRecibido` (#221, faltó 1), `pedAutorizado` (#230, línea 5 → 3).
//   Transferencias (`transferencia_<id>`): `tr1` pedida por mí a Lucía (por autorizar, cancelable), `tr2` que
//   me piden (Martín), `tr3` rechazada con motivo («Pedir otra»), `tr4` autorizada.
//   Jornada: `jornadaPrevia` cerrada hace 3 días (9:00-13:30, con una venta dentro) para la tendencia.
//
// Jornada vieja sin cerrar (la de «¿A qué hora terminaste?»): NO está en `sembrarRecorrido` (dejaría dos
// jornadas abiertas y la raíz podría mostrar «Jornadas por cerrar»). La visita que la necesita llama a
// `sembrarJornadaVieja(robot)` (abre `IdsDemo.jornadaVieja`, hace 2 días a las 15:10, y cierra cualquier otra
// jornada abierta, p. ej. la de «jornada-en-curso», para que Hoy lea esta).
//
// ## Efectos de sembrar
// La Lista deja de estar vacía (el FAB pasa a `lista_nueva`), la Agenda tiene citas, «Registrar venta» ya lista
// personas, y Cuenta/Ventas/Inicio muestran plata. Las visitas que destruyen datos (anular un cobro, confirmar
// un pedido, cancelar una transferencia, registrar un depósito) tienen que ir al final de lo suyo o usar el
// segundo registro (`pedDespachado2`).
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart' show dbLocalProvider;
import 'package:colportores_mobile/core/domain/entities/auditoria.dart';
import 'package:colportores_mobile/datos/drift_sync_meta.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/agenda.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/franja_horaria.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/nota_de_campo.dart';
import 'package:colportores_mobile/features/agenda/domain/entities/tipo_agenda.dart';
import 'package:colportores_mobile/features/agenda/presentation/providers/agenda_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart'
    show sesionProvider;
import 'package:colportores_mobile/features/cobranzas/domain/entities/cuota.dart'
    show FrecuenciaDeCuotas;
import 'package:colportores_mobile/features/cobranzas/domain/usecases/armar_plan_de_cuotas_use_case.dart';
import 'package:colportores_mobile/features/cobranzas/domain/usecases/registrar_cobro_use_case.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'package:colportores_mobile/features/jornada/presentation/providers/jornada_actual_notifier.dart';
import 'package:colportores_mobile/features/mapa/presentation/providers/house_status_providers.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/componente_vendido.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/linea_de_venta.dart';
import 'package:colportores_mobile/features/ventas/domain/entities/nueva_venta.dart';
import 'package:colportores_mobile/features/ventas/domain/usecases/diferir_entrega_use_case.dart';
import 'package:colportores_mobile/features/ventas/domain/usecases/entregar_ahora_use_case.dart';
import 'package:colportores_mobile/features/ventas/domain/usecases/registrar_venta_use_case.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/entrega_providers.dart';
import 'package:colportores_mobile/features/ventas/presentation/providers/ventas_providers.dart';
import 'package:dartz/dartz.dart' show Either;
import 'package:drift/drift.dart'
    show BooleanExpressionOperators, Table, TableInfo, Value, Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pasos.dart';

// ---------------------------------------------------------------------------------------------------------
// Ids

/// Los ids fijos de la cuenta de demostración (ver la cabecera del archivo).
abstract final class IdsDemo {
  // Catálogo
  static const ciudadMvd = 'ciu-mvd';
  static const campania = 'camp-demo';
  static const campaniaCiudad = 'cc-demo';
  static const inscripcion = 'insc-demo';
  static const pConflicto = 'p-conflicto';
  static const pDeseado = 'p-deseado';
  static const pHijos = 'p-hijos';
  static const pMedico = 'p-medico';
  static const pCamino = 'p-camino';
  static const pRevista = 'p-revista';
  static const pJovenes = 'p-jovenes';
  static const colBasica = 'col-basica';
  static const colFamilia = 'col-familia';
  static const colOtro1 = 'col-otro-1';
  static const colOtro2 = 'col-otro-2';

  // Mapa
  static const ubMataojo = 'ub-mataojo';
  static const ubGrecia = 'ub-grecia';
  static const ubItalia = 'ub-italia';
  static const ubEdificio = 'ub-edificio';
  static const ubArtigas1 = 'ub-artigas-1';
  static const ubArtigas2 = 'ub-artigas-2';
  static const espMataojo = 'esp-mataojo';
  static const espGrecia = 'esp-grecia';
  static const espItalia = 'esp-italia';
  static const espEdificio3B = 'esp-edificio-3b';
  static const espEdificio4A = 'esp-edificio-4a';
  static const espArtigas1 = 'esp-artigas-1';
  static const espArtigas2 = 'esp-artigas-2';
  static const perMaria = 'per-maria';
  static const perPedro = 'per-pedro';
  static const perJorge = 'per-jorge';
  static const perLucia = 'per-lucia';
  static const epMaria = 'ep-maria';
  static const epPedro = 'ep-pedro';
  static const epJorge = 'ep-jorge';
  static const epLucia = 'ep-lucia';
  static const notaMaria1 = 'nota-maria-1';
  static const notaMaria2 = 'nota-maria-2';
  static const notaMaria3 = 'nota-maria-3';
  static const notaMariaBorrada = 'nota-maria-borrada';
  static const notaLugar = 'nota-lugar';
  static const notaLugarBorrada = 'nota-lugar-borrada';
  static const visitaMaria = 'visita-maria';
  static const agendaMaria = 'agenda-maria';
  static const notaAgendaMaria = 'nota-agenda-maria';

  /// La clave del par de duplicados (`par_<clave>`, `revisar_<clave>`): los dos ids en orden.
  static const parDuplicados = '$ubArtigas1|$ubArtigas2';

  // Ventas, cobros, entregas, citas
  static const ventaSaldo = 'v-saldo';
  static const ventaParcial = 'v-parcial';
  static const ventaCuotas = 'v-cuotas';
  static const ventaEntrega = 'v-entrega';
  static const ventaSinFecha = 'v-sin-fecha';
  static const ventaVieja = 'v-vieja';
  static const ventaPagada = 'v-pagada';
  static const cobroParcial = 'c-parcial';
  static const cobroTarjeta = 'c-tarjeta';
  static const cobroViejo = 'c-viejo';
  static const cobroPagado = 'c-pagado';
  static const entregaSinFecha = 'entrega-sin-fecha';
  static const citaCuota1 = 'cita-cuota-1';
  static const citaCuota2 = 'cita-cuota-2';
  static const citaCuota3 = 'cita-cuota-3';

  // Cuenta
  static const cuentaDemo = 'cuenta-demo';
  static const dep1 = 'dep-demo-1';
  static const dep2 = 'dep-demo-2';
  static const dep3 = 'dep-demo-3';
  static const dep4 = 'dep-demo-4';
  static const dep5 = 'dep-demo-5';
  static const dep6 = 'dep-demo-6';
  static const tk1 = 'tk-demo-1';
  static const tk2 = 'tk-demo-2';
  static const tk3 = 'tk-demo-3';
  static const tk5 = 'tk-demo-5';
  static const tk6 = 'tk-demo-6';
  static const tk7 = 'tk-demo-7';
  static const ticketTarjeta = tk7;
  static const pedDespachado = 'ped-demo-despachado';
  static const pedDespachado2 = 'ped-demo-despachado-2';
  static const pedAutorizar = 'ped-demo-autorizar';
  static const pedRechazado = 'ped-demo-rechazado';
  static const pedRecibido = 'ped-demo-recibido';
  static const pedAutorizado = 'ped-demo-autorizado';

  /// Las líneas de `pedDespachado` (la clave `recibido_menos_<id>`).
  static const pedD1 = 'ped-d-l1';
  static const pedD2 = 'ped-d-l2';
  static const pedD3 = 'ped-d-l3';
  static const tr1 = 'tr-demo-1';
  static const tr2 = 'tr-demo-2';
  static const tr3 = 'tr-demo-3';
  static const tr4 = 'tr-demo-4';
  static const jornadaPrevia = 'jor-demo-prev';
  static const jornadaVieja = 'jor-demo-vieja';
}

/// Lo que se sabe después de sembrar (la app arma estos ids al registrar, no se pueden fijar).
final class DatosSembrados {
  DatosSembrados._();

  String _colportor = '';
  final Map<String, Map<String, String>> _items = {};
  final Map<String, List<String>> _entregas = {};

  /// El colportor de la sesión (`created_by` de todo lo sembrado).
  String get colportorId => _colportor;

  /// El id del renglón de [ventaId] que vendió [productoId] (o la colección): lo que lleva
  /// `devolucion_fila_<id>`. Lanza si la venta no se sembró.
  String itemDe(String ventaId, String productoId) {
    final id = _items[ventaId]?[productoId];
    if (id == null) {
      throw StateError('La venta $ventaId no tiene un renglón de $productoId (¿no se sembró?)');
    }
    return id;
  }

  /// Los ids de las filas de entrega de [ventaId] (pendientes o entregadas).
  List<String> entregaIdsDe(String ventaId) => List.unmodifiable(_entregas[ventaId] ?? const []);
}

/// Lo sembrado en esta corrida.
DatosSembrados get sembrado => _sembrado;
final _sembrado = DatosSembrados._();

// ---------------------------------------------------------------------------------------------------------
// Entradas

/// Siembra los datos de la cuenta de demostración (ver la cabecera). Falla, con un mensaje que dice qué
/// paso fue, si alguno no se pudo hacer: se intentan todos antes de avisar, para ver de una sola corrida
/// todo lo que falta.
Future<void> sembrarRecorrido(ManosDelRobot robot) async {
  await robot.esperar(
    () =>
        robot.contenedor.read(dbLocalProvider) != null &&
        robot.contenedor.read(sesionProvider).value != null,
    'la base local abierta y la sesión (semilla)',
  );
  await sembrarEnContenedor(robot.contenedor);
}

/// El par de posibles duplicados (`ubArtigas1/2`): se siembra aparte (ver la cabecera).
Future<void> sembrarDuplicados(ManosDelRobot robot) => sembrarDuplicadosEn(robot.contenedor);

/// [sembrarDuplicados] sobre un contenedor (el test de la semilla no tiene robot).
Future<void> sembrarDuplicadosEn(ProviderContainer contenedor) =>
    _Semilla.de(contenedor).correr([('duplicados', (s) => s.sembrarDuplicados())]);

/// La jornada abierta de hace 2 días para `CorregirJornadaPage` (ver la cabecera). Cierra las demás
/// jornadas abiertas y le dice a Hoy que vuelva a leer.
Future<void> sembrarJornadaVieja(ManosDelRobot robot) => sembrarJornadaViejaEn(robot.contenedor);

/// [sembrarJornadaVieja] sobre un contenedor (el test de la semilla no tiene robot).
Future<void> sembrarJornadaViejaEn(ProviderContainer contenedor) =>
    _Semilla.de(contenedor).correr([('jornada vieja', (s) => s.sembrarJornadaVieja())]);

/// La semilla sobre un contenedor (la usa el robot y el test de la semilla, que no tiene simulador).
/// [reloj] es la hora de «ahora» (los datos se arman hacia atrás desde ahí).
Future<void> sembrarEnContenedor(ProviderContainer contenedor, {DateTime Function()? reloj}) =>
    _Semilla.de(contenedor, reloj: reloj).correr([
      ('catálogo', (s) => s.sembrarCatalogo()),
      ('mapa', (s) => s.sembrarMapa()),
      ('notas', (s) => s.sembrarNotas()),
      ('visita y agenda', (s) => s.sembrarVisitaYAgenda()),
      ('ventas', (s) => s.sembrarVentas()),
      ('cobros', (s) => s.sembrarCobros()),
      ('entregas', (s) => s.sembrarEntregas()),
      ('cuotas', (s) => s.sembrarCuotas()),
      ('cuenta: tickets y depósitos', (s) => s.sembrarTicketsYDepositos()),
      ('cuenta: pedidos y deuda', (s) => s.sembrarPedidosYDeuda()),
      ('cuenta: transferencias', (s) => s.sembrarTransferencias()),
      ('jornada previa', (s) => s.sembrarJornadaPrevia()),
      ('colores de las casas', (s) => s.recalcularCasas()),
    ]);

// ---------------------------------------------------------------------------------------------------------
// La semilla

final class _Semilla {
  _Semilla._(this.c, this.db, this.yo, this.ahora);

  factory _Semilla.de(ProviderContainer c, {DateTime Function()? reloj}) {
    final db = c.read(dbLocalProvider);
    if (db == null) throw StateError('semilla: la base local no está abierta (dbLocalProvider)');
    final sesion = c.read(sesionProvider).value;
    if (sesion == null) throw StateError('semilla: no hay sesión iniciada (sesionProvider)');
    _sembrado._colportor = sesion.usuarioId;
    return _Semilla._(c, db, sesion.usuarioId, (reloj ?? DateTime.now)().toUtc());
  }

  final ProviderContainer c;
  final AppDatabase db;

  /// El colportor de la sesión.
  final String yo;

  /// Ahora (UTC).
  final DateTime ahora;

  /// Hace [dias] días y [horas] horas.
  DateTime atras({int dias = 0, int horas = 0}) =>
      ahora.subtract(Duration(days: dias, hours: horas));

  /// La fecha de «hace [dias] días» como `AAAA-MM-DD` (las fechas de campaña y de precios).
  String dia(int dias) {
    final d = atras(dias: dias).toLocal();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Mañana a las [hora] (hora local del teléfono).
  DateTime maniana(int hora) {
    final m = ahora.toLocal().add(const Duration(days: 1));
    return DateTime(m.year, m.month, m.day, hora);
  }

  /// Corre los [pasos] en orden; los que fallan se anotan y se sigue. Al final, si hubo fallas, una sola
  /// excepción las cuenta todas.
  Future<void> correr(List<(String, Future<void> Function(_Semilla))> pasos) async {
    final fallas = <String>[];
    for (final (nombre, hacer) in pasos) {
      try {
        await hacer(this);
      } on Object catch (error, pila) {
        final donde = pila.toString().split('\n').take(3).join(' / ');
        fallas.add('«$nombre»: $error ($donde)');
      }
    }
    if (fallas.isNotEmpty) {
      throw StateError('La semilla falló en ${fallas.length} paso(s): ${fallas.join(' || ')}');
    }
  }

  // ---- Catálogo -------------------------------------------------------------------------------------

  Future<void> sembrarCatalogo() async {
    final t0 = atras(dias: 90);
    await db
        .into(db.ciudades)
        .insertOnConflictUpdate(
          CiudadesCompanion.insert(
            id: IdsDemo.ciudadMvd,
            nombre: 'Montevideo',
            latCentro: -34.9011,
            lonCentro: -56.1645,
            departamento: const Value('Montevideo'),
            createdAt: t0,
            updatedAt: t0,
          ),
        );
    await db
        .into(db.campanias)
        .insertOnConflictUpdate(
          CampaniasCompanion.insert(
            id: IdsDemo.campania,
            nombre: 'Campaña Primavera 2026',
            fechaInicio: dia(60),
            createdAt: t0,
            updatedAt: t0,
            alquilerMonto: const Value(185000),
            limiteDeuda: const Value(2000000),
          ),
        );
    await db
        .into(db.campaniasCiudad)
        .insertOnConflictUpdate(
          CampaniasCiudadCompanion.insert(
            id: IdsDemo.campaniaCiudad,
            campaniaId: IdsDemo.campania,
            ciudadId: IdsDemo.ciudadMvd,
            createdAt: t0,
            updatedAt: t0,
          ),
        );
    await db
        .into(db.campaniasColportor)
        .insertOnConflictUpdate(
          CampaniasColportorCompanion.insert(
            id: IdsDemo.inscripcion,
            campaniaId: IdsDemo.campania,
            usuarioId: yo,
            createdAt: t0,
            updatedAt: t0,
            createdBy: Value(yo),
          ),
        );
    for (final (id, nombre, categoria, bonificable, misionero) in [
      (IdsDemo.pConflicto, 'El Conflicto de los Siglos', 'ESPIRITUALES', false, false),
      (IdsDemo.pDeseado, 'El Deseado de Todas las Gentes', 'BONIFICABLES', true, false),
      (IdsDemo.pHijos, 'Nuestros Hijos', 'ESPIRITUALES', false, false),
      (IdsDemo.pMedico, 'El Ministerio de Curación', 'ESPIRITUALES', false, false),
      (IdsDemo.pCamino, 'El Camino a Cristo', 'MISIONEROS', false, true),
      (IdsDemo.pRevista, 'Vida y Salud', 'REVISTAS', false, false),
      (IdsDemo.pJovenes, 'Mensajes para los Jóvenes', 'ESPIRITUALES', false, false),
    ]) {
      await db
          .into(db.productos)
          .insertOnConflictUpdate(
            ProductosCompanion.insert(
              id: id,
              nombre: nombre,
              categoria: Value(categoria),
              esBonificable: Value(bonificable),
              esMisionero: Value(misionero),
              precioBaseCompra: const Value(100000),
              createdAt: t0,
              updatedAt: t0,
            ),
          );
    }
    for (final (id, nombre, aElegir) in [
      (IdsDemo.colBasica, 'Colección Básica', 1),
      (IdsDemo.colFamilia, 'Colección Familia', 2),
    ]) {
      await db
          .into(db.colecciones)
          .insertOnConflictUpdate(
            ColeccionesCompanion.insert(
              id: id,
              nombre: nombre,
              librosAElegir: Value(aElegir),
              createdAt: t0,
              updatedAt: t0,
            ),
          );
    }
    for (final (id, producto, coleccion) in [
      ('pc-1', IdsDemo.pConflicto, IdsDemo.colBasica),
      ('pc-2', IdsDemo.pDeseado, IdsDemo.colFamilia),
      ('pc-3', IdsDemo.pHijos, IdsDemo.colFamilia),
    ]) {
      await db
          .into(db.productoColecciones)
          .insertOnConflictUpdate(
            ProductoColeccionesCompanion.insert(
              id: id,
              productoId: producto,
              coleccionId: coleccion,
              createdAt: t0,
              updatedAt: t0,
            ),
          );
    }
    for (final (producto, coleccion, centavos) in [
      (IdsDemo.pConflicto, null, 150000),
      (IdsDemo.pDeseado, null, 180000),
      (IdsDemo.pHijos, null, 90000),
      (IdsDemo.pMedico, null, 120000),
      (IdsDemo.pCamino, null, 5000),
      (IdsDemo.pRevista, null, 35000),
      (null, IdsDemo.colBasica, 450000),
      (null, IdsDemo.colFamilia, 780000),
    ]) {
      await db
          .into(db.preciosGenerales)
          .insertOnConflictUpdate(
            PreciosGeneralesCompanion.insert(
              id: 'pg-${producto ?? coleccion}',
              productoId: Value(producto),
              coleccionId: Value(coleccion),
              precioVenta: centavos,
              validoDesde: dia(120),
              createdAt: t0,
              updatedAt: t0,
            ),
          );
    }
    // Nuestros Hijos tiene precio propio en Montevideo (el origen del precio dice «ciudad»).
    await db
        .into(db.preciosPorCiudad)
        .insertOnConflictUpdate(
          PreciosPorCiudadCompanion.insert(
            id: 'ppc-${IdsDemo.pHijos}',
            productoId: const Value(IdsDemo.pHijos),
            campaniaCiudadId: IdsDemo.campaniaCiudad,
            precioVenta: _precioHijosMvd,
            validoDesde: dia(120),
            createdAt: t0,
            updatedAt: t0,
          ),
        );
    for (final (id, usuario, nombre, apellido) in [
      ('cmp-1', IdsDemo.colOtro1, 'Lucía', 'Pereira'),
      ('cmp-2', IdsDemo.colOtro2, 'Martín', 'Silva'),
    ]) {
      await db
          .into(db.campaniaCompanieros)
          .insertOnConflictUpdate(
            CampaniaCompanierosCompanion.insert(
              id: id,
              campaniaId: IdsDemo.campania,
              usuarioId: usuario,
              nombre: Value(nombre),
              apellido: Value(apellido),
              createdAt: t0,
              updatedAt: t0,
            ),
          );
    }
    await db
        .into(db.campaniaCoordinadores)
        .insertOnConflictUpdate(
          CampaniaCoordinadoresCompanion.insert(
            id: 'coord-camp-1',
            campaniaId: IdsDemo.campania,
            usuarioId: 'coord-demo',
            nombre: 'Daniel',
            apellido: 'Rojas',
            createdAt: t0,
            updatedAt: t0,
          ),
        );
    // El teléfono sabe que ya bajó el catálogo (sin esto los lectores contestan «no sé»).
    await DriftSyncMeta(db).write(lastPullAt: ahora);
  }

  /// Nuestros Hijos en Montevideo (el general es 900).
  static const _precioHijosMvd = 85000;

  // ---- Mapa -----------------------------------------------------------------------------------------

  Future<void> sembrarMapa() async {
    final t = atras(dias: 30);
    Future<void> ubicacion(
      String id,
      String tipo,
      String calle,
      String numero,
      double lat,
      double lon,
    ) => db
        .into(db.ubicaciones)
        .insertOnConflictUpdate(
          UbicacionesCompanion.insert(
            id: id,
            tipo: tipo,
            calle: Value(calle),
            numero: Value(numero),
            lat: lat,
            lon: lon,
            ciudadId: IdsDemo.ciudadMvd,
            createdAt: t,
            updatedAt: t,
            createdBy: Value(yo),
          ),
        );
    Future<void> espacio(String id, String ubicacion, {String? depto, String? piso}) => db
        .into(db.espacios)
        .insertOnConflictUpdate(
          EspaciosCompanion.insert(
            id: id,
            ubicacionId: ubicacion,
            numeroDepto: Value(depto),
            piso: Value(piso),
            createdAt: t,
            updatedAt: t,
            createdBy: Value(yo),
          ),
        );
    Future<void> persona(
      String id,
      String vinculo,
      String espacioId,
      String nombre,
      String apellido,
      String? telefono,
    ) async {
      await db
          .into(db.personas)
          .insertOnConflictUpdate(
            PersonasCompanion.insert(
              id: id,
              nombre: nombre,
              apellido: Value(apellido),
              telefono: Value(telefono),
              createdAt: t,
              updatedAt: t,
              createdBy: Value(yo),
            ),
          );
      await db
          .into(db.espacioPersonas)
          .insertOnConflictUpdate(
            EspacioPersonasCompanion.insert(
              id: vinculo,
              espacioId: espacioId,
              personaId: id,
              createdAt: t,
              updatedAt: t,
              createdBy: Value(yo),
            ),
          );
    }

    await ubicacion(IdsDemo.ubMataojo, 'CASA', 'Mataojo', '2044', -34.8895, -56.1575);
    await espacio(IdsDemo.espMataojo, IdsDemo.ubMataojo);
    await ubicacion(IdsDemo.ubGrecia, 'CASA', 'Grecia', '3307', -34.8885, -56.1495);
    await espacio(IdsDemo.espGrecia, IdsDemo.ubGrecia);
    await ubicacion(IdsDemo.ubItalia, 'CASA', 'Av. Italia', '1234', -34.8870, -56.1480);
    await espacio(IdsDemo.espItalia, IdsDemo.ubItalia);
    await ubicacion(IdsDemo.ubEdificio, 'EDIFICIO', 'Av. Brasil', '2700', -34.9100, -56.1520);
    await espacio(IdsDemo.espEdificio3B, IdsDemo.ubEdificio, depto: '3B', piso: '3');
    await espacio(IdsDemo.espEdificio4A, IdsDemo.ubEdificio, depto: '4A', piso: '4');

    await persona(
      IdsDemo.perMaria,
      IdsDemo.epMaria,
      IdsDemo.espMataojo,
      'María',
      'Fernández',
      '099123456',
    );
    await persona(
      IdsDemo.perPedro,
      IdsDemo.epPedro,
      IdsDemo.espGrecia,
      'Pedro',
      'Gómez',
      '098555123',
    );
    await persona(IdsDemo.perJorge, IdsDemo.epJorge, IdsDemo.espItalia, 'Jorge', 'Pereira', null);
    await persona(
      IdsDemo.perLucia,
      IdsDemo.epLucia,
      IdsDemo.espEdificio3B,
      'Lucía',
      'Techera',
      '098765432',
    );
  }

  /// El par de posibles duplicados: la misma dirección a ~170 m (≥ 100 m: «Crear igual» las admite).
  Future<void> sembrarDuplicados() async {
    final t = atras(dias: 2);
    for (final (id, esp, lat) in [
      (IdsDemo.ubArtigas1, IdsDemo.espArtigas1, -34.9000),
      (IdsDemo.ubArtigas2, IdsDemo.espArtigas2, -34.9015),
    ]) {
      await db
          .into(db.ubicaciones)
          .insertOnConflictUpdate(
            UbicacionesCompanion.insert(
              id: id,
              tipo: 'CASA',
              calle: const Value('Bulevar Artigas'),
              numero: const Value('1520'),
              lat: lat,
              lon: -56.1650,
              ciudadId: IdsDemo.ciudadMvd,
              createdAt: t,
              updatedAt: t,
              createdBy: Value(yo),
            ),
          );
      await db
          .into(db.espacios)
          .insertOnConflictUpdate(
            EspaciosCompanion.insert(
              id: esp,
              ubicacionId: id,
              createdAt: t,
              updatedAt: t,
              createdBy: Value(yo),
            ),
          );
    }
  }

  // ---- Notas ----------------------------------------------------------------------------------------

  Future<void> sembrarNotas() async {
    Future<void> nota(
      String id,
      String tipo,
      String objetivo,
      String texto,
      int dias, {
      bool borrada = false,
    }) {
      final cuando = atras(dias: dias);
      return db
          .into(db.notas)
          .insertOnConflictUpdate(
            NotasCompanion.insert(
              id: id,
              targetType: tipo,
              targetId: objetivo,
              texto: texto,
              createdAt: cuando,
              updatedAt: cuando,
              createdBy: Value(yo),
              deletedAt: Value(borrada ? atras(dias: 1) : null),
            ),
          );
    }

    const persona = 'PERSONA';
    const lugar = 'UBICACION';
    await nota(
      IdsDemo.notaMaria1,
      persona,
      IdsDemo.perMaria,
      'Prefiere que pasemos por la tarde.',
      12,
    );
    await nota(IdsDemo.notaMaria2, persona, IdsDemo.perMaria, 'Tiene un perro, tocar timbre.', 8);
    await nota(
      IdsDemo.notaMaria3,
      persona,
      IdsDemo.perMaria,
      'Dejó dicho que vuelva en febrero.',
      4,
    );
    await nota(
      IdsDemo.notaMariaBorrada,
      persona,
      IdsDemo.perMaria,
      'Nota vieja que ya no sirve.',
      10,
      borrada: true,
    );
    await nota(
      IdsDemo.notaLugar,
      lugar,
      IdsDemo.ubMataojo,
      'Perro suelto: tocar timbre y esperar.',
      9,
    );
    await nota(
      IdsDemo.notaLugarBorrada,
      lugar,
      IdsDemo.ubMataojo,
      'Portón sin timbre.',
      7,
      borrada: true,
    );
  }

  // ---- Visita y agenda ------------------------------------------------------------------------------

  Future<void> sembrarVisitaYAgenda() async {
    final cuando = atras(dias: 3);
    await db
        .into(db.visitas)
        .insertOnConflictUpdate(
          VisitasCompanion.insert(
            id: IdsDemo.visitaMaria,
            espacioId: IdsDemo.espMataojo,
            espacioPersonaId: const Value(IdsDemo.epMaria),
            fecha: cuando,
            tipoResultado: 'ENTREVISTA',
            colportorId: yo,
            createdAt: cuando,
            updatedAt: cuando,
            createdBy: Value(yo),
          ),
        );
    if (await _hay(db.agendas, IdsDemo.agendaMaria)) return;
    final auditoria = Auditoria(createdAt: ahora, updatedAt: ahora, createdBy: yo);
    final cita = maniana(10);
    _ok(
      await c
          .read(agendaRepositoryProvider)
          .agendar(
            Agenda(
              id: IdsDemo.agendaMaria,
              espacioId: IdsDemo.espMataojo,
              espacioPersonaId: IdsDemo.epMaria,
              tipo: TipoAgenda.entrevista,
              fechaProgramada: cita,
              slotCodigo: FranjaHoraria.sugeridaPara(cita.hour * 60 + cita.minute)?.codigo,
              colportorId: yo,
              auditoria: auditoria,
            ),
            nota: NotaDeCampo(
              id: IdsDemo.notaAgendaMaria,
              texto: 'Llevar el catálogo.',
              auditoria: auditoria,
            ),
          ),
      'agendar la entrevista de María',
    );
  }

  // ---- Ventas ---------------------------------------------------------------------------------------

  /// Las ventas con los casos de uso de la app (renglones, `house_status`) y la fecha puesta hacia atrás.
  Future<void> sembrarVentas() async {
    // (id, persona, talonario, hace, renglones (producto, cantidad, centavos))
    final ventas = <(String, String, String, Duration, List<(String, int, int)>)>[
      (
        IdsDemo.ventaSaldo,
        IdsDemo.epPedro,
        'D1001',
        const Duration(days: 1),
        [(IdsDemo.pConflicto, 2, 150000)],
      ),
      (
        IdsDemo.ventaParcial,
        IdsDemo.epMaria,
        'D1002',
        const Duration(days: 2),
        [
          (IdsDemo.pConflicto, 1, 150000),
          (IdsDemo.pDeseado, 1, 180000),
          (IdsDemo.pMedico, 1, 120000),
        ],
      ),
      (
        IdsDemo.ventaCuotas,
        IdsDemo.epPedro,
        'D1003',
        const Duration(days: 1, hours: 4),
        [(IdsDemo.pDeseado, 1, 180000), (IdsDemo.pMedico, 1, 120000)],
      ),
      (
        IdsDemo.ventaEntrega,
        IdsDemo.epMaria,
        'D1004',
        const Duration(hours: 6),
        [(IdsDemo.pHijos, 2, _precioHijosMvd)],
      ),
      (
        IdsDemo.ventaSinFecha,
        IdsDemo.epPedro,
        'D1005',
        const Duration(hours: 5),
        [(IdsDemo.pMedico, 1, 120000)],
      ),
      (
        IdsDemo.ventaVieja,
        IdsDemo.epPedro,
        'D1006',
        const Duration(days: 5),
        [(IdsDemo.pDeseado, 1, 180000)],
      ),
      (
        IdsDemo.ventaPagada,
        IdsDemo.epMaria,
        'D1007',
        const Duration(days: 2, hours: 2),
        [(IdsDemo.pHijos, 1, _precioHijosMvd)],
      ),
    ];
    for (final (id, persona, talonario, hace, renglones) in ventas) {
      if (!await _hay(db.ventas, id)) {
        _ok(
          await c.read(registrarVentaUseCaseProvider)(
            RegistrarVentaParams(
              venta: NuevaVenta(
                ventaId: id,
                colportorId: yo,
                espacioPersonaId: persona,
                numeroTalonario: talonario,
                lineas: [
                  for (final (producto, cantidad, centavos) in renglones)
                    LineaDeProducto(
                      productoId: producto,
                      cantidad: cantidad,
                      precioCentavos: centavos,
                    ),
                ],
              ),
            ),
          ),
          'registrar la venta $id',
        );
        final f = ahora.subtract(hace);
        await (db.update(db.ventas)..where((v) => v.id.equals(id))).write(
          VentasCompanion(fecha: Value(f), createdAt: Value(f), updatedAt: Value(f)),
        );
      }
      final items = await (db.select(db.ventaItems)..where((i) => i.ventaId.equals(id))).get();
      _sembrado._items[id] = {for (final i in items) (i.productoId ?? i.coleccionId ?? ''): i.id};
    }
  }

  Future<void> sembrarCobros() async {
    final cobros = <(String, String, int, DateTime)>[
      (IdsDemo.cobroParcial, IdsDemo.ventaParcial, 150000, atras(horas: 22)),
      (IdsDemo.cobroViejo, IdsDemo.ventaVieja, 100000, atras(dias: 5, horas: -1)),
      (IdsDemo.cobroPagado, IdsDemo.ventaPagada, _precioHijosMvd, atras(dias: 2)),
    ];
    for (final (id, venta, monto, fecha) in cobros) {
      if (await _hay(db.cobranzas, id)) continue;
      _ok(
        await c.read(registrarCobroUseCaseProvider)(
          RegistrarCobroParams(
            cobroId: id,
            ventaId: venta,
            montoCentavos: monto,
            colportorId: yo,
            fecha: fecha,
          ),
        ),
        'registrar el cobro $id',
      );
    }
    // El cobro con tarjeta de María: su ticket está rechazado («Cargar de nuevo»).
    final f = atras(dias: 2, horas: -2);
    await db
        .into(db.cobranzas)
        .insertOnConflictUpdate(
          CobranzasCompanion.insert(
            id: IdsDemo.cobroTarjeta,
            ventaId: IdsDemo.ventaParcial,
            monto: 45000,
            medio: 'TARJETA',
            fecha: f,
            tarjetaTipo: const Value('DEBITO'),
            tarjetaMarca: const Value('Visa'),
            numeroAprobacion: const Value('483920'),
            ticketId: const Value(IdsDemo.tk7),
            createdAt: f,
            updatedAt: f,
            createdBy: Value(yo),
          ),
        );
  }

  Future<void> sembrarEntregas() async {
    // Las que ya se entregaron.
    for (final venta in [IdsDemo.ventaParcial, IdsDemo.ventaVieja, IdsDemo.ventaPagada]) {
      if (await _hayEntregas(venta)) continue;
      _ok(
        await c.read(entregarAhoraUseCaseProvider)(
          EntregarAhoraParams(ventaId: venta, colportorId: yo),
        ),
        'entregar la venta $venta',
      );
    }
    // Pendiente con fecha: mañana a las 10 (con su cita en la Agenda).
    if (!await _hayEntregas(IdsDemo.ventaEntrega)) {
      _ok(
        await c.read(diferirEntregaUseCaseProvider)(
          DiferirEntregaParams(
            ventaId: IdsDemo.ventaEntrega,
            colportorId: yo,
            fechaPrevista: maniana(10),
            productos: const [ComponenteVendido(productoId: IdsDemo.pHijos, cantidad: 2)],
          ),
        ),
        'diferir la entrega de ${IdsDemo.ventaEntrega}',
      );
    }
    // Pendiente sin fecha («Poner fecha»).
    final t = atras(horas: 5);
    await db
        .into(db.entregas)
        .insertOnConflictUpdate(
          EntregasCompanion.insert(
            id: IdsDemo.entregaSinFecha,
            ventaId: IdsDemo.ventaSinFecha,
            productoId: IdsDemo.pMedico,
            cantidad: 1,
            createdAt: t,
            updatedAt: t,
            createdBy: Value(yo),
          ),
        );
    for (final venta in [
      IdsDemo.ventaParcial,
      IdsDemo.ventaVieja,
      IdsDemo.ventaPagada,
      IdsDemo.ventaEntrega,
      IdsDemo.ventaSinFecha,
    ]) {
      final filas = await (db.select(db.entregas)..where((e) => e.ventaId.equals(venta))).get();
      _sembrado._entregas[venta] = [for (final e in filas) e.id];
    }
  }

  Future<void> sembrarCuotas() async {
    if (await _hay(db.agendas, IdsDemo.citaCuota1)) return;
    _ok(
      await c.read(armarPlanDeCuotasUseCaseProvider)(
        ArmarPlanParams(
          ventaId: IdsDemo.ventaCuotas,
          colportorId: yo,
          frecuencia: FrecuenciaDeCuotas.semanal,
          primeraCuota: ahora.toLocal(),
          montosCentavos: const [100000, 100000, 100000],
          idsDeLasCitas: const [IdsDemo.citaCuota1, IdsDemo.citaCuota2, IdsDemo.citaCuota3],
          direccion: 'Grecia 3307',
        ),
      ),
      'armar el plan de cuotas de ${IdsDemo.ventaCuotas}',
    );
  }

  // ---- Cuenta ---------------------------------------------------------------------------------------

  Future<void> sembrarTicketsYDepositos() async {
    Future<void> ticket(
      String id, {
      String tipo = 'DEPOSITO',
      String estado = 'PENDIENTE',
      int monto = 50000,
      int dias = 6,
      int syncVersion = 1,
      String? motivo,
      String? autorizacion,
      String? tarjeta,
      DateTime? revisado,
    }) => db
        .into(db.tickets)
        .insertOnConflictUpdate(
          TicketsCompanion.insert(
            id: id,
            tipo: tipo,
            createdAt: atras(dias: dias),
            updatedAt: atras(dias: dias),
            createdBy: Value(yo),
            usuarioId: Value(yo),
            monto: Value(monto),
            fecha: Value(atras(dias: dias)),
            estado: Value(estado),
            motivoRechazo: Value(motivo),
            numeroAutorizacion: Value(autorizacion),
            tarjetaTipo: Value(tarjeta),
            revisadoEn: Value(revisado),
            syncVersion: Value(syncVersion),
          ),
        );
    Future<void> deposito(
      String id,
      String destino,
      int monto,
      int dias, {
      String? ticketId,
      String concepto = 'CASA_EDITORA',
      String? campania,
      DateTime? validado,
      int syncVersion = 1,
    }) => db
        .into(db.depositos)
        .insertOnConflictUpdate(
          DepositosCompanion.insert(
            id: id,
            monto: monto,
            fecha: atras(dias: dias),
            destino: destino,
            concepto: concepto,
            createdAt: atras(dias: dias),
            updatedAt: atras(dias: dias),
            createdBy: Value(yo),
            ticketId: Value(ticketId),
            campaniaId: Value(campania),
            validadoEn: Value(validado),
            validadoPor: Value(validado == null ? null : 'coord-demo'),
            syncVersion: Value(syncVersion),
          ),
        );

    await ticket(IdsDemo.tk1);
    await deposito(IdsDemo.dep1, 'BANCO', 50000, 6, ticketId: IdsDemo.tk1);
    await ticket(IdsDemo.tk2, estado: 'VALIDADO', monto: 30000, dias: 8, revisado: atras(dias: 7));
    await deposito(
      IdsDemo.dep2,
      'OFICINA',
      30000,
      8,
      ticketId: IdsDemo.tk2,
      validado: atras(dias: 7),
    );
    await ticket(
      IdsDemo.tk3,
      estado: 'RECHAZADO',
      monto: 20000,
      dias: 5,
      motivo: 'La foto no se lee. Sacala de nuevo con más luz.',
    );
    await deposito(IdsDemo.dep3, 'BANCO', 20000, 5, ticketId: IdsDemo.tk3);
    await deposito(IdsDemo.dep4, 'RETIRO_COORDINADOR', 10000, 3);
    await ticket(IdsDemo.tk5, estado: 'VALIDADO', monto: 60000, dias: 4, revisado: atras(dias: 3));
    await deposito(
      IdsDemo.dep5,
      'BANCO',
      60000,
      4,
      ticketId: IdsDemo.tk5,
      concepto: 'ALQUILER',
      campania: IdsDemo.campania,
      validado: atras(dias: 3),
    );
    await ticket(IdsDemo.tk6, monto: 20000, dias: 0, syncVersion: 0);
    await deposito(IdsDemo.dep6, 'BANCO', 20000, 0, ticketId: IdsDemo.tk6, syncVersion: 0);
    await ticket(
      IdsDemo.tk7,
      tipo: 'COBRO_TARJETA',
      estado: 'RECHAZADO',
      monto: 45000,
      dias: 2,
      motivo: 'El número de autorización no coincide.',
      autorizacion: '483920',
      tarjeta: 'DEBITO',
    );
  }

  Future<void> sembrarPedidosYDeuda() async {
    // (id, estado, hace, monto, líneas (id, producto, pedida, autorizada, recibida))
    Future<void> pedido(
      String id,
      String estado,
      int dias,
      int monto,
      List<(String, String, int, int?, int?)> lineas, {
      int? numero,
      DateTime? despachado,
      DateTime? recibido,
      int? autorizado,
      String? motivo,
      bool excede = false,
    }) async {
      await db
          .into(db.pedidosCasaEditora)
          .insertOnConflictUpdate(
            PedidosCasaEditoraCompanion.insert(
              id: id,
              colportorId: yo,
              fechaPedido: atras(dias: dias),
              estado: estado,
              createdAt: atras(dias: dias),
              updatedAt: atras(dias: dias),
              createdBy: Value(yo),
              montoTotal: Value(monto),
              numero: Value(numero),
              despachadoEn: Value(despachado),
              recibidoEn: Value(recibido),
              montoAutorizado: Value(autorizado),
              motivoRechazo: Value(motivo),
              excedeLimite: Value(excede),
              syncVersion: const Value(7),
            ),
          );
      for (final (lineaId, producto, pedida, autorizada, recibida) in lineas) {
        await db
            .into(db.pedidoItems)
            .insertOnConflictUpdate(
              PedidoItemsCompanion.insert(
                id: lineaId,
                pedidoId: id,
                productoId: producto,
                cantidad: pedida,
                cantidadAutorizada: Value(autorizada),
                cantidadRecibida: Value(recibida),
                precioUnitario: const Value(100000),
                createdAt: atras(dias: dias),
                updatedAt: atras(dias: dias),
                createdBy: Value(yo),
                syncVersion: const Value(3),
              ),
            );
      }
    }

    await pedido(
      IdsDemo.pedDespachado,
      'DESPACHADO',
      6,
      1184000,
      [
        (IdsDemo.pedD1, IdsDemo.pJovenes, 4, null, null),
        (IdsDemo.pedD2, IdsDemo.pCamino, 2, null, null),
        (IdsDemo.pedD3, IdsDemo.pRevista, 20, null, null),
      ],
      numero: 231,
      despachado: atras(dias: 2),
    );
    await pedido(
      IdsDemo.pedDespachado2,
      'DESPACHADO',
      3,
      400000,
      [
        ('ped-d2-l1', IdsDemo.pJovenes, 3, null, null),
        ('ped-d2-l2', IdsDemo.pRevista, 10, null, null),
      ],
      numero: 233,
      despachado: atras(dias: 1),
    );
    await pedido(
      IdsDemo.pedAutorizar,
      'PENDIENTE_AUTORIZACION',
      1,
      480000,
      [('ped-a-l1', IdsDemo.pJovenes, 3, null, null), ('ped-a-l2', IdsDemo.pCamino, 2, null, null)],
      numero: 232,
      excede: true,
    );
    await pedido(
      IdsDemo.pedRechazado,
      'RECHAZADO',
      12,
      300000,
      [('ped-r-l1', IdsDemo.pJovenes, 3, null, null)],
      numero: 228,
      motivo: 'Primero cancelá lo que debés del pedido anterior.',
    );
    await pedido(
      IdsDemo.pedRecibido,
      'RECIBIDO',
      20,
      600000,
      [('ped-x-l1', IdsDemo.pJovenes, 4, null, 3), ('ped-x-l2', IdsDemo.pCamino, 2, null, 2)],
      numero: 221,
      despachado: atras(dias: 16),
      recibido: atras(dias: 15),
    );
    await pedido(
      IdsDemo.pedAutorizado,
      'AUTORIZADO',
      4,
      500000,
      [('ped-z-l1', IdsDemo.pJovenes, 5, 3, null)],
      numero: 230,
      autorizado: 300000,
    );

    // La deuda con la casa: el total, y cuánto era hace una semana («▼ contra la semana pasada»).
    final t = atras(dias: 20);
    await db
        .into(db.cuentasColportor)
        .insertOnConflictUpdate(
          CuentasColportorCompanion.insert(
            id: IdsDemo.cuentaDemo,
            usuarioId: yo,
            deudaTotal: const Value(1840000),
            createdAt: t,
            updatedAt: ahora,
            createdBy: Value(yo),
          ),
        );
    await db
        .into(db.cuentaDeudaHistoriales)
        .insertOnConflictUpdate(
          CuentaDeudaHistorialesCompanion.insert(
            id: 'deuda-hist-1',
            usuarioId: yo,
            deuda: 2100000,
            desde: atras(dias: 9),
            createdAt: atras(dias: 9),
            updatedAt: atras(dias: 9),
            createdBy: Value(yo),
          ),
        );
  }

  Future<void> sembrarTransferencias() async {
    Future<void> transferencia(
      String id,
      String origen,
      String destino,
      String estado,
      String solicitante,
      int dias,
      List<(String, int)> lineas, {
      String? motivo,
      int? numero,
    }) async {
      await db
          .into(db.transferenciasStock)
          .insertOnConflictUpdate(
            TransferenciasStockCompanion.insert(
              id: id,
              origenId: origen,
              destinoId: destino,
              createdAt: atras(dias: dias),
              updatedAt: atras(dias: dias),
              createdBy: Value(solicitante),
              estado: Value(estado),
              solicitanteId: Value(solicitante),
              fechaSolicitud: Value(atras(dias: dias)),
              numero: Value(numero),
              motivoRechazo: Value(motivo),
              syncVersion: const Value(2),
            ),
          );
      var i = 0;
      for (final (producto, cantidad) in lineas) {
        await db
            .into(db.transferenciaItems)
            .insertOnConflictUpdate(
              TransferenciaItemsCompanion.insert(
                id: '$id-l${i++}',
                transferenciaId: id,
                productoId: producto,
                cantidad: cantidad,
                createdAt: atras(dias: dias),
                updatedAt: atras(dias: dias),
              ),
            );
      }
    }

    await transferencia(IdsDemo.tr1, IdsDemo.colOtro1, yo, 'PENDIENTE_AUTORIZACION', yo, 1, [
      (IdsDemo.pJovenes, 2),
      (IdsDemo.pCamino, 5),
    ], numero: 18);
    await transferencia(
      IdsDemo.tr2,
      yo,
      IdsDemo.colOtro2,
      'PENDIENTE_AUTORIZACION',
      IdsDemo.colOtro2,
      2,
      [(IdsDemo.pRevista, 10)],
      numero: 19,
    );
    await transferencia(
      IdsDemo.tr3,
      IdsDemo.colOtro1,
      yo,
      'RECHAZADO',
      yo,
      5,
      [(IdsDemo.pJovenes, 4)],
      motivo: 'No tiene stock de ese libro.',
      numero: 16,
    );
    await transferencia(IdsDemo.tr4, IdsDemo.colOtro2, yo, 'AUTORIZADO', yo, 7, [
      (IdsDemo.pCamino, 1),
    ], numero: 15);
  }

  // ---- Jornada --------------------------------------------------------------------------------------

  Future<void> sembrarJornadaPrevia() async {
    final inicio = _local(atras(dias: 3), 9);
    final fin = _local(atras(dias: 3), 13, 30);
    await db
        .into(db.jornadas)
        .insertOnConflictUpdate(
          JornadasCompanion.insert(
            id: IdsDemo.jornadaPrevia,
            colportorId: yo,
            inicio: inicio,
            fin: Value(fin),
            createdAt: inicio,
            updatedAt: fin,
            createdBy: Value(yo),
            syncVersion: const Value(1),
          ),
        );
  }

  Future<void> sembrarJornadaVieja() async {
    final inicio = _local(atras(dias: 2), 15, 10);
    // Las demás jornadas abiertas se cierran: la activa es la más reciente sin fin.
    final abiertas =
        await (db.select(db.jornadas)..where(
              (j) =>
                  j.fin.isNull() & j.deletedAt.isNull() & j.id.equals(IdsDemo.jornadaVieja).not(),
            ))
            .get();
    for (final j in abiertas) {
      final cierre = j.inicio.add(const Duration(hours: 2));
      await (db.update(db.jornadas)..where((x) => x.id.equals(j.id))).write(
        JornadasCompanion(
          fin: Value(cierre.isAfter(ahora) ? ahora : cierre),
          updatedAt: Value(ahora),
        ),
      );
    }
    await db
        .into(db.jornadas)
        .insertOnConflictUpdate(
          JornadasCompanion.insert(
            id: IdsDemo.jornadaVieja,
            colportorId: yo,
            inicio: inicio,
            createdAt: inicio,
            updatedAt: inicio,
            createdBy: Value(yo),
            syncVersion: const Value(1),
          ),
        );
    c.invalidate(jornadaActualProvider(yo));
  }

  // ---- Colores de las casas -------------------------------------------------------------------------

  /// Deja el color de cada casa como lo dejaría la app con las visitas, ventas y cobros de arriba.
  Future<void> recalcularCasas() async {
    final actualizador = c.read(houseStatusUpdaterProvider);
    for (final id in [IdsDemo.ubMataojo, IdsDemo.ubGrecia, IdsDemo.ubItalia, IdsDemo.ubEdificio]) {
      await actualizador.recalcular(id, ahora: ahora, colportorId: yo);
    }
  }

  // ---- Ayudas ---------------------------------------------------------------------------------------

  /// [fecha] (de un día) a las [hora]:[minuto] locales, en UTC.
  DateTime _local(DateTime fecha, int hora, [int minuto = 0]) {
    final l = fecha.toLocal();
    return DateTime(l.year, l.month, l.day, hora, minuto).toUtc();
  }

  Future<bool> _hay(TableInfo<Table, Object?> tabla, String id) async {
    final filas = await db
        .customSelect(
          'SELECT 1 FROM ${tabla.actualTableName} WHERE id = ? LIMIT 1',
          variables: [Variable<String>(id)],
        )
        .get();
    return filas.isNotEmpty;
  }

  Future<bool> _hayEntregas(String ventaId) async =>
      (await (db.select(db.entregas)..where((e) => e.ventaId.equals(ventaId))).get()).isNotEmpty;

  /// El valor de un `Either` de la app, o una excepción que dice qué se estaba haciendo y qué falla vino.
  R _ok<R>(Either<Object, R> resultado, String queHacia) =>
      resultado.fold((falla) => throw StateError('no se pudo $queHacia: $falla'), (valor) => valor);
}
