import '../entities/beca.dart';

/// La beca del colportor (HU-BEC-003), leída de lo que bajó en la última sincronización
/// (offline-first): la card no llama al servidor.
///
/// El `Stream` emite lo de ahora al suscribirse y uno nuevo **solo si cambió**. Si la base no se puede
/// leer, falla con `FailureBecaNoDisponible` y nunca emite «sin beca».
abstract interface class BecaRepository {
  /// La beca del colportor [colportorId] en cada campaña en la que está inscripto.
  Stream<BecasDelColportor> observar(String colportorId);
}
