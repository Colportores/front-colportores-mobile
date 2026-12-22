import 'package:equatable/equatable.dart';

/// El tipo de beca que asigna el coordinador (HU-BEC-006).
enum TipoDeBeca {
  media,
  completa;

  /// El código del servidor (`campania_colportor.tipo_beca`); `null` con uno que esta versión de la app
  /// no conoce o sin código.
  static TipoDeBeca? desdeCodigo(String? codigo) => switch (codigo) {
    'MEDIA' => media,
    'COMPLETA' => completa,
    _ => null,
  };
}

/// Qué sabe el teléfono de la beca de una inscripción (HU-BEC-003, vista 33E).
sealed class SituacionDeBeca extends Equatable {
  const SituacionDeBeca();

  @override
  List<Object?> get props => const [];
}

/// Todavía no llegó la beca al teléfono (33E·08): no se sabe si tiene una.
final class BecaSinDatos extends SituacionDeBeca {
  const BecaSinDatos();
}

/// En esta campaña no hay becas (permanente, HU-BEC-001): la card no se dibuja.
final class CampaniaSinBecas extends SituacionDeBeca {
  const CampaniaSinBecas();
}

/// La beca como la calculó el servidor la última vez que bajó. Los montos, en centavos; los libros son
/// «libros de beca» (compra a la casa editora ÷ el combo), no libros vendidos.
final class Beca extends SituacionDeBeca {
  const Beca({
    required this.compraCentavos,
    this.tipo,
    this.metaMontoCentavos,
    this.librosFaltantes,
    this.librosDeLaCompra,
    this.tipoAlcanzado,
  });

  /// `null` = sin beca asignada (33E·06).
  final TipoDeBeca? tipo;

  /// La meta de compra a la casa editora; `null` sin beca.
  final int? metaMontoCentavos;

  /// Lo comprado a la casa editora en la campaña (solo bonificables).
  final int compraCentavos;

  /// Los libros que faltan para la meta: 0 = alcanzada; `null` sin beca.
  final int? librosFaltantes;

  /// Los libros que cubre lo comprado, con o sin beca.
  final int? librosDeLaCompra;

  /// El tipo que alcanzó, aunque después se lo cambien o quiten («Logro beca»); `null` = ninguno.
  final TipoDeBeca? tipoAlcanzado;

  @override
  List<Object?> get props => [
    tipo,
    metaMontoCentavos,
    compraCentavos,
    librosFaltantes,
    librosDeLaCompra,
    tipoAlcanzado,
  ];
}

/// La beca de una inscripción vigente.
final class BecaDeCampania extends Equatable {
  const BecaDeCampania({required this.campaniaId, required this.campania, required this.situacion});

  final String campaniaId;

  /// El nombre de la campaña.
  final String campania;

  final SituacionDeBeca situacion;

  @override
  List<Object?> get props => [campaniaId, campania, situacion];
}

/// La beca del colportor en cada campaña en la que está inscripto, la más nueva primero.
final class BecasDelColportor extends Equatable {
  const BecasDelColportor({required this.campanias, this.bajadoEn, this.valorDelComboCentavos});

  final List<BecaDeCampania> campanias;

  /// Cuándo terminó la última bajada (UTC), para «Al día hasta…» (33E·07); `null` = nunca.
  final DateTime? bajadoEn;

  /// El valor del combo a precio de compra (`parametro_global.valor_combo_beca`), en centavos, con el
  /// que se cuentan los libros; `null` = todavía no bajó.
  final int? valorDelComboCentavos;

  @override
  List<Object?> get props => [campanias, bajadoEn, valorDelComboCentavos];
}
