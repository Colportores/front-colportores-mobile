// «Sincronizar ahora» de «Borrar datos locales» y «Eliminar mi cuenta» sobre el motor real: sube lo
// pendiente y después las fotos de los tickets (la foto solo sube cuando el ticket ya llegó).
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/sincronizacion/data/services/sincronizador_manual_del_motor.dart';
import 'package:colportores_mobile/features/sincronizacion/domain/entities/estado_sincronizacion.dart';
import 'package:colportores_mobile/features/sincronizacion/domain/services/servicio_sincronizacion.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/logger_mudo.dart';

final class _ServicioFake implements ServicioSincronizacion {
  _ServicioFake(this.resultado, this.orden);

  final ResultadoActualizacion resultado;
  final List<String> orden;

  /// Con algo, el motor lanza en vez de contestar.
  Object? lanzar;

  @override
  Future<ResultadoActualizacion> actualizarAhora() async {
    orden.add('motor');
    final l = lanzar;
    if (l != null) throw l;
    return resultado;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late List<String> orden;

  setUp(() => orden = []);

  SincronizadorManualDelMotor armar(
    ResultadoActualizacion resultado, {
    Future<void> Function()? fotos,
    Object? lanzar,
  }) => SincronizadorManualDelMotor(
    () => _ServicioFake(resultado, orden)..lanzar = lanzar,
    fotos ?? () async => orden.add('fotos'),
    logger: loggerMudo(),
  );

  test('dado un ciclo completo, sube el motor, después las fotos, y devuelve Right', () async {
    final r = await armar(const ActualizacionCompleta(enviadas: 3)).sincronizarAhora();

    expect(r, const Right<Failure, Unit>(unit));
    expect(orden, ['motor', 'fotos']);
  });

  test('dado que el servidor no contesta, devuelve un aviso que dice qué hacer', () async {
    final r = await armar(
      const ActualizacionFallida(MotivoFallaActualizacion.servidor),
    ).sincronizarAhora();

    final falla = r.swap().toOption().toNullable()!;
    expect(falla.mensaje, contains('Revisá tu conexión'));
    expect(falla.mensaje, contains('no se perdió nada'));
    expect(orden, ['motor', 'fotos'], reason: 'igual intenta las fotos');
  });

  test('dado que la sesión no se renueva, lo dice y manda a volver a entrar', () async {
    final r = await armar(
      const ActualizacionFallida(MotivoFallaActualizacion.sesion),
    ).sincronizarAhora();

    expect(r.swap().toOption().toNullable()!.mensaje, contains('Cerrá sesión, volvé a entrar'));
  });

  test('dado que el motor lanza, devuelve un aviso en vez de quedar colgado', () async {
    final r = await armar(
      const ActualizacionCompleta(),
      lanzar: StateError('motor cerrado'),
    ).sincronizarAhora();

    expect(r.swap().toOption().toNullable()!.mensaje, contains('no se perdió nada'));
  });

  test('dado que subir las fotos falla, no tumba la sincronización', () async {
    final r = await armar(
      const ActualizacionCompleta(),
      fotos: () async => throw StateError('sin red'),
    ).sincronizarAhora();

    expect(r.isRight(), isTrue);
  });
}
