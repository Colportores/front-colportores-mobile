import 'package:dartz/dartz.dart' show Right;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/config_supabase.dart';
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

/// La copia de la marca guardada en el teléfono: decide mientras el servidor no contestó (o si no
/// contesta, sin conexión). Nunca falla.
final marcaLocalContrasenaTemporalProvider = FutureProvider.family<bool, String>((
  ref,
  usuarioId,
) async {
  try {
    return await ref.watch(contrasenaTemporalRepositoryProvider).marcaLocal(usuarioId);
  } on Object {
    return false;
  }
});

/// Si la cuenta [String] tiene que cambiar la contraseña temporal antes de usar la app (#861). Lo
/// dice el servidor; si no contesta, la copia del teléfono. Para decidir la pantalla usar
/// [debeCambiarContrasena].
final contrasenaTemporalProvider =
    AsyncNotifierProvider.family<ContrasenaTemporalNotifier, bool, String>(
      ContrasenaTemporalNotifier.new,
    );

class ContrasenaTemporalNotifier extends AsyncNotifier<bool> {
  ContrasenaTemporalNotifier(this.usuarioId);

  /// UUID del usuario con la sesión iniciada.
  final String usuarioId;

  @override
  Future<bool> build() async {
    try {
      final repo = ref.watch(contrasenaTemporalRepositoryProvider);
      final respuesta = await repo.consultarServidor(usuarioId);
      // Una respuesta que llega después del cambio no lo deshace.
      if (_yaCambio) return false;
      if (respuesta case Right(value: final bool debe)) return debe;
      final local = await repo.marcaLocal(usuarioId);
      return local && !_yaCambio;
    } on Object {
      return false;
    }
  }

  bool _yaCambio = false;

  /// La contraseña cambió: la persona sigue a la app.
  void cambiada() {
    _yaCambio = true;
    state = const AsyncData(false);
  }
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

/// La decisión de la pantalla: lo que dijo el servidor o, mientras no contestó, la copia del
/// teléfono. Ante la duda (nada leído todavía), `false`: no se frena a nadie.
bool debeCambiarContrasena(WidgetRef ref, String usuarioId) {
  final delServidor = ref.watch(contrasenaTemporalProvider(usuarioId)).value;
  final delTelefono = ref.watch(marcaLocalContrasenaTemporalProvider(usuarioId)).value;
  return delServidor ?? delTelefono ?? false;
}
