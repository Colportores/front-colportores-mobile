import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:sync_engine/adapters.dart';
import 'package:sync_engine/sync_engine.dart';

import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/envoltorio_dek.dart';
import '../../domain/services/buscador_de_la_copia_de_la_llave.dart';

/// [BuscadorDeLaCopiaDeLaLlave] sobre los envoltorios del `appDataFolder` de Drive
/// (`KeyEnvelopePort`, contrato del motor §5.7): baja **solo** los envoltorios, nunca las cadenas del
/// respaldo.
///
/// Trae los de todas las llaves (`envelopeKeyIds`): con la DEK perdida no se sabe cuál es la de este
/// teléfono. Cada uno se decodifica (`EnvoltorioDek.decodificar`); los que no se pueden leer, los
/// dañados y los de una versión más nueva de la app se descartan y se cuentan. A los logs van solo
/// tipos de error y contadores: ni la cuenta, ni las llaves, ni el contenido.
final class BuscadorDeLaCopiaDeLaLlaveDrive implements BuscadorDeLaCopiaDeLaLlave {
  BuscadorDeLaCopiaDeLaLlaveDrive({
    required this._envoltorios,
    required this._hayConexion,
    AppLogger? logger,
  }) : _log = logger ?? AppLogger.instance;

  /// Drive; `null` si no hay un token vigente (sin conectar, o Google ya no da el permiso).
  final Future<KeyEnvelopePort?> Function() _envoltorios;

  final Future<bool> Function() _hayConexion;
  final AppLogger _log;

  @override
  Future<BusquedaDeLaCopia> buscar() async {
    try {
      final drive = await _envoltorios();
      if (drive == null) return const CopiaSinPermisoDeDrive();
      final llaves = await drive.envelopeKeyIds();
      final copias = <EnvoltorioDek>[];
      var descartadas = 0;
      for (final llave in llaves) {
        final bytes = await drive.getEnvelope(llave);
        final copia = _decodificar(bytes);
        if (copia == null) {
          descartadas++;
        } else {
          copias.add(copia);
        }
      }
      _log.info(LogModulo.backup, 'COPIA_LLAVE_BUSQUEDA', 'copias de la llave en Drive', {
        'copias': copias.length,
        'descartadas': descartadas,
      });
      return CopiasDeLaLlaveEnDrive(copias, descartadas: descartadas);
    } on Object catch (e) {
      _log.warn(
        LogModulo.backup,
        'COPIA_LLAVE_BUSQUEDA',
        'no se pudo buscar la copia de la llave',
        {'error': e.runtimeType.toString()},
      );
      return switch (e) {
        ArchiveSinToken() || ArchiveUnauthorized() => const CopiaSinPermisoDeDrive(),
        _ when await _esDeRed(e) => const CopiaSinConexion(),
        _ => const CopiaBusquedaFallida(),
      };
    }
  }

  /// El envoltorio de [bytes], o `null` si no hay, no se puede leer, está dañado o es de una versión
  /// más nueva de la app (esta no lo sabe abrir).
  static EnvoltorioDek? _decodificar(List<int>? bytes) {
    if (bytes == null) return null;
    try {
      return EnvoltorioDek.decodificar(utf8.decode(bytes));
    } on Object {
      return null;
    }
  }

  /// Una caída de la red: la del socket, la del tiempo de espera, la de `package:http`, la del
  /// transporte (transitoria), o cualquier falla con el teléfono sin conexión.
  Future<bool> _esDeRed(Object e) async {
    if (e is SocketException ||
        e is TimeoutException ||
        e is http.ClientException ||
        (e is TransportFailure && e.kind == FailureKind.transient)) {
      return true;
    }
    try {
      return !await _hayConexion();
    } on Object {
      return false;
    }
  }
}
