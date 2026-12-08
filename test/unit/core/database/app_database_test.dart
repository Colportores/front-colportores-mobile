// AppDatabase en memoria (sin cifrado): lo que se verifica acá es el esquema y el log de
// migraciones; el cifrado se prueba en database_helper_test.dart.
import 'dart:io';

import 'package:colportores_mobile/core/database/app_database.dart';
import 'package:colportores_mobile/core/logging/app_logger.dart';
import 'package:drift/drift.dart' show QueryRow;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

class _SalidaEnMemoria extends LogOutput {
  final lineas = <String>[];

  @override
  void output(OutputEvent event) => lineas.addAll(event.lines);
}

void main() {
  group('AppDatabase', () {
    late _SalidaEnMemoria salida;
    late AppDatabase db;

    setUp(() {
      salida = _SalidaEnMemoria();
      db = AppDatabase(NativeDatabase.memory(), logger: AppLogger(output: salida));
    });

    tearDown(() => db.close());

    test('dado una DB nueva, cuando abre, fija user_version en schemaVersion', () async {
      final fila = await db.customSelect('PRAGMA user_version').getSingle();

      expect(fila.read<int>('user_version'), db.schemaVersion);
      expect(db.schemaVersion, 53);
      expect(AppDatabase.versionEsquema, db.schemaVersion);
    });

    test('dado una DB nueva, cuando abre, crea las tablas de negocio y sus índices', () async {
      expect(
        await _esquema(db),
        containsAll([
          'table jornada',
          'index jornada_colportor_idx',
          'table ubicacion',
          'index ubicacion_ciudad_idx',
          'table espacio',
          'index espacio_ubicacion_idx',
          'table ubicacion_par_decidido',
          'table ubicacion_union_local',
          'table campania_ciudad',
          'index campania_ciudad_ciudad_id_idx',
          'table zona',
          'index zona_campania_ciudad_idx',
          'table zona_vertice',
          'index zona_vertice_zona_idx',
          'table persona',
          'table espacio_persona',
          'index espacio_persona_espacio_idx',
          'index espacio_persona_persona_idx',
          'table nota',
          'index nota_objetivo_idx',
          'table agenda',
          'index agenda_colportor_idx',
          'index agenda_espacio_persona_idx',
          'table visita',
          'index visita_colportor_idx',
          'index visita_espacio_persona_idx',
          'table house_status',
          'table notificacion_historial',
          'index notificacion_historial_recibida_idx',
          'table producto',
          'table coleccion',
          'table producto_coleccion',
          'index producto_coleccion_coleccion_idx',
          'table precio_por_ciudad',
          'index precio_por_ciudad_campania_ciudad_idx',
          'index precio_por_ciudad_producto_idx',
          'index precio_por_ciudad_coleccion_idx',
          'table precio_general',
          'index precio_general_producto_idx',
          'index precio_general_coleccion_idx',
          'table parametro_global',
          'table stock',
          'index stock_usuario_idx',
          'table venta',
          'index venta_colportor_idx',
          'index venta_espacio_persona_idx',
          'table venta_item',
          'index venta_item_venta_idx',
          'table entrega',
          'index entrega_venta_idx',
          'table devolucion',
          'index devolucion_venta_idx',
          'table deposito',
          'table cuenta_colportor',
          'index cuenta_colportor_usuario_idx',
          'table cuenta_deuda_historial',
          'index cuenta_deuda_historial_usuario_idx',
          'table pedido_casa_editora',
          'index pedido_casa_editora_colportor_idx',
          'table pedido_item',
          'index pedido_item_pedido_idx',
          'index deposito_ticket_idx',
          'table ticket',
          'table ticket_foto_local',
          'table preferencia_de_avisos',
          'table preferencia_de_avisos_pendiente',
          'table cobranza_correccion_local',
          'table campania_companiero',
          'index campania_companiero_campania_idx',
          'table sync_meta',
        ]),
      );
    });

    test('dado una DB nueva, cuando abre, loguea DB_CREADA con la versión', () async {
      await db.customSelect('SELECT 1').get();

      expect(salida.lineas, ['[INFO][DB][DB_CREADA] esquema inicial creado — {"version":53}']);
    });

    test('dado una DB ya creada, cuando se vuelve a abrir, no loguea nada', () async {
      // Sobre archivo y no en memoria: lo que se prueba es abrir de nuevo la misma DB, y una DB en
      // memoria deja de existir al cerrarla (dos queries sobre la misma instancia no prueban nada).
      final directorio = await Directory.systemTemp.createTemp('colportores_app_database_test');
      addTearDown(() => directorio.delete(recursive: true));
      final archivo = File('${directorio.path}/prueba.sqlite');
      final primera = AppDatabase(NativeDatabase(archivo), logger: AppLogger(output: salida));
      await primera.customSelect('SELECT 1').get();
      await primera.close();
      salida.lineas.clear();

      final segunda = AppDatabase(NativeDatabase(archivo), logger: AppLogger(output: salida));
      addTearDown(segunda.close);
      await segunda.customSelect('SELECT 1').get();

      expect(salida.lineas, isEmpty);
    });
  });

  group('AppDatabase — migración desde la versión 1', () {
    // Una DB de la versión 1 es un archivo sin tablas con `user_version = 1` (#6). El `setup` corre
    // antes de que Drift lea la versión, así que Drift la ve como una DB existente a migrar. Lo que
    // se prueba acá es el log; el esquema de cada paso lo compara `SchemaVerifier` en
    // test/drift/app_database/migration_test.dart.
    AppDatabase deVersion1(LogOutput salida) => AppDatabase(
      NativeDatabase.memory(setup: (raw) => raw.execute('PRAGMA user_version = 1')),
      logger: AppLogger(output: salida),
    );

    test('dado una DB en versión 1, cuando abre, crea las tablas, queda en la versión actual y '
        'loguea la migración', () async {
      final salida = _SalidaEnMemoria();
      final db = deVersion1(salida);
      addTearDown(db.close);

      final fila = await db.customSelect('PRAGMA user_version').getSingle();

      expect(fila.read<int>('user_version'), 53);
      expect(
        await _esquema(db),
        containsAll([
          'table jornada',
          'table ubicacion',
          'table espacio',
          'table ubicacion_par_decidido',
          'table ubicacion_union_local',
          'table campania_ciudad',
          'table zona',
          'table zona_vertice',
          'table persona',
          'table espacio_persona',
          'table nota',
          'table agenda',
          'table visita',
          'table house_status',
          'table notificacion_historial',
          'table producto',
          'table coleccion',
          'table producto_coleccion',
          'table precio_por_ciudad',
          'table precio_general',
          'table parametro_global',
          'table stock',
          'table venta',
          'table venta_item',
          'table cobranza',
          'table entrega',
          'index entrega_venta_idx',
          'table devolucion',
          'index devolucion_venta_idx',
          'table deposito',
          'table cuenta_colportor',
          'index cuenta_colportor_usuario_idx',
          'table cuenta_deuda_historial',
          'index cuenta_deuda_historial_usuario_idx',
          'table pedido_casa_editora',
          'index pedido_casa_editora_colportor_idx',
          'table pedido_item',
          'index pedido_item_pedido_idx',
          'index deposito_ticket_idx',
          'table ticket',
          'table ticket_foto_local',
          'table preferencia_de_avisos',
          'table preferencia_de_avisos_pendiente',
          'table cobranza_correccion_local',
          'table campania_companiero',
          'index campania_companiero_campania_idx',
          'table sync_meta',
        ]),
      );
      expect(salida.lineas, ['[INFO][DB][MIGRATION] migración ejecutada — {"from":1,"to":53}']);
    });
  });
}

/// Tablas e índices propios de la DB (sin los internos de SQLite), ordenados.
Future<List<QueryRow>> _maestro(AppDatabase db) => db
    .customSelect(
      "SELECT type, name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name",
    )
    .get();

/// `tipo nombre` de cada objeto del esquema (`table jornada`, `index …`).
Future<List<String>> _esquema(AppDatabase db) async => [
  for (final fila in await _maestro(db))
    '${fila.read<String>('type')} ${fila.read<String>('name')}',
];
