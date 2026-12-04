// La consulta de precios en modo oscuro (#839, vista 26): cada artboard (lista de libros, misioneros,
// revistas, búsqueda sin resultados, hojas «Ver precios de» y «Detalle de una colección», cargando,
// sin conexión, error) se monta en claro (captura) y en oscuro (captura + ningún color claro fijo +
// contraste AA).
import 'dart:async';

import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agenda.dart'
    show ChipAgenda;
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart'
    show TipoConexion;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/precios_falsos.dart';
import '../helpers/qa_precios_561_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

const _tamano = Size(390, 844);

// Los chips de las categorías son `ChipAgenda`, de la agenda: pasan a los tokens del tema con #838.
final _chips = find.byType(ChipAgenda);

/// El catálogo del canvas (26·01 a 26·11) en [conexion], con la pantalla a 390×844.
Future<Entorno561> _montar(
  WidgetTester tester, {
  ConsultaDePreciosFalsa? repo,
  TipoConexion conexion = TipoConexion.wifi,
  DateTime? bajada,
}) async {
  final e = Entorno561(repo: repo ?? ConsultaDePreciosFalsa(), conexion: conexion);
  if (bajada != null) e.fecha.fecha = bajada;
  await montar561(tester, e, tamano: _tamano);
  return e;
}

void main() {
  probarClaroYOscuro839('catalogo', [
    Pantalla839('26_01_colecciones', (tester) async {
      await _montar(tester);
      return null;
    }, salvo: _chips),
    Pantalla839('26_02_libros', (tester) async {
      await _montar(tester, repo: ConsultaDePreciosFalsa(catalogoLimite561()));
      await irA561(tester, 'libros');
      return null;
    }, salvo: _chips),
    Pantalla839('26_02_misioneros', (tester) async {
      await _montar(tester, repo: ConsultaDePreciosFalsa(catalogoLimite561()));
      await irA561(tester, 'misioneros');
      return null;
    }, salvo: _chips),
    Pantalla839('26_02_revistas', (tester) async {
      await _montar(tester, repo: ConsultaDePreciosFalsa(catalogoLimite561()));
      await irA561(tester, 'revistas');
      return null;
    }, salvo: _chips),
    Pantalla839('26_03_detalle_de_una_coleccion', (tester) async {
      await _montar(tester);
      await tester.tap(find.byKey(const ValueKey('k-2')));
      await asentar561(tester);
      return null;
    }, salvo: _chips),
    Pantalla839('26_04_ver_precios_de', (tester) async {
      await _montar(tester);
      await tester.tap(find.byKey(const Key('precios_ver_otra')));
      await asentar561(tester);
      return null;
    }, salvo: _chips),
    Pantalla839('26_07_busqueda_sin_resultados', (tester) async {
      await _montar(tester);
      await irA561(tester, 'libros');
      await tester.enterText(find.byKey(const Key('precios_busqueda')), 'zzzz');
      await asentar561(tester);
      return null;
    }, salvo: _chips),
    Pantalla839('26_08_cargando', (tester) async {
      final repo = ConsultaDePreciosFalsa()..bloqueo = Completer<void>();
      await _montar(tester, repo: repo);
      return () async {
        repo.bloqueo!.complete();
        await asentar561(tester);
      };
    }, salvo: _chips),
    Pantalla839('26_09_sin_conexion', (tester) async {
      await _montar(tester, conexion: TipoConexion.sinConexion);
      return null;
    }, salvo: _chips),
    Pantalla839('26_09_sin_conexion_precios_viejos', (tester) async {
      await _montar(tester, conexion: TipoConexion.sinConexion, bajada: DateTime(2026, 10, 10, 9));
      return null;
    }, salvo: _chips),
    Pantalla839('26_10_error_al_leer', (tester) async {
      await _montar(tester, repo: ConsultaDePreciosFalsa()..fallas = 1);
      return null;
    }, salvo: _chips),
  ]);
}
