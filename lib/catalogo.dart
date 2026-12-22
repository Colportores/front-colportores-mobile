// La declaración de §2 del contrato de sync para las tablas que hoy tiene la DB local.
//
// Es la única parte del motor que la app mantiene: una línea por tabla. El motor deduce de acá qué
// sube, qué baja y qué no sale nunca del teléfono, y `SpecRegistry` revienta al arrancar si una
// tabla de la DB quedó sin declarar: agregar una tabla con datos personales y olvidarse no puede
// ser silencioso.

import 'package:sync_engine/sync_engine.dart';

/// Las tablas de la DB local que **no** son entidades del contrato: la cola, los watermarks, los
/// metadatos y la marca de «fuera del área» del motor. No se declaran ni se sincronizan.
const tablasDelMotor = {'sync_queue', 'sync_watermark', 'sync_meta', 'sync_fuera_del_area'};

/// Lo que dice §2 para cada tabla local.
final specsDeLaApp = <SyncSpec>[
  // push: lo que escribe el colportor. `critical` sube al instante (§5.2).
  SyncSpec.push('jornada', critical: true),
  // Quién acompañó cada jornada, una fila por acompañante (HU-JOR-003, #146; backend-supabase 0176): sube
  // después de su jornada, sin `alsoPull` (un solo escritor). Origen, nota y quién la cargó los pone el
  // servidor y el push los descarta.
  SyncSpec.push('jornada_acompaniante'),
  // Bidireccionales (§2.1, I2, #181): baja toda la ciudad de su zona (sin zona, todas las de la
  // campaña), más lo que registró él. Lo que sale del área se marca en `sync_fuera_del_area`, no se
  // borra, y el pull no pisa una fila con escrituras que todavía no subieron.
  SyncSpec.push('ubicacion', alsoPull: true),
  SyncSpec.push('espacio', alsoPull: true),
  // §2 y backend 0032: sube y sobrevive a una reinstalación. Hoy la tabla local no tiene `id` ni
  // columnas de sync y nada la encola: eso es un seguimiento de #178.
  SyncSpec.push('ubicacion_par_decidido'),
  // ADR-017: el vínculo persona ↔ espacio sube con ids opacos y sin `alsoPull` (un solo escritor). La
  // persona y sus notas (abajo) no suben nunca: solo el backup E2E (HU-UBI-008, #140).
  SyncSpec.push('espacio_persona'),
  // La agenda y las visitas del colportor (BACK-HU-VIS-001, #404): suben enteras, porque sus notas
  // son filas de `nota` (ADR-017) y la fila no lleva dato personal. Sin `alsoPull`: un solo escritor.
  SyncSpec.push('agenda'),
  SyncSpec.push('visita'),
  // Lo que la colportora dejó en una entrevista sin venta («Lo que dejaste», #608; backend-supabase
  // 0160): después de la visita de la que cuelga. Sin dato del cliente ni `colportor_id` (lo fija el
  // servidor). Sin `alsoPull`: un solo escritor.
  SyncSpec.push('visita_misionero'),
  // La venta y sus ítems (HU-VEN-001, #423): suben sin dato del cliente (`espacio_persona_id` es un id
  // opaco, ADR-004). `venta.motivo_monto_manual` es la única excepción de texto libre (decisión de
  // Cristian, 23/10). Sin `alsoPull`: un solo escritor.
  SyncSpec.push('venta'),
  SyncSpec.push('venta_item'),
  // La entrega de lo vendido (HU-VEN-002, #430): una fila por producto, ya entregada o pendiente. Sube
  // con ids opacos, después de la venta que entrega; `stock_inconsistente` (backend 0118) la pone el
  // servidor y el push la descarta. Sin `alsoPull`: un solo escritor.
  SyncSpec.push('entrega'),
  // El cobro (HU-COB-001, #436): sube después de la venta que cobra, sin dato del cliente (`venta_id`
  // es un id opaco, R-CB03). Es una escritura crítica (contrato §2). `alsoPull` (decisión de Cristian,
  // 23/11, «Anul. al tel», backend-supabase#306, migración 0203): el servidor devuelve los cobros
  // propios con `anulado_at`, `motivo_anulacion` y `anulado_por`, para que el cobro que anuló la
  // coordinación desde el panel llegue anulado al teléfono (HU-COB-006, vista 30B-05). El detalle de
  // «Otro» no baja. `anulado_por` no se guarda: la tabla local no lo tiene.
  SyncSpec.push('cobranza', critical: true, alsoPull: true),
  // La devolución de una venta (HU-VEN-004, #161; backend-supabase 0108, 0136 y 0142): sube después de la
  // venta y sus ítems, que nombra, sin dato del cliente (`venta_id` y los ids de producto y de renglón son
  // opacos). El `motivo` es la única prosa que sube (decisión de Cristian, 27/10). `colportor_id` lo pone
  // el servidor y el push lo descarta. Es una escritura crítica (contrato §2). Sin `alsoPull`: un solo
  // escritor.
  SyncSpec.push('devolucion', critical: true),
  // El depósito de efectivo (HU-CTA-004, #442): sube sin dato de ninguna persona (no marca qué cobros
  // incluye, decisión «Cobro en dep.»). Solo de alta: el servidor rechaza un update o una baja con
  // `42501`; `colportor_id`, la validación y el rechazo los pone el servidor y el push los descarta.
  // `alsoPull` (decisión del 30/10, backend-supabase#231, #596): el servidor publica en el pull los
  // depósitos propios con `validado_en`, `validado_por`, `rechazado_en` y `motivo_rechazo`, y de ahí
  // salen «Depositado» (solo lo validado) y el retiro rechazado con su motivo. Es una escritura crítica,
  // como `cobranza` y `devolucion`: mueve plata y no se pierde (decisión del 30/10 sobre #593). El de
  // banco u oficina lleva el ticket, que sube antes: el depósito espera en la cola.
  SyncSpec.push('deposito', critical: true, alsoPull: true),
  // El ticket del cobro con tarjeta o del depósito (HU-COB-007, #426; backend-supabase 0113 y 0146): sube
  // sin dato del cliente y baja lo propio (`alsoPull`, filtrado por dueña) para ver el estado sin
  // conexión. `usuario_id`, `subido_en`, `estado`, `revisado_*`, `motivo_rechazo` y
  // `campania_validadora_id` los pone el servidor y el push los descarta. La foto no viaja por el
  // motor: va por el enlace firmado de `foto-ticket` y su ruta se completa en `url_cloud`, una vez.
  SyncSpec.push('ticket', alsoPull: true),
  // La cache del color de la casa (ADR-003): sube sin PII, con una fila por ubicación (su clave es
  // `ubicacion_id`, no `id`). Baja con las casas de la ciudad, con el mismo alcance (§2.1, #181).
  SyncSpec.push('house_status', pk: 'ubicacion_id', alsoPull: true),
  // La transferencia de materiales entre colportores (HU-STK-005, #512; backend-supabase 0139 y 0148): el
  // colportor la pide (alta `PENDIENTE_AUTORIZACION`, con sus líneas después del encabezado) y la cancela
  // (update de `estado` con la `sync_version` que tiene) desde el teléfono, y baja a las dos puntas con su
  // estado (`alsoPull`, «Ver transf.»), la arme quien la arme. `solicitante_id`, `fecha_solicitud`,
  // `numero`, `coordinador_id`, `monto_deuda`, `decidido_en`, `motivo_rechazo`, `baja_a_1`, `baja_a_2` y el
  // `precio_unitario` de las líneas los pone el servidor y el push los descarta. Sin dato de ninguna
  // persona más que ids opacos.
  SyncSpec.push('transferencia_stock', alsoPull: true),
  SyncSpec.push('transferencia_item', alsoPull: true),

  // El historial del stock de la colportora (HU-STK-004, #549; backend-supabase 0148): el teléfono solo inserta
  // ajustes (`AJUSTE_ENTRADA` o `AJUSTE_SALIDA` con un motivo de la lista, decisión de Cristian, 28/10, «Ajuste
  // stock»; un ajuste no se edita ni se borra, se corrige con otro) y baja, con `alsoPull`, todos los movimientos
  // propios para mostrar de dónde sale cada cantidad. `usuario_id`, `fecha` y los ids de origen los pone el
  // servidor y el push los descarta. Sin dato de ninguna persona.
  SyncSpec.push('movimiento_stock', alsoPull: true),

  // push con pull de lo propio (contrato §2, backend-supabase 0124): el pedido a la casa editora que la
  // colportora arma sin conexión (HU-STK-009, #387, todavía sin pantalla). Hoy solo baja: de ahí el
  // teléfono reparte lo pagado entre los pedidos con saldo (#671). El pedido sube antes que sus líneas
  // (el orden de los specs es el del lote, §3: va antes que los `pull`).
  SyncSpec.push('pedido_casa_editora', alsoPull: true),
  //
  // Una línea sube su primera recepción (`cantidad_recibida`) y, aparte, lo que llegó después
  // (`cantidad_recibida_tarde`): el servidor rechaza un `update` que cambia las dos a la vez (42501, 0217). Si
  // la colportora confirma las dos sin señal, no se funden en un solo job: suben en orden, primero la
  // recepción (#835).
  SyncSpec.push(
    'pedido_item',
    alsoPull: true,
    columnasQueNoSeFunden: [
      {'cantidad_recibida'},
      {'cantidad_recibida_tarde', 'recibido_tarde_en'},
    ],
  ),

  // push con pull de lo propio (backend-supabase 0207, #313, «Avisos s/red» de Cristian, 24/11): las preferencias
  // de avisos de la persona, una fila por persona (su `id` es el de la persona). Se cambian sin señal: el cambio
  // queda en el teléfono al instante y sube con la sincronización; si hay dos teléfonos rige el último cambio del
  // motor. El servidor la mantiene igual a `usuario.notif_preferences`, que es lo que lee para mandar los avisos.
  SyncSpec.push('preferencia_de_avisos', alsoPull: true),

  // pull: el mapa de la campaña, por el canal de catálogo (§2). La app nunca las escribe.
  SyncSpec.pull('campania_ciudad'),
  SyncSpec.pull('zona'),
  SyncSpec.pull('zona_vertice'),
  // pull: de dónde salen las ciudades de la campaña del colportor sin red (#274). `ciudad` y
  // `campania` las baja cualquier autenticado (RLS de lectura abierta); `campania_colportor` baja
  // solo las inscripciones propias (backend-supabase 0014: `columna_duenio`). La app nunca las escribe.
  SyncSpec.pull('ciudad'),
  // `pais` (V1: solo Uruguay), como `ciudad`: el contrato la lista entre las entidades `pull` y el
  // servidor ya la sirve (backend-supabase 0002). Hoy ninguna pantalla la lee (P1 de #181, 12/11).
  SyncSpec.pull('pais'),
  SyncSpec.pull('campania'),
  SyncSpec.pull('campania_colportor'),

  // pull: el catálogo de ventas (HU-CAT-007, #180). `realtime` solo en lo que HU-SYNC-003 pide
  // (producto y los precios, el de la ciudad y el general): un cambio urgente llega sin esperar al
  // próximo ciclo. El combo (`coleccion`, `producto_coleccion`) cambia poco y entra en el pull
  // siguiente. El evento es un timbre: lo que entra es siempre el delta, así que cualquiera de los
  // tres baja las cinco.
  SyncSpec.pull('producto', realtime: true),
  SyncSpec.pull('coleccion'),
  SyncSpec.pull('producto_coleccion'),
  SyncSpec.pull('precio_por_ciudad', realtime: true),
  // El precio general lo publica el servidor desde backend-supabase 0144 (#205): en `sync.entidad`
  // y en la publicación `supabase_realtime`. Con `realtime`, el cambio del precio general le llega
  // a la colportora con la app abierta, igual que el de la ciudad (#525).
  SyncSpec.pull('precio_general', realtime: true),
  // Los parámetros de toda la aplicación que cambia Administración (backend-supabase 0070): hoy los
  // días del aviso de precios viejos (`dias_antiguedad_precios`, HU-CAT-006, #419). Sin filtro (el
  // valor es el mismo para todos) y sin `realtime`: cambia rara vez y entra en el ciclo siguiente.
  SyncSpec.pull('parametro_global'),

  // pull: el inventario del colportor (HU-STK-004, #545). Réplica de solo lectura: lo mueve el
  // servidor (pedido recibido, entrega, devolución, transferencia) y el pull baja solo las filas del
  // propio usuario. Sin `realtime` (ADR-012: solo catálogo y autorizaciones): baja en el ciclo. Si
  // el servidor todavía no la publica (backend-supabase 0145), el pull ignora la entidad.
  SyncSpec.pull('stock'),

  // pull: la deuda con la casa editora (HU-CTA-002, #671; backend-supabase 0179, #254). La cuenta de la
  // colportora y el historial de su deuda son réplicas de solo lectura, cada persona con las filas suyas:
  // el teléfono calcula con ellas la deuda y la variación semanal, sin consultas a cada rato (decisión de
  // Cristian, 05/11). Sin `realtime`: baja en el ciclo.
  SyncSpec.pull('cuenta_colportor'),
  SyncSpec.pull('cuenta_deuda_historial'),

  // pull: los coordinadores de las campañas de la colportora (HU-JOR-003, #146; backend-supabase 0178): de
  // ahí sale la lista de «¿Quién te acompaña?», que baja con la sincronización y se usa sin conexión (decisión
  // de Cristian, 05/11, «Lista s/red»). El que deja de contar llega en `out_of_area` (0200, contrato §2.1) y
  // se marca sin borrar. Sin `realtime`: baja en el ciclo.
  SyncSpec.pull('campania_coordinador'),

  // pull: los compañeros de campaña (backend-supabase 0208, #313, «Nombres camp.» de Cristian, 24/11): el nombre, el
  // apellido y la ciudad de las personas inscriptas en las mismas campañas que la colportora, nada más. Réplica de
  // solo lectura que sigue las campañas de la persona; de acá salen los nombres de «Elegir colportor» (40A·02) y de
  // la lista de colportores (40B·01). Sin `realtime`: baja en el ciclo.
  SyncSpec.pull('campania_companiero'),

  // Lo que el coordinador decidió con lo pagado de alquiler por quien se dio de baja (backend-supabase
  // 0201, #301; HU-CTA-007, #740): solo bajada, cada persona las suyas (`usuario_id`). Sin texto libre;
  // la baja lógica es una decisión deshecha. La app nunca la escribe. Sin `realtime`: baja en el ciclo.
  SyncSpec.pull('alquiler_decision'),

  // local: jamás sale del teléfono por sync (Ley 18.331). Solo el backup E2E.
  SyncSpec.local('audit_log'),
  // La marca de unión de las ubicaciones (HU-UBI-006, «Marca local» de Cristian, 28/10): la llena el pull
  // de `ubicacion` con su `unida_a_id` (`DriftLocalStore`) y nunca sube.
  SyncSpec.local('ubicacion_unida'),
  // La beca de cada inscripción propia (HU-BEC-003): la llena el pull de `campania_colportor` con las
  // claves que el servidor suma a la fila (`DriftLocalStore`) y nunca sube. Es réplica: fuera del backup.
  SyncSpec.local('beca_inscripcion'),
  // La copia local del nombre del usuario (#243): viene de Auth, no del sync.
  SyncSpec.local('sesion_usuario'),
  // El cliente del colportor y sus notas: PII (Ley 18.331), solo en el teléfono.
  SyncSpec.local('persona'),
  SyncSpec.local('nota'),
  // El historial del centro de notificaciones (HU-NOT-005): avisos de este teléfono, con la
  // dirección de la visita en el texto; nunca sube.
  SyncSpec.local('notificacion_historial'),
  // La copia comprimida de la foto de cada ticket y cómo va su subida (HU-COB-007, S41): archivos de este
  // teléfono, que el colportor puede borrar. No sube por el motor.
  SyncSpec.local('ticket_foto_local'),
  // Qué movió cada unión de duplicados hecha en el teléfono (HU-UBI-006, #679): para deshacerla si el
  // servidor rechaza su trabajo. Solo `id`; viaja en el backup con la cola de sync.
  SyncSpec.local('ubicacion_union_local'),
  // Los cambios de avisos hechos antes de que bajara la fila de `preferencia_de_avisos` («Avisos antes» de
  // Cristian, 30/11, #783): una fila por interruptor, a la espera de aplicarse cuando baje. Nunca sube; viaja en
  // el backup con la cola de sync.
  SyncSpec.local('preferencia_de_avisos_pendiente'),
  // Cómo estaba un cobro antes de corregirle el monto o el medio (HU-COB-006, vista 30 C, #587): para decir «Antes
  // decía…» y para devolverlo a como estaba si el servidor rechaza la corrección (`CB007` a `CB009`). Nunca sube;
  // viaja en el backup con la cola de sync.
  SyncSpec.local('cobranza_correccion_local'),
];

/// El registro validado contra [tablasLocales] (todas las de la DB, sin [tablasDelMotor]).
SpecRegistry registroDeLaApp(Iterable<String> tablasLocales) =>
    SpecRegistry(specsDeLaApp, allEntities: tablasLocales.toSet().difference(tablasDelMotor));

/// Las tablas en las que el motor puede escribir: las que bajan por pull y las `push`, que reciben
/// la `server_row` de un LWW y la `sync_version` que vuelve después de subir (§5.4). Nunca una
/// `local`.
final entidadesQueEscribeElMotor = {
  for (final s in specsDeLaApp)
    if (s.policy != SyncPolicy.local) s.entity,
};

/// Las tablas que entran al backup E2E (HU-SYNC-005): las que no se pueden volver a bajar del
/// servidor. Las `push` (lo que escribió el colportor, y puede no haber subido todavía) y las
/// `local` (personas, notas, historial: solo viven en el teléfono), más la cola de sync, porque los
/// jobs encolados al momento del backup tienen que volver a existir (contrato §7, fase 1). Las
/// réplicas de solo lectura (`pull`) las reconstruye el pull, igual que `beca_inscripcion` (la llena el
/// pull de `campania_colportor`), y `sesion_usuario` es de la sesión de este teléfono.
final entidadesDelBackup = {
  for (final s in specsDeLaApp)
    if (s.policy != SyncPolicy.pull && !_localesFueraDelBackup.contains(s.entity)) s.entity,
  'sync_queue',
};

const _localesFueraDelBackup = {'sesion_usuario', 'beca_inscripcion'};
