// «Confirmar lo que llegó» cableado (HU-STK-009, #823; backend-supabase 0217, «Llegó tarde»): la pantalla real
// sobre la base real (Drift en memoria), con una cola de sync que escribe en `sync_queue` como el motor. Lo que
// se mira es lo que vive la colportora: lo que llegó se encola (un update por línea con el total), «Falta llegar»
// baja al instante y el detalle lo dice al volver a entrar; una falla a mitad de guardar no deja nada a medias
// ni traba el botón; un segundo toque no encola dos veces; y si el servidor rechazó lo confirmado, el aviso
// dice qué pasó y se puede volver a confirmar. «Mis pedidos» dice «Falta llegar: N» en la fila.
import 'dart:convert';

import 'package:colportores_mobile/core/conectividad/conectividad_providers.dart';
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/encolador_sync.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/datos/sync_queue_table.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/detalle_de_pedido_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/pages/mis_pedidos_page.dart';
import 'package:colportores_mobile/features/pedidos/presentation/providers/pedidos_providers.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/deuda_casa_arnes.dart' show ConexionFija;
import '../../helpers/logger_mudo.dart';
import '../../helpers/pedidos_arnes.dart' show ahoraLocal;
import '../../helpers/pedidos_falsos.dart' show ArmadoFalso;

Finder _t(String texto) => find.text(texto, findRichText: true);

const _l1 = 'ped-1-l1'; // Salud y Hogar: 4, llegaron 4
const _l2 = 'ped-1-l2'; // Nuestros Hijos: 2, llegó 1, falta 1
const _l3 = 'ped-1-l3'; // Vida Feliz: 20, llegaron 18, faltan 2
const _confirmarDelDetalle = Key('pedido_confirmar_lo_que_llego');
const _chico = Size(360, 640);

final _creado = DateTime.utc(2026, 10, 15, 12);

/// Una DB abierta de verdad para los providers.
class _DbFija extends DbLocalNotifier {
  _DbFija(this._base);

  final AppDatabase _base;

  @override
  AppDatabase? build() => _base;
}

/// La cola como el motor: cada cambio queda en `sync_queue` dentro de la transacción de quien encola.
final class _ColaEnLaBase implements EncoladorSync {
  _ColaEnLaBase(this._db);

  final AppDatabase _db;

  /// Si no es `null`, [encolar] lo lanza (después de [fallarDespuesDe] éxitos).
  Object? fallarCon;
  var fallarDespuesDe = 0;
  var _n = 0;
  var _hechos = 0;

  @override
  Future<void> encolar(
    String entidad,
    OperacionSync operacion,
    Map<String, Object?> payload,
  ) async {
    if (fallarCon != null && _hechos >= fallarDespuesDe) throw fallarCon!;
    _hechos++;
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

/// Lo que maneja una prueba: la base real y su cola.
class _Mundo {
  _Mundo(this.db) : cola = _ColaEnLaBase(db);

  final AppDatabase db;
  final _ColaEnLaBase cola;

  Future<List<SyncQueueFila>> trabajos() => (db.select(
    db.syncQueue,
  )..orderBy([(j) => OrderingTerm.asc(j.createdAt), (j) => OrderingTerm.asc(j.id)])).get();

  Future<List<int>> totalesEncolados() async => [
    for (final j in await trabajos())
      (jsonDecode(j.payload) as Map<String, Object?>)['cantidad_recibida_tarde']! as int,
  ];
}

Future<void> _sembrar(AppDatabase db) async {
  await db
      .into(db.pedidosCasaEditora)
      .insert(
        PedidosCasaEditoraCompanion.insert(
          id: 'ped-1',
          colportorId: 'col-1',
          fechaPedido: _creado,
          estado: 'RECIBIDO',
          montoTotal: const Value(1184000),
          numero: const Value(231),
          createdAt: _creado,
          updatedAt: _creado,
          syncVersion: const Value(9),
        ),
      );
  for (final (id, producto, cantidad, recibida, falta) in [
    (_l1, 'p-salud', 4, 4, 0),
    (_l2, 'p-hijos', 2, 1, 1),
    (_l3, 'p-vida', 20, 18, 2),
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
            cantidadRecibida: Value(recibida),
            faltaLlegar: Value(falta),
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

/// Monta [pantalla] sobre una base real con el pedido recibido y corre [cuerpo]; al final desmonta y cierra la
/// base (si no, queda el temporizador de los streams de Drift).
void _prueba(
  String nombre,
  Future<void> Function(WidgetTester tester, _Mundo m) cuerpo, {
  Widget pantalla = const DetalleDePedidoPage(colportorId: 'col-1', pedidoId: 'ped-1'),
  Size tamano = _chico,
  double escala = 1,
  TipoConexion conexion = TipoConexion.wifi,
  Future<void> Function(AppDatabase db, _Mundo m)? antes,
}) {
  testWidgets(nombre, (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
    final m = _Mundo(db);
    await tester.runAsync(() async {
      await _sembrar(db);
      await antes?.call(db, m);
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

/// Encola un job rechazado por el servidor de lo que llegó tarde de [linea].
Future<void> _rechazar(AppDatabase db, String linea, int total, String codigo) => db
    .into(db.syncQueue)
    .insert(
      SyncQueueCompanion.insert(
        id: 'q-rechazo',
        clientOpId: 'op-rechazo',
        entity: 'pedido_item',
        op: 'update',
        payload: jsonEncode({'id': linea, 'cantidad_recibida_tarde': total}),
        rowPk: Value(linea),
        createdAt: DateTime.utc(2026, 12, 2, 13),
        state: EstadoJob.invalid,
        code: Value(codigo),
      ),
    );

Future<void> _abrirContar(WidgetTester tester) => _tocar(tester, find.byKey(_confirmarDelDetalle));

Future<void> _confirmar(WidgetTester tester) async {
  await _tocar(tester, find.text('Confirmar lo que llegó').last);
  await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));
}

void main() {
  group('lo que llegó, sobre la base real', () {
    _prueba(
      'se confirma sin señal: se encola un update por línea con el total, la pantalla suma al stock y «Falta '
      'llegar» baja',
      (tester, m) async {
        expect(_t('Falta llegar: 3'), findsOneWidget);
        await _abrirContar(tester);
        expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
        // Sin decisión de la coordinadora «en espera» no es de nadie: lo que no llegó «sigue faltando» (#832).
        expect(
          _t(
            'Contá solo lo que faltaba. Si llegó menos, bajá la cantidad: lo demás sigue faltando.',
          ),
          findsOneWidget,
        );
        // Llegó lo de Hijos y 1 de los 2 de Vida.
        await _tocar(tester, find.byKey(const Key('recibido_menos_$_l3')));
        await _tocar(tester, find.text('Confirmar lo que llegó').last);
        expect(
          _t(
            'Se suman 2 productos a tu stock. Después no se cambia: si contaste mal, avisale a tu coordinador.',
          ),
          findsOneWidget,
        );
        await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));

        expect(tester.takeException(), isNull);
        expect(_t('Sumamos 2 a tu stock. Todavía falta llegar: 1.'), findsOneWidget);
        expect(await tester.runAsync(m.totalesEncolados), [1, 1]);
        final jobs = await tester.runAsync(m.trabajos);
        expect([for (final j in jobs!) j.entity], ['pedido_item', 'pedido_item']);
        expect([for (final j in jobs) j.rowPk], [_l2, _l3]);
      },
      conexion: TipoConexion.sinConexion,
    );

    _prueba(
      'al volver al detalle, «Falta llegar» ya cuenta lo confirmado aunque todavía no haya subido',
      (tester, m) async {
        await _abrirContar(tester);
        await _confirmar(tester);

        await tester.binding.handlePopRoute();
        await _asentar(tester);

        expect(_t('Falta llegar: 3'), findsNothing);
        expect(find.byKey(_confirmarDelDetalle), findsNothing, reason: 'ya llegó todo');
        expect(find.byKey(const Key('pedido_falta_llegar')), findsNothing);
        expect(_t('4 de 4'), findsOneWidget);
        expect(_t('2 de 2'), findsOneWidget);
        expect(_t('20 de 20'), findsOneWidget);
      },
    );

    _prueba(
      'una falla a mitad de encolar no deja nada a medias: «Reintentar» con el mismo conteo y el botón libre',
      (tester, m) async {
        m.cola
          ..fallarCon = StateError('motor apagado')
          ..fallarDespuesDe = 1;
        await _abrirContar(tester);
        await _confirmar(tester);

        expect(tester.takeException(), isNull);
        expect(
          _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
          findsOneWidget,
        );
        expect(_t('Guardando…'), findsNothing, reason: 'nada de «ocupado» trabado');
        final boton = find.byKey(const Key('pedidos_boton_principal')).last;
        expect(tester.widget<FilledButton>(boton).onPressed, isNotNull);
        expect(find.descendant(of: boton, matching: _t('Reintentar')), findsOneWidget);
        expect(await tester.runAsync(m.trabajos), isEmpty, reason: 'todo o nada');

        // Vuelve el guardado: el reintento sube lo mismo.
        m.cola.fallarCon = null;
        await _tocar(tester, boton);
        await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));

        expect(_t('Sumamos 3 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
        expect(await tester.runAsync(m.totalesEncolados), [1, 2]);
      },
    );

    _prueba('un segundo toque en «Confirmar» de la hoja no encola dos veces', (tester, m) async {
      await _abrirContar(tester);
      await _tocar(tester, find.text('Confirmar lo que llegó').last);
      final confirmar = find.byKey(const Key('recibido_hoja_confirmar'));
      await tester.tap(confirmar);
      await tester.tap(confirmar, warnIfMissed: false);
      await _asentar(tester);

      expect(await tester.runAsync(m.totalesEncolados), [1, 2]);
    });

    _prueba('con el texto al 200 % y 360 dp el detalle y la pantalla de contar no se desbordan', (
      tester,
      m,
    ) async {
      expect(tester.takeException(), isNull);
      await _abrirContar(tester);
      expect(tester.takeException(), isNull);
      expect(_t('¿Qué te llegó ahora?'), findsOneWidget);
    }, escala: 2);
  });

  group('lo que el servidor no aceptó', () {
    _prueba(
      'RC005: el aviso dice que el pedido no terminó de sincronizar (sin culpar a la coordinadora), la línea '
      'sigue como la tiene el servidor y se puede volver a confirmar',
      (tester, m) async {
        expect(
          _t(
            'Todavía no se pudo confirmar lo que llegó: el pedido no terminó de sincronizar. Esperá a tener '
            'señal y volvé a confirmarlo. No perdiste nada.',
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('pedido_llegada_rechazada')),
            matching: find.textContaining('coordinador'),
          ),
          findsNothing,
        );
        expect(_t('Falta llegar: 3'), findsOneWidget);
        expect(find.byKey(_confirmarDelDetalle), findsOneWidget);

        await _abrirContar(tester);
        expect(find.byKey(const Key('recibido_llegada_rechazada')), findsOneWidget);
        await _confirmar(tester);

        expect(_t('Sumamos 3 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
        // El rechazado sigue en la cola (nada se borra) y los dos nuevos suben el total de cada línea.
        expect(await tester.runAsync(m.totalesEncolados), [2, 1, 2]);
        await tester.binding.handlePopRoute();
        await _asentar(tester);
        expect(find.byKey(const Key('pedido_llegada_rechazada')), findsNothing);
      },
      antes: (db, m) => _rechazar(db, _l3, 2, 'RC005'),
    );

    for (final (codigo, texto) in [
      (
        'RC003',
        'No se pudo confirmar lo que llegó: contaste más de lo que faltaba. Revisá lo que te llegó y volvé a '
            'confirmarlo.',
      ),
      (
        'RC004',
        'No se pudo confirmar lo que llegó: la fecha u hora de tu teléfono no coincide con las del pedido. '
            'Revisá que estén bien y volvé a confirmarlo.',
      ),
      (
        '42501',
        'No se pudo confirmar lo que llegó: el servidor no lo dejó confirmar (por ejemplo, porque ya estaba '
            'confirmado). Avisale a tu coordinador.',
      ),
      (
        'XX000',
        'No se pudo confirmar lo que llegó: el servidor no lo aceptó. Volvé a confirmarlo y, si sigue igual, '
            'avisale a tu coordinador.',
      ),
    ]) {
      _prueba('el rechazo $codigo dice qué pasó y qué hacer', (tester, m) async {
        expect(_t(texto), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, antes: (db, m) => _rechazar(db, _l3, 2, codigo));
    }
  });

  group('Mis pedidos', () {
    _prueba('la fila de un pedido recibido al que le falta algo dice «Falta llegar: N»', (
      tester,
      m,
    ) async {
      expect(find.textContaining('Falta llegar: 3'), findsOneWidget);
      expect(find.textContaining('26 productos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, pantalla: const MisPedidosPage(colportorId: 'col-1'));

    _prueba(
      'cuando ya llegó todo lo confirmado, la fila deja de decirlo',
      (tester, m) async {
        expect(find.textContaining('Falta llegar'), findsNothing);
      },
      pantalla: const MisPedidosPage(colportorId: 'col-1'),
      antes: (db, m) async {
        await m.cola.encolar('pedido_item', OperacionSync.update, {
          'id': _l2,
          'cantidad_recibida_tarde': 1,
        });
        await m.cola.encolar('pedido_item', OperacionSync.update, {
          'id': _l3,
          'cantidad_recibida_tarde': 2,
        });
      },
    );

    _prueba(
      'la fila con el texto al 200 % y 360 dp no se desborda y se lee entera',
      (tester, m) async {
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Falta llegar: 3'), findsOneWidget);
      },
      pantalla: const MisPedidosPage(colportorId: 'col-1'),
      escala: 2,
    );
  });

  group('la primera recepción todavía no subió (#835)', () {
    /// Mariela confirmó lo recibido sin señal: el pedido está `RECIBIDO` en el teléfono, sus tres líneas
    /// contadas, y los jobs de la primera recepción siguen en la cola. El servidor todavía no devolvió
    /// `falta_llegar`.
    Future<void> sinSubir(AppDatabase db, _Mundo m) async {
      await db.update(db.pedidoItems).write(const PedidoItemsCompanion(faltaLlegar: Value(null)));
      var n = 0;
      for (final (entidad, payload) in [
        ('pedido_item', {'id': _l1, 'cantidad_recibida': 4}),
        ('pedido_item', {'id': _l2, 'cantidad_recibida': 1}),
        ('pedido_item', {'id': _l3, 'cantidad_recibida': 18}),
        ('pedido_casa_editora', {'id': 'ped-1', 'estado': 'RECIBIDO'}),
      ]) {
        n++;
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-recepcion-$n',
                clientOpId: 'op-recepcion-$n',
                entity: entidad,
                op: 'update',
                payload: jsonEncode(payload),
                rowPk: Value('${payload['id']}'),
                createdAt: DateTime.utc(2026, 12, 2, 13, 0, n),
                state: EstadoJob.pending,
              ),
            );
      }
    }

    _prueba(
      'sin señal ya dice «Falta llegar: 3» y deja confirmar lo que llegó: la segunda confirmación queda '
      'detrás de la primera, cada una en su job',
      (tester, m) async {
        expect(_t('Falta llegar: 3'), findsOneWidget);
        expect(find.byKey(_confirmarDelDetalle), findsOneWidget);
        await _abrirContar(tester);
        await _confirmar(tester);

        expect(tester.takeException(), isNull);
        expect(_t('Sumamos 3 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
        final jobs = (await tester.runAsync(m.trabajos))!;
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
          '$_l2 cantidad_recibida_tarde',
          '$_l3 cantidad_recibida_tarde',
        ]);
        expect([for (final j in jobs) j.state], everyElement(EstadoJob.pending));
      },
      conexion: TipoConexion.sinConexion,
      antes: sinSubir,
    );

    _prueba(
      'una falla a mitad de encolar no deja nada a medias ni traba el botón, y el reintento sube lo mismo',
      (tester, m) async {
        m.cola
          ..fallarCon = StateError('motor apagado')
          ..fallarDespuesDe = 1;
        await _abrirContar(tester);
        await _confirmar(tester);

        expect(
          _t('No pudimos guardar lo recibido. Tu stock no cambió: probá de nuevo.'),
          findsOneWidget,
        );
        expect(_t('Guardando…'), findsNothing);
        expect(
          await tester.runAsync(m.trabajos),
          hasLength(4),
          reason: 'solo la primera recepción',
        );
        expect(_t('¿Qué te llegó ahora?'), findsOneWidget);

        m.cola.fallarCon = null;
        await _tocar(tester, find.byKey(const Key('pedidos_boton_principal')).last);
        await _tocar(tester, find.byKey(const Key('recibido_hoja_confirmar')));
        expect(_t('Sumamos 3 a tu stock. Ya llegó todo el pedido.'), findsOneWidget);
        expect(await tester.runAsync(m.trabajos), hasLength(6));
      },
      conexion: TipoConexion.sinConexion,
      antes: sinSubir,
    );
  });
}
