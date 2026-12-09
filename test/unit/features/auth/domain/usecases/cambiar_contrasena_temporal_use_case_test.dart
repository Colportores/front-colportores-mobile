// #861 — «Cambiá tu contraseña» (vista 43): el caso de uso con el remoto, la DB local y el almacén en
// memoria. Dart puro.
import 'dart:async';
import 'dart:typed_data';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/contrasena_temporal_repository_impl.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/recuperacion_password_repository.dart';
import 'package:colportores_mobile/features/auth/domain/services/turno_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cambiar_contrasena_temporal_use_case.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/confirmar_recuperacion_password_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:test/test.dart';

import '../../../../../helpers/db_local_repository_en_memoria.dart';

final class _CambioFalso implements RecuperacionPasswordRepository {
  final llamadas = <String>[];
  Failure? falla;
  String? fijada;
  Completer<void>? pendiente;

  @override
  String? usuarioId = 'usuario-a';

  @override
  Stream<EnlaceRecuperacion> get enlaces => const Stream.empty();

  @override
  Future<Either<Failure, Unit>> actualizarPassword(String nueva) async {
    llamadas.add('actualizar');
    await pendiente?.future;
    if (falla case final f?) return Left(f);
    fijada = nueva;
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> cerrarTodasLasSesiones() async {
    llamadas.add('cerrarSesiones');
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> abandonar() async => const Right(unit);

  @override
  bool get otrasSesionesSinCerrar => false;

  @override
  Future<Either<Failure, Unit>> cerrarOtrasSesionesPendientes(String usuarioId) async =>
      const Right(unit);
}

void main() {
  late _CambioFalso cambio;
  late DbLocalRepositoryEnMemoria dbLocal;
  late TurnoDbLocal turno;
  late AlmacenSeguroEnMemoria almacen;
  late CambiarContrasenaTemporalUseCase cambiar;

  setUp(() {
    cambio = _CambioFalso();
    dbLocal = DbLocalRepositoryEnMemoria();
    turno = TurnoDbLocal();
    almacen = AlmacenSeguroEnMemoria({ClaveSegura.cambioDeContrasenaPendiente: 'usuario-a'});
    cambiar = CambiarContrasenaTemporalUseCase(
      cambio,
      dbLocal,
      turno,
      ContrasenaTemporalRepositoryImpl(ContrasenaTemporalEnMemoria(), almacen),
    );
  });

  Future<Either<Failure, bool>> conPassword(String nueva, {String? repetida}) =>
      cambiar(ConfirmarRecuperacionPasswordParams(nueva: nueva, repetida: repetida ?? nueva));

  void conBaseLocal() {
    final dek = Uint8List.fromList(List<int>.filled(32, 77));
    dbLocal
      ..marca = MarcaDbLocal.puesta
      ..archivo = true
      ..claveDelArchivo = dek
      ..dekEnAlmacen = dek
      ..envoltorio = (dek: dek, password: 'Temporal1');
  }

  group('validación (A·03 contraseña débil, A·04 no coinciden)', () {
    test('dada una contraseña débil, no toca el servidor ni la base', () async {
      final r = await conPassword('corta');

      expect(r.isLeft(), isTrue);
      expect(cambio.llamadas, isEmpty);
      expect(dbLocal.llamadas, isEmpty);
    });

    test('dado que no coinciden, lo dice y no toca el servidor', () async {
      final r = await conPassword('NuevaClave1', repetida: 'NuevaClave2');

      final falla = r.fold((f) => f, (_) => null);
      expect(falla, isA<FailureValidacion>());
      expect((falla! as FailureValidacion).campos['repetida'], 'Las contraseñas no coinciden');
      expect(cambio.llamadas, isEmpty);
    });
  });

  group('con base local: re-envuelve la DEK con Argon2id (#125)', () {
    setUp(conBaseLocal);

    test('cambia la contraseña, re-envuelve la DEK con la nueva, la base queda intacta y no cierra '
        'sesiones', () async {
      final r = await conPassword('NuevaClave1');

      expect(r, const Right<Failure, bool>(true));
      expect(cambio.fijada, 'NuevaClave1');
      expect(cambio.llamadas, ['actualizar'], reason: 'la persona sigue adentro');
      expect(dbLocal.envoltorio!.password, 'NuevaClave1');
      expect(dbLocal.envoltorio!.dek, List<int>.filled(32, 77));
      expect(dbLocal.claveDelArchivo, List<int>.filled(32, 77));
      expect(dbLocal.envoltorioDesactualizado, isFalse);
      expect(dbLocal.entregadas.single.destruida, isTrue, reason: 'la DEK no queda viva');
      expect(dbLocal.llamadas, isNot(contains('desenvolver')), reason: 'no pide la temporal');
    });

    test('la copia de la marca del teléfono pasa a «no hace falta»', () async {
      await conPassword('NuevaClave1');

      expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), 'no:usuario-a');
    });

    test(
      'dado que el servidor no contesta (sin conexión), no re-envuelve, la marca de la DEK queda '
      'para el próximo login y la del cambio sigue',
      () async {
        cambio.falla = const FailureSinConexion();

        final r = await conPassword('NuevaClave1');

        expect(r, const Left<Failure, bool>(FailureSinConexion()));
        expect(dbLocal.envoltorio!.password, 'Temporal1');
        expect(dbLocal.envoltorioDesactualizado, isTrue);
        expect(await almacen.leer(ClaveSegura.cambioDeContrasenaPendiente), 'usuario-a');
      },
    );

    test('dado que re-envolver falla, la contraseña igual cambió y la marca queda para el próximo '
        'login', () async {
      dbLocal.fallas['envolver'] = const FailureAlmacenSeguro();

      final r = await conPassword('NuevaClave1');

      expect(r, const Right<Failure, bool>(false));
      expect(dbLocal.envoltorioDesactualizado, isTrue);
      expect(dbLocal.entregadas.single.destruida, isTrue);
    });
  });

  test('sin base local todavía, cambia la contraseña y no envuelve nada', () async {
    final r = await conPassword('NuevaClave1');

    expect(r, const Right<Failure, bool>(false));
    expect(dbLocal.llamadas, isNot(contains('envolver')));
  });

  test('dada la base del primer ingreso preparándose (con la temporal), espera el turno y la '
      're-envuelve con la nueva', () async {
    final preparando = Completer<void>();
    final preparacion = turno.enExclusiva(() async {
      await preparando.future;
      conBaseLocal();
    });

    final r = conPassword('NuevaClave1');
    await Future<void>.delayed(Duration.zero);
    preparando.complete();
    await preparacion;

    expect(await r, const Right<Failure, bool>(true));
    expect(dbLocal.envoltorio!.password, 'NuevaClave1');
  });
}
