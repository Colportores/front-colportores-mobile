// QA de #835 (HU-STK-009, «Llegó antes»), la pantalla real sobre la base real y una cola que escribe en
// `sync_queue`: de punta a punta, SIN señal en ningún momento, la colportora confirma lo recibido (19 de 20 de
// «Vida Feliz»), vuelve al pedido, ve «Falta llegar: 1», confirma lo que llegó y el pedido ya no pide nada, con las
// dos confirmaciones en la cola en orden. Se repite a 360×640 y 412×915 con el texto al 100 % y al 200 %, con las
// guías de accesibilidad (toque y etiquetas; el contraste de estas pantallas lo miden los `qa_llegada_tardia_823_guias`) en cada paso. Con `--dart-define=QA_CAPTURAS=true` deja
// capturas con las fuentes reales en `.dart_tool/qa_capturas/` (no se commitean).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/detalle_de_pedido_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/deuda_casa_arnes.dart' show ConexionFija;
import '../../helpers/logger_mudo.dart';
import '../../helpers/pedidos_arnes.dart' show ahoraLocal;
import '../../helpers/pedidos_falsos.dart' show ArmadoFalso;
import '../../helpers/qa_vista37_387_arnes.dart' show cargarFuentes37, conCapturas37;

Finder _t(String texto) => find.text(texto, findRichText: true);

const _l1 = 'ped-1-l1'; // Salud y Hogar: 4
const _l2 = 'ped-1-l2'; // Nuestros Hijos: 2
const _l3 = 'ped-1-l3'; // Vida Feliz: 20
final _creado = DateTime.utc(2026, 11, 20, 12);

class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

final class _Cola implements EncoladorSync {
  _Cola(this._db);

  final AppDatabase _db;
  var _n = 0;

  @override
  Future<void> encolar(
    String entidad,
    OperacionSync operacion,
    Map<String, Object?> payload,
  ) async {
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
            createdAt: DateTime.utc(2026, 12, 3, 14, 0, _n),
            state: EstadoJob.pending,
          ),
        );
  }
}

Future<void> _sembrar(AppDatabase db) async {
  await db
      .into(db.pedidosCasaEditora)
      .insert(
        PedidosCasaEditoraCompanion.insert(
          id: 'ped-1',
          colportorId: 'col-1',
          fechaPedido: _creado,
          estado: 'DESPACHADO',
          montoTotal: const Value(1184000),
          numero: const Value(231),
          createdAt: _creado,
          updatedAt: _creado,
          syncVersion: const Value(9),
        ),
      );
  for (final (id, producto, cantidad) in [
    (_l1, 'p-salud', 4),
    (_l2, 'p-hijos', 2),
    (_l3, 'p-vida', 20),
  ]) {
    await db
        .into(db.pedidoItems)
        .insert(
          PedidoItemsCompanion.insert(
            id: id,
            pedidoId: 'ped-1',
            productoId: producto,
            cantidad: cantidad,
            precioUnitario: const Value(100000),
            createdAt: _creado,
            updatedAt: _creado,
            syncVersion: const Value(3),
          ),
        );
  }
}

Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _asentar(tester);
}

Future<void> _capturar(WidgetTester tester, String nombre) async {
  if (!conCapturas37) return;
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(() async {
    final vista = tester.binding.renderViews.first;
    final capa = vista.debugLayer! as OffsetLayer;
    final img = await capa.toImage(Offset.zero & vista.size);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final dir = Directory('.dart_tool/qa_capturas')..createSync(recursive: true);
    File('${dir.path}/835_$nombre.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

Future<void> _guias(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  for (final tamano in const [Size(360, 640), Size(412, 915)]) {
    for (final escala in const [1.0, 2.0]) {
      final etiqueta = '${tamano.width.toInt()}x${tamano.height.toInt()}_${escala.toInt()}x';
      testWidgets(
        'sin señal de punta a punta: confirma 19 de 20, ve «Falta llegar: 1», confirma lo que llegó y no '
        'queda nada por pedir · $etiqueta',
        (tester) async {
          final manejador = tester.ensureSemantics();
          // Con las fuentes reales: con Ahem el texto al 200 % mide de más y la pantalla no es la que ve la persona.
          await cargarFuentes37(tester);
          final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
          await tester.runAsync(() => _sembrar(db));
          tester.view.physicalSize = tamano;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                dbLocalProvider.overrideWith(() => _DbFija(db)),
                encoladorSyncProvider.overrideWithValue(_Cola(db)),
                armadoDelPedidoRepositoryProvider.overrideWithValue(ArmadoFalso()),
                relojPedidoProvider.overrideWithValue(() => ahoraLocal),
                monitorConectividadProvider.overrideWithValue(
                  const ConexionFija(TipoConexion.sinConexion),
                ),
              ],
              child: MaterialApp(
                theme: temaClaro(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
                  child: child!,
                ),
                home: const DetalleDePedidoPage(colportorId: 'col-1', pedidoId: 'ped-1'),
              ),
            ),
          );
          await _asentar(tester);
          try {
            // 1. Despachado, sin señal.
            expect(_t('Confirmar lo recibido'), findsWidgets);
            expect(_t('Falta llegar: 1'), findsNothing);
            await _guias(tester);
            await _capturar(tester, '01_despachado_$etiqueta');

            // 2. Cuenta: de «Vida Feliz» llegaron 19 de 20.
            await _tocar(tester, find.text('Confirmar lo recibido').last);
            await _tocar(tester, find.byKey(const Key('recibido_menos_$_l3')));
            await _guias(tester);
            await _tocar(tester, find.byKey(const Key('pedidos_boton_principal')).last);
            await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));
            expect(find.textContaining('Sumamos 25 a tu stock.'), findsOneWidget);
            await _guias(tester);
            await _capturar(tester, '02_recibido_sin_subir_$etiqueta');

            // 3. Vuelve al pedido: ya dice cuánto falta y se puede confirmar lo que llegó, sin señal.
            await tester.binding.handlePopRoute();
            await _asentar(tester);
            expect(
              _t('Falta llegar: 1'),
              findsWidgets,
              reason: 'sin esperar a que suba la primera',
            );
            expect(find.byKey(const Key('pedido_confirmar_lo_que_llego')), findsOneWidget);
            expect(find.byKey(const Key('pedido_llegada_rechazada')), findsNothing);
            await _guias(tester);
            await _capturar(tester, '03_falta_llegar_local_$etiqueta');

            // 4. Al día siguiente, todavía sin señal, llega el que faltaba.
            await _tocar(tester, find.byKey(const Key('pedido_confirmar_lo_que_llego')));
            expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
            await _guias(tester);
            await _capturar(tester, '04_que_te_llego_$etiqueta');
            await _tocar(tester, find.byKey(const Key('pedidos_boton_principal')).last);
            await _guias(tester);
            await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));
            expect(
              _t('Sumamos 1 a tu stock. Ya llegó todo el pedido.'),
              findsOneWidget,
              reason: 'la hoja dice lo que sumó y que ya llegó todo',
            );
            await _guias(tester);
            await _capturar(tester, '05_llego_todo_$etiqueta');

            // 5. Vuelve al pedido: no pide nada más, y no se puede cambiar lo confirmado.
            await tester.binding.handlePopRoute();
            await _asentar(tester);
            expect(_t('Falta llegar: 1'), findsNothing);
            expect(find.byKey(const Key('pedido_confirmar_lo_que_llego')), findsNothing);
            await _guias(tester);
            await _capturar(tester, '06_pedido_completo_$etiqueta');

            // La cola: las dos confirmaciones de «Vida Feliz» en orden y cada una en su job.
            final jobs = (await tester.runAsync(
              () =>
                  (db.select(db.syncQueue)..orderBy([
                        (j) => OrderingTerm.asc(j.createdAt),
                        (j) => OrderingTerm.asc(j.id),
                      ]))
                      .get(),
            ))!;
            final columnas = [
              for (final j in jobs)
                [
                  j.rowPk,
                  for (final k in const ['cantidad_recibida', 'cantidad_recibida_tarde', 'estado'])
                    if ((jsonDecode(j.payload) as Map<String, Object?>).containsKey(k)) k,
                ].join(' '),
            ];
            expect(columnas, [
              '$_l1 cantidad_recibida',
              '$_l2 cantidad_recibida',
              '$_l3 cantidad_recibida',
              'ped-1 estado',
              '$_l3 cantidad_recibida_tarde',
            ]);
            expect([for (final j in jobs) j.state], everyElement(EstadoJob.pending));
          } finally {
            manejador.dispose();
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(milliseconds: 200));
            await tester.runAsync(db.close);
          }
        },
      );
    }
  }
}
