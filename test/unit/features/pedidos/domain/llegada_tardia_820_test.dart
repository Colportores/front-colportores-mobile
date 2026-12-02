// Lo que llegó tarde (HU-STK-009, #820, decisión de Cristian del 02/12, «Llegó tarde»): qué pedido tiene algo
// por llegar y qué se acepta al confirmarlo (de 0 a lo que faltaba, parcial, nunca todo en cero).
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_lo_que_llego_despues_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/pedidos_falsos.dart';

void main() {
  group('Pedido.faltaLlegar', () {
    test('un recibido con diferencia en espera suma lo que falta y se puede confirmar', () {
      final p = recibidoConFaltaDe();
      expect(p.faltaLlegar, 2);
      expect(p.lineasPorLlegar.map((l) => l.id), ['rec-1-l2', 'rec-1-l3']);
      expect(p.sePuedeConfirmarLoQueLlego, isTrue);
    });

    test('un recibido al que no le falta nada no ofrece nada', () {
      final p = recibidoConFaltaDe(faltan: const [0, 0, 0]);
      expect(p.faltaLlegar, 0);
      expect(p.sePuedeConfirmarLoQueLlego, isFalse);
    });

    test('solo un pedido recibido tiene algo por llegar', () {
      final p = pedidoDe(
        estado: EstadoDelPedido.despachado,
        lineas: const [LineaDelPedido(id: 'a', productoId: 'p-salud', cantidad: 4, faltaLlegar: 1)],
      );
      expect(p.faltaLlegar, 0);
      expect(p.sePuedeConfirmarLoQueLlego, isFalse);
    });

    test('lo que falta llegar no puede ser negativo', () {
      expect(
        () => LineaDelPedido(id: 'a', productoId: 'p', cantidad: 1, faltaLlegar: -1),
        throwsAssertionError,
      );
    });
  });

  group('ConfirmarLoQueLlegoDespuesUseCase', () {
    late PedidosFalsos pedidos;
    late LlegadaTardiaFalsa repo;
    late ConfirmarLoQueLlegoDespuesUseCase caso;

    setUp(() {
      pedidos = PedidosFalsos([recibidoConFaltaDe()]);
      repo = LlegadaTardiaFalsa(pedidos);
      caso = ConfirmarLoQueLlegoDespuesUseCase(repo, ahora: () => DateTime.utc(2026, 12, 2, 15));
    });

    Future<Either<Failure, Pedido>> confirmar(Map<String, int> llego, {Pedido? pedido}) => caso(
      ConfirmarLlegadaTardiaParams(pedido: pedido ?? pedidos.pedidos.first, llegoPorLinea: llego),
    );

    test('llegó todo lo que faltaba: lo manda y deja el pedido sin nada por llegar', () async {
      final r = await confirmar({'rec-1-l2': 1, 'rec-1-l3': 1});
      expect(r.isRight(), isTrue);
      expect(repo.confirmadas.single.unidades, 2);
      expect(pedidos.pedidos.single.faltaLlegar, 0);
    });

    test('puede ser parcial: llega 1 de 2 y lo que sigue faltando queda como estaba', () async {
      pedidos.pedidos[0] = recibidoConFaltaDe(faltan: const [0, 2, 0]);
      final r = await confirmar({'rec-1-l2': 1});
      expect(r.isRight(), isTrue);
      expect(pedidos.pedidos.single.faltaLlegar, 1);
      expect(pedidos.pedidos.single.lineas[1].cantidadRecibida, 1);
    });

    test('con todo en cero no se confirma y no escribe nada', () async {
      final r = await confirmar({'rec-1-l2': 0, 'rec-1-l3': 0});
      expect(r.isLeft(), isTrue);
      expect(repo.llamadas, 0);
    });

    test('no acepta más de lo que faltaba ni una cantidad negativa', () async {
      expect((await confirmar({'rec-1-l2': 2, 'rec-1-l3': 1})).isLeft(), isTrue);
      expect((await confirmar({'rec-1-l2': -1, 'rec-1-l3': 1})).isLeft(), isTrue);
      expect(repo.llamadas, 0);
    });

    test('exige exactamente las líneas que faltaban: ni de menos ni una ajena', () async {
      expect((await confirmar({'rec-1-l2': 1})).isLeft(), isTrue);
      expect((await confirmar({'rec-1-l2': 1, 'rec-1-l3': 1, 'rec-1-l1': 1})).isLeft(), isTrue);
      expect((await confirmar({'rec-1-l2': 1, 'otra': 1})).isLeft(), isTrue);
      expect(repo.llamadas, 0);
    });

    test('un pedido al que no le falta nada, o que no está recibido, se rechaza', () async {
      final sinFalta = recibidoConFaltaDe(faltan: const [0, 0, 0]);
      expect((await confirmar(const {}, pedido: sinFalta)).isLeft(), isTrue);
      final despachado = despachadoDe();
      expect((await confirmar(const {}, pedido: despachado)).isLeft(), isTrue);
      expect(repo.llamadas, 0);
    });

    test('una falla del repositorio se devuelve tal cual', () async {
      repo.fallas.add(const FailureRecepcionNoGuardada());
      final r = await confirmar({'rec-1-l2': 1, 'rec-1-l3': 1});
      expect(r.swap().getOrElse(() => throw StateError('x')), isA<FailureRecepcionNoGuardada>());
    });
  });
}
