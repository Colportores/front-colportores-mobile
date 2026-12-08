import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/usecases/copia_de_la_llave_use_cases.dart';
import 'db_local_providers.dart';
import 'password_para_db_local.dart';
import 'sesion_notifier.dart';

// HU-AUTH-009, «Copia llave» (vista 13, sección C): la DB abre pero la copia de la llave —el envoltorio
// por contraseña— falta o está dañada. «Hoy» lo avisa con una franja («Confirmar ahora») que abre una
// hoja para confirmar la contraseña; nunca impide trabajar.

final revisarCopiaDeLaLlaveUseCaseProvider = Provider<RevisarCopiaDeLaLlaveUseCase>(
  (ref) => RevisarCopiaDeLaLlaveUseCase(
    ref.watch(dbLocalRepositoryProvider),
    ref.watch(turnoDbLocalProvider),
  ),
);

final rehacerCopiaDeLaLlaveUseCaseProvider = Provider<RehacerCopiaDeLaLlaveUseCase>(
  (ref) => RehacerCopiaDeLaLlaveUseCase(
    ref.watch(dbLocalRepositoryProvider),
    ref.watch(turnoDbLocalProvider),
  ),
);

/// Cómo va la copia de la llave de la DB abierta.
final class EstadoCopiaDeLaLlave {
  const EstadoCopiaDeLaLlave({
    this.caida = false,
    this.confirmando = false,
    this.errorDeContrasena,
    this.noSePudo = false,
    this.listo = false,
  });

  /// Falta o está dañada y todavía no se rehízo: «Hoy» muestra la franja (13C·01).
  final bool caida;

  /// Se está confirmando la contraseña y rehaciendo la copia (13C·04).
  final bool confirmando;

  /// Por qué no sirvió la contraseña de la hoja: equivocada (13C·03), vacía o sin conexión. Va
  /// debajo del campo; la hoja sigue abierta.
  final Failure? errorDeContrasena;

  /// No se pudo confirmar por otra cosa (el servidor, el almacén): la hoja se cerró y la franja
  /// lleva arriba el aviso de error (13C·06).
  final bool noSePudo;

  /// Se acaba de rehacer: «Hoy» avisa «Listo: tus datos quedaron protegidos.» una vez (13C·05) y
  /// lo baja con [CopiaDeLaLlaveNotifier.listoAvisado].
  final bool listo;
}

/// Qué pasó con un toque de «Confirmar» en la hoja.
enum ResultadoConfirmarCopia {
  /// Se rehízo la copia: la hoja se cierra y sale el aviso de listo.
  listo,

  /// La contraseña no sirvió (equivocada, vacía, sin conexión): la hoja sigue con el error.
  errorDeContrasena,

  /// Falló otra cosa: la hoja se cierra y la franja muestra el error (13C·06).
  noSePudo,

  /// No hizo nada: ya había una confirmación en curso, la copia no estaba caída o se cerró la
  /// sesión en el medio.
  ignorado,
}

/// La copia de la llave de la DB abierta (HU-AUTH-009, «Copia llave»; ADR-006).
///
/// Se revisa **cada vez que la DB se abre** (`dbLocalProvider` pasa a tener una DB): así, si la
/// persona no completa el pedido, se vuelve a pedir al próximo abrir, hasta rehacer la copia. Al
/// cerrarse la DB (cierre de sesión) vuelve a cero. La revisión corre en `TurnoDbLocal`: con una
/// preparación en curso, mira cuando termina.
///
/// Nunca falla ni bloquea: si no se puede revisar (la DB local no está cableada, el almacén no
/// responde), no hay franja.
class CopiaDeLaLlaveNotifier extends Notifier<EstadoCopiaDeLaLlave> {
  /// Sube con cada revisión y con cada cierre de la DB: lo que termina tarde de una vuelta anterior
  /// no pisa el estado nuevo.
  int _vuelta = 0;

  @override
  EstadoCopiaDeLaLlave build() {
    ref.listen(dbLocalProvider, (antes, ahora) {
      if (ahora == null) {
        _vuelta++;
        state = const EstadoCopiaDeLaLlave();
      } else if (!identical(antes, ahora)) {
        unawaited(_revisar());
      }
    });
    // La DB ya estaba abierta cuando alguien miró la copia por primera vez.
    if (ref.read(dbLocalProvider) != null) unawaited(Future.microtask(_revisar));
    return const EstadoCopiaDeLaLlave();
  }

  Future<void> _revisar() async {
    final vuelta = ++_vuelta;
    var caida = false;
    try {
      final r = await ref.read(revisarCopiaDeLaLlaveUseCaseProvider)(const NoParams());
      caida = r.getOrElse(() => false);
    } on Object catch (e) {
      // Sin la DB local cableada (o con un provider que falla) no hay qué pedir.
      AppLogger.instance.warn(LogModulo.db, 'COPIA_LLAVE_REVISAR', 'no se pudo revisar la copia', {
        'error': e.runtimeType.toString(),
      });
    }
    if (vuelta != _vuelta) return;
    state = EstadoCopiaDeLaLlave(caida: caida);
  }

  /// «Confirmar ahora» abre la hoja: arranca limpia, sin el error de un intento anterior.
  void alAbrirLaHoja() {
    if (state.confirmando) return;
    state = EstadoCopiaDeLaLlave(caida: state.caida);
  }

  /// El aviso de listo (13C·05) ya se mostró.
  void listoAvisado() {
    if (state.listo) state = EstadoCopiaDeLaLlave(caida: state.caida);
  }

  /// «Confirmar» de la hoja: confirma [password] contra el servidor y, si es la de la cuenta,
  /// rehace la copia con la DEK de la DB abierta. Un segundo toque mientras tanto no manda otro
  /// pedido.
  Future<ResultadoConfirmarCopia> confirmar(String password) async {
    if (state.confirmando || !state.caida) return ResultadoConfirmarCopia.ignorado;
    if (password.isEmpty) {
      state = const EstadoCopiaDeLaLlave(
        caida: true,
        errorDeContrasena: FailureValidacion(campos: {'password': 'Ingresá tu contraseña'}),
      );
      return ResultadoConfirmarCopia.errorDeContrasena;
    }
    final vuelta = _vuelta;
    state = const EstadoCopiaDeLaLlave(caida: true, confirmando: true);

    final Failure? rechazo;
    try {
      rechazo = await ref.read(sesionProvider.notifier).confirmarPassword(password);
    } on Object {
      return _terminar(vuelta, const FailureInesperado());
    } finally {
      // `confirmarPassword` la deja en memoria para preparar la DB: acá ya no hace falta.
      ref.read(passwordParaDbLocalProvider).olvidar();
    }
    if (rechazo != null) return _terminar(vuelta, rechazo);

    Either<Failure, Unit> rehecha;
    try {
      rehecha = await ref.read(rehacerCopiaDeLaLlaveUseCaseProvider)(
        RehacerCopiaDeLaLlaveParams(password: password),
      );
    } on Object {
      rehecha = const Left(FailureInesperado());
    }
    return _terminar(vuelta, rehecha.fold((falla) => falla, (_) => null));
  }

  ResultadoConfirmarCopia _terminar(int vuelta, Failure? falla) {
    // La DB se cerró (o se volvió a abrir) en el medio: lo de esta vuelta ya no cuenta.
    if (vuelta != _vuelta) return ResultadoConfirmarCopia.ignorado;
    switch (falla) {
      case null:
        state = const EstadoCopiaDeLaLlave(listo: true);
        return ResultadoConfirmarCopia.listo;
      case FailureCredencialesInvalidas() || FailureSinConexion() || FailureValidacion():
        state = EstadoCopiaDeLaLlave(caida: true, errorDeContrasena: falla);
        return ResultadoConfirmarCopia.errorDeContrasena;
      case FailureSesionCerrada():
        state = const EstadoCopiaDeLaLlave();
        return ResultadoConfirmarCopia.ignorado;
      case Failure():
        state = const EstadoCopiaDeLaLlave(caida: true, noSePudo: true);
        return ResultadoConfirmarCopia.noSePudo;
    }
  }
}

/// `keepAlive` (un `NotifierProvider` sin `autoDispose`): la revisión vale para toda la sesión,
/// aunque «Hoy» no esté a la vista.
final copiaDeLaLlaveProvider = NotifierProvider<CopiaDeLaLlaveNotifier, EstadoCopiaDeLaLlave>(
  CopiaDeLaLlaveNotifier.new,
);
