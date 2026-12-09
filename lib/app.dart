import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/conectividad/conectividad_providers.dart';
import 'core/error/failure.dart';
import 'core/sync/sync_providers.dart';
import 'core/theme/aviso_modo_oscuro.dart';
import 'core/theme/colores_colportaje.dart';
import 'core/theme/tema_colportaje.dart';
import 'features/agenda/presentation/providers/recordatorios_providers.dart';
import 'features/auth/domain/entities/destino_enlace_verificacion_usado.dart';
import 'features/auth/domain/entities/enlace_recuperacion.dart';
import 'features/auth/domain/entities/estado_cuenta.dart';
import 'features/auth/domain/entities/sesion.dart';
import 'features/auth/presentation/pages/cambiar_contrasena_temporal_page.dart';
import 'features/auth/presentation/pages/confirmar_recuperacion_password_page.dart';
import 'features/auth/presentation/pages/cuenta_asignada_page.dart';
import 'features/auth/presentation/pages/esperando_asignacion_page.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/auth/presentation/pages/preparacion_db_local_page.dart';
import 'features/auth/presentation/pages/revisando_cuenta_page.dart';
import 'features/auth/presentation/pages/verificacion_email_page.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/auth/presentation/providers/aviso_sesion_notifier.dart';
import 'features/auth/presentation/providers/baja_cuenta_providers.dart';
import 'features/auth/presentation/providers/contrasena_temporal_providers.dart';
import 'features/auth/presentation/providers/enlace_verificacion_usado_providers.dart';
import 'features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'features/auth/presentation/providers/preparacion_db_local_notifier.dart';
import 'features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'features/auth/presentation/providers/sesion_notifier.dart';
import 'features/auth/presentation/widgets/aviso_modulo_bloqueado.dart';
import 'features/cobranzas/presentation/providers/cobranzas_providers.dart'
    show correccionesRechazadasProvider;
import 'features/configuracion/presentation/pages/terminar_el_borrado_page.dart';
import 'features/configuracion/presentation/providers/nombre_cuenta_provider.dart';
import 'features/inicio/presentation/pages/inicio_page.dart';
import 'features/jornada/presentation/pages/jornadas_por_cerrar_page.dart';
import 'features/jornada/presentation/providers/jornadas_por_cerrar_providers.dart';
import 'features/mapa/presentation/providers/limpieza_notas_borradas_providers.dart';
import 'features/mapa/presentation/providers/pantallas_sobre_el_mapa.dart';
import 'features/mapa/presentation/providers/uniones_rechazadas_providers.dart';
import 'features/notificaciones/presentation/pages/pedido_permiso_notificaciones_page.dart';
import 'features/notificaciones/presentation/providers/alarmas_exactas_providers.dart';
import 'features/notificaciones/presentation/providers/conciliacion_recordatorios_providers.dart';
import 'features/notificaciones/presentation/providers/notificaciones_providers.dart';
import 'features/notificaciones/presentation/providers/push_remotas_providers.dart';
import 'features/notificaciones/presentation/providers/recordatorios_por_baja_providers.dart';
import 'features/notificaciones/presentation/providers/registro_token_push_providers.dart';
import 'features/notificaciones/presentation/widgets/aviso_push_en_app.dart';
import 'features/respaldo/presentation/pages/recuperacion_page.dart';
import 'features/respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import 'features/respaldo/presentation/providers/respaldo_automatico_providers.dart';
import 'features/tickets/presentation/providers/tickets_providers.dart';

/// Navegador raíz de la app — hace falta como referencia estable para poder navegar desde fuera
/// del árbol de widgets (el listener de deep link de verificación de email, más abajo), ya que
/// todavía no hay un router (`go_router` llega con el mapa en Sprint 5).
final navigatorKeyColportores = GlobalKey<NavigatorState>();

/// Avisa a la pantalla principal cuando vuelve a quedar arriba de la pila ([RouteAware]): ahí se
/// cierra el aviso de la cuenta que se restringió con algo abierto (#383).
final routeObserverColportores = RouteObserver<ModalRoute<void>>();

/// Raíz de la app. El router (go_router) llega con el mapa en Sprint 5; hasta entonces la
/// navegación es "hay sesión → pantalla principal (la jornada, HU-JOR-001), no hay → login".
class ColportoresApp extends ConsumerWidget {
  const ColportoresApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionProvider);
    // HU-AUTH-013 (seguimiento #806): la baja de la cuenta ya salió y la app se cerró antes de terminar
    // de borrar el teléfono. Se lee una vez, al abrir, de lo que `main.dart` leyó antes de la primera
    // pantalla.
    final borradoPorTerminar = ref.watch(borradoPorTerminarAlAbrirProvider);

    // HU-AUTH-007 (17-A02): la conexión se lee desde el arranque, en paralelo a la sesión. Si la
    // leyera recién el login, ya dibujado, el primer cuadro sería 17-A01 con el teléfono sin señal.
    ref.listen(conexionProvider, (previous, next) {});

    // HU-AUTH-002: si el deep link de verificación vuelve con un error (enlace vencido o ya
    // usado) mientras la app no está mostrando la pantalla de verificación — o ni siquiera
    // estaba abierta —, este es el único lugar que se entera, así que es el único lugar que
    // puede llevar al usuario ahí. `erroresVerificacionEmailProvider` es `keepAlive`: esto se
    // suscribe una sola vez por vida de la app (`ColportoresApp` es la raíz, siempre montada).
    ref.listen(erroresVerificacionEmailProvider, (previous, next) {
      if (next is! AsyncData<EventoVerificacionEmail>) return;
      unawaited(_resolverEnlaceUsado(context, ref));
    });

    // HU-AUTH-002 (issue #84): simétrico al listener de arriba, para el caso de éxito — el
    // enlace de verificación es válido y Supabase ya confirmó el email y creó la sesión. A
    // diferencia del caso de error, acá no hace falta esperar a `sesionProvider`: el evento en sí
    // ya es la prueba de que la sesión se acaba de crear (no hay ambigüedad de "enlace viejo" que
    // resolver, como sí la hay con `otp_expired`). Funciona igual en un arranque en frío: el deep
    // link se procesa durante `Supabase.initialize()`, antes de `runApp`, pero el intercambio de
    // código por sesión (red) tarda lo suficiente como para que este listener ya esté suscripto
    // cuando el evento llega.
    ref.listen(verificacionesExitosasProvider, (previous, next) {
      if (next is! AsyncData<EventoVerificacionEmail>) return;
      _navegarAVerificacion(context, EstadoVerificacionEmail.verificado);
    });

    // HU-AUTH-007: si la sesión vence o el servidor la revoca con la app abierta, `home:` pasa al
    // login, pero lo que estuviera apilado encima (configuración, otra pantalla) seguiría a la
    // vista: se vacía la pila para que se vea el login con el aviso.
    //
    // No en el arranque (#308): con el motivo del cierre guardado, el aviso se fija al terminar de
    // leer la sesión, y un enlace de recuperación o de verificación que llegó antes ya abrió su
    // pantalla; vaciar la pila la sacaría y gastaría el enlace. Mientras la sesión no se resolvió
    // ni una vez (el arranque), lo único apilado puede ser esa pantalla.
    ref.listen(avisoSesionProvider, (previous, next) {
      if (next == null) return;
      // El cierre sin conexión se completó (#856): es el mismo aviso con otro texto, no uno nuevo. Si
      // la persona está en el registro o recuperando la contraseña, vaciar la pila le tiraría lo que
      // tipeó; el login lo muestra cuando vuelva.
      if (previous is FailureCierreSesionSinConexion && next is FailureCierreSesionCompletado) {
        return;
      }
      if (!ref.read(sesionProvider).hasValue) return;
      navigatorKeyColportores.currentState?.popUntil((route) => route.isFirst);
    });

    // HU-AUTH-005: el enlace de recuperación de contraseña (válido o vencido) puede llegar con la
    // app en cualquier pantalla, o abriéndola. Mismo criterio que la verificación: este es el único
    // lugar que se entera. Si había una sesión iniciada, igual se muestra: el enlace es de la
    // cuenta de quien lo pidió, y al terminar se cierran todas las sesiones.
    ref.listen(enlacesRecuperacionProvider, (previous, next) {
      if (next case AsyncData(:final value)) _llevarAConfirmarRecuperacion(value.enlace);
    });

    return _RevisionAlVolver(
      child: MaterialApp(
        navigatorKey: navigatorKeyColportores,
        navigatorObservers: [routeObserverColportores, ref.read(pantallasSobreElMapaProvider)],
        title: 'Colportores',
        theme: temaClaro(),
        // #829: el tema oscuro se aplica solo cuando el teléfono está en modo oscuro (`themeMode`
        // sigue al sistema; no hay interruptor).
        darkTheme: temaOscuro(),
        // HU-NOT-003 (24C·08): el aviso de una push que llega con la app abierta va arriba de
        // cualquier pantalla, así que no puede ser parte de una. Igual el aviso «Modo oscuro en
        // desarrollo» (#829), que además deja el resto de la app debajo, sin taparla.
        builder: (context, child) => AvisoModoOscuroHost(
          child: AvisoPushEnAppHost(
            activo: sesion.value != null,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        // Solo la primera lectura de la sesión (arranque) pasa por la pantalla de carga. Un
        // «Entrar» en vuelo vuelve a poner `AsyncLoading`, pero con la sesión (nula) de antes: si
        // eso cambiara la pantalla, el login se desmontaba con la respuesta en camino y el aviso del
        // intento (contraseña incorrecta, sin conexión, 17-A02) se perdía; el botón ya muestra el
        // «Entrando…».
        //
        // Con la baja de la cuenta confirmada y el teléfono sin terminar de borrar (la sesión ya no
        // sirve y no se necesita), antes que cualquier otra pantalla: «Terminar el borrado», que no
        // pide conexión ni sesión (HU-AUTH-013).
        home: borradoPorTerminar != null
            ? TerminarElBorradoPage(borrado: borradoPorTerminar)
            : sesion.when(
                skipLoadingOnReload: true,
                loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
                error: (_, _) => const LoginPage(),
                data: (s) => s == null ? const LoginPage() : _Principal(sesion: s),
              ),
      ),
    );
  }
}

/// Un enlace de verificación llegó con `otp_expired` (Supabase no distingue «vencido» de «ya
/// usado»): decide qué mostrar según HU-AUTH-002 («"Vencido" vs "ya usado"») y navega.
///
/// Espera a que `sesionProvider` termine de resolver: en un arranque en frío desde el enlace,
/// Supabase ya procesó el deep link durante `Supabase.initialize()` (antes de `runApp`), pero
/// `sesionActual()` hace I/O real y puede seguir en `AsyncLoading` cuando este evento llega —
/// decidir en ese momento daría «no hay sesión» cuando la hay, solo que todavía no terminó de
/// leerse.
Future<void> _resolverEnlaceUsado(BuildContext context, WidgetRef ref) async {
  final resuelto = await ref.read(resolutorEnlaceVerificacionUsadoProvider.notifier).resolver();
  if (resuelto == null || !context.mounted) return;
  _navegarAVerificacion(context, switch (resuelto.destino) {
    DestinoEnlaceVerificacionUsado.yaVerificado => EstadoVerificacionEmail.yaVerificado,
    DestinoEnlaceVerificacionUsado.expirado => EstadoVerificacionEmail.expirado,
    DestinoEnlaceVerificacionUsado.noSabemos => EstadoVerificacionEmail.enlaceInutil,
  }, email: resuelto.email);
}

/// Lleva a [VerificacionEmailPage] en [estadoInicial], vaciando la pila hasta la raíz primero —
/// compartido por los dos listeners globales de deep link de verificación (error arriba, éxito en
/// [ColportoresApp.build]): en los dos casos la pantalla puede tener que aparecer encima de
/// cualquier otra que estuviera mostrándose (o de ninguna, en un arranque en frío).
void _navegarAVerificacion(
  BuildContext context,
  EstadoVerificacionEmail estadoInicial, {
  String email = '',
}) {
  if (!context.mounted) return;

  final navigator = navigatorKeyColportores.currentState;
  if (navigator == null) return;
  navigator.popUntil((route) => route.isFirst);
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => VerificacionEmailPage(email: email, estadoInicial: estadoInicial),
      ),
    ),
  );
}

/// HU-AUTH-007: cada vez que la app vuelve al frente, revisa si la sesión venció por inactividad
/// mientras estaba en segundo plano (el proceso pudo quedar vivo días sin red).
class _RevisionAlVolver extends ConsumerStatefulWidget {
  const _RevisionAlVolver({required this.child});

  final Widget child;

  @override
  ConsumerState<_RevisionAlVolver> createState() => _RevisionAlVolverState();
}

class _RevisionAlVolverState extends ConsumerState<_RevisionAlVolver> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(
      onResume: () {
        unawaited(ref.read(sesionProvider.notifier).revisarVigencia());
        // HU-AUTH-006 (#856): una revocación que quedó pendiente de un cierre sin señal se reintenta.
        ref.read(sesionProvider.notifier).alVolverAlFrente();
        // Las notificaciones pudieron activarse o apagarse en los ajustes del teléfono (HU-NOT-001).
        if (ref.read(notificacionesProvider.exists)) {
          unawaited(ref.read(notificacionesProvider.notifier).refrescar());
        }
      },
    );
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Con sesión, primero la DB local cifrada (HU-AUTH-009, #27): hasta que esté abierta, la pantalla
/// de preparación. Después, la pantalla principal depende del estado de la cuenta (HU-AUTH-008):
/// solo una cuenta activa ve los módulos de campo; las demás, la pantalla de espera con
/// Configuración. Es el único camino a los módulos de campo mientras no haya router (llega en
/// Sprint 5): el gate de deep links de la HU vive acá.
class _Principal extends ConsumerStatefulWidget {
  const _Principal({required this.sesion});

  final Sesion sesion;

  @override
  ConsumerState<_Principal> createState() => _PrincipalState();
}

class _PrincipalState extends ConsumerState<_Principal> with RouteAware {
  /// El colportor vio la pantalla de espera con la cuenta pendiente: si pasa a activa con la app
  /// abierta, antes de la pantalla principal se le muestra «Ya te asignaron» (vista 18, 18-A07).
  /// Una cuenta que ya llega activa (o suspendida y reactivada) entra directo.
  bool _vioPendiente = false;
  bool _mostrandoAsignada = false;

  /// La ruta de esta pantalla, a la que se suscribe el observador para saber cuándo vuelve a quedar
  /// arriba.
  ModalRoute<void>? _ruta;

  // En `dispose` ya no se puede usar el `context`: el mensajero se guarda antes.
  ScaffoldMessengerState? _mensajero;

  /// El aviso de la cuenta restringida, mientras está a la vista (#383).
  AvisoDeCuentaRestringida? _aviso;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mensajero = ScaffoldMessenger.of(context);
    final ruta = ModalRoute.of(context);
    if (ruta != _ruta) {
      if (_ruta != null) routeObserverColportores.unsubscribe(this);
      _ruta = ruta;
      if (ruta != null) routeObserverColportores.subscribe(this, ruta);
    }
  }

  @override
  void dispose() {
    routeObserverColportores.unsubscribe(this);
    _quitarAviso();
    _relojFranja?.cancel();
    super.dispose();
  }

  /// Baja la franja de «Listo, ya tenés tu contraseña» (vista 43 A·09) a los 6 s.
  Timer? _relojFranja;

  static const duracionFranjaContrasena = Duration(seconds: 6);

  /// Lo que tenía abierto ya se guardó o se cerró y la persona llega a la pantalla de su cuenta: el
  /// aviso de la restricción ya se lo dice esa pantalla (#383).
  @override
  void didPopNext() => _quitarAviso();

  /// Cierra el aviso de la cuenta restringida, si sigue a la vista: con «Entendido», animado.
  void _cerrarAviso() {
    final aviso = _aviso;
    if (aviso == null) return;
    _aviso = null;
    aviso.close();
  }

  /// Saca el aviso sin animación, después del cuadro en curso. Para cuando la persona llega a la
  /// pantalla de su cuenta o la pantalla se va: no se anima encima de la pantalla siguiente (un
  /// aviso a medio abrir que cambia de `Scaffold` desborda su propio alto mientras se anima), y
  /// tocar los avisos con el árbol bloqueado falla (con TalkBack el cierre es inmediato).
  void _quitarAviso() {
    final aviso = _aviso;
    final mensajero = _mensajero;
    if (aviso == null || mensajero == null) return;
    scheduleMicrotask(() {
      if (!identical(_aviso, aviso) || !mensajero.mounted) return;
      _aviso = null;
      mensajero.removeCurrentMaterialBanner();
    });
  }

  void _alCambiarEstado(AsyncValue<EstadoCuenta?>? anterior, AsyncValue<EstadoCuenta?> actual) {
    if (actual is! AsyncData<EstadoCuenta?>) return;
    final estado = actual.value;
    // La cuenta se restringió con la app abierta (la respuesta tardía de la consulta del arranque,
    // #383): la pantalla de su cuenta ya está debajo y aparece sola al volver. Si tiene algo
    // abierto (un formulario, una hoja, Configuración) lo termina y lo guarda, y mientras tanto se
    // le avisa por qué va a cambiar la pantalla; si no tiene nada abierto, esa pantalla es el aviso.
    if (estado != null &&
        !estado.accedeAModulosDeCampo &&
        (anterior?.value?.accedeAModulosDeCampo ?? false) &&
        Navigator.of(context).canPop()) {
      _cerrarAviso();
      final aviso = _aviso = avisarCuentaRestringida(context, estado, alCerrar: _cerrarAviso);
      unawaited(
        aviso.closed.then<void>((_) {
          if (identical(_aviso, aviso)) _aviso = null;
        }),
      );
    }
    if (estado == EstadoCuenta.activa && _vioPendiente) {
      setState(() {
        _vioPendiente = false;
        _mostrandoAsignada = true;
      });
    } else if (estado != null && !estado.accedeAModulosDeCampo) {
      // Volvió a pendiente o suspendida (el coordinador revirtió la asignación): sin transición.
      setState(() {
        _vioPendiente = estado == EstadoCuenta.pendienteAsignacion;
        _mostrandoAsignada = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Vista 43 (#861): con una contraseña temporal, «Cambiá tu contraseña» va antes que cualquier
    // otra pantalla y no se saltea. La base del primer ingreso se sigue preparando detrás (la
    // preparación es keepAlive y arranca con la sesión); el cambio re-envuelve su DEK.
    // La franja se pide desde esa pantalla: se escucha antes de decidir cuál se muestra.
    ref.listen(franjaContrasenaCambiadaProvider, (anterior, actual) {
      _relojFranja?.cancel();
      if (actual == null) return;
      _relojFranja = Timer(duracionFranjaContrasena, () {
        if (mounted) ref.read(franjaContrasenaCambiadaProvider.notifier).ocultar();
      });
    });
    final usuarioId = widget.sesion.usuarioId;
    // Mientras el servidor no contesta y el teléfono no lo sabe, «Verificando tu cuenta…»: ante la
    // duda no se entra (decisión del orquestador, 09/12, en #870).
    final paso = pasoContrasenaTemporal(ref, usuarioId);
    if (paso != PasoContrasenaTemporal.seguir) {
      ref.watch(preparacionDbLocalProvider);
      return CambiarContrasenaTemporalPage(usuarioId: usuarioId, paso: paso);
    }
    final pantalla = _pantalla(context);
    // Siempre el mismo armado, con o sin franja: si no, la pantalla de abajo perdería su estado al
    // irse la franja.
    return _ConFranjaContrasena(
      franja: ref.watch(franjaContrasenaCambiadaProvider),
      child: pantalla,
    );
  }

  Widget _pantalla(BuildContext context) {
    ref.watch(copiaNombreSesionProvider);
    // HU-NOT-001: se lee desde el arranque, mientras se prepara la DB, para que el pedido del
    // permiso (primer ingreso) aparezca sin un parpadeo de otra pantalla. Si no se puede leer, no se
    // pide nada: el estado en error o cargando sigue de largo.
    final pedirNotificaciones = ref.watch(
      notificacionesProvider.select((estado) => estado.value?.debePedir ?? false),
    );
    final preparacion = ref.watch(preparacionDbLocalProvider);
    if (preparacion is! DbLocalLista) return PreparacionDbLocalPage(estado: preparacion);
    // HU-SYNC-006 (vista 34): en un teléfono sin datos, con la base ya abierta, se ofrece traer el
    // respaldo de Drive antes de seguir; con datos o ya resuelto, no se ve. Va antes del motor de
    // sync: una recuperación reemplaza la base y no puede haber nada escuchándola.
    if (ref.watch(asistenteDeRecuperacionHabilitadoProvider)) {
      final recuperacion = ref.watch(recuperacionPendienteProvider);
      if (recuperacion.isLoading && !recuperacion.hasValue) return const _LeyendoElArranque();
      if (recuperacion.value ?? false) return const RecuperacionPage();
      // Después de recuperar puede haber jornadas abiertas con otra después: cada una pasa por «¿A qué
      // hora terminaste?» antes de llegar a Hoy (HU-JOR-002), nunca cerradas con la hora de ahora.
      final porCerrar = ref.watch(jornadasPorCerrarProvider(widget.sesion.usuarioId));
      if (porCerrar.isLoading && !porCerrar.hasValue) return const _LeyendoElArranque();
      if (porCerrar.value case final pendientes? when pendientes.isNotEmpty) {
        return JornadasPorCerrarPage(sesion: widget.sesion, pendientes: pendientes);
      }
    }
    // Con la DB abierta, el motor de sync escucha el ciclo de vida (#178): sube al volver al frente
    // y vacía lo crítico al irse al fondo.
    ref.watch(cicloDeVidaSyncProvider);
    // El respaldo en Drive al volver a la app y la verificación semanal (HU-SYNC-005, HU-SYNC-009).
    ref.watch(respaldoAlVolverProvider);
    // HU-SYNC-005 (#583): con Drive conectado queda programado el respaldo de la noche con la app
    // cerrada (03:00, Wi-Fi y cargando); al desconectar se saca.
    ref.watch(respaldoNocturnoProgramadoProvider);
    // HU-NOT-002: el recordatorio que se tocó (o que abrió la app) lleva al detalle de la visita.
    ref.watch(aperturasDesdeRecordatorioProvider);
    // HU-NOT-005: los recordatorios que sonaron con la app cerrada se guardan en el historial.
    ref.watch(conciliacionRecordatoriosProvider);
    // HU-NOT-003: las push remotas se guardan en el historial y, con la app al frente, se avisan.
    ref.watch(escuchaPushRemotasProvider);
    // HU-NOT-001 («Token FCM»): con el permiso dado, el token del teléfono sube al servidor y se
    // vuelve a subir si el sistema lo cambia.
    ref.watch(mantenerTokenPushProvider);
    // HU-NOT-002 («Aviso exacto»): el permiso «Alarmas y recordatorios» se lee al abrir y al volver a la
    // app, y si cambió se reprograman los recordatorios (exactos o no).
    ref.watch(reprogramacionPorAlarmasProvider);
    // HU-UBI-012: las notas de persona borradas hace más de 90 días se borran para siempre.
    ref.watch(limpiezaNotasBorradasProvider);
    // HU-UBI-006 (#679): una unión de duplicados que el servidor rechazó se deshace en el teléfono y el
    // par vuelve a «Posibles duplicados» con su aviso.
    ref.watch(unionesRechazadasProvider);
    // HU-COB-006 (vista 30 C, #587): una corrección de un cobro que el servidor rechazó devuelve el cobro a
    // como estaba y lo deja fijo, con el aviso que dice qué pasó.
    ref.watch(correccionesRechazadasProvider);
    // HU-VIS-002 («Agenda baja»): la agenda de una casa o un depto dados de baja no suena.
    ref.watch(recordatoriosPorBajaProvider);
    // HU-COB-007: las fotos de los tickets suben cuando hay red y el ticket ya llegó al servidor.
    ref.watch(colaDeSubidaDeFotosProvider);
    ref.listen(estadoCuentaProvider, _alCambiarEstado);
    final estado = ref.watch(estadoCuentaProvider);
    if (estado case AsyncData(value: EstadoCuenta.pendienteAsignacion)) _vioPendiente = true;
    // Primer ingreso, después de preparar el espacio seguro (vista 24, 24A·01): se pide una vez el
    // permiso de notificaciones, antes de la pantalla principal; con «Activar» o «Ahora no» sigue.
    if (pedirNotificaciones) return const PedidoPermisoNotificacionesPage();
    if (_mostrandoAsignada) {
      return CuentaAsignadaPage(onTerminar: () => setState(() => _mostrandoAsignada = false));
    }
    return switch (estado) {
      AsyncData(value: final e) when e == null || e.accedeAModulosDeCampo => InicioPage(
        sesion: widget.sesion,
      ),
      AsyncData(value: final e) => EsperandoAsignacionPage(estado: e),
      AsyncError(:final error) => EsperandoAsignacionPage(
        falla: error is Failure ? error : FailureInesperado(causa: error),
      ),
      // Consultando al entrar: con texto, y con un tope (15 s, en el caso de uso) pasado el cual
      // llega el `AsyncError(FailureSinConexion)` de arriba, con «Reintentar» y Configuración.
      _ => const RevisandoCuentaPage(),
    };
  }
}

/// Vista 43 A·09: la franja verde arriba de lo que sigue al cambio de la contraseña temporal, unos
/// 6 s (el lector de pantalla la lee).
class _ConFranjaContrasena extends StatelessWidget {
  const _ConFranjaContrasena({required this.franja, required this.child});

  final FranjaContrasenaCambiada? franja;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final franja = this.franja;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (franja != null) _franja(context, franja),
        // Con clave: al irse la franja, la pantalla de abajo conserva su estado.
        Expanded(
          key: const ValueKey('pantalla_bajo_la_franja'),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: franja != null,
            child: child,
          ),
        ),
      ],
    );
  }

  Widget _franja(BuildContext context, FranjaContrasenaCambiada franja) {
    final colores = context.colores;
    final estilo = Theme.of(context).textTheme.bodyMedium?.copyWith(color: colores.sobreExito);
    return Material(
      key: const Key('franja_contrasena_cambiada'),
      color: colores.exito,
      child: SafeArea(
        bottom: false,
        child: Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                ExcludeSemantics(child: Icon(Icons.check, color: colores.sobreExito, size: 20)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(TextosContrasenaTemporal.exito, style: estilo),
                      if (franja.conBaseLocal)
                        Text(TextosContrasenaTemporal.datosConservados, style: estilo),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Mientras se lee lo que decide la primera pantalla (si hay un respaldo para ofrecer, si quedó una
/// jornada abierta): un instante, con el círculo y el texto.
class _LeyendoElArranque extends StatelessWidget {
  const _LeyendoElArranque();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: CircularProgressIndicator(
        key: Key('leyendo_arranque'),
        semanticsLabel: 'Preparando tu espacio',
      ),
    ),
  );
}

/// Lleva a la pantalla de la contraseña nueva (o de enlace vencido) desde la raíz de la pila.
void _llevarAConfirmarRecuperacion(EnlaceRecuperacion enlace) {
  final navigator = navigatorKeyColportores.currentState;
  if (navigator == null) return;
  navigator.popUntil((route) => route.isFirst);
  unawaited(navigator.push(ConfirmarRecuperacionPasswordPage.ruta(enlace)));
}
