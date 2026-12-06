import 'package:flutter/material.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../domain/entities/resumen_de_cuenta.dart';
import '../textos_cuenta.dart';

/// Los colores de Mi Cuenta (vista 33A) que el tema no cubre.
abstract final class ColoresCuenta {
  static const navy = Color(0xFF002856);
  static const azul = Color(0xFF13407A);
  static const azulFondo = Color(0xFFE6EEF8);
  static const ambarFondo = Color(0xFFFBF1DA);
  static const ambarTinta = Color(0xFF6E5212);
  static const verde = Color(0xFF1F6E3A);
  static const verdeFondo = Color(0xFFDDE8D3);
  static const rojo = Color(0xFFA8312A);
  static const tinta = Color(0xFF0E1A2B);
  static const gris = Color(0xFF5B6B82);
  static const grisFondo = Color(0xFFF3F1EA);
  static const borde = Color(0xFFE3E7EE);
  static const esqueleto = Color(0xFFEDEBE4);
}

/// El encabezado de la pestaña: «CUENTA» y «Mi Cuenta».
class CabeceraCuenta extends StatelessWidget {
  const CabeceraCuenta({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              TextosCuenta.eyebrow,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                letterSpacing: 2,
                color: context.colores.navy,
              ),
            ),
          ),
          Semantics(
            header: true,
            child: const Text(
              TextosCuenta.titulo,
              style: TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 26,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Qué cifra es: su rótulo, su glifo y sus colores (33A·01).
enum TipoDeCifra {
  depositado(rotulo: TextosCuenta.depositado, hablado: 'Depositado', glifo: '⇣'),
  enMano(rotulo: TextosCuenta.enMano, hablado: 'En mano', glifo: r'$'),
  porCobrar(rotulo: TextosCuenta.porCobrar, hablado: 'Por cobrar', glifo: '◷');

  const TipoDeCifra({required this.rotulo, required this.hablado, required this.glifo});

  final String rotulo;

  /// Cómo lo lee el lector de pantalla.
  final String hablado;
  final String glifo;

  /// El fondo suave de su glifo, del tema en uso.
  Color fondo(ColoresColportaje c) => switch (this) {
    TipoDeCifra.depositado => c.exitoFondo,
    TipoDeCifra.enMano => c.ambarFondo,
    TipoDeCifra.porCobrar => c.azulFondo,
  };

  /// El color de su glifo, del tema en uso.
  Color tinta(ColoresColportaje c) => switch (this) {
    TipoDeCifra.depositado => c.exito,
    TipoDeCifra.enMano => c.ambar,
    TipoDeCifra.porCobrar => c.azul,
  };

  /// «En mano» que creció cierra con «depositalo pronto» (33A·01).
  bool get aconsejaDepositar => this == TipoDeCifra.enMano;

  /// El color de la línea de abajo: verde si lo que se movió es buena noticia (más depositado, menos
  /// por cobrar o menos efectivo encima), ámbar si hay más efectivo para depositar, gris si no hay qué
  /// comparar, no se movió o fue para el lado que el canvas no dibuja (subió lo que falta cobrar,
  /// bajó lo depositado).
  Color colorDeLaVariacion(ColoresColportaje c, int? variacionCentavos) {
    if (variacionCentavos == null || variacionCentavos == 0) return c.gris;
    return switch (this) {
      TipoDeCifra.depositado => variacionCentavos > 0 ? c.exito : c.gris,
      TipoDeCifra.enMano => variacionCentavos < 0 ? c.exito : c.ambar,
      TipoDeCifra.porCobrar => variacionCentavos < 0 ? c.exito : c.gris,
    };
  }
}

/// Una cifra de Mi Cuenta: su glifo, el rótulo, el total y cuánto cambió contra la semana pasada.
///
/// Con la cifra en cero no hay colores de cuenta: el glifo va gris (33A·04, 33C·03). El lector de
/// pantalla la lee de una vez («En mano, $ 2.400. Subió $ 1.800 contra la semana pasada.») y como botón:
/// tocarla abre su detalle en «Mi plata» (HU-CTA-003, 33C).
class TarjetaDeCifra extends StatelessWidget {
  const TarjetaDeCifra({super.key, required this.tipo, required this.cifra, this.alAbrir});

  final TipoDeCifra tipo;
  final CifraDeCuenta cifra;

  /// Abre el detalle de la cifra; `null` deja la tarjeta sin toque (ni «›»).
  final VoidCallback? alAbrir;

  @override
  Widget build(BuildContext context) {
    final sinNada = cifra.totalCentavos == 0;
    final monto = FormatoCuenta.monto(cifra.totalCentavos);
    final linea = FormatoCuenta.lineaDeVariacion(cifra, aconsejaDepositar: tipo.aconsejaDepositar);
    final hablada = FormatoCuenta.variacionHablada(
      cifra,
      aconsejaDepositar: tipo.aconsejaDepositar,
    );
    final contenido = Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sinNada ? context.colores.rellenoSuave : tipo.fondo(context.colores),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              tipo.glifo,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: sinNada ? context.colores.gris : tipo.tinta(context.colores),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tipo.rotulo,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    letterSpacing: 1.4,
                    color: context.colores.gris,
                  ),
                ),
                Text(
                  monto,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: context.colores.texto,
                  ),
                ),
                Text(
                  linea,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    color: tipo.colorDeLaVariacion(context.colores, cifra.variacionCentavos),
                  ),
                ),
              ],
            ),
          ),
          if (alAbrir != null) ...[
            const SizedBox(width: 8),
            Text(
              '›',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: 22, color: context.colores.gris),
            ),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: alAbrir != null,
      onTap: alAbrir,
      label: '${tipo.hablado}, $monto. $hablada.',
      child: Material(
        color: context.colores.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.colores.borde),
        ),
        clipBehavior: Clip.antiAlias,
        child: alAbrir == null ? contenido : InkWell(onTap: alAbrir, child: contenido),
      ),
    );
  }
}

/// El aviso de sin conexión (33A·02): lo depositado viene del servidor y puede estar viejo, así que dice
/// de cuándo es; en mano y por cobrar salen del teléfono y están al día. Aspecto neutro (borde gris y
/// «✕»), el mismo de los otros avisos de sin conexión.
class AvisoSinConexionCuenta extends StatelessWidget {
  const AvisoSinConexionCuenta({super.key, required this.texto, this.alReintentar});

  final String texto;

  /// Si viene, el aviso lleva «Reintentar» (33B cuando todavía no bajó nada: no es un error, pero se
  /// puede volver a pedir).
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    // Región viva: «Sin conexión…» se anuncia al lector cuando aparece, como el error de 33A·05 (QA #596).
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        decoration: BoxDecoration(
          color: context.colores.tarjeta,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colores.gris, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: context.colores.gris, shape: BoxShape.circle),
                child: Text(
                  '✕',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: context.colores.sobreNavy,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    texto,
                    key: const Key('cuenta_aviso_sin_conexion'),
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 13.5, height: 1.45),
                  ),
                  if (alReintentar != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('cuenta_reintentar'),
                        onPressed: alReintentar,
                        style: TextButton.styleFrom(
                          foregroundColor: context.colores.azul,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text(TextosCuenta.reintentar),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La carga (33A·03): un bloque gris por cada tarjeta.
class EsqueletoCuenta extends StatelessWidget {
  const EsqueletoCuenta({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bloque() => Container(
      height: 74,
      decoration: BoxDecoration(
        color: context.colores.esqueleto,
        borderRadius: BorderRadius.circular(14),
      ),
    );
    return Semantics(
      liveRegion: true,
      label: TextosCuenta.cargando,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // La tarjeta de la deuda (33A·01) va primero, como en la pantalla: son 4 bloques.
              KeyedSubtree(key: const Key('cuenta_esqueleto_deuda'), child: bloque()),
              const SizedBox(height: 8),
              for (final tipo in TipoDeCifra.values) ...[
                KeyedSubtree(key: Key('cuenta_esqueleto_${tipo.name}'), child: bloque()),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// El error (33A·05): «No pudimos calcular tu cuenta.» y «Reintentar». [texto] lo cambia para otra
/// pantalla de Mi Cuenta con el mismo aviso (33B·03: «No pudimos traer tus pedidos.»).
class BannerErrorCuenta extends StatelessWidget {
  const BannerErrorCuenta({
    super.key,
    required this.alReintentar,
    this.texto = TextosCuenta.errorCalculo,
    this.margen = const EdgeInsets.fromLTRB(20, 4, 20, 0),
  });

  final VoidCallback alReintentar;
  final String texto;

  /// El espacio de afuera; sin él cuando ya está dentro de una columna con su propio margen.
  final EdgeInsetsGeometry margen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margen,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          decoration: BoxDecoration(
            color: context.colores.tarjeta,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colores.error, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context.colores.error,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '!',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: context.colores.sobreError,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      texto,
                      key: const Key('cuenta_error_texto'),
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13.5, height: 1.45),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('cuenta_reintentar'),
                  onPressed: alReintentar,
                  style: TextButton.styleFrom(
                    foregroundColor: context.colores.azul,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text(TextosCuenta.reintentar),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un atajo de «ACCIONES» (33A·01). Con [apagadaPorque] la pastilla queda apagada y debajo se dice
/// por qué: no se ofrece algo que no se puede hacer.
final class AccionDeCuenta {
  const AccionDeCuenta({
    required this.texto,
    required this.clave,
    required this.alTocar,
    this.apagadaPorque,
  });

  final String texto;
  final Key clave;
  final VoidCallback alTocar;
  final String? apagadaPorque;
}

/// «ACCIONES» de 33A·01: los atajos de la plata, como pastillas de 48 dp de alto que se acomodan en
/// varias líneas con el texto grande.
class AccionesDeCuenta extends StatelessWidget {
  const AccionesDeCuenta({super.key, required this.acciones});

  /// Cada acción con su texto, su clave, qué hace y, si está apagada, por qué.
  final List<AccionDeCuenta> acciones;

  @override
  Widget build(BuildContext context) {
    // Dos acciones apagadas por lo mismo («Cargar ticket» y «Registrar depósito» sin efectivo) lo dicen
    // una sola vez.
    final motivos = <({Key clave, String motivo})>[];
    for (final a in acciones) {
      final motivo = a.apagadaPorque;
      if (motivo != null && !motivos.any((m) => m.motivo == motivo)) {
        motivos.add((clave: a.clave, motivo: motivo));
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              TextosCuenta.acciones,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10.5,
                letterSpacing: 1.6,
                color: context.colores.gris,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in acciones)
                OutlinedButton(
                  key: a.clave,
                  onPressed: a.apagadaPorque == null ? a.alTocar : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: context.colores.azul,
                    // Apagada: gris legible (el motivo se lee debajo), no el 38 % de Material.
                    disabledForegroundColor: context.colores.gris,
                    backgroundColor: context.colores.tarjeta,
                    disabledBackgroundColor: context.colores.rellenoSuave,
                    side: BorderSide(color: context.colores.borde, width: 1.5),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: Text(
                    a.texto,
                    style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          for (final m in motivos)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                m.motivo,
                key: ValueKey(('motivo', m.clave)),
                style: TextStyle(fontSize: 13, height: 1.35, color: context.colores.gris),
              ),
            ),
        ],
      ),
    );
  }
}

/// Una fila de enlace de 33A·01 («Mis tickets · 1 por validar ›»): el rótulo a la izquierda, lo que
/// hay (si hay algo) y «›» a la derecha, y toda la fila se toca. Crece con el texto: con letra grande
/// el valor baja a otra línea en vez de cortarse.
class FilaDeEnlaceDeCuenta extends StatelessWidget {
  const FilaDeEnlaceDeCuenta({super.key, required this.texto, required this.alTocar, this.valor});

  final String texto;

  /// «1 por validar»; sin él, solo «›».
  final String? valor;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      onTap: alTocar,
      label: valor == null ? texto : '$texto, $valor',
      child: Material(
        color: context.colores.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.colores.borde),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    texto,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.colores.texto,
                    ),
                  ),
                ),
                if (valor != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      valor!,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        color: context.colores.gris,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Text(
                  '›',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 22, color: context.colores.gris),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
