// QA de #783 (PR #793, «Avisos antes», vista 24 grupo B, sección AVISOS): la pantalla real con la base real
// (Drift en memoria) cuando todavía no bajó la fila de preferencias y el cambio queda a la espera. La vista no
// cambió (sin artboard nuevo); acá se recorre lo que la persona ve con cambios a la espera: varios a la vez,
// reentrada, falla del guardado local, la fila que baja con la pantalla abierta y las guías de accesibilidad a
// 360x640 y 412x915 con el texto al 100 % y al 200 %.
//
// Las capturas PNG corren con `--dart-define=QA_CAPTURAS=true` y van a `.dart_tool/qa_capturas/` (gitignored).
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/notificaciones/permiso_notificaciones_sistema.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/features/notificaciones/data/datasources/preferencias_de_avisos_local_data_source_drift.dart';
import 'package:colportores_mobile/features/notificaciones/data/repositories/avisos_del_servidor_repository_impl.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/pages/notificaciones_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/logger_mudo.dart';
import '../helpers/notificaciones_arnes.dart';
import '../helpers/qa_vista37_387_arnes.dart' show cargarFuentes37, capturar37;

const _tamanos = <(String, Size)>[('360x640', Size(360, 640)), ('412x915', Size(412, 915))];

final _matriz = <(String, Size, double, bool)>[
  for (final reales in const [false, true])
    for (final escala in const [1.0, 2.0])
      for (final (nombre, tamano) in _tamanos) (nombre, tamano, escala, reales),
];

final _pedidos = find.byKey(const Key('aviso_pedidos_interruptor'));
final _tickets = find.byKey(const Key('aviso_tickets_interruptor'));
final _cuotas = find.byKey(const Key('aviso_cuotas_interruptor'));
final _asignaciones = find.byKey(const Key('aviso_asignaciones_interruptor'));
final _errorGuardar = find.byKey(const Key('avisos_error_guardar'));
final _reintentarGuardar = find.byKey(const Key('avisos_error_reintentar'));

final class _Base {
  _Base() : db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());

  final AppDatabase db;
  final cola = EncoladorSyncEnMemoria();

  PreferenciasDeAvisosLocalDataSourceDrift get local => PreferenciasDeAvisosLocalDataSourceDrift(
    db,
    encolador: cola,
    usuarioId: () => 'col-1',
    ahora: () => DateTime.utc(2026, 11, 30, 18),
  );
}

Future<void> _asentar(WidgetTester tester, [int veces = 8]) async {
  for (var i = 0; i < veces; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _abrir(
  WidgetTester tester,
  _Base b, {
  Size tamano = const Size(360, 640),
  double escala = 1,
}) async {
  final t = Telefono(estado: EstadoSistemaNotificaciones.activadas)
    ..repositorioDeAvisos = AvisosDelServidorLocal(b.local);
  fijarTamano(tester, tamano: tamano, texto: escala);
  await abrirPantalla(tester, t, const NotificacionesPage());
  await _asentar(tester);
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _asentar(tester);
}

bool _prendido(WidgetTester tester, Finder f) => tester.widget<SwitchListTile>(f).value;

Future<List<(String, String)>> _aLaEspera(WidgetTester tester, _Base b) async =>
    (await tester.runAsync(
      () => b.db.select(b.db.preferenciasDeAvisosPendientes).get(),
    ))!.map((f) => (f.clave, f.valor)).toList();

Future<void> _guias(WidgetTester tester, bool reales) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  if (!reales) await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  late _Base base;

  setUp(() => base = _Base());
  tearDown(() async => base.db.close());

  group('varios cambios a la espera a la vez', () {
    for (final (nombre, tamano, escala, reales) in _matriz) {
      testWidgets(
        '$nombre · texto ${escala}x ${reales ? 'real' : 'Ahem'}: tres interruptores apagados sin fila, '
        'se reabre y siguen apagados; guías y sin desbordar',
        (tester) async {
          if (reales) await cargarFuentes37(tester);
          await _abrir(tester, base, tamano: tamano, escala: escala);

          await _tocar(tester, _pedidos);
          await _tocar(tester, _tickets);
          await _tocar(tester, _asignaciones);
          expect(_errorGuardar, findsNothing);
          expect(_reintentarGuardar, findsNothing);

          // Reentrada a la pantalla: lo que dejó sigue ahí.
          await _abrir(tester, base, tamano: tamano, escala: escala);
          expect(_prendido(tester, _pedidos), isFalse);
          expect(_prendido(tester, _tickets), isFalse);
          expect(_prendido(tester, _asignaciones), isFalse);
          expect(_prendido(tester, _cuotas), isTrue, reason: 'lo que no tocó queda como estaba');
          expect(
            await _aLaEspera(tester, base),
            unorderedEquals([
              ('pedidos', 'false'),
              ('tickets', 'false'),
              ('asignaciones', 'false'),
            ]),
          );
          expect(base.cola.encolados, isEmpty);

          if (reales) expect(tester.takeException(), isNull);
          await _guias(tester, reales);
          if (reales) await capturar37(tester, '783_24B_pendientes_${nombre}_$escala');
        },
      );
    }

    testWidgets('dos interruptores distintos tocados seguidos, sin esperar: los dos quedan', (
      tester,
    ) async {
      await _abrir(tester, base);
      await tester.ensureVisible(_tickets);
      await tester.pump();
      await tester.tap(_tickets);
      await tester.tap(_cuotas);
      await _asentar(tester);

      expect(_errorGuardar, findsNothing);
      expect(_prendido(tester, _tickets), isFalse);
      expect(_prendido(tester, _cuotas), isFalse);
      expect(
        await _aLaEspera(tester, base),
        unorderedEquals([('tickets', 'false'), ('cuotas', 'false')]),
      );
    });

    testWidgets('apagar y volver a prender el mismo interruptor: queda prendido y a la espera', (
      tester,
    ) async {
      await _abrir(tester, base);

      await _tocar(tester, _tickets);
      await _tocar(tester, _tickets);

      expect(_errorGuardar, findsNothing);
      expect(_prendido(tester, _tickets), isTrue);
      expect(await _aLaEspera(tester, base), [('tickets', 'true')]);
    });
  });

  group('la base del teléfono falla al guardar a la espera', () {
    testWidgets(
      'falla a mitad: el aviso dice qué pasó, «Reintentar» está a mano y, al volver la base, guarda',
      (tester) async {
        await _abrir(tester, base);
        await tester.runAsync(
          () => base.db.customStatement(
            'ALTER TABLE preferencia_de_avisos_pendiente RENAME TO pendiente_fuera',
          ),
        );

        await _tocar(tester, _tickets);

        expect(_errorGuardar, findsOneWidget);
        expect(find.textContaining('No pudimos guardar el cambio'), findsOneWidget);
        expect(_reintentarGuardar, findsOneWidget);
        expect(_prendido(tester, _tickets), isTrue, reason: 'volvió a como estaba');
        expect(find.textContaining('onexión'), findsNothing);
        // El contraste lo mide #736 con la letra de prueba; acá las fuentes reales ya están cargadas por el archivo.
        await _guias(tester, true);

        await tester.runAsync(
          () => base.db.customStatement(
            'ALTER TABLE pendiente_fuera RENAME TO preferencia_de_avisos_pendiente',
          ),
        );
        await _tocar(tester, _reintentarGuardar);

        expect(_errorGuardar, findsNothing);
        expect(_prendido(tester, _tickets), isFalse);
        expect(await _aLaEspera(tester, base), [('tickets', 'false')]);
      },
    );

    testWidgets('falla a mitad a 2x en 360x640: sin desbordar y con las guías', (tester) async {
      await cargarFuentes37(tester);
      await _abrir(tester, base, escala: 2);
      await tester.runAsync(
        () => base.db.customStatement(
          'ALTER TABLE preferencia_de_avisos_pendiente RENAME TO pendiente_fuera',
        ),
      );

      await _tocar(tester, _tickets);

      expect(_errorGuardar, findsOneWidget);
      expect(tester.takeException(), isNull);
      await _guias(tester, true);
      await capturar37(tester, '783_24B_falla_local_360x640_2.0');
    });
  });

  group('la fila baja mientras la pantalla está abierta', () {
    testWidgets(
      'el cambio de otro interruptor después de bajar la fila conserva lo que dejó y lo del servidor',
      (tester) async {
        await _abrir(tester, base);
        await _tocar(tester, _tickets);

        // Baja la fila con otros valores del servidor, todavía sin aplicar lo pendiente.
        await tester.runAsync(
          () => base.db.customStatement(
            'INSERT INTO preferencia_de_avisos (id, notif_preferences, created_at, updated_at, sync_version) '
            '''VALUES ('col-1', '{"cuotas":false,"hora_cuota":"07:15"}', 1, 1, 4)''',
          ),
        );
        await _tocar(tester, _pedidos);

        expect(_errorGuardar, findsNothing);
        final guardado = await tester.runAsync(() => base.local.leer());
        expect(guardado!['tickets'], isFalse, reason: 'lo que dejó antes de que bajara');
        expect(guardado['pedidos'], isFalse, reason: 'lo de ahora');
        expect(guardado['cuotas'], isFalse, reason: 'lo del servidor que no tocó');
        expect(guardado['hora_cuota'], '07:15');
        expect(await _aLaEspera(tester, base), isEmpty);
        expect(base.cola.encolados, hasLength(1));
      },
    );
  });
}
