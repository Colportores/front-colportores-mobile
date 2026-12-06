import 'dart:async';
import 'dart:math' show min;

import 'package:dartz/dartz.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/database/database_providers.dart';
import '../../../../core/database/sesion_usuario_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/notificaciones/notificaciones_providers.dart';
import '../../../../core/sync/sync_providers.dart';
import '../../../../core/usecases/use_case.dart';
import '../../../tiles/domain/services/puertos_descarga.dart';
import '../../domain/entities/cierre_forzado.dart';
import '../../domain/entities/motivo_expiracion.dart';
import '../../domain/entities/resultado_cierre_sesion.dart';
import '../../domain/entities/resultado_registro.dart';
import '../../domain/entities/resumen_datos_locales.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/usecases/bloqueo_reenvio_verificacion_use_cases.dart';
import '../../domain/usecases/borrar_datos_locales_use_case.dart';
import '../../domain/usecases/cerrar_otras_sesiones_pendientes_use_case.dart';
import '../../domain/usecases/confirmar_password_use_case.dart';
import '../../domain/usecases/eliminar_mi_cuenta_use_case.dart';
import '../../domain/usecases/iniciar_sesion_use_case.dart';
import '../../domain/usecases/reenviar_verificacion_use_case.dart';
import '../../domain/usecases/registrar_usuario_use_case.dart';
import 'auth_providers.dart';
import 'aviso_sesion_notifier.dart';
import 'baja_cuenta_providers.dart';
import 'password_para_db_local.dart';
import 'recuperacion_password_providers.dart';
import 'reingreso_sesion_notifier.dart';

part 'sesion_notifier.g.dart';

/// Estado de sesión de la app. `null` = nadie logueado.
///
/// La UI observa `sesionProvider` (el generador quita el sufijo `Notifier`); los formularios
/// llaman a [iniciarSesion] y [cerrarSesion]. Sin lógica de negocio acá (vive en los use cases):
/// solo traducción a estado.
@Riverpod(keepAlive: true)
class SesionNotifier extends _$SesionNotifier {
  /// El generador lo construye sin argumentos; [logger] existe para que los tests lo inyecten,
  /// como en el resto del proyecto.
  SesionNotifier({AppLogger? logger}) : _log = logger ?? AppLogger.instance;

  final AppLogger _log;

  /// Cuenta las veces que cambió el cierre que vale: la persona lo resolvió (entró, se registró,
  /// cerró a propósito o borró los datos) o llegó otro fin de sesión que pasa a ser el del aviso.
  /// Lo que se guarda tras una espera lenta mira si cambió mientras esperaba (ver [_guardarCierre]).
  int _generacionCierre = 0;

  /// Cuánto se espera entre un reintento de la revocación pendiente y el siguiente (#856): crece a
  /// medida que fallan, y el último valor se repite. Con la señal que vuelve o la app que vuelve al
  /// frente se reintenta enseguida, sin esperar.
  static const esperasDeLaRevocacion = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 10),
    Duration(minutes: 15),
  ];

  /// Cancela el próximo reintento programado de la revocación pendiente, si lo hay.
  void Function()? _cancelarEsperaRevocacion;

  /// Cuántas veces seguidas falló el reintento de la revocación pendiente (elige la espera).
  int _intentosRevocacion = 0;

  /// Hay un reintento en vuelo: los disparos que llegan mientras tanto lo comparten.
  bool _revocacionEnCurso = false;

  /// El fin de sesión que llegó mientras `build()` todavía leía la sesión (#311): sin sesión
  /// publicada no hay a quién cerrarle ni login que avise, así que se atiende apenas termina.
  MotivoExpiracion? _vencimientoTemprano;

  @override
  Future<Sesion?> build() async {
    // HU-AUTH-007: la sesión puede terminar sin que el usuario lo pida (el servidor la revocó, o
    // la app volvió al frente después de 30 días sin red). Suscripto antes de leer la sesión.
    final expiraciones = ref
        .watch(observarExpiracionesSesionUseCaseProvider)(const NoParams())
        .listen((motivo) => unawaited(_alExpirar(motivo)));
    ref.onDispose(expiraciones.cancel);
    ref.onDispose(() => _cancelarEsperaRevocacion?.call());
    // HU-AUTH-006 («Logout sin conexión», #854): la revocación que un cierre sin señal dejó pendiente
    // «se reintenta sola cuando vuelve la conexión», aunque la persona no vuelva a entrar.
    ref.listen(conexionProvider, (_, nueva) {
      final conexion = nueva.value;
      if (conexion == null || conexion == TipoConexion.sinConexion) return;
      _reintentarRevocacionPendiente();
    });
    listenSelf((_, estado) {
      final motivo = _vencimientoTemprano;
      if (motivo == null || (estado.isLoading && !estado.hasValue)) return;
      _vencimientoTemprano = null;
      // Ya con la sesión (o su ausencia) publicada: es un fin de sesión como cualquier otro.
      scheduleMicrotask(() {
        if (ref.mounted) unawaited(_alExpirar(motivo));
      });
    });

    final resultado = await ref.watch(obtenerSesionActualUseCaseProvider)(const NoParams());
    _reintentarRevocacionPendiente();
    if (resultado case Left(value: final failure)) {
      final motivo = switch (failure) {
        FailureSesionExpiradaPorInactividad() => MotivoExpiracion.inactividad,
        FailureSesionRevocada() => MotivoExpiracion.revocada,
        _ => null,
      };
      if (motivo != null) {
        // Se descartó la sesión en este arranque: el motivo queda guardado para los que siguen
        // (decisión de Cristian, 07/10, #302). Si se corta antes de guardarlo, el próximo arranque
        // ve un login común: la sesión ya no está para volver a detectarlo.
        await _guardarCierre(motivo);
        await _avisarCierre(motivo);
      }
      return null;
    }
    final sesion = (resultado as Right<Failure, Sesion?>).value;
    if (sesion == null) {
      // Sin sesión y sin un cierre nuevo: puede quedar el de un arranque anterior que la persona
      // no resolvió entrando (sin señal, por ejemplo). El aviso de la vista 17 vale hasta que entra.
      final guardado = await ref.read(cierreForzadoRepositoryProvider).leer();
      if (guardado != null) {
        _log.info(LogModulo.auth, 'CIERRE_FORZADO_PENDIENTE', 'sigue sin resolverse el cierre', {
          'motivo': guardado.motivo.name,
        });
        await _avisarCierre(guardado.motivo);
      }
      return null;
    }
    // La sesión sigue en pie: un cierre guardado ya no corresponde (se cortó justo antes de
    // soltarla, o el servidor la volvió a aceptar). Una sesión restaurada también deja el correo:
    // cubre las cuentas que entraron antes de que se guardara.
    unawaited(_borrarCierre());
    unawaited(ref.read(ultimoCorreoRepositoryProvider).guardar(sesion.email));
    return sesion;
  }

  /// Guarda el motivo y la fecha del cierre que la persona no pidió, al lado del último correo:
  /// sin esto, el aviso de la vista 17 valdría solo en el arranque que lo detectó.
  ///
  /// Leer la fecha del reloj puede tardar (Keystore) y mientras tanto pueden pasar dos cosas: la
  /// persona resuelve el cierre (entra, se registra, cierra a propósito) o llega otro fin de sesión
  /// con otro motivo, cuyo aviso reemplaza al de este. En los dos casos el guardado se descarta: el
  /// borrado ya está pedido y guardar después lo desharía, dejando el motivo con la sesión abierta,
  /// y el que queda en disco tiene que ser el del aviso que se ve, no el de la lectura que termina
  /// última. Por eso cada llamada empieza invalidando las anteriores: se llama justo al fijar el
  /// aviso, sin esperas de por medio.
  ///
  /// Devuelve la generación de esta llamada (se guardara o no): mientras siga siendo la actual
  /// ([_generacionCierre]), el aviso, el saludo y el motivo que hay son los de este fin de sesión.
  Future<int> _guardarCierre(MotivoExpiracion motivo) async {
    final generacion = ++_generacionCierre;
    final fecha = await ref.read(relojSesionProvider).ahora();
    if (!ref.mounted || generacion != _generacionCierre) return generacion;
    await ref
        .read(cierreForzadoRepositoryProvider)
        .guardar(CierreForzado(motivo: motivo, fecha: fecha));
    return generacion;
  }

  /// Borra el motivo guardado del último cierre: todo borrado pasa por acá para que un guardado
  /// que sigue esperando el reloj (ver [_guardarCierre]) se entere.
  Future<void> _borrarCierre() {
    _generacionCierre++;
    return ref.read(cierreForzadoRepositoryProvider).borrar();
  }

  /// Sin sesión que leer (se descartó, ahora o en un arranque anterior): el saludo no tiene a quién
  /// nombrar, pero el correo de la última cuenta sí quedó guardado aparte (decisión de Cristian,
  /// 01/10). Deja el aviso de la vista 17 y el saludo del login.
  Future<void> _avisarCierre(MotivoExpiracion motivo) async {
    final correo = await ref.read(ultimoCorreoRepositoryProvider).leer();
    if (!ref.mounted) return;
    ref.read(avisoSesionProvider.notifier).mostrar(switch (motivo) {
      MotivoExpiracion.inactividad => const FailureSesionExpiradaPorInactividad(),
      MotivoExpiracion.revocada => const FailureSesionRevocada(),
    });
    ref
        .read(reingresoSesionProvider.notifier)
        .iniciar(DatosReingreso(motivo: motivo, email: correo));
  }

  /// La sesión venció o el servidor la revocó (HU-AUTH-007): de vuelta al login con el motivo.
  /// Es un cierre de sesión, no un borrado: la DB local se cierra con todo lo que tiene —incluido
  /// lo que falta sincronizar— y se vuelve a abrir al entrar de nuevo.
  ///
  /// Si llega mientras `build()` todavía lee la sesión (#311) no se atiende en el momento: la sesión
  /// que esa lectura devuelva ya habría terminado, y `habiaSesion` daría `false` con una sesión en
  /// camino (el aviso se quedaba puesto con la app abierta). Queda anotado y se atiende al
  /// publicarse el resultado, con la misma lógica que cualquier otro fin de sesión.
  Future<void> _alExpirar(MotivoExpiracion motivo) async {
    if (state.isLoading && !state.hasValue) {
      _vencimientoTemprano = motivo;
      _log.info(LogModulo.auth, 'SESION_FIN_FORZADO_TEMPRANO', 'se atiende al leer la sesión', {
        'motivo': motivo.name,
      });
      return;
    }
    final Failure aviso = switch (motivo) {
      MotivoExpiracion.inactividad => const FailureSesionExpiradaPorInactividad(),
      MotivoExpiracion.revocada => const FailureSesionRevocada(),
    };
    final sesion = state.value;
    final habiaSesion = sesion != null;
    _log.warn(LogModulo.auth, 'SESION_FIN_FORZADO', 'la sesión terminó sin logout', {
      'motivo': motivo.name,
      'habia_sesion': habiaSesion,
    });
    ref.read(avisoSesionProvider.notifier).mostrar(aviso);
    // Antes de cerrar: cuando `state` pase a `null`, el login ya tiene a quién saludar. Sin sesión
    // (un segundo aviso mientras se ve el login) no hay correo nuevo: se conserva el que ya estaba.
    if (habiaSesion) {
      ref
          .read(reingresoSesionProvider.notifier)
          .iniciar(
            DatosReingreso(motivo: motivo, email: state.value?.email, nombre: state.value?.nombre),
          );
    } else {
      final previo = ref.read(reingresoSesionProvider);
      final datos = DatosReingreso(motivo: motivo, email: previo?.email, nombre: previo?.nombre);
      ref.read(reingresoSesionProvider.notifier).iniciar(datos);
      // Sin sesión ni saludo previo (un fin de sesión temprano sin sesión guardada, #349): el correo
      // de la última cuenta, como lo pone el arranque siguiente.
      if (datos.email == null) unawaited(_completarCorreoDelSaludo(datos));
    }
    // Antes de soltar la sesión: si la app se corta en el medio, el próximo arranque todavía sabe
    // por qué (decisión de Cristian, 07/10, #302). Nunca lanza.
    final generacion = await _guardarCierre(motivo);
    if (sesion == null) return;
    // Desde acá, cada espera puede dejar atrás a la sesión que terminó (#347): otro fin de sesión
    // casi junto ya la cerró, o la persona ya volvió a entrar. Cerrar igual sería cerrar la sesión
    // nueva, viva, sin decir nada: se sigue solo si la que está es la misma.
    if (!_sigueAbierta(sesion, motivo, generacion)) return;
    await ref.read(expirarSesionUseCaseProvider)(motivo);
    if (!_sigueAbierta(sesion, motivo, generacion)) return;
    await _cerrarDbYSesion();
  }

  /// Pone el correo de la última cuenta en el saludo [datos] (el que `_alExpirar` acaba de fijar sin
  /// nadie a quien nombrar), con la misma lectura que hace el arranque siguiente (`_avisarCierre`).
  /// Solo si el saludo sigue siendo ese: si la persona entró mientras se leía (se limpió) o llegó
  /// otro fin de sesión (otro motivo), no se le vuelve a poner uno que ya no corresponde.
  Future<void> _completarCorreoDelSaludo(DatosReingreso datos) async {
    final correo = await ref.read(ultimoCorreoRepositoryProvider).leer();
    if (correo == null || !ref.mounted || ref.read(reingresoSesionProvider) != datos) return;
    ref
        .read(reingresoSesionProvider.notifier)
        .iniciar(DatosReingreso(motivo: datos.motivo, email: correo, nombre: datos.nombre));
  }

  /// `true` si [sesion] sigue siendo la sesión de la app: la misma instancia, no una igual. Entrar
  /// de nuevo (aunque sea con la misma cuenta) publica una sesión nueva, y un fin de sesión que
  /// quedó esperando no le corresponde (#347). Si ya no lo es, lo deja en el registro.
  ///
  /// Si hay una sesión nueva y [generacion] sigue siendo la actual, nadie retiró lo que este fin de
  /// sesión dejó puesto —el aviso, el saludo y el motivo guardado—: la sesión nueva no vino de
  /// «Entrar» ni de un registro, que lo retiran (`confirmarPassword`), y con la sesión abierta no
  /// corresponden (#347, revisión). Si la generación cambió, lo que hay es de otro fin de sesión
  /// que llegó después, o ya lo retiró quien entró o cerró: no se toca.
  bool _sigueAbierta(Sesion sesion, MotivoExpiracion motivo, int generacion) {
    if (!ref.mounted) return false;
    if (identical(state.value, sesion)) return true;
    final haySesionNueva = state.value != null;
    _log.info(LogModulo.auth, 'SESION_FIN_FORZADO_OBSOLETO', 'la sesión ya no es la que terminó', {
      'motivo': motivo.name,
      'hay_sesion_nueva': haySesionNueva,
    });
    if (haySesionNueva && generacion == _generacionCierre) unawaited(_retirarCierre());
    return false;
  }

  /// Devuelve el [Failure] si falló (para que el formulario lo muestre) o `null` si entró.
  Future<Failure?> iniciarSesion({required String email, required String password}) async {
    _olvidarPassword();
    state = const AsyncLoading();
    final resultado = await ref.read(iniciarSesionUseCaseProvider)(
      IniciarSesionParams(email: email, password: password),
    );

    return resultado.fold(
      (failure) {
        state = const AsyncData(null);
        return failure;
      },
      (sesion) {
        // Antes de publicar la sesión: publicarla dispara la preparación de la DB local, que
        // envuelve la DEK con esta contraseña (HU-AUTH-009, `PreparacionDbLocalNotifier`).
        ref.read(passwordParaDbLocalProvider).recordar(password);
        state = AsyncData(sesion);
        unawaited(ref.read(ultimoCorreoRepositoryProvider).guardar(sesion.email));
        // Entrar resuelve el cierre que la persona no pidió: el motivo guardado se borra.
        unawaited(_borrarCierre());
        // La cuenta entró: el candado y la espera de reenvío de su email ya no hacen falta (#325).
        unawaited(_olvidarReenvios({sesion.email, email}));
        ref.read(avisoSesionProvider.notifier).descartar();
        ref.read(reingresoSesionProvider.notifier).limpiar();
        // Entrar prueba que hay red: momento de revocar lo que un logout sin red dejó pendiente.
        _reintentarRevocacionPendiente();
        _cerrarOtrasSesionesPendientes(sesion.usuarioId);
        return null;
      },
    );
  }

  /// Registra una cuenta nueva (HU-AUTH-001/002, ver dartdoc de [RegistrarUsuarioUseCase]).
  ///
  /// A diferencia de [iniciarSesion], devuelve el `Either` completo en vez de solo el [Failure]:
  /// la página necesita distinguir error / éxito con sesión / éxito con verificación pendiente
  /// (sesión `null`), no solo si falló.
  Future<Either<Failure, ResultadoRegistro>> registrar({
    required String nombre,
    required String apellido,
    required String cedula,
    required String email,
    required String password,
    required bool aceptaTerminos,
    required bool aceptaTradeOffE2E,
  }) async {
    _olvidarPassword();
    state = const AsyncLoading();
    final resultado = await ref.read(registrarUsuarioUseCaseProvider)(
      RegistrarUsuarioParams(
        nombre: nombre,
        apellido: apellido,
        cedula: cedula,
        email: email,
        password: password,
        aceptaTerminos: aceptaTerminos,
        aceptaTradeOffE2E: aceptaTradeOffE2E,
      ),
    );

    return resultado.fold(
      (failure) {
        state = const AsyncData(null);
        return Left(failure);
      },
      (r) {
        if (r.sesion != null) ref.read(passwordParaDbLocalProvider).recordar(password);
        state = AsyncData(r.sesion);
        // Un registro que termina bien, con sesión o con la verificación del email pendiente,
        // deja atrás la cuenta anterior (decisión del 07/10, #308): el aviso de la vista 17 y su
        // motivo se borran y el último correo pasa a ser el de la cuenta nueva.
        unawaited(ref.read(ultimoCorreoRepositoryProvider).guardar(r.sesion?.email ?? r.email));
        unawaited(_borrarCierre());
        ref.read(avisoSesionProvider.notifier).descartar();
        ref.read(reingresoSesionProvider.notifier).limpiar();
        return Right(r);
      },
    );
  }

  /// Reenvía el email de verificación (HU-AUTH-002). No toca el estado de sesión: la cuenta sigue
  /// sin poder entrar hasta que el usuario confirme el correo, se reenvíe o no.
  Future<Failure?> reenviarVerificacion(String email) async {
    final resultado = await ref.read(reenviarVerificacionUseCaseProvider)(
      ReenviarVerificacionParams(email: email),
    );
    return resultado.fold((failure) => failure, (_) => null);
  }

  /// Cierra la sesión (HU-AUTH-006): revoca el JWT —o lo deja pendiente sin red—, borra la sesión
  /// guardada, cierra la DB y destruye la DEK en claro. Los datos del teléfono se conservan: el
  /// próximo login reabre todo. Borrarlos es [borrarDatosLocales] (HU-AUTH-010).
  ///
  /// Es todo o nada desde el punto de vista del usuario (#54):
  /// - `Left`: la sesión guardada no se pudo borrar. **No** se toca nada más: el usuario sigue
  ///   adentro, con la DB abierta, y la pantalla le ofrece reintentar. Resetear el estado acá haría
  ///   creer que salió cuando la sesión sigue en el teléfono.
  /// - `Right`: se cierra la DB y el estado pasa a `null` (la app vuelve al login). Si cerrar la
  ///   DB falla, ya lo loguea `DatabaseHelper` como `CLOSE_FAIL` y el usuario no puede hacer nada:
  ///   no se le muestra, y el estado se resetea igual.
  ///
  /// Si el use case **lanza** (no debería: el repositorio traduce todo a `Failure`), la DB se cierra
  /// igual, el estado se resetea y la excepción se propaga: deslogueado en pantalla con la DB
  /// abierta y la clave viva sería peor. Como la sesión se cierra igual, el correo de la última
  /// cuenta se borra igual (salvo con [conservarCorreo]).
  ///
  /// [avisarCierreSinConexion]: con `true`, si la revocación quedó pendiente (sin red) deja el aviso
  /// «Cerraste sesión…» en el login. Solo lo pide el cierre que el colportor inicia desde
  /// Configuración: otros flujos que cierran la sesión (recuperación de contraseña, preparación de
  /// la DB) tienen su propia pantalla y ese aviso no les corresponde.
  ///
  /// [conservarCorreo]: con `true`, el correo de la última cuenta queda guardado. Es para el cierre
  /// que la app hace sola y la colportora no pidió (el cambio de contraseña con el enlace de
  /// recuperación, HU-AUTH-005): el correo se borra solo cuando ella toca «Cerrar sesión» o borra
  /// los datos locales (decisión de Cristian, 01/10, y del orquestador, 02/10). El motivo del
  /// último cierre forzado (#302) sigue la misma regla: se borra con el correo.
  Future<Either<Failure, ResultadoCierreSesion>> cerrarSesion({
    bool avisarCierreSinConexion = false,
    bool conservarCorreo = false,
  }) async {
    final Either<Failure, ResultadoCierreSesion> resultado;
    // Con la sesión todavía válida: el servidor deja de mandarle avisos a este teléfono.
    await _retirarTokenPush();
    try {
      resultado = await ref.read(cerrarSesionUseCaseProvider)(const NoParams());
    } on Object catch (e, st) {
      _log.error(
        LogModulo.auth,
        'LOGOUT_FAIL',
        'el cierre de sesión falló; se cierra igual la DB local',
        const {},
        e,
        st,
      );
      // Antes de resetear el estado: cuando pasa a `null` el login ya no ve el correo.
      if (!conservarCorreo) await _borrarRastroDeLaCuenta();
      await _cerrarDbYSesion();
      rethrow;
    }

    if (resultado.isRight()) {
      // Cerrar a propósito: el correo de la última cuenta no se queda en el teléfono.
      if (!conservarCorreo) {
        await ref.read(ultimoCorreoRepositoryProvider).borrar();
        await _olvidarReenvios();
        await _retirarCierre();
      }
      // HU-AUTH-006, "Logout sin conexión": el login avisa que el cierre completo queda pendiente.
      if (avisarCierreSinConexion) {
        if (resultado case Right(value: ResultadoCierreSesion.revocacionPendiente)) {
          ref.read(avisoSesionProvider.notifier).mostrar(const FailureCierreSesionSinConexion());
        }
      }
      // La revocación quedó pendiente: aunque no cambie la conexión (un Wi-Fi sin salida que se arregla
      // solo), se reintenta sola con espera creciente (#856).
      if (resultado case Right(value: ResultadoCierreSesion.revocacionPendiente)) {
        _intentosRevocacion = 0;
        _programarReintentoDeLaRevocacion();
      }
      await _cerrarDbYSesion();
    }
    return resultado;
  }

  /// Al volver a la app (HU-AUTH-007): si la sesión pasó los 30 días sin actividad de red mientras
  /// la app estaba en segundo plano, se cierra como [MotivoExpiracion.inactividad], conservando la
  /// DB. La raíz de la app lo llama en cada `resumed`.
  Future<void> revisarVigencia() async {
    final sesion = state.value;
    if (sesion == null) return;
    // Sin descartar: si venció, la sesión se descarta recién en `_alExpirar`, después de comprobar
    // que sigue siendo esta. Descartarla en la lectura borraría la sesión nueva del teléfono.
    final resultado = await ref.read(revisarVigenciaSesionUseCaseProvider)(const NoParams());
    // La sesión pudo terminar mientras se leía (por el stream, o porque la persona cerró) y hasta
    // haber una nueva (#347): avisar ahora de un segundo motivo taparía el verdadero, dejaría el
    // aviso tras un cierre a propósito o cerraría la sesión a la que la persona acaba de entrar.
    if (!ref.mounted || !identical(state.value, sesion)) return;
    if (resultado case Left(value: FailureSesionExpiradaPorInactividad())) {
      await _alExpirar(MotivoExpiracion.inactividad);
    }
  }

  /// Borra los datos del teléfono y cierra la sesión (HU-AUTH-010). Mismo contrato que
  /// [cerrarSesion]: con `Left` (el borrado falló, o la sesión guardada no se pudo borrar) el
  /// estado **no** se toca — el usuario sigue adentro y la pantalla ofrece reintentar.
  ///
  /// [reintento] y [alAvanzar]: ver `BorrarDatosLocalesParams`.
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrarDatosLocales({
    required bool incluirBackupDrive,
    bool reintento = false,
    void Function(PasoBorrado paso)? alAvanzar,
  }) async {
    // Con la sesión todavía válida (el borrado la cierra): lo mismo que al cerrar sesión.
    await _retirarTokenPush();
    final resultado = await ref.read(borrarDatosLocalesUseCaseProvider)(
      BorrarDatosLocalesParams(
        incluirBackupDrive: incluirBackupDrive,
        reintento: reintento,
        alAvanzar: alAvanzar,
      ),
    );
    if (resultado.isRight()) await _despuesDeBorrarTodo();
    return resultado;
  }

  /// Lo que queda por hacer cuando el teléfono ya se borró y la sesión se cerró: olvidar lo que la
  /// app recuerda de la cuenta y volver al login.
  Future<void> _despuesDeBorrarTodo() async {
    try {
      _olvidarPassword();
      await ref.read(ultimoCorreoRepositoryProvider).borrar();
      // El borrado de datos ya vació la clave del almacén seguro; esto cubre el repositorio.
      await _olvidarReenvios();
      await _retirarCierre();
    } on Object catch (e) {
      // El teléfono ya se borró y la sesión se cerró: que esto falle no puede dejar a la persona
      // adentro de una app sin datos. Se vuelve al login igual.
      _log.warn(LogModulo.auth, 'DESPUES_BORRADO_FAIL', 'no se pudo olvidar lo recordado', {
        'tipo': e.runtimeType.toString(),
      });
    } finally {
      state = const AsyncData(null);
    }
  }

  /// «Eliminar mi cuenta» (HU-AUTH-013): da de baja la cuenta en el servidor y, solo con la baja
  /// confirmada, borra el teléfono y cierra la sesión. Mismo contrato que [borrarDatosLocales]: con
  /// `Left` el estado **no** se toca — la persona sigue adentro y la pantalla ofrece reintentar.
  ///
  /// [password] es la que la persona acaba de confirmar: si el servidor ya no acepta la sesión (se
  /// revocó, como la de una cuenta suspendida), con ella se vuelve a entrar una vez y se reintenta
  /// el pedido. No se guarda ni se loguea.
  ///
  /// [reintento] y [alAvanzar]: ver `EliminarMiCuentaParams`.
  Future<Either<Failure, ResultadoBorradoDatosLocales>> eliminarMiCuenta({
    required bool incluirBackupDrive,
    String? password,
    bool reintento = false,
    void Function(PasoBorrado paso)? alAvanzar,
  }) async {
    Future<Either<Failure, ResultadoBorradoDatosLocales>> pedir() =>
        ref.read(eliminarMiCuentaUseCaseProvider)(
          EliminarMiCuentaParams(
            incluirBackupDrive: incluirBackupDrive,
            reintento: reintento,
            alAvanzar: alAvanzar,
          ),
        );

    var resultado = await pedir();
    final sesionVencida = resultado.fold((f) => f is FailureBajaSesionVencida, (_) => false);
    if (sesionVencida && !reintento && password != null) {
      // Una sola vez: si la contraseña tampoco renueva la sesión, se queda con la falla original.
      if (await confirmarPassword(password) == null) resultado = await pedir();
    }
    if (resultado.isRight()) await _despuesDeBorrarTodo();
    return resultado;
  }

  /// Confirma la contraseña de la cuenta que tiene la sesión, contra el servidor, para proteger la
  /// DB local con ella (HU-AUTH-009, revisión del PR #130: una sesión restaurada no la tiene). Es
  /// un login con el mismo email: si sale bien, la sesión pasa a ser la nueva (el mismo usuario) y
  /// la contraseña queda para la preparación. Si falla, **no** toca la sesión: devuelve el
  /// [Failure] (contraseña incorrecta, sin red) para mostrarlo en el formulario.
  ///
  /// La sesión restaurada se revoca en el servidor, best-effort y sin esperarla (N3, ver
  /// `ConfirmarPasswordUseCase`): si no se puede, la preparación sigue igual.
  Future<Failure?> confirmarPassword(String password) async {
    final actual = state.value;
    if (actual == null) return const FailureSesionCerrada();
    final resultado = await ref.read(confirmarPasswordUseCaseProvider)(
      ConfirmarPasswordParams(sesion: actual, password: password),
    );
    return resultado.fold((falla) => falla, (sesion) {
      if (sesion.usuarioId != actual.usuarioId) {
        // No debería pasar (mismo email), pero una sesión de otro usuario nunca se cuela acá.
        return const FailureCredencialesInvalidas();
      }
      ref.read(passwordParaDbLocalProvider).recordar(password);
      state = AsyncData(sesion);
      return null;
    });
  }

  /// La contraseña del login deja de hacer falta: se cerró la sesión o empieza otro ingreso
  /// (revisión del PR #130). Acá y no en la preparación de la DB, que puede no estar escuchando.
  void _olvidarPassword() => ref.read(passwordParaDbLocalProvider).olvidar();

  /// Borra el correo de la última cuenta y el motivo del último cierre forzado (y retira su aviso)
  /// cuando el cierre ya está fallando: nada de lo que pase acá puede tapar el error original ni
  /// dejar la DB abierta, y que falle uno no salta al otro.
  Future<void> _borrarRastroDeLaCuenta() async {
    try {
      await ref.read(ultimoCorreoRepositoryProvider).borrar();
    } on Object {
      _log.warn(LogModulo.auth, 'ULTIMO_CORREO_BORRAR', 'no se pudo borrar el último correo');
    }
    await _olvidarReenvios();
    try {
      await _retirarCierre();
    } on Object {
      _log.warn(LogModulo.auth, 'CIERRE_FORZADO_BORRAR', 'no se pudo borrar el motivo del cierre');
    }
  }

  /// Retira el aviso de «Sesión vencida» y el saludo del login cuando la persona cierra sesión a
  /// propósito o borra los datos del teléfono (#349): el fin de sesión que los fijó pudo llegar
  /// justo antes y seguir esperando el reloj (Keystore lento) para guardar su motivo, y a esa
  /// altura ya no corresponden (HU-AUTH-007: «Si en el medio la persona cerró sesión a propósito,
  /// no queda aviso ni motivo»). Va antes de dejar el aviso propio del cierre sin conexión, que no
  /// es este. Se usa a través de [_retirarCierre].
  void _retirarAvisoDelCierre() {
    ref.read(avisoSesionProvider.notifier).descartar();
    ref.read(reingresoSesionProvider.notifier).limpiar();
  }

  /// Retira todo lo que dejó un fin de sesión: el aviso, el saludo y el motivo guardado. El orden
  /// es lo que importa: el aviso se retira y la generación sube —lo que invalida el guardado de un
  /// fin de sesión que sigue esperando al reloj, ver [_guardarCierre]— en el mismo instante, sin
  /// una espera de por medio. Con una espera (borrar el correo, olvidar los reenvíos) entre una
  /// cosa y la otra, un fin de sesión que llega ahí deja el motivo en disco aunque el aviso ya se
  /// haya retirado, y el arranque siguiente avisa tras un cierre a propósito (revisión del PR #368).
  /// Por eso va **al final** de las limpiezas con espera, y su propia espera es solo el borrado.
  Future<void> _retirarCierre() {
    _retirarAvisoDelCierre();
    return _borrarCierre();
  }

  /// Olvida lo que el teléfono recuerda del reenvío del email de verificación (HU-AUTH-002, #325):
  /// el de las direcciones de [correos] o, sin ellas, todo (cerrar la sesión a propósito, como el
  /// último correo y el motivo del cierre: ningún correo queda en el teléfono más allá de su hora).
  /// Nunca lanza: tapar el error de un cierre que ya está fallando sería peor.
  Future<void> _olvidarReenvios([Set<String>? correos]) async {
    try {
      final repositorio = ref.read(bloqueoReenvioVerificacionRepositoryProvider);
      if (correos == null) {
        await repositorio.olvidarTodo();
      } else {
        for (final correo in {for (final c in correos) correoParaBloqueo(c)}) {
          if (correo.isNotEmpty) await repositorio.olvidar(correo);
        }
      }
    } on Object {
      _log.warn(LogModulo.auth, 'VERIFICACION_BLOQUEO_OLVIDAR', 'no se pudo olvidar el reenvío');
    }
  }

  /// Cuánto espera el cierre al ciclo de sync en curso antes de cerrar la DB (HU-AUTH-006, «Edge -
  /// logout en medio de un sync activo»).
  static const _esperaSyncActivo = Duration(seconds: 5);

  /// El ciclo de sync que está corriendo usa la DB: se lo espera hasta [_esperaSyncActivo] para que
  /// termine solo; si el tiempo vence, la DB se cierra igual (lo que no subió sigue en la cola
  /// como `PENDING`/`IN_FLIGHT` y se retoma al volver a entrar, sin perder nada: el servidor
  /// deduplica por `client_op_id`). Si no hay motor armado no hay nada que esperar, y mirarlo no
  /// lo arma. Nunca frena el cierre: cualquier falla del ciclo va al log.
  Future<void> _esperarSyncActivo() async {
    if (!ref.read(motorSyncProvider.exists)) return;
    try {
      await ref.read(motorSyncProvider)?.settled.timeout(_esperaSyncActivo);
    } on TimeoutException {
      _log.warn(
        LogModulo.sync,
        'LOGOUT_SYNC_TIMEOUT',
        'el ciclo de sync no terminó en ${_esperaSyncActivo.inSeconds} s; se cierra la DB igual',
      );
    } on Object catch (e, st) {
      _log.error(
        LogModulo.sync,
        'LOGOUT_SYNC_FAIL',
        'el ciclo de sync falló mientras se cerraba la sesión',
        const {},
        e,
        st,
      );
    }
  }

  /// HU-NOT-001 («Token FCM»): le dice al servidor que este teléfono ya no recibe los avisos de la
  /// cuenta. Tarda como mucho unos segundos y nunca lanza: un cierre de sesión no puede quedar
  /// colgado ni fallar por esto.
  Future<void> _retirarTokenPush() async {
    try {
      await ref.read(retiroTokenPushProvider)();
    } on Object catch (e) {
      _log.info(LogModulo.push, 'TOKEN_PUSH_RETIRAR', 'no se pudo vaciar el token de push', {
        'tipo': e.runtimeType.toString(),
      });
    }
  }

  Future<void> _cerrarDbYSesion() async {
    await _esperarSyncActivo();
    _olvidarPassword();
    // El nombre del usuario no se queda en el teléfono (#243). Antes de cerrar la DB; si falla, el
    // cierre sigue igual: la copia está cifrada y la próxima sesión la pisa o la ignora (se lee por
    // usuario).
    try {
      await ref.read(sesionUsuarioLocalDataSourceProvider)?.borrar();
    } on Object {
      _log.warn(LogModulo.db, 'NOMBRE_BORRADO_FAIL', 'no se pudo borrar la copia del nombre');
    }
    try {
      await ref.read(dbLocalProvider.notifier).cerrar();
    } on Object {
      // Ya logueado por `DatabaseHelper` (`CLOSE_FAIL`); la clave se destruye igual.
    } finally {
      state = const AsyncData(null);
    }
  }

  /// Best-effort: un logout sin red dejó la revocación del JWT pendiente (HU-AUTH-006). Sin red
  /// sigue pendiente y no se avisa — el usuario no puede hacer nada con eso.
  void _reintentarRevocacionPendiente() => unawaited(_intentarRevocacion());

  /// Reintenta ahora la revocación pendiente. Con un `Left` (sin señal, el servidor que falla un
  /// rato, el almacén que no se pudo leer) deja otro intento programado con una espera creciente
  /// ([esperasDeLaRevocacion]): «cuando vuelve la conexión» no siempre es un cambio de tipo de
  /// conexión que la app pueda ver (un Wi-Fi sin salida que se arregla solo) (#856). Con un `Right`,
  /// no queda nada pendiente: se apaga la espera, y si el login está mostrando el aviso de «se va a
  /// cerrar por completo cuando haya conexión», pasa a decir que ya se cerró.
  Future<void> _intentarRevocacion() async {
    if (_revocacionEnCurso) return;
    _revocacionEnCurso = true;
    _cancelarEsperaRevocacion?.call();
    _cancelarEsperaRevocacion = null;
    Either<Failure, Unit> resultado;
    try {
      resultado = await ref.read(reintentarRevocacionPendienteUseCaseProvider)(const NoParams());
    } on Object catch (e) {
      // El repositorio traduce todo a `Failure`; si aun así lanza, la pendiente sigue y se reintenta.
      _log.warn(LogModulo.auth, 'REVOCACION_REINTENTO_FAIL', 'el reintento lanzó', {
        'tipo': e.runtimeType.toString(),
      });
      resultado = const Left(FailureInesperado());
    } finally {
      _revocacionEnCurso = false;
    }
    if (!ref.mounted) return;
    if (resultado.isRight()) {
      _intentosRevocacion = 0;
      if (ref.read(avisoSesionProvider) is FailureCierreSesionSinConexion) {
        ref.read(avisoSesionProvider.notifier).mostrar(const FailureCierreSesionCompletado());
      }
      return;
    }
    _programarReintentoDeLaRevocacion();
  }

  /// Deja programado el próximo reintento, con la espera que toca, y reemplaza al que hubiera.
  void _programarReintentoDeLaRevocacion() {
    _cancelarEsperaRevocacion?.call();
    final espera =
        esperasDeLaRevocacion[min(_intentosRevocacion, esperasDeLaRevocacion.length - 1)];
    _intentosRevocacion++;
    _cancelarEsperaRevocacion = ref.read(esperaRevocacionProvider)(
      espera,
      _reintentarRevocacionPendiente,
    );
  }

  /// La app volvió al frente (`resumed`): si hay una revocación pendiente, se reintenta ya, sin
  /// esperar a la próxima espera programada (#856).
  void alVolverAlFrente() => _reintentarRevocacionPendiente();

  /// Best-effort: si al cambiar la contraseña no se pudieron cerrar las sesiones de los otros
  /// teléfonos, entrar con la nueva lo reintenta (#542), solo si entra esa cuenta. La sesión de este teléfono no se toca.
  void _cerrarOtrasSesionesPendientes(String usuarioId) => unawaited(
    ref.read(cerrarOtrasSesionesPendientesUseCaseProvider)(
      CerrarOtrasSesionesPendientesParams(usuarioId: usuarioId),
    ),
  );
}
