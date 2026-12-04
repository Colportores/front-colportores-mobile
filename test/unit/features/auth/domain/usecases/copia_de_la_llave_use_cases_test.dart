// HU-AUTH-009, «Copia llave» (ADR-006): con la DB abierta, se revisa si la copia de la llave falta o
// está dañada, y se rehace con la contraseña confirmada contra el servidor. El repositorio está en
// memoria.
import 'dart:async';
import 'dart:typed_data';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/usecases/use_case.dart';
import 'package:colportores_mobile/features/auth/domain/services/turno_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/copia_de_la_llave_use_cases.dart';
import 'package:dartz/dartz.dart';
import 'package:test/test.dart';

import '../../../../../helpers/db_local_repository_en_memoria.dart';

void main() {
  late DbLocalRepositoryEnMemoria repo;
  late TurnoDbLocal turno;
  late RevisarCopiaDeLaLlaveUseCase revisar;
  late RehacerCopiaDeLaLlaveUseCase rehacer;

  setUp(() {
    repo = dbLocalYaPreparada()..abierta = true;
    turno = TurnoDbLocal();
    revisar = RevisarCopiaDeLaLlaveUseCase(repo, turno);
    rehacer = RehacerCopiaDeLaLlaveUseCase(repo, turno);
  });

  Future<Either<Failure, Unit>> rehacerCon(String password) =>
      rehacer(RehacerCopiaDeLaLlaveParams(password: password));

  group('RevisarCopiaDeLaLlaveUseCase', () {
    test('dada la DB abierta con la copia sana, cuando revisa, entonces no está caída', () async {
      expect(await revisar(const NoParams()), const Right<Failure, bool>(false));
    });

    test('dada la DB abierta sin copia, cuando revisa, entonces está caída', () async {
      repo.envoltorio = null;

      expect(await revisar(const NoParams()), const Right<Failure, bool>(true));
    });

    test('dada la DB abierta con la copia dañada, cuando revisa, entonces está caída', () async {
      repo.envoltorioDanado = true;

      expect(await revisar(const NoParams()), const Right<Failure, bool>(true));
    });

    test('dada la DB cerrada sin copia, cuando revisa, entonces no hay nada que pedir', () async {
      repo
        ..abierta = false
        ..envoltorio = null;

      expect(await revisar(const NoParams()), const Right<Failure, bool>(false));
    });

    test(
      'dado que el estado no se puede leer, cuando revisa, entonces devuelve la falla',
      () async {
        repo.fallas['estado'] = const FailureAlmacenSeguro();

        expect(await revisar(const NoParams()), const Left<Failure, bool>(FailureAlmacenSeguro()));
      },
    );

    test('dado otro flujo de la DB en curso, cuando revisa, entonces espera a que termine y ve lo '
        'que dejó', () async {
      repo.envoltorio = null;
      final termina = Completer<void>();
      final enCurso = turno.enExclusiva(() async {
        await termina.future;
        repo.envoltorio = (dek: Uint8List(32), password: 'Secreto123');
        return const Right<Failure, Unit>(unit);
      });

      final revision = revisar(const NoParams());
      await pumpEventQueue();
      expect(repo.llamadas, isNot(contains('estado')), reason: 'espera el turno');
      termina.complete();
      await enCurso;

      expect(await revision, const Right<Failure, bool>(false));
    });
  });

  group('RehacerCopiaDeLaLlaveUseCase', () {
    test('dada la copia que falta, cuando rehace con la contraseña, entonces envuelve la DEK de la '
        'DB abierta con ella y destruye la copia leída', () async {
      repo.envoltorio = null;

      final r = await rehacerCon('Secreto123');

      expect(r, const Right<Failure, Unit>(unit));
      expect(repo.envoltorio!.password, 'Secreto123');
      expect(repo.envoltorio!.dek, repo.dekEnAlmacen);
      expect(repo.entregadas.single.destruida, isTrue);
      expect(repo.llamadas, ['estado', 'leerDek', 'envolver']);
    });

    test('dada la copia dañada, cuando rehace, entonces queda sana', () async {
      repo.envoltorioDanado = true;

      expect(await rehacerCon('Secreto123'), const Right<Failure, Unit>(unit));
      expect(repo.envoltorioDanado, isFalse);
    });

    test('dada la contraseña vacía, cuando rehace, entonces validación sin tocar nada', () async {
      final r = await rehacerCon('');

      expect(
        r,
        const Left<Failure, Unit>(FailureValidacion(campos: {'password': 'Ingresá tu contraseña'})),
      );
      expect(repo.llamadas, isEmpty);
    });

    test('dada la DB ya cerrada (se cerró la sesión), cuando rehace, entonces sesión cerrada sin '
        'envolver', () async {
      repo
        ..abierta = false
        ..envoltorio = null;

      expect(await rehacerCon('Secreto123'), const Left<Failure, Unit>(FailureSesionCerrada()));
      expect(repo.llamadas, isNot(contains('envolver')));
    });

    test('dado que el almacén no da la DEK, cuando rehace, entonces falla del almacén sin '
        'envolver', () async {
      repo
        ..envoltorio = null
        ..dekEnAlmacen = null;

      expect(await rehacerCon('Secreto123'), const Left<Failure, Unit>(FailureAlmacenSeguro()));
      expect(repo.envoltorio, isNull);
    });

    test('dado que leer la DEK falla, cuando rehace, entonces sale la falla', () async {
      repo.fallas['leerDek'] = const FailureAlmacenSeguro();

      expect(await rehacerCon('Secreto123'), const Left<Failure, Unit>(FailureAlmacenSeguro()));
      expect(repo.llamadas, isNot(contains('envolver')));
    });

    test('dado que envolver falla (sin espacio), cuando rehace, entonces sale la falla y la DEK '
        'leída igual se destruye', () async {
      repo
        ..envoltorio = null
        ..fallas['envolver'] = const FailureSinEspacio();

      expect(await rehacerCon('Secreto123'), const Left<Failure, Unit>(FailureSinEspacio()));
      expect(repo.entregadas.single.destruida, isTrue);
    });

    test('los params no muestran la contraseña', () {
      expect(
        const RehacerCopiaDeLaLlaveParams(password: 'Secreto123').toString(),
        isNot(contains('Secreto123')),
      );
    });
  });
}
