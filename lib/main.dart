import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/arranque/arranque_de_la_app.dart';
import 'core/arranque/cierre_de_la_raiz.dart';
import 'core/arranque/guardia_de_errores.dart';
import 'core/arranque/reinicio_de_raiz.dart';
import 'core/conectividad/conectividad_providers.dart';
import 'core/conectividad/monitor_conectividad_plus.dart';
import 'core/config/config_supabase.dart';
import 'core/database/database_helper.dart';
import 'core/database/database_providers.dart';
import 'core/dispositivo/dispositivo_providers.dart';
import 'core/dispositivo/orientacion_app.dart';
import 'core/dispositivo/seguridad_dispositivo.dart';
import 'core/dispositivo/seguridad_dispositivo_canal.dart';
import 'core/logging/app_logger.dart';
import 'core/marca/logo_colportores.dart';
import 'core/notificaciones/canal_avisos_campania.dart';
import 'core/notificaciones/notificaciones_providers.dart';
import 'core/notificaciones/permiso_alarmas_exactas.dart';
import 'core/notificaciones/permiso_notificaciones_sistema.dart';
import 'core/notificaciones/push_remotas_firebase.dart';
import 'core/secure_storage/almacen_seguro_keystore.dart';
import 'core/secure_storage/archivo_envoltorio_dek.dart';
import 'core/secure_storage/secure_storage_providers.dart';
import 'core/sync/modo_ahorro_providers.dart';
import 'core/sync/sync_providers.dart';
import 'features/agenda/data/recordatorios/motor_de_avisos_plugin.dart';
import 'features/agenda/data/recordatorios/recordatorios_locales.dart';
import 'features/agenda/presentation/flujo_agendar_visita.dart';
import 'features/agenda/presentation/flujo_detalle_agenda.dart';
import 'features/agenda/presentation/flujo_entrevista_dada.dart';
import 'features/agenda/presentation/flujo_vender_desde_la_casa.dart';
import 'features/agenda/presentation/flujo_venta_que_crece.dart';
import 'features/agenda/presentation/providers/consulta_agenda_providers.dart';
import 'features/agenda/presentation/providers/recordatorios_providers.dart';
import 'features/auth/data/datasources/almacen_sesion_supabase.dart';
import 'features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'features/auth/data/datasources/registro_enlaces_auth.dart';
import 'features/auth/data/datasources/reloj_sesion_en_almacen.dart';
import 'features/auth/data/repositories/bloqueo_reenvio_verificacion_repository_impl.dart';
import 'features/auth/data/repositories/borrado_por_terminar_repository_impl.dart';
import 'features/auth/data/repositories/cierre_forzado_repository_impl.dart';
import 'features/auth/data/repositories/revocacion_pendiente_repository_impl.dart';
import 'features/auth/data/repositories/ultimo_correo_repository_impl.dart';
import 'features/auth/data/repositories/ultimo_envio_recuperacion_repository_impl.dart';
import 'features/auth/data/repositories/zonas_avisadas_repository_impl.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/auth/presentation/providers/avisos_zona_providers.dart';
import 'features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'features/auth/presentation/providers/sesion_notifier.dart';
import 'features/cobranzas/presentation/flujo_cobrar_desde_la_casa.dart';
import 'features/cobranzas/presentation/pages/cobro_efectivo_page.dart';
import 'features/cobranzas/presentation/pages/detalle_del_cobro_page.dart';
import 'features/cobranzas/presentation/providers/cobranzas_providers.dart';
import 'features/configuracion/data/repositories/aviso_privacidad_repository_impl.dart';
import 'features/configuracion/presentation/providers/aviso_privacidad_providers.dart';
import 'features/mapa/presentation/flujo_agendar_desde_la_agenda.dart';
import 'features/mapa/presentation/flujo_editar_persona_desde_la_ficha.dart';
import 'features/mapa/presentation/flujo_ficha_desde_la_casa.dart';
import 'features/mapa/presentation/flujo_registrar_visita.dart';
import 'features/mapa/presentation/flujo_ver_venta_desde_la_casa.dart';
import 'features/mapa/presentation/providers/baja_ubicacion_providers.dart';
import 'features/mapa/presentation/providers/ficha_persona_providers.dart';
import 'features/mapa/presentation/providers/historial_de_la_casa_providers.dart';
import 'features/mapa/presentation/providers/hoja_casa_providers.dart';
import 'features/mapa/presentation/providers/lugar_de_trabajo_providers.dart';
import 'features/mapa/presentation/providers/personas_providers.dart';
import 'features/mapa/presentation/widgets/pestana_historial_de_la_casa.dart';
import 'features/mapa/presentation/widgets/pestana_notas_de_la_casa.dart';
import 'features/notificaciones/data/repositories/marca_conciliacion_recordatorios_impl.dart';
import 'features/notificaciones/data/repositories/permiso_notificaciones_repository_impl.dart';
import 'features/notificaciones/data/repositories/preferencias_recordatorios_repository_impl.dart';
import 'features/notificaciones/presentation/enganches_push_remotas.dart';
import 'features/notificaciones/presentation/providers/conciliacion_recordatorios_providers.dart';
import 'features/notificaciones/presentation/providers/notificaciones_providers.dart';
import 'features/notificaciones/presentation/providers/preferencias_recordatorios_providers.dart';
import 'features/notificaciones/presentation/providers/registro_token_push_providers.dart';
import 'features/respaldo/data/repositories/recuperacion_resuelta_repository_impl.dart';
import 'features/respaldo/data/repositories/respaldo_drive_repository_impl.dart';
import 'features/respaldo/data/services/google_en_esta_plataforma.dart';
import 'features/respaldo/data/services/nivel_bateria_canal.dart';
import 'features/respaldo/data/services/programador_nocturno_del_sistema.dart';
import 'features/respaldo/domain/services/programador_respaldo_nocturno.dart';
import 'features/respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import 'features/respaldo/presentation/providers/respaldo_automatico_providers.dart';
import 'features/respaldo/presentation/providers/respaldo_drive_providers.dart';
import 'features/sincronizacion/data/repositories/modo_ahorro_repository_impl.dart';
import 'features/tickets/data/services/almacen_de_fotos_en_disco.dart';
import 'features/tickets/data/services/capturador_image_picker.dart';
import 'features/tickets/data/services/compresor_flutter_image_compress.dart';
import 'features/tickets/presentation/providers/tickets_providers.dart';
import 'features/tiles/data/composicion_tiles.dart';
import 'features/tiles/presentation/providers/mapas_offline_providers.dart';
import 'features/tiles/presentation/providers/tiles_providers.dart';
import 'features/ventas/presentation/flujo_entregar_desde_la_ficha.dart';
import 'features/ventas/presentation/pages/devolucion_page.dart';
import 'features/ventas/presentation/providers/ventas_providers.dart'
    show cobrarDespuesDeLaVentaProvider;
import 'plataforma/identidad_instalacion.dart';
import 'plataforma/respaldo_nocturno_workmanager.dart';

/// El arranque (#780, «ninguna pantalla en negro»): `main()` no espera la preparación antes del primer
/// cuadro; solo deja la marca decodificada ([PrecargaDeMarca], tope de 400 ms, #795).
///
/// Monta [ArranqueDeLaApp], que dibuja la marca y «Preparando la app…» mientras [prepararLaApp] corre
/// detrás; si un paso indispensable falla, muestra el motivo y «Reintentar» en vez de dejar la
/// pantalla de lanzamiento congelada. Todo dentro de una zona con guarda, y con los manejadores de
/// errores del framework y del motor instalados ([GuardiaDeErrores]): un error sin atrapar se
/// registra y la app sigue.
void main() {
  // La zona guarda el cuerpo entero: un error que sale del `async` llega a su manejador (la `Future`
  // sin oyente lo reporta a la zona).
  unawaited(
    runZonedGuarded<Future<void>>(() async {
      WidgetsFlutterBinding.ensureInitialized();
      GuardiaDeErrores.instalar();
      // Sin PII en `toString()` (convenciones §7.5, #540): `Equatable` arranca con `stringify` en `true`
      // en debug y volcaría las `props` (calle, número, coordenadas, nombres) de cualquier entidad a un
      // log.
      EquatableConfig.stringify = false;
      // La marca ya decodificada antes del primer cuadro (#795): la pantalla de arranque del sistema
      // sigue a la vista mientras tanto, con el mismo fondo y el mismo símbolo. Con tope de 400 ms y
      // sin lanzar nunca: no es una espera de la preparación.
      await PrecargaDeMarca.cargar();
      // El `ProviderScope` lo arma `ReiniciadorDeRaiz`, que es lo que devuelve la preparación.
      // ignore: riverpod_lint/missing_provider_scope
      runApp(const ArranqueDeLaApp(preparar: prepararLaApp));
    }, GuardiaDeErrores.alErrorDeZona),
  );
}

/// Prepara todo lo que la raíz necesita ya leído de la plataforma y devuelve la raíz de la app.
///
/// Lo indispensable (las carpetas de la app, el cliente de Supabase) lanza [FallaDeArranque] con su
/// paso; lo demás (orientación, mapas offline, recordatorios, push, respaldo de la noche) falla sin
/// tumbar la app, como ya hacía. Puede correr más de una vez («Reintentar»).
///
/// Es pública solo para el punto de entrada del recorrido de iOS (`integration_test/recorrido_ios.dart`,
/// #789), que arranca la app real con otro [seguridadDispositivo] (el bloqueo de
/// pantalla que un simulador no tiene). `main()` no pasa ninguno.
Future<Widget> prepararLaApp({SeguridadDispositivo? seguridadDispositivo}) async {
  // Solo vertical (#301): la misma regla que el manifest de Android y el Info.plist de iOS. Si el
  // sistema no contesta, la app abre igual: el manifest y el Info.plist ya la dejan vertical.
  try {
    await OrientacionApp.fijarVertical();
  } on Object catch (e) {
    AppLogger.instance.warn(LogModulo.db, 'ORIENTACION', 'no se pudo fijar la orientación', {
      'tipo': e.runtimeType.toString(),
    });
  }

  // Los `overrides` de cada arranque de la raíz se arman sin esperar nada (son una función síncrona):
  // lo que se lee de la plataforma va acá, antes. Va primero porque es indispensable (la copia local
  // de las fotos de los tickets) y, si falla, «Reintentar» no repite nada de lo de abajo.
  final String carpetaDeLaApp;
  try {
    carpetaDeLaApp = (await getApplicationSupportDirectory()).path;
  } on Object catch (e) {
    throw FallaDeArranque(PasoDeArranque.almacenamiento, causa: e);
  }

  final almacenSeguro = AlmacenSeguroKeystore();
  final relojSesion = RelojSesionEnAlmacen(almacenSeguro);
  AlmacenSesionSupabase? sesionPersistida;

  if (ConfigSupabase.configurada) {
    // Supabase Auth real (HU-AUTH-003). La sesión (JWT + refresh token) la guarda supabase_flutter
    // en el almacén seguro y no en SharedPreferences, su default; la de una versión anterior se
    // migra una vez. Esa misma puerta descarta la sesión que lleva 30 días sin uso (HU-AUTH-007).
    // `publishableKey` acepta tanto la anon key legacy (JWT `eyJ…`) como las nuevas
    // `sb_publishable_…`; las dos viajan como header `apikey`.
    sesionPersistida = AlmacenSesionSupabase(
      almacenSeguro,
      relojSesion,
      anterior: SharedPreferencesLocalStorage(
        persistSessionKey: 'sb-${Uri.parse(ConfigSupabase.url).host.split('.').first}-auth-token',
      ),
    );
    try {
      await Supabase.initialize(
        url: ConfigSupabase.url,
        publishableKey: ConfigSupabase.anonKey,
        // Registra cada deep link antes de que supabase_flutter lo canjee, para saber si es de
        // verificación de email o de recuperación de contraseña (HU-AUTH-005, RegistroEnlacesAuth).
        authOptions: FlutterAuthClientOptions(
          localStorage: sesionPersistida,
          detectSessionInUriPredicate: RegistroEnlacesAuth.instancia.esCallbackDeAuth,
        ),
      );
    } on Object catch (e) {
      // `Supabase.initialize` se marca como inicializado antes de leer la sesión guardada: si falla
      // ahí, un segundo intento volvería sin haber terminado. Se suelta lo que quedó a medias para
      // que «Reintentar» empiece de cero.
      await _soltarSupabaseAMedias();
      throw FallaDeArranque(PasoDeArranque.sesion, causa: e);
    }
  } else {
    AppLogger.instance.info(
      LogModulo.auth,
      'CONFIG',
      'Supabase no configurado: usando fakes en memoria',
    );
  }

  // Paquetes de mapas offline (#189): conexión real del teléfono, catálogo del bucket `mapas`,
  // descarga con Range y checksum. Si no se puede preparar la carpeta, la app arranca igual y el
  // mapa queda con el servidor online.
  // El sobre del sync (contrato-sync-engine §5.3): el id de la instalación sale del almacén seguro,
  // que es asincrónico, y el transporte lo necesita sincrónico.
  final sobreSync = await sobreDeEstaInstalacion(almacenSeguro);
  // El modo ahorro de datos (HU-SYNC-008): el motor lo necesita al armarse, no después.
  final modoAhorroGuardado = ModoAhorroRepositoryImpl(almacenSeguro);
  final modoAhorroInicial = await modoAhorroGuardado.leer();
  // «Eliminar mi cuenta» (HU-AUTH-013, #806): si la baja ya salió y el teléfono quedó sin terminar de
  // borrar, la primera pantalla es «Terminar el borrado». Se lee acá, antes de `runApp`, así la raíz no
  // muestra un login que no sirve ni un instante. No necesita red ni sesión; si el almacén no deja
  // leer, sigue como siempre.
  final borradoPorTerminar = BorradoPorTerminarRepositoryImpl(almacenSeguro);
  await borradoPorTerminar.leer();

  final conectividad = MonitorConectividadPlus();
  ComposicionTiles? tiles;
  try {
    tiles = await ComposicionTiles.crear(
      directorioApp: await getApplicationSupportDirectory(),
      conectividad: conectividad,
      supabaseUrl: ConfigSupabase.url,
    );
  } on Object catch (e, st) {
    AppLogger.instance.error(
      LogModulo.map,
      'main',
      'no se pudo preparar la carpeta de los mapas',
      const {},
      e,
      st,
    );
  }

  // Recordatorios locales de las visitas (HU-NOT-002): el plugin se prepara antes de la primera
  // pantalla para recoger el aviso que abrió la app, si lo hubo. Si no arranca, la app sigue.
  final permisoNotificaciones = PermisoNotificacionesCanal();
  // «Alarmas y recordatorios» (HU-NOT-002, «Aviso exacto»): el motor programa exacto si está prendido
  // y la vista 24 avisa si no lo está.
  final permisoAlarmasExactas = PermisoAlarmasExactasCanal();
  // Las preferencias de los recordatorios (HU-NOT-004) viven en el almacén seguro; el mismo objeto
  // las lee al programar cada aviso (si están prendidos y con cuánta anticipación).
  final preferenciasRecordatorios = PreferenciasRecordatoriosRepositoryImpl(almacenSeguro);
  final recordatorios = RecordatoriosLocales(
    motor: MotorDeAvisosPlugin(FlutterLocalNotificationsPlugin(), alarmas: permisoAlarmasExactas),
    permiso: permisoNotificaciones,
    anticipacion: preferenciasRecordatorios,
    activados: preferenciasRecordatorios,
  );
  await recordatorios.iniciar();

  // Push remotas (HU-NOT-003, ADR-014): Firebase Cloud Messaging. Sin el archivo de configuración
  // de Firebase para este build (`flutter run` en local, un applicationId sin registrar) no arranca
  // y la app sigue sin push: queda el fake que no recibe nada. Con la app cerrada el aviso lo dibuja
  // el sistema con el título fijo del servidor (decisión de Cristian del 04/11, «Push fondo»).
  final pushRemotas = await PushRemotasFirebase.iniciar();
  // Con push, su canal de Android («Avisos de tu campaña»), el que el manifest le da a FCM por
  // defecto. Se crea al arrancar: si no existe cuando llega una push con la app cerrada, Android la
  // pone en el canal de reserva de FCM.
  if (pushRemotas != null) {
    await CanalAvisosCampania.crear(
      FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel,
    );
  }

  final respaldoNocturno = await _prepararRespaldoNocturno();

  // El respaldo en Drive (HU-SYNC-004): en iOS, además de los identificadores de la compilación,
  // el build tiene que traer el cliente de iOS y su esquema URL invertido; si no, el SDK de Google
  // cierra la app al conectar. Se pregunta acá, una vez, y sin eso «Conectar» no conecta (#780).
  final servicioGoogle = await GoogleEnEstaPlataforma().servicio();

  // Cada arranque de la raíz arma sus `overrides` (con un `DatabaseHelper` nuevo): «Recuperar mi
  // respaldo» reinicia la app por dentro (`reiniciarRaizProvider`) y arranca como la primera vez, sin
  // nada vivo del anterior (decisión de Cristian, 04/11, «Motor vivo»). El `ProviderScope` lo arma
  // `ReiniciadorDeRaiz` en cada arranque.
  //
  // Tirar el `ProviderScope` NO cierra la base: el `DatabaseHelper` entra por `overrideWithValue` y
  // nadie lo suelta por él. Por eso `CierreDeLaRaiz` lo recuerda y `alTirar` lo cierra (esperando antes
  // al ciclo en curso del motor) después de sacar el árbol viejo y antes de armar el nuevo; si no, la
  // raíz nueva abriría una segunda conexión al mismo archivo con la clave vieja todavía viva.
  final cierreDeLaRaiz = CierreDeLaRaiz();
  return ReiniciadorDeRaiz(
    alTirar: cierreDeLaRaiz.alTirar,
    // Composición de la app: acá se eligen las implementaciones de infraestructura.
    // AuthRemoteDataSource: lo elige `authRemoteDataSourceProvider` según `ConfigSupabase`
    // (Supabase real o fake con la cuenta demo@colportores.app / demo1234).
    // Sprint 2: AuthLocalDataSource sobre secure_storage (pendiente; hoy en memoria).
    overrides: () => [
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      // Keystore/Keychain reales, con las opciones de ADR-006: la misma instancia que guarda la
      // sesión de Supabase. Construirlo no toca la plataforma: recién en la primera lectura o
      // escritura se cruza al canal nativo.
      almacenSeguroProvider.overrideWithValue(almacenSeguro),
      sobreSyncProvider.overrideWithValue(sobreSync),
      modoAhorroRepositoryProvider.overrideWithValue(modoAhorroGuardado),
      modoAhorroInicialProvider.overrideWithValue(modoAhorroInicial),
      relojSesionProvider.overrideWithValue(relojSesion),
      // Solo el correo de la última cuenta, para «Sesión vencida» tras un arranque en frío.
      ultimoCorreoRepositoryProvider.overrideWithValue(UltimoCorreoRepositoryImpl(almacenSeguro)),
      // Al lado del correo, el motivo y la fecha del último cierre que la persona no pidió: el
      // aviso de «Sesión vencida» vale en cada arranque sin sesión hasta que entra.
      cierreForzadoRepositoryProvider.overrideWithValue(CierreForzadoRepositoryImpl(almacenSeguro)),
      // La revocación del JWT de un «Cerrar sesión» sin conexión: sobrevive a que se cierre la app y
      // sale sola cuando vuelve la señal (HU-AUTH-006, #854).
      revocacionPendienteRepositoryProvider.overrideWithValue(
        RevocacionPendienteRepositoryImpl(almacenSeguro),
      ),
      // La marca de la baja confirmada con el teléfono sin terminar de borrar (HU-AUTH-013, #806).
      borradoPorTerminarRepositoryProvider.overrideWithValue(borradoPorTerminar),
      // La hora del último enlace de recuperación pedido, por teléfono: la espera de 60 s de
      // «Olvidé mi contraseña» no se reinicia al salir y volver a entrar.
      ultimoEnvioRecuperacionRepositoryProvider.overrideWithValue(
        UltimoEnvioRecuperacionRepositoryImpl(almacenSeguro),
      ),
      // Los correos con el reenvío de la verificación bloqueado: el candado de 60 minutos es por
      // dirección y sobrevive a reiniciar la app.
      bloqueoReenvioVerificacionRepositoryProvider.overrideWithValue(
        BloqueoReenvioVerificacionRepositoryImpl(almacenSeguro),
      ),
      // La zona de cada inscripción la última vez que se le avisó al colportor (HU-CAM-006,
      // #251): un cambio de zona se avisa una sola vez, aunque se cierre la app.
      zonasAvisadasRepositoryProvider.overrideWithValue(ZonasAvisadasRepositoryImpl(almacenSeguro)),
      // El permiso de notificaciones (HU-NOT-001, vista 24): canal nativo propio (MainActivity.kt,
      // AppDelegate.swift) y, en el almacén seguro, si ya se le pidió y si cerró el aviso de Hoy.
      permisoNotificacionesSistemaProvider.overrideWithValue(permisoNotificaciones),
      permisoAlarmasExactasProvider.overrideWithValue(permisoAlarmasExactas),
      // Los avisos de las visitas agendadas (HU-NOT-002), con el plugin del teléfono.
      recordatoriosProvider.overrideWithValue(recordatorios),
      toquesDeRecordatoriosProvider.overrideWithValue(recordatorios),
      preferenciasRecordatoriosRepositoryProvider.overrideWithValue(preferenciasRecordatorios),
      // Hasta dónde se guardaron en el historial los recordatorios que sonaron (HU-NOT-005).
      marcaConciliacionRecordatoriosProvider.overrideWithValue(
        MarcaConciliacionRecordatoriosImpl(almacenSeguro),
      ),
      permisoNotificacionesRepositoryProvider.overrideWithValue(
        PermisoNotificacionesRepositoryImpl(almacenSeguro),
      ),
      // HU-SYNC-006 (vista 34): el asistente de recuperación del primer arranque.
      asistenteDeRecuperacionHabilitadoProvider.overrideWithValue(true),
      recuperacionResueltaRepositoryProvider.overrideWithValue(
        RecuperacionResueltaRepositoryImpl(almacenSeguro),
      ),
      // Qué cuentas escondieron el aviso de privacidad con «No volver a mostrar» (#445, #447): es
      // por cuenta y se vuelve a encender desde Configuración.
      avisoPrivacidadRepositoryProvider.overrideWithValue(
        AvisoPrivacidadRepositoryImpl(almacenSeguro),
      ),
      // El respaldo en el Drive de la persona (HU-SYNC-004): sin los identificadores de cliente de
      // Google (`--dart-define`, docs/google-drive-oauth.md) no se puede conectar y la fila
      // «Cuenta Drive» lo dice con «No pudimos conectar tu Drive».
      // El primer respaldo al conectar (HU-SYNC-005): lo pide el repositorio cuando termina de
      // conectar, y el servicio se arma recién ahí (necesita el motor, que se arma después).
      respaldoDriveRepositoryProvider.overrideWith(
        (ref) => RespaldoDriveRepositoryImpl(
          almacenSeguro,
          servicioGoogle,
          primerRespaldo: PrimerRespaldoConServicio(() => ref.read(servicioRespaldoProvider)),
        ),
      ),
      // La batería para el respaldo automático (R-SY10): canal nativo propio (MainActivity.kt,
      // AppDelegate.swift).
      nivelBateriaProvider.overrideWithValue(NivelBateriaCanal()),
      // El respaldo de la noche con la app cerrada (HU-SYNC-005, ADR-009, #583): WorkManager en
      // Android y BGTaskScheduler en iOS. Se programa al conectar Drive y se saca al desconectar.
      programadorDeRespaldoNocturnoProvider.overrideWithValue(respaldoNocturno),
      if (sesionPersistida != null)
        almacenSesionSupabaseProvider.overrideWithValue(sesionPersistida),
      // DEK envuelta con la contraseña (ADR-006): archivo común, fuera del almacén seguro, en
      // el mismo directorio que la DB.
      archivoEnvoltorioDekProvider.overrideWithValue(
        ArchivoEnvoltorioDek(directorio: getApplicationDocumentsDirectory),
      ),
      // La copia local de la foto de cada ticket (HU-COB-007): carpeta privada de la app.
      almacenDeFotosDeTicketProvider.overrideWithValue(AlmacenDeFotosEnDisco(carpetaDeLaApp)),
      // La cámara y la galería, y el que achica la foto del ticket (decisión de Cristian del 03/11
      // en #169: `image_picker` + `flutter_image_compress`).
      capturadorDeFotoProvider.overrideWithValue(CapturadorImagePicker()),
      compresorDeImagenProvider.overrideWithValue(CompresorFlutterImageCompress()),
      // Bloqueo de pantalla y nivel del Keystore: canal nativo propio (MainActivity.kt,
      // AppDelegate.swift).
      seguridadDispositivoProvider.overrideWithValue(
        seguridadDispositivo ?? SeguridadDispositivoCanal(),
      ),
      monitorConectividadProvider.overrideWithValue(conectividad),
      // Lo que debe cada persona (HU-COB-001): las ventas del teléfono menos sus cobros.
      saldosDePersonasProvider.overrideWith(
        (ref) => SaldosDePersonasLocal(ref.watch(cobranzaLocalProvider)),
      ),
      // La cuota que toca de cada persona que debe («Debe $ 1.200 · cuota sáb 26/10»): sale de las
      // citas de cobranza de sus ventas (HU-COB-004).
      cuotasDePersonasProvider.overrideWith(
        (ref) => CuotasDePersonasLocal(ref.watch(cobranzaLocalProvider)),
      ),
      // La hoja de la casa vuelve a leer lo que debe cada persona cuando cambia una venta, un cobro
      // o una cuota (HU-COB-005): el saldo y la cuota quedan al día después de cobrar, sin recargar.
      cambiosDeLoQueSeDebeProvider.overrideWith(
        (ref) =>
            () => ref.read(cobranzaLocalProvider).alCambiarLoQueSeDebe(),
      ),
      // «Registrar visita» de la hoja de la casa (vista 39, #411): «¿Qué pasó?» y el aviso
      // «Guardado» con «Deshacer». Se abre sobre el navegador de la app, no sobre la hoja que se
      // cierra.
      registrarVisitaDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoRegistrarVisita.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «Cobrar ahora» de «Venta registrada: ¿y ahora?» (vista 27, 27A·14): el cobro en efectivo
      // (vista 28, #439) con la venta, la casa y el cliente ya resueltos.
      cobrarDespuesDeLaVentaProvider.overrideWith(
        (ref) => (cobro) async {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return CobroEfectivoPage.abrir(
            contexto,
            ventaId: cobro.ventaId,
            colportorId: cobro.colportorId,
            espacioId: cobro.espacioId,
            espacioPersonaId: cobro.espacioPersonaId,
          );
        },
      ),
      // Tocar una persona de la pestaña Personas de la hoja de la casa (vista 39 C·02 → vista 32 B,
      // HU-UBI-009, #650): su ficha, con la persona, el depto y el nombre que la fila ya tiene. La hoja
      // sigue abierta debajo. Sin navegador o sin sesión lanza: la hoja lo avisa y la fila se habilita.
      fichaDePersonaDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) throw StateError('No hay navegador donde abrir la ficha');
          return FlujoFichaDesdeLaCasa.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // Tocar una venta en la ficha de la persona (vista 32 B → vista 31, HU-VEN-004): la devolución
      // de esa venta, con la venta, la casa y la persona ya resueltas. Devuelve `true` si se registró.
      devolverVentaDesdeLaFichaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          final colportorId = ref.read(sesionProvider).value?.usuarioId;
          if (contexto == null || colportorId == null || colportorId.trim().isEmpty) return false;
          return DevolucionPage.abrir(
            contexto,
            ventaId: datos.ventaId,
            colportorId: colportorId,
            espacioId: datos.espacioId,
            personaId: datos.personaId,
          );
        },
      ),
      // «Registrar entrega» y «Entregar» de la ficha de la persona (vista 32, 32B·01 → 27C·03, #429 y
      // #435): «Marcar entregado» de la venta de la fila o, desde el chip, «¿Qué venta?» si hay más
      // de una con algo pendiente. Devuelve `true` si se marcó algo.
      registrarEntregaDesdeLaFichaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoEntregarDesdeLaFicha.abrir(
            contexto,
            personaId: datos.personaId,
            espacioId: datos.espacioId,
            ventaId: datos.ventaId,
            fechaPrevista: datos.fechaPrevista,
          );
        },
      ),
      // «$ Cobrar» de la hoja de la casa y «Cobranza» de «¿Qué pasó?» (vista 39, C·01 y C·06, #440):
      // «¿Qué venta?» (C·08, se salta con una sola) y el cobro en efectivo (vista 28). Devuelve
      // `true` si se cobró (la visita «Cobranza» la guarda `FlujoRegistrarVisita`, no esto),
      // `CobranzaAnotadaSinCobro` si canceló sin cobrar y contestó «Sí» a «¿María no te pagó?» (esa
      // visita ya la guardó el flujo, decisión del 03/11) o `false` si no se cobró ni se anotó nada.
      cobrarDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoCobrarDesdeLaCasa.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «Entrevista dada» de «¿Qué pasó?» (vista 39, R·04 → R·05, #648): «Empezar entrevista» guarda la
      // entrevista en curso con la hora del toque y abre «Entrevista en curso»; de ahí «¿Hubo venta?»
      // y la venta. Devuelve `true` si la entrevista quedó guardada o en curso.
      entrevistaDadaDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoEntrevistaDada.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «Vender» de «¿Qué pasó?» (vista 39, decisión de Cristian del 04/11, #648): la venta (vista 27)
      // de la casa y la persona de la última entrevista dada. Solo se ofrece si ya hubo una.
      venderDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoVenderDesdeLaCasa.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «Sumar un libro» de la hoja de la casa y de la ficha (vista 42, 42B·09A a 09D, #693, «Venta
      // crece»): la venta abierta de la persona («¿A qué venta lo sumás?» con más de una), el libro
      // nuevo sin otro talonario, su entrega y su cobro. Devuelve `VentaRegistradaEnLaCasa` si se sumó.
      sumarUnLibroDesdeLaCasaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoVentaQueCrece.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «Ir a la cobranza» de la baja bloqueada (vista 09·02, #330): el cobro en efectivo (vista 28) de
      // la venta que se debe. Devuelve `true` si se cobró; la baja se puede volver a intentar.
      irALaCobranzaDesdeLaBajaProvider.overrideWith(
        (ref) => (cobranza) {
          final contexto = navigatorKeyColportores.currentContext;
          final colportorId = ref.read(sesionProvider).value?.usuarioId;
          final ventaId = cobranza.ventaId;
          final espacioId = cobranza.espacioId;
          if (contexto == null ||
              ventaId == null ||
              espacioId == null ||
              colportorId == null ||
              colportorId.trim().isEmpty) {
            return false;
          }
          return CobroEfectivoPage.abrir(
            contexto,
            ventaId: ventaId,
            colportorId: colportorId,
            espacioId: espacioId,
            espacioPersonaId: cobranza.espacioPersonaId,
          );
        },
      ),
      // «Editar persona» y «Agregar» teléfono de la ficha (vista 32 B): la edición (vista 32 C, HU-UBI-010)
      // y, con «Dar de baja y crear nueva», el alta de la persona nueva y la baja de la original
      // (R6, #405).
      editarPersonaDesdeLaFichaProvider.overrideWith(
        (ref) => (datos) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoEditarPersonaDesdeLaFicha.abrir(
            contexto,
            datos,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // Un cobro del historial de la ficha (vista 32 B) abre su detalle y «Anular cobro» (vista 30 B,
      // HU-COB-006, #424).
      verCobroDesdeLaFichaProvider.overrideWith(
        (ref) => (cobranzaId) {
          final contexto = navigatorKeyColportores.currentContext;
          final colportorId = ref.read(sesionProvider).value?.usuarioId;
          if (contexto == null || colportorId == null) return false;
          return DetalleDelCobroPage.abrir(
            contexto,
            cobranzaId: cobranzaId,
            colportorId: colportorId,
          );
        },
      ),
      // Un cobro del Historial de la casa (vista 39, C·04, #446) abre el mismo detalle y «Anular cobro»
      // (vista 30 B, decisión de Cristian del 30/10, casilla de #168 en #446).
      verCobroDesdeLaCasaProvider.overrideWith(
        (ref) => (cobranzaId) {
          final contexto = navigatorKeyColportores.currentContext;
          final colportorId = ref.read(sesionProvider).value?.usuarioId;
          if (contexto == null || colportorId == null) return false;
          return DetalleDelCobroPage.abrir(
            contexto,
            cobranzaId: cobranzaId,
            colportorId: colportorId,
          );
        },
      ),
      // «Programar entrevista» (vista 39, R·02): «Agendar visita» (vista 23 A, #408) con la casa y,
      // si se sabe, la persona ya resueltas. Vuelve a la hoja de la casa con la casa en amarillo.
      programarEntrevistaDesdeLaCasaProvider.overrideWith(
        (ref) => (cita) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoAgendarVisita.abrir(
            contexto,
            espacioId: cita.espacioId,
            espacioPersonaId: cita.espacioPersonaId,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «+ Agendar» de la pestaña Agenda (vista 23B, #568): elegir la casa en la lista de ubicaciones y,
      // con ella, «¿Con quién?» y «Agendar visita» (23A·01). Devuelve `true` si se agendó.
      agendarDesdeLaAgendaProvider.overrideWith(
        (ref) => () {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoAgendarDesdeLaAgenda.abrir(
            contexto,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
          );
        },
      ),
      // «+ Agendar» del rótulo de un día futuro (23B·01, #568): lo mismo, con ese día ya puesto.
      agendarEnUnDiaDesdeLaAgendaProvider.overrideWith(
        (ref) => (dia) {
          final contexto = navigatorKeyColportores.currentContext;
          if (contexto == null) return false;
          return FlujoAgendarDesdeLaAgenda.abrir(
            contexto,
            colportorId: ref.read(sesionProvider).value?.usuarioId,
            dia: dia,
          );
        },
      ),
      // El detalle de una agenda (vista 23, 23C·01, #409): lo abren el recordatorio tocado, el aviso
      // del centro de notificaciones y la fila de la pestaña Agenda.
      ...FlujoDetalleAgenda.enganches(navigatorKeyColportores),
      // HU-NOT-003: tocar el aviso de una push (el de arriba con la app abierta o el del sistema)
      // lo marca como leído y lleva a su destino. Las recibe `firebase_messaging` si Firebase
      // arrancó; si no, `pushRemotasProvider` se queda con el fake que no recibe nada.
      if (pushRemotas != null) pushRemotasProvider.overrideWithValue(pushRemotas),
      // HU-NOT-001 («Token FCM»): al cerrar sesión, el token del teléfono se vacía en el servidor.
      retiroTokenPushProvider.overrideWith(retirarTokenPush),
      ...EnganchesPushRemotas.enganches(navigatorKeyColportores),
      // Pestaña Historial de la hoja de la casa (vista 39, C·03 y C·04, #446): las visitas, las ventas
      // y los cobros del lugar, todos en el teléfono. Un cobro abre su detalle (vista 30 B) por
      // `verCobroDesdeLaCasaProvider`, enganchado más arriba. «Ver la venta» del detalle de una
      // venta abre las cuotas de esa venta (vista 30 A, decisión del 10/11, P2 de #446).
      FlujoVerVentaDesdeLaCasa.enganche(navigatorKeyColportores),
      pestanaHistorialDeLaCasaProvider.overrideWithValue(
        (context, contexto) =>
            PestanaHistorialDeLaCasa(espacioId: contexto.espacioId, direccion: contexto.direccion),
      ),
      // Pestaña Notas de la hoja de la casa (vista 39, C·05, #447): las notas del lugar, todas en
      // el teléfono.
      // En un depto elegido (C·10) las notas son las del depto y no las del edificio (#290).
      pestanaNotasDeLaCasaProvider.overrideWithValue(PestanaNotasDeLaCasa.enganche),
      if (tiles != null) ...[
        paquetesTilesRepositoryProvider.overrideWithValue(tiles.repository),
        descargadorPaquetesTilesProvider.overrideWithValue(tiles.descargador),
        sondaArchivoTilesProvider.overrideWithValue(tiles.sonda),
        medidorEspacioDiscoProvider.overrideWithValue(tiles.espacio),
        // Dónde trabaja la colportora, de las réplicas locales (#619): «Mapas offline» ofrece su
        // zona, su ciudad y su departamento. La ciudad es la misma que resuelve el mapa de la vista 06.
        fuenteLugarDeTrabajoProvider.overrideWith(
          (ref) => ref.watch(fuenteLugarDeTrabajoLocalProvider),
        ),
      ],
      // DB local cifrada (ADR-006). Construirlo no abre nada: la abre la preparación de
      // HU-AUTH-009 (`PreparacionDbLocalNotifier`) con la DEK, vía `dbLocalProvider`, después de
      // cada login y al restaurar la sesión. El archivo vive en el directorio de documentos
      // de la app (default de drift_flutter); nombre y ruta no están fijados por la doc del
      // proyecto.
      databaseHelperProvider.overrideWithValue(
        cierreDeLaRaiz.adoptar(
          DatabaseHelper(
            directorio: getApplicationDocumentsDirectory,
            directorioTemporal: getTemporaryDirectory,
          ),
        ),
      ),
      // Los cierres que la raíz vieja deja en vuelo (el ciclo del motor): `alTirar` los espera.
      cierreDeLaRaizProvider.overrideWithValue(cierreDeLaRaiz),
    ],
    child: const ColportoresApp(),
  );
}

/// Suelta el cliente de Supabase que quedó a medio inicializar. Si tampoco se puede, se registra y
/// se sigue: lo que ve la persona es el error del arranque, con «Reintentar».
Future<void> _soltarSupabaseAMedias() async {
  try {
    await Supabase.instance.dispose();
  } on Object catch (e) {
    AppLogger.instance.warn(LogModulo.auth, 'ARRANQUE', 'no se pudo soltar Supabase a medias', {
      'tipo': e.runtimeType.toString(),
    });
  }
}

/// Deja listo el respaldo de la noche: registra el despachador del segundo plano ante el plugin y
/// devuelve quien lo programa. Si el plugin no arranca (o no es Android ni iOS), la app sigue sin
/// respaldo nocturno: el del cierre de jornada y el de la vuelta a la app con más de 24 horas sin uno
/// (R30) siguen cubriendo.
Future<ProgramadorDeRespaldoNocturno> _prepararRespaldoNocturno() async {
  final plataforma = defaultTargetPlatform;
  if (plataforma != TargetPlatform.android && plataforma != TargetPlatform.iOS) {
    return const ProgramadorSinSegundoPlano();
  }
  try {
    await TareasWorkmanager.iniciar();
    return ProgramadorNocturnoDelSistema(
      TareasWorkmanager(),
      esIos: plataforma == TargetPlatform.iOS,
    );
  } on Object catch (e, st) {
    AppLogger.instance.error(
      LogModulo.backup,
      'main',
      'no se pudo preparar el respaldo de la noche',
      const {},
      e,
      st,
    );
    return const ProgramadorSinSegundoPlano();
  }
}
