import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/envoltorio_dek.dart';
import '../../../respaldo/domain/entities/estado_respaldo_drive.dart';
import '../../../respaldo/domain/services/buscador_de_la_copia_de_la_llave.dart';
import '../../../respaldo/domain/services/servicio_recuperacion.dart';
import '../../../respaldo/presentation/providers/copia_de_la_llave_en_drive_providers.dart';
import '../../../respaldo/presentation/providers/recuperacion_pendiente_providers.dart';
import '../../../respaldo/presentation/providers/recuperacion_providers.dart';
import '../../../respaldo/presentation/providers/respaldo_drive_providers.dart';
import '../../domain/usecases/recuperar_base_con_la_copia_de_drive_use_case.dart';
import 'db_local_providers.dart';
import 'password_para_db_local.dart';
import 'preparacion_db_local_notifier.dart';
import 'sesion_notifier.dart';

// HU-AUTH-009, «Base cerrada» (vista 13, sección B; ADR-006, «La base que no abre»): el almacén seguro
// perdió la llave de la DB y también la copia que se abre con la contraseña. Los tres caminos, en
// orden: la copia de la llave que viaja con el respaldo de Drive, el último respaldo, y empezar de
// nuevo —solo con un sí—.

final recuperarBaseConLaCopiaDeDriveUseCaseProvider =
    Provider<RecuperarBaseConLaCopiaDeDriveUseCase>(
      (ref) => RecuperarBaseConLaCopiaDeDriveUseCase(
        ref.watch(dbLocalRepositoryProvider),
        ref.watch(vigenciaSesionProvider),
        ref.watch(turnoDbLocalProvider),
      ),
    );

/// En qué paso va «la base no abre» (vista 13, B·02 a B·11).
sealed class EstadoBaseCerrada {
  const EstadoBaseCerrada();
}

/// B·02: la base no abre; «Recuperar mis datos».
final class BaseCerradaNoAbre extends EstadoBaseCerrada {
  const BaseCerradaNoAbre();
}

/// B·03: buscando la copia de la llave en Drive (y, si no sirve, el respaldo).
final class BaseCerradaBuscando extends EstadoBaseCerrada {
  const BaseCerradaBuscando();
}

/// B·04: este teléfono no tiene permiso para leer el Drive: «Conectar con Google». [aviso] es por
/// qué no quedó conectado la última vez (canceló, otra falla); [conectando], la pantalla de Google
/// abierta.
final class BaseCerradaSinPermisoDeDrive extends EstadoBaseCerrada {
  const BaseCerradaSinPermisoDeDrive({this.aviso, this.conectando = false});

  final Failure? aviso;
  final bool conectando;
}

/// B·04 con el Drive de la persona en **otra** cuenta de Google que la de su respaldo (#847): en vez
/// de un aviso de error, la pantalla abre la hoja de la vista 16E («Esta no es la cuenta de tu
/// respaldo») con las dos cuentas. [cuenta] trae la de ahora y la anterior. Al elegir, sigue la
/// búsqueda de la copia.
final class BaseCerradaOtraCuentaDeDrive extends EstadoBaseCerrada {
  const BaseCerradaOtraCuentaDeDrive(this.cuenta);

  final DriveCuentaPorConfirmar cuenta;
}

/// B·05 y B·06: se encontró la copia; pide la contraseña. [error] va debajo del campo (B·06, o la
/// contraseña vacía); [abriendo], la contraseña se está probando.
final class BaseCerradaPideContrasena extends EstadoBaseCerrada {
  const BaseCerradaPideContrasena({this.error, this.abriendo = false});

  final Failure? error;
  final bool abriendo;
}

/// B·07: la copia abrió la base como estaba; «Seguir».
final class BaseCerradaAbierta extends EstadoBaseCerrada {
  const BaseCerradaAbierta();
}

/// B·08: la copia no sirve, pero hay un respaldo de [fecha]: «Restaurar el respaldo».
final class BaseCerradaRestaurar extends EstadoBaseCerrada {
  const BaseCerradaRestaurar(this.fecha, {this.restaurando = false});

  final DateTime fecha;
  final bool restaurando;
}

/// B·09 (y B·10, la hoja de confirmación encima): ni copia que sirva ni respaldo.
final class BaseCerradaSinRespaldo extends EstadoBaseCerrada {
  const BaseCerradaSinRespaldo({this.borrando = false});

  final bool borrando;
}

/// B·11: sin conexión para buscar la copia; «Reintentar». No se ofrece borrar.
final class BaseCerradaSinConexion extends EstadoBaseCerrada {
  const BaseCerradaSinConexion();
}

/// No está en el diseño: la búsqueda (o la apertura) falló por otra cosa; «Reintentar». [falla] es
/// la de la apertura de la base, si fue eso; sin ella, falló la búsqueda en Drive.
final class BaseCerradaFallo extends EstadoBaseCerrada {
  const BaseCerradaFallo([this.falla]);

  final Failure? falla;
}

/// «La base no abre» (HU-AUTH-009, «Base cerrada»; vista 13, B·02 a B·11).
///
/// 1. «Recuperar mis datos» busca en Drive **solo** las copias de la llave
///    ([BuscadorDeLaCopiaDeLaLlave]). Sin permiso, B·04; sin conexión, B·11.
/// 2. Con alguna copia, pide la contraseña (B·05) y prueba cada copia contra la base del teléfono
///    ([RecuperarBaseConLaCopiaDeDriveUseCase], nunca borra). Si abre, B·07; si la contraseña no abre
///    ninguna, B·06.
/// 3. Sin copias, o si ninguna abre la base, busca el respaldo (`ServicioRecuperacion.buscar`): con
///    uno, B·08 («Restaurar el respaldo» borra la base y sigue en la vista 34); sin respaldo, B·09.
///    Lo que borra pasa siempre por un sí: el botón de B·08, o la hoja de B·10.
///
/// Se descarta al salir de la pantalla (`autoDispose`): al volver a entrar, o si la app se cerró a
/// mitad de camino, arranca otra vez en B·02. Las copias y la contraseña viven solo acá, en memoria,
/// y se olvidan al descartarse; nunca van a un log.
class BaseCerradaNotifier extends Notifier<EstadoBaseCerrada> {
  /// Sube con cada búsqueda y al cerrar la sesión: lo que termina tarde de una vuelta anterior no
  /// pisa el estado nuevo.
  int _vuelta = 0;

  /// Hay una búsqueda, una apertura, una conexión o un borrado en curso. Es un campo y no solo el
  /// estado: corta el segundo toque aunque llegue antes de que se vuelva a dibujar.
  bool _ocupado = false;

  List<EnvoltorioDek> _copias = const [];

  /// La contraseña que abrió alguna copia (aunque su llave no abriera la base): «Restaurar el
  /// respaldo» la deja para preparar la base nueva sin volver a pedirla.
  String? _passwordProbada;

  @override
  EstadoBaseCerrada build() {
    // Otra sesión (o ninguna): lo de la anterior no cuenta.
    ref.watch(sesionProvider.select((s) => s.value?.usuarioId));
    ref.onDispose(_olvidar);
    _vuelta++;
    _ocupado = false;
    _olvidar();
    return const BaseCerradaNoAbre();
  }

  void _olvidar() {
    _copias = const [];
    _passwordProbada = null;
  }

  /// «Recuperar mis datos» (B·02), «Reintentar» (B·11 y el fallo) y la vuelta después de conectar
  /// Drive: busca la copia de la llave.
  Future<void> recuperar() async {
    if (_ocupado) return;
    _ocupado = true;
    final vuelta = ++_vuelta;
    try {
      state = const BaseCerradaBuscando();
      await _buscarLaCopia(vuelta);
    } finally {
      if (vuelta == _vuelta) _ocupado = false;
    }
  }

  Future<void> _buscarLaCopia(int vuelta) async {
    BusquedaDeLaCopia busqueda;
    try {
      busqueda = await ref.read(buscadorDeLaCopiaDeLaLlaveProvider).buscar();
    } on Object {
      busqueda = const CopiaBusquedaFallida();
    }
    if (!_sigue(vuelta)) return;
    switch (busqueda) {
      case CopiasDeLaLlaveEnDrive(:final copias) when copias.isNotEmpty:
        _copias = List.unmodifiable(copias);
        state = const BaseCerradaPideContrasena();
      case CopiasDeLaLlaveEnDrive():
        // No hay copia (o están todas dañadas): sigue el respaldo.
        await _buscarElRespaldo(vuelta);
      case CopiaSinPermisoDeDrive():
        final destino = await _sinPermisoDeDrive();
        if (!_sigue(vuelta)) return;
        state = destino;
      case CopiaSinConexion():
        state = const BaseCerradaSinConexion();
      case CopiaBusquedaFallida():
        state = const BaseCerradaFallo();
    }
  }

  /// «Conectar con Google» (B·04): como «Recuperar mi respaldo» (vista 34·02), sin el primer
  /// respaldo, que subiría un teléfono que no abre. Conectado, vuelve a buscar la copia.
  Future<void> conectarDrive() async {
    if (_ocupado || state is! BaseCerradaSinPermisoDeDrive) return;
    _ocupado = true;
    final vuelta = ++_vuelta;
    state = const BaseCerradaSinPermisoDeDrive(conectando: true);
    ResultadoConexionDrive resultado;
    try {
      // El estado de Drive cuelga de la sesión: se espera a tenerla para no abrir Google sin saber
      // de quién es la cuenta.
      await ref.read(sesionProvider.future);
      resultado = await ref
          .read(estadoRespaldoDriveProvider.notifier)
          .conectar(conPrimerRespaldo: false);
    } on Object {
      resultado = const DriveNoQuedoConectado(FailureDriveNoConectado());
    }
    if (!_sigue(vuelta)) return;
    _ocupado = false;
    switch (resultado) {
      case DriveQuedoConectado():
        await recuperar();
      case DriveNoQuedoConectado(falla: FailureSinConexion()):
        state = const BaseCerradaSinConexion();
      case DriveNoQuedoConectado(:final falla):
        state = BaseCerradaSinPermisoDeDrive(aviso: falla);
      case DriveQuedoEnOtraCuenta(:final estado):
        // Google devolvió otra cuenta que la del respaldo anterior: se la lleva a confirmar con
        // cuál sigue (16E), en vez de un aviso de error.
        state = BaseCerradaOtraCuentaDeDrive(estado);
      case DriveOcupado():
        state = const BaseCerradaSinPermisoDeDrive();
    }
  }

  /// Sin permiso para leer Drive: B·04, salvo que la cuenta de Drive esté por confirmar (otra cuenta
  /// de Google que la del respaldo anterior, #847): ahí se lleva a la hoja de 16E.
  Future<EstadoBaseCerrada> _sinPermisoDeDrive() async {
    try {
      final usuarioId = (await ref.read(sesionProvider.future))?.usuarioId;
      if (usuarioId != null) {
        final estado = await ref.read(respaldoDriveRepositoryProvider).estado(usuarioId);
        if (estado.fold<EstadoRespaldoDrive?>((_) => null, (e) => e)
            case final DriveCuentaPorConfirmar cuenta) {
          return BaseCerradaOtraCuentaDeDrive(cuenta);
        }
      }
    } on Object {
      // Sin poder mirarlo, B·04: «Conectar con Google» sigue sirviendo.
    }
    return const BaseCerradaSinPermisoDeDrive();
  }

  /// La hoja de 16E terminó con una cuenta elegida (la anterior o la nueva): sigue la búsqueda de la
  /// copia, ahora con el permiso de esa cuenta.
  Future<void> cuentaDeDriveElegida() async {
    if (_ocupado || state is! BaseCerradaOtraCuentaDeDrive) return;
    await recuperar();
  }

  /// La hoja de 16E se cerró sin elegir, o la persona desconectó el Drive: vuelve a B·04, donde
  /// «Conectar con Google» sigue a mano.
  void cuentaDeDriveSinElegir() {
    if (_ocupado || state is! BaseCerradaOtraCuentaDeDrive) return;
    state = const BaseCerradaSinPermisoDeDrive();
  }

  /// «Abrir mis datos» (B·05 y B·06): prueba [password] con cada copia contra la base del teléfono.
  Future<void> abrir(String password) async {
    if (_ocupado || state is! BaseCerradaPideContrasena) return;
    if (password.isEmpty) {
      state = const BaseCerradaPideContrasena(
        error: FailureValidacion(campos: {'password': 'Ingresá tu contraseña'}),
      );
      return;
    }
    _ocupado = true;
    final vuelta = ++_vuelta;
    try {
      state = const BaseCerradaPideContrasena(abriendo: true);
      Either<Failure, AperturaConLaCopiaDeDrive> resultado;
      try {
        resultado = await ref.read(recuperarBaseConLaCopiaDeDriveUseCaseProvider)(
          RecuperarBaseConLaCopiaDeDriveParams(copias: _copias, password: password),
        );
      } on Object {
        resultado = const Left(FailureInesperado());
      }
      if (!_sigue(vuelta)) return;
      switch (resultado) {
        case Right(value: AperturaConLaCopiaDeDrive.abierta):
          _olvidar();
          state = const BaseCerradaAbierta();
        case Right(value: AperturaConLaCopiaDeDrive.contrasenaNoAbre):
          state = const BaseCerradaPideContrasena(error: FailurePasswordNoAbreDatos());
        case Right(value: AperturaConLaCopiaDeDrive.ningunaAbreLaBase):
          _passwordProbada = password;
          await _buscarElRespaldo(vuelta);
        case Right(value: AperturaConLaCopiaDeDrive.ningunaSePuedeUsar):
          await _buscarElRespaldo(vuelta);
        case Left(value: final FailureValidacion falla):
          state = BaseCerradaPideContrasena(error: falla);
        case Left(value: FailureSesionCerrada()):
          // La sesión se cerró en el medio: la pantalla se va sola.
          state = const BaseCerradaNoAbre();
        case Left(value: final falla):
          state = BaseCerradaFallo(falla);
      }
    } finally {
      if (vuelta == _vuelta) _ocupado = false;
    }
  }

  /// La copia no sirve: ¿hay un respaldo para restaurar (B·08) o no (B·09)?
  Future<void> _buscarElRespaldo(int vuelta) async {
    BusquedaRespaldo busqueda;
    try {
      busqueda = await ref.read(servicioRecuperacionProvider).buscar();
    } on Object {
      busqueda = const BusquedaFallida();
    }
    if (!_sigue(vuelta)) return;
    _copias = const [];
    final siguiente = switch (busqueda) {
      RespaldoEncontrado(:final respaldo) => BaseCerradaRestaurar(respaldo.fecha),
      VariosRespaldosEnDrive(:final respaldos) when respaldos.isNotEmpty => BaseCerradaRestaurar(
        respaldos.map((r) => r.fecha).reduce((a, b) => a.isAfter(b) ? a : b),
      ),
      VariosRespaldosEnDrive() || SinRespaldoEnDrive() => const BaseCerradaSinRespaldo(),
      DriveSinPermiso() => await _sinPermisoDeDrive(),
      BusquedaSinConexion() => const BaseCerradaSinConexion(),
      BusquedaFallida() => const BaseCerradaFallo(),
    };
    if (_sigue(vuelta)) state = siguiente;
  }

  /// «Restaurar el respaldo» (B·08). Tocarlo es el sí: borra la base que no abre y prepara una nueva
  /// (con la contraseña que abrió la copia, si hubo; si no, la preparación la pide), y la app ofrece
  /// sola la recuperación del respaldo (vista 34, desde 34·03).
  Future<void> restaurar() async {
    final actual = state;
    if (_ocupado || actual is! BaseCerradaRestaurar) return;
    _ocupado = true;
    state = BaseCerradaRestaurar(actual.fecha, restaurando: true);
    // Se leen antes: al empezar de nuevo la pantalla se va y este notifier se descarta.
    final preparacion = ref.read(preparacionDbLocalProvider.notifier);
    final usuarioId = ref.read(sesionProvider).value?.usuarioId;
    if (usuarioId != null) {
      try {
        // Si una recuperación anterior quedó resuelta, la vista 34 no se volvería a ofrecer.
        await ref.read(recuperacionResueltaRepositoryProvider).desmarcarResuelta(usuarioId);
      } on Object catch (e) {
        AppLogger.instance.warn(
          LogModulo.backup,
          'BASE_CERRADA_RESTAURAR',
          'no se pudo quitar la marca de «resuelto»',
          {'error': e.runtimeType.toString()},
        );
      }
    }
    if (!ref.mounted) return;
    final password = _passwordProbada;
    if (password != null) ref.read(passwordParaDbLocalProvider).recordar(password);
    _olvidar();
    await preparacion.empezarDeNuevo();
    _volverSiSigueAcaVista();
  }

  /// «Sí, borrar y empezar de nuevo» (B·10): el sí de la hoja. Borra la base que no abre y prepara
  /// una nueva.
  Future<void> empezarDeNuevo() async {
    if (_ocupado || state is! BaseCerradaSinRespaldo) return;
    _ocupado = true;
    state = const BaseCerradaSinRespaldo(borrando: true);
    final preparacion = ref.read(preparacionDbLocalProvider.notifier);
    _olvidar();
    await preparacion.empezarDeNuevo();
    _volverSiSigueAcaVista();
  }

  /// «Seguir» (B·07): la preparación termina con la base ya abierta y la app sigue a «Hoy».
  Future<void> continuar() async {
    if (_ocupado || state is! BaseCerradaAbierta) return;
    _ocupado = true;
    await ref.read(preparacionDbLocalProvider.notifier).continuarConLaBaseAbierta();
    _volverSiSigueAcaVista();
  }

  /// Lo normal es que al terminar la preparación la pantalla ya no esté (y este notifier se haya
  /// descartado). Si la base volvió a no abrir, se arranca otra vez desde B·02.
  void _volverSiSigueAcaVista() {
    if (!ref.mounted) return;
    _vuelta++;
    _ocupado = false;
    state = const BaseCerradaNoAbre();
  }

  bool _sigue(int vuelta) => ref.mounted && vuelta == _vuelta;
}

/// `autoDispose`: vive mientras la pantalla de «la base no abre» está a la vista.
final baseCerradaProvider = NotifierProvider.autoDispose<BaseCerradaNotifier, EstadoBaseCerrada>(
  BaseCerradaNotifier.new,
);
