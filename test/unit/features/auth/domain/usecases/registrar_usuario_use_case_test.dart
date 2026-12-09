// Test de dominio: Dart puro. No importa Flutter, Drift ni Supabase (CLAUDE.md §Tests).
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resultado_registro.dart';
import 'package:colportores_mobile/features/auth/domain/entities/sesion.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/registrar_usuario_use_case.dart';
import 'package:dartz/dartz.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../../../../../helpers/casos_email.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository repository;
  late RegistrarUsuarioUseCase useCase;

  final sesion = Sesion(
    usuarioId: '01920000-0000-7000-8000-000000000001',
    email: 'ana@example.com',
    accessToken: 'jwt',
    expiraEn: DateTime.utc(2030),
  );

  const RegistrarUsuarioParams datosValidos = RegistrarUsuarioParams(
    nombre: 'Ana',
    apellido: 'Pérez',
    cedula: '1.234.567-8',
    email: 'ana@example.com',
    password: 'Secreto123',
    aceptaTerminos: true,
    aceptaTradeOffE2E: true,
  );

  setUp(() {
    repository = _MockAuthRepository();
    useCase = RegistrarUsuarioUseCase(repository);
  });

  void stubRepositorio(Either<Failure, ResultadoRegistro> resultado) {
    when(
      () => repository.registrar(
        nombre: any(named: 'nombre'),
        apellido: any(named: 'apellido'),
        cedula: any(named: 'cedula'),
        email: any(named: 'email'),
        password: any(named: 'password'),
        terminosVersion: any(named: 'terminosVersion'),
      ),
    ).thenAnswer((_) async => resultado);
  }

  group('RegistrarUsuarioUseCase', () {
    group('dado que los datos son válidos', () {
      test('cuando registra, delega en el repositorio con email y cédula normalizados', () async {
        final resultadoRegistro = ResultadoRegistro(sesion: sesion, email: sesion.email);
        stubRepositorio(Right(resultadoRegistro));

        final resultado = await useCase(
          const RegistrarUsuarioParams(
            nombre: '  Ana ',
            apellido: ' Pérez ',
            cedula: '1.234.567-8',
            email: '  Ana@Example.COM ',
            password: 'Secreto123',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(resultado, Right<Failure, ResultadoRegistro>(resultadoRegistro));
        verify(
          () => repository.registrar(
            nombre: 'Ana',
            apellido: 'Pérez',
            cedula: '12345678',
            email: 'ana@example.com',
            password: 'Secreto123',
            terminosVersion: 'v1',
          ),
        ).called(1);
      });

      for (final email in emailsValidosRaros) {
        test('cuando el email es «$email» (raro pero válido), llega al repositorio', () async {
          stubRepositorio(Right(ResultadoRegistro(sesion: sesion, email: sesion.email)));

          final resultado = await useCase(
            RegistrarUsuarioParams(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: datosValidos.cedula,
              email: email,
              password: datosValidos.password,
              aceptaTerminos: true,
              aceptaTradeOffE2E: true,
            ),
          );

          expect(resultado.isRight(), isTrue);
          verify(
            () => repository.registrar(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: '12345678',
              email: email.toLowerCase(),
              password: datosValidos.password,
              terminosVersion: 'v1',
            ),
          ).called(1);
        });
      }

      for (final c in invisiblesDeFormato) {
        for (final (lugar, emails) in [
          ('en el medio', emailsConInvisibleEnElMedio(c)),
          ('al borde', emailsConInvisibleAlBorde(c)),
        ]) {
          test(
            'cuando el email trae ${codigoUnicode(c)} $lugar, llega limpio al repositorio',
            () async {
              stubRepositorio(Right(ResultadoRegistro(sesion: sesion, email: sesion.email)));

              for (final email in emails) {
                final resultado = await useCase(
                  RegistrarUsuarioParams(
                    nombre: datosValidos.nombre,
                    apellido: datosValidos.apellido,
                    cedula: datosValidos.cedula,
                    email: email,
                    password: datosValidos.password,
                    aceptaTerminos: true,
                    aceptaTradeOffE2E: true,
                  ),
                );

                expect(resultado.isRight(), isTrue, reason: email.runes.toString());
              }

              verify(
                () => repository.registrar(
                  nombre: datosValidos.nombre,
                  apellido: datosValidos.apellido,
                  cedula: '12345678',
                  email: emailLimpio,
                  password: datosValidos.password,
                  terminosVersion: 'v1',
                ),
              ).called(emails.length);
            },
          );
        }
      }

      test('una mayúscula con tilde o Ñ cumple la política («Ñandú2026», «Élan2026»)', () async {
        for (final password in ['Ñandú2026', 'Élan2026']) {
          stubRepositorio(Right(ResultadoRegistro(sesion: sesion, email: sesion.email)));

          final resultado = await useCase(
            RegistrarUsuarioParams(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: datosValidos.cedula,
              email: datosValidos.email,
              password: password,
              aceptaTerminos: true,
              aceptaTradeOffE2E: true,
            ),
          );

          expect(resultado.isRight(), isTrue, reason: password);
        }
      });

      test('cuando el repositorio falla, propaga el Failure sin transformarlo', () async {
        stubRepositorio(const Left(FailureEmailYaRegistrado()));

        final resultado = await useCase(datosValidos);

        expect(resultado, const Left<Failure, ResultadoRegistro>(FailureEmailYaRegistrado()));
      });
    });

    group('dado que los datos son inválidos', () {
      Future<Map<String, String>> camposInvalidos(RegistrarUsuarioParams params) async {
        final resultado = await useCase(params);
        expect(resultado.isLeft(), isTrue);
        final failure = resultado.swap().getOrElse(() => throw StateError('esperaba Left'));
        expect(failure, isA<FailureValidacion>());
        verifyNever(
          () => repository.registrar(
            nombre: any(named: 'nombre'),
            apellido: any(named: 'apellido'),
            cedula: any(named: 'cedula'),
            email: any(named: 'email'),
            password: any(named: 'password'),
            terminosVersion: any(named: 'terminosVersion'),
          ),
        );
        return (failure as FailureValidacion).campos;
      }

      test('cuando el email son solo invisibles, marca el campo email como vacío', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: String.fromCharCodes(invisiblesDeFormato),
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'email': 'Ingresá tu email'});
      });

      test('cuando el nombre está vacío, marca el campo nombre', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: '   ',
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'nombre': 'Ingresá tu nombre'});
      });

      test('cuando el apellido está vacío, marca el campo apellido', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: '',
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'apellido': 'Ingresá tu apellido'});
      });

      test('cuando la cédula está vacía, marca el campo cedula', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: '   ',
            email: datosValidos.email,
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'cedula': 'Ingresá tu documento'});
      });

      for (final invalida in [
        '1234abc!',
        '12.34',
        'AB-1',
        '123456789012345678901',
        'ÑANDÚ1234',
        '12345,678',
      ]) {
        test(
          'cuando el documento es «$invalida», marca el campo cedula y dice qué hacer',
          () async {
            final campos = await camposInvalidos(
              RegistrarUsuarioParams(
                nombre: datosValidos.nombre,
                apellido: datosValidos.apellido,
                cedula: invalida,
                email: datosValidos.email,
                password: datosValidos.password,
                aceptaTerminos: true,
                aceptaTradeOffE2E: true,
              ),
            );

            expect(campos, {
              'cedula': 'Revisá el documento: usá solo letras y números, de 5 a 20. Ej.: AB12345.',
            });
          },
        );
      }

      for (final (escrito, enviado) in [
        ('AB12345', 'AB12345'),
        ('AB12\u200b345\ufeff', 'AB12345'),
        ('a9999999', 'A9999999'),
        ('aa 999.99', 'AA99999'),
        ('4.812.309-2', '48123092'),
        ('1234567', '1234567'),
        ('12345', '12345'),
        ('12345678901234567890', '12345678901234567890'),
        (' x-1 2.3 4 5 ', 'X12345'),
      ]) {
        test('cuando el documento es «$escrito», llega al repositorio como «$enviado»', () async {
          stubRepositorio(Right(ResultadoRegistro(sesion: sesion, email: sesion.email)));

          final resultado = await useCase(
            RegistrarUsuarioParams(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: escrito,
              email: datosValidos.email,
              password: datosValidos.password,
              aceptaTerminos: true,
              aceptaTradeOffE2E: true,
            ),
          );

          expect(resultado.isRight(), isTrue);
          verify(
            () => repository.registrar(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: enviado,
              email: datosValidos.email,
              password: datosValidos.password,
              terminosVersion: 'v1',
            ),
          ).called(1);
        });
      }

      test('cuando el email no tiene formato válido, marca el campo email', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: 'no-es-un-email',
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {
          'email': 'El email no es válido. Revisá que esté completo, como nombre@correo.com.',
        });
      });

      for (final email in emailsIncompletos) {
        test('cuando el email «$email» está incompleto, marca el campo email con el texto de la '
            'pantalla', () async {
          final campos = await camposInvalidos(
            RegistrarUsuarioParams(
              nombre: datosValidos.nombre,
              apellido: datosValidos.apellido,
              cedula: datosValidos.cedula,
              email: email,
              password: datosValidos.password,
              aceptaTerminos: true,
              aceptaTradeOffE2E: true,
            ),
          );

          expect(campos, {
            'email': 'El email no es válido. Revisá que esté completo, como nombre@correo.com.',
          });
        });
      }

      // HU-AUTH-001 listaba como caso borde «tildes en el local-part (RFC 6531)», pero Supabase Auth
      // rechaza esos emails con un 400 `validation_failed`: la decisión del 10/10 (#353) es avisarlo
      // en el campo, con el mismo texto que las otras pantallas, en vez de mandarlo al servidor.
      for (final email in [...emailsConCaracterNoPermitido, 'José.Pérez@example.com']) {
        test(
          'cuando el email «$email» lleva un carácter que no va, avisa y no llega al servidor',
          () async {
            final campos = await camposInvalidos(
              RegistrarUsuarioParams(
                nombre: datosValidos.nombre,
                apellido: datosValidos.apellido,
                cedula: datosValidos.cedula,
                email: email,
                password: datosValidos.password,
                aceptaTerminos: true,
                aceptaTradeOffE2E: true,
              ),
            );

            expect(campos, {'email': avisoCaracterNoPermitido});
          },
        );
      }

      test('cuando la contraseña no tiene mayúscula ni número, marca el campo password', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'secretito',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'password': 'Usá al menos 8 caracteres, una mayúscula y un número.'});
      });

      // Refuerzo: la política es "≥ 8 y mayúscula y dígito" combinados (Supuesto S1 de la HU),
      // no solo "algo de cada uno". Con mayúscula y dígito pero 7 caracteres tiene que rechazarla
      // igual que si le faltara la mayúscula o el dígito.
      test('cuando la contraseña tiene mayúscula y dígito pero menos de 8 caracteres, marca el '
          'campo password', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'Ab1defg',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'password': 'Usá al menos 8 caracteres, una mayúscula y un número.'});
      });

      test('con 7 caracteres visibles (un emoji cuenta 1) marca el campo password', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'Ab1😀😀😀😀',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'password': 'Usá al menos 8 caracteres, una mayúscula y un número.'});
      });

      test('con 73 bytes (72 + 1) marca el campo password y no llama al repositorio', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'Aa1${'x' * 70}',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'password': 'Es demasiado larga. Acortala.'});
        verifyNever(
          () => repository.registrar(
            nombre: any(named: 'nombre'),
            apellido: any(named: 'apellido'),
            cedula: any(named: 'cedula'),
            email: any(named: 'email'),
            password: any(named: 'password'),
            terminosVersion: any(named: 'terminosVersion'),
          ),
        );
      });

      test('con 38 caracteres de 2 bytes (75 bytes) también es demasiado larga', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'Ñ1${'ñ' * 36}',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'password': 'Es demasiado larga. Acortala.'});
      });

      test('con exactamente 72 bytes registra', () async {
        final resultadoRegistro = ResultadoRegistro(sesion: sesion, email: sesion.email);
        stubRepositorio(Right(resultadoRegistro));

        final resultado = await useCase(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: 'Aa1${'x' * 69}',
            aceptaTerminos: true,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(resultado.isRight(), isTrue);
      });

      test('cuando no acepta los términos, marca el campo aceptaTerminos', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: datosValidos.password,
            aceptaTerminos: false,
            aceptaTradeOffE2E: true,
          ),
        );

        expect(campos, {'aceptaTerminos': 'Tenés que aceptar los términos.'});
      });

      // Issue #85 (R-AU05): segunda casilla obligatoria, independiente de la de términos.
      test('cuando no acepta el trade-off E2E, marca el campo aceptaTradeOffE2E', () async {
        final campos = await camposInvalidos(
          RegistrarUsuarioParams(
            nombre: datosValidos.nombre,
            apellido: datosValidos.apellido,
            cedula: datosValidos.cedula,
            email: datosValidos.email,
            password: datosValidos.password,
            aceptaTerminos: true,
            aceptaTradeOffE2E: false,
          ),
        );

        expect(campos, {'aceptaTradeOffE2E': 'Tenés que aceptar el trade-off de tu contraseña.'});
      });

      test('cuando todos los datos son inválidos, reporta todos los campos a la vez', () async {
        final campos = await camposInvalidos(
          const RegistrarUsuarioParams(
            nombre: '',
            apellido: '',
            cedula: '',
            email: '',
            password: '',
            aceptaTerminos: false,
            aceptaTradeOffE2E: false,
          ),
        );

        expect(
          campos.keys,
          containsAll([
            'nombre',
            'apellido',
            'cedula',
            'email',
            'password',
            'aceptaTerminos',
            'aceptaTradeOffE2E',
          ]),
        );
      });
    });
  });
}
