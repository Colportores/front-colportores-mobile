// El caso de uso del ajuste de stock (HU-STK-004, #549): valida lo que el servidor rechazaría y lo que la
// pantalla promete, y guarda por el repositorio sin tocar nada más.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/stock/domain/entities/ajuste_de_stock.dart';
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/stock/domain/usecases/ajustar_stock_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:test/test.dart';

import '../../../../helpers/mi_stock_arnes.dart' show MiStockEnMemoria;

final _ahora = DateTime.utc(2026, 12, 3, 17, 40);

AjustarStockParams _params({
  String ajusteId = 'a-1',
  String colportorId = 'juan',
  String productoId = 'p-1',
  SentidoDeAjuste sentido = SentidoDeAjuste.entran,
  int cantidad = 10,
  MotivoDeAjuste motivo = MotivoDeAjuste.stockInicial,
  int tengo = 0,
}) => AjustarStockParams(
  ajusteId: ajusteId,
  colportorId: colportorId,
  productoId: productoId,
  sentido: sentido,
  cantidad: cantidad,
  motivo: motivo,
  tengo: tengo,
);

void main() {
  late MiStockEnMemoria repo;
  late AjustarStockUseCase usecase;

  setUp(() {
    repo = MiStockEnMemoria(productos: []);
    usecase = AjustarStockUseCase(repo, ahora: () => _ahora);
  });

  test(
    'dado un ajuste de stock inicial, cuando se guarda, el movimiento lleva lo que se pidió y la auditoría',
    () async {
      final r = await usecase(_params());

      final guardado = r.getOrElse(() => throw StateError('falló'));
      expect(guardado.yaEstaba, isFalse);
      final a = repo.ajustes.single;
      expect(a.id, 'a-1');
      expect(a.colportorId, 'juan');
      expect(a.productoId, 'p-1');
      expect(a.sentido, SentidoDeAjuste.entran);
      expect(a.cantidad, 10);
      expect(a.motivo, MotivoDeAjuste.stockInicial);
      expect(a.conSigno, 10);
      expect(a.auditoria.createdAt, _ahora);
      expect(a.auditoria.createdBy, 'juan');
    },
  );

  test('dado un ajuste de salida, cuando se guarda, resta con su signo', () async {
    await usecase(
      _params(
        sentido: SentidoDeAjuste.salen,
        cantidad: 2,
        tengo: 6,
        motivo: MotivoDeAjuste.librosDaniados,
      ),
    );

    expect(repo.ajustes.single.conSigno, -2);
  });

  test('dado que salen justo los que tengo, cuando se guarda, se acepta', () async {
    final r = await usecase(_params(sentido: SentidoDeAjuste.salen, cantidad: 6, tengo: 6));

    expect(r.isRight(), isTrue);
  });

  group('lo que no se guarda', () {
    final casos = <String, AjustarStockParams>{
      'cantidad cero': _params(cantidad: 0),
      'cantidad negativa': _params(cantidad: -3),
      'más de 999': _params(cantidad: 1000),
      'salen más de los que tengo': _params(sentido: SentidoDeAjuste.salen, cantidad: 8, tengo: 6),
      'salen con el stock en negativo': _params(
        sentido: SentidoDeAjuste.salen,
        cantidad: 1,
        tengo: -3,
      ),
      'sin id de ajuste': _params(ajusteId: '  '),
      'sin colportora': _params(colportorId: ''),
      'sin libro': _params(productoId: ''),
    };
    for (final MapEntry(key: nombre, value: params) in casos.entries) {
      test('dado $nombre, cuando intento guardar, falla sin tocar el repositorio', () async {
        final r = await usecase(params);

        expect(r, isA<Left<Failure, AjusteGuardado>>());
        expect(
          r.swap().getOrElse(() => throw StateError('no falló')),
          isA<FailureAjusteDeStockInvalido>(),
        );
        expect(repo.intentos, 0);
        expect(repo.ajustes, isEmpty);
      });
    }
  });

  test(
    'dado el mismo id, cuando lo guardo dos veces, la segunda dice que ya estaba y no suma dos veces',
    () async {
      await usecase(_params());
      final segunda = await usecase(_params());

      expect(segunda.getOrElse(() => throw StateError('falló')).yaEstaba, isTrue);
      expect(repo.ajustes, hasLength(1));
    },
  );

  test('dado un repositorio que falla, cuando guardo, devuelve su falla', () async {
    repo.falloAlAjustar = const FailureAjusteDeStockNoGuardado();

    final r = await usecase(_params());

    expect(
      r.swap().getOrElse(() => throw StateError('no falló')),
      isA<FailureAjusteDeStockNoGuardado>(),
    );
  });

  test('dado un ajuste con espacios en los ids, cuando se guarda, se recortan', () async {
    await usecase(_params(ajusteId: ' a-9 ', colportorId: ' juan ', productoId: ' p-1 '));

    expect(
      (repo.ajustes.single.id, repo.ajustes.single.colportorId, repo.ajustes.single.productoId),
      ('a-9', 'juan', 'p-1'),
    );
  });
}
