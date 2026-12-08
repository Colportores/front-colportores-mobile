// #769 (revisión de #773) y #783 («Avisos antes»): lo que baja con la primera sincronización mientras la pantalla está
// abierta no se pisa con los valores de siempre (la lectura de antes de la primera sincronización era la de «sin
// fila»): ni con el cambio que la persona ya hizo (queda a la espera y se aplica encima) ni con el que hace después.
import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/notificaciones/permiso_notificaciones_sistema.dart';
import 'package:colportores_mobile/core/sync/fakes/encolador_sync_en_memoria.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/notificaciones/data/datasources/preferencias_de_avisos_local_data_source_drift.dart';
import 'package:colportores_mobile/features/notificaciones/data/repositories/avisos_del_servidor_repository_impl.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/pages/notificaciones_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/logger_mudo.dart';
import '../helpers/notificaciones_arnes.dart';

Future<void> _asentar(WidgetTester tester, [int veces = 8]) async {
  for (var i = 0; i < veces; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  testWidgets(
    'con la pantalla abierta: el cambio de antes se aplica encima de lo que bajó y el siguiente tampoco lo pisa',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory(), logger: loggerMudo());
      addTearDown(db.close);
      final cola = EncoladorSyncEnMemoria();
      final local = PreferenciasDeAvisosLocalDataSourceDrift(
        db,
        encolador: cola,
        usuarioId: () => 'col-1',
        ahora: () => DateTime.utc(2026, 11, 26, 15),
      );
      final t = Telefono(estado: EstadoSistemaNotificaciones.activadas)
        ..repositorioDeAvisos = AvisosDelServidorLocal(local);
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: t.overrides,
          child: MaterialApp(theme: temaClaro(), home: const NotificacionesPage()),
        ),
      );
      await _asentar(tester);
      final tickets = find.byKey(const Key('aviso_tickets_interruptor'));
      await tester.ensureVisible(tickets);
      await tester.tap(tickets);
      await _asentar(tester);
      expect(find.byKey(const Key('avisos_error_guardar')), findsNothing);
      // Baja la fila del servidor con lo que la persona ya tenia: pedidos apagado y cuotas a las 07:00. El pull
      // aplica encima lo que dejó antes (Tickets apagado).
      await tester.runAsync(() async {
        await db.customStatement(
          'INSERT INTO preferencia_de_avisos (id, notif_preferences, created_at, updated_at, sync_version) '
          '''VALUES ('col-1', '{"pedidos":false,"hora_cuota":"07:00"}', 1, 1, 3)''',
        );
        await local.aplicarPendientes();
      });
      final antes = await tester.runAsync(() => local.leer());
      expect(antes, {'pedidos': false, 'hora_cuota': '07:00', 'tickets': false});
      expect(cola.encolados.single.payload['sync_version'], 3);

      // Con la pantalla todavía abierta (lo último que leyó eran los valores de siempre), otro cambio.
      final cuotas = find.byKey(const Key('aviso_cuotas_interruptor'));
      await tester.ensureVisible(cuotas);
      await tester.tap(cuotas);
      await _asentar(tester);

      final despues = await tester.runAsync(() => local.leer());
      // Lo del servidor que la persona no tocó (Pedidos apagado, cuotas a las 07:00) sigue, y se suman sus dos cambios.
      expect(despues, containsPair('pedidos', false));
      expect(despues, containsPair('hora_cuota', '07:00'));
      expect(despues, containsPair('tickets', false));
      expect(despues, containsPair('cuotas', false));
      // La pantalla muestra lo que quedó guardado (Pedidos apagado), no los valores de siempre.
      expect(
        tester.widget<SwitchListTile>(find.byKey(const Key('aviso_pedidos_interruptor'))).value,
        isFalse,
      );
      expect(find.byKey(const Key('avisos_error_guardar')), findsNothing);
    },
  );
}
