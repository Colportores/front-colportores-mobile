// Corregir el monto o el medio de un cobro (HU-COB-006, vista 30 C, #587): lo que el caso de uso valida y
// arma antes de tocar el repositorio.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cobranza.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/cuota.dart';
import 'package:colportores_mobile/features/cobranzas/domain/entities/detalle_del_cobro.dart';
import 'package:colportores_mobile/features/cobranzas/domain/repositories/correccion_de_cobro_repository.dart';
import 'package:colportores_mobile/features/cobranzas/domain/usecases/corregir_cobro_use_case.dart';
import 'package:colportores_mobile/features/cobranzas/domain/usecases/registrar_cobro_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:test/test.dart';

final class _Repo implements CorreccionDeCobroRepository {
  final pedidos = <Map<String, Object?>>[];

  @override
  Future<Either<Failure, CorreccionHecha>> corregir({
    required String cobranzaId,
    required String colportorId,
    required DateTime ahora,
    required int montoCentavos,
    required MedioCobranza medio,
    TipoTarjeta? tarjetaTipo,
    String? tarjetaMarca,
    String? numeroAprobacion,
    String? referenciaTransferencia,
    String? bancoOrigen,
  }) async {
    pedidos.add({
      'id': cobranzaId,
      'colportor': colportorId,
      'ahora': ahora,
      'monto': montoCentavos,
      'medio': medio,
      'tipo': tarjetaTipo,
      'marca': tarjetaMarca,
      'aprobacion': numeroAprobacion,
      'referencia': referenciaTransferencia,
      'banco': bancoOrigen,
    });
    return const Left(FailureCobroNoCorregido());
  }

  @override
  Future<Either<Failure, List<Cuota>>> cuotasQueQuedanSinCubrir({
    required String cobranzaId,
    required int montoCentavos,
    required DateTime ahora,
  }) async => const Right([]);
}

void main() {
  final ahora = DateTime(2026, 10, 23, 15, 30);
  late _Repo repo;
  late CorregirCobroUseCase caso;

  setUp(() {
    repo = _Repo();
    caso = CorregirCobroUseCase(repo, ahora: () => ahora);
  });

  CorregirCobroParams params({
    String id = ' c-1 ',
    String colportor = ' col-1 ',
    int monto = 100000,
    MedioCobranza medio = MedioCobranza.efectivo,
    TipoTarjeta? tipo,
    String? marca,
    String? aprobacion,
    String? referencia,
    String? banco,
  }) => CorregirCobroParams(
    cobranzaId: id,
    colportorId: colportor,
    montoCentavos: monto,
    medio: medio,
    tarjetaTipo: tipo,
    tarjetaMarca: marca,
    numeroAprobacion: aprobacion,
    referenciaTransferencia: referencia,
    bancoOrigen: banco,
  );

  group('dado lo que cargó la colportora', () {
    test('cuando falta un id, entonces no corrige nada', () async {
      final a = await caso(params(id: '  '));
      final b = await caso(params(colportor: ''));

      expect(a.fold((f) => f.codigo, (_) => ''), 'COBRO_NO_CORREGIDO');
      expect(b.isLeft(), isTrue);
      expect(repo.pedidos, isEmpty);
    });

    test(
      'cuando el monto es cero, negativo o no entra en el entero del servidor, no corrige',
      () async {
        for (final m in [0, -1, RegistrarCobroUseCase.maximoCentavos + 1]) {
          final r = await caso(params(monto: m));
          expect(r.fold((f) => f.codigo, (_) => ''), 'COBRO_MONTO_INVALIDO', reason: '$m');
        }
        expect(repo.pedidos, isEmpty);
      },
    );

    test('el monto más grande que entra es el del servidor', () async {
      await caso(params(monto: RegistrarCobroUseCase.maximoCentavos));

      expect(repo.pedidos.single['monto'], RegistrarCobroUseCase.maximoCentavos);
    });

    test('cuando un dato del medio es más largo que el del servidor, no corrige', () async {
      final casos = [
        params(medio: MedioCobranza.tarjeta, marca: 'a' * 41),
        params(medio: MedioCobranza.tarjeta, aprobacion: 'a' * 41),
        params(medio: MedioCobranza.transferencia, referencia: 'a' * 41),
        params(medio: MedioCobranza.transferencia, banco: 'a' * 61),
      ];
      for (final p in casos) {
        final r = await caso(p);
        expect(r.fold((f) => f.codigo, (_) => ''), 'COBRO_DATO_DEL_MEDIO_INVALIDO');
      }
      expect(repo.pedidos, isEmpty);
    });

    test('el largo se mide en puntos de código: 40 emoji entran', () async {
      await caso(params(medio: MedioCobranza.tarjeta, marca: '😀' * 40));

      expect(repo.pedidos, hasLength(1));
    });
  });

  group('cuando corrige', () {
    test('entonces pasa los ids sin espacios y la hora del teléfono en UTC', () async {
      await caso(params());

      final p = repo.pedidos.single;
      expect([p['id'], p['colportor']], ['c-1', 'col-1']);
      expect(p['ahora'], ahora.toUtc());
      expect((p['ahora']! as DateTime).isUtc, isTrue);
    });

    test(
      'con tarjeta guarda el tipo, la marca y la aprobación, limpios, y descarta los de transferencia',
      () async {
        await caso(
          params(
            medio: MedioCobranza.tarjeta,
            tipo: TipoTarjeta.credito,
            marca: '  Visa \n ',
            aprobacion: ' 44  71 ',
            referencia: '999',
            banco: 'BROU',
          ),
        );

        final p = repo.pedidos.single;
        expect(
          [p['tipo'], p['marca'], p['aprobacion'], p['referencia'], p['banco']],
          [TipoTarjeta.credito, 'Visa', '44 71', null, null],
        );
      },
    );

    test('con transferencia guarda la referencia y el banco y descarta los de tarjeta', () async {
      await caso(
        params(
          medio: MedioCobranza.transferencia,
          tipo: TipoTarjeta.debito,
          marca: 'Visa',
          aprobacion: '1',
          referencia: ' 88213 ',
          banco: 'Itaú',
        ),
      );

      final p = repo.pedidos.single;
      expect(
        [p['tipo'], p['marca'], p['aprobacion'], p['referencia'], p['banco']],
        [null, null, null, '88213', 'Itaú'],
      );
    });

    test('con efectivo no lleva ningún dato de medio', () async {
      await caso(
        params(
          tipo: TipoTarjeta.debito,
          marca: 'Visa',
          aprobacion: '1',
          referencia: '2',
          banco: 'x',
        ),
      );

      final p = repo.pedidos.single;
      expect(
        [p['tipo'], p['marca'], p['aprobacion'], p['referencia'], p['banco']],
        [null, null, null, null, null],
      );
    });

    test('un dato en blanco queda como «sin dato»', () async {
      await caso(params(medio: MedioCobranza.tarjeta, marca: '   ', aprobacion: ''));

      final p = repo.pedidos.single;
      expect([p['marca'], p['aprobacion']], [null, null]);
    });

    test('lo que contesta el repositorio es lo que devuelve', () async {
      final r = await caso(params());

      expect(r, const Left<Failure, CorreccionHecha>(FailureCobroNoCorregido()));
    });
  });
}
