// HU-AUTH-013 — el repositorio traduce lo que contesta la RPC a Failure: la pantalla nunca ve un
// mensaje del servidor ni una excepción.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/baja_cuenta_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/baja_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/baja_cuenta_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/baja_cuenta_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/logger_mudo.dart';

void main() {
  late BajaCuentaEnMemoria remoto;
  late BajaCuentaRepositoryImpl repositorio;

  setUp(() {
    remoto = BajaCuentaEnMemoria(ahora: () => DateTime.utc(2026, 11, 30, 15));
    repositorio = BajaCuentaRepositoryImpl(remoto, logger: loggerMudo());
  });

  Failure falla(Either<Failure, BajaConfirmada> r) =>
      r.swap().getOrElse(() => throw StateError('era Right'));

  test('dado que el servidor confirma, cuando pide la baja, entonces vuelve la baja', () async {
    final r = await repositorio.darDeBaja(operacionesSinSubir: 0);

    final baja = r.getOrElse(() => throw StateError('era Left'));
    expect(baja.bajaEn, DateTime.utc(2026, 11, 30, 15));
    expect(baja.yaEstaba, isFalse);
    expect(remoto.pedidos, [0]);
  });

  test('dado que la cuenta ya estaba de baja, cuando la pide, entonces lo dice', () async {
    remoto.yaEstaba = true;

    final r = await repositorio.darDeBaja(operacionesSinSubir: 0);

    expect(r.getOrElse(() => throw StateError('era Left')).yaEstaba, isTrue);
  });

  final traducciones = <String, (Exception, Matcher)>{
    'sin conexión': (const SinConexionException(), isA<FailureBajaSinConexion>()),
    'sesión que no vale': (const SesionRevocadaException(), isA<FailureBajaSesionVencida>()),
    'BA001 (operaciones sin subir)': (
      const BajaRechazadaException('BA001'),
      isA<FailureBajaConPendientes>(),
    ),
    'BA002 (coordina una campaña)': (
      const BajaRechazadaException('BA002'),
      isA<FailureBajaCoordinaCampania>(),
    ),
    'BA003 (administrador)': (
      const BajaRechazadaException('BA003'),
      isA<FailureBajaAdministrador>(),
    ),
    'error del servidor': (const ServidorException(status: 500), isA<FailureBajaNoConfirmada>()),
    'algo inesperado': (Exception('boom'), isA<FailureBajaNoConfirmada>()),
  };
  traducciones.forEach((nombre, par) {
    test('dado $nombre, cuando pide la baja, entonces es la falla que corresponde', () async {
      remoto.fallar = par.$1;

      final r = await repositorio.darDeBaja(operacionesSinSubir: 0);

      expect(r.isLeft(), isTrue);
      expect(falla(r), par.$2);
    });
  });

  test('BA001 lleva cuántas operaciones avisó el teléfono', () async {
    remoto.fallar = const BajaRechazadaException('BA001');

    final r = await repositorio.darDeBaja(operacionesSinSubir: 4);

    expect((falla(r) as FailureBajaConPendientes).pendientes, 4);
  });

  test('los avisos dicen qué pasa y qué hacer (con el texto de la HU para coordinar)', () {
    expect(const FailureBajaSinConexion().mensaje, 'Necesitás conexión para eliminar tu cuenta.');
    expect(
      const FailureBajaCoordinaCampania().mensaje,
      contains('Pedile a la administración que la dé de baja'),
    );
    expect(
      const FailureBajaAdministrador().mensaje,
      contains('Pedile a otro administrador que la dé de baja'),
    );
    expect(const FailureBajaNoConfirmada().mensaje, contains('No se borró nada'));
    expect(const FailureBajaNoConfirmada().mensaje, contains('tu sesión sigue abierta'));
  });
}
