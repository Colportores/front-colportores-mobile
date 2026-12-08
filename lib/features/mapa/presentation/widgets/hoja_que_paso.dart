import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../textos_registrar_visita.dart';
import 'piezas_alta.dart';

/// Lo que se puede elegir en «Registrar visita: ¿qué pasó?» (vista 39, C·06).
enum OpcionQuePaso {
  /// Un toque: guarda la visita y la casa queda gris.
  noContesto,

  /// Un toque: guarda la visita y la casa queda roja.
  rechazo,

  /// Sigue a «¿Con quién?» y a la agenda (#408).
  programarEntrevista,

  /// Sigue a «¿Con quién?» y a la entrevista en curso (#450).
  entrevistaDada,

  /// Sigue al cobro (C·08, #440). Solo se ofrece si alguien de la casa debe.
  cobranza,

  /// Sigue a la venta (vista 27) de la persona de la última entrevista dada (decisión de Cristian,
  /// 04/11, «Vender desde el mapa»). Solo se ofrece si en la casa ya hubo una entrevista dada.
  vender,
}

/// Lo que pasó al elegir una opción: la hoja se cierra, queda abierta sin decir nada (la colportora
/// volvió atrás de un paso siguiente) o queda abierta con un aviso.
sealed class SalidaDeOpcion {
  const SalidaDeOpcion();
}

/// La opción se resolvió: la hoja se cierra.
final class OpcionResuelta extends SalidaDeOpcion {
  const OpcionResuelta();
}

/// La colportora volvió atrás desde el paso siguiente: la hoja sigue abierta, sin avisos.
final class OpcionCancelada extends SalidaDeOpcion {
  const OpcionCancelada();
}

/// Un botón del aviso de falla: lleva a donde se arregla lo que el aviso dice (por ejemplo, a la
/// entrevista en curso de otra casa). Corre como una opción más: mientras corre, la hoja no admite otro
/// toque, y lo que devuelve se resuelve igual que lo de [mostrarHojaQuePaso.alElegir].
typedef AccionDeFalla = ({String etiqueta, Future<SalidaDeOpcion> Function() alTocar});

/// No se pudo: la hoja sigue abierta con [texto] (qué pasó y qué hacer) y se puede volver a elegir.
/// Con [accion], el aviso lleva además su botón.
final class OpcionFallida extends SalidaDeOpcion {
  const OpcionFallida(this.texto, {this.accion});

  final String texto;
  final AccionDeFalla? accion;
}

/// Quién debe y cuánto, para la ayuda de «Cobranza».
typedef CobroOfrecido = ({String persona, int saldoCentavos});

/// A quién se le vende, para la ayuda de «Vender»: la persona de la última entrevista dada, o `null` si
/// la casa tiene más de una persona entrevistada (se pregunta a quién al tocar).
typedef VentaOfrecida = ({String? persona});

/// Las claves de la hoja (para los tests y la QA).
abstract final class ClavesQuePaso {
  static const hoja = Key('que_paso_hoja');
  static const falla = Key('que_paso_falla');
  static const accionDeLaFalla = Key('que_paso_falla_accion');
  static const guardando = Key('que_paso_guardando');
  static Key opcion(OpcionQuePaso o) => Key('que_paso_${o.name}');
  static const cancelar = Key('que_paso_cancelar');
}

class _Fila {
  const _Fila({
    required this.opcion,
    required this.titulo,
    required this.ayuda,
    required this.glifo,
    required this.fondo,
    this.tinta,
    this.redondo = true,
  });

  final OpcionQuePaso opcion;
  final String titulo;
  final String ayuda;
  final String glifo;
  final Color fondo;

  /// El color del glifo; `null`: el que va sobre un relleno (`sobreNavy`).
  final Color? tinta;

  /// Los cuatro primeros glifos son círculos; el de «Cobranza», un cuadrado de borde 6.
  final bool redondo;
}

/// Abre «¿Qué pasó?» y devuelve `true` si algo se resolvió (se guardó, o siguió a otro flujo) y la
/// hoja se cerró por eso; `false` si se cerró con «Cancelar», el atrás o tocando afuera.
///
/// [ofrecidas] son las opciones que tienen a dónde llevar: las que no (todavía) no se dibujan (HU-UBI-003:
/// «los botones no se muestran mientras no tengan a dónde llevar»). [cobro] solo hace falta con
/// [OpcionQuePaso.cobranza]. [alElegir] hace lo que corresponde a la opción y dice cómo salió; mientras
/// corre, la hoja no admite otro toque ni se cierra.
Future<bool> mostrarHojaQuePaso(
  BuildContext context, {
  required String direccion,
  required Set<OpcionQuePaso> ofrecidas,
  required Future<SalidaDeOpcion> Function(OpcionQuePaso opcion) alElegir,
  CobroOfrecido? cobro,
  VentaOfrecida? venta,
  String titulo = TextosRegistrarVisita.titulo,
}) async {
  final resultado = await mostrarHojaInferior<bool>(
    context: context,
    isScrollControlled: true,
    // Sin arrastrar para cerrar: el arrastre no pasa por el `PopScope` y mientras se guarda la hoja no
    // se cierra. Las salidas son «Cancelar», el atrás y el toque afuera.
    enableDrag: false,
    backgroundColor: context.colores.tarjeta,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => HojaQuePaso(
      titulo: titulo,
      direccion: direccion,
      ofrecidas: ofrecidas,
      cobro: cobro,
      venta: venta,
      alElegir: alElegir,
    ),
  );
  return resultado ?? false;
}

/// «Registrar visita: ¿qué pasó?» (vista 39, C·06). Ver [mostrarHojaQuePaso].
///
/// Cada opción es un renglón de 56 de alto como mínimo, con su glifo de color, su ayuda y un «›». Mientras
/// una opción corre se ve «Guardando…» en su renglón y todos los demás quedan apagados; si falla, el
/// aviso rojo dice qué pasó y la hoja vuelve a admitir un toque.
class HojaQuePaso extends StatefulWidget {
  const HojaQuePaso({
    super.key,
    required this.direccion,
    required this.ofrecidas,
    required this.alElegir,
    this.cobro,
    this.venta,
    this.titulo = TextosRegistrarVisita.titulo,
  });

  /// «¿Qué pasó?» (C·06) o, en un depto, «¿Qué pasó en el 2A?» (N·07).
  final String titulo;
  final String direccion;
  final Set<OpcionQuePaso> ofrecidas;
  final CobroOfrecido? cobro;
  final VentaOfrecida? venta;
  final Future<SalidaDeOpcion> Function(OpcionQuePaso opcion) alElegir;

  @override
  State<HojaQuePaso> createState() => _HojaQuePasoState();
}

class _HojaQuePasoState extends State<HojaQuePaso> {
  /// La opción que corre. Es un campo y no solo estado de la UI: la guarda tiene que cortar el segundo
  /// toque aunque llegue antes de que se vuelva a dibujar.
  OpcionQuePaso? _corriendo;

  /// Ya se está cerrando: ningún otro toque cierra otra vez.
  var _cerrando = false;

  /// Corre el botón de un aviso de falla (no es ninguna de las opciones): tampoco admite otro toque.
  var _ocupadaPorAccion = false;

  String? _falla;
  AccionDeFalla? _accionDeLaFalla;

  /// Donde vive el aviso de falla: para llevar la hoja hasta él (con texto grande la persona ya
  /// bajó hasta el renglón que tocó).
  final _lugarDeLaFalla = GlobalKey();

  Future<void> _elegir(OpcionQuePaso opcion) => _correr(opcion, () => widget.alElegir(opcion));

  /// El botón del aviso de falla: corre como una opción más (un solo toque a la vez).
  Future<void> _tocarAccion(AccionDeFalla accion) => _correr(null, accion.alTocar);

  /// Corre [hacer] con la hoja ocupada (el renglón [opcion], si es una opción) y resuelve cómo salió.
  /// Pase lo que pase —incluso si [hacer] lanza— la hoja vuelve a admitir un toque.
  Future<void> _correr(OpcionQuePaso? opcion, Future<SalidaDeOpcion> Function() hacer) async {
    if (_corriendo != null || _cerrando || _ocupadaPorAccion) return;
    _corriendo = opcion;
    _ocupadaPorAccion = opcion == null;
    setState(() {
      _falla = null;
      _accionDeLaFalla = null;
    });
    SalidaDeOpcion salida;
    try {
      salida = await hacer();
    } on Object {
      // Nada del error al mensaje: puede traer datos de la casa (convenciones §7.5).
      salida = const OpcionFallida(TextosRegistrarVisita.noPudimosGuardar);
    }
    if (!mounted) return;
    switch (salida) {
      case OpcionResuelta():
        _cerrando = true;
        Navigator.of(context).pop(true);
      case OpcionCancelada():
        setState(() {
          _corriendo = null;
          _ocupadaPorAccion = false;
        });
      case OpcionFallida(:final texto, :final accion):
        setState(() {
          _corriendo = null;
          _ocupadaPorAccion = false;
          _falla = texto;
          _accionDeLaFalla = accion;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final lugar = _lugarDeLaFalla.currentContext;
          if (!mounted || lugar == null) return;
          unawaited(
            Scrollable.ensureVisible(
              lugar,
              duration: const Duration(milliseconds: 150),
              alignment: 0.05,
            ),
          );
        });
    }
  }

  void _cancelar() {
    if (_corriendo != null || _ocupadaPorAccion || _cerrando) return;
    _cerrando = true;
    Navigator.of(context).pop(false);
  }

  List<_Fila> _filas() {
    final cobro = widget.cobro;
    final venta = widget.venta;
    return [
      if (widget.ofrecidas.contains(OpcionQuePaso.noContesto))
        _Fila(
          opcion: OpcionQuePaso.noContesto,
          titulo: TextosRegistrarVisita.noContesto,
          ayuda: TextosRegistrarVisita.ayudaGuardaYVuelve,
          glifo: '–',
          fondo: context.colores.grisEstado,
        ),
      if (widget.ofrecidas.contains(OpcionQuePaso.rechazo))
        _Fila(
          opcion: OpcionQuePaso.rechazo,
          titulo: TextosRegistrarVisita.rechazo,
          ayuda: TextosRegistrarVisita.ayudaGuardaYVuelve,
          glifo: '✕',
          fondo: context.colores.error,
        ),
      if (widget.ofrecidas.contains(OpcionQuePaso.programarEntrevista))
        _Fila(
          opcion: OpcionQuePaso.programarEntrevista,
          titulo: TextosRegistrarVisita.programarEntrevista,
          ayuda: TextosRegistrarVisita.ayudaProgramar,
          glifo: '◷',
          fondo: context.colores.ambarMarca,
          tinta: context.colores.glifoSobreAmbar,
        ),
      if (widget.ofrecidas.contains(OpcionQuePaso.entrevistaDada))
        _Fila(
          opcion: OpcionQuePaso.entrevistaDada,
          titulo: TextosRegistrarVisita.entrevistaDada,
          ayuda: TextosRegistrarVisita.ayudaEntrevistaDada,
          glifo: '✓',
          fondo: context.colores.exito,
        ),
      if (widget.ofrecidas.contains(OpcionQuePaso.cobranza) && cobro != null)
        _Fila(
          opcion: OpcionQuePaso.cobranza,
          titulo: TextosRegistrarVisita.cobranza,
          ayuda: TextosRegistrarVisita.ayudaCobranza(cobro.persona, cobro.saldoCentavos),
          glifo: r'$',
          fondo: context.colores.azul,
          redondo: false,
        ),
      if (widget.ofrecidas.contains(OpcionQuePaso.vender) && venta != null)
        _Fila(
          opcion: OpcionQuePaso.vender,
          titulo: TextosRegistrarVisita.vender,
          ayuda: venta.persona == null
              ? TextosRegistrarVisita.ayudaVenderVarias
              : TextosRegistrarVisita.ayudaVender(venta.persona!),
          glifo: '+',
          fondo: context.colores.azul,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ocupada = _corriendo != null || _ocupadaPorAccion;
    final accion = _accionDeLaFalla;
    return PopScope(
      // Mientras corre una opción no se sale: el resultado se perdería.
      canPop: !ocupada,
      child: SingleChildScrollView(
        key: ClavesQuePaso.hoja,
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Asa(),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(widget.titulo, style: theme.textTheme.headlineSmall),
            ),
            const SizedBox(height: 6),
            Text(
              widget.direccion,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.colores.tinta,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            // Arriba de los renglones: con texto grande lo de abajo queda fuera de la vista y la
            // persona no se enteraría de que falló.
            if (_falla != null) ...[
              KeyedSubtree(
                key: _lugarDeLaFalla,
                child: AvisoAlta(
                  key: ClavesQuePaso.falla,
                  color: context.colores.error,
                  glyph: '!',
                  texto: _falla!,
                  acciones: accion == null
                      ? null
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: EnlaceAlta(
                            key: ClavesQuePaso.accionDeLaFalla,
                            texto: accion.etiqueta,
                            alPresionar: ocupada ? null : () => unawaited(_tocarAccion(accion)),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            for (final fila in _filas()) ...[
              _Renglon(
                fila: fila,
                corriendo: _corriendo == fila.opcion,
                apagado: ocupada,
                alTocar: () => unawaited(_elegir(fila.opcion)),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton(
              key: ClavesQuePaso.cancelar,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: context.colores.tinta,
                side: BorderSide(color: context.colores.bordeInput, width: 1.5),
              ),
              onPressed: ocupada ? null : _cancelar,
              child: const Text(TextosRegistrarVisita.cancelar, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

class _Asa extends StatelessWidget {
  const _Asa();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: context.colores.bordeInput,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
  );
}

/// Un renglón: el glifo de color, el título con su ayuda y el «›».
class _Renglon extends StatelessWidget {
  const _Renglon({
    required this.fila,
    required this.corriendo,
    required this.apagado,
    required this.alTocar,
  });

  final _Fila fila;
  final bool corriendo;
  final bool apagado;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ayuda = corriendo ? TextosRegistrarVisita.guardando : fila.ayuda;
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: !apagado,
      label: TextosRegistrarVisita.renglonParaLector(fila.titulo, ayuda),
      onTap: apagado ? null : alTocar,
      child: Opacity(
        opacity: apagado && !corriendo ? 0.55 : 1,
        child: Material(
          key: ClavesQuePaso.opcion(fila.opcion),
          color: context.colores.tarjeta,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: context.colores.borde),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onTap: apagado ? null : alTocar,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: fila.fondo,
                        shape: fila.redondo ? BoxShape.circle : BoxShape.rectangle,
                        borderRadius: fila.redondo ? null : BorderRadius.circular(6),
                      ),
                      child: Text(
                        fila.glifo,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: fila.tinta ?? context.colores.sobreNavy,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fila.titulo,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: context.colores.texto,
                            ),
                          ),
                          Text(
                            ayuda,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.colores.tinta,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (corriendo)
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          key: ClavesQuePaso.guardando,
                          strokeWidth: 2.5,
                        ),
                      )
                    else
                      ExcludeSemantics(
                        child: Text(
                          '›',
                          style: TextStyle(fontSize: 22, color: context.colores.gris),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
