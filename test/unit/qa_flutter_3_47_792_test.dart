// QA del PR #798 (issue #792): subir Flutter a 3.47.9 / Riverpod y volver a Swift Package Manager.
//
// El PR no trae vista ni artboard: lo que una persona puede notar es lo que cambió en el código de
// la app con el SDK nuevo. El único cambio con semántica (no de formato) es
// `ref.exists(p)` → `ref.read(p.exists)`:
//  1. `app.dart`: al volver a la app solo se refrescan las notificaciones si alguien las estaba
//     usando (no se arman de nada).
//  2. `sesion_notifier.dart`: al cerrar sesión solo se espera al motor de sync si ya estaba armado;
//     mirarlo no lo arma (el motor abre la DB cifrada: armarlo en pleno cierre sería grave).
// Acá se fija esa semántica contra el Riverpod que resuelve el `pubspec.lock` de este PR.
import 'dart:io';

import 'package:colportores_mobile/core/database/database_helper.dart';
import 'package:colportores_mobile/core/database/database_providers.dart';
import 'package:colportores_mobile/core/sync/sync_providers.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/notificaciones/presentation/providers/notificaciones_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/logger_mudo.dart';

final _autoDispose = Provider.autoDispose<int>((ref) => 1);

void main() {
  group('provider.exists (el cambio de ref.exists en #792)', () {
    test(
      'dado un provider nunca leído, cuando se pregunta si existe, dice que no y no lo arma',
      () {
        var armados = 0;
        final contenedor = ProviderContainer(
          overrides: [
            motorSyncProvider.overrideWith((ref) {
              armados++;
              return null;
            }),
          ],
        );
        addTearDown(contenedor.dispose);

        expect(contenedor.read(motorSyncProvider.exists), isFalse);
        expect(contenedor.read(motorSyncProvider.exists), isFalse);

        expect(armados, 0, reason: 'preguntar si existe no puede armar el motor');
      },
    );

    test('dado un provider ya leído, cuando se pregunta, dice que sí y no lo rearma', () {
      var armados = 0;
      final contenedor = ProviderContainer(
        overrides: [
          motorSyncProvider.overrideWith((ref) {
            armados++;
            return null;
          }),
        ],
      );
      addTearDown(contenedor.dispose);

      contenedor.read(motorSyncProvider);

      expect(contenedor.read(motorSyncProvider.exists), isTrue);
      expect(armados, 1);
    });

    test(
      'dado un provider autoDispose que nadie escucha, cuando se descarta, deja de existir',
      () async {
        final contenedor = ProviderContainer();
        addTearDown(contenedor.dispose);

        expect(contenedor.read(_autoDispose.exists), isFalse);
        final escucha = contenedor.listen(_autoDispose, (_, _) {});
        expect(contenedor.read(_autoDispose.exists), isTrue);
        escucha.close();
        await Future<void>.delayed(Duration.zero);
        expect(contenedor.read(_autoDispose.exists), isFalse);
      },
    );

    test('dado el provider de notificaciones, mirarlo al volver a la app no lo arma', () {
      final contenedor = ProviderContainer();
      addTearDown(contenedor.dispose);

      // Es lo que hace `onResume` de `app.dart` antes de llamar a `refrescar()`.
      expect(contenedor.read(notificacionesProvider.exists), isFalse);
    });
  });

  group('cerrar sesión no arma el motor de sync para mirarlo (#792)', () {
    late Directory directorio;
    late DatabaseHelper helper;

    setUp(() async {
      directorio = await Directory.systemTemp.createTemp('colportores_qa_792');
      helper = DatabaseHelper(
        directorio: () async => directorio,
        directorioTemporal: () async => directorio,
        logger: loggerMudo(),
      );
    });

    tearDown(() async {
      await helper.cerrar();
      await directorio.delete(recursive: true);
    });

    test('dado sesión y sin motor armado, cuando cierra sesión, termina y el motor sigue sin '
        'armarse', () async {
      var armados = 0;
      final contenedor = ProviderContainer(
        overrides: [
          authRemoteDataSourceProvider.overrideWithValue(
            AuthRemoteDataSourceEnMemoria(credenciales: const {'ana@example.com': 'secreto123'}),
          ),
          authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
          databaseHelperProvider.overrideWithValue(helper),
          motorSyncProvider.overrideWith((ref) {
            armados++;
            return null;
          }),
        ],
      );
      addTearDown(contenedor.dispose);
      await contenedor.read(sesionProvider.future);
      final falla = await contenedor
          .read(sesionProvider.notifier)
          .iniciarSesion(email: 'ana@example.com', password: 'secreto123');
      expect(falla, isNull);

      await expectLater(contenedor.read(sesionProvider.notifier).cerrarSesion(), completes);

      expect(contenedor.read(sesionProvider).value, isNull);
      expect(armados, 0, reason: 'cerrar sesión no puede armar el motor (abriría la DB cifrada)');
    });
  });
}
