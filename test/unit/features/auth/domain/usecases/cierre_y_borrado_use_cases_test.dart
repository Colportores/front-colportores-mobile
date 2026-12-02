// HU-AUTH-006 (cerrar sesión) y HU-AUTH-010 (borrar datos locales): los use cases orquestan, la
// lógica de cada paso vive en los repositorios.
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/usecases/use_case.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_cierre_sesion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/borrar_datos_locales_use_case.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/cerrar_sesion_use_case.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/obtener_resumen_datos_locales_use_case.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/reintentar_revocacion_pendiente_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockDatosLocalesRepository extends Mock implements DatosLocalesRepository {}

const _sinPendientes = ResumenDatosLocales(
  personas: 1,
  visitas: 2,
  operacionesSinSincronizar: 0,
  hayBackupEnDrive: false,
);

ResumenDatosLocales _conPendientes(int? n) => ResumenDatosLocales(
  personas: 1,
  visitas: 2,
  operacionesSinSincronizar: n,
  hayBackupEnDrive: false,
);

void main() {
  late _MockAuthRepository auth;
  late _MockDatosLocalesRepository datos;

  setUp(() {
    auth = _MockAuthRepository();
    datos = _MockDatosLocalesRepository();
    when(
      auth.cerrarSesion,
    ).thenAnswer((_) async => const Right(ResultadoCierreSesion.revocacionPendiente));
    when(datos.resumen).thenAnswer((_) async => const Right(_sinPendientes));
  });

  test('CerrarSesionUseCase delega en el repositorio', () async {
    final r = await CerrarSesionUseCase(auth)(const NoParams());

    expect(
      r,
      const Right<Failure, ResultadoCierreSesion>(ResultadoCierreSesion.revocacionPendiente),
    );
  });

  test('ReintentarRevocacionPendienteUseCase delega en el repositorio', () async {
    when(auth.reintentarRevocacionPendiente).thenAnswer((_) async => const Right(unit));

    final r = await ReintentarRevocacionPendienteUseCase(auth)(const NoParams());

    expect(r, const Right<Failure, Unit>(unit));
  });

  test('ObtenerResumenDatosLocalesUseCase delega en el repositorio', () async {
    const resumen = ResumenDatosLocales(
      personas: 1,
      visitas: 2,
      operacionesSinSincronizar: 3,
      hayBackupEnDrive: false,
    );
    when(datos.resumen).thenAnswer((_) async => const Right(resumen));

    final r = await ObtenerResumenDatosLocalesUseCase(datos)(const NoParams());

    expect(r, const Right<Failure, ResumenDatosLocales>(resumen));
  });

  group('BorrarDatosLocalesUseCase', () {
    test('si el borrado sale bien, después cierra la sesión (revocación best-effort)', () async {
      when(
        () => datos.borrar(incluirBackupDrive: true),
      ).thenAnswer((_) async => const Right(ResultadoBorradoDatosLocales.completo));

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: true),
      );

      expect(
        r,
        const Right<Failure, ResultadoBorradoDatosLocales>(ResultadoBorradoDatosLocales.completo),
      );
      verify(auth.cerrarSesion).called(1);
    });

    test('si el borrado falla, no cierra la sesión', () async {
      when(
        () => datos.borrar(incluirBackupDrive: false),
      ).thenAnswer((_) async => const Left(FailureInesperado()));

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: false),
      );

      expect(r, const Left<Failure, ResultadoBorradoDatosLocales>(FailureInesperado()));
      verifyNever(auth.cerrarSesion);
    });

    test('si borra pero la sesión guardada no se puede borrar, devuelve ese Left', () async {
      when(
        () => datos.borrar(incluirBackupDrive: false),
      ).thenAnswer((_) async => const Right(ResultadoBorradoDatosLocales.completo));
      when(auth.cerrarSesion).thenAnswer((_) async => const Left(FailureInesperado()));

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: false),
      );

      expect(r, const Left<Failure, ResultadoBorradoDatosLocales>(FailureInesperado()));
    });

    test(
      'si hay operaciones sin sincronizar, no borra nada ni cierra la sesión (vista 19)',
      () async {
        when(datos.resumen).thenAnswer((_) async => Right(_conPendientes(3)));

        final r = await BorrarDatosLocalesUseCase(datos, auth)(
          const BorrarDatosLocalesParams(incluirBackupDrive: true),
        );

        expect(
          r,
          const Left<Failure, ResultadoBorradoDatosLocales>(
            FailureBorradoConPendientes(pendientes: 3),
          ),
        );
        verifyNever(() => datos.borrar(incluirBackupDrive: any(named: 'incluirBackupDrive')));
        verifyNever(auth.cerrarSesion);
      },
    );

    test('si hay fotos de tickets sin subir, tampoco borra ni cierra la sesión (decisión «Foto sin '
        'sub», 03/11; #806)', () async {
      when(datos.resumen).thenAnswer(
        (_) async => const Right(
          ResumenDatosLocales(
            personas: 1,
            visitas: 2,
            operacionesSinSincronizar: 0,
            hayBackupEnDrive: false,
            fotosDeTicketsSinSubir: 2,
          ),
        ),
      );

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: true),
      );

      expect(
        r,
        const Left<Failure, ResultadoBorradoDatosLocales>(
          FailureBorradoConPendientes(pendientes: 2),
        ),
      );
      verifyNever(() => datos.borrar(incluirBackupDrive: any(named: 'incluirBackupDrive')));
      verifyNever(auth.cerrarSesion);
    });

    test('con reintento no vuelve a contar las fotos: el borrado ya empezó', () async {
      when(
        () => datos.borrar(incluirBackupDrive: false, reintento: true),
      ).thenAnswer((_) async => const Right(ResultadoBorradoDatosLocales.completo));

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: false, reintento: true),
      );

      expect(r.isRight(), isTrue);
      verifyNever(datos.resumen);
    });

    test(
      'si no se pudieron contar, también se niega: sin saber si se pierde algo, no borra',
      () async {
        when(datos.resumen).thenAnswer((_) async => Right(_conPendientes(null)));

        final r = await BorrarDatosLocalesUseCase(datos, auth)(
          const BorrarDatosLocalesParams(incluirBackupDrive: false),
        );

        expect(r, const Left<Failure, ResultadoBorradoDatosLocales>(FailureBorradoConPendientes()));
        verifyNever(() => datos.borrar(incluirBackupDrive: any(named: 'incluirBackupDrive')));
      },
    );

    test('si el resumen falla, no borra y devuelve esa falla', () async {
      when(datos.resumen).thenAnswer((_) async => const Left(FailureDatosLocalesIlegibles()));

      final r = await BorrarDatosLocalesUseCase(datos, auth)(
        const BorrarDatosLocalesParams(incluirBackupDrive: false),
      );

      expect(r, const Left<Failure, ResultadoBorradoDatosLocales>(FailureDatosLocalesIlegibles()));
      verifyNever(() => datos.borrar(incluirBackupDrive: any(named: 'incluirBackupDrive')));
    });

    test(
      'el reintento de un borrado que falló a mitad no vuelve a contar: termina el trabajo',
      () async {
        when(datos.resumen).thenAnswer((_) async => Right(_conPendientes(null)));
        when(
          () => datos.borrar(incluirBackupDrive: false, reintento: true),
        ).thenAnswer((_) async => const Right(ResultadoBorradoDatosLocales.completo));

        final r = await BorrarDatosLocalesUseCase(datos, auth)(
          const BorrarDatosLocalesParams(incluirBackupDrive: false, reintento: true),
        );

        expect(r.isRight(), isTrue);
        verifyNever(datos.resumen);
      },
    );

    test(
      'la carrera: si el repositorio se niega por una fila nueva, no cierra la sesión',
      () async {
        // El control previo ve 0, pero entre ese conteo y el cierre de la DB entró una fila.
        when(
          () => datos.borrar(incluirBackupDrive: false),
        ).thenAnswer((_) async => const Left(FailureBorradoConPendientes(pendientes: 1)));

        final r = await BorrarDatosLocalesUseCase(datos, auth)(
          const BorrarDatosLocalesParams(incluirBackupDrive: false),
        );

        expect(
          r,
          const Left<Failure, ResultadoBorradoDatosLocales>(
            FailureBorradoConPendientes(pendientes: 1),
          ),
        );
        verify(() => datos.borrar(incluirBackupDrive: false)).called(1);
        verifyNever(auth.cerrarSesion);
      },
    );

    test('avisa las etapas en orden: primero los datos, después la sesión', () async {
      when(
        () => datos.borrar(incluirBackupDrive: false),
      ).thenAnswer((_) async => const Right(ResultadoBorradoDatosLocales.completo));
      final pasos = <PasoBorrado>[];

      await BorrarDatosLocalesUseCase(datos, auth)(
        BorrarDatosLocalesParams(incluirBackupDrive: false, alAvanzar: pasos.add),
      );

      expect(pasos, [PasoBorrado.borrandoDatos, PasoBorrado.cerrandoSesion]);
    });

    test('si el borrado falla, no avisa la etapa de la sesión', () async {
      when(
        () => datos.borrar(incluirBackupDrive: false),
      ).thenAnswer((_) async => const Left(FailureInesperado()));
      final pasos = <PasoBorrado>[];

      await BorrarDatosLocalesUseCase(datos, auth)(
        BorrarDatosLocalesParams(incluirBackupDrive: false, alAvanzar: pasos.add),
      );

      expect(pasos, [PasoBorrado.borrandoDatos]);
    });

    test('los params se comparan por valor', () {
      expect(
        const BorrarDatosLocalesParams(incluirBackupDrive: true),
        const BorrarDatosLocalesParams(incluirBackupDrive: true),
      );
    });
  });
}
