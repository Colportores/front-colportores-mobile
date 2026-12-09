import 'package:dartz/dartz.dart' show Right;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/config_supabase.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/secure_storage/secure_storage_providers.dart';
import '../../data/datasources/contrasena_temporal_remote_data_source.dart';
import '../../data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import '../../data/repositories/contrasena_temporal_repository_impl.dart';
import '../../domain/repositories/contrasena_temporal_repository.dart';
import '../../domain/usecases/cambiar_contrasena_temporal_use_case.dart';
import 'db_local_providers.dart';
import 'recuperacion_password_providers.dart';

// Cableado de «Cambiá tu contraseña» en el primer acceso con una contraseña temporal (#861).

/// Supabase real si la app se compiló con sus variables; si no (tests, demo), en memoria: ninguna
/// cuenta tiene que cambiar la contraseña.
final contrasenaTemporalRemoteDataSourceProvider = Provider<ContrasenaTemporalRemoteDataSource>(
  (ref) => ConfigSupabase.configurada
      ? ContrasenaTemporalSupabase.conCliente(Supabase.instance.client)
      : ContrasenaTemporalEnMemoria(),
);

final contrasenaTemporalRepositoryProvider = Provider<ContrasenaTemporalRepository>(
  (ref) => ContrasenaTemporalRepositoryImpl(
    ref.watch(contrasenaTemporalRemoteDataSourceProvider),
    ref.watch(almacenSeguroProvider),
  ),
);

final cambiarContrasenaTemporalUseCaseProvider = Provider<CambiarContrasenaTemporalUseCase>(
  (ref) => CambiarContrasenaTemporalUseCase(
    ref.watch(recuperacionPasswordRepositoryProvider),
    ref.watch(dbLocalRepositoryProvider),
    ref.watch(turnoDbLocalProvider),
    ref.watch(contrasenaTemporalRepositoryProvider),
  ),
);

/// La copia de la marca guardada en el teléfono (`true`, `false` o `null` si no se sabe): decide
/// mientras el servidor no contestó, o si no contesta. Nunca falla.
final marcaLocalContrasenaTemporalProvider = FutureProvider.family<bool?, String>((
  ref,
  usuarioId,
) async {
  try {
    return await ref.watch(contrasenaTemporalRepositoryProvider).marcaLocal(usuarioId);
  } on Object {
    return null;
  }
});

/// Si la cuenta [String] tiene que cambiar la contraseña temporal antes de usar la app (#861). Lo
/// dice el servidor; si no contesta, la copia del teléfono; sin ninguna de las dos, queda en error
/// (la raíz muestra «No pudimos revisar tu cuenta…»). Para decidir la pantalla usar
/// [pasoContrasenaTemporal].
final contrasenaTemporalProvider =
    AsyncNotifierProvider.family<ContrasenaTemporalNotifier, bool, String>(
      ContrasenaTemporalNotifier.new,
      // Los reintentos los maneja «Verificando tu cuenta…» (botón y automático), a la vista.
      retry: _sinReintentos,
    );

Duration? _sinReintentos(int intento, Object error) => null;

class ContrasenaTemporalNotifier extends AsyncNotifier<bool> {
  ContrasenaTemporalNotifier(this.usuarioId);

  /// UUID del usuario con la sesión iniciada.
  final String usuarioId;

  @override
  Future<bool> build() async {
    final ContrasenaTemporalRepository repo;
    try {
      repo = ref.watch(contrasenaTemporalRepositoryProvider);
    } on Object {
      // Sin almacén ni servidor (una app armada sin ellos): no hay marca que leer.
      return false;
    }
    final respuesta = await repo.consultarServidor(usuarioId);
    // Una respuesta que llega después del cambio no lo deshace.
    if (_yaCambio) return false;
    if (respuesta case Right(value: final bool debe)) return debe;
    final local = await repo.marcaLocal(usuarioId);
    if (_yaCambio) return false;
    if (local != null) return local;
    // Ante la duda se frena (decisión del orquestador, 09/12, en #870): sin respuesta ni copia no se
    // entra.
    throw respuesta.fold((falla) => falla, (_) => const FailureInesperado());
  }

  bool _yaCambio = false;

  /// La contraseña cambió: la persona sigue a la app.
  void cambiada() {
    _yaCambio = true;
    state = const AsyncData(false);
  }
}

/// Qué muestra la raíz para la cuenta con la sesión iniciada (#861).
enum PasoContrasenaTemporal {
  /// No hace falta cambiarla: sigue a la app.
  seguir,

  /// «Cambiá tu contraseña».
  cambiar,

  /// «Verificando tu cuenta…»: el servidor todavía no contestó y no hay copia en el teléfono.
  verificando,

  /// «No pudimos revisar tu cuenta…»: el servidor no contestó y no hay copia en el teléfono.
  sinRespuesta,
}

/// La decisión de la pantalla: lo que dijo el servidor o, si no contestó, la copia del teléfono.
/// Sin ninguna de las dos no se entra (ante la duda se frena).
PasoContrasenaTemporal pasoContrasenaTemporal(WidgetRef ref, String usuarioId) {
  final delServidor = ref.watch(contrasenaTemporalProvider(usuarioId));
  final delTelefono = ref.watch(marcaLocalContrasenaTemporalProvider(usuarioId)).value;
  final debe = delServidor.value ?? delTelefono;
  if (debe != null) return debe ? PasoContrasenaTemporal.cambiar : PasoContrasenaTemporal.seguir;
  return delServidor.hasError && !delServidor.isLoading
      ? PasoContrasenaTemporal.sinRespuesta
      : PasoContrasenaTemporal.verificando;
}

/// Qué dice la franja verde de 43 A·09 sobre la pantalla que sigue al cambio, o `null` si no hay
/// franja a la vista. La escribe «Cambiá tu contraseña» al guardar y la baja la raíz a los 6 s.
final franjaContrasenaCambiadaProvider =
    NotifierProvider<FranjaContrasenaCambiadaNotifier, FranjaContrasenaCambiada?>(
      FranjaContrasenaCambiadaNotifier.new,
    );

/// La franja de 43 A·09: con base local suma «Tus datos guardados en este teléfono se conservan.».
final class FranjaContrasenaCambiada {
  const FranjaContrasenaCambiada({required this.conBaseLocal});

  final bool conBaseLocal;
}

class FranjaContrasenaCambiadaNotifier extends Notifier<FranjaContrasenaCambiada?> {
  @override
  FranjaContrasenaCambiada? build() => null;

  void mostrar({required bool conBaseLocal}) =>
      state = FranjaContrasenaCambiada(conBaseLocal: conBaseLocal);

  void ocultar() => state = null;
}
