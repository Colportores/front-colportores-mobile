// Arnés del QA de #823 («Falta llegar» cableado, HU-STK-009 «Llegó tarde»): la pantalla real sobre la base real
// (Drift en memoria) con una cola que escribe en `sync_queue` como el motor, y las manos del servidor: bajar una
// fila con el pull, marcar un job como subido o rechazado. Lo que se prueba es lo que vive la colportora, no el
// detalle del data source.
import 'dart:convert';

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'deuda_casa_arnes.dart' show ConexionFija;
import 'logger_mudo.dart';
import 'pedidos_arnes.dart' show ahoraLocal;
import 'pedidos_falsos.dart' show ArmadoFalso;

const telefonoChico823 = Size(360, 640);
const telefonoGrande823 = Size(412, 915);

/// Salud y Hogar: 4 despachados, llegaron 4.
const linea1 = 'ped-1-l1';

/// Nuestros Hijos: 2 despachados, llegó 1, falta 1.
const linea2 = 'ped-1-l2';

/// Vida Feliz: 20 despachados, llegaron 18, faltan 2.
const linea3 = 'ped-1-l3';

const confirmarDelDetalle823 = Key('pedido_confirmar_lo_que_llego');

final _creado = DateTime.utc(2026, 10, 15, 12);

class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

/// La cola como el motor: cada cambio queda en `sync_queue` dentro de la transacción de quien encola.
final class ColaEnLaBase823 implements EncoladorSync {
  ColaEnLaBase823(this._db);

  final AppDatabase _db;
  Object? fallarCon;
  var _n = 0;

  @override
  Future<void> encolar(
    String entidad,
    OperacionSync operacion,
    Map<String, Object?> payload,
  ) async {
    if (fallarCon != null) throw fallarCon!;
    _n++;
    await _db
        .into(_db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'q-${_n.toString().padLeft(3, '0')}',
            clientOpId: 'op-$_n',
            entity: entidad,
            op: operacion.name,
            payload: jsonEncode(payload),
            rowPk: Value('${payload['id']}'),
            createdAt: DateTime.utc(2026, 12, 2, 14, 0, _n),
            state: EstadoJob.pending,
          ),
        );
  }
}

/// La base, su cola y lo que hace el servidor.
class Mundo823 {
  Mundo823(this.db) : cola = ColaEnLaBase823(db);

  final AppDatabase db;
  final ColaEnLaBase823 cola;

  Future<List<SyncQueueFila>> trabajos() => (db.select(
    db.syncQueue,
  )..orderBy([(j) => OrderingTerm.asc(j.createdAt), (j) => OrderingTerm.asc(j.id)])).get();

  Future<List<Map<String, Object?>>> payloads() async => [
    for (final j in await trabajos()) jsonDecode(j.payload) as Map<String, Object?>,
  ];

  Future<List<int>> totales() async => [
    for (final p in await payloads()) p['cantidad_recibida_tarde']! as int,
  ];

  /// El servidor rechaza el job [id] con [codigo] (lo que hace el motor al recibir un `invalid`).
  Future<void> rechazar(String id, String codigo) =>
      (db.update(db.syncQueue)..where((j) => j.id.equals(id))).write(
        SyncQueueCompanion(state: const Value(EstadoJob.invalid), code: Value(codigo)),
      );

  /// El job [id] ya subió y el servidor lo aplicó.
  Future<void> subio(String id) => (db.update(
    db.syncQueue,
  )..where((j) => j.id.equals(id))).write(const SyncQueueCompanion(state: Value(EstadoJob.done)));

  /// El pull trae la línea [linea] con lo que el servidor tiene: [tarde] llegado después y [falta].
  Future<void> pull(String linea, {required int tarde, required int falta}) =>
      (db.update(db.pedidoItems)..where((l) => l.id.equals(linea))).write(
        PedidoItemsCompanion(cantidadRecibidaTarde: Value(tarde), faltaLlegar: Value(falta)),
      );

  /// Un job rechazado que ya estaba en la cola al abrir la pantalla.
  Future<void> encolarRechazado(String linea, int total, String codigo, {int n = 0}) => db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: 'q-rechazo-$n',
          clientOpId: 'op-rechazo-$n',
          entity: 'pedido_item',
          op: 'update',
          payload: jsonEncode({'id': linea, 'cantidad_recibida_tarde': total}),
          rowPk: Value(linea),
          createdAt: DateTime.utc(2026, 12, 2, 13, 0, n),
          state: EstadoJob.invalid,
          code: Value(codigo),
        ),
      );
}

/// Un pedido de [colportor] `RECIBIDO` con las líneas `(id, producto, cantidad, recibida, falta)`.
Future<void> sembrarPedido823(
  AppDatabase db, {
  String id = 'ped-1',
  String colportor = 'col-1',
  String estado = 'RECIBIDO',
  int numero = 231,
  DateTime? fecha,
  List<(String, String, int, int?, int?)> lineas = const [
    (linea1, 'p-salud', 4, 4, 0),
    (linea2, 'p-hijos', 2, 1, 1),
    (linea3, 'p-vida', 20, 18, 2),
  ],
}) async {
  final f = fecha ?? _creado;
  await db
      .into(db.pedidosCasaEditora)
      .insert(
        PedidosCasaEditoraCompanion.insert(
          id: id,
          colportorId: colportor,
          fechaPedido: f,
          estado: estado,
          montoTotal: const Value(1184000),
          numero: Value(numero),
          createdAt: f,
          updatedAt: f,
          syncVersion: const Value(9),
        ),
      );
  for (final (lid, producto, cantidad, recibida, falta) in lineas) {
    await db
        .into(db.pedidoItems)
        .insert(
          PedidoItemsCompanion.insert(
            id: lid,
            pedidoId: id,
            productoId: producto,
            cantidad: cantidad,
            precioUnitario: const Value(100000),
            cantidadRecibida: Value(recibida),
            faltaLlegar: Value(falta),
            createdAt: f,
            updatedAt: f,
            syncVersion: const Value(3),
          ),
        );
  }
}

/// El stock que el servidor tiene de [producto].
Future<void> sembrarStock823(AppDatabase db, String producto, int cantidad) => db
    .into(db.stocks)
    .insert(
      StocksCompanion.insert(
        id: 'stk-$producto',
        usuarioId: 'col-1',
        productoId: producto,
        cantidadDisponible: Value(cantidad),
        createdAt: _creado,
        updatedAt: _creado,
        syncVersion: const Value(1),
      ),
    );

Future<void> asentar823(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tocar823(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await asentar823(tester);
}

/// Monta [pantalla] sobre una base real y corre [cuerpo]; al final desmonta y cierra la base (si no, queda el
/// temporizador de los streams de Drift). [sembrar] reemplaza lo que hay en la base.
Future<void> con823(
  WidgetTester tester,
  Widget pantalla,
  Future<void> Function(Mundo823 m) cuerpo, {
  Size tamano = telefonoChico823,
  double escala = 1,
  TipoConexion conexion = TipoConexion.wifi,
  Future<void> Function(AppDatabase db, Mundo823 m)? sembrar,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
  final m = Mundo823(db);
  await tester.runAsync(() async {
    if (sembrar != null) {
      await sembrar(db, m);
    } else {
      await sembrarPedido823(db);
    }
  });
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dbLocalProvider.overrideWith(() => _DbFija(db)),
        encoladorSyncProvider.overrideWithValue(m.cola),
        armadoDelPedidoRepositoryProvider.overrideWithValue(ArmadoFalso()),
        relojPedidoProvider.overrideWithValue(() => ahoraLocal),
        monitorConectividadProvider.overrideWithValue(ConexionFija(conexion)),
      ],
      child: MaterialApp(
        theme: temaClaro(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: pantalla,
      ),
    ),
  );
  await asentar823(tester);
  try {
    await cuerpo(m);
  } finally {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(db.close);
  }
}
