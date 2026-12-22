import 'package:equatable/equatable.dart';

/// Resultado negativo de un caso de uso.
///
/// El dominio **nunca lanza excepciones** (convenciones §4.3): devuelve `Either<Failure, T>`.
/// Al ser `sealed`, un `switch` sobre un [Failure] es exhaustivo — la UI está obligada a
/// contemplar cada caso.
///
/// Ningún `Failure` transporta PII: [mensaje] es texto para el usuario y [codigo] un identificador
/// estable para logs y telemetría.
sealed class Failure extends Equatable {
  const Failure({required this.mensaje, required this.codigo});

  /// Texto apto para mostrar al usuario final.
  final String mensaje;

  /// Código estable (`MODULO_MOTIVO`) para logs. Nunca contiene datos personales.
  final String codigo;

  @override
  List<Object?> get props => [mensaje, codigo];

  @override
  String toString() => '$runtimeType($codigo)';
}

/// Datos de entrada inválidos, con el detalle por campo para que el formulario lo muestre.
final class FailureValidacion extends Failure {
  const FailureValidacion({required this.campos, super.mensaje = 'Revisá los datos ingresados'})
    : super(codigo: 'VALIDACION');

  /// `nombreDelCampo → mensaje`.
  final Map<String, String> campos;

  @override
  List<Object?> get props => [...super.props, campos];
}

/// Email o contraseña incorrectos. No distingue cuál, a propósito.
final class FailureCredencialesInvalidas extends Failure {
  const FailureCredencialesInvalidas()
    : super(mensaje: 'Email o contraseña incorrectos', codigo: 'AUTH_CREDENCIALES');
}

/// Ya existe una cuenta con ese correo (HU-AUTH-001, "Error - email ya registrado"). Solo lo usa
/// el registro (nunca el login): el mensaje literal del criterio de aceptación es seguro acá.
final class FailureEmailYaRegistrado extends Failure {
  const FailureEmailYaRegistrado()
    : super(
        mensaje:
            'Ya existe una cuenta con ese email. ¿Querés iniciar sesión o recuperar tu '
            'contraseña?',
        codigo: 'AUTH_EMAIL_DUPLICADO',
      );
}

/// Pasaron 30 días sin actividad de red y la sesión venció (HU-AUTH-007, "Expiración por
/// inactividad"). Los datos locales siguen intactos: se abren al volver a entrar.
final class FailureSesionExpiradaPorInactividad extends Failure {
  const FailureSesionExpiradaPorInactividad()
    : super(
        mensaje: 'Tu sesión expiró por inactividad. Iniciá sesión nuevamente.',
        codigo: 'AUTH_SESION_INACTIVA',
      );
}

/// La sesión venció por inactividad y no hay conexión para renovarla (HU-AUTH-003, «Edge - JWT
/// expirado y sin conexión»; artboard 17-A02 de la vista 17). [mensaje] es el literal de la HU. No
/// es un error de un campo: es lo que le pasa a la sesión mientras no haya señal, así que el login
/// lo muestra arriba, como aviso, y no debajo del formulario. Los datos locales siguen intactos.
final class FailureSesionVencidaSinConexion extends Failure {
  const FailureSesionVencidaSinConexion()
    : super(
        mensaje: 'Tu sesión expiró. Necesitás conexión para renovarla.',
        codigo: 'AUTH_SESION_VENCIDA_SIN_CONEXION',
      );
}

/// El servidor ya no acepta la sesión: se revocó (cambio de contraseña, cierre en todos los
/// equipos) o venció de su lado (HU-AUTH-007, "Edge - backend revocó la sesión"). La HU no fija el
/// texto: es la propuesta de la vista 17 (17-A03); los datos locales siguen intactos.
final class FailureSesionRevocada extends Failure {
  const FailureSesionRevocada()
    : super(
        mensaje:
            'Tu sesión se cerró porque se cerró sesión en todos tus teléfonos o se cambió la '
            'contraseña. Entrá de nuevo.',
        codigo: 'AUTH_SESION_REVOCADA',
      );
}

/// Se cerró la sesión en este teléfono pero no había conexión para revocarla en el servidor
/// (HU-AUTH-006, "Logout sin conexión"): la revocación queda pendiente y se reintenta sola. El
/// login lo muestra como aviso; los datos locales siguen intactos.
final class FailureCierreSesionSinConexion extends Failure {
  const FailureCierreSesionSinConexion()
    : super(
        mensaje:
            'Cerraste sesión en este teléfono. Se va a cerrar por completo cuando haya conexión.',
        codigo: 'AUTH_CIERRE_SIN_CONEXION',
      );
}

/// La revocación que había quedado pendiente de un cierre de sesión sin conexión ya se hizo en el
/// servidor (HU-AUTH-006, front-colportores-mobile#856): el aviso del login pasa de «Se va a cerrar
/// por completo cuando haya conexión» a esto, para que la persona sepa que ya está. El texto es el de
/// la decisión del orquestador del 06/12 (#856).
final class FailureCierreSesionCompletado extends Failure {
  const FailureCierreSesionCompletado()
    : super(mensaje: 'Tu sesión se cerró por completo.', codigo: 'AUTH_CIERRE_COMPLETADO');
}

/// Se borraron los datos de este teléfono pero no se pudo borrar el backup en Drive (HU-AUTH-010,
/// nota del canvas de la vista 19): el login lo muestra como aviso, para que quien salió de la
/// pantalla de falla sepa que el backup remoto sigue ahí y qué hacer.
final class FailureBackupDriveNoBorrado extends Failure {
  const FailureBackupDriveNoBorrado()
    : super(
        mensaje: 'No pudimos borrar el backup remoto; intentalo más tarde desde Drive.',
        codigo: 'AUTH_BACKUP_DRIVE_NO_BORRADO',
      );
}

/// La persona cerró o rechazó la pantalla de Google al conectar el respaldo en Drive (HU-SYNC-004,
/// vista 16, 16D·07). No es un error: la app dice que no se conectó y que puede hacerlo cuando
/// quiera.
final class FailureDriveCancelado extends Failure {
  const FailureDriveCancelado()
    : super(
        mensaje: 'No conectamos tu Drive. Podés hacerlo cuando quieras.',
        codigo: 'DRIVE_CANCELADO',
      );
}

/// Google conectó la cuenta pero la persona no dejó marcado el permiso de Drive (HU-SYNC-004): sin
/// él el respaldo no puede guardar nada, así que no se da por conectado.
final class FailureDrivePermisoIncompleto extends Failure {
  const FailureDrivePermisoIncompleto()
    : super(
        mensaje:
            'Para guardar tu respaldo necesitamos el permiso de Drive. Probá de nuevo y dejá '
            'marcado el permiso de Drive.',
        codigo: 'DRIVE_PERMISO_INCOMPLETO',
      );
}

/// No se pudo conectar el respaldo en Drive por una causa que la persona no puede arreglar sola
/// (Google falló, la app no está registrada en Google, etc.). La causa va a los logs, nunca acá
/// (HU-SYNC-004, vista 16, 16D·09).
final class FailureDriveNoConectado extends Failure {
  const FailureDriveNoConectado()
    : super(mensaje: 'No pudimos conectar tu Drive. Probá de nuevo.', codigo: 'DRIVE_NO_CONECTADO');
}

/// El enlace de recuperación de contraseña ya no sirve (HU-AUTH-005, "Error - token expirado"):
/// venció, ya se usó o se abrió en otro teléfono. Supabase no distingue vencido de usado (mismo
/// `otp_expired`), así que la app tampoco: [mensaje] no afirma «expiró» sino las dos cosas
/// (decisión de Cristian, 02/10, sobre el literal de la HU). La pantalla ofrece pedir un enlace
/// nuevo (HU-AUTH-004).
final class FailureEnlaceRecuperacionVencido extends Failure {
  const FailureEnlaceRecuperacionVencido()
    : super(
        mensaje: 'Este enlace ya no sirve: venció o ya se usó. Solicitá uno nuevo.',
        codigo: 'AUTH_ENLACE_VENCIDO',
      );
}

/// El login fue rechazado porque la cuenta todavía no confirmó su correo (HU-AUTH-002, Supabase
/// `email_not_confirmed`). [mensaje] es el texto que ya veía el login. Además del login, la usa el
/// login en silencio que decide qué pasó con un enlace de verificación `otp_expired`: si la cuenta
/// sigue sin confirmar, el enlace de verdad expiró.
final class FailureEmailNoVerificado extends Failure {
  const FailureEmailNoVerificado()
    : super(
        mensaje: 'Tenés que verificar tu correo antes de entrar. Revisá tu bandeja.',
        codigo: 'AUTH_EMAIL_NO_VERIFICADO',
      );
}

/// El colportor ya tiene una jornada en curso (HU-JOR-001: "solo una jornada activa a la vez").
/// [mensaje] es el texto literal del criterio de aceptación "Bloqueo - jornada ya activa".
final class FailureJornadaActiva extends Failure {
  const FailureJornadaActiva()
    : super(
        mensaje: 'Tenés una jornada en curso. Cerrala antes de iniciar otra.',
        codigo: 'JOR_JORNADA_ACTIVA',
      );
}

/// El colportor quiso finalizar una jornada, pero no tiene ninguna en curso (HU-JOR-002): ya la
/// cerró —dos toques seguidos en "Finalizar jornada"— o nunca la inició.
final class FailureSinJornadaActiva extends Failure {
  const FailureSinJornadaActiva()
    : super(mensaje: 'No tenés una jornada en curso para finalizar.', codigo: 'JOR_SIN_JORNADA');
}

/// La hora elegida a mano para una jornada cae fuera del rango permitido (HU-JOR-001: "editable
/// hasta 30 minutos hacia atrás", decisión de Cristian del 23/09 en #70). [mensaje] trae el rango
/// explícito en hora local ("La hora tiene que estar entre las 14:05 y las 14:35."), para que el
/// colportor sepa qué elegir: la hora nunca se ajusta en silencio.
final class FailureHoraFueraDeRango extends Failure {
  FailureHoraFueraDeRango({required this.desde, required this.hasta})
    : super(
        mensaje:
            'La hora tiene que estar entre las ${_horaLocal(desde)} y las ${_horaLocal(hasta)}.',
        codigo: 'JOR_HORA_FUERA_DE_RANGO',
      );

  /// Primer instante válido (incluido).
  final DateTime desde;

  /// Último instante válido (incluido).
  final DateTime hasta;

  @override
  List<Object?> get props => [...super.props, desde, hasta];
}

/// `HH:MM` en la zona del dispositivo: la hora que el colportor ve en su reloj.
String _horaLocal(DateTime instante) {
  final local = instante.toLocal();
  String dosDigitos(int n) => n.toString().padLeft(2, '0');
  return '${dosDigitos(local.hour)}:${dosDigitos(local.minute)}';
}

/// La jornada en curso empezó un día anterior (HU-JOR-002, "Jornada que quedó abierta"): no se
/// cierra con la hora de hoy, porque eso inventaría un `fin` y sumaría horas que no se trabajaron.
/// Se cierra con la corrección de la HU —"¿A qué hora terminaste?", hasta 12 h después del inicio
/// (y sin pasar del inicio de la jornada siguiente), aunque el fin caiga al día siguiente—, que es
/// otra pantalla. [mensaje] es el texto del canvas 21A·08: nombra el día entero y la hora de
/// inicio en la zona del dispositivo, sin atar el fin al día del inicio ("Tu jornada del martes 22
/// empezó a las 23:30 y quedó abierta. Cerrala para empezar la de hoy.", decisión del 08/10 en
/// #326).
final class FailureJornadaDeDiaAnterior extends Failure {
  FailureJornadaDeDiaAnterior({required this.inicio, this.inicioSiguiente})
    : super(
        mensaje:
            'Tu jornada del ${_dia(inicio)} empezó a las ${_horaLocal(inicio)} y quedó abierta. '
            'Cerrala para empezar la de hoy.',
        codigo: 'JOR_JORNADA_DIA_ANTERIOR',
      );

  /// Inicio de la jornada que quedó abierta.
  final DateTime inicio;

  /// Inicio de la jornada siguiente del mismo colportor, si hay una: el fin de la que quedó abierta
  /// no puede pasarlo. La pantalla lo usa para ofrecer el mismo rango que valida el caso de uso.
  final DateTime? inicioSiguiente;

  @override
  List<Object?> get props => [...super.props, inicio, inicioSiguiente];

  static const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

  /// `lunes 21`, en la zona del dispositivo.
  static String _dia(DateTime instante) {
    final local = instante.toLocal();
    return '${_dias[local.weekday - 1]} ${local.day}';
  }
}

/// No se pudo armar el resumen de lo guardado en el teléfono por una falla inesperada. Se puede
/// reintentar; nada se borró.
final class FailureDatosLocalesIlegibles extends Failure {
  const FailureDatosLocalesIlegibles()
    : super(
        mensaje:
            'No pudimos revisar los datos de este teléfono. No se borró nada: reintentá en un '
            'momento.',
        codigo: 'DATOS_LOCALES_ILEGIBLES',
      );
}

/// No hay red o el servidor no respondió. La operación puede reintentarse.
final class FailureSinConexion extends Failure {
  const FailureSinConexion()
    : super(mensaje: 'Sin conexión. Reintentá cuando tengas señal', codigo: 'NET_SIN_CONEXION');
}

/// El servidor respondió con error (5xx, contrato roto, etc.). [mensaje] se puede reemplazar
/// cuando el origen sabe qué decirle al usuario (p. ej. "confirmá tu email"), igual que en
/// [FailureValidacion]; el código no cambia.
final class FailureServidor extends Failure {
  const FailureServidor({this.status, super.mensaje = 'El servidor no pudo procesar la solicitud'})
    : super(codigo: 'NET_SERVIDOR');

  final int? status;

  @override
  List<Object?> get props => [...super.props, status];
}

/// Cualquier cosa no prevista. [causa] va solo a logs, nunca al usuario.
final class FailureInesperado extends Failure {
  const FailureInesperado({this.causa})
    : super(mensaje: 'Ocurrió un error inesperado', codigo: 'INESPERADO');

  final Object? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// El almacén seguro del dispositivo (Keystore/Keychain) falló, o lo que guarda no se puede
/// interpretar (HU-AUTH-009). El mensaje es el de la HU con el cambio que decidió Cristian el 25/09
/// (#26): en Android reinstalar borra la DB, así que dice "consultá a soporte antes de reinstalar".
final class FailureAlmacenSeguro extends Failure {
  const FailureAlmacenSeguro()
    : super(
        mensaje:
            'No pudimos preparar el almacenamiento seguro. Consultá a soporte antes de '
            'reinstalar la app.',
        codigo: 'DB_ALMACEN_SEGURO',
      );
}

/// No hay espacio en disco para crear la DB local (HU-AUTH-009). El mensaje es el que fija la HU.
final class FailureSinEspacio extends Failure {
  const FailureSinEspacio()
    : super(mensaje: 'No hay espacio suficiente para preparar el app', codigo: 'DB_SIN_ESPACIO');
}

/// La DEK que guarda el almacén seguro no abre la DB local que hay en el dispositivo: el archivo o
/// el almacén se corrompieron (ADR-006). **No se borra nada**: los datos siguen en el archivo.
final class FailureClaveDbIncorrecta extends Failure {
  const FailureClaveDbIncorrecta()
    : super(
        mensaje:
            'No pudimos abrir los datos guardados en este teléfono. No se borró nada: consultá a '
            'soporte antes de reinstalar la app.',
        codigo: 'DB_CLAVE_INCORRECTA',
      );
}

/// El equipo no tiene bloqueo de pantalla (PIN, patrón, contraseña ni biometría), y sin él no se
/// inicializa la DB local (ADR-006, HU-AUTH-009). [mensaje] explica por qué y cómo configurarlo.
final class FailureSinBloqueoPantalla extends Failure {
  const FailureSinBloqueoPantalla()
    : super(
        mensaje:
            'Para proteger los datos de tus clientes, tu teléfono necesita un bloqueo de pantalla. '
            'Configurá un PIN, un patrón, una contraseña o tu huella en los ajustes de seguridad '
            'del teléfono y volvé a intentar.',
        codigo: 'DB_SIN_BLOQUEO_PANTALLA',
      );
}

/// La app se cerró a mitad de la primera preparación de la DB local (HU-AUTH-009, vista 13 A09).
///
/// Lo parcial nunca se usó (la marca de "inicializada" va última), así que empezar de nuevo no
/// pierde nada: la UI lo avisa y ofrece "Empezar de nuevo", sin pedir el login otra vez.
/// [pasoCortado] es el índice (0 a 2) del paso de la lista en el que se cortó.
final class FailurePreparacionInterrumpida extends Failure {
  const FailurePreparacionInterrumpida({this.pasoCortado = 1})
    : super(
        mensaje:
            'La app se cerró antes de terminar. Volvemos a empezar desde el paso 1 para que todo '
            'quede bien.',
        codigo: 'DB_PREPARACION_INTERRUMPIDA',
      );

  final int pasoCortado;

  @override
  List<Object?> get props => [...super.props, pasoCortado];
}

/// El Keystore del equipo es por software (Supuesto S10, HU-AUTH-009): hace falta el consentimiento
/// explícito del usuario para seguir. No es un error: la UI muestra la advertencia (el [mensaje] es
/// el texto literal de la HU) con "Entiendo el riesgo y quiero continuar" y "Cancelar".
final class FailureAlmacenPocoSeguro extends Failure {
  const FailureAlmacenPocoSeguro()
    : super(
        mensaje:
            'Tu dispositivo tiene almacenamiento menos seguro. Los datos siguen cifrados pero el '
            'nivel de protección es menor.',
        codigo: 'DB_ALMACEN_SOFTWARE',
      );
}

/// La DB local es de una versión más nueva de la app (HU-AUTH-009): no se migra ni se borra. La UI
/// muestra una pantalla bloqueante con el botón **Actualizar** y no ofrece empezar de nuevo.
final class FailureEsquemaPosterior extends Failure {
  const FailureEsquemaPosterior()
    : super(
        mensaje:
            'Tus datos son de una versión más nueva de la app. Actualizala para seguir usando tus '
            'datos.',
        codigo: 'DB_ESQUEMA_POSTERIOR',
      );
}

/// El almacén seguro falló (o perdió la DEK) con la DB en el teléfono, y hay un envoltorio por
/// contraseña: la DEK se recupera con la contraseña (recuperación guiada de ADR-006, texto literal
/// del ADR). No se borró nada.
final class FailureAlmacenSeguroRecuperable extends Failure {
  const FailureAlmacenSeguroRecuperable()
    : super(
        mensaje: 'Tu almacenamiento seguro falló. Ingresá tu contraseña para recuperar tus datos',
        codigo: 'DB_ALMACEN_RECUPERABLE',
      );
}

/// El almacén seguro falló (o perdió la DEK) con la DB en el teléfono, y **no** hay envoltorio por
/// contraseña (se perdió, o nunca se llegó a armar). La pantalla «No pudimos abrir tus datos» no
/// muestra este [mensaje]: dice el literal de HU-AUTH-009 (`TextosPreparacionDbLocal.sinRecuperacion`)
/// y ofrece "empezar de nuevo", que avisa qué se pierde. **Nunca se borra sin ese sí.**
///
/// El [mensaje] es el de ADR-006 y queda para los demás lugares donde llega esta falla, como
/// «Borrar datos locales» con los datos abiertos: ahí «no pudimos abrir tus datos» sería falso.
final class FailureAlmacenSeguroSinRecuperacion extends Failure {
  const FailureAlmacenSeguroSinRecuperacion()
    : super(
        mensaje:
            'No pudimos preparar el almacenamiento seguro. Consultá a soporte antes de '
            'reinstalar la app.',
        codigo: 'DB_ALMACEN_SIN_RECUPERACION',
      );
}

/// En la recuperación guiada (ADR-006), la contraseña no abre la DEK envuelta de este teléfono.
/// Puede ser la contraseña vieja: el envoltorio queda con la que había al armarlo si después se
/// cambió en otro lado (ADR-006, riesgos abiertos).
final class FailurePasswordNoAbreDatos extends Failure {
  const FailurePasswordNoAbreDatos()
    : super(
        mensaje:
            'Esa contraseña no abre tus datos guardados en este teléfono. Si la cambiaste hace '
            'poco, probá con la anterior.',
        codigo: 'DB_PASSWORD_NO_ABRE',
      );
}

/// No hay con qué armar el envoltorio de la DEK (sesión restaurada, sin la contraseña del login a
/// mano): antes de crear la DB, o de dar por lista una que no lo tiene, se pide la contraseña
/// (revisión del PR #130, "ante la duda, bloquear"). Sin envoltorio, si el almacén seguro falla
/// solo queda "empezar de nuevo" (ADR-006). El texto es propio: para confirmar.
final class FailurePasswordParaProteger extends Failure {
  /// Con [porPreparacionInterrumpida] el texto explica por qué se pide la contraseña (la app se
  /// cerró en plena preparación y se empezó de nuevo con la sesión restaurada).
  const FailurePasswordParaProteger({this.porPreparacionInterrumpida = false})
    : super(
        mensaje: porPreparacionInterrumpida
            ? 'La app se cerró mientras preparaba tus datos. Para protegerlos, confirmá tu '
                  'contraseña.'
            : 'Para proteger tus datos, confirmá tu contraseña. Con ella vas a poder recuperarlos '
                  'si este teléfono pierde su clave.',
        codigo: 'DB_FALTA_PASSWORD',
      );

  /// Se pide por «Empezar de nuevo» tras una preparación interrumpida (A09).
  final bool porPreparacionInterrumpida;
}

/// La sesión se cerró (o no había) mientras se preparaba la DB local: no se abre nada sin sesión.
final class FailureSesionCerrada extends Failure {
  const FailureSesionCerrada()
    : super(
        mensaje: 'La sesión se cerró antes de terminar de preparar tus datos',
        codigo: 'AUTH_SESION_CERRADA',
      );
}

/// Por qué no hay una lectura de GPS utilizable (HU-UBI-001: "denegado, sin señal").
enum MotivoSinGps {
  /// El colportor no dio (o sacó) el permiso de ubicación.
  permisoDenegado,

  /// La ubicación del teléfono está apagada.
  servicioApagado,

  /// No llegó una posición a tiempo, o llegó `(0, 0)`, que se trata como sin GPS (caso borde de
  /// HU-UBI-001).
  sinSenal,
}

/// No hay GPS para el alta de ubicación (HU-UBI-001, "Alta sin GPS - colocación manual"): el alta
/// sigue con el marcador puesto a mano en el mapa. [motivo] le deja a la pantalla elegir el camino
/// (pedir el permiso, prender la ubicación o marcar a mano).
///
/// Texto para confirmar con Cristian: la HU no trae uno.
final class FailureGpsNoDisponible extends Failure {
  const FailureGpsNoDisponible({required this.motivo})
    : super(
        mensaje:
            'No pudimos tomar tu ubicación por GPS. Tocá "Marcar en el mapa" para ubicar el '
            'punto a mano.',
        codigo: 'UBI_SIN_GPS',
      );

  final MotivoSinGps motivo;

  @override
  List<Object?> get props => [...super.props, motivo];
}

/// El alta (o la modificación) de una ubicación llegó sin `ciudad_id`. En el servidor `ciudad_id` es
/// obligatorio y sin ciudad el push vuelve `invalid`: el caso de uso lo ataja antes de guardar.
///
/// La pantalla no lo muestra en el camino normal: la app siempre propone una ciudad de la campaña
/// del colportor (decisión de Cristian, 02/10, front-colportores-mobile#267) y «Registrar» no se
/// habilita sin ciudad. Es la red de seguridad del dominio.
final class FailureCiudadRequerida extends Failure {
  const FailureCiudadRequerida()
    : super(
        mensaje: 'Falta la ciudad de la ubicación. Elegí una de las ciudades de tu campaña.',
        codigo: 'UBI_SIN_CIUDAD',
      );
}

/// No se pudieron leer las ciudades de la campaña del colportor (vista 03, «No pudimos leer las
/// ciudades de tu campaña…»): la base local no se pudo leer, o el teléfono todavía no bajó el
/// catálogo (`CiudadesParaAltaLocal`, front-colportores-mobile#274). Es **otra
/// cosa** que una campaña sin ciudades: aquí no se sabe, y afirmar que no tiene mandaría al colportor
/// a molestar al coordinador por algo que no es de la campaña. Se puede reintentar.
///
/// La HU no trae texto: el de acá lo aceptó el orquestador en #267 (mapa §2, 02/10).
final class FailureCiudadesNoDisponibles extends Failure {
  const FailureCiudadesNoDisponibles()
    : super(
        mensaje: 'No pudimos leer las ciudades de tu campaña. Probá de nuevo.',
        codigo: 'UBI_CIUDADES_NO_DISPONIBLES',
      );
}

/// No se pudo saber en qué zona y ciudad trabaja el colportor, que es lo que «Mapas offline» necesita
/// para ofrecerle su mapa (HU-SYNC-010): la base local no se pudo leer o todavía no existe de dónde
/// leerlo (`FuenteLugarDeTrabajoSinFuente`, hasta la réplica local de front-colportores-mobile#274).
/// Es **otra cosa** que «no tenés zona asignada»: aquí no se sabe, y afirmarlo mandaría al colportor
/// a reclamar una zona que quizá tiene. Se puede reintentar.
///
/// La HU no trae texto: el de acá es de mapa §2 (texto que guía), a confirmar.
final class FailureLugarDeTrabajoNoDisponible extends Failure {
  const FailureLugarDeTrabajoNoDisponible()
    : super(
        mensaje: 'No pudimos saber en qué zona y ciudad trabajás. Probá de nuevo.',
        codigo: 'TILES_LUGAR_NO_DISPONIBLE',
      );
}

/// «Mapas offline» sabe que la colportora **todavía no tiene zona** y que su campaña tiene varias
/// ciudades: sin zona ni punto del GPS no se elige entre ellas, y adivinar una bajaría el mapa
/// equivocado (HU-SYNC-010, #619). No es una falla de lectura: reintentar no cambia nada. La pantalla
/// no ofrece «Reintentar» (se vuelve a leer sola cuando la zona llega por el sync) y deja bajar el
/// mapa de todo Uruguay.
///
/// Texto de la decisión del 04/11 en front-colportores-mobile#619 (mapa §2, estados que no se saben).
final class FailureLugarSinZonaConVariasCiudades extends Failure {
  const FailureLugarSinZonaConVariasCiudades()
    : super(
        mensaje:
            'Todavía no tenés zona y tu campaña tiene varias ciudades, así que no sabemos cuál '
            'bajar. Cuando la coordinación te asigne una zona, vas a poder bajar tu ciudad. '
            'Mientras tanto podés bajar el mapa de todo Uruguay.',
        codigo: 'TILES_LUGAR_SIN_ZONA_VARIAS_CIUDADES',
      );
}

/// «Mapas offline» sabe que la colportora tiene zonas asignadas en **más de una ciudad** (varias
/// campañas): sin el punto del GPS no se elige entre ellas, y decir que no tiene zona sería falso
/// (#619). Misma conducta que [FailureLugarSinZonaConVariasCiudades]: sin «Reintentar», con Uruguay.
///
/// El texto no viene de la decisión del 04/11 (que cubre solo el caso sin zona): es de mapa §2
/// (texto que guía), a confirmar.
final class FailureLugarZonasEnVariasCiudades extends Failure {
  const FailureLugarZonasEnVariasCiudades()
    : super(
        mensaje:
            'Tenés zonas en más de una ciudad, así que no sabemos cuál bajar. Mientras tanto '
            'podés bajar el mapa de todo Uruguay.',
        codigo: 'TILES_LUGAR_ZONAS_EN_VARIAS_CIUDADES',
      );
}

/// No se pudieron leer los precios guardados en el teléfono (vista 26, 26·10): la base local no se
/// pudo leer o el teléfono todavía no bajó el catálogo, las campañas o las ciudades
/// (`ConsultaDePreciosRepositoryImpl`, `FuenteDeCiudadesParaPreciosLocal`, y sus `…SinFuente` sin base
/// abierta; front-colportores-mobile#419 y #421). Es **otra cosa** que «no
/// hay precios»: aquí no se sabe, y decir que no hay mandaría a la colportora a cotizar de memoria.
/// Se puede reintentar.
///
/// El texto es el del canvas (26·10).
final class FailurePreciosNoDisponibles extends Failure {
  const FailurePreciosNoDisponibles()
    : super(
        mensaje: 'No pudimos leer los precios guardados en tu teléfono.',
        codigo: 'CAT_PRECIOS_NO_DISPONIBLES',
      );
}

/// No se pudo revisar lo que la ubicación tiene pendiente (visitas, ventas, cobranza) antes de ofrecer
/// «Dar de baja» (vista 09, HU-UBI-005): la base local no se pudo leer o todavía no existe de dónde
/// leerlo (`PendientesUbicacionSinFuente`, hasta los adaptadores reales de
/// front-colportores-mobile#330). Es **otra cosa** que «no tiene nada pendiente»: aquí no se sabe, y
/// ofrecer la baja a ciegas dejaría dar de baja una casa con ventas. Se puede reintentar.
///
/// La HU no trae texto: el de la hoja ("No pudimos revisar la ubicación. Probá de nuevo.") lo decidió
/// el agente de decisiones (mapa §2, 09/10, en #205).
final class FailurePendientesNoDisponibles extends Failure {
  const FailurePendientesNoDisponibles()
    : super(
        mensaje: 'No pudimos revisar la ubicación. Probá de nuevo.',
        codigo: 'UBI_PENDIENTES_NO_DISPONIBLES',
      );
}

/// HU-UBI-007, "único espacio activo con personas": no se puede dar de baja el último espacio
/// activo de un edificio o negocio si tiene personas. El mensaje es el que fija la HU.
final class FailureUltimoEspacioConPersonas extends Failure {
  const FailureUltimoEspacioConPersonas()
    : super(
        mensaje:
            'No podés borrar el último espacio activo con personas. Agregá otro o reubicá las '
            'personas primero.',
        codigo: 'ESPACIO_ULTIMO_CON_PERSONAS',
      );
}

/// Se quiso pasar un `EDIFICIO` o un `NEGOCIO` a `CASA` teniendo **dos o
/// más** espacios activos (HU-UBI-004, "Cambio de tipo bloqueado", Supuesto S17 con la decisión de
/// Cristian del 07/10: con un solo espacio el cambio se permite y el depto pasa a ser el de la casa
/// o el del negocio). Texto literal del criterio de aceptación.
final class FailureUbicacionConEspacios extends Failure {
  const FailureUbicacionConEspacios({required this.cantidadEspacios})
    : assert(cantidadEspacios > 1, 'el bloqueo es de dos o más espacios'),
      super(
        mensaje: 'Esta ubicación tiene $cantidadEspacios espacios. Borralos o reubicalos primero.',
        codigo: 'UBI_CON_ESPACIOS',
      );

  /// Cuántos espacios activos tiene: siempre 2 o más (el mensaje es solo plural).
  final int cantidadEspacios;

  @override
  List<Object?> get props => [...super.props, cantidadEspacios];
}

/// La ubicación que se quiso modificar no está en el teléfono.
final class FailureUbicacionInexistente extends Failure {
  const FailureUbicacionInexistente()
    : super(
        mensaje: 'No encontramos esta ubicación en tu teléfono. Volvé a la lista y probá de nuevo.',
        codigo: 'UBI_INEXISTENTE',
      );
}

/// La ubicación cambió (una edición, o el sync entrante) entre que se leyó para modificarla y que
/// se guardó: se descarta el guardado para no pisar el cambio (HU-UBI-004, "edición concurrente
/// con sync entrante"). La pantalla la vuelve a leer y el colportor reintenta.
final class FailureUbicacionCambio extends Failure {
  const FailureUbicacionCambio()
    : super(
        mensaje: 'Esta ubicación cambió mientras la editabas. Abrila de nuevo y repetí el cambio.',
        codigo: 'UBI_CAMBIO_CONCURRENTE',
      );
}

/// La ubicación cambió entre que se abrió y que se quiso darla de baja (HU-UBI-005): texto propio
/// para la baja, no el de la edición ([FailureUbicacionCambio]).
final class FailureBajaCambioReciente extends Failure {
  const FailureBajaCambioReciente()
    : super(
        mensaje: 'Esta ubicación cambió recién. Abrila de nuevo y volvé a darla de baja.',
        codigo: 'UBI_BAJA_CAMBIO_RECIENTE',
      );
}

/// La ubicación cambió entre que "Ver bajas" la cargó y que se quiso reactivarla (HU-UBI-005).
final class FailureReactivacionCambioReciente extends Failure {
  const FailureReactivacionCambioReciente()
    : super(
        mensaje: 'Esta ubicación cambió recién. Abrila de nuevo y volvé a reactivarla.',
        codigo: 'UBI_REACTIVACION_CAMBIO_RECIENTE',
      );
}

/// Al marcar un duplicado, la ubicación que se conserva ya está dada de baja (HU-UBI-006): el par
/// cambió desde que se mostró.
final class FailureConservadaDeBaja extends Failure {
  const FailureConservadaDeBaja()
    : super(
        mensaje: 'La ubicación que ibas a conservar ya está dada de baja. Revisá el par de nuevo.',
        codigo: 'UBI_CONSERVADA_DE_BAJA',
      );
}

/// Al marcar un duplicado, el alta de alguna de las dos está subiendo en este momento (HU-UBI-006,
/// «Par local»): hasta que el servidor conteste no se sabe cómo se une. No se escribió nada y se
/// puede reintentar. Texto provisorio (mapa §2: texto/aviso).
final class FailureAltaSubiendo extends Failure {
  const FailureAltaSubiendo()
    : super(
        mensaje:
            'Una de las dos ubicaciones se está subiendo ahora. Esperá un momento y probá de nuevo.',
        codigo: 'UBI_ALTA_SUBIENDO',
      );
}

/// Al marcar un duplicado, se pidió conservar la que solo está en el teléfono teniendo la otra en el
/// servidor (HU-UBI-006, «Par local»): no puede subir mientras la otra esté viva. No se escribió nada;
/// el par hay que revisarlo de nuevo. Texto provisorio (mapa §2: texto/aviso).
final class FailureConservadaSoloEnTelefono extends Failure {
  const FailureConservadaSoloEnTelefono()
    : super(
        mensaje:
            'La ubicación que ibas a conservar todavía no está en el servidor. Revisá el par de nuevo.',
        codigo: 'UBI_CONSERVADA_SOLO_EN_TELEFONO',
      );
}

/// Reactivar una baja choca con la regla de dirección única (D1, HU-UBI-005 «Reactivar choca con otra
/// casa activa»): ya hay otra ubicación activa con la misma dirección a menos de 100 m y no pueden
/// quedar las dos. No se escribió nada. [existenteId] es la otra (la más cercana, si hay varias) para
/// que la pantalla ofrezca «Abrir la existente»; [direccion] es la suya, como la escribió quien la
/// cargó (la dirección de una casa no es un dato de persona, ADR-004). El texto es el literal de la
/// HU (decisión del orquestador, 09/10, front-colportores-mobile#205).
final class FailureReactivacionChocaConActiva extends Failure {
  const FailureReactivacionChocaConActiva({required this.existenteId, required this.direccion})
    : super(
        mensaje:
            'No puede haber dos ubicaciones con la misma dirección a menos de 100 m, y $direccion '
            'ya está activa. Si es la misma, seguí usando esa; si es otra puerta, abrila y '
            'agregala como espacio.',
        codigo: 'UBI_REACTIVAR_MISMA_DIRECCION',
      );

  /// La ubicación activa con la que choca.
  final String existenteId;

  /// Su dirección («Av. Italia 1240»).
  final String direccion;

  @override
  List<Object?> get props => [...super.props, existenteId, direccion];
}

/// Se quiso reactivar una baja por unión de duplicados (`duplicado_de_*`, HU-UBI-006): la unión es
/// definitiva y todo lo que colgaba de esta ubicación pasó a la otra (HU-UBI-005, «Reactivar»). No se
/// escribió nada. La Lista ni siquiera ofrece reactivarla; es la guarda de quien reactiva (también al
/// guardar desde Editar).
///
/// [conservadaId] es la ubicación a la que se unió (la `A` de `duplicado_de_A`) **si sigue activa**,
/// para que la hoja ofrezca «Abrir la existente»; `null` si ya no está activa o no se sabe. Es un
/// uuid: no lleva la dirección ni el motivo, y [toString] solo muestra el código.
///
/// El texto lo decidió el agente de decisiones el 16/10 (mapa §2: texto, front-colportores-mobile#334);
/// ni la HU ni las vistas traen uno, porque la pantalla no deja llegar acá.
final class FailureReactivacionDeUnion extends Failure {
  const FailureReactivacionDeUnion({this.conservadaId})
    : super(
        mensaje: 'Esta ubicación se unió a otra y no se puede reactivar. Seguí usando la otra.',
        codigo: 'UBI_REACTIVAR_UNION',
      );

  /// La ubicación activa a la que se unió, si la hay.
  final String? conservadaId;

  @override
  List<Object?> get props => [...super.props, conservadaId];
}

/// No hay lugar en el teléfono para el paquete de mapa que se quiere descargar (HU-SYNC-010).
/// [megabytesFaltantes] es lo que le falta al teléfono: lo que falta bajar (al reanudar descuenta
/// lo que ya está descargado) menos el espacio libre, redondeado para arriba; `null` si no se pudo
/// medir, y entonces el mensaje no lleva número. El literal («Espacio insuficiente - faltan X MB»)
/// es el de la HU más qué hacer; sin «elegí una cobertura más chica» hasta «Mapas offline» (#268).
final class FailureEspacioInsuficiente extends Failure {
  const FailureEspacioInsuficiente({this.megabytesFaltantes})
    : super(
        mensaje: megabytesFaltantes == null
            ? 'Espacio insuficiente. Liberá espacio en el teléfono y probá de nuevo.'
            : 'Espacio insuficiente - faltan $megabytesFaltantes MB. Liberá espacio en el '
                  'teléfono y probá de nuevo.',
        codigo: 'TILES_SIN_ESPACIO',
      );

  final int? megabytesFaltantes;

  @override
  List<Object?> get props => [...super.props, megabytesFaltantes];
}

/// Los mapas se descargan solo con Wi-Fi salvo que el colportor autorice datos móviles para esa
/// descarga (HU-SYNC-010, override manual), y el teléfono está con datos móviles.
final class FailureDescargaRequiereWifi extends Failure {
  const FailureDescargaRequiereWifi()
    : super(
        mensaje:
            'Los mapas se descargan solo con Wi-Fi. Conectate a una red Wi-Fi o permití usar '
            'datos móviles.',
        codigo: 'TILES_REQUIERE_WIFI',
      );
}

/// El paquete descargado no pasó la validación de checksum (HU-SYNC-010): se borró y hay que
/// descargarlo de nuevo.
final class FailurePaqueteTilesCorrupto extends Failure {
  const FailurePaqueteTilesCorrupto()
    : super(
        mensaje: 'El mapa se descargó con errores y se descartó. Volvé a descargarlo.',
        codigo: 'TILES_CHECKSUM',
      );
}

/// "Conservar ambos" sobre dos ubicaciones con la misma calle, número y ciudad a menos de 100 m
/// (`CriterioDuplicadoUbicacion.radioMismaDireccionMetros`), que la decisión D1
/// (backend-supabase#24) no admite: tiene que quedar una sola (HU-UBI-006).
///
/// Texto para confirmar con Cristian: la HU y la vista 10 no traen uno para este caso.
final class FailureDuplicadoMismaDireccion extends Failure {
  const FailureDuplicadoMismaDireccion()
    : super(
        mensaje:
            'Estas dos ubicaciones tienen la misma dirección y no pueden quedar las dos. Marcá cuál '
            'es el duplicado o corregí la dirección de una.',
        codigo: 'UBI_DUPLICADO_MISMA_DIRECCION',
      );
}

/// Se quiso mover (a otro punto u otra ciudad) una ubicación que registró otro colportor a un lugar
/// que queda fuera de las zonas asignadas a quien la mueve, o fuera de toda zona. El servidor la
/// rechaza (backend-supabase 0010, «mover una casa a otra zona: solo casas propias»), así que la
/// app lo avisa antes de guardar.
///
/// Texto para confirmar con Cristian: ni la HU ni las vistas traen uno para este caso (#231).
final class FailureUbicacionAjenaFueraDeZona extends Failure {
  const FailureUbicacionAjenaFueraDeZona()
    : super(
        mensaje:
            'Esta ubicación la registró otro colportor y solo podés moverla dentro de tu zona. '
            'Volvé a ponerla dentro de tu zona o pedile a tu coordinador que la mueva.',
        codigo: 'UBI_AJENA_FUERA_DE_ZONA',
      );
}

/// El borrado de datos locales (HU-AUTH-010) no se hizo porque, al ejecutarse, había operaciones
/// sin sincronizar (o no se pudieron contar): borrar las perdería. No se tocó nada. [pendientes] es
/// `null` si no se pudieron contar.
///
/// Es la guarda del caso de uso: la pantalla ya bloquea "Continuar" con pendientes, pero se puede
/// sumar una operación entre el resumen y la confirmación (vista 19, #228).
final class FailureBorradoConPendientes extends Failure {
  const FailureBorradoConPendientes({this.pendientes})
    : super(
        mensaje:
            'Apareció trabajo sin sincronizar y no se borró nada. Sincronizalo antes de borrar '
            'los datos de este teléfono.',
        codigo: 'AUTH_BORRADO_CON_PENDIENTES',
      );

  final int? pendientes;

  @override
  List<Object?> get props => [...super.props, pendientes];
}

/// No se pudo leer, o el valor guardado está mal formado, el contador de intentos de contraseña del
/// borrado de datos locales (vista 19). Falla cerrado: sin saber cuántos intentos van no se prueba
/// la contraseña ni se borra. Se puede reintentar; nada se borró.
final class FailureIntentosBorradoIlegibles extends Failure {
  const FailureIntentosBorradoIlegibles()
    : super(
        mensaje:
            'No pudimos revisar tus intentos anteriores, así que por seguridad no se puede '
            'confirmar el borrado ahora. No se borró nada: reintentá en un momento o, si sigue '
            'igual, cerrá y volvé a abrir la app.',
        codigo: 'AUTH_INTENTOS_BORRADO_ILEGIBLES',
      );
}

/// La contraseña de la confirmación final del borrado (HU-AUTH-010) no abre la DEK de este
/// teléfono. [intentosRestantes] cuenta los que quedan antes de la espera (vista 19, artboard 05b).
final class FailurePasswordBorradoIncorrecta extends Failure {
  const FailurePasswordBorradoIncorrecta({required this.intentosRestantes})
    : super(mensaje: 'Contraseña incorrecta.', codigo: 'AUTH_BORRADO_PASSWORD_INCORRECTA');

  final int intentosRestantes;

  @override
  List<Object?> get props => [...super.props, intentosRestantes];
}

/// Se agotaron los intentos de contraseña de la confirmación final del borrado: no se puede
/// volver a intentar hasta [hasta] (5 intentos, 5 minutos de espera; vista 19).
final class FailureBorradoBloqueado extends Failure {
  FailureBorradoBloqueado({required DateTime hasta})
    : hasta = hasta.toUtc(),
      super(
        mensaje: 'Demasiados intentos. Probá nuevamente en 5 minutos.',
        codigo: 'AUTH_BORRADO_BLOQUEADO',
      );

  final DateTime hasta;

  @override
  List<Object?> get props => [...super.props, hasta];
}

/// «Eliminar mi cuenta» (HU-AUTH-013): sin conexión no se da de baja nada ni se borra nada del
/// teléfono. Lo dice la persona antes de empezar y también si la conexión se corta a mitad.
final class FailureBajaSinConexion extends Failure {
  const FailureBajaSinConexion()
    : super(
        mensaje: 'Necesitás conexión para eliminar tu cuenta.',
        codigo: 'AUTH_BAJA_SIN_CONEXION',
      );
}

/// El servidor no confirmó la baja (no respondió, contestó con un error o un valor que la app no
/// conoce). La cuenta sigue activa, el teléfono no se tocó y la sesión sigue abierta (HU-AUTH-013,
/// «el servidor no confirma la baja»).
final class FailureBajaNoConfirmada extends Failure {
  const FailureBajaNoConfirmada()
    : super(
        mensaje:
            'No pudimos confirmar la baja de tu cuenta. No se borró nada y tu sesión sigue '
            'abierta. Probá de nuevo.',
        codigo: 'AUTH_BAJA_NO_CONFIRMADA',
      );
}

/// La sesión ya no sirve para pedir la baja (se revocó o venció del lado del servidor) y la
/// reautenticación con la contraseña tampoco la renovó. No se dio de baja nada.
final class FailureBajaSesionVencida extends Failure {
  const FailureBajaSesionVencida()
    : super(
        mensaje:
            'Tu sesión venció y no pudimos renovarla. No se borró nada. Cerrá sesión, volvé a '
            'entrar y probá de nuevo.',
        codigo: 'AUTH_BAJA_SESION_VENCIDA',
      );
}

/// El servidor rechazó la baja (`BA001`): el teléfono avisó operaciones sin subir. Nunca se pierde
/// una venta: no se dio de baja nada.
final class FailureBajaConPendientes extends Failure {
  const FailureBajaConPendientes({this.pendientes})
    : super(
        mensaje:
            'Todavía tenés operaciones sin subir. Sincronizalas antes de eliminar tu cuenta; si '
            'alguna quedó rechazada, corregila desde el estado de sincronización.',
        codigo: 'AUTH_BAJA_CON_PENDIENTES',
      );

  final int? pendientes;

  @override
  List<Object?> get props => [...super.props, pendientes];
}

/// El servidor rechazó la baja (`BA002`): la persona coordina una campaña que no terminó (decisión
/// de Cristian, 30/11, «Baja coord.»). Se la pide a la administración (HU-ADM-004).
final class FailureBajaCoordinaCampania extends Failure {
  const FailureBajaCoordinaCampania()
    : super(
        mensaje:
            'Todavía coordinás una campaña que no terminó, así que no podés eliminar tu cuenta '
            'desde la app. Pedile a la administración que la dé de baja.',
        codigo: 'AUTH_BAJA_COORDINA_CAMPANIA',
      );
}

/// El servidor rechazó la baja (`BA003`): una cuenta de administración la da de baja otro
/// administrador (HU-ADM-004).
final class FailureBajaAdministrador extends Failure {
  const FailureBajaAdministrador()
    : super(
        mensaje:
            'Una cuenta de administración no se elimina sola. Pedile a otro administrador que '
            'la dé de baja.',
        codigo: 'AUTH_BAJA_ADMINISTRADOR',
      );
}

/// "Sincronizar ahora" no pudo correr porque el motor de sync todavía no está en la app (ADR-007,
/// #178 / #182). Provisoria: se reemplaza al conectar el motor.
final class FailureSincronizacionNoDisponible extends Failure {
  const FailureSincronizacionNoDisponible()
    : super(
        mensaje:
            'Todavía no se puede sincronizar desde acá. Cuando esté disponible, vas a poder '
            'subir tus operaciones y borrar los datos.',
        codigo: 'SYNC_NO_DISPONIBLE',
      );
}

/// El número de talonario ya está en una venta del mismo colportor en el mismo año (HU-VEN-001,
/// «Talonario duplicado»; vista 27, 27A·11). El año es el de la fecha de la venta en hora de
/// Uruguay, y la regla es la misma en el teléfono y en el servidor (backend 0071).
///
/// El texto es el del canvas. El número de talonario no es un dato personal.
final class FailureTalonarioRepetido extends Failure {
  FailureTalonarioRepetido({required this.numero, required this.ventaDel})
    : super(
        mensaje:
            'Ya usaste el talonario $numero este año (venta del '
            '${ventaDel.day.toString().padLeft(2, '0')}/'
            '${ventaDel.month.toString().padLeft(2, '0')}). Revisá el número.',
        codigo: 'VENTA_TALONARIO_REPETIDO',
      );

  /// El número tal como lo escribió la colportora (sin los espacios de los bordes).
  final String numero;

  /// El día de Montevideo en que se hizo la venta que ya lo usó.
  final DateTime ventaDel;

  @override
  List<Object?> get props => [...super.props, numero, ventaDel];
}

/// La venta no se pudo guardar en el teléfono (vista 27, 27A·13). No se perdió nada de lo cargado:
/// la pantalla sigue como estaba y se puede reintentar.
///
/// El texto es el del canvas.
final class FailureVentaNoGuardada extends Failure {
  const FailureVentaNoGuardada({this.causa})
    : super(
        mensaje:
            'No pudimos guardar la venta en tu teléfono. No se perdió nada de lo que cargaste: '
            'probá de nuevo.',
        codigo: 'VENTA_NO_GUARDADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// La venta a la que se quería sumar un libro ya está cerrada (pagada y entregada, anulada o con todo
/// devuelto) o ya no está en el teléfono (HU-VEN-001, decisión de Cristian del 10/11, «Venta cerrada»):
/// no crece y no se guardó nada. El libro va en una venta nueva. Un solo texto para las tres causas,
/// que no dice cuál fue (decisión del 11/11, P2 del QA de #701).
final class FailureVentaCerrada extends Failure {
  const FailureVentaCerrada({required this.numeroTalonario})
    : super(
        mensaje:
            'La venta $numeroTalonario ya está cerrada: no se le pueden sumar libros. '
            'Registrá el libro como una venta nueva.',
        codigo: 'VENTA_CERRADA',
      );

  final String numeroTalonario;

  @override
  List<Object?> get props => [...super.props, numeroTalonario];
}

/// La entrega no se pudo guardar en el teléfono (HU-VEN-002). No se registró nada: se puede
/// reintentar. El texto adapta el de 27A·13 a la entrega: a confirmar con la pantalla (#432).
final class FailureEntregaNoGuardada extends Failure {
  const FailureEntregaNoGuardada({this.causa})
    : super(
        mensaje:
            'No pudimos guardar la entrega en tu teléfono. No se registró nada: probá de nuevo.',
        codigo: 'VENTA_ENTREGA_NO_GUARDADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudo leer lo que se entregó de una venta (HU-VEN-002): la base local no se pudo leer. Es
/// **otra cosa** que «nada entregado»: aquí no se sabe, y afirmar que no se entregó mandaría a la
/// colportora a entregar dos veces. Se puede reintentar. El texto es a confirmar (el canvas no dibuja
/// este estado).
final class FailureEntregaNoDisponible extends Failure {
  const FailureEntregaNoDisponible()
    : super(
        mensaje: 'No pudimos leer lo que entregaste en tu teléfono. Probá de nuevo.',
        codigo: 'VENTA_ENTREGA_NO_DISPONIBLE',
      );
}

/// La devolución no se pudo guardar en el teléfono (HU-VEN-004, vista 31, 31-10). No cambió nada: la
/// pantalla conserva lo elegido y se puede reintentar. El texto es el del canvas.
final class FailureDevolucionNoGuardada extends Failure {
  const FailureDevolucionNoGuardada({this.causa})
    : super(
        mensaje: 'No pudimos registrar la devolución. No cambió nada.',
        codigo: 'VENTA_DEVOLUCION_NO_GUARDADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudo leer la venta para devolverla (HU-VEN-004): la base local no se pudo leer. Es **otra
/// cosa** que «la venta no está»: acá no se sabe. Se puede reintentar. El canvas no dibuja este estado;
/// el texto es a confirmar.
final class FailureDevolucionNoDisponible extends Failure {
  const FailureDevolucionNoDisponible()
    : super(
        mensaje: 'No pudimos leer la venta guardada en tu teléfono.',
        codigo: 'VENTA_DEVOLUCION_NO_DISPONIBLE',
      );
}

/// La venta que se quiere devolver no está en el teléfono o se dio de baja (HU-VEN-004). Reintentar no
/// lo arregla. El texto es a confirmar.
final class FailureDevolucionSinVenta extends Failure {
  const FailureDevolucionSinVenta()
    : super(
        mensaje: 'Esta venta ya no está en tu teléfono. Volvé atrás y elegí otra.',
        codigo: 'VENTA_DEVOLUCION_SIN_VENTA',
      );
}

/// Pasaron más de 72 h desde la venta: la devolución la registra el coordinador (HU-VEN-004, escenario
/// «Devolución más allá de 72h»; vista 31, 31-08). La primera frase es la literal de la HU; la segunda,
/// la del canvas dicho como una guía (qué hacer).
final class FailureDevolucionFueraDePlazo extends Failure {
  const FailureDevolucionFueraDePlazo()
    : super(
        mensaje:
            'Solo el coordinador puede registrar devoluciones > 72h. Pasaron más de 72 h desde la '
            'venta: pedile a tu coordinador que la registre.',
        codigo: 'VENTA_DEVOLUCION_FUERA_DE_PLAZO',
      );
}

/// La venta ya está saldada: el cliente pagó todo lo que se queda comprando y no acepta devoluciones
/// (decisión de Cristian, 03/11, «Devol. saldo»: nunca queda plata a favor del cliente; el servidor la
/// rechaza con `23514`). La primera frase es la del servidor; la segunda dice qué hacer. Reintentar no
/// lo arregla.
final class FailureDevolucionVentaSaldada extends Failure {
  const FailureDevolucionVentaSaldada()
    : super(
        mensaje:
            'Esta venta ya está saldada: el cliente pagó todo lo que se queda comprando, así que '
            'no se puede devolver nada. Si hay un error, pedile a tu coordinador que lo revise.',
        codigo: 'VENTA_DEVOLUCION_SALDADA',
      );
}

/// Lo que se quiere devolver no se puede registrar tal cual (HU-VEN-004): no hay nada elegido o se
/// eligió más de lo que queda por devolver. La pantalla lo evita; esto es la última barrera. [causa] es
/// un código estable para el log: `sin_productos` o `de_mas`.
final class FailureDevolucionInvalida extends Failure {
  const FailureDevolucionInvalida({required this.causa})
    : super(
        mensaje: 'Revisá lo que elegiste para devolver y probá de nuevo.',
        codigo: 'VENTA_DEVOLUCION_INVALIDA',
      );

  final String causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// El cobro es mayor que lo que debe la venta (HU-COB-001, vista 28, 28·03). Se rechaza: no hay saldo
/// a favor (decisión del 23/10: sumarlo sería una función nueva). El texto es el del canvas;
/// [saldoCentavos] lo arma la pantalla con su formato de dinero.
final class FailureCobroMayorAlSaldo extends Failure {
  const FailureCobroMayorAlSaldo({required this.saldoCentavos})
    : super(
        mensaje: 'El cobro es mayor que el saldo de la venta. Ingresá hasta ese monto.',
        codigo: 'COBRO_MAYOR_AL_SALDO',
      );

  /// Lo que todavía debe la venta, en centavos.
  final int saldoCentavos;

  @override
  List<Object?> get props => [...super.props, saldoCentavos];
}

/// La fecha del cobro no es válida: antes de la venta o después de hoy (28·04).
final class FailureCobroFechaInvalida extends Failure {
  const FailureCobroFechaInvalida()
    : super(
        mensaje: 'La fecha no puede ser antes de la venta ni después de hoy.',
        codigo: 'COBRO_FECHA_INVALIDA',
      );
}

/// El monto del cobro no es un monto (vacío, cero o negativo; 28·02).
final class FailureCobroMontoInvalido extends Failure {
  const FailureCobroMontoInvalido()
    : super(mensaje: 'Ingresá el monto que te pagaron.', codigo: 'COBRO_MONTO_INVALIDO');
}

/// La venta que se cobra ya no está en el teléfono (o se dio de baja).
final class FailureCobroSinVenta extends Failure {
  const FailureCobroSinVenta()
    : super(
        mensaje: 'Esta venta ya no está en tu teléfono. Volvé atrás y elegí otra.',
        codigo: 'COBRO_SIN_VENTA',
      );
}

/// Un dato de la tarjeta o de la transferencia (marca, aprobación, referencia o banco) es más largo
/// de lo que acepta el servidor (HU-COB-002 y HU-COB-003). La pantalla no deja escribir de más, así
/// que esto no debería verse; si llega, no se registra nada.
final class FailureCobroDatoDelMedioInvalido extends Failure {
  const FailureCobroDatoDelMedioInvalido()
    : super(
        mensaje: 'Algún dato de la tarjeta o de la transferencia es demasiado largo.',
        codigo: 'COBRO_DATO_DEL_MEDIO_INVALIDO',
      );
}

/// No se pudo calcular el saldo pendiente (HU-COB-005): la base local no se pudo leer. Es **otra cosa**
/// que «no debe nada»: nadie muestra «$ 0» ni «sin saldo» ante esta falla, y los cobros y las ventas
/// siguen guardados. Se puede reintentar. El texto es para confirmar (el canvas no dibuja este caso).
final class FailureSaldoNoDisponible extends Failure {
  const FailureSaldoNoDisponible()
    : super(
        mensaje:
            'No pudimos calcular lo que te deben. Tus ventas y cobros siguen guardados: '
            'cerrá y abrí la app para volver a intentar.',
        codigo: 'COBRO_SALDO_NO_DISPONIBLE',
      );
}

/// No se pudo calcular el resumen de Mi Cuenta (HU-CTA-001, 33A·05): la base local no se pudo leer.
/// Es **otra cosa** que «no tenés nada»: nadie muestra «$ 0» ante esta falla, y los cobros y las
/// ventas siguen guardados. Se puede reintentar. El texto es el del canvas.
final class FailureCuentaNoDisponible extends Failure {
  const FailureCuentaNoDisponible()
    : super(mensaje: 'No pudimos calcular tu cuenta.', codigo: 'CUENTA_NO_DISPONIBLE');
}

/// No se pudo armar «Mi alquiler» (HU-CTA-007, vista 38C): la base local no se pudo leer. Es **otra
/// cosa** que «tu campaña no cobra alquiler»: nadie muestra eso ante esta falla. Se puede reintentar.
/// El canvas no dibuja el error de 38C; el texto sigue el de 33B·03 («para confirmar», mapa §2).
final class FailureAlquilerNoDisponible extends Failure {
  const FailureAlquilerNoDisponible()
    : super(mensaje: 'No pudimos traer tu alquiler.', codigo: 'ALQUILER_NO_DISPONIBLE');
}

/// No se pudo leer la beca del colportor (HU-BEC-003): la base local no se pudo leer. Es **otra cosa**
/// que «sin beca asignada» o «todavía no llegó»: nadie muestra eso ante esta falla. Se puede reintentar.
/// El canvas no dibuja el error de 33E; el texto sigue el de 38C («para confirmar», mapa §2).
final class FailureBecaNoDisponible extends Failure {
  const FailureBecaNoDisponible()
    : super(mensaje: 'No pudimos traer tu beca.', codigo: 'BECA_NO_DISPONIBLE');
}

/// El cobro no se pudo guardar en el teléfono (28·08). No se registró nada: se puede reintentar. El
/// texto es el del canvas.
final class FailureCobroNoGuardado extends Failure {
  const FailureCobroNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos guardar el cobro. No se registró nada: probá de nuevo.',
        codigo: 'COBRO_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// Pasaron más de 72 horas desde el cobro: ya no se puede anular (HU-COB-006, 30B-06). Vale para todos,
/// también para el coordinador (decisión de Cristian, 23/10, «Anular 72 h»).
final class FailureAnulacionFueraDePlazo extends Failure {
  const FailureAnulacionFueraDePlazo()
    : super(
        mensaje: 'Pasaron más de 72 h desde el cobro: ya no se puede anular.',
        codigo: 'COBRO_ANULACION_FUERA_DE_PLAZO',
      );
}

/// Falta el motivo de la anulación, o eligió «Otro» sin contar qué pasó (30B-02 y 30B-03). La pantalla no
/// deja llegar hasta acá; si llega, no se anula nada.
final class FailureAnulacionSinMotivo extends Failure {
  const FailureAnulacionSinMotivo()
    : super(mensaje: 'Elegí el motivo para seguir.', codigo: 'COBRO_ANULACION_SIN_MOTIVO');
}

/// El cobro que se quiere ver o anular ya no está en el teléfono (o no es de esta cuenta).
final class FailureCobroAusente extends Failure {
  const FailureCobroAusente()
    : super(
        mensaje: 'Este cobro ya no está en tu teléfono. Volvé atrás y elegí otro.',
        codigo: 'COBRO_AUSENTE',
      );
}

/// El cobro no se pudo anular en el teléfono (30B-08). No cambió nada: sigue registrado como estaba y se
/// puede reintentar. El texto es el del canvas.
final class FailureCobroNoAnulado extends Failure {
  const FailureCobroNoAnulado({this.causa})
    : super(
        mensaje: 'No pudimos anular el cobro. Sigue registrado como estaba.',
        codigo: 'COBRO_NO_ANULADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

// ---- Corregir el monto o el medio de un cobro (HU-COB-006, vista 30 C, #422 y #587) ----

/// Pasaron más de 72 horas desde el cobro: quedó fijo y ya no se puede corregir ni anular desde la app
/// (30C-11). Vale para todos, también para el coordinador (decisión de Cristian, 23/10, «Anular 72 h»).
final class FailureCorreccionFueraDePlazo extends Failure {
  const FailureCorreccionFueraDePlazo()
    : super(
        mensaje:
            'Pasaron más de 72 h desde el cobro: quedó fijo y ya no se puede corregir ni anular '
            'desde la app.',
        codigo: 'COBRO_CORRECCION_FUERA_DE_PLAZO',
      );
}

/// El coordinador ya validó el ticket del cobro: queda fijo y la colportora no lo corrige (30C-10,
/// decisión de Cristian, 27/10, «Cobro fijo»).
final class FailureCorreccionConTicketValidado extends Failure {
  const FailureCorreccionConTicketValidado()
    : super(
        mensaje:
            'Tu coordinador ya validó el ticket de este cobro: no se puede corregir. Si algo está '
            'mal, hablale.',
        codigo: 'COBRO_CORRECCION_TICKET_VALIDADO',
      );
}

/// El cobro quedó fijo: el servidor rechazó una corrección anterior (30C-09) o ya está anulado. No hay nada
/// que corregir (Cristian, 30/11: un cobro fijo no se corrige en ningún lado).
final class FailureCorreccionDeCobroFijo extends Failure {
  const FailureCorreccionDeCobroFijo()
    : super(mensaje: 'Este cobro ya quedó fijo: ya no se puede corregir.', codigo: 'COBRO_FIJO');
}

/// El monto corregido es mayor que lo que se puede cobrar en la venta: este cobro más lo que todavía debe
/// (30C-04). No hay saldo a favor (decisión del 23/10, P1 de #163).
final class FailureCorreccionMayorAlSaldo extends Failure {
  const FailureCorreccionMayorAlSaldo({required this.maximoCentavos})
    : super(
        mensaje: 'El monto es mayor que lo que se puede cobrar en la venta.',
        codigo: 'COBRO_CORRECCION_MAYOR_AL_SALDO',
      );

  /// Lo más que puede valer el cobro: este cobro más el saldo de la venta, en centavos.
  final int maximoCentavos;

  @override
  List<Object?> get props => [...super.props, maximoCentavos];
}

/// La corrección no se pudo guardar en el teléfono (30C-12). No cambió nada: el cobro sigue como estaba y
/// se puede reintentar. El texto es el del canvas.
final class FailureCobroNoCorregido extends Failure {
  const FailureCobroNoCorregido({this.causa})
    : super(
        mensaje: 'No pudimos guardar la corrección. El cobro sigue como estaba: probá de nuevo.',
        codigo: 'COBRO_NO_CORREGIDO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// El depósito no se pudo guardar en el teléfono (HU-CTA-004, 33D-05). No se registró nada: se puede
/// reintentar. El texto es el del canvas.
final class FailureDepositoNoGuardado extends Failure {
  const FailureDepositoNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos registrar el depósito. No cambió nada.',
        codigo: 'DEPOSITO_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudieron leer los depósitos (HU-CTA-004): la base local no se pudo leer. Es **otra cosa**
/// que «no depositaste nada»: nadie muestra «$ 0» ante esta falla. Se puede reintentar. El texto es
/// a confirmar con la pantalla (#443): el canvas no dibuja este caso.
final class FailureDepositoNoDisponible extends Failure {
  const FailureDepositoNoDisponible()
    : super(
        mensaje: 'No pudimos leer tus depósitos. Tus depósitos siguen guardados: probá de nuevo.',
        codigo: 'DEPOSITO_NO_DISPONIBLE',
      );
}

/// El monto del depósito no es un monto (vacío, cero, negativo o demasiado grande). El texto es a
/// confirmar con la pantalla (#443): el canvas no dibuja el campo vacío.
final class FailureDepositoMontoInvalido extends Failure {
  const FailureDepositoMontoInvalido()
    : super(mensaje: 'Ingresá el monto que depositaste.', codigo: 'DEPOSITO_MONTO_INVALIDO');
}

/// La fecha del depósito es después de hoy (el servidor lo rechaza con `23514`). El texto es a
/// confirmar con la pantalla (#443).
final class FailureDepositoFechaInvalida extends Failure {
  const FailureDepositoFechaInvalida()
    : super(
        mensaje: 'La fecha del depósito no puede ser después de hoy.',
        codigo: 'DEPOSITO_FECHA_INVALIDA',
      );
}

/// Un depósito en el banco o en la oficina se registra con el ticket (decisión «Paso ticket»; el
/// servidor lo exige con `23514`). Nada se guardó. El texto es a confirmar con la pantalla (#443).
final class FailureDepositoSinTicket extends Failure {
  const FailureDepositoSinTicket()
    : super(
        mensaje: 'Un depósito en el banco o en la oficina se registra con el ticket.',
        codigo: 'DEPOSITO_SIN_TICKET',
      );
}

/// El retiro por el coordinador no lleva ticket (no hay comprobante del banco; el servidor lo rechaza
/// con `23514`). Nada se guardó. El texto es a confirmar con la pantalla (#443).
final class FailureDepositoRetiroConTicket extends Failure {
  const FailureDepositoRetiroConTicket()
    : super(
        mensaje: 'Un retiro por el coordinador no lleva ticket.',
        codigo: 'DEPOSITO_RETIRO_CON_TICKET',
      );
}

/// El depósito del alquiler tiene que decir a qué campaña paga (decisión «Alq. campaña»; el servidor
/// lo exige con `23514`). Nada se guardó. El texto es a confirmar con la pantalla (#443).
final class FailureDepositoSinCampania extends Failure {
  const FailureDepositoSinCampania()
    : super(
        mensaje: 'Elegí la campaña a la que corresponde el alquiler.',
        codigo: 'DEPOSITO_SIN_CAMPANIA',
      );
}

/// Ese ticket ya respalda otro depósito (un ticket respalda un solo depósito; el servidor lo rechaza
/// con `23505`). Nada se guardó. El texto es a confirmar con la pantalla (#443).
final class FailureDepositoTicketYaUsado extends Failure {
  const FailureDepositoTicketYaUsado()
    : super(
        mensaje: 'Ese ticket ya está registrado en otro depósito.',
        codigo: 'DEPOSITO_TICKET_YA_USADO',
      );
}

/// Por qué no se armó o no se modificó el plan de cuotas (HU-COB-004, vista 30 A).
enum MotivoPlanDeCuotas {
  /// Menos de 2 o más de 12 cuotas (o más de las que admite la venta).
  cantidad,

  /// La primera cuota es de antes de hoy (30A-03).
  fechaPasada,

  /// Un monto vacío, mayor que el saldo, o cuotas que juntas superan el saldo (30A-02C).
  montos,

  /// La venta ya tiene cuotas por cobrar: se modifican, no se arma otro plan.
  yaArmado,

  /// La venta no tiene saldo para repartir (30A-07).
  sinSaldo,

  /// La venta no está en el teléfono (o se dio de baja).
  sinVenta,

  /// La cuota ya está cubierta, cancelada o no existe: ya no se modifica.
  cuotaCerrada,

  /// La última cuota no es lo que falta del saldo: no se escribe a mano (decisión del 03/11, #608).
  ultimaCuota,
}

/// El plan de cuotas no cumple una regla (HU-COB-004; decisiones de Cristian del 23/10, «Plan
/// cuotas» y «Reparto»). No se guardó nada. La pantalla ya no deja armar esto, así que solo se ve si
/// algo cambió entre abrirla y guardar; el texto dice qué pasó y qué hacer.
final class FailurePlanDeCuotas extends Failure {
  const FailurePlanDeCuotas(this.motivo) : super(mensaje: '', codigo: '');

  final MotivoPlanDeCuotas motivo;

  @override
  String get mensaje => _texto(motivo);

  @override
  String get codigo => 'COBRO_PLAN_${_codigo(motivo)}';

  static String _codigo(MotivoPlanDeCuotas m) => switch (m) {
    MotivoPlanDeCuotas.cantidad => 'CANTIDAD',
    MotivoPlanDeCuotas.fechaPasada => 'FECHA_PASADA',
    MotivoPlanDeCuotas.montos => 'MONTOS',
    MotivoPlanDeCuotas.yaArmado => 'YA_ARMADO',
    MotivoPlanDeCuotas.sinSaldo => 'SIN_SALDO',
    MotivoPlanDeCuotas.sinVenta => 'SIN_VENTA',
    MotivoPlanDeCuotas.cuotaCerrada => 'CUOTA_CERRADA',
    MotivoPlanDeCuotas.ultimaCuota => 'ULTIMA_CUOTA',
  };

  static String _texto(MotivoPlanDeCuotas m) => switch (m) {
    MotivoPlanDeCuotas.cantidad => 'El plan es de 2 a 12 cuotas.',
    MotivoPlanDeCuotas.fechaPasada => 'La primera cuota tiene que ser hoy o más adelante.',
    MotivoPlanDeCuotas.montos =>
      'Revisá los montos: cada cuota tiene que ser de más de \$ 0 y entre todas no pueden '
          'superar el saldo.',
    MotivoPlanDeCuotas.yaArmado =>
      'Esta venta ya tiene cuotas por cobrar. Modificalas desde la lista de cuotas.',
    MotivoPlanDeCuotas.sinSaldo => 'No hay saldo para repartir en cuotas.',
    MotivoPlanDeCuotas.sinVenta =>
      'Esta venta ya no está en tu teléfono. Volvé atrás y elegí otra.',
    MotivoPlanDeCuotas.cuotaCerrada =>
      'Una de las cuotas ya no se puede cambiar. Volvé a la lista y revisá el plan.',
    MotivoPlanDeCuotas.ultimaCuota =>
      'La última cuota es lo que falta y no se escribe a mano. Cambiá las cuotas anteriores y se '
          'calcula sola.',
  };

  @override
  List<Object?> get props => [...super.props, motivo];
}

/// El plan de cuotas no se pudo guardar en el teléfono (30A-08). No se agendó ninguna cobranza: se
/// puede reintentar. El texto es el del canvas.
final class FailurePlanNoGuardado extends Failure {
  const FailurePlanNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos crear el plan. No se agendó ninguna cobranza.',
        codigo: 'COBRO_PLAN_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// Las cuotas no se pudieron modificar (30A-09). No cambió nada: se puede reintentar. El texto es
/// para confirmar (el canvas no dibuja este caso).
final class FailureCuotasNoGuardadas extends Failure {
  const FailureCuotasNoGuardadas({this.causa})
    : super(
        mensaje: 'No pudimos guardar las cuotas. No cambió nada: probá de nuevo.',
        codigo: 'COBRO_CUOTAS_NO_GUARDADAS',
      );

  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudieron leer las cuotas de la venta (la base local no se pudo leer). Es **otra cosa** que
/// «no tiene plan». Los cobros y las ventas siguen guardados. Estado de error al leer del patrón de la
/// vista 32 (32B-07); el texto es para confirmar.
final class FailureCuotasNoDisponibles extends Failure {
  const FailureCuotasNoDisponibles()
    : super(
        mensaje: 'No pudimos leer las cuotas guardadas en tu teléfono.',
        codigo: 'COBRO_CUOTAS_NO_DISPONIBLES',
      );
}

/// El teléfono no pudo leer lo que bajó para contar la deuda con la casa editora (HU-CTA-002, 33B·03):
/// la base local no se pudo abrir o leer. Es **otra cosa** que «no debés nada»: nadie muestra «$ 0» ante
/// esta falla. Se puede reintentar. El texto es el del canvas.
final class FailureDeudaNoDisponible extends Failure {
  const FailureDeudaNoDisponible()
    : super(mensaje: 'No pudimos traer tus pedidos.', codigo: 'DEUDA_CASA_NO_DISPONIBLE');
}

// --- Tickets (HU-COB-007, #426). Los textos son a confirmar con la pantalla (#427). ---

/// El ticket no se pudo guardar en el teléfono. No se registró nada: se puede reintentar.
final class FailureTicketNoGuardado extends Failure {
  const FailureTicketNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos guardar el ticket. No cambió nada: probá de nuevo.',
        codigo: 'TICKET_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudo leer el estado de los tickets del teléfono.
final class FailureTicketNoDisponible extends Failure {
  const FailureTicketNoDisponible()
    : super(
        mensaje: 'No pudimos leer tus tickets. Cerrá y abrí la pantalla de nuevo.',
        codigo: 'TICKET_NO_DISPONIBLE',
      );
}

/// El monto del ticket es cero, negativo o demasiado grande (el servidor lo rechaza con `23514`).
final class FailureTicketMontoInvalido extends Failure {
  const FailureTicketMontoInvalido()
    : super(
        mensaje: 'Ingresá el monto del ticket, mayor que cero.',
        codigo: 'TICKET_MONTO_INVALIDO',
      );
}

/// La fecha del ticket es después de hoy (el servidor lo rechaza con `23514`).
final class FailureTicketFechaInvalida extends Failure {
  const FailureTicketFechaInvalida()
    : super(
        mensaje: 'La fecha del ticket no puede ser futura. Revisá el día.',
        codigo: 'TICKET_FECHA_INVALIDA',
      );
}

/// Al ticket de tarjeta le falta el número de autorización (el servidor lo rechaza con `23514`).
final class FailureTicketSinAutorizacion extends Failure {
  const FailureTicketSinAutorizacion()
    : super(
        mensaje: 'Ingresá el número de autorización que dice el ticket.',
        codigo: 'TICKET_SIN_AUTORIZACION',
      );
}

/// Al ticket de tarjeta le falta decir si es de crédito o de débito (el servidor lo rechaza con
/// `23514`).
final class FailureTicketSinTarjeta extends Failure {
  const FailureTicketSinTarjeta()
    : super(
        mensaje: 'Elegí si la tarjeta es de crédito o de débito.',
        codigo: 'TICKET_SIN_TARJETA',
      );
}

/// El número de autorización o la marca de la tarjeta son demasiado largos (40 caracteres como
/// mucho).
final class FailureTicketTextoLargo extends Failure {
  const FailureTicketTextoLargo()
    : super(
        mensaje: 'El número de autorización y la tarjeta tienen hasta 40 caracteres.',
        codigo: 'TICKET_TEXTO_LARGO',
      );
}

/// La foto no sirve para subirla: está vacía o pesa más de 2 MiB (el servidor no la acepta).
final class FailureTicketFotoInvalida extends Failure {
  const FailureTicketFotoInvalida()
    : super(
        mensaje: 'La foto del ticket está vacía o pesa más de 2 MB. Sacala de nuevo.',
        codigo: 'TICKET_FOTO_INVALIDA',
      );
}

/// El cobro al que se quiere ligar el ticket no existe en este teléfono o ya tiene otro ticket.
final class FailureTicketCobroInvalido extends Failure {
  const FailureTicketCobroInvalido()
    : super(
        mensaje: 'No encontramos ese cobro para ligarle el ticket.',
        codigo: 'TICKET_COBRO_INVALIDO',
      );
}

/// Se quiso borrar la copia local de una foto que todavía no subió: borrarla perdería el ticket.
final class FailureTicketCopiaSinSubir extends Failure {
  const FailureTicketCopiaSinSubir()
    : super(
        mensaje: 'Esta foto todavía no subió. Cuando haya conexión sube sola y ahí podés borrarla.',
        codigo: 'TICKET_COPIA_SIN_SUBIR',
      );
}

/// No hay ticket con ese id en el teléfono.
final class FailureTicketNoEncontrado extends Failure {
  const FailureTicketNoEncontrado()
    : super(mensaje: 'No encontramos ese ticket.', codigo: 'TICKET_NO_ENCONTRADO');
}

// --- Pedidos a la casa editora (HU-STK-009, vista 37, #387) --------------------------------------

/// El pedido no se pudo guardar en el teléfono (37A·07). No se guardó ni se encoló nada: se puede reintentar
/// con lo mismo. El canvas dice «Quedó guardado acá», pero eso solo es verdad si la falla es posterior al
/// guardado: cuando falla la escritura, lo verdadero es que no se envió nada (texto a confirmar, «mapa §2:
/// texto»).
final class FailurePedidoNoGuardado extends Failure {
  const FailurePedidoNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos enviar el pedido. No se envió nada: probá de nuevo.',
        codigo: 'PEDIDO_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// El pedido no tiene la forma que el servidor acepta (vacío, cantidad que no sirve, producto repetido o que
/// no se puede pedir). La pantalla no deja llegar hasta acá: es la red de seguridad.
final class FailurePedidoInvalido extends Failure {
  const FailurePedidoInvalido()
    : super(mensaje: 'Sumá al menos un producto para enviar el pedido.', codigo: 'PEDIDO_INVALIDO');
}

/// El pedido ya no se puede cancelar: no es de la colportora o su coordinador ya lo decidió (decisión
/// «Cancelar ped»: solo quien lo pidió, solo mientras está por autorizar).
final class FailurePedidoNoCancelable extends Failure {
  const FailurePedidoNoCancelable()
    : super(
        mensaje: 'Este pedido ya no se puede cancelar: tu coordinador ya lo decidió.',
        codigo: 'PEDIDO_NO_CANCELABLE',
      );
}

/// La cancelación no se pudo guardar en el teléfono: el pedido sigue como estaba.
final class FailurePedidoNoCancelado extends Failure {
  const FailurePedidoNoCancelado({this.causa})
    : super(
        mensaje: 'No pudimos cancelar el pedido. Sigue por autorizar: probá de nuevo.',
        codigo: 'PEDIDO_NO_CANCELADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudieron leer los pedidos (37B·06): la base local no se pudo leer. Es otra cosa que «todavía no
/// pediste nada».
final class FailurePedidosNoDisponibles extends Failure {
  const FailurePedidosNoDisponibles()
    : super(mensaje: 'No pudimos traer tus pedidos.', codigo: 'PEDIDOS_NO_DISPONIBLES');
}

// --- Confirmar lo recibido de un pedido (HU-STK-009, vista 37C, #790) ---------------------------

/// Lo recibido que se quiere confirmar no tiene la forma que se acepta: el pedido no está despachado, falta
/// una línea, una cantidad es negativa o pasa de lo despachado, o no se recibió nada. La pantalla no deja
/// llegar hasta acá: es la red de seguridad.
final class FailureRecepcionInvalida extends Failure {
  const FailureRecepcionInvalida()
    : super(
        mensaje: 'Revisá lo que te llegó: no podemos confirmar esas cantidades.',
        codigo: 'RECEPCION_INVALIDA',
      );
}

/// Lo recibido no se pudo guardar (37C·08): el stock no cambió y se puede reintentar con lo mismo.
final class FailureRecepcionNoGuardada extends Failure {
  const FailureRecepcionNoGuardada({this.causa})
    : super(
        mensaje: 'No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.',
        codigo: 'RECEPCION_NO_GUARDADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

// --- Transferencias de materiales (HU-STK-005, vista 40, #512) -----------------------------------

/// La transferencia no se pudo guardar en el teléfono (40A·08). No se guardó ni se encoló nada: se puede
/// reintentar con lo mismo. El canvas dice «Quedó guardada acá», pero eso solo es verdad si la falla es
/// posterior al guardado: cuando falla la escritura, lo verdadero es que no se envió nada (texto a
/// confirmar, «mapa §2: texto»).
final class FailureTransferenciaNoGuardada extends Failure {
  const FailureTransferenciaNoGuardada({this.causa})
    : super(
        mensaje: 'No pudimos enviar la transferencia. No se envió nada: probá de nuevo.',
        codigo: 'TRANSFERENCIA_NO_GUARDADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// La transferencia no tiene la forma que el servidor acepta (sin materiales, sin compañero, consigo
/// misma o con una cantidad que no sirve). La pantalla no deja llegar hasta acá: es la red de seguridad.
final class FailureTransferenciaInvalida extends Failure {
  const FailureTransferenciaInvalida()
    : super(
        mensaje: 'Elegí a quién se lo pedís y sumá al menos un material.',
        codigo: 'TRANSFERENCIA_INVALIDA',
      );
}

/// La transferencia ya no se puede cancelar: no es del colportor o su coordinadora ya la decidió
/// (decisión «Cancelar tr.»: solo quien la pidió, solo mientras está por autorizar).
final class FailureTransferenciaNoCancelable extends Failure {
  const FailureTransferenciaNoCancelable()
    : super(
        mensaje: 'Esta transferencia ya no se puede cancelar: tu coordinadora ya la decidió.',
        codigo: 'TRANSFERENCIA_NO_CANCELABLE',
      );
}

/// La cancelación no se pudo guardar en el teléfono: la transferencia sigue como estaba.
final class FailureTransferenciaNoCancelada extends Failure {
  const FailureTransferenciaNoCancelada({this.causa})
    : super(
        mensaje: 'No pudimos cancelar la transferencia. Sigue por autorizar: probá de nuevo.',
        codigo: 'TRANSFERENCIA_NO_CANCELADA',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// No se pudieron leer las transferencias (40B·10): la base local no se pudo leer. Es otra cosa que
/// «todavía no hay transferencias».
final class FailureTransferenciasNoDisponibles extends Failure {
  const FailureTransferenciasNoDisponibles()
    : super(
        mensaje: 'No pudimos traer tus transferencias.',
        codigo: 'TRANSFERENCIAS_NO_DISPONIBLES',
      );
}

/// No se pudo traer a los colportores de la campaña (40A·02): el servidor no la dio o no hay conexión.
/// El canvas no dibuja este caso (texto a confirmar, «mapa §2: texto»).
final class FailureCompanierosNoDisponibles extends Failure {
  const FailureCompanierosNoDisponibles()
    : super(
        mensaje: 'No pudimos traer a los colportores de tu campaña. Probá de nuevo con conexión.',
        codigo: 'COMPANIEROS_NO_DISPONIBLES',
      );
}

// --- Mi stock y ajuste del stock propio (HU-STK-004, vista 40 C y D, #549) -------------------------

/// No se pudo leer el stock (40C·07): la base local no se pudo leer. Es otra cosa que «todavía no cargaste tu
/// stock».
final class FailureMiStockNoDisponible extends Failure {
  const FailureMiStockNoDisponible()
    : super(
        mensaje: 'No pudimos mostrar tu stock. Tus datos están guardados: probá de nuevo.',
        codigo: 'MI_STOCK_NO_DISPONIBLE',
      );
}

/// El ajuste no se pudo guardar en el teléfono (40D·09). No se guardó ni se encoló nada: el stock no cambió y
/// se puede reintentar con lo mismo.
final class FailureAjusteDeStockNoGuardado extends Failure {
  const FailureAjusteDeStockNoGuardado({this.causa})
    : super(
        mensaje: 'No pudimos guardar el ajuste. Tu stock no cambió: probá de nuevo.',
        codigo: 'AJUSTE_STOCK_NO_GUARDADO',
      );

  /// El tipo de la excepción, para el log; nunca su texto.
  final String? causa;

  @override
  List<Object?> get props => [...super.props, causa];
}

/// El ajuste no tiene la forma que el servidor acepta (sin libro, sin motivo, con una cantidad que no sirve o
/// que saca más de lo que hay). La pantalla no deja llegar hasta acá: es la red de seguridad.
final class FailureAjusteDeStockInvalido extends Failure {
  const FailureAjusteDeStockInvalido()
    : super(
        mensaje:
            'Revisá el ajuste: elegí el libro y el motivo, y poné cuántos entran o salen, '
            'sin sacar más de los que tenés.',
        codigo: 'AJUSTE_STOCK_INVALIDO',
      );
}
