// HU-AUTH-013 — «Eliminar mi cuenta»: el orden es lo que protege las ventas. Primero se cuenta lo
// que el teléfono tiene sin subir, después el servidor da la baja y, solo con la baja confirmada,
// se borra el teléfono y se cierra la sesión.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/borrado_por_terminar.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/baja_cuenta_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/borrado_por_terminar_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/borrar_datos_locales_use_case.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/eliminar_mi_cuenta_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class _MockAuth extends Mock implements AuthRepository {}

final class _DatosFake implements DatosLocalesRepository {
  _DatosFake(this.llamadas);

  final List<String> llamadas;
  Either<Failure, ResumenDatosLocales> resumenRespuesta = const Right(
    ResumenDatosLocales(
      personas: 3,
      visitas: 5,
      operacionesSinSincronizar: 0,
      hayBackupEnDrive: false,
    ),
  );
  Either<Failure, ResultadoBorradoDatosLocales> borradoRespuesta = const Right(
    ResultadoBorradoDatosLocales.completo,
  );
  final reintentos = <bool>[];

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    llamadas.add('resumen');
    return resumenRespuesta;
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    llamadas.add('borrar');
    reintentos.add(reintento);
    return borradoRespuesta;
  }
}

final class _BajaFake implements BajaCuentaRepository {
  _BajaFake(this.llamadas);

  final List<String> llamadas;
  final avisos = <int>[];
  Either<Failure, BajaConfirmada> respuesta = Right(
    BajaConfirmada(bajaEn: DateTime.utc(2026, 11, 30, 15), yaEstaba: false),
  );

  @override
  Future<Either<Failure, BajaConfirmada>> darDeBaja({required int operacionesSinSubir}) async {
    llamadas.add('baja');
    avisos.add(operacionesSinSubir);
    return respuesta;
  }
}

/// La marca «baja confirmada» que el caso de uso deja entre la baja y el borrado (#806). Anota cada
/// llamada en el mismo registro que los demás, para comprobar el orden.
final class _PorTerminarFake implements BorradoPorTerminarRepository {
  _PorTerminarFake(this.llamadas);

  final List<String> llamadas;
  BorradoPorTerminar? marca;

  @override
  BorradoPorTerminar? get ultimaConocida => marca;

  @override
  Future<BorradoPorTerminar?> leer() async => marca;

  @override
  Future<void> guardar(BorradoPorTerminar borrado) async {
    llamadas.add('marca');
    marca = borrado;
  }

  @override
  Future<void> borrar() async {
    llamadas.add('marca-borrada');
    marca = null;
  }
}

ResumenDatosLocales _resumen({int? ops = 0, int fotos = 0}) => ResumenDatosLocales(
  personas: 3,
  visitas: 5,
  operacionesSinSincronizar: ops,
  hayBackupEnDrive: false,
  fotosDeTicketsSinSubir: fotos,
);

void main() {
  late List<String> llamadas;
  late _DatosFake datos;
  late _BajaFake baja;
  late _MockAuth auth;
  late _PorTerminarFake porTerminar;
  late EliminarMiCuentaUseCase caso;
  late List<PasoBorrado> pasos;

  setUp(() {
    llamadas = [];
    datos = _DatosFake(llamadas);
    baja = _BajaFake(llamadas);
    auth = _MockAuth();
    when(auth.cerrarSesion).thenAnswer((_) async {
      llamadas.add('cerrarSesion');
      return const Right(ResultadoCierreSesion.completo);
    });
    porTerminar = _PorTerminarFake(llamadas);
    caso = EliminarMiCuentaUseCase(datos, baja, auth, porTerminar);
    pasos = [];
  });

  Future<Either<Failure, ResultadoBorradoDatosLocales>> correr({
    bool reintento = false,
    bool drive = false,
  }) => caso(
    EliminarMiCuentaParams(incluirBackupDrive: drive, reintento: reintento, alAvanzar: pasos.add),
  );

  group('dado que el teléfono está al día', () {
    test('cuando elimina la cuenta, entonces cuenta, da la baja, borra y cierra la sesión, en ese '
        'orden', () async {
      final r = await correr();

      expect(
        r,
        const Right<Failure, ResultadoBorradoDatosLocales>(ResultadoBorradoDatosLocales.completo),
      );
      expect(llamadas, ['resumen', 'baja', 'marca', 'borrar', 'cerrarSesion', 'marca-borrada']);
      expect(baja.avisos, [0], reason: 'le avisa al servidor que no tiene nada sin subir');
      expect(datos.reintentos, [false]);
      expect(pasos, [
        PasoBorrado.dandoDeBaja,
        PasoBorrado.borrandoDatos,
        PasoBorrado.cerrandoSesion,
      ]);
    });

    test('cuando la cuenta ya estaba de baja, igual termina de borrar el teléfono', () async {
      baja.respuesta = Right(BajaConfirmada(bajaEn: DateTime.utc(2026, 11, 1), yaEstaba: true));

      final r = await correr();

      expect(r.isRight(), isTrue);
      expect(llamadas, ['resumen', 'baja', 'marca', 'borrar', 'cerrarSesion', 'marca-borrada']);
    });
  });

  group('dado que hay algo sin subir, nunca se pierde una venta', () {
    test('con operaciones sin sincronizar no pide la baja ni borra nada', () async {
      datos.resumenRespuesta = Right(_resumen(ops: 2));

      final r = await correr();

      expect(
        r,
        const Left<Failure, ResultadoBorradoDatosLocales>(
          FailureBorradoConPendientes(pendientes: 2),
        ),
      );
      expect(llamadas, ['resumen']);
      expect(pasos, isEmpty);
    });

    test('con solo fotos de tickets sin subir tampoco sigue', () async {
      datos.resumenRespuesta = Right(_resumen(fotos: 1));

      final r = await correr();

      expect(r.swap().toOption().toNullable(), const FailureBorradoConPendientes(pendientes: 1));
      expect(llamadas, ['resumen']);
    });

    test('operaciones y fotos se suman', () async {
      datos.resumenRespuesta = Right(_resumen(ops: 2, fotos: 3));

      final r = await correr();

      expect(r.swap().toOption().toNullable(), const FailureBorradoConPendientes(pendientes: 5));
    });

    test('si no se pudieron contar (null), ante la duda no se pide nada', () async {
      datos.resumenRespuesta = Right(_resumen(ops: null));

      final r = await correr();

      expect(r.swap().toOption().toNullable(), const FailureDatosLocalesIlegibles());
      expect(llamadas, ['resumen']);
    });

    test('si el resumen falla, devuelve esa falla y no pide nada', () async {
      datos.resumenRespuesta = const Left(FailureInesperado());

      final r = await correr();

      expect(r.isLeft(), isTrue);
      expect(llamadas, ['resumen']);
    });
  });

  group('dado que el servidor no confirma la baja, el teléfono no se toca', () {
    final fallas = <String, Failure>{
      'sin conexión': const FailureBajaSinConexion(),
      'el servidor no confirma': const FailureBajaNoConfirmada(),
      'coordina una campaña que no terminó': const FailureBajaCoordinaCampania(),
      'es administrador': const FailureBajaAdministrador(),
      'el servidor vio operaciones sin subir': const FailureBajaConPendientes(pendientes: 1),
      'la sesión no vale': const FailureBajaSesionVencida(),
    };
    fallas.forEach((nombre, falla) {
      test('cuando $nombre, no borra nada ni cierra la sesión', () async {
        baja.respuesta = Left(falla);

        final r = await correr();

        expect(r.swap().toOption().toNullable(), falla);
        expect(llamadas, ['resumen', 'baja']);
        expect(pasos, [PasoBorrado.dandoDeBaja], reason: 'nunca llega a borrar');
        verifyNever(auth.cerrarSesion);
      });
    });
  });

  group('dado que la baja ya se confirmó y el borrado del teléfono falló', () {
    test('cuando el borrado falla, devuelve la falla y no cierra la sesión', () async {
      datos.borradoRespuesta = const Left(FailureInesperado());

      final r = await correr();

      expect(r.isLeft(), isTrue);
      expect(llamadas, ['resumen', 'baja', 'marca', 'borrar']);
      expect(pasos.last, PasoBorrado.borrandoDatos, reason: 'la baja ya estaba confirmada');
      verifyNever(auth.cerrarSesion);
      expect(porTerminar.marca, isNotNull, reason: 'falta terminar: la marca sigue puesta');
    });

    test(
      'cuando reintenta, no vuelve a contar ni a pedir la baja: solo termina de borrar',
      () async {
        final r = await correr(reintento: true, drive: true);

        expect(r.isRight(), isTrue);
        expect(llamadas, ['marca', 'borrar', 'cerrarSesion', 'marca-borrada']);
        expect(datos.reintentos, [true]);
        expect(baja.avisos, isEmpty);
        expect(pasos, [PasoBorrado.borrandoDatos, PasoBorrado.cerrandoSesion]);
      },
    );

    test('si borra pero la sesión guardada no se puede borrar, devuelve esa falla', () async {
      when(auth.cerrarSesion).thenAnswer((_) async => const Left(FailureInesperado()));

      final r = await correr();

      expect(r.isLeft(), isTrue);
      expect(porTerminar.marca, isNotNull, reason: 'la sesión sigue: falta terminar');
      expect(
        llamadas,
        isNot(contains('marca-borrada')),
        reason: 'la marca no se borra si no terminó',
      );
    });

    test('la elección del backup en Drive llega al borrado', () async {
      final r = await correr(drive: true);

      expect(r.isRight(), isTrue);
    });
  });

  group('«Terminar el borrado» (#806): la marca de la baja confirmada', () {
    test('se deja entre la baja y el borrado, con la elección del backup en Drive', () async {
      await correr(drive: true);

      expect(llamadas.indexOf('marca'), greaterThan(llamadas.indexOf('baja')));
      expect(llamadas.indexOf('marca'), lessThan(llamadas.indexOf('borrar')));
    });

    test('si el proceso se corta entre la baja y el borrado, la marca ya está puesta y dice si '
        'había que borrar Drive', () async {
      // El proceso muere con el borrado en vuelo: el borrado nunca contesta.
      final nuncaTermina = Completer<void>();
      final cortado = _DatosQueNuncaTerminan(llamadas, nuncaTermina);
      final casoCortado = EliminarMiCuentaUseCase(cortado, baja, auth, porTerminar);

      unawaited(
        casoCortado(const EliminarMiCuentaParams(incluirBackupDrive: true)).then<void>((_) {}),
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(llamadas, ['resumen', 'baja', 'marca', 'borrar']);
      expect(porTerminar.marca, const BorradoPorTerminar(incluirBackupDrive: true));
      verifyNever(auth.cerrarSesion);
    });

    test('la elección «sin Drive» también queda guardada', () async {
      datos.borradoRespuesta = const Left(FailureInesperado());

      await correr();

      expect(porTerminar.marca, const BorradoPorTerminar(incluirBackupDrive: false));
    });

    test('con la baja rechazada no se deja ninguna marca: la cuenta sigue activa', () async {
      baja.respuesta = const Left(FailureBajaNoConfirmada());

      await correr();

      expect(llamadas, ['resumen', 'baja']);
      expect(porTerminar.marca, isNull);
    });

    test('con algo sin subir tampoco: no se pidió nada', () async {
      datos.resumenRespuesta = Right(_resumen(fotos: 1));

      await correr();

      expect(porTerminar.marca, isNull);
    });

    test(
      'la que ya estaba puesta se borra al terminar el reintento, con la sesión cerrada',
      () async {
        porTerminar.marca = const BorradoPorTerminar(incluirBackupDrive: true);

        final r = await correr(reintento: true, drive: true);

        expect(r.isRight(), isTrue);
        expect(porTerminar.marca, isNull);
        expect(llamadas.indexOf('marca-borrada'), greaterThan(llamadas.indexOf('cerrarSesion')));
      },
    );
  });
}

/// El borrado del teléfono no contesta nunca: el proceso se cortó.
final class _DatosQueNuncaTerminan implements DatosLocalesRepository {
  _DatosQueNuncaTerminan(this.llamadas, this.espera);

  final List<String> llamadas;
  final Completer<void> espera;

  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async {
    llamadas.add('resumen');
    return Right(_resumen());
  }

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async {
    llamadas.add('borrar');
    await espera.future;
    return const Right(ResultadoBorradoDatosLocales.completo);
  }
}
