// #861 — la marca de la contraseña temporal: la dice el servidor y el teléfono guarda una copia para
// cerrar y reabrir sin conexión.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/almacen_seguro.dart';
import 'package:colportores_mobile/core/secure_storage/fakes/almacen_seguro_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/contrasena_temporal_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/contrasena_temporal_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/repositories/contrasena_temporal_repository_impl.dart';
import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:test/test.dart';

void main() {
  const clave = ClaveSegura.cambioDeContrasenaPendiente;
  late ContrasenaTemporalEnMemoria remoto;
  late AlmacenSeguroEnMemoria almacen;
  late ContrasenaTemporalRepositoryImpl repo;

  setUp(() {
    remoto = ContrasenaTemporalEnMemoria();
    almacen = AlmacenSeguroEnMemoria();
    repo = ContrasenaTemporalRepositoryImpl(remoto, almacen);
  });

  test(
    'dado que el servidor dice que tiene que cambiarla, guarda la copia con su cuenta',
    () async {
      remoto.debenCambiar.add('u1');

      expect(await repo.consultarServidor('u1'), const Right<Failure, bool>(true));
      expect(await almacen.leer(clave), 'u1');
      expect(await repo.marcaLocal('u1'), isTrue);
      expect(await repo.marcaLocal('otra'), isNull, reason: 'la copia es de esa cuenta');
    },
  );

  test(
    'dado que el servidor dice que ya no, la copia pasa a «no hace falta»: sin conexión entra',
    () async {
      await almacen.escribir(clave, 'u1');

      expect(await repo.consultarServidor('u1'), const Right<Failure, bool>(false));
      expect(await almacen.leer(clave), 'no:u1');
      expect(await repo.marcaLocal('u1'), isFalse);
    },
  );

  test('sin nada guardado para la cuenta, el teléfono no sabe (null)', () async {
    expect(await repo.marcaLocal('u1'), isNull);
  });

  test('la respuesta «no» de otra cuenta no pisa la marca pendiente de la primera', () async {
    await almacen.escribir(clave, 'u1');

    expect(await repo.consultarServidor('u2'), const Right<Failure, bool>(false));
    expect(await almacen.leer(clave), 'u1');
  });

  test(
    'sin conexión no toca la copia: cerrar y reabrir sin señal sigue pidiendo el cambio',
    () async {
      await almacen.escribir(clave, 'u1');
      remoto.falla = const SinConexionException();

      expect(await repo.consultarServidor('u1'), const Left<Failure, bool>(FailureSinConexion()));
      expect(await repo.marcaLocal('u1'), isTrue);
    },
  );

  test('olvidar no borra la copia de otra cuenta', () async {
    await almacen.escribir(clave, 'u1');

    await repo.olvidarMarca('u2');
    expect(await almacen.leer(clave), 'u1');
    await repo.olvidarMarca('u1');
    expect(await almacen.leer(clave), 'no:u1');
  });

  group('ContrasenaTemporalSupabase', () {
    test('lee la columna de la fila propia', () async {
      final fuente = ContrasenaTemporalSupabase(
        (id) async => {'debe_cambiar_contrasena': id == 'u1'},
      );
      expect(await fuente.debeCambiar('u1'), isTrue);
      expect(await fuente.debeCambiar('u2'), isFalse);
    });

    test('sin la columna en la base (42703, migración sin aplicar), no frena', () async {
      final fuente = ContrasenaTemporalSupabase(
        (_) async => throw const PostgrestException(message: 'no existe', code: '42703'),
      );
      expect(await fuente.debeCambiar('u1'), isFalse);
    });

    test('otro error del servidor es un error, no un «no hace falta»', () async {
      final fuente = ContrasenaTemporalSupabase(
        (_) async => throw const PostgrestException(message: 'caído', code: '500'),
      );
      expect(fuente.debeCambiar('u1'), throwsA(isA<ServidorException>()));
    });

    test('sin fila, no frena a nadie', () async {
      final fuente = ContrasenaTemporalSupabase((_) async => null);
      expect(await fuente.debeCambiar('u1'), isFalse);
    });

    test('sin respuesta a tiempo es sin conexión', () async {
      final fuente = ContrasenaTemporalSupabase(
        (_) => Future<Map<String, dynamic>?>.delayed(const Duration(seconds: 1)),
        tope: const Duration(milliseconds: 10),
      );
      expect(fuente.debeCambiar('u1'), throwsA(isA<SinConexionException>()));
    });
  });
}
