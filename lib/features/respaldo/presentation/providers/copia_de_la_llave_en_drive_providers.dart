import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/sync/sync_providers.dart';
import '../../../tiles/domain/services/puertos_descarga.dart';
import '../../data/services/buscador_de_la_copia_de_la_llave_drive.dart';
import '../../domain/services/buscador_de_la_copia_de_la_llave.dart';
import 'respaldo_drive_providers.dart';

/// Las copias de la llave que viajan con el respaldo de Drive (HU-AUTH-009, «Base cerrada»; vista 13
/// B·03). No necesita la DB abierta: es justo lo que se usa cuando la base no abre. Sin un token de
/// Drive vigente la búsqueda sale «sin permiso» (B·04).
final buscadorDeLaCopiaDeLaLlaveProvider = Provider<BuscadorDeLaCopiaDeLaLlave>((ref) {
  final archivo = ref.watch(archivoDriveProvider);
  final token = ref.watch(tokenDriveProvider);
  final monitor = ref.watch(monitorConectividadProvider);
  return BuscadorDeLaCopiaDeLaLlaveDrive(
    envoltorios: () async => await token() == null ? null : archivo,
    hayConexion: () async => await monitor.actual() != TipoConexion.sinConexion,
  );
});
