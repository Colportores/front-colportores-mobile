/// Inventario de secretos que la app guarda en el almacén seguro del dispositivo.
///
/// El enum es cerrado a propósito: agregar un secreto obliga a declararlo acá, así el inventario
/// completo de lo que la app guarda en Keystore/Keychain se lee de un solo lugar.
///
/// El [id] es el nombre real con el que el secreto queda escrito en el dispositivo. **Cambiarlo
/// deja huérfano lo ya guardado** en los equipos que lo tienen: para la DEK eso significa una DB
/// local que ya no se abre sola (queda la recuperación con la contraseña, ADR-006).
enum ClaveSegura {
  /// DEK de la DB local: la clave aleatoria de 256 bits con la que SQLCipher cifra el archivo
  /// (ADR-006), en base64. Es la copia envuelta por el almacén del equipo —Keystore en Android,
  /// Keychain en iOS—, la que deja abrir la DB sin pedir la contraseña. La otra copia, envuelta con
  /// la contraseña, vive fuera de este almacén (`ArchivoEnvoltorioDek`).
  dekDb('db_dek'),

  /// Marca de que la DB local ya se creó y migró en este dispositivo (HU-AUTH-009).
  dbInicializada('db_initialized'),

  /// El usuario aceptó seguir con un Keystore por software (Supuesto S10, HU-AUTH-009): la
  /// elección queda registrada acá.
  consentimientoAlmacenSoftware('keystore_software_aceptado'),

  /// Último estado de cuenta que informó el backend, con el usuario (`<uuid>:<estado>`,
  /// HU-AUTH-008). No es secreto: vive acá para no sumar otro almacenamiento, y así el borrado de
  /// datos locales (HU-AUTH-010) también lo borra.
  estadoCuenta('account_state'),

  /// Sesión de Supabase Auth (JWT de acceso + refresh token) tal como la serializa
  /// `supabase_flutter` (HU-AUTH-007, `AlmacenSesionSupabase`).
  sesionAuth('auth_session'),

  /// Marca de que la sesión ya se migró desde SharedPreferences: una copia vieja que haya quedado
  /// ahí no se vuelve a migrar (p. ej. después de un logout).
  sesionMigrada('auth_session_migrated'),

  /// El instante más alto que vio la app (ISO 8601, UTC): la ventana de la sesión no se mide con
  /// un reloj que vuelve atrás (HU-AUTH-007, `RelojSesionEnAlmacen`).
  relojSesion('session_clock'),

  /// Intentos fallidos de contraseña en la confirmación final del borrado de datos locales
  /// (HU-AUTH-010, vista 19) y lo que falta de la espera, como `<fallidos>|<milisegundos o vacío>`.
  /// No es secreto: vive acá para que cerrar la app no reinicie la espera.
  intentosBorrado('wipe_attempts'),

  /// El correo de la última cuenta que estuvo adentro y nada más (decisión de Cristian, 01/10):
  /// precarga «Sesión vencida» tras un arranque en frío (HU-AUTH-007, vista 17). Se borra al
  /// cerrar sesión a propósito y al borrar los datos locales (HU-AUTH-010, vista 19).
  ultimoCorreo('last_account_email'),

  /// Por qué terminó la última sesión sin que la persona lo pidiera (venció por 30 días sin uso o
  /// la cerró el servidor) y cuándo, como `<motivo>|<fecha ISO 8601 UTC>` y nada más (decisión de
  /// Cristian, 07/10, front-colportores-mobile#302): el aviso de «Sesión vencida» vale en cada
  /// arranque sin sesión hasta que la persona entra (HU-AUTH-007, vista 17). Se borra al entrar,
  /// con el correo al cerrar sesión a propósito y al borrar los datos locales (HU-AUTH-010).
  cierreForzado('last_forced_close'),

  /// Cuándo salió el último enlace de recuperación de contraseña pedido desde este teléfono (ISO
  /// 8601, UTC) y nada más (decisión de Cristian, 02/10, front-colportores-mobile#223; seguimiento
  /// #281): la espera de 60 s de «Olvidé mi contraseña» no se reinicia al salir y volver a entrar.
  /// Es por teléfono, no por correo (no revela si un correo existe) y no es secreto: vive acá para
  /// no sumar otro almacenamiento, y así el borrado de datos locales (HU-AUTH-010) también lo
  /// borra.
  ultimoEnvioRecuperacion('last_recovery_request'),

  /// Los correos a los que el servidor rechazó el reenvío del email de verificación por límite de
  /// intentos y hasta cuándo no se les vuelve a ofrecer (HU-AUTH-002, vista 12-A06; decisión de
  /// Cristian, 30/09, front-colportores-mobile#221 y #239; seguimiento #249), y la espera de 60 s
  /// desde el último correo que salió a cada dirección (#325): un JSON
  /// `{"<correo en minúsculas>": {"bloqueo": "<vencimiento ISO 8601 UTC>", "espera": "<ídem>"}}`,
  /// cada campo opcional y solo lo vigente (se poda al leer y al guardar, y la clave se borra
  /// cuando no queda nada). El candado es por dirección (otra dirección no queda bloqueada) y
  /// sobrevive a reiniciar la app. No es secreto de la sesión: vive acá, junto a `ultimoCorreo`,
  /// para no sumar otro almacenamiento; se borra con el borrado de datos locales (HU-AUTH-010) y
  /// con «Cerrar sesión» a propósito.
  bloqueoReenvioVerificacion('verification_resend_locks'),

  /// La zona de cada inscripción del colportor la última vez que se le avisó de su zona (HU-CAM-006,
  /// #251): un JSON `{"<id de la inscripción>": "<id de la zona>" | null}`, solo ids (UUID), sin
  /// nombres. Hace que «Te asignaron la zona…» y «Ya no tenés zona…» se avisen una sola vez. No es
  /// secreto: vive acá, junto a `ultimoCorreo`, para no sumar otro almacenamiento, y así el borrado
  /// de datos locales (HU-AUTH-010) también lo borra.
  zonasAvisadas('zones_notified'),

  /// Las cuentas que escondieron el aviso «Estos datos solo viven en tu celular…» con «No volver a
  /// mostrar» (decisión de Cristian, 23/10, «Aviso privado», front-colportores-mobile#445 y #447): un
  /// JSON con la lista de ids (UUID) de usuario, nada más. Es por cuenta y vale para los dos lugares
  /// donde sale (el alta de persona y las notas); se vuelve a encender desde Configuración, «Mostrar
  /// el aviso de privacidad». No es secreto: vive acá, junto a `zonasAvisadas`, para no sumar otro
  /// almacenamiento, y el borrado de datos locales (HU-AUTH-010) también lo borra: sin datos del
  /// teléfono, el aviso vuelve a verse.
  avisoPrivacidadOculto('privacy_notice_hidden'),

  /// El id de esta instalación (UUID v7) que viaja en el sobre de cada push y pull del motor de
  /// sync (contrato-sync-engine §5.3, #178): separa dos teléfonos del mismo colportor en la
  /// telemetría de `sync.log`. No es secreto ni dato personal; vive acá para no sumar otro
  /// almacenamiento, y el borrado de datos locales (HU-AUTH-010) estrena uno nuevo.
  idInstalacion('device_id'),

  /// Qué pasó con el pedido del permiso de notificaciones en este teléfono (HU-NOT-001, vista 24):
  /// `ahora_no` (tocó «Ahora no», el sistema todavía no le preguntó) o `sistema` (se le mostró el
  /// diálogo del sistema; con las notificaciones apagadas después de eso, desde la app ya no se
  /// pueden activar). Sin la clave, nunca se le pidió: el primer ingreso muestra el pedido, y no se
  /// vuelve a mostrar. No es secreto: vive acá, junto a `ultimoCorreo`, para no sumar otro
  /// almacenamiento, y así el borrado de datos locales (HU-AUTH-010) también lo borra.
  permisoNotificaciones('notifications_permission'),

  /// Marca de que la persona cerró con la ✕ el aviso «Las notificaciones están apagadas» de Hoy (24A·03):
  /// no vuelve a salir en esta instalación. No es secreto; se borra con el borrado de datos locales.
  avisoNotificacionesCerrado('notifications_banner_closed'),

  /// «Recordatorios de agenda» (HU-NOT-004, vista 24 grupo B): `0` si los apagó; sin la clave (o con
  /// cualquier otro valor) están prendidos. En el S8 las preferencias no suben al servidor. No es
  /// secreto ni dato personal; se conserva al recuperar los datos y se borra con el borrado de datos
  /// locales.
  recordatoriosActivados('reminders_enabled'),

  /// «Anticipación» de los recordatorios, en minutos (de 5 a 120; sin la clave, 30). Mismo trato que
  /// [recordatoriosActivados].
  anticipacionRecordatorios('reminders_lead_minutes'),

  /// Hasta qué instante el historial de avisos (HU-NOT-005) ya revisó los recordatorios de las
  /// visitas que sonaron: milisegundos desde la época, en UTC. Es lo que impide que «Borrar todas»
  /// se deshaga solo (una visita agendada sigue pendiente después de que su aviso sonó) y que una
  /// agenda que llega de la nube pase por un aviso que este teléfono nunca mostró. Sin la clave, la
  /// primera revisión solo la fija. No es secreto ni dato personal; se conserva al recuperar los
  /// datos (la tabla del historial también se conserva) y se borra con el borrado de datos locales.
  ultimaConciliacionRecordatorios('reminders_reconciled_at'),

  /// La entrevista que cada colportora tiene en curso (vista 39, R·05; decisión de Cristian, 23/10,
  /// front-colportores-mobile#450): un JSON `{"<id del colportor>": {...}}` con **solo ids** y la
  /// hora de inicio (ISO 8601, UTC), sin nombres ni direcciones. Hace que la entrevista siga en
  /// curso al salir de la hoja o cerrar la app y que la hora de inicio no se pierda. Vive acá, junto a
  /// `zonasAvisadas`, para no sumar otro almacenamiento ni una migración de la DB; se conserva al
  /// reconstruir el almacén (la DB sigue) y se borra con el borrado de datos locales (HU-AUTH-010),
  /// que se lleva los espacios a los que apunta.
  entrevistaEnCurso('interview_in_progress'),

  /// Qué cuenta de Google autorizó el respaldo en Drive de cada usuario de este teléfono y en qué
  /// estado está (HU-SYNC-004, vista 16 «Cuenta Drive»): un JSON que por cada id de usuario de la app
  /// guarda `email` (el correo de Google), `id` (el id de la cuenta de Google) y `estado`
  /// (`conectada`, `revocada` o `sin_espacio`). **No guarda ningún token**: `google_sign_in` 7 no entrega el refresh token y
  /// el de acceso (una hora) se pide en silencio cada vez que hace falta. Sin la entrada de un
  /// usuario, su Drive no está conectado: otra persona que use el teléfono no hereda el respaldo
  /// de esta. No es secreto: vive acá, junto a `zonasAvisadas`, para no sumar otro almacenamiento;
  /// se conserva al reconstruir el almacén (la DB sigue y su respaldo también) y se borra con el
  /// borrado de datos locales (HU-AUTH-010).
  respaldoDrive('drive_backup_account'),

  /// Para qué usuario ya se resolvió el asistente de recuperación del primer arranque (HU-SYNC-006,
  /// vista 34): el valor es el id (UUID) del usuario de la app, nada más. Con él, el asistente no
  /// vuelve a ofrecerse en este teléfono a quien ya recuperó sus datos o eligió «Empezar sin
  /// recuperar»; con otro usuario (o sin la clave) se ofrece de nuevo. No es secreto: vive acá, junto a
  /// `respaldoDrive`, para no sumar otro almacenamiento; se conserva al reconstruir el almacén (la DB
  /// sigue) y se borra con el borrado de datos locales (HU-AUTH-010): un teléfono sin datos vuelve a
  /// ofrecer recuperarlos.
  recuperacionResuelta('recovery_resolved'),

  /// Si el colportor activó el modo ahorro de datos (HU-SYNC-008, vista 25): `1` activo; sin la
  /// clave, apagado. Es una preferencia del teléfono, no un secreto: vive acá, junto a
  /// `ultimoCorreo`, para no sumar otro almacenamiento, y el borrado de datos locales
  /// (HU-AUTH-010) también la borra.
  modoAhorroDatos('data_saver_mode'),

  /// «Eliminar mi cuenta» (HU-AUTH-013, seguimiento #806): el servidor ya confirmó la baja y el teléfono
  /// todavía no terminó de borrarse. El valor es `drive=1` si la persona pidió borrar también el
  /// backup en Drive y `drive=0` si no; cualquier otro valor cuenta como «baja confirmada, sin
  /// Drive». Con la marca puesta, al abrir la app la persona ve directamente «Terminar el borrado»,
  /// que no pide conexión ni sesión: la cuenta ya no entra y sin esto el teléfono quedaba sin salida.
  /// No es secreto ni dato personal. La escribe el caso de uso entre la baja y el borrado y la
  /// borra el mismo caso de uso **al final**, con la sesión ya cerrada: por eso no la lleva el
  /// borrado de datos (si se cortara en el medio, se perdería la promesa de terminar). Se conserva
  /// al reconstruir el almacén.
  borradoPorTerminar('deletion_wipe_pending'),

  /// La revocación del JWT que un «Cerrar sesión» sin conexión dejó pendiente (HU-AUTH-006, «Logout
  /// sin conexión»; seguimiento #854): un JSON `{"usuario_id": …, "access_token": …}` y nada más. Se
  /// escribe al cerrar la sesión sin señal y se borra cuando el servidor atiende la revocación (o la
  /// rechaza): con ella guardada, la revocación sale sola cuando vuelve la conexión, al arrancar la
  /// app o al iniciar sesión, aunque la app se haya cerrado entre medio. Es secreto (un token): vive
  /// en el almacén seguro. Se conserva al reconstruir el almacén y **no** la lleva el borrado de datos
  /// locales: borrarla dejaría viva en el servidor una sesión que la persona ya cerró.
  revocacionPendiente('pending_revocation'),

  /// La cuenta tiene que cambiar la contraseña temporal antes de usar la app (#861): el `usuario_id`
  /// de la cuenta y nada más. Se escribe cuando el servidor dice `usuario.debe_cambiar_contrasena =
  /// true` y se borra cuando la contraseña cambió (o el servidor dice que ya no hace falta). Con ella
  /// guardada, cerrar y reabrir la app sin conexión vuelve a mostrar «Cambiá tu contraseña». No es
  /// secreto. Se conserva al reconstruir el almacén y la lleva el borrado de datos (el servidor la
  /// vuelve a decir en el próximo ingreso).
  cambioDeContrasenaPendiente('password_change_pending');

  const ClaveSegura(this.id);

  /// Nombre con el que el secreto se escribe en el almacén del dispositivo.
  final String id;
}

/// Almacén seguro del dispositivo: Android Keystore / iOS Keychain (§8.2.1).
///
/// Es el **único** lugar donde la app guarda material secreto en el equipo, y todo lo que guarda
/// está inventariado en [ClaveSegura]: la DEK de la DB local, la marca de inicialización, el
/// consentimiento de S10 y la sesión de auth (el JWT y el refresh token, HU-AUTH-007).
///
/// Puerto en Dart puro; la implementación que conoce el plugin es `AlmacenSeguroKeystore` y la de
/// tests es `AlmacenSeguroEnMemoria`. Igual que los data sources de auth, **el almacén lanza
/// excepciones** ([AlmacenSeguroException]) y es su consumidor quien las traduce a `Failure`.
abstract interface class AlmacenSeguro {
  /// Valor guardado para [clave], o `null` si nunca se escribió.
  Future<String?> leer(ClaveSegura clave);

  /// Guarda [valor] para [clave], reemplazando lo que hubiera.
  Future<void> escribir(ClaveSegura clave, String valor);

  /// Borra [clave]. Si no existía, no hace nada.
  Future<void> borrar(ClaveSegura clave);

  /// Borra **todo** lo que este almacén custodia para la app —cada [ClaveSegura], no solo la DEK:
  /// también la marca de inicialización y, cuando esté, la sesión de auth—. Lo usan el derecho al
  /// borrado (HU-AUTH-010) y la recuperación guiada de ADR-006, que limpia el almacén antes de
  /// reescribirlo. Para borrar un solo secreto está [borrar].
  Future<void> borrarTodo();
}

/// Falla del almacén seguro del dispositivo: Keystore/Keychain ausente, bloqueado o roto.
///
/// Con `resetOnError: false` (ADR-006) el plugin ya no borra nada por su cuenta: la falla llega
/// hasta acá y es la app la que decide qué hacer (recuperar con la contraseña, o preguntar antes
/// de empezar de nuevo).
///
/// [toString] nunca incluye el valor guardado: solo la operación y el nombre de la clave.
final class AlmacenSeguroException implements Exception {
  const AlmacenSeguroException({required this.operacion, this.clave, this.causa});

  /// Operación que falló: `leer`, `escribir`, `borrar` o `borrarTodo`.
  final String operacion;

  /// Clave involucrada, o `null` en las operaciones que no apuntan a una sola.
  final ClaveSegura? clave;

  /// Error original de la plataforma. Va a logs, nunca al usuario.
  final Object? causa;

  @override
  String toString() {
    final sufijo = clave == null ? '' : ', ${clave!.name}';
    return 'AlmacenSeguroException($operacion$sufijo)';
  }
}
