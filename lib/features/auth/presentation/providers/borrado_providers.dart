import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/reloj/reloj_monotono.dart';
import '../../../../core/secure_storage/secure_storage_providers.dart';
import '../../../../core/usecases/use_case.dart';
import '../../../sincronizacion/data/services/sincronizador_manual_del_motor.dart';
import '../../../sincronizacion/presentation/providers/sincronizacion_providers.dart';
import '../../../tickets/presentation/providers/tickets_providers.dart';
import '../../data/repositories/intentos_borrado_repository_impl.dart';
import '../../domain/repositories/intentos_borrado_repository.dart';
import '../../domain/services/sincronizador_manual.dart';
import '../../domain/usecases/sincronizar_ahora_use_case.dart';
import '../../domain/usecases/verificar_password_borrado_use_case.dart';
import 'db_local_providers.dart';
import 'password_para_db_local.dart';
import 'sesion_notifier.dart';

// Cableado de la confirmación final del borrado de datos locales (HU-AUTH-010, vista 19).

/// Reloj de la espera de intentos (inyectable en tests). Monótono: adelantar la hora del teléfono no
/// destraba la espera ([RelojMonotono]).
final relojBorradoProvider = Provider<DateTime Function()>((ref) => RelojMonotono().ahora);

/// Un borrado de datos locales que ya empezó y falló a mitad (la DB puede estar cerrada y el archivo
/// sin borrar). Vive fuera de la pantalla: si el usuario toca «Volver» y reentra, la vista sigue en
/// «terminar el borrado» en vez de quedar trabada contando una DB que ya no está abierta. Se limpia
/// cuando lo local termina de borrarse.
final class BorradoEmpezado {
  const BorradoEmpezado({required this.incluirBackupDrive, this.bajaConfirmada = false});

  final bool incluirBackupDrive;

  /// «Eliminar mi cuenta» (HU-AUTH-013): el servidor ya dio de baja la cuenta y lo que falló fue
  /// borrar el teléfono. Reintentar no vuelve a pedir la baja.
  final bool bajaConfirmada;
}

final class BorradoEmpezadoNotifier extends Notifier<BorradoEmpezado?> {
  @override
  BorradoEmpezado? build() => null;

  void marcar({required bool incluirBackupDrive, bool bajaConfirmada = false}) => state =
      BorradoEmpezado(incluirBackupDrive: incluirBackupDrive, bajaConfirmada: bajaConfirmada);

  void limpiar() => state = null;
}

final borradoEmpezadoProvider = NotifierProvider<BorradoEmpezadoNotifier, BorradoEmpezado?>(
  BorradoEmpezadoNotifier.new,
);

final intentosBorradoRepositoryProvider = Provider<IntentosBorradoRepository>(
  (ref) => IntentosBorradoRepositoryImpl(
    ref.watch(almacenSeguroProvider),
    ref.watch(relojBorradoProvider),
  ),
);

final verificarPasswordBorradoUseCaseProvider = Provider<VerificarPasswordBorradoUseCase>(
  (ref) => VerificarPasswordBorradoUseCase(
    ref.watch(dbLocalRepositoryProvider),
    ref.watch(intentosBorradoRepositoryProvider),
    ref.watch(relojBorradoProvider),
    // Con la copia de la llave caída (HU-AUTH-009) la contraseña la confirma el servidor. Confirmarla
    // la deja en memoria para preparar la DB (`passwordParaDbLocalProvider`): acá no hace falta, se
    // olvida enseguida.
    confirmarConServidor: (password) async {
      final falla = await ref.read(sesionProvider.notifier).confirmarPassword(password);
      ref.read(passwordParaDbLocalProvider).olvidar();
      return falla;
    },
  ),
);

/// «Sincronizar ahora» de «Borrar datos locales» y «Eliminar mi cuenta» (HU-AUTH-010 y HU-AUTH-013):
/// el motor de sync real (ya no es el provisorio que decía «no disponible»).
final sincronizadorManualProvider = Provider<SincronizadorManual>(
  (ref) => SincronizadorManualDelMotor(() => ref.read(servicioSincronizacionProvider), () async {
    await ref.read(subirFotosDeTicketsUseCaseProvider)(const NoParams());
  }),
);

final sincronizarAhoraUseCaseProvider = Provider<SincronizarAhoraUseCase>(
  (ref) => SincronizarAhoraUseCase(ref.watch(sincronizadorManualProvider)),
);
