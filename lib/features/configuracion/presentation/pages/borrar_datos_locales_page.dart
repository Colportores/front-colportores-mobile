import 'dart:async';

import 'package:dartz/dartz.dart' show Either, Left, Unit;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../../core/usecases/use_case.dart';
import '../../../auth/domain/entities/resumen_datos_locales.dart';
import '../../../auth/domain/usecases/borrar_datos_locales_use_case.dart' show PasoBorrado;
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/providers/aviso_sesion_notifier.dart';
import '../../../auth/presentation/providers/borrado_providers.dart';
import '../../../auth/presentation/providers/sesion_notifier.dart';
import '../../../jornada/presentation/providers/jornada_providers.dart';
import '../../../sincronizacion/presentation/pages/sincronizacion_page.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../flujo_borrado.dart';
import '../widgets/confirmacion_final_borrado.dart';
import '../widgets/progreso_borrado.dart';
import '../widgets/resumen_borrado.dart';
import 'configuracion_page.dart' show colorEncabezado;

/// Configuración → Privacidad y datos → "Borrar datos locales" (HU-AUTH-010, vista 19).
///
/// Es el único flujo donde el colportor borra a propósito los datos del teléfono, así que **no
/// deja perder nada sin avisar**: con operaciones sin sincronizar (o sin poder contarlas) bloquea
/// el borrado y ofrece sincronizar. Después, dos casillas, una confirmación final a pantalla
/// completa (frase y contraseña) y el borrado con sus pasos. Si algo falla, lo dice con lo que
/// pasó de verdad: qué se borró y qué no.
///
/// **«Eliminar mi cuenta» (HU-AUTH-013) es esta misma pantalla** con [FlujoBorrado.eliminarCuenta]
/// (pedido E1 con la vista 19 como base): además da de baja la cuenta en el servidor, necesita
/// conexión y **nunca borra el teléfono si el servidor no confirmó la baja**.
class BorrarDatosLocalesPage extends ConsumerStatefulWidget {
  const BorrarDatosLocalesPage({
    super.key,
    this.flujo = FlujoBorrado.datosLocales,
    this.cuentaSuspendida = false,
  });

  final FlujoBorrado flujo;

  /// «Eliminar mi cuenta» de una cuenta suspendida (18·A06, HU-AUTH-013): con algo sin subir, no se
  /// ofrece «Sincronizar ahora» y el aviso dice por qué (seguimiento #806, QA de #807 P1).
  final bool cuentaSuspendida;

  static Route<void> ruta() =>
      MaterialPageRoute<void>(builder: (_) => const BorrarDatosLocalesPage());

  /// «Eliminar mi cuenta»: desde Configuración y desde la pantalla de la cuenta suspendida
  /// ([cuentaSuspendida]).
  static Route<void> rutaEliminarCuenta({bool cuentaSuspendida = false}) => MaterialPageRoute<void>(
    builder: (_) => BorrarDatosLocalesPage(
      flujo: FlujoBorrado.eliminarCuenta,
      cuentaSuspendida: cuentaSuspendida,
    ),
  );

  @override
  ConsumerState<BorrarDatosLocalesPage> createState() => _BorrarDatosLocalesPageState();
}

/// Textos literales de HU-AUTH-010 y de la vista 19 (los marcados «propuesta» no están en la HU ni
/// en el canvas: se confirman con Cristian).
abstract final class TextosBorrado {
  static const explicacion =
      'Borraremos todos los datos que tengas en este dispositivo y cerraremos tu sesión. Tu '
      'cuenta seguirá existiendo en nuestro sistema (puede ser reactivada si te asignan a una '
      'campaña nueva). Si querés eliminar definitivamente tu cuenta, contactá a tu coordinador '
      'para una baja administrativa.';
  static const encabezadoResumen = 'Esto se borra de este teléfono y no se puede deshacer:';
  static const datosDelSistema =
      'Los datos del sistema (estado de las ubicaciones, estadísticas) no se borran con esta '
      'acción.';
  static const limiteBorrado =
      'El archivo se pisa con ceros antes de borrarse. En la memoria del teléfono eso no garantiza '
      'que desaparezca físicamente; lo que sí lo protege es que siempre estuvo cifrado.';
  static const casillaSoloEsteTelefono =
      'Entiendo que solo se borran los datos de este teléfono. Mi coordinador conserva mis ventas.';
  static const casillaIrreversible = 'Entiendo que no se puede deshacer.';
  static const faltanCasillas = 'Marcá las dos casillas para continuar.';

  /// Aviso de lo que bloquea el borrado (artboard 02).
  static String pendientes(int n) => n == 1
      ? 'Tenés 1 operación sin sincronizar. Sincronizala antes de borrar los datos de este '
            'teléfono.'
      : 'Tenés $n operaciones sin sincronizar. Sincronizalas antes de borrar los datos de este '
            'teléfono.';
  static const leyendaBloqueo = '“Continuar” se habilita cuando no quedan operaciones pendientes.';
  static const noSePudieronContar = 'No se pudieron contar';

  /// Propuesta (el canvas dice «Podés seguir igual», que no va: decisión de Cristian del 29/09).
  static const reintentarConteo = 'Reintentá. Hasta poder contarlas, no se puede borrar.';

  /// Propuesta: lo que queda después de sincronizar y seguir con operaciones que no suben (las
  /// `INVALID` no se destraban sincronizando).
  static const quedanSinSubir =
      'Algunas operaciones no se pudieron subir. Las que tienen datos para corregir no se suben '
      'solas: revisalas y corregilas, y después volvé a sincronizar.';

  static const subtituloConfirmacion = 'Se cierra tu sesión y no se puede deshacer.';
  static const conservarDrive = 'No, conservar mi backup en Drive';
  static const borrarDrive = 'Sí, borrar también mi backup en Drive';
  static const confirmarFinal = 'Sí, borrar datos locales';
  static const fraseNoCoincide = 'El texto no coincide. Copialo tal cual.';
  static const ingresaPassword = 'Ingresá tu contraseña';
  static String passwordIncorrecta(int restantes) => restantes == 1
      ? 'Contraseña incorrecta. Te queda 1 intento.'
      : 'Contraseña incorrecta. Te quedan $restantes intentos.';
  static const sinConexion =
      'Sin conexión. La contraseña se valida en este teléfono y los datos se borran igual.';

  /// Con la copia de la llave caída y sin conexión (vista 13, 13C·07; HU-AUTH-010): «Necesitás
  /// conexión para borrar los datos locales.» (`mensajePara`).
  static const accionBorrarDatosLocales = 'borrar los datos locales.';
  static const sinConexionCopiaCaidaDetalle =
      'Mientras no confirmes tu contraseña, el teléfono no la puede revisar solo. Conectate y '
      'probá de nuevo.';

  /// Propuesta: sin nombre en la sesión no se puede armar la frase (falla cerrado, con qué hacer).
  static const sinFrase =
      'No pudimos preparar la confirmación porque no tenemos tu nombre en este teléfono. Cerrá '
      'sesión, volvé a entrar y probá de nuevo.';

  static const noCierresLaApp = 'No cierres la app.';
  static const driveSinConexion =
      'No pudimos borrar el backup remoto; intentalo más tarde desde Drive.';
  static const driveFallo =
      'Tus datos locales se eliminaron. No pudimos borrar el backup en Drive; eliminalo '
      'manualmente desde drive.google.com o reintentá.';

  /// Artboard 08, solo cuando es cierto: no se tocó nada.
  static const errorNoSeBorroNada = 'No se borró nada y tu sesión sigue abierta. Probá de nuevo.';

  /// Artboard 08 cuando el borrado pudo haber empezado: no se promete que no se borró nada.
  static const errorBorrado =
      'No pudimos terminar de borrar los datos de este teléfono. Reintentá.';
}

enum _Fase { resumen, confirmacion, borrando, fallaDrive, error }

class _BorrarDatosLocalesPageState extends ConsumerState<BorrarDatosLocalesPage> {
  _Fase _fase = _Fase.resumen;

  ResumenDatosLocales? _resumen;
  Failure? _falloResumen;
  bool _recontando = false;
  int _cargaActual = 0;

  bool _soloEsteTelefono = false;
  bool _irreversible = false;

  bool _sincronizando = false;
  String? _avisoSincronizacion;

  /// Después de sincronizar quedaron operaciones sin subir que no se destraban sincronizando
  /// (`INVALID`): el aviso suma «Ir al estado de sincronización».
  bool _hayRechazadas = false;

  /// Mientras se abre el estado de sincronización: un segundo toque no abre otra pantalla encima.
  bool _irando = false;

  bool _incluirDrive = false;
  PasoBorrado _paso = PasoBorrado.borrandoDatos;
  ResultadoBorradoDatosLocales? _resultado;
  late String _mensajeError = widget.flujo.errorBorrado;

  /// El borrado ya empezó y falló a mitad: el reintento no vuelve a contar pendientes.
  bool _yaEmpezo = false;

  /// «Eliminar mi cuenta»: el servidor ya confirmó la baja (el teléfono aún no terminó de borrarse).
  bool _bajaConfirmada = false;

  /// «Eliminar mi cuenta»: la falla de ahora no se arregla reintentando (el servidor la rechazó por
  /// una regla): se ofrece solo «Volver».
  bool _reintentable = true;

  /// La contraseña que se acaba de confirmar, solo mientras dura el flujo: la baja la usa para
  /// renovar una sesión que el servidor revocó. Nunca se muestra ni se loguea.
  String? _password;

  /// Sin conexión (solo se mira al eliminar la cuenta).
  bool _sinConexion = false;
  StreamSubscription<TipoConexion>? _escuchaConexion;

  @override
  void initState() {
    super.initState();
    if (widget.flujo.esBaja) unawaited(_escucharConexion());
    // Un borrado que ya empezó y falló a mitad (el usuario tocó «Volver» y reentró): la DB puede
    // estar cerrada y el conteo daría «no se pudo contar» sin salida. Se sigue en «terminar el
    // borrado», que es idempotente. Al eliminar la cuenta solo cuenta si **la baja ya se
    // confirmó**: un borrado de datos locales a medias no es una baja, y terminarlo como si lo
    // fuera cerraría la sesión con la cuenta viva.
    final empezado = ref.read(borradoEmpezadoProvider);
    if (empezado != null && (!widget.flujo.esBaja || empezado.bajaConfirmada)) {
      _yaEmpezo = true;
      _bajaConfirmada = empezado.bajaConfirmada;
      _incluirDrive = empezado.incluirBackupDrive;
      _fase = _Fase.error;
      return;
    }
    unawaited(_cargar());
  }

  @override
  void dispose() {
    _password = null;
    unawaited(_escuchaConexion?.cancel());
    super.dispose();
  }

  Future<void> _escucharConexion() async {
    final monitor = ref.read(monitorConectividadProvider);
    try {
      final actual = await monitor.actual();
      if (!mounted) return;
      setState(() => _sinConexion = actual == TipoConexion.sinConexion);
      _escuchaConexion = monitor.cambios.listen((c) {
        if (mounted) setState(() => _sinConexion = c == TipoConexion.sinConexion);
      });
    } on Object {
      // Sin saber, se asume conexión: si no hay, el pedido de la baja lo dice con su propio aviso.
    }
  }

  /// Cuenta lo que hay en el teléfono. Si llegan dos conteos seguidos, vale el último.
  Future<void> _cargar() async {
    final id = ++_cargaActual;
    setState(() {
      _recontando = true;
      _falloResumen = null;
    });
    Either<Failure, ResumenDatosLocales> r;
    try {
      r = await ref.read(obtenerResumenDatosLocalesUseCaseProvider)(const NoParams());
    } on Object catch (e) {
      // El caso de uso no lanza, pero «Revisando…» no puede quedar para siempre: sin conteo,
      // bloquea y deja reintentar.
      r = Left(FailureInesperado(causa: e));
    }
    if (!mounted || id != _cargaActual) return;
    setState(() {
      _recontando = false;
      r.fold((f) {
        // Sin conteo nuevo no se queda mostrando el viejo: sería un número que ya no es cierto.
        _falloResumen = f;
        _resumen = null;
      }, (resumen) => _resumen = resumen);
    });
  }

  Future<void> _sincronizar() async {
    if (_sincronizando) return;
    setState(() {
      _sincronizando = true;
      _avisoSincronizacion = null;
      _hayRechazadas = false;
    });
    Either<Failure, Unit> r;
    try {
      r = await ref.read(sincronizarAhoraUseCaseProvider)(const NoParams());
    } on Object {
      // «Sincronizando…» no puede quedar trabado: el botón vuelve a habilitarse con un aviso que
      // dice qué hacer.
      r = const Left(
        FailureServidor(
          mensaje:
              'No pudimos sincronizar ahora. Revisá tu conexión y probá de nuevo: no se perdió '
              'nada.',
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _sincronizando = false;
      _avisoSincronizacion = r.fold((f) => f.mensaje, (_) => null);
    });
    // Termine como termine, se vuelve a contar: lo que importa es lo que quedó.
    await _cargar();
    if (!mounted) return;
    final quedan = _resumen?.operacionesSinSincronizar;
    if (r.isRight() && quedan != null && quedan > 0) {
      setState(() {
        _avisoSincronizacion = TextosBorrado.quedanSinSubir;
        _hayRechazadas = true;
      });
    }
  }

  /// «Ir al estado de sincronización» (HU-SYNC-007): donde se corrigen las operaciones rechazadas.
  /// Al volver se cuenta de nuevo: lo corregido ya no bloquea.
  Future<void> _irASincronizacion() async {
    if (_irando) return; // Doble toque: una sola pantalla.
    _irando = true;
    try {
      await Navigator.of(context).push(SincronizacionPage.ruta());
    } finally {
      _irando = false;
    }
    if (!mounted || _fase != _Fase.resumen) return;
    unawaited(_cargar());
  }

  Future<void> _borrar({
    required bool incluirBackupDrive,
    required bool reintento,
    String? password,
  }) async {
    if (_fase == _Fase.borrando) return;
    if (password != null) _password = password;
    final baja = widget.flujo.esBaja;
    setState(() {
      _fase = _Fase.borrando;
      // Con la baja ya confirmada (reintento) no se vuelve a pedir: sigue el borrado del teléfono.
      _paso = baja && !reintento ? PasoBorrado.dandoDeBaja : PasoBorrado.borrandoDatos;
      _incluirDrive = incluirBackupDrive;
      _reintentable = true;
    });
    void alAvanzar(PasoBorrado paso) {
      if (!mounted) return;
      setState(() => _paso = paso);
    }

    final notifier = ref.read(sesionProvider.notifier);
    Either<Failure, ResultadoBorradoDatosLocales> resultado;
    try {
      resultado = baja
          ? await notifier.eliminarMiCuenta(
              incluirBackupDrive: incluirBackupDrive,
              password: _password,
              reintento: reintento,
              alAvanzar: alAvanzar,
            )
          : await notifier.borrarDatosLocales(
              incluirBackupDrive: incluirBackupDrive,
              reintento: reintento,
              alAvanzar: alAvanzar,
            );
    } on Object catch (e) {
      // Ninguna etapa debería lanzar (el dominio devuelve `Left`), pero la pantalla no puede
      // quedar en «Eliminando…» o «Borrando…» sin salida: se muestra como cualquier otra falla.
      // Con la baja ya confirmada, `_paso` lo dice y el reintento no la vuelve a pedir.
      resultado = Left(FailureInesperado(causa: e));
    }
    if (!mounted) return;
    _alTerminar(resultado);
  }

  void _alTerminar(Either<Failure, ResultadoBorradoDatosLocales> resultado) {
    resultado.fold(
      (falla) {
        if (widget.flujo.esBaja) {
          _alFallarLaBaja(falla);
          return;
        }
        if (falla is FailureBorradoConPendientes) {
          // Se sumó una operación entre el resumen y la confirmación: no se borró nada. Vuelve al
          // resumen, ya con el conteo nuevo y el bloqueo.
          setState(() {
            _fase = _Fase.resumen;
            _avisoSincronizacion = falla.mensaje;
          });
          unawaited(_cargar());
          return;
        }
        // Solo se promete que no se borró nada si no pudo empezar: la guarda del caso de uso.
        final nadaEmpezo = !_yaEmpezo && falla is FailureDatosLocalesIlegibles;
        // Que sobreviva a salir de la pantalla: al reentrar no hay que volver a contar.
        final empezado = ref.read(borradoEmpezadoProvider.notifier);
        if (nadaEmpezo) {
          empezado.limpiar();
        } else {
          empezado.marcar(incluirBackupDrive: _incluirDrive);
        }
        setState(() {
          _fase = _Fase.error;
          _yaEmpezo = !nadaEmpezo;
          _mensajeError = nadaEmpezo
              ? TextosBorrado.errorNoSeBorroNada
              : TextosBorrado.errorBorrado;
        });
      },
      (r) {
        // Lo local terminó de borrarse: ya no hay un borrado a medias que retomar.
        ref.read(borradoEmpezadoProvider.notifier).limpiar();
        // Si la jornada quedó en memoria (sin DB abierta, ver `jornadaLocalDataSourceProvider`),
        // sin esto el próximo login mostraría datos que la pantalla acaba de decir que se
        // borraron. Con la DB, borrarla ya se los llevó. Después del frame: en este, la pantalla de
        // jornada que está debajo reanuda sus providers mientras se reconstruye, y una
        // invalidación en el medio dispara un rebuild durante el build.
        final container = ProviderScope.containerOf(context, listen: false);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => container.invalidate(jornadaLocalDataSourceProvider),
        );
        if (r == ResultadoBorradoDatosLocales.completo) {
          _irAlLogin();
          return;
        }
        // Lo local ya se borró y no se restaura: de acá solo se reintenta Drive o se va al login.
        setState(() {
          _fase = _Fase.fallaDrive;
          _resultado = r;
          _yaEmpezo = true;
        });
      },
    );
  }

  /// «Eliminar mi cuenta» (HU-AUTH-013) que no terminó. Lo primero que hay que saber es si el
  /// servidor ya confirmó la baja: [_paso] llega a `borrandoDatos` solo después de confirmarla.
  void _alFallarLaBaja(Failure falla) {
    final confirmada = _paso != PasoBorrado.dandoDeBaja;
    if (!confirmada &&
        (falla is FailureBorradoConPendientes || falla is FailureBajaConPendientes)) {
      // Apareció algo sin subir entre el resumen y la confirmación (o el servidor lo vio): no se
      // pidió nada. Vuelve al resumen, ya con el conteo nuevo y el bloqueo.
      _password = null;
      setState(() {
        _fase = _Fase.resumen;
        _avisoSincronizacion = falla.mensaje;
      });
      unawaited(_cargar());
      return;
    }
    // Una regla del servidor (coordina una campaña, es administrador) o una sesión que no se
    // renueva no se arreglan reintentando: solo «Volver».
    final reintentable =
        confirmada ||
        !(falla is FailureBajaCoordinaCampania ||
            falla is FailureBajaAdministrador ||
            falla is FailureBajaSesionVencida);
    // La contraseña solo se guarda mientras todavía puede hacer falta.
    if (confirmada || !reintentable) _password = null;
    if (confirmada) {
      // La cuenta ya está dada de baja: que sobreviva a salir de la pantalla, y que reintentar no
      // vuelva a pedir la baja ni a contar un teléfono que puede estar a medio borrar.
      ref
          .read(borradoEmpezadoProvider.notifier)
          .marcar(incluirBackupDrive: _incluirDrive, bajaConfirmada: true);
    }
    setState(() {
      _fase = _Fase.error;
      _bajaConfirmada = confirmada;
      _yaEmpezo = confirmada;
      _reintentable = reintentable;
      _mensajeError = confirmada
          ? widget.flujo.errorBorrado
          : switch (falla) {
              FailureBajaSinConexion() ||
              FailureBajaNoConfirmada() ||
              FailureBajaSesionVencida() ||
              FailureBajaCoordinaCampania() ||
              FailureBajaAdministrador() => falla.mensaje,
              _ => widget.flujo.errorNoSeBorroNada,
            };
    });
  }

  /// La raíz ya muestra el login (la sesión es `null`); solo queda sacar esta pantalla.
  void _irAlLogin() {
    final navegador = Navigator.of(context);
    // Se sale de la pantalla de falla sin haber borrado el backup: el login lo recuerda (canvas).
    if (_fase == _Fase.fallaDrive) {
      ref.read(avisoSesionProvider.notifier).mostrar(const FailureBackupDriveNoBorrado());
    }
    navegador.popUntil((route) => route.isFirst);
  }

  void _alVolver(bool didPop, Object? resultado) {
    if (didPop) return;
    switch (_fase) {
      case _Fase.confirmacion:
        setState(() => _fase = _Fase.resumen);
      case _Fase.fallaDrive:
        _irAlLogin();
      case _Fase.resumen || _Fase.borrando || _Fase.error:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;
    final enBorrado = _fase == _Fase.borrando || _fase == _Fase.fallaDrive;

    // Mientras borra no se puede salir: el "atrás" dejaría el borrado corriendo sin nadie que
    // muestre cómo terminó. Con los datos ya borrados (falla de Drive) tampoco hay a dónde volver
    // que no sea el login.
    return PopScope(
      canPop: _fase == _Fase.resumen || _fase == _Fase.error,
      onPopInvokedWithResult: _alVolver,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (!enBorrado) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    key: const Key('borrar_datos_atras'),
                    tooltip: 'Volver',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _fase == _Fase.confirmacion
                      ? 'PRIVACIDAD Y DATOS · CONFIRMACIÓN FINAL'
                      : 'PRIVACIDAD Y DATOS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorEncabezado(theme, colores),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(
                    _fase == _Fase.confirmacion
                        ? widget.flujo.tituloConfirmacion
                        : widget.flujo.titulo,
                    style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                  ),
                ),
                const SizedBox(height: 12),
              ] else
                const SizedBox(height: 48),
              _cuerpo(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cuerpo() {
    final resumen = _resumen;
    return switch (_fase) {
      _Fase.resumen when resumen == null && _falloResumen == null => const _Cargando(
        key: Key('borrar_datos_cargando'),
      ),
      _Fase.resumen => ResumenBorrado(
        resumen: resumen,
        soloEsteTelefono: _soloEsteTelefono,
        irreversible: _irreversible,
        sincronizando: _sincronizando,
        recontando: _recontando,
        avisoSincronizacion: _avisoSincronizacion,
        onSoloEsteTelefono: (v) => setState(() => _soloEsteTelefono = v),
        onIrreversible: (v) => setState(() => _irreversible = v),
        onSincronizar: _sincronizar,
        onReintentarConteo: _cargar,
        onContinuar: () => setState(() => _fase = _Fase.confirmacion),
        flujo: widget.flujo,
        sinConexion: _sinConexion,
        cuentaSuspendida: widget.cuentaSuspendida,
        hayRechazadas: _hayRechazadas,
        onIrASincronizacion: () => unawaited(_irASincronizacion()),
      ),
      _Fase.confirmacion => ConfirmacionFinalBorrado(
        resumen: resumen!,
        // "Cancelar": no se borra nada y se vuelve a Configuración.
        onCancelar: () => Navigator.of(context).pop(),
        flujo: widget.flujo,
        onConfirmado: ({required incluirBackupDrive, required password}) => unawaited(
          _borrar(incluirBackupDrive: incluirBackupDrive, reintento: false, password: password),
        ),
      ),
      _Fase.borrando => BorrandoDatos(paso: _paso, flujo: widget.flujo),
      _Fase.fallaDrive => FallaBackupDrive(
        titulo: widget.flujo.tituloFallaDrive,
        mensaje: _resultado == ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion
            ? TextosBorrado.driveSinConexion
            : widget.flujo.driveFallo,
        reintentando: false,
        onReintentar: () => unawaited(_borrar(incluirBackupDrive: true, reintento: true)),
        onIrAlLogin: _irAlLogin,
      ),
      _Fase.error => ErrorAlBorrar(
        mensaje: _mensajeError,
        titulo: widget.flujo.tituloError,
        textoVolver: widget.flujo.textoVolver,
        reintentable: _reintentable,
        // Reintentar es seguro: el borrado es idempotente, y con la baja ya confirmada no se vuelve
        // a pedir.
        onReintentar: () => unawaited(
          _borrar(
            incluirBackupDrive: _incluirDrive,
            reintento: _yaEmpezo,
            // Un reintento sin la baja confirmada la pide de nuevo: hace falta la contraseña de
            // recién, si la sesión estaba vencida. Sin ella, no hay renovación.
            password: _bajaConfirmada ? null : _password,
          ),
        ),
        onVolver: () => Navigator.of(context).pop(),
      ),
    };
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 16),
        Text('Revisando los datos de este teléfono…', textAlign: TextAlign.center),
      ],
    ),
  );
}
