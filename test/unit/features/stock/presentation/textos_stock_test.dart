// Los textos de «Mi stock» y «Ajustar mi stock» (vista 40 C y D, #549): los del canvas, literales, y cómo se
// arman los que dependen de los datos.
import 'package:colportores_mobile/features/stock/domain/entities/mi_stock.dart';
import 'package:colportores_mobile/features/stock/presentation/textos_stock.dart';
import 'package:test/test.dart';

import '../../../../helpers/mi_stock_arnes.dart' show movimientoDeStock, productoDeStock;

// Jueves 03/12/2026, 14:40 en Montevideo.
final _ahora = DateTime.utc(2026, 12, 3, 17, 40);

void main() {
  group('los números', () {
    test('dado un negativo, cuando se escribe, lleva el signo menos de verdad', () {
      expect(TextosStock.cantidad(6), '6');
      expect(TextosStock.cantidad(0), '0');
      expect(TextosStock.cantidad(-3), '−3');
      expect(TextosStock.conSigno(10), '+10');
      expect(TextosStock.conSigno(-3), '−3');
      expect(TextosStock.conSigno(0), '0');
    });
  });

  group('lo que dice una fila de «Mi stock»', () {
    test('dado un ajuste de hoy, cuando se arma el renglón, lo dice con su motivo', () {
      final p = productoDeStock(
        'p-1',
        'Salud y Hogar',
        10,
        ajusteDeHoy: const AjusteDeHoy(
          sentido: SentidoDeAjuste.entran,
          cantidad: 10,
          motivo: MotivoDeAjuste.stockInicial,
        ),
      );

      expect(TextosStock.detalle(p), 'Ajustaste hoy: +10 por stock inicial');
    });

    test(
      'dado un ajuste de hoy de un motivo desconocido, cuando se arma el renglón, no lo inventa',
      () {
        final p = productoDeStock(
          'p-1',
          'Salud y Hogar',
          7,
          ajusteDeHoy: const AjusteDeHoy(sentido: SentidoDeAjuste.salen, cantidad: 3, motivo: null),
        );

        expect(TextosStock.detalle(p), 'Ajustaste hoy: −3');
      },
    );

    test('dado un descuadre, cuando se arma, pide revisar y la etiqueta es «Revisar»', () {
      final p = productoDeStock('p-1', 'Nuestros Hijos', -3, delServidor: 2, entregadoSinSubir: 5);

      expect(TextosStock.detalle(p), 'Revisá: entregaste más de lo registrado');
      expect(TextosStock.etiqueta(p), 'Revisar');
      expect(TextosStock.glifo(p), '!');
    });

    test(
      'dado lo sin subir, cuando se arma, dice de cuánto a cuánto y la etiqueta es «Sin subir»',
      () {
        final baja = productoDeStock('p-1', 'Salud y Hogar', 6, delServidor: 9);
        final sube = productoDeStock('p-1', 'Salud y Hogar', 12, delServidor: 6);
        final nueva = productoDeStock('p-1', 'Salud y Hogar', 10);

        expect(TextosStock.detalle(baja), 'Bajó de 9 a 6 · sin subir');
        expect(TextosStock.detalle(sube), 'Subió de 6 a 12 · sin subir');
        expect(TextosStock.etiqueta(baja), 'Sin subir');
        expect(TextosStock.etiqueta(nueva), isNull);
      },
    );

    test('dado lo que falta entregar y el último pedido, cuando se arma, los junta', () {
      final p = productoDeStock(
        'p-1',
        'Salud y Hogar',
        6,
        porEntregar: 2,
        ultimoPedido: DateTime.utc(2026, 10, 15, 15),
      );

      expect(TextosStock.detalle(p), '2 por entregar · Último pedido 15/10');
      expect(TextosStock.detalle(productoDeStock('p-2', 'X', 1)), isNull);
      expect(TextosStock.lecturaDeLaFila(productoDeStock('p-2', 'X', 1)), isNull);
    });

    test(
      'dado el último pedido a las 23:30 de Montevideo, cuando se arma, usa el día de Montevideo',
      () {
        final p = productoDeStock('p-1', 'X', 1, ultimoPedido: DateTime.utc(2026, 10, 16, 2, 30));

        expect(TextosStock.detalle(p), 'Último pedido 15/10');
      },
    );

    test(
      'dado cada categoría, cuando se dice de qué es, distingue bonificables, misioneros y revistas',
      () {
        expect(
          TextosStock.deQueEs(productoDeStock('1', 'a', 1, esBonificable: true)),
          'LIBRO · BONIFICABLE',
        );
        expect(TextosStock.deQueEs(productoDeStock('1', 'a', 1)), 'LIBRO');
        expect(
          TextosStock.deQueEs(
            productoDeStock('1', 'a', 1, categoria: CategoriaDelStock.misioneros),
          ),
          'MISIONERO',
        );
        expect(
          TextosStock.deQueEs(productoDeStock('1', 'a', 1, categoria: CategoriaDelStock.revistas)),
          'REVISTA',
        );
        expect(
          TextosStock.deQueEs(
            productoDeStock('1', 'a', 1, categoria: CategoriaDelStock.materiales),
          ),
          'MATERIAL',
        );
      },
    );

    test('dado el pie, cuando no hay hora de la última bajada, no afirma ninguna', () {
      expect(
        TextosStock.actualizado(null, _ahora),
        'Ya descuenta lo que entregaste en el teléfono.',
      );
      expect(
        TextosStock.actualizado(DateTime.utc(2026, 12, 3, 0, 0), _ahora),
        'Actualizado ayer 21:00. Ya descuenta lo que entregaste en el teléfono.',
      );
    });
  });

  group('el aviso del descuadre', () {
    test(
      'dado un descuadre por entregas sin subir, cuando se arma, dice lo registrado y lo entregado',
      () {
        final p = productoDeStock(
          'p-2',
          'Nuestros Hijos',
          -3,
          delServidor: 2,
          entregadoSinSubir: 5,
        );

        expect(
          TextosStock.descuadreDe(p),
          'Nuestros Hijos: tu stock registrado era 2 y entregaste 5. Contá cuántos tenés y ajustá tu stock.',
        );
      },
    );

    test('dado que el servidor ya lo trae en negativo, cuando se arma, dice cuánto quedó', () {
      final p = productoDeStock('p-2', 'Nuestros Hijos', -3);

      expect(
        TextosStock.descuadreDe(p),
        'Nuestros Hijos: tu stock quedó en −3. Contá cuántos tenés y ajustá tu stock.',
      );
    });
  });

  group('el historial de un libro', () {
    final hoy = DateTime.utc(2026, 12, 3, 17, 10);
    final ayer = DateTime.utc(2026, 12, 2, 12, 12);
    final viejo = DateTime.utc(2026, 10, 22, 15);

    test(
      'dado el día del movimiento, cuando se arma la línea de arriba, dice hoy, ayer o la fecha',
      () {
        expect(
          TextosStock.lineaDeArriba(
            movimientoDeStock('1', ClaseDeMovimiento.entrega, hoy, -3),
            _ahora,
          ),
          'HOY 14:10 · ENTREGA',
        );
        expect(
          TextosStock.lineaDeArriba(
            movimientoDeStock('1', ClaseDeMovimiento.entrega, ayer, -3),
            _ahora,
          ),
          'AYER 09:12 · ENTREGA',
        );
        expect(
          TextosStock.lineaDeArriba(
            movimientoDeStock('1', ClaseDeMovimiento.transferenciaQueSale, viejo, -2),
            _ahora,
          ),
          '22/10 · TRANSFERENCIA',
        );
        expect(
          TextosStock.lineaDeArriba(
            movimientoDeStock(
              '1',
              ClaseDeMovimiento.pedidoRecibido,
              viejo,
              10,
              numeroDePedido: 139,
            ),
            _ahora,
          ),
          '22/10 · PEDIDO 0139',
        );
        expect(
          TextosStock.lineaDeArriba(
            movimientoDeStock('1', ClaseDeMovimiento.otro, viejo, 1),
            _ahora,
          ),
          '22/10 · MOVIMIENTO',
        );
      },
    );

    test('dado cada clase, cuando se arma el título, dice qué fue', () {
      String t(
        ClaseDeMovimiento c, {
        String? contraparte,
        String? talonario,
        MotivoDeAjuste? motivo,
      }) => TextosStock.tituloDelMovimiento(
        movimientoDeStock(
          '1',
          c,
          hoy,
          1,
          contraparte: contraparte,
          talonario: talonario,
          motivo: motivo,
        ),
      );

      expect(t(ClaseDeMovimiento.entrega, talonario: '0042'), 'Venta 0042');
      expect(t(ClaseDeMovimiento.entrega), 'Entrega de una venta');
      expect(
        t(ClaseDeMovimiento.entregaAnulada, talonario: '0042'),
        'Venta 0042 · entrega anulada',
      );
      expect(
        t(ClaseDeMovimiento.transferenciaQueSale, contraparte: 'Ana Pereira'),
        'A Ana Pereira',
      );
      expect(
        t(ClaseDeMovimiento.transferenciaQueEntra, contraparte: 'Ana Pereira'),
        'De Ana Pereira',
      );
      expect(t(ClaseDeMovimiento.transferenciaQueSale), 'A otro colportor');
      expect(t(ClaseDeMovimiento.ajuste, motivo: MotivoDeAjuste.conteo), 'Conteo');
      expect(t(ClaseDeMovimiento.ajuste), 'Ajuste');
      expect(t(ClaseDeMovimiento.pedidoRecibido), 'Recibido');
    });

    test('dado lo que ya subió o no, cuando se arma el detalle, dice lo que importa', () {
      String? d(
        ClaseDeMovimiento c, {
        bool sinSubir = false,
        bool rechazado = false,
        bool ella = false,
      }) => TextosStock.detalleDelMovimiento(
        movimientoDeStock(
          '1',
          c,
          hoy,
          1,
          sinSubir: sinSubir,
          rechazado: rechazado,
          loCargoElla: ella,
        ),
      );

      expect(d(ClaseDeMovimiento.entrega, sinSubir: true), 'Sin subir');
      expect(d(ClaseDeMovimiento.ajuste, sinSubir: true), 'Lo cargaste vos · Sin subir');
      expect(d(ClaseDeMovimiento.ajuste, ella: true), 'Lo cargaste vos');
      expect(d(ClaseDeMovimiento.ajuste), isNull);
      expect(d(ClaseDeMovimiento.pedidoRecibido), 'Casa editora');
      expect(d(ClaseDeMovimiento.transferenciaQueSale), 'Autorizada');
      expect(d(ClaseDeMovimiento.entrega), isNull);
      expect(
        d(ClaseDeMovimiento.ajuste, rechazado: true),
        'No se aceptó y no cuenta: si hace falta, hacé el ajuste de nuevo.',
      );
    });

    test('dado el subtítulo del libro, cuando se arma, dice la clase y lo que tengo', () {
      expect(
        TextosStock.subtituloDelLibro(productoDeStock('1', 'a', 6, esBonificable: true)),
        'Libro bonificable · tenés 6',
      );
      expect(TextosStock.subtituloDelLibro(productoDeStock('1', 'a', -2)), 'Libro · tenés −2');
      expect(
        TextosStock.subtituloDelLibro(
          productoDeStock('1', 'a', 12, categoria: CategoriaDelStock.misioneros),
        ),
        'Misionero · tenés 12',
      );
      expect(TextosStock.ajustarEste(productoDeStock('1', 'a', 1)), 'Ajustar este libro');
      expect(
        TextosStock.ajustarEste(
          productoDeStock('1', 'a', 1, categoria: CategoriaDelStock.revistas),
        ),
        'Ajustar este producto',
      );
    });
  });

  group('el ajuste', () {
    test(
      'dado un ajuste, cuando se confirma, el texto dice qué entra o sale, por qué y cuánto queda',
      () {
        expect(
          TextosStock.confirmarTexto(
            nombre: 'Salud y Hogar',
            sentido: SentidoDeAjuste.entran,
            cantidad: 10,
            motivo: MotivoDeAjuste.stockInicial,
            queda: 10,
          ),
          'Salud y Hogar: entran 10 por stock inicial y te quedan 10. Después no se edita: si te equivocás, hacés otro ajuste. Tu coordinadora lo ve en tu historial.',
        );
        expect(
          TextosStock.ajusteGuardado('Salud y Hogar', 10),
          'Ajuste guardado. Salud y Hogar quedó en 10.',
        );
      },
    );

    test(
      'dado que salen más de los que tengo, cuando se avisa, dice cuántos tenía y cómo seguir',
      () {
        expect(
          TextosStock.salenMasDeLosQueTenes(6, 8),
          'Tenés 6: no pueden salir 8. Si contaste y tenés menos, poné cuántos salen hasta llegar a lo que contaste.',
        );
      },
    );

    test('dado cada motivo, cuando se lista, son los tres del canvas y nada más', () {
      expect(
        [for (final m in MotivoDeAjuste.values) m.rotulo],
        ['Stock inicial', 'Libros dañados', 'Conteo'],
      );
      expect(
        [for (final m in MotivoDeAjuste.values) m.codigo],
        ['STOCK_INICIAL', 'LIBROS_DANIADOS', 'CONTEO'],
      );
      expect(MotivoDeAjuste.desdeCodigo('CONTEO'), MotivoDeAjuste.conteo);
      expect(MotivoDeAjuste.desdeCodigo('OTRO'), isNull);
      expect(MotivoDeAjuste.desdeCodigo(null), isNull);
    });

    test('dado cada sentido, cuando sube, es el tipo que el servidor conoce', () {
      expect(SentidoDeAjuste.entran.tipo, 'AJUSTE_ENTRADA');
      expect(SentidoDeAjuste.salen.tipo, 'AJUSTE_SALIDA');
    });
  });
}
