import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/usecases/use_case.dart';
import '../entities/cobranza.dart';
import '../entities/detalle_del_cobro.dart';
import '../repositories/correccion_de_cobro_repository.dart';
import 'registrar_cobro_use_case.dart';

/// Parámetros de [CorregirCobroUseCase].
final class CorregirCobroParams extends Equatable {
  const CorregirCobroParams({
    required this.cobranzaId,
    required this.colportorId,
    required this.montoCentavos,
    required this.medio,
    this.tarjetaTipo,
    this.tarjetaMarca,
    this.numeroAprobacion,
    this.referenciaTransferencia,
    this.bancoOrigen,
  });

  final String cobranzaId;

  /// UUID del usuario con la sesión iniciada: solo corrige cobros propios.
  final String colportorId;

  /// El monto con que queda el cobro, en centavos.
  final int montoCentavos;

  /// Cómo pagó el cliente, con que queda el cobro.
  final MedioCobranza medio;

  /// Solo se guardan con [MedioCobranza.tarjeta]; con otro medio se descartan (HU-COB-002).
  final TipoTarjeta? tarjetaTipo;
  final String? tarjetaMarca;
  final String? numeroAprobacion;

  /// Solo se guardan con [MedioCobranza.transferencia]; con otro medio se descartan (HU-COB-003).
  final String? referenciaTransferencia;
  final String? bancoOrigen;

  @override
  List<Object?> get props => [
    cobranzaId,
    colportorId,
    montoCentavos,
    medio,
    tarjetaTipo,
    tarjetaMarca,
    numeroAprobacion,
    referenciaTransferencia,
    bancoOrigen,
  ];
}

/// HU-COB-006, «Cobro fijo» (decisión de Cristian, 27/10) y «Corregir off» (28/10): corrige el monto o el
/// medio de un cobro propio, sin motivo, dentro de las 72 h y con el ticket sin validar.
///
/// 1. Valida lo que cargó la colportora y **no guarda nada** si algo está mal: un monto mayor que cero que
///    entre en el entero del servidor y datos del medio que entren en el largo que acepta (los mismos topes
///    del cobro, [RegistrarCobroUseCase]).
/// 2. Arma lo que queda con los datos del medio que corresponde: lo de la tarjeta solo con tarjeta y lo de la
///    transferencia solo con transferencia (el servidor rechaza cualquier otra mezcla), sin espacios de más.
/// 3. Lo guarda por [CorreccionDeCobroRepository.corregir] con la hora del teléfono, que es la que sube como
///    `corregido_at`: el servidor la acepta dentro de las 72 h del cobro, con 5 minutos de margen de reloj y
///    si sube dentro de la gracia.
///
/// Con los mismos datos que ya tiene el cobro es idempotente.
final class CorregirCobroUseCase implements UseCase<CorreccionHecha, CorregirCobroParams> {
  CorregirCobroUseCase(this._repository, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;

  final CorreccionDeCobroRepository _repository;
  final DateTime Function() _ahora;

  @override
  Future<Either<Failure, CorreccionHecha>> call(CorregirCobroParams params) async {
    if (params.cobranzaId.trim().isEmpty || params.colportorId.trim().isEmpty) {
      return const Left(FailureCobroNoCorregido(causa: 'faltan_ids'));
    }
    if (params.montoCentavos <= 0 || params.montoCentavos > RegistrarCobroUseCase.maximoCentavos) {
      return const Left(FailureCobroMontoInvalido());
    }
    final conTarjeta = params.medio == MedioCobranza.tarjeta;
    final conTransferencia = params.medio == MedioCobranza.transferencia;
    final marca = conTarjeta ? RegistrarCobroUseCase.limpiar(params.tarjetaMarca) : null;
    final aprobacion = conTarjeta ? RegistrarCobroUseCase.limpiar(params.numeroAprobacion) : null;
    final referencia = conTransferencia
        ? RegistrarCobroUseCase.limpiar(params.referenciaTransferencia)
        : null;
    final banco = conTransferencia ? RegistrarCobroUseCase.limpiar(params.bancoOrigen) : null;
    // En puntos de código (`runes`), la misma medida del campo y del servidor (`char_length`).
    if ((marca?.runes.length ?? 0) > RegistrarCobroUseCase.maximoMarca ||
        (aprobacion?.runes.length ?? 0) > RegistrarCobroUseCase.maximoAprobacion ||
        (referencia?.runes.length ?? 0) > RegistrarCobroUseCase.maximoReferencia ||
        (banco?.runes.length ?? 0) > RegistrarCobroUseCase.maximoBanco) {
      return const Left(FailureCobroDatoDelMedioInvalido());
    }
    return _repository.corregir(
      cobranzaId: params.cobranzaId.trim(),
      colportorId: params.colportorId.trim(),
      ahora: _ahora().toUtc(),
      montoCentavos: params.montoCentavos,
      medio: params.medio,
      tarjetaTipo: conTarjeta ? params.tarjetaTipo : null,
      tarjetaMarca: marca,
      numeroAprobacion: aprobacion,
      referenciaTransferencia: referencia,
      bancoOrigen: banco,
    );
  }
}
