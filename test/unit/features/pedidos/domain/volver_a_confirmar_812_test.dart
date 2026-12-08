// «Volver a confirmar» (HU-STK-009, #812): qué rechazos del servidor la colportora corrige sola y que el caso
// de uso deja confirmar de nuevo solo esos.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/pedidos/domain/entities/pedido.dart';
import 'package:colportores_mobile/features/pedidos/domain/usecases/confirmar_recepcion_del_pedido_use_case.dart';
import 'package:test/test.dart';

import '../../../../helpers/pedidos_falsos.dart';

Pedido _sinConfirmar(CausaDelRechazoAlConfirmar? causa, {List<LineaDelPedido>? lineas}) => pedidoDe(
  id: 'sc',
  estado: EstadoDelPedido.noSePudoConfirmar,
  rechazoAlConfirmar: causa,
  numero: 200,
  lineas:
      lineas ??
      const [
        LineaDelPedido(id: 'sc-l1', productoId: 'p-salud', cantidad: 4, cantidadRecibida: 4),
        LineaDelPedido(id: 'sc-l2', productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 2),
      ],
);

void main() {
  group('qué rechazos corrige la colportora', () {
    test('solo RC003 (contó de más) y RC004 (la hora de su teléfono)', () {
      expect(
        {
          for (final c in CausaDelRechazoAlConfirmar.values)
            if (c.laColportoraLoPuedeCorregir) c,
        },
        {CausaDelRechazoAlConfirmar.masDeLoDespachado, CausaDelRechazoAlConfirmar.horaNoValida},
      );
    });

    for (final causa in CausaDelRechazoAlConfirmar.values) {
      final corrige = causa.laColportoraLoPuedeCorregir;
      test('$causa: ${corrige ? 'se puede' : 'no se puede'} volver a confirmar', () {
        final p = _sinConfirmar(causa);
        expect(p.sePuedeVolverAConfirmar, corrige);
        expect(p.sePuedeConfirmar, corrige);
      });
    }

    test(
      'RC003 con todas las líneas ya aceptadas por el servidor no tiene qué corregir: sin botón',
      () {
        final p = _sinConfirmar(
          CausaDelRechazoAlConfirmar.masDeLoDespachado,
          lineas: const [
            LineaDelPedido(
              id: 'sc-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
          ],
        );
        expect(p.sePuedeVolverAConfirmar, isFalse);
      },
    );

    test(
      'RC004 se puede volver a confirmar aunque todas las líneas estén firmes (solo sube la hora)',
      () {
        final p = _sinConfirmar(
          CausaDelRechazoAlConfirmar.horaNoValida,
          lineas: const [
            LineaDelPedido(
              id: 'sc-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
          ],
        );
        expect(p.sePuedeVolverAConfirmar, isTrue);
      },
    );

    test('sin causa conocida, no se ofrece (ante la duda, el coordinador)', () {
      final p = _sinConfirmar(null);
      expect(p.sePuedeVolverAConfirmar, isFalse);
      expect(p.sePuedeConfirmar, isFalse);
    });

    test('un pedido despachado se confirma; uno recibido, cancelado o por autorizar, no', () {
      expect(despachadoDe().sePuedeConfirmar, isTrue);
      expect(autorizadoDe().sePuedeConfirmar, isTrue);
      expect(despachadoDe().sePuedeVolverAConfirmar, isFalse);
      for (final e in [
        EstadoDelPedido.recibido,
        EstadoDelPedido.cancelado,
        EstadoDelPedido.porAutorizar,
        EstadoDelPedido.noSeEnvio,
      ]) {
        expect(pedidoDe(estado: e).sePuedeConfirmar, isFalse, reason: '$e');
      }
    });

    test(
      'el estado «No se pudo confirmar» solo no habilita confirmar (sin la causa que ella corrige)',
      () {
        expect(EstadoDelPedido.noSePudoConfirmar.sePuedeConfirmarLoRecibido, isFalse);
      },
    );
  });

  group('el caso de uso al volver a confirmar', () {
    late PedidosFalsos pedidos;
    late RecepcionFalsa recepcion;
    late ConfirmarRecepcionDelPedidoUseCase confirmar;

    setUp(() {
      pedidos = PedidosFalsos();
      recepcion = RecepcionFalsa(pedidos);
      confirmar = ConfirmarRecepcionDelPedidoUseCase(recepcion);
    });

    Future<Failure?> intentar(Pedido p, Map<String, int> n) async {
      pedidos.pedidos
        ..clear()
        ..add(p);
      return (await confirmar(
        ConfirmarRecepcionParams(pedido: p, recibidoPorLinea: n),
      )).fold((f) => f, (_) => null);
    }

    for (final causa in [
      CausaDelRechazoAlConfirmar.masDeLoDespachado,
      CausaDelRechazoAlConfirmar.horaNoValida,
    ]) {
      test('con $causa deja confirmar de nuevo y lo manda a guardar', () async {
        expect(await intentar(_sinConfirmar(causa), {'sc-l1': 4, 'sc-l2': 1}), isNull);
        expect(recepcion.confirmadas.single.recibidoPorLinea, {'sc-l1': 4, 'sc-l2': 1});
      });
    }

    for (final causa in [
      CausaDelRechazoAlConfirmar.yaNoEstaDespachado,
      CausaDelRechazoAlConfirmar.faltoContar,
      CausaDelRechazoAlConfirmar.noPermitido,
      CausaDelRechazoAlConfirmar.otra,
    ]) {
      test('con $causa no deja y no guarda nada', () async {
        expect(
          await intentar(_sinConfirmar(causa), {'sc-l1': 4, 'sc-l2': 2}),
          isA<FailureRecepcionInvalida>(),
        );
        expect(recepcion.llamadas, 0);
      });
    }

    test(
      'una línea firme no se cambia: con otra cantidad es inválido y con la misma pasa',
      () async {
        final p = _sinConfirmar(
          CausaDelRechazoAlConfirmar.masDeLoDespachado,
          lineas: const [
            LineaDelPedido(
              id: 'sc-l1',
              productoId: 'p-salud',
              cantidad: 4,
              cantidadRecibida: 4,
              cantidadFirme: true,
            ),
            LineaDelPedido(id: 'sc-l2', productoId: 'p-hijos', cantidad: 2, cantidadRecibida: 2),
          ],
        );
        expect(await intentar(p, {'sc-l1': 3, 'sc-l2': 1}), isA<FailureRecepcionInvalida>());
        expect(recepcion.llamadas, 0);
        expect(await intentar(p, {'sc-l1': 4, 'sc-l2': 1}), isNull);
      },
    );

    test(
      'vale lo mismo que la primera vez: no pasa de lo despachado, ni nada en cero, ni faltan líneas',
      () async {
        final p = _sinConfirmar(CausaDelRechazoAlConfirmar.masDeLoDespachado);
        expect(await intentar(p, {'sc-l1': 5, 'sc-l2': 2}), isA<FailureRecepcionInvalida>());
        expect(await intentar(p, {'sc-l1': 0, 'sc-l2': 0}), isA<FailureRecepcionInvalida>());
        expect(await intentar(p, {'sc-l1': 4}), isA<FailureRecepcionInvalida>());
        expect(recepcion.llamadas, 0);
      },
    );
  });
}
