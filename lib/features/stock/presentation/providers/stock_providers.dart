import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/database/database_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/sync/sync_providers.dart';
import '../../data/datasources/ajuste_de_stock_local_data_source_drift.dart';
import '../../data/datasources/mi_stock_local_data_source.dart';
import '../../data/repositories/mi_stock_repository_impl.dart';
import '../../domain/entities/mi_stock.dart';
import '../../domain/repositories/mi_stock_repository.dart';
import '../../domain/usecases/ajustar_stock_use_case.dart';

// Cableado de «Mi stock» y «Ajustar mi stock» (HU-STK-004, #549). Presentation conoce domain; data se inyecta
// acá.

/// Riverpod 3 reintenta solo un provider que falla (10 veces, con espera) y mientras tanto la pantalla seguiría
/// en «cargando»: las de la vista 40 C muestran el error con «Reintentar» (40C·07), así que no reintentan solas.
Duration? _sinReintentos(int reintentos, Object error) => null;

/// El reloj de «Mi stock» (el «hoy» de un ajuste y de un movimiento); un test lo reemplaza.
final relojStockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Generador de UUID v7 del movimiento de ajuste; un test lo reemplaza para fijar el id.
final generadorIdAjusteProvider = Provider<String Function()>((ref) => const Uuid().v7);

/// Lo que se lee y se ajusta del stock, sobre la DB local cifrada. Sin DB abierta no hay dónde leer ni guardar:
/// lanza, y quien lo lee lo traduce a un error de la pantalla.
final miStockRepositoryProvider = Provider<MiStockRepository>((ref) {
  final db = ref.watch(dbLocalProvider);
  if (db == null) throw StateError('La base de datos local no está abierta');
  return MiStockRepositoryImpl(
    MiStockLocalDataSource(db, ahora: ref.watch(relojStockProvider)),
    AjusteDeStockLocalDataSourceDrift(db, encolador: ref.watch(encoladorSyncProvider)),
  );
});

/// Ajusta el stock propio (40D).
final ajustarStockUseCaseProvider = Provider<AjustarStockUseCase>(
  (ref) => AjustarStockUseCase(
    ref.watch(miStockRepositoryProvider),
    ahora: ref.watch(relojStockProvider),
  ),
);

/// Los productos de los que [colportorId] tiene stock, con lo que tiene ahora, cada vez que cambian. Sin DB
/// abierta, el error de lectura (40C·07).
final miStockProvider = StreamProvider.autoDispose.family<List<ProductoEnMiStock>, String>((
  ref,
  colportorId,
) {
  if (ref.watch(dbLocalProvider) == null) return Stream.error(const FailureMiStockNoDisponible());
  return ref.watch(miStockRepositoryProvider).observar(colportorId);
}, retry: _sinReintentos);

/// Lo que se puede ajustar (todo lo que se vende y lo que ya tiene stock) con lo que [colportorId] tiene de
/// cada uno (40D·03). Sin DB, el error de lectura.
final productosAjustablesProvider = StreamProvider.autoDispose
    .family<List<ProductoEnMiStock>, String>((ref, colportorId) {
      if (ref.watch(dbLocalProvider) == null) {
        return Stream.error(const FailureMiStockNoDisponible());
      }
      return ref.watch(miStockRepositoryProvider).observarAjustables(colportorId);
    }, retry: _sinReintentos);

/// De quién y de qué producto es un historial.
typedef DeQuienYDeQue = ({String colportorId, String productoId});

/// El historial de un producto (40C·08), el más nuevo primero. Sin DB, el error de lectura.
final movimientosDelProductoProvider = StreamProvider.autoDispose
    .family<List<MovimientoDeStock>, DeQuienYDeQue>((ref, clave) {
      if (ref.watch(dbLocalProvider) == null) {
        return Stream.error(const FailureMiStockNoDisponible());
      }
      return ref
          .watch(miStockRepositoryProvider)
          .observarMovimientos(clave.colportorId, clave.productoId);
    }, retry: _sinReintentos);
