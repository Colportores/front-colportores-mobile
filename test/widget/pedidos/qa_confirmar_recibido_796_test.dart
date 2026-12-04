// QA de «Confirmar lo recibido» cableado (vista 37C, HU-STK-009, #796): la pantalla real sobre la base real
// (Drift en memoria), sin el repositorio falso de #790. Lo que se mira es lo que vive la colportora: el conteo
// llega a la base y a la cola de subida, una falla a mitad de guardar no deja nada a medias ni traba el botón,
// un segundo toque no encola dos veces, y al volver a entrar el pedido sigue «Recibido».
import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/confirmar_recibido_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:colportores_mobile/features/pedidos/presentation/widgets/piezas_pedidos.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/deuda_casa_arnes.dart' show ConexionFija;
import '../../helpers/logger_mudo.dart';
import '../../helpers/pedidos_arnes.dart' show ahoraLocal;
import '../../helpers/pedidos_falsos.dart' show ArmadoFalso;

Finder _t(String texto) => find.text(texto, findRichText: true);

const _cta = Key('pedidos_boton_principal');
const _l1 = 'ped-1-l1'; // Salud y Hogar: 4
const _l2 = 'ped-1-l2'; // Nuestros Hijos: 2
const _l3 = 'ped-1-l3'; // Vida Feliz: 20

const _chico = Size(360, 640);

final _creado = DateTime.utc(2026, 10, 15, 12);

/// Una DB abierta de verdad para los providers.
class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

/// Todo lo que maneja una prueba: la base real, lo que se encoló y lo que se tocó de «Ver mi stock».
class _Mundo {
  _Mundo(this.db, this.encolador);

  final AppDatabase db;
  final EncoladorSyncEnMemoria encolador;
  var verMiStock = 0;

  Future<String> estado() async => (await db.select(db.pedidosCasaEditora).getSingle()).estado;

  Future<Map<String, int?>> recibido() async => {
    for (final f in await db.select(db.pedidoItems).get()) f.id: f.cantidadRecibida,
  };
}

Future<void> _sembrar(AppDatabase db, {String estado = 'DESPACHADO'}) async {
  await db
      .into(db.pedidosCasaEditora)
      .insert(
        PedidosCasaEditoraCompanion.insert(
          id: 'ped-1',
          colportorId: 'col-1',
          fechaPedido: _creado,
          estado: estado,
          montoTotal: const Value(1184000),
          numero: const Value(231),
          createdAt: _creado,
          updatedAt: _creado,
          syncVersion: const Value(7),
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

/// Monta «¿Qué te llegó?» sobre una base real con el pedido despachado y corre [cuerpo]; al final desmonta la
/// pantalla y cierra la base (si no, queda el temporizador de los streams de Drift).
void _prueba(
  String nombre,
  Future<void> Function(WidgetTester tester, _Mundo m) cuerpo, {
  Size tamano = _chico,
  double escala = 1,
  TipoConexion conexion = TipoConexion.wifi,
  EncoladorSyncEnMemoria? encolador,
  bool skip = false,
}) {
  testWidgets(nombre, skip: skip, (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    final m = _Mundo(db, encolador ?? EncoladorSyncEnMemoria());
    await tester.runAsync(() => _sembrar(db));
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbLocalProvider.overrideWith(() => _DbFija(db)),
          encoladorSyncProvider.overrideWithValue(m.encolador),
          armadoDelPedidoRepositoryProvider.overrideWithValue(ArmadoFalso()),
          relojPedidoProvider.overrideWithValue(() => ahoraLocal),
          verMiStockDesdeLosPedidosProvider.overrideWithValue((_) => m.verMiStock++),
          monitorConectividadProvider.overrideWithValue(ConexionFija(conexion)),
        ],
        child: MaterialApp(
          theme: temaClaro(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('abrir_recibir'),
                  onPressed: () =>
                      ConfirmarRecibidoPage.abrir(context, colportorId: 'col-1', pedidoId: 'ped-1'),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('abrir_recibir')));
    await _asentar(tester);
    try {
      await cuerpo(tester, m);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
      await tester.runAsync(db.close);
    }
  });
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _asentar(tester);
}

Future<void> _menos(WidgetTester tester, String linea, [int veces = 1]) async {
  for (var i = 0; i < veces; i++) {
    await _tocar(tester, find.byKey(Key('recibido_menos_$linea')));
  }
}

Future<void> _abrirLaHoja(WidgetTester tester) => _tocar(tester, find.byKey(_cta).last);

Future<void> _confirmarEnLaHoja(WidgetTester tester) =>
    _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));

void main() {
  group('El flujo sobre la base real', () {
    _prueba(
      'lo que llegó se guarda, se encola (líneas antes que el pedido) y la pantalla dice «Recibido»',
      (tester, m) async {
        expect(_t('¿Qué te llegó?'), findsOneWidget);
        await _menos(tester, _l2);
        await _abrirLaHoja(tester);
        expect(
          _t(
            'Se suman 25 productos a tu stock. Después no se cambia: si contaste mal, avisale a tu coordinador.',
          ),
          findsOneWidget,
        );
        await _confirmarEnLaHoja(tester);

        expect(tester.takeException(), isNull);
        expect(
          _t('Sumamos 25 a tu stock. Falta 1 de Nuestros Hijos: tu coordinador ya lo ve.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('pedido_recibido_p-hijos')), findsOneWidget);
        expect(_t('Ver mi stock'), findsOneWidget);
        expect(await tester.runAsync(m.estado), 'RECIBIDO');
        expect(await tester.runAsync(m.recibido), {_l1: 4, _l2: 1, _l3: 20});
        expect(
          [for (final e in m.encolador.encolados) e.entidad],
          ['pedido_item', 'pedido_item', 'pedido_item', 'pedido_casa_editora'],
        );
      },
    );

    _prueba('sin conexión se confirma igual: avisa que sube cuando vuelva y no muestra error', (
      tester,
      m,
    ) async {
      expect(
        _t('Sin conexión. Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva.'),
        findsOneWidget,
      );
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);

      expect(_t('Sumamos 26 a tu stock.'), findsOneWidget);
      expect(find.textContaining('No pudimos'), findsNothing);
      expect(await tester.runAsync(m.estado), 'RECIBIDO');
    }, conexion: TipoConexion.sinConexion);

    _prueba(
      'falla a mitad de encolar: no queda nada a medias, el botón vuelve a «Reintentar» y el conteo sigue',
      (tester, m) async {
        await _menos(tester, _l2);
        await _menos(tester, _l3, 5);
        await _abrirLaHoja(tester);
        await _confirmarEnLaHoja(tester);

        expect(tester.takeException(), isNull);
        expect(
          _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
          findsOneWidget,
        );
        expect(await tester.runAsync(m.estado), 'DESPACHADO', reason: 'todo o nada');
        expect(await tester.runAsync(m.recibido), {_l1: null, _l2: null, _l3: null});
        expect(_t('Guardando…'), findsNothing, reason: 'nada de «ocupado» trabado');
        final boton = find.byKey(_cta).last;
        expect(tester.widget<FilledButton>(boton).onPressed, isNotNull);
        expect(find.descendant(of: boton, matching: _t('Reintentar')), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('recibido_cantidad_$_l2'))).data, '1');
        expect(tester.widget<Text>(find.byKey(const Key('recibido_cantidad_$_l3'))).data, '15');

        // Vuelve el guardado: el reintento sube lo mismo que se había contado.
        m.encolador
          ..fallarCon = null
          ..encolados.clear();
        await _abrirLaHoja(tester);
        await _confirmarEnLaHoja(tester);

        expect(find.textContaining('Sumamos 20 a tu stock.'), findsOneWidget);
        expect(await tester.runAsync(m.estado), 'RECIBIDO');
        expect(await tester.runAsync(m.recibido), {_l1: 4, _l2: 1, _l3: 15});
        expect(m.encolador.encolados, hasLength(4));
      },
      encolador: EncoladorSyncEnMemoria(fallarCon: StateError('disco lleno'), fallarDespuesDe: 2),
    );

    _prueba(
      'un segundo toque al «Confirmar» de la hoja, en el mismo cuadro, guarda y encola una sola vez',
      (tester, m) async {
        await _abrirLaHoja(tester);
        final confirmar = find.byKey(const Key('recibido_hoja_confirmar'));
        await tester.tap(confirmar);
        await tester.tap(confirmar, warnIfMissed: false);
        await _asentar(tester);

        expect(m.encolador.encolados, hasLength(4));
        expect(find.textContaining('Sumamos 26 a tu stock.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    _prueba(
      'salir y volver a entrar después de confirmar: sigue «Recibido», sin volver a contar lo recibido',
      (tester, m) async {
        await _menos(tester, _l2);
        await _abrirLaHoja(tester);
        await _confirmarEnLaHoja(tester);
        expect(find.textContaining('Sumamos 25 a tu stock.'), findsOneWidget);
        await _tocar(tester, _t('Ver mi stock'));
        expect(m.verMiStock, 1);

        await tester.binding.handlePopRoute();
        await _asentar(tester);
        expect(find.byType(ConfirmarRecibidoPage), findsNothing);
        await tester.tap(find.byKey(const Key('abrir_recibir')));
        await _asentar(tester);

        // Como falta 1 de «Nuestros Hijos», la pantalla ofrece confirmar lo que llegó después, sin esperar a que
        // suba la primera recepción (#835): solo esa línea, nada de volver a contar lo que ya se confirmó.
        expect(find.byType(ResumenDeLoRecibido), findsNothing);
        expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
        expect(find.byKey(const Key('recibido_menos_$_l2')), findsOneWidget);
        expect(find.byKey(const Key('recibido_menos_$_l1')), findsNothing);
        expect(find.byKey(const Key('recibido_menos_$_l3')), findsNothing);
        expect(m.encolador.encolados, hasLength(4), reason: 'reentrar no encola nada');
      },
    );

    _prueba('al 200 % a 360x640 el flujo completo se puede hacer hasta «Recibido» sin overflow', (
      tester,
      m,
    ) async {
      await _menos(tester, _l2);
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(ResumenDeLoRecibido), findsOneWidget);
      expect(await tester.runAsync(m.estado), 'RECIBIDO');
    }, escala: 2);
  });

  group('Hallazgos', () {
    // QA #796 (arreglado) — tras una falla de guardado el aviso se inserta ARRIBA de la lista y la pantalla queda
    // donde estaba (abajo): la colportora toca «Confirmar», la hoja se cierra y no ve ni el aviso ni el botón.
    Future<void> falla(WidgetTester tester, {bool llegoMenos = true}) async {
      if (llegoMenos) await _menos(tester, _l2);
      await _abrirLaHoja(tester);
      await _confirmarEnLaHoja(tester);
      expect(find.textContaining('No pudimos guardar lo recibido'), findsOneWidget);
    }

    void avisoALaVista(WidgetTester tester) {
      final r = tester.getRect(find.textContaining('No pudimos guardar lo recibido'));
      final alto = tester.view.physicalSize.height;
      expect(
        r.top,
        greaterThanOrEqualTo(0),
        reason: 'el aviso de error quedó arriba, fuera de la vista',
      );
      expect(
        r.bottom,
        lessThanOrEqualTo(alto),
        reason: 'el aviso de error quedó fuera de la vista',
      );
    }

    _prueba(
      'QA #796: tras una falla (llegó menos, 360x640) el aviso «No pudimos guardar» queda a la vista',
      (tester, m) async {
        await falla(tester);
        avisoALaVista(tester);
      },
      encolador: EncoladorSyncEnMemoria(fallarCon: StateError('disco lleno')),
    );

    _prueba(
      'QA #796: tras una falla (todo llegó, 360x640 al 200 %) el aviso «No pudimos guardar» queda a la vista',
      (tester, m) async {
        await falla(tester, llegoMenos: false);
        avisoALaVista(tester);
      },
      escala: 2,
      encolador: EncoladorSyncEnMemoria(fallarCon: StateError('disco lleno')),
    );
  });
}
