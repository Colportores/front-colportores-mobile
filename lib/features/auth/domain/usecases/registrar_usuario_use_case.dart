import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/politica_password.dart';
import '../entities/resultado_registro.dart';
import '../entities/terminos_de_uso.dart';
import '../repositories/auth_repository.dart';
import '../services/validador_email.dart';

/// Parámetros de [RegistrarUsuarioUseCase].
final class RegistrarUsuarioParams extends Equatable {
  const RegistrarUsuarioParams({
    required this.nombre,
    required this.apellido,
    required this.cedula,
    required this.email,
    required this.password,
    required this.aceptaTerminos,
    required this.aceptaTradeOffE2E,
  });

  final String nombre;
  final String apellido;
  final String cedula;
  final String email;
  final String password;
  final bool aceptaTerminos;

  /// Segunda casilla obligatoria de HU-AUTH-001 (R-AU05, issue #85): el usuario confirma que
  /// entendió el trade-off de la DEK envuelta (ADR-006) — sin la contraseña no se puede
  /// descifrar el backup, aunque conserve el teléfono (el Keystore abre la DB local igual).
  final bool aceptaTradeOffE2E;

  /// [props] lleva cédula, email y la contraseña en texto plano; `EquatableConfig.stringify`
  /// arranca en `true` en debug, así que sin esto cualquier interpolación de estos params
  /// filtraría esos datos (convenciones-desarrollo.md §7.5).
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [
    nombre,
    apellido,
    cedula,
    email,
    password,
    aceptaTerminos,
    aceptaTradeOffE2E,
  ];
}

/// HU-AUTH-001/002 — Registro de cuenta.
///
/// 1. Valida la entrada y devuelve `Left(FailureValidacion)` con el detalle por campo (mismo
///    formato que [IniciarSesionUseCase]).
/// 2. Normaliza (nombre/apellido sin espacios, email en minúsculas, documento sin separadores y en
///    mayúsculas).
/// 3. Delega en el repositorio. Con Supabase Auth real y "Confirm email" activo, `signUp` no deja
///    la sesión iniciada: el [ResultadoRegistro] vuelve con `sesion: null`
///    (`requiereVerificacion == true`) y la UI tiene que ofrecer verificar antes de entrar. El
///    fake en memoria no tiene ese paso y deja la sesión iniciada directamente.
///
/// El documento acepta letras y dígitos (cédula, DNI o pasaporte de quien viene de afuera). El dígito
/// verificador de la cédula uruguaya no está documentado: no se valida acá.
final class RegistrarUsuarioUseCase implements UseCase<ResultadoRegistro, RegistrarUsuarioParams> {
  const RegistrarUsuarioUseCase(this._repository);

  final AuthRepository _repository;

  /// Lo que dice el campo cuando el email está incompleto o mal armado.
  static const String _emailIncompleto =
      'El email no es válido. Revisá que esté completo, como nombre@correo.com.';

  /// Lo que dice el campo cuando el documento no tiene la forma que acepta el servidor
  /// (backend-supabase#371): letras A-Z y dígitos, de 5 a 20, sin símbolos.
  static const String _cedulaInvalida =
      'Revisá el documento: usá solo letras y números, de 5 a 20. Ej.: AB12345.';

  /// Sin espacios (cualquier tipo), puntos, guiones ni caracteres invisibles (categoría Cf: el espacio
  /// de ancho cero, las marcas de dirección; igual que el correo, HU-AUTH-001): lo mismo que `cedula_normalizada` del servidor.
  static final RegExp _cedulaSeparadoresRegExp = RegExp(r'[.\-\s\p{Cf}]', unicode: true);
  static final RegExp _cedulaInvisiblesRegExp = RegExp(r'\p{Cf}', unicode: true);
  static final RegExp _cedulaNormalizadaRegExp = RegExp(r'^[A-Z0-9]{5,20}$');

  @override
  Future<Either<Failure, ResultadoRegistro>> call(RegistrarUsuarioParams params) async {
    final nombre = params.nombre.trim();
    final apellido = params.apellido.trim();
    final email = ValidadorEmail.normalizar(params.email);
    final cedula = params.cedula.replaceAll(_cedulaInvisiblesRegExp, '').trim();
    final cedulaNormalizada = cedula.replaceAll(_cedulaSeparadoresRegExp, '').toUpperCase();
    final errores = <String, String>{};

    if (nombre.isEmpty) errores['nombre'] = 'Ingresá tu nombre';
    if (apellido.isEmpty) errores['apellido'] = 'Ingresá tu apellido';

    if (cedula.isEmpty) {
      errores['cedula'] = 'Ingresá tu documento';
    } else if (!_cedulaNormalizadaRegExp.hasMatch(cedulaNormalizada)) {
      errores['cedula'] = _cedulaInvalida;
    }

    if (email.isEmpty) {
      errores['email'] = 'Ingresá tu email';
    } else if (ValidadorEmail.mensaje(email, siIncompleto: _emailIncompleto) case final aviso?) {
      errores['email'] = aviso;
    }

    if (PoliticaPassword.validar(params.password) case final error?) {
      errores['password'] = error;
    }

    if (!params.aceptaTerminos) {
      errores['aceptaTerminos'] = 'Tenés que aceptar los términos.';
    }

    if (!params.aceptaTradeOffE2E) {
      errores['aceptaTradeOffE2E'] = 'Tenés que aceptar el trade-off de tu contraseña.';
    }

    if (errores.isNotEmpty) return Left(FailureValidacion(campos: errores));

    return _repository.registrar(
      nombre: nombre,
      apellido: apellido,
      cedula: cedulaNormalizada,
      email: email,
      password: params.password,
      terminosVersion: TerminosDeUso.versionVigente,
    );
  }
}
