import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../mapa/domain/entities/estado_ubicacion_alternativa.dart';
import '../../../mapa/domain/entities/ubicacion.dart';
import '../../../mapa/presentation/formato_ubicaciones.dart';
import '../../../mapa/presentation/widgets/piezas_alta.dart';
import '../../../mapa/presentation/widgets/piezas_lista_ubicaciones.dart' show textoGrande;
import '../../../mapa/presentation/widgets/piezas_ubicacion_alternativa.dart';
import '../../domain/entities/destino_de_cobranza.dart';
import '../textos_cobranza_alternativa.dart';

/// Dónde se cobra una cobranza: en la ubicación alternativa de la persona (HU-UBI-013) o en su casa.
enum LugarDeCobranza { alternativa, casa }

/// Las claves de la tarjeta «DÓNDE» y de su hoja, para los tests.
abstract final class ClavesDondeCobrar {
  static const tarjeta = Key('donde_cobrar_tarjeta');
  static const cambiar = Key('donde_cobrar_cambiar');
  static const cargando = Key('donde_cobrar_cargando');
  static const error = Key('donde_cobrar_error');
  static const reintentar = Key('donde_cobrar_reintentar');
  static const avisoDeBaja = Key('donde_cobrar_aviso_de_baja');
  static const hoja = Key('donde_cobrar_hoja');
  static const hojaListo = Key('donde_cobrar_hoja_listo');
  static const opcionAlternativa = Key('donde_cobrar_opcion_alternativa');
  static const opcionCasa = Key('donde_cobrar_opcion_casa');
}

/// Lo que se sabe de dónde cobrar cuando se agenda una cobranza (HU-VIS-006): lo leído de la persona y
/// lo que ella eligió en la hoja «¿Dónde le cobrás?». Sin elección se propone la alternativa si está
/// vigente; si no, la casa.
final class DondeCobrar {
  const DondeCobrar({required this.estado, this.eleccion});

  final AsyncValue<EstadoUbicacionAlternativa> estado;

  /// Lo que la persona eligió con «Cambiar»; `null` si no tocó nada.
  final LugarDeCobranza? eleccion;

  /// Lo leído de la persona; `null` mientras se lee o si la lectura falló.
  EstadoUbicacionAlternativa? get leido => estado.hasError ? null : estado.value;

  bool get cargando => !estado.hasError && leido == null;
  bool get fallo => estado.hasError;

  /// La alternativa vigente (activa y en el teléfono), la única que se puede proponer.
  Ubicacion? get alternativa => leido?.sugerida;

  /// Hay una alternativa guardada que no sirve (dada de baja o ausente): se avisa y se propone la casa.
  bool get advierteQueNoSirve => leido?.requiereActualizar ?? false;

  /// Dónde se cobra: la elección de la persona o, sin ella, la alternativa si la hay.
  LugarDeCobranza get lugar =>
      alternativa == null ? LugarDeCobranza.casa : (eleccion ?? LugarDeCobranza.alternativa);

  /// Qué guardar en `agenda.ubicacion_alt_id`: el id de la alternativa si se cobra ahí; `null`, donde
  /// está el espacio.
  String? get ubicacionAltId => lugar == LugarDeCobranza.alternativa ? alternativa?.id : null;

  /// La dirección que lleva el recordatorio cuando se cobra en la alternativa (HU-NOT-002); vacía si se
  /// cobra en la casa (esa la conoce quien agenda).
  String get direccionDelAviso {
    final estadoLeido = leido;
    if (ubicacionAltId == null || estadoLeido == null) return '';
    return DestinoDeCobranza.de(estadoLeido).direccionDelAviso;
  }

  /// Hay algo que decidir entre las dos: sin alternativa vigente no hay «Cambiar».
  bool get sePuedeCambiar => alternativa != null;
}

/// La tarjeta «DÓNDE» de agendar una cobranza (vista 22, grupo B; 23C·02 al pasar a cobranza):
///
/// - **Con alternativa vigente** (22B·01): «DÓNDE · SUGERIDA», la alternativa y «Cambiar», que abre la
///   hoja (22B·02); ya elegida a mano se llama «DÓNDE».
/// - **Sin alternativa** (22B·03): «DÓNDE · Su casa», sin «Cambiar».
/// - **Alternativa dada de baja o ausente** (22B·04): el aviso ámbar y la casa.
/// - **Leyendo**: una tarjeta con «Buscando dónde se le cobra…». **Si falla** la lectura, el aviso rojo
///   con «Reintentar».
class SeccionDondeCobrar extends StatelessWidget {
  const SeccionDondeCobrar({
    super.key,
    required this.donde,
    required this.casa,
    required this.alElegir,
    required this.alReintentar,
    this.bloqueado = false,
  });

  final DondeCobrar donde;

  /// «Mataojo 2044 · Depto 3B»: dónde vive la persona.
  final String casa;

  /// La persona eligió dónde cobrar con «Cambiar».
  final ValueChanged<LugarDeCobranza> alElegir;

  /// «Reintentar» tras una lectura que falló.
  final VoidCallback alReintentar;

  /// Hay un guardado en curso: «Cambiar» no se toca.
  final bool bloqueado;

  Future<void> _cambiar(BuildContext context, Ubicacion alternativa) async {
    final elegida = await mostrarHojaDondeCobrar(
      context,
      alternativa: alternativa,
      casa: casa,
      actual: donde.lugar,
    );
    if (elegida != null) alElegir(elegida);
  }

  @override
  Widget build(BuildContext context) {
    if (donde.fallo) {
      return KeyedSubtree(
        key: ClavesDondeCobrar.error,
        child: AvisoAlta(
          color: context.colores.error,
          glyph: '!',
          texto: TextosCobranzaAlternativa.noPudimosLeer,
          acciones: Align(
            alignment: Alignment.centerLeft,
            child: EnlaceAlta(
              key: ClavesDondeCobrar.reintentar,
              texto: TextosCobranzaAlternativa.reintentar,
              alPresionar: bloqueado ? null : alReintentar,
            ),
          ),
        ),
      );
    }
    if (donde.cargando) {
      return const TarjetaAlternativa(
        key: ClavesDondeCobrar.cargando,
        glifo: '⌂',
        rotulo: TextosCobranzaAlternativa.rotuloDonde,
        titulo: TextosCobranzaAlternativa.buscando,
        derecha: ExcludeSemantics(
          child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      );
    }
    final alternativa = donde.alternativa;
    final enLaAlternativa = alternativa != null && donde.lugar == LugarDeCobranza.alternativa;
    final String rotulo;
    final String titulo;
    final String detalle;
    if (enLaAlternativa) {
      rotulo = donde.eleccion == null
          ? TextosCobranzaAlternativa.rotuloSugerida
          : TextosCobranzaAlternativa.rotuloDonde;
      titulo = FormatoUbicaciones.titulo(alternativa);
      detalle = _detalleDeLaAlternativa(alternativa);
    } else {
      rotulo = TextosCobranzaAlternativa.rotuloDonde;
      titulo = TextosCobranzaAlternativa.suCasa;
      detalle = casa;
    }
    final aviso = _avisoDeBaja(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ?aviso,
        if (aviso != null) const SizedBox(height: 10),
        TarjetaAlternativa(
          key: ClavesDondeCobrar.tarjeta,
          glifo: enLaAlternativa ? r'$' : '⌂',
          destacada: enLaAlternativa,
          rotulo: rotulo,
          titulo: titulo,
          detalle: detalle,
          etiquetaSemantica: TextosCobranzaAlternativa.semanticaTarjeta(rotulo, titulo, detalle),
          derecha: alternativa == null
              ? null
              : AccionDeTarjeta(
                  key: ClavesDondeCobrar.cambiar,
                  texto: TextosCobranzaAlternativa.cambiar,
                  alTocar: bloqueado ? null : () => _cambiar(context, alternativa),
                  etiquetaSemantica: TextosCobranzaAlternativa.semanticaCambiar(titulo),
                ),
        ),
      ],
    );
  }

  /// 22B·04: la alternativa guardada no se puede usar y se propone la casa.
  Widget? _avisoDeBaja(BuildContext context) {
    final leido = donde.leido;
    if (leido == null || !leido.requiereActualizar) return null;
    final String texto;
    if (leido is UbicacionAlternativaDeBaja) {
      final baja = leido.ubicacion;
      texto = TextosCobranzaAlternativa.bajaProponemosLaCasa(
        baja == null ? TextosCobranzaAlternativa.bajaSinNombre : FormatoUbicaciones.titulo(baja),
      );
    } else {
      texto = TextosCobranzaAlternativa.faltanteProponemosLaCasa;
    }
    return KeyedSubtree(
      key: ClavesDondeCobrar.avisoDeBaja,
      child: AvisoAlta(
        color: context.colores.ambarBorde,
        colorInsignia: context.colores.ambarTexto,
        glyph: '!',
        texto: texto,
      ),
    );
  }
}

String _detalleDeLaAlternativa(Ubicacion u) {
  final conNombre = u.nombre?.trim().isNotEmpty ?? false;
  return TextosCobranzaAlternativa.suUbicacionAlternativa(
    FormatoUbicaciones.direccion(u),
    conNombre: conNombre,
  );
}

const _formaHoja = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
);

/// Abre «¿Dónde le cobrás?» (22B·02): la alternativa y la casa. Devuelve lo que se eligió al tocar
/// «Listo», o `null` si se la cerró sin confirmar (no cambia nada).
Future<LugarDeCobranza?> mostrarHojaDondeCobrar(
  BuildContext context, {
  required Ubicacion alternativa,
  required String casa,
  required LugarDeCobranza actual,
}) => mostrarHojaInferior<LugarDeCobranza>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.colores.tarjeta,
  shape: _formaHoja,
  builder: (_) => HojaDondeCobrar(alternativa: alternativa, casa: casa, actual: actual),
);

class HojaDondeCobrar extends StatefulWidget {
  const HojaDondeCobrar({
    super.key,
    required this.alternativa,
    required this.casa,
    required this.actual,
  });

  final Ubicacion alternativa;
  final String casa;
  final LugarDeCobranza actual;

  @override
  State<HojaDondeCobrar> createState() => _HojaDondeCobrarState();
}

class _HojaDondeCobrarState extends State<HojaDondeCobrar> {
  late LugarDeCobranza _elegida = widget.actual;

  @override
  Widget build(BuildContext context) {
    final alternativa = widget.alternativa;
    return SafeArea(
      key: ClavesDondeCobrar.hoja,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ExcludeSemantics(
                child: Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: context.colores.placeholder,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        TextosCobranzaAlternativa.hojaTitulo,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Opcion(
                      key: ClavesDondeCobrar.opcionAlternativa,
                      glifo: r'$',
                      destacada: true,
                      titulo: FormatoUbicaciones.titulo(alternativa),
                      detalle:
                          '${FormatoUbicaciones.direccion(alternativa)} · '
                          '${TextosCobranzaAlternativa.alternativa}',
                      elegida: _elegida == LugarDeCobranza.alternativa,
                      alTocar: () => setState(() => _elegida = LugarDeCobranza.alternativa),
                    ),
                    const SizedBox(height: 10),
                    _Opcion(
                      key: ClavesDondeCobrar.opcionCasa,
                      glifo: '⌂',
                      titulo: TextosCobranzaAlternativa.suCasa,
                      detalle: widget.casa,
                      elegida: _elegida == LugarDeCobranza.casa,
                      alTocar: () => setState(() => _elegida = LugarDeCobranza.casa),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      key: ClavesDondeCobrar.hojaListo,
                      onPressed: () => Navigator.of(context).pop<LugarDeCobranza>(_elegida),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: const Text(TextosCobranzaAlternativa.listo),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Una de las dos opciones de la hoja: la tarjeta entera es un botón, con la marca de la elegida.
class _Opcion extends StatelessWidget {
  const _Opcion({
    super.key,
    required this.glifo,
    required this.titulo,
    required this.detalle,
    required this.elegida,
    required this.alTocar,
    this.destacada = false,
  });

  final String glifo;
  final String titulo;
  final String detalle;
  final bool elegida;
  final bool destacada;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final apilada = textoGrande(context);
    return Semantics(
      button: true,
      selected: elegida,
      inMutuallyExclusiveGroup: true,
      container: true,
      excludeSemantics: true,
      label: TextosCobranzaAlternativa.semanticaOpcion(titulo, detalle, elegida: elegida),
      onTap: alTocar,
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: elegida ? context.colores.azulFondo : context.colores.tarjeta,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: elegida ? context.colores.azul : context.colores.bordeInput,
              width: elegida ? 2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: apilada ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: destacada ? context.colores.azul : context.colores.borde,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  glifo,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: destacada ? context.colores.sobreNavy : context.colores.tinta,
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
                      titulo,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.colores.tinta,
                      ),
                    ),
                    Text(
                      detalle,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.colores.grisFuerte,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (elegida) ...[
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: Icon(Icons.check_circle, color: context.colores.azul, size: 22),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
