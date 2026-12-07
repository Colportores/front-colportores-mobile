// HU-AUTH-009, «Base cerrada» (vista 13 B·05 a B·07; ADR-006, «La base que no abre», paso 1): el
// almacén perdió la llave y la copia del teléfono; se prueba cada copia de la llave que viaja con el
// respaldo de Drive contra la base del teléfono. Nunca borra. El repositorio está en memoria.
import 'dart:async';
import 'dart:typed_data';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/core/secure_storage/envoltorio_dek.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/services/turno_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/recuperar_base_con_la_copia_de_drive_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:test/test.dart';

import '../../../../../helpers/db_local_repository_en_memoria.dart';

const _password = 'Secreto123';

EnvoltorioDek _copia(int relleno) => EnvoltorioDek(
  version: 1,
  algoritmo: EnvoltorioDek.algoritmoActual,
  parametros: ParametrosArgon2id.adr006,
  sal: Uint8List.fromList(List<int>.filled(16, relleno)),
  nonce: Uint8List.fromList(List<int>.filled(24, relleno)),
  cifrado: Uint8List.fromList(List<int>.filled(48, relleno)),
);

Uint8List _dek(int relleno) => Uint8List.fromList(List<int>.filled(32, relleno));

void main() {
  late DbLocalRepositoryEnMemoria repo;
  late VigenciaEnMemoria vigencia;
  late TurnoDbLocal turno;
  late RecuperarBaseConLaCopiaDeDriveUseCase recuperar;

  /// La llave de la base de este teléfono.
  final laDeEsteTelefono = _dek(9);

  setUp(() {
    // Una base cerrada: el archivo está, la marca también, pero el almacén perdió la llave y la
    // copia por contraseña.
    repo = DbLocalRepositoryEnMemoria()
      ..marca = MarcaDbLocal.puesta
      ..archivo = true
      ..claveDelArchivo = laDeEsteTelefono;
    vigencia = VigenciaEnMemoria();
    turno = TurnoDbLocal();
    recuperar = RecuperarBaseConLaCopiaDeDriveUseCase(repo, vigencia, turno);
  });

  Future<Either<Failure, AperturaConLaCopiaDeDrive>> con(
    List<EnvoltorioDek> copias, {
    String password = _password,
  }) => recuperar(RecuperarBaseConLaCopiaDeDriveParams(copias: copias, password: password));

  void nadaSeToco() {
    expect(repo.abierta, isFalse);
    expect(repo.archivo, isTrue, reason: 'nunca borra');
    expect(repo.llamadas, isNot(contains('descartar')));
    expect(repo.llamadas, isNot(contains('reconstruir')));
    expect(repo.llamadas, isNot(contains('envolver')));
  }

  test('dada la copia de esta base, cuando la contraseña la abre, entonces abre la base como '
      'estaba, rehace el almacén y la copia del teléfono, y no borra nada', () async {
    final copia = _copia(1);
    repo.envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password);

    expect(
      await con([copia]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.abierta),
    );

    expect(repo.abierta, isTrue);
    expect(repo.dekEnAlmacen, laDeEsteTelefono);
    expect(repo.envoltorio?.dek, laDeEsteTelefono);
    expect(repo.envoltorio?.password, _password);
    expect(repo.llamadas, isNot(contains('descartar')));
    expect(repo.llamadas, isNot(contains('crearDek')));
  });

  test('dadas dos copias, cuando la primera es de otro teléfono, entonces prueba la segunda y abre '
      'con ella', () async {
    final deOtro = _copia(1);
    final deEste = _copia(2);
    repo.envoltoriosDeDrive
      ..[deOtro] = (dek: _dek(5), password: _password)
      ..[deEste] = (dek: laDeEsteTelefono, password: _password);

    expect(
      await con([deOtro, deEste]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.abierta),
    );
    expect(repo.llamadas.where((l) => l == 'abrirDrive'), hasLength(2));
    expect(repo.dekEnAlmacen, laDeEsteTelefono);
  });

  test('dada una copia, cuando la contraseña no la abre, entonces la contraseña no abre y no toca '
      'nada (B·06)', () async {
    final copia = _copia(1);
    repo.envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password);

    expect(
      await con([copia], password: 'otra'),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.contrasenaNoAbre),
    );
    nadaSeToco();
  });

  test('dadas copias que abren con la contraseña, cuando ninguna es la llave de esta base, '
      'entonces ninguna abre la base y no toca nada (B·08 o B·09)', () async {
    final a = _copia(1);
    final b = _copia(2);
    repo.envoltoriosDeDrive
      ..[a] = (dek: _dek(5), password: _password)
      ..[b] = (dek: _dek(6), password: _password);

    expect(
      await con([a, b]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.ningunaAbreLaBase),
    );
    nadaSeToco();
  });

  test('dadas una copia que abre (de otro teléfono) y otra que no abre con la contraseña, cuando '
      'recupera, entonces la contraseña quedó probada: ninguna abre la base', () async {
    final deOtro = _copia(1);
    final otraContrasena = _copia(2);
    repo.envoltoriosDeDrive
      ..[deOtro] = (dek: _dek(5), password: _password)
      ..[otraContrasena] = (dek: laDeEsteTelefono, password: 'la-de-antes');

    expect(
      await con([otraContrasena, deOtro]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.ningunaAbreLaBase),
    );
    nadaSeToco();
  });

  test('dadas una copia dañada y otra que no abre con la contraseña, cuando recupera, entonces la '
      'contraseña no abre', () async {
    final danada = _copia(1); // no está en el mapa: el repositorio no la sabe abrir
    final otraContrasena = _copia(2);
    repo.envoltoriosDeDrive[otraContrasena] = (dek: laDeEsteTelefono, password: _password);

    expect(
      await con([danada, otraContrasena], password: 'otra'),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.contrasenaNoAbre),
    );
    nadaSeToco();
  });

  test('dado que no hay copias, cuando recupera, entonces ninguna se puede usar y no pide '
      'Argon2id', () async {
    expect(
      await con(const []),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.ningunaSePuedeUsar),
    );
    expect(repo.llamadas, isNot(contains('abrirDrive')));
    nadaSeToco();
  });

  test('dadas solo copias que esta app no sabe abrir, cuando recupera, entonces ninguna se puede '
      'usar', () async {
    expect(
      await con([_copia(1), _copia(2)]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.ningunaSePuedeUsar),
    );
    nadaSeToco();
  });

  test(
    'dada la contraseña vacía, cuando recupera, entonces pide la contraseña sin probar nada',
    () async {
      final copia = _copia(1);
      repo.envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password);

      final r = await con([copia], password: '');

      expect(r.fold((f) => f, (_) => null), isA<FailureValidacion>());
      expect(repo.llamadas, isNot(contains('abrirDrive')));
      nadaSeToco();
    },
  );

  test('dado que no hay sesión, cuando recupera, entonces la sesión se cerró y no abre', () async {
    final copia = _copia(1);
    repo.envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password);
    vigencia.haySesion = false;

    expect(
      await con([copia]),
      const Left<Failure, AperturaConLaCopiaDeDrive>(FailureSesionCerrada()),
    );
    nadaSeToco();
  });

  test('dado que la sesión se cierra mientras Argon2id abre la copia, cuando termina, entonces no '
      'abre la base ni toca el almacén', () async {
    final copia = _copia(1);
    repo
      ..envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password)
      ..argon2idPendiente = Completer<void>();

    final enCurso = con([copia]);
    await repo.pidioArgon2id.future;
    vigencia.cerrarSesion();
    repo.argon2idPendiente!.complete();

    expect(await enCurso, const Left<Failure, AperturaConLaCopiaDeDrive>(FailureSesionCerrada()));
    nadaSeToco();
  });

  test('dada la base ya abierta por otro flujo, cuando le llega el turno, entonces sigue abierta '
      'sin probar copias', () async {
    repo.abierta = true;

    expect(
      await con([_copia(1)]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.abierta),
    );
    expect(repo.llamadas, isNot(contains('abrirDrive')));
  });

  test('dado que la base no abre por otra cosa (sin espacio), cuando recupera, entonces devuelve '
      'esa falla y no rehace el almacén', () async {
    final copia = _copia(1);
    repo
      ..envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password)
      ..fallas['abrir'] = const FailureSinEspacio();

    final r = await con([copia]);

    expect(r.fold((f) => f, (_) => null), isA<FailureSinEspacio>());
    nadaSeToco();
  });

  test('dado que reconstruir el almacén falla, cuando la copia abrió la base, entonces la base '
      'queda abierta igual (los datos están)', () async {
    final copia = _copia(1);
    repo
      ..envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password)
      ..reconstruccionSeCortaEn = 1;

    expect(
      await con([copia]),
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.abierta),
    );
    expect(repo.abierta, isTrue);
    expect(repo.llamadas, isNot(contains('descartar')));
  });

  test('dado otro flujo de la DB en curso, cuando recupera, entonces espera su turno', () async {
    final copia = _copia(1);
    repo.envoltoriosDeDrive[copia] = (dek: laDeEsteTelefono, password: _password);
    final otro = Completer<void>();
    unawaited(turno.enExclusiva(() => otro.future));

    final enCurso = con([copia]);
    await Future<void>.delayed(Duration.zero);
    expect(repo.llamadas, isNot(contains('abrirDrive')), reason: 'espera el turno');

    otro.complete();
    expect(
      await enCurso,
      const Right<Failure, AperturaConLaCopiaDeDrive>(AperturaConLaCopiaDeDrive.abierta),
    );
  });

  test(
    'dados los params, cuando se interpolan en un texto, entonces no muestran la contraseña',
    () {
      final stringifyOriginal = EquatableConfig.stringify;
      EquatableConfig.stringify = true;
      addTearDown(() => EquatableConfig.stringify = stringifyOriginal);

      final params = RecuperarBaseConLaCopiaDeDriveParams(copias: [_copia(1)], password: _password);

      expect('$params', isNot(contains(_password)));
    },
  );
}
