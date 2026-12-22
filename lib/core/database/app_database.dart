import 'package:drift/drift.dart';

import '../../datos/sync_fuera_del_area_table.dart';
import '../../datos/sync_queue_table.dart';
import '../../features/agenda/data/datasources/agendas_table.dart';
import '../../features/agenda/data/datasources/visita_misioneros_table.dart';
import '../../features/agenda/data/datasources/visitas_table.dart';
import '../../features/auth/data/datasources/sesion_usuario_table.dart';
import '../../features/catalogo/data/datasources/colecciones_table.dart';
import '../../features/catalogo/data/datasources/parametros_globales_table.dart';
import '../../features/catalogo/data/datasources/precios_generales_table.dart';
import '../../features/catalogo/data/datasources/precios_por_ciudad_table.dart';
import '../../features/catalogo/data/datasources/producto_colecciones_table.dart';
import '../../features/catalogo/data/datasources/productos_table.dart';
import '../../features/cobranzas/data/datasources/cobranza_correcciones_table.dart';
import '../../features/cobranzas/data/datasources/cobranzas_table.dart';
import '../../features/cuenta/data/datasources/alquiler_decisiones_table.dart';
import '../../features/cuenta/data/datasources/becas_de_inscripcion_table.dart';
import '../../features/cuenta/data/datasources/cuenta_colportor_table.dart';
import '../../features/cuenta/data/datasources/cuenta_deuda_historial_table.dart';
import '../../features/depositos/data/datasources/depositos_table.dart';
import '../../features/jornada/data/datasources/campania_coordinadores_table.dart';
import '../../features/jornada/data/datasources/jornada_acompaniantes_table.dart';
import '../../features/jornada/data/datasources/jornadas_table.dart';
import '../../features/mapa/data/datasources/audit_log_table.dart';
import '../../features/mapa/data/datasources/campania_companieros_table.dart';
import '../../features/mapa/data/datasources/campanias_ciudad_table.dart';
import '../../features/mapa/data/datasources/campanias_colportor_table.dart';
import '../../features/mapa/data/datasources/campanias_table.dart';
import '../../features/mapa/data/datasources/ciudades_table.dart';
import '../../features/mapa/data/datasources/espacio_personas_table.dart';
import '../../features/mapa/data/datasources/espacios_table.dart';
import '../../features/mapa/data/datasources/geojson_converter.dart';
import '../../features/mapa/data/datasources/house_status_table.dart';
import '../../features/mapa/data/datasources/notas_table.dart';
import '../../features/mapa/data/datasources/paises_table.dart';
import '../../features/mapa/data/datasources/pares_duplicados_table.dart';
import '../../features/mapa/data/datasources/personas_table.dart';
import '../../features/mapa/data/datasources/ubicacion_unida_table.dart';
import '../../features/mapa/data/datasources/ubicaciones_table.dart';
import '../../features/mapa/data/datasources/uniones_locales_table.dart';
import '../../features/mapa/data/datasources/zona_vertices_table.dart';
import '../../features/mapa/data/datasources/zonas_table.dart';
import '../../features/notificaciones/data/datasources/notificacion_historial_table.dart';
import '../../features/notificaciones/data/datasources/preferencia_de_avisos_pendiente_table.dart';
import '../../features/notificaciones/data/datasources/preferencia_de_avisos_table.dart';
import '../../features/stock/data/datasources/movimientos_stock_table.dart';
import '../../features/stock/data/datasources/pedido_items_table.dart';
import '../../features/stock/data/datasources/pedidos_casa_editora_table.dart';
import '../../features/stock/data/datasources/stocks_table.dart';
import '../../features/tickets/data/datasources/tickets_table.dart';
import '../../features/transferencias/data/datasources/transferencias_table.dart';
import '../../features/ventas/data/datasources/componentes_converter.dart';
import '../../features/ventas/data/datasources/devoluciones_table.dart';
import '../../features/ventas/data/datasources/entregas_table.dart';
import '../../features/ventas/data/datasources/productos_devueltos_converter.dart';
import '../../features/ventas/data/datasources/venta_items_table.dart';
import '../../features/ventas/data/datasources/ventas_table.dart';
import '../logging/app_logger.dart';
import 'app_database.steps.dart';
import 'fecha_utc_converter.dart';
import 'objeto_json_converter.dart';

part 'app_database.g.dart';

/// Base de datos local de la app: Drift sobre SQLite cifrado con SQLCipher (ADR-006, ADR-009).
///
/// Es la clase que consume el resto de la app —y el motor de sync de ADR-017 (`SyncEngine(db:
/// appDb)`, `appDb.transaction(...)`)—. **No sabe de cifrado**: recibe una conexión ya abierta con
/// la clave puesta; eso lo hace `DatabaseHelper`, que es el único que conoce el `PRAGMA key`.
///
/// Las tablas de negocio llegan con cada HU (convenciones §4.2) y viven en su feature
/// (`features/<feature>/data/datasources/<tabla>_table.dart`); acá solo se registran en
/// `@DriftDatabase(tables: [...])`. `drift_dev` genera `_$AppDatabase` en `app_database.g.dart`,
/// que no se versiona: lo regenera `build_runner`, también en CI. Agregar una tabla es siempre lo
/// mismo: sumarla a la lista, subir [versionEsquema] y escribir su paso en [migration], con test.
///
/// Las fechas de toda tabla van en epoch ms UTC con [FechaUtcConverter]
/// (08-conceptos-transversales §8.11), no con columnas `dateTime()` de Drift.
@DriftDatabase(
  tables: [
    Jornadas,
    Ubicaciones,
    Espacios,
    ParesDecididos,
    CampaniasCiudad,
    Zonas,
    ZonaVertices,
    SesionUsuarios,
    AuditLogLocal,
    SyncQueue,
    SyncWatermarks,
    SyncMetas,
    Personas,
    EspacioPersonas,
    Notas,
    Agendas,
    Visitas,
    VisitaMisioneros,
    HouseStatuses,
    NotificacionesHistorial,
    Productos,
    Colecciones,
    ProductoColecciones,
    PreciosPorCiudad,
    PreciosGenerales,
    ParametrosGlobales,
    Stocks,
    MovimientosStock,
    TransferenciasStock,
    TransferenciaItems,
    Ciudades,
    Paises,
    Campanias,
    CampaniasColportor,
    Ventas,
    VentaItems,
    Cobranzas,
    Entregas,
    Devoluciones,
    Depositos,
    Tickets,
    TicketFotosLocales,
    CuentasColportor,
    CuentaDeudaHistoriales,
    PedidosCasaEditora,
    PedidoItems,
    UnionesLocales,
    SyncFueraDelArea,
    UbicacionesUnidas,
    PreferenciasDeAvisos,
    PreferenciasDeAvisosPendientes,
    CampaniaCompanieros,
    AlquilerDecisiones,
    CampaniaCoordinadores,
    JornadaAcompaniantes,
    CorreccionesDeCobro,
    BecasDeInscripcion,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e, {AppLogger? logger}) : _log = logger ?? AppLogger.instance;

  final AppLogger _log;

  /// Versión del esquema (`PRAGMA user_version`). Constante además de getter porque
  /// `DatabaseHelper` la necesita **antes** de construir la DB: el `setup` de la conexión rechaza
  /// un archivo de una versión posterior antes de que Drift lo migre.
  ///
  /// Historia (forward-only, 08-conceptos-transversales §8.10):
  /// - 1: sin tablas (#6).
  /// - 2: `jornada` (#70).
  /// - 3: `ubicacion` y `espacio` (#192).
  /// - 4: `ubicacion_par_decidido`, solo local (#207).
  /// - 5: `campania_ciudad`, `zona` y `zona_vertice`, réplicas del canal de catálogo (#231).
  /// - 6: `sesion_usuario`, copia local del nombre del usuario (#243).
  /// - 7: `audit_log`, la auditoría del dispositivo, solo local (#205: el motivo de la baja).
  /// - 8: `sync_queue` y `sync_watermark`, la cola y los watermarks del motor de sync (#178).
  /// - 9: `persona` y `nota`, solo locales, y `espacio_persona`, que sube solo con ids (HU-UBI-008, #140).
  /// - 10: `agenda` y `visita`, que suben, y la cache `house_status`, que también (BACK-HU-VIS-001, #404).
  /// - 11: `agenda` y `visita` cuelgan del espacio (`espacio_id`), la persona es opcional, la agenda
  ///   usa los estados de la HU (`PROGRAMADA`, `CUMPLIDA`, `NO_CUMPLIDA`, `CANCELADA`) y la visita
  ///   suma el resultado `COBRANZA` (backend 0068 y 0069, #411).
  /// - 12: `notificacion_historial`, el historial del centro de notificaciones, solo local
  ///   (HU-NOT-005, #156).
  /// - 13: `sync_meta`, lo que el motor se acuerda entre aperturas: última bajada, último respaldo y
  ///   la red del último envío (HU-SYNC-007, #486).
  /// - 14: las réplicas del catálogo de ventas, `producto`, `coleccion`, `producto_coleccion`,
  ///   `precio_por_ciudad` y `precio_general` (HU-SYNC-002, HU-SYNC-003, HU-CAT-007, #180).
  /// - 15: `stock`, la réplica de solo lectura del inventario del colportor (HU-STK-004, #545).
  /// - 16: las réplicas de `ciudad`, `campania` y `campania_colportor` (las inscripciones propias):
  ///   de dónde salen las ciudades de la campaña del colportor sin red (#274).
  /// - 17: `venta` y `venta_item`, las ventas del colportor (HU-VEN-001, #423).
  /// - 18: `producto.codigo_editor` (el código de la casa editora, opcional) y `parametro_global`, la
  ///   réplica de solo lectura de los parámetros de toda la aplicación, hoy los días del aviso de
  ///   precios viejos (backend-supabase 0070, HU-CAT-006, #419).
  /// - 19: `cobranza`, el cobro en efectivo, que sube (HU-COB-001, #436).
  /// - 20: `cobranza` suma los datos opcionales de la tarjeta (`tarjeta_tipo`, `tarjeta_marca`,
  ///   `numero_aprobacion`) y de la transferencia (`referencia_transferencia`, `banco_origen`), que
  ///   suben con el cobro (backend-supabase 0072, HU-COB-002 y HU-COB-003, #396).
  /// - 21: `entrega`, lo entregado de cada venta, una fila por producto, que sube (HU-VEN-002, #430).
  /// - 22: `devolucion`, las devoluciones de una venta (qué libros vuelven y qué se hace con la plata de
  ///   más), que sube (HU-VEN-004, #161; backend-supabase 0108, 0136 y 0142). Desde la 26 sin dinero.
  /// - 23: `deposito`, el efectivo que el colportor depositó, con su destino, su concepto y su ticket,
  ///   que sube (HU-CTA-004, #442).
  /// - 24: `agenda` suma `venta_id` y `monto_previsto` (backend-supabase 0068): una cuota del plan de
  ///   una venta es una cita de cobranza con su venta y su monto (HU-COB-004, #166).
  /// - 25: `deposito` suma `validado_en`, `validado_por`, `rechazado_en` y `motivo_rechazo`, que baja el
  ///   pull (backend-supabase#231): con ellas el teléfono sabe si el depósito está por validar,
  ///   validado o rechazado (#596).
  /// - 26: `devolucion` pierde `dinero_retenido` y `monto_reembolsado` (backend-supabase 0157, decisión
  ///   de Cristian, 03/11, «Devol. saldo»): nunca queda plata a favor del cliente, así que la
  ///   devolución ya no guarda dinero (#609).
  /// - 27: `producto` suma `categoria` (backend-supabase 0149, «Categorías» de Cristian, 28/10): la
  ///   etiqueta de cada producto en Precios, en lugar del `tipo` heredado (#561).
  /// - 28: `ciudad` suma `departamento`, que el servidor ya manda en el pull (backend-supabase 0066):
  ///   con él «Mapas offline» ofrece el mapa del departamento de la colportora (#619).
  /// - 29: `deuda_casa_cache`, la última respuesta de la deuda con la casa editora con su hora, solo local:
  ///   se ve sin conexión (HU-CTA-002, #441; backend-supabase 0164).
  /// - 30: `ticket`, la foto y los datos del comprobante del cobro con tarjeta o del depósito, que sube
  ///   y baja lo propio (HU-COB-007, #426); `ticket_foto_local`, la copia de la foto y cómo va su
  ///   subida, solo del teléfono; y `cobranza.ticket_id`, el ticket del cobro.
  /// - 31: `cobranza` pierde `numero_cuota` (backend-supabase 0156, decisión de Cristian, 03/11): el
  ///   cobro ya no guarda qué número de cuota paga (#608).
  /// - 32: `jornada` pierde `tipo_acompaniamiento` (backend-supabase 0169, decisión de Cristian, 04/11):
  ///   ninguna pantalla lo pide; el acompañamiento queda con quién acompaña (#642).
  /// - 33: la entrega diferida (HU-VEN-003, #433): `entrega.fecha_prevista` y, en `agenda`, el tipo
  ///   `ENTREGA` con la entrega que agenda (`entrega_id`; `venta_id` ya estaba desde la 24)
  ///   (backend-supabase 0068).
  /// - 34: `visita` guarda las horas de la entrevista (`entrevista_entrada` y `entrevista_salida`, #466,
  ///   decisión de Cristian, 23/10) y `visita_misionero`, los misioneros que la colportora dejó en una
  ///   entrevista sin venta («Lo que dejaste», #608; backend-supabase 0160).
  /// - 35: `sync_queue.op` acepta `marcar_como_duplicado`, el trabajo de la unión de duplicados del
  ///   motor de sync (contrato-sync-engine §6.2, HU-UBI-006, #679).
  /// - 36: `ubicacion_union_local`, qué movió cada unión de duplicados hecha en el teléfono, solo
  ///   local: si el servidor rechaza su trabajo, la unión se deshace y el par queda separado
  ///   (decisión de Cristian, 10/11, «Unión rech.»; HU-UBI-006, #679).
  /// - 37: `sync_fuera_del_area`, la marca del motor de las casas que salieron del área del colportor
  ///   (contrato-sync-engine §2.1): el pull de `ubicacion`, `espacio` y `house_status` (I2, #181); y
  ///   `pais`, la réplica del catálogo de países que el contrato lista como `pull` (P1 de #181).
  /// - 38: `cobranza` suma `anulado_at` y `motivo_anulacion`, la marca de anulado que sube con el cobro
  ///   (backend-supabase 0072, HU-COB-006, #422).
  /// - 39: `campania.alquiler_monto` (lo que cobra la campaña de alquiler) y `deposito.anulado_at` (el
  ///   pago de alquiler devuelto), que bajan por el pull: de ahí sale el saldo de «Mi alquiler»
  ///   (backend-supabase 0114 y 0167, HU-CTA-007, #389).
  /// - 40: `producto` pierde `tipo` (backend-supabase 0198, #233: el servidor ya no tiene la columna;
  ///   la categoría la reemplaza desde la 27) (#735).
  /// - 41: la deuda con la casa editora baja con la sincronización (decisión de Cristian, 05/11;
  ///   backend-supabase 0179, #254; HU-CTA-002, #671): `cuenta_colportor` y `cuenta_deuda_historial`,
  ///   réplicas de solo lectura, y `pedido_casa_editora` y `pedido_item`, que el contrato declara `push` con
  ///   pull de lo propio (0124) y por ahora solo reciben lo que baja; con ellas el teléfono calcula la deuda,
  ///   el saldo por pedido y la variación semanal sin llamar al servidor. `deuda_casa_cache`, la última
  ///   respuesta de la RPC, se quita: ya nadie la llena (se vuelve a calcular de lo que baja).
  /// - 42: `campania` suma `limite_deuda`, el límite de deuda de la campaña en centavos (backend-supabase 0120,
  ///   «Límite ped.» del 25/10), para que el pedido a la casa editora avise sin conexión cuando lo pasa
  ///   (HU-STK-009, #387). Vacía hasta que el pull trae la campaña de nuevo: sin límite no hay aviso.
  /// - 43: `ubicacion_unida`, la marca de unión que baja con la ubicación (`unida_a_id`), solo local y
  ///   de solo bajada: de ahí salen la leyenda «Unida a otra ubicación» y la guarda de «Reactivar»
  ///   (backend-supabase 0051, «Marca local» de Cristian, 28/10, HU-UBI-006, #285).
  /// - 44: `transferencia_stock` y `transferencia_item`, las transferencias de materiales entre colportores
  ///   que el teléfono pide y cancela, y que baja a las dos puntas (backend-supabase 0139 y 0148,
  ///   HU-STK-005, #512).
  /// - 45: `espacio` pierde `descripcion` (backend-supabase 0104, «Notas depto», HU-UBI-007, #290): lo que
  ///   hubiera escrito ahí pasa antes a una nota del depto (`nota`, `target_type = ESPACIO`), así que ningún
  ///   texto escrito en campo se descarta.
  /// - 46: los seguimientos del 24/11 (backend-supabase 0206 a 0208, #313; #769): `ubicacion.nombre`, el
  ///   nombre opcional del lugar («Nombre ubic.»); `preferencia_de_avisos`, las preferencias de avisos de la
  ///   persona, una fila que sube y baja con el sync para cambiarlas sin señal («Avisos s/red»); y
  ///   `campania_companiero`, los nombres de los compañeros de campaña, de solo bajada («Nombres camp.»).
  /// - 47: `alquiler_decision`, la réplica de solo bajada de lo que decidió el coordinador con lo pagado de
  ///   alquiler por quien se dio de baja: de ahí sale la campaña de la baja en «Mi alquiler»
  ///   (backend-supabase 0201, HU-CTA-007, #740).
  /// - 48: `preferencia_de_avisos_pendiente`, solo local: los cambios de avisos hechos antes de que bajara la
  ///   fila de `preferencia_de_avisos`, que se aplican encima cuando baja («Avisos antes» de Cristian, 30/11, #783).
  /// - 49: `campania_coordinador`, los coordinadores de la campaña que baja el pull (solo lectura), y
  ///   `jornada_acompaniante`, quién acompañó cada jornada, una fila por acompañante, que sube con ella
  ///   (backend-supabase 0176 y 0178, «Dos acomp.» y «Lista acomp.» de Cristian; HU-JOR-003, #146).
  /// - 50: `pedido_casa_editora.despachado_en` y `recibido_en`, la fecha real de despacho y la hora en que la
  ///   colportora confirmó lo recibido (backend-supabase 0216; HU-STK-009, #805).
  /// - 51: `pedido_item.cantidad_recibida_tarde` y `falta_llegar`, lo que llegó después de la primera recepción y
  ///   lo que todavía falta llegar de la línea (backend-supabase 0217, «Llegó tarde» de Cristian; HU-STK-009,
  ///   #823).
  /// - 52: `cobranza.corregido_at`, la hora del teléfono de la última corrección del monto o del medio de un
  ///   cobro (backend-supabase 0151, `CB007` a `CB009`; HU-COB-006, #422 y #587), y `cobranza_correccion_local`,
  ///   solo local: cómo estaba el cobro antes de la corrección, para decir «Antes decía…» y para devolverlo a como
  ///   estaba si el servidor la rechaza.
  /// - 53: `movimiento_stock`, el historial del stock de la colportora: baja con el pull (lo propio) y sube el
  ///   ajuste que ella registra desde el teléfono («Ajustar mi stock», backend-supabase 0148; HU-STK-004, #549).
  /// - 54: `coleccion.precio_de_los_libros_a_elegir`, el precio de venta exacto de los libros que se eligen en un
  ///   combo (backend-supabase 0226, #862).
  /// - 55: `beca_inscripcion`, la beca de cada inscripción propia como la calcula el servidor (tipo, meta, compra a
  ///   la CES, libros que faltan y logro), de solo bajada: la llena el pull de `campania_colportor`
  ///   (backend-supabase 0231 y 0232, HU-BEC-003, #886).
  ///
  /// Al subirla: `dart run drift_dev make-migrations` congela la versión nueva en `drift_schemas/`,
  /// regenera `app_database.steps.dart` y los tests de `test/drift/` (convenciones §9).
  static const int versionEsquema = 55;

  /// Versión del esquema (`PRAGMA user_version`). HU-AUTH-009 la lee para validar que la DB abrió
  /// bien; `DatabaseHelper.abrir` hace esa comprobación.
  @override
  int get schemaVersion => versionEsquema;

  /// Una DB nueva se crea entera con el esquema actual ([Migrator.createAll]). Una existente sube
  /// paso a paso desde su versión con [stepByStep] (`app_database.steps.dart`, generado por
  /// `drift_dev make-migrations`): cada paso `fromNToM` recibe el esquema **congelado** de la
  /// versión `M` (`drift_schemas/`), así que crear una tabla en el paso 1 → 2 la crea como era en
  /// la 2 aunque después cambie. Un paso ya publicado no se edita. Los tests de
  /// `test/drift/app_database/` migran desde cada versión congelada y comparan con
  /// `SchemaVerifier` (convenciones §9).
  ///
  /// **Toda la subida va en una transacción, con `user_version` adentro.** Drift 2.34 corre
  /// `onUpgrade` sin transacción y escribe la versión recién al final, y `createIndex` no usa
  /// `IF NOT EXISTS`: un corte a mitad de camino (disco lleno, la app matada) dejaría las tablas
  /// del paso a medias con la versión vieja, y cada apertura siguiente fallaría en el mismo
  /// `CREATE INDEX` —la DB quedaría inabrible y solo quedaría "Empezar de nuevo", con las jornadas
  /// sin sincronizar adentro—. En SQLite el DDL es transaccional: si algo falla se revierte todo y
  /// la próxima apertura reintenta desde la versión de antes.
  ///
  /// `beforeOpen` agrega el log `[DB][MIGRATION]` de convenciones §7.4.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, desde, hasta) => transaction(() async {
      await _pasos(m, desde, hasta);
      await customStatement('PRAGMA user_version = $hasta');
    }),
    beforeOpen: (detalles) async {
      if (detalles.wasCreated) {
        _log.info(LogModulo.db, 'DB_CREADA', 'esquema inicial creado', {'version': schemaVersion});
      } else if (detalles.hadUpgrade) {
        _log.info(LogModulo.db, 'MIGRATION', 'migración ejecutada', {
          'from': detalles.versionBefore,
          'to': detalles.versionNow,
        });
      }
    },
  );

  /// Los pasos `N → N+1` contra el esquema congelado de cada versión (`app_database.steps.dart`).
  static final OnUpgrade _pasos = stepByStep(
    from1To2: (m, esquema) async {
      await m.createTable(esquema.jornada);
      await m.createIndex(esquema.jornadaColportorIdx);
    },
    from2To3: (m, esquema) async {
      await m.createTable(esquema.ubicacion);
      await m.createIndex(esquema.ubicacionCiudadIdx);
      await m.createTable(esquema.espacio);
      await m.createIndex(esquema.espacioUbicacionIdx);
    },
    // Solo crea una tabla: las jornadas, ubicaciones y espacios quedan como estaban.
    from3To4: (m, esquema) async {
      await m.createTable(esquema.ubicacionParDecidido);
    },
    // Solo crea las réplicas del catálogo, vacías (las llena el pull): las jornadas, ubicaciones,
    // espacios y pares decididos quedan como estaban.
    from4To5: (m, esquema) async {
      await m.createTable(esquema.campaniaCiudad);
      await m.createIndex(esquema.campaniaCiudadCiudadIdIdx);
      await m.createTable(esquema.zona);
      await m.createIndex(esquema.zonaCampaniaCiudadIdx);
      await m.createTable(esquema.zonaVertice);
      await m.createIndex(esquema.zonaVerticeZonaIdx);
    },
    // Solo crea la tabla del nombre, vacía (se llena al entrar): nada de lo guardado cambia.
    from5To6: (m, esquema) async {
      await m.createTable(esquema.sesionUsuario);
    },
    // Solo crea la auditoría local, vacía: nada de lo guardado cambia (las bajas anteriores quedan
    // sin motivo y la Lista no muestra ninguno).
    from6To7: (m, esquema) async {
      await m.createTable(esquema.auditLog);
      await m.createIndex(esquema.auditLogEventoUuidIdx);
    },
    // Solo crea la cola y los watermarks del motor, vacíos: nada de lo guardado cambia. Lo que se
    // dio de alta antes de la 8 no se encoló nunca (sin motor, encolar fallaba y el alta no se
    // guardaba), así que no hay nada que recuperar.
    from7To8: (m, esquema) async {
      await m.createTable(esquema.syncQueue);
      await m.createIndex(esquema.syncQueueEstadoOrden);
      await m.createIndex(esquema.syncQueueFila);
      await m.createIndex(esquema.syncQueueDoneAt);
      await m.createTable(esquema.syncWatermark);
    },
    // Solo crea las tablas de las personas, vacías: nada de lo guardado cambia.
    from8To9: (m, esquema) async {
      await m.createTable(esquema.persona);
      await m.createTable(esquema.espacioPersona);
      await m.createIndex(esquema.espacioPersonaEspacioIdx);
      await m.createIndex(esquema.espacioPersonaPersonaIdx);
      await m.createTable(esquema.nota);
      await m.createIndex(esquema.notaObjetivoIdx);
    },
    // Solo crea las tablas de la agenda, las visitas y la cache del color de las casas, vacías: nada
    // de lo guardado cambia ni se encola al migrar.
    from9To10: (m, esquema) async {
      await m.createTable(esquema.agenda);
      await m.createIndex(esquema.agendaColportorIdx);
      await m.createIndex(esquema.agendaEspacioPersonaIdx);
      await m.createTable(esquema.visita);
      await m.createIndex(esquema.visitaColportorIdx);
      await m.createIndex(esquema.visitaEspacioPersonaIdx);
      await m.createTable(esquema.houseStatus);
    },
    // Reescribe `visita` y `agenda` (SQLite no cambia un NOT NULL ni un CHECK): conserva todas las
    // filas. El `espacio_id` sale del vínculo que ya tenían (`espacio_persona.espacio_id`); un
    // vínculo que todavía no llegó al teléfono deja el espacio vacío (no se inventa uno). Los
    // estados viejos de la agenda pasan a los de la HU. Nada se encola al migrar.
    from10To11: (m, esquema) async {
      const espacioDelVinculo = CustomExpression<String>(
        'COALESCE((SELECT ep.espacio_id FROM espacio_persona ep '
        "WHERE ep.id = espacio_persona_id), '')",
      );
      await m.alterTable(
        TableMigration(
          esquema.visita,
          newColumns: [esquema.visita.espacioId],
          columnTransformer: {esquema.visita.espacioId: espacioDelVinculo},
        ),
      );
      await m.alterTable(
        TableMigration(
          esquema.agenda,
          newColumns: [esquema.agenda.espacioId],
          columnTransformer: {
            esquema.agenda.espacioId: espacioDelVinculo,
            esquema.agenda.estado: const CustomExpression<String>(
              "CASE estado WHEN 'PENDIENTE' THEN 'PROGRAMADA' "
              "WHEN 'COMPLETADA' THEN 'CUMPLIDA' ELSE estado END",
            ),
          },
        ),
      );
      // `alterTable` vuelve a crear los índices que ya tenía cada tabla, no los nuevos.
      await m.createIndex(esquema.visitaEspacioIdx);
      await m.createIndex(esquema.agendaEspacioIdx);
    },
    // Solo crea el historial de avisos, vacío: nada de lo guardado cambia.
    from11To12: (m, esquema) async {
      await m.createTable(esquema.notificacionHistorial);
      await m.createIndex(esquema.notificacionHistorialRecibidaIdx);
    },
    // Solo crea la tabla de metadatos del motor, vacía: nada de lo guardado cambia. Hasta que el
    // motor anote algo, la vista de estado dice «Todavía no hubo».
    from12To13: (m, esquema) async {
      await m.createTable(esquema.syncMeta);
    },
    // Solo crea las réplicas del catálogo de ventas, vacías (las llena el pull, entero la primera
    // vez): nada de lo guardado cambia. El servidor baja desde cero toda entidad que el watermark
    // del teléfono no tiene, así que no hace falta tocar `sync_watermark`.
    from13To14: (m, esquema) async {
      await m.createTable(esquema.producto);
      await m.createTable(esquema.coleccion);
      await m.createTable(esquema.productoColeccion);
      await m.createIndex(esquema.productoColeccionColeccionIdx);
      await m.createTable(esquema.precioPorCiudad);
      await m.createIndex(esquema.precioPorCiudadCampaniaCiudadIdx);
      await m.createIndex(esquema.precioPorCiudadProductoIdx);
      await m.createIndex(esquema.precioPorCiudadColeccionIdx);
      await m.createTable(esquema.precioGeneral);
      await m.createIndex(esquema.precioGeneralProductoIdx);
      await m.createIndex(esquema.precioGeneralColeccionIdx);
    },
    // Solo crea la réplica del stock, vacía (la llena el pull, entero la primera vez): nada de lo
    // guardado cambia ni se encola al migrar.
    from14To15: (m, esquema) async {
      await m.createTable(esquema.stock);
      await m.createIndex(esquema.stockUsuarioIdx);
    },
    // Solo crea las réplicas de las ciudades y de las campañas del colportor, vacías (las llena el
    // pull, entero la primera vez): nada de lo guardado cambia. Borra la fecha de la última bajada
    // de `sync_meta`: una instalación que viene de la versión anterior ya bajó alguna vez, pero estas
    // réplicas todavía no, y «hubo una bajada y no hay inscripciones» no es «no hay campañas» sino
    // «todavía no sé» (`CampaniasDelColportorLocalDataSourceDrift.leer`). El watermark de cada
    // entidad no se toca: el servidor baja desde cero las que el teléfono nunca bajó.
    from15To16: (m, esquema) async {
      await m.createTable(esquema.ciudad);
      await m.createTable(esquema.campania);
      await m.createTable(esquema.campaniaColportor);
      await m.createIndex(esquema.campaniaColportorUsuarioIdx);
      await m.database.customStatement("DELETE FROM sync_meta WHERE clave = 'last_pull_at'");
    },
    // Solo crea las ventas y sus ítems, vacíos: nada de lo guardado cambia ni se encola al migrar.
    from16To17: (m, esquema) async {
      await m.createTable(esquema.venta);
      await m.createIndex(esquema.ventaColportorIdx);
      await m.createIndex(esquema.ventaEspacioPersonaIdx);
      await m.createTable(esquema.ventaItem);
      await m.createIndex(esquema.ventaItemVentaIdx);
    },
    // Suma la columna `codigo_editor` a `producto` (vacía: ninguna fila que ya estaba cambia) y crea
    // `parametro_global`, vacía (la llena el pull, entero la primera vez: el servidor baja desde cero
    // toda entidad que el watermark del teléfono no tiene). Sin código, el producto se encuentra por
    // nombre, que es lo que pasaba hasta ahora. Un producto ya bajado recibe su código cuando
    // Administración lo cambia en el servidor (agregar la columna no mueve el cursor del delta).
    from17To18: (m, esquema) async {
      await m.addColumn(esquema.producto, esquema.producto.codigoEditor);
      await m.createTable(esquema.parametroGlobal);
    },
    // Solo crea los cobros, vacía: nada de lo guardado cambia ni se encola al migrar.
    from18To19: (m, esquema) async {
      await m.createTable(esquema.cobranza);
      await m.createIndex(esquema.cobranzaVentaIdx);
    },
    // Suma a `cobranza` los datos opcionales de la tarjeta y de la transferencia, vacíos: ningún cobro
    // que ya estaba cambia ni se vuelve a encolar al migrar.
    from19To20: (m, esquema) async {
      await m.addColumn(esquema.cobranza, esquema.cobranza.tarjetaTipo);
      await m.addColumn(esquema.cobranza, esquema.cobranza.tarjetaMarca);
      await m.addColumn(esquema.cobranza, esquema.cobranza.numeroAprobacion);
      await m.addColumn(esquema.cobranza, esquema.cobranza.referenciaTransferencia);
      await m.addColumn(esquema.cobranza, esquema.cobranza.bancoOrigen);
    },
    // Solo crea la tabla de las entregas, vacía: nada de lo guardado cambia ni se encola al migrar.
    // Las ventas de antes quedan sin entrega registrada (los datos son simulados hasta diciembre).
    from20To21: (m, esquema) async {
      await m.createTable(esquema.entrega);
      await m.createIndex(esquema.entregaVentaIdx);
    },
    // Solo crea la tabla de las devoluciones, vacía: nada de lo guardado cambia ni se encola al migrar.
    from21To22: (m, esquema) async {
      await m.createTable(esquema.devolucion);
      await m.createIndex(esquema.devolucionVentaIdx);
    },
    // Solo crea la tabla de los depósitos, vacía: nada de lo guardado cambia ni se encola al migrar.
    from22To23: (m, esquema) async {
      await m.createTable(esquema.deposito);
      await m.createIndex(esquema.depositoTicketIdx);
    },
    // Suma a `agenda` la venta de la que sale la cita y el monto previsto (una cuota del plan de una
    // venta, HU-COB-004): vacíos, ninguna cita que ya estaba cambia ni se vuelve a encolar al migrar.
    // Se reescribe la tabla porque suma el `CHECK` del monto previsto, y `alterTable` no recrea el
    // índice nuevo.
    from23To24: (m, esquema) async {
      await m.alterTable(
        TableMigration(
          esquema.agenda,
          newColumns: [esquema.agenda.ventaId, esquema.agenda.montoPrevisto],
        ),
      );
      await m.createIndex(esquema.agendaVentaIdx);
    },
    // Suma a `deposito` las cuatro columnas que pone el servidor y ahora bajan por el pull (la
    // validación y el rechazo con su motivo, backend-supabase#231): vacías, ningún depósito que ya
    // estaba cambia ni se vuelve a encolar al migrar; el próximo pull las completa.
    from24To25: (m, esquema) async {
      await m.addColumn(esquema.deposito, esquema.deposito.validadoEn);
      await m.addColumn(esquema.deposito, esquema.deposito.validadoPor);
      await m.addColumn(esquema.deposito, esquema.deposito.rechazadoEn);
      await m.addColumn(esquema.deposito, esquema.deposito.motivoRechazo);
    },
    // Saca de `devolucion` las dos columnas de dinero (`dinero_retenido` y `monto_reembolsado`): nunca
    // queda plata a favor del cliente (backend-supabase 0157). Se reescribe la tabla (SQLite no quita
    // un CHECK) y se conserva cada devolución con sus libros, su motivo, su fecha y su auditoría; lo
    // que valían las dos columnas se pierde (datos simulados hasta diciembre) y nada se vuelve a
    // encolar al migrar. `alterTable` vuelve a crear los índices que ya tenía la tabla.
    from25To26: (m, esquema) async {
      await m.alterTable(TableMigration(esquema.devolucion));
    },
    // Suma a `producto` la categoría que ahora baja el pull (backend-supabase 0149): vacía, ningún
    // producto que ya estaba cambia. El servidor subió la versión de cada producto al cargar la
    // categoría, así que el próximo pull la trae; hasta entonces el producto no se ofrece en Precios
    // (no se deriva de `tipo`: decisión de Cristian, 28/10).
    from26To27: (m, esquema) async {
      await m.addColumn(esquema.producto, esquema.producto.categoria);
    },
    // Suma a `ciudad` el departamento que el servidor ya manda en el pull de catálogos (backend-supabase
    // 0066) y el motor ignoraba: vacío, ninguna ciudad que ya estaba cambia. El servidor sube la versión
    // de cada ciudad al cargarle el departamento, así que el próximo pull lo trae; hasta entonces
    // «Mapas offline» no ofrece «Mi departamento» (#619).
    from27To28: (m, esquema) async {
      await m.addColumn(esquema.ciudad, esquema.ciudad.departamento);
    },
    // Solo crea la tabla de la deuda guardada, vacía: nada de lo guardado cambia. Hasta la primera
    // lectura con conexión, la pantalla no tiene qué mostrar sin red.
    from28To29: (m, esquema) async {
      await m.createTable(esquema.deudaCasaCache);
    },
    // Crea las tablas de los tickets, vacías, y suma `cobranza.ticket_id` (vacío en los cobros que ya
    // están): nada de lo guardado cambia ni se encola al migrar.
    from29To30: (m, esquema) async {
      await m.createTable(esquema.ticket);
      await m.createTable(esquema.ticketFotoLocal);
      await m.addColumn(esquema.cobranza, esquema.cobranza.ticketId);
    },
    // Saca de `cobranza` la columna `numero_cuota` (backend-supabase 0156): el cobro ya no guarda qué
    // número de cuota paga. Se reescribe la tabla y se conserva cada cobro con el resto de sus columnas
    // (la venta, el monto, el medio, los datos de la tarjeta y de la transferencia, el ticket, la
    // auditoría); lo que valía `numero_cuota` se pierde (datos simulados hasta diciembre) y nada se
    // vuelve a encolar al migrar. `alterTable` vuelve a crear el índice `cobranza_venta_idx`.
    from30To31: (m, esquema) async {
      await m.alterTable(TableMigration(esquema.cobranza));
    },
    // Saca de `jornada` la columna `tipo_acompaniamiento` (backend-supabase 0169): ninguna pantalla la
    // pide y el servidor ya no la tiene. Se reescribe la tabla y se conserva cada jornada con el resto
    // de sus columnas (inicio, fin, quién acompaña, totales, auditoría); lo que valía la columna se
    // pierde (nadie la escribía) y nada se vuelve a encolar al migrar. `alterTable` vuelve a crear el
    // índice `jornada_colportor_idx` y deja los `CHECK`.
    from31To32: (m, esquema) async {
      await m.alterTable(TableMigration(esquema.jornada));
    },
    // Suma `entrega.fecha_prevista` (las filas que ya estaban quedan sin fecha acordada) y reescribe
    // `agenda` (SQLite no cambia un `CHECK`): deja entrar el tipo `ENTREGA`, suma `entrega_id` (vacío
    // en todas las citas que ya estaban) y conserva cada fila con el resto de sus columnas, entre ellas
    // `venta_id` y `monto_previsto` de las cuotas del plan. Nada se vuelve a encolar al migrar.
    // `alterTable` vuelve a crear los índices que `agenda` ya tenía.
    from32To33: (m, esquema) async {
      await m.addColumn(esquema.entrega, esquema.entrega.fechaPrevista);
      await m.alterTable(TableMigration(esquema.agenda, newColumns: [esquema.agenda.entregaId]));
    },
    // Suma a `visita` las horas de la entrevista (las visitas que ya estaban quedan sin horas: no se
    // inventan) y crea `visita_misionero` vacía, con su índice. Nada se vuelve a encolar al migrar.
    from33To34: (m, esquema) async {
      await m.addColumn(esquema.visita, esquema.visita.entrevistaEntrada);
      await m.addColumn(esquema.visita, esquema.visita.entrevistaSalida);
      await m.createTable(esquema.visitaMisionero);
      await m.createIndex(esquema.visitaMisioneroVisitaIdx);
    },
    // Reescribe `sync_queue` (SQLite no cambia un `CHECK`) para que `op` acepte
    // `marcar_como_duplicado`, la unión de duplicados como trabajo del motor (contrato-sync-engine
    // §6.2). Conserva cada job con su estado, su lugar en la cola y su payload: nada se pierde ni se
    // vuelve a encolar. `alterTable` vuelve a crear los índices que la tabla ya tenía.
    from34To35: (m, esquema) async {
      await m.alterTable(TableMigration(esquema.syncQueue));
    },
    // Solo crea la tabla de las uniones, vacía: nada de lo guardado cambia. Las uniones hechas antes
    // de la 36 no guardaron qué movieron, así que si su trabajo vuelve rechazado no se deshacen (los
    // datos son simulados hasta diciembre: no se migra nada).
    from35To36: (m, esquema) async {
      await m.createTable(esquema.ubicacionUnionLocal);
    },
    // Solo crea la marca de «fuera del área» del motor y la réplica de `pais`, vacías: nada de lo
    // guardado cambia. La marca la llena el pull de las casas y `pais`, el del catálogo (#181).
    from36To37: (m, esquema) async {
      await m.createTable(esquema.syncFueraDelArea);
      await m.createTable(esquema.pais);
    },
    // Suma a `cobranza` la marca de anulado y su motivo, vacíos: ningún cobro que ya estaba cambia (todos
    // quedan vigentes) ni se vuelve a encolar al migrar.
    from37To38: (m, esquema) async {
      await m.addColumn(esquema.cobranza, esquema.cobranza.anuladoAt);
      await m.addColumn(esquema.cobranza, esquema.cobranza.motivoAnulacion);
    },
    // Suma `campania.alquiler_monto` y `deposito.anulado_at`, vacías: ninguna campaña ni depósito que ya
    // estaba cambia ni se encola al migrar. Hasta que el pull las traiga, una campaña sin monto se lee
    // como «no cobra alquiler» (ante la duda no se inventa una deuda) y ningún depósito está anulado. El
    // servidor sube la versión de la fila al cambiar el monto o devolver el pago, así que el próximo
    // pull las completa (agregar la columna no mueve el cursor del delta, como en el esquema 18).
    from38To39: (m, esquema) async {
      await m.addColumn(esquema.campania, esquema.campania.alquilerMonto);
      await m.addColumn(esquema.deposito, esquema.deposito.anuladoAt);
    },
    // Saca `tipo` de `producto` (backend-supabase 0198): SQLite no borra una columna `NOT NULL` sin
    // recrear la tabla, y `alterTable` la recrea copiando cada columna que sigue. Ningún producto del
    // catálogo se pierde ni cambia (su `categoria`, su `sync_version` y sus precios quedan igual, y el
    // pull no los vuelve a bajar). La tabla no tiene índices propios ni nada que apunte a ella.
    from39To40: (m, esquema) async {
      await m.alterTable(TableMigration(esquema.producto));
    },
    // Crea las cuatro réplicas de la deuda con la casa editora, vacías (las llena el pull, entero la primera
    // vez), y quita `deuda_casa_cache`: era la última respuesta de la RPC, que ya no se llama, y la deuda
    // vuelve a calcularse de lo que baja (los datos son simulados hasta diciembre: no se migra nada). Nada
    // de lo guardado por la colportora cambia ni se encola al migrar. Borra la fecha de la última bajada de
    // `sync_meta` (igual que `from15To16`): la instalación ya bajó alguna vez, pero estas réplicas todavía
    // no, y «hubo una bajada y no hay cuenta» no es «no hay deuda» sino «todavía no sé»: sin esto, hasta
    // la primera sincronización la tarjeta diría «$ 0». Los watermarks no se tocan: el servidor baja
    // desde cero las entidades que el teléfono nunca bajó.
    from40To41: (m, esquema) async {
      await m.createTable(esquema.cuentaColportor);
      await m.createIndex(esquema.cuentaColportorUsuarioIdx);
      await m.createTable(esquema.cuentaDeudaHistorial);
      await m.createIndex(esquema.cuentaDeudaHistorialUsuarioIdx);
      await m.createTable(esquema.pedidoCasaEditora);
      await m.createIndex(esquema.pedidoCasaEditoraColportorIdx);
      await m.createTable(esquema.pedidoItem);
      await m.createIndex(esquema.pedidoItemPedidoIdx);
      await m.deleteTable('deuda_casa_cache');
      await m.database.customStatement("DELETE FROM sync_meta WHERE clave = 'last_pull_at'");
    },
    // Suma `limite_deuda` a `campania`, vacía: ninguna campaña que ya estaba cambia. Cada una recibe su
    // límite cuando el servidor la vuelve a mandar (agregar la columna no mueve el cursor del delta). Nada
    // de lo guardado por la colportora cambia ni se encola al migrar.
    from41To42: (m, esquema) async {
      await m.addColumn(esquema.campania, esquema.campania.limiteDeuda);
    },
    // Solo crea la marca de unión, vacía (la llena el pull con el `unida_a_id` de cada ubicación): nada
    // de lo guardado cambia. Las uniones que el servidor ya había mandado antes no se recuperan solas
    // (el pull es por delta); las que hizo este teléfono siguen en la auditoría local (#285).
    from42To43: (m, esquema) async {
      await m.createTable(esquema.ubicacionUnida);
    },
    // Solo crea las tablas de las transferencias, vacías (las llena el pull y el colportor al pedirlas):
    // nada de lo guardado cambia ni se encola al migrar.
    from43To44: (m, esquema) async {
      await m.createTable(esquema.transferenciaStock);
      await m.createIndex(esquema.transferenciaStockOrigenIdx);
      await m.createIndex(esquema.transferenciaStockDestinoIdx);
      await m.createTable(esquema.transferenciaItem);
      await m.createIndex(esquema.transferenciaItemTransferenciaIdx);
    },
    // Saca `descripcion` de `espacio` (backend-supabase 0104, #290). Antes, el texto que tuviera un depto
    // pasa a una nota suya (`nota` con `target_type = ESPACIO`, local-only), con la fecha y la autora del
    // depto: nunca se descarta un texto escrito en campo (decisión del 27/10, #498). Los espacios dados de
    // baja también (el historial se conserva). Un texto en blanco no es una nota. Después se recrea `espacio`
    // sin la columna, copiando las que siguen (`alterTable` también vuelve a crear `espacio_ubicacion_idx`).
    // Nada de lo guardado cambia ni se encola al migrar: la nota es local y las filas de `espacio` quedan
    // como estaban.
    from44To45: (m, esquema) async {
      await m.database.customStatement(
        'INSERT INTO nota (id, target_type, target_id, texto, categoria, created_at, updated_at, '
        'created_by, deleted_at, sync_version) '
        "SELECT lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' || "
        "substr(hex(randomblob(2)), 2) || '-' || substr('89ab', abs(random()) % 4 + 1, 1) || "
        "substr(hex(randomblob(2)), 2) || '-' || hex(randomblob(6))), "
        "'ESPACIO', id, trim(descripcion), NULL, created_at, updated_at, created_by, NULL, 0 "
        "FROM espacio WHERE descripcion IS NOT NULL AND trim(descripcion) <> ''",
      );
      await m.alterTable(TableMigration(esquema.espacio));
    },
    // Suma `nombre` a `ubicacion`, vacía (las ubicaciones que ya estaban no tienen nombre) y crea las dos
    // tablas nuevas, vacías: las llena el pull (los compañeros y las preferencias de la persona). Nada de lo
    // guardado por la colportora cambia ni se encola al migrar. Las preferencias que la persona ya tenía en
    // el servidor bajan con el pull: la migración del servidor (0207) le creó su fila.
    from45To46: (m, esquema) async {
      await m.addColumn(esquema.ubicacion, esquema.ubicacion.nombre);
      await m.createTable(esquema.preferenciaDeAvisos);
      await m.createTable(esquema.campaniaCompaniero);
      await m.createIndex(esquema.campaniaCompanieroCampaniaIdx);
    },
    // Solo crea la réplica de las decisiones del alquiler, vacía (la llena el pull, entera la primera vez:
    // la entidad no tiene marca): nada de lo guardado cambia ni se encola al migrar. Hasta que baje, la
    // campaña de una baja se lee «por decidir» solo si hay algo pagado, que es lo que se sabía.
    from46To47: (m, esquema) async {
      await m.createTable(esquema.alquilerDecision);
      await m.createIndex(esquema.alquilerDecisionUsuarioCampaniaIdx);
    },
    // Solo crea los cambios de avisos a la espera de la fila del servidor, vacía: nada de lo guardado cambia ni
    // se encola al migrar (antes de esta versión un cambio sin fila no se guardaba).
    from47To48: (m, esquema) async {
      await m.createTable(esquema.preferenciaDeAvisosPendiente);
    },
    // Solo crea las dos tablas, vacías: la lista de coordinadores la llena el pull y los acompañantes los
    // anota la colportora desde ahora. Lo que ya estaba (`jornada.acompaniante_id`) no se toca ni se
    // encola: el servidor ya pasó esos acompañantes a su tabla (0176).
    from48To49: (m, esquema) async {
      await m.createTable(esquema.campaniaCoordinador);
      await m.createIndex(esquema.campaniaCoordinadorCampaniaIdx);
      await m.createTable(esquema.jornadaAcompaniante);
      await m.createIndex(esquema.jornadaAcompanianteJornadaIdx);
    },
    // Dos columnas que aceptan nulo: lo que ya estaba (pedidos, líneas y la cola de sync) no se toca y los
    // pedidos de antes quedan sin fecha real; el pull de lo propio las llena. Nada se encola.
    from49To50: (m, esquema) async {
      await m.addColumn(esquema.pedidoCasaEditora, esquema.pedidoCasaEditora.despachadoEn);
      await m.addColumn(esquema.pedidoCasaEditora, esquema.pedidoCasaEditora.recibidoEn);
    },
    // Dos columnas que aceptan nulo (HU-STK-009, «Llegó tarde», backend-supabase 0217): lo que llegó después de
    // la primera recepción y lo que sigue faltando por línea. Lo que ya estaba (pedidos, líneas y la cola de
    // sync) no se toca: las líneas de antes quedan sin ellas y el pull de lo propio las llena. Nada se encola.
    from50To51: (m, esquema) async {
      await m.addColumn(esquema.pedidoItem, esquema.pedidoItem.cantidadRecibidaTarde);
      await m.addColumn(esquema.pedidoItem, esquema.pedidoItem.faltaLlegar);
    },
    // Una columna que acepta nulo y una tabla vacía (HU-COB-006, vista 30 C, backend-supabase 0151): ningún cobro
    // que ya estaba cambia (todos quedan sin corregir) ni se encola al migrar. La tabla de «cómo estaba antes» se
    // llena al corregir.
    from51To52: (m, esquema) async {
      await m.addColumn(esquema.cobranza, esquema.cobranza.corregidoAt);
      await m.createTable(esquema.cobranzaCorreccionLocal);
    },
    // Solo crea el historial de movimientos del stock, vacío (lo llena el pull de lo propio y el ajuste que la
    // colportora registre): nada de lo guardado cambia ni se encola al migrar.
    from52To53: (m, esquema) async {
      await m.createTable(esquema.movimientoStock);
      await m.createIndex(esquema.movimientoStockUsuarioProductoIdx);
    },
    // Una columna que acepta nulo (backend-supabase 0226, #360 / front #862): el precio de venta exacto de los libros que
    // se eligen en un combo. Ninguna colección que ya estaba cambia (quedan sin restringir) y el pull de la colección
    // la llena. Nada se encola.
    from53To54: (m, esquema) async {
      await m.addColumn(esquema.coleccion, esquema.coleccion.precioDeLosLibrosAElegir);
    },
    // Solo crea la tabla de la beca, vacía (la llena el pull de `campania_colportor`): nada de lo guardado
    // cambia ni se encola al migrar.
    from54To55: (m, esquema) async {
      await m.createTable(esquema.becaInscripcion);
    },
  );
}
