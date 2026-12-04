import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../../../core/config/config_supabase.dart';
import '../../data/datasources/baja_cuenta_remote_data_source.dart';
import '../../data/datasources/fakes/baja_cuenta_en_memoria.dart';
import '../../data/repositories/baja_cuenta_repository_impl.dart';
import '../../data/repositories/borrado_por_terminar_repository_impl.dart'
    show BorradoPorTerminarEnMemoria;
import '../../domain/entities/borrado_por_terminar.dart';
import '../../domain/repositories/baja_cuenta_repository.dart';
import '../../domain/repositories/borrado_por_terminar_repository.dart';
import '../../domain/usecases/eliminar_mi_cuenta_use_case.dart';
import 'auth_providers.dart';

// Cableado de «Eliminar mi cuenta» (HU-AUTH-013). Como el estado de cuenta: con Supabase, la RPC
// real; sin Supabase (tests, demo), en memoria.

/// Con Supabase, la RPC `dar_de_baja_mi_cuenta` con la sesión de la app (ADR-013, sin BFF).
final bajaCuentaRemoteDataSourceProvider = Provider<BajaCuentaRemoteDataSource>(
  (ref) => ConfigSupabase.configurada
      ? BajaCuentaSupabase.conCliente(Supabase.instance.client)
      : BajaCuentaEnMemoria(),
);

final bajaCuentaRepositoryProvider = Provider<BajaCuentaRepository>(
  (ref) => BajaCuentaRepositoryImpl(ref.watch(bajaCuentaRemoteDataSourceProvider)),
);

/// La marca «baja confirmada, falta borrar el teléfono» (seguimiento #806). `main.dart` lo reemplaza
/// por el almacén seguro; sin él (tests), en memoria.
final borradoPorTerminarRepositoryProvider = Provider<BorradoPorTerminarRepository>(
  (ref) => BorradoPorTerminarEnMemoria(),
);

/// Si al abrir la app la baja ya estaba confirmada y el teléfono sin terminar de borrar: la raíz
/// muestra directamente «Terminar el borrado» (HU-AUTH-013). Se lee **una vez** (sin esperar, de lo
/// que `main.dart` leyó antes de la primera pantalla): la marca que se escribe con la app abierta no
/// cambia la pantalla de quien está en pleno borrado. Al terminar, `ref.invalidate` vuelve a leerlo.
final borradoPorTerminarAlAbrirProvider = Provider<BorradoPorTerminar?>(
  (ref) => ref.watch(borradoPorTerminarRepositoryProvider).ultimaConocida,
);

final eliminarMiCuentaUseCaseProvider = Provider<EliminarMiCuentaUseCase>(
  (ref) => EliminarMiCuentaUseCase(
    ref.watch(datosLocalesRepositoryProvider),
    ref.watch(bajaCuentaRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(borradoPorTerminarRepositoryProvider),
  ),
);
