import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../../auth/domain/entities/sesion.dart';
import '../../domain/entities/jornada.dart';
import '../formato_jornada.dart';
import '../providers/acompaniamiento_providers.dart';
import '../providers/jornada_actual_notifier.dart';
import '../providers/jornada_providers.dart';
import '../textos_acompaniamiento.dart';
import '../widgets/aviso_jornada.dart';
import '../widgets/con_espera.dart';
import '../widgets/fin_de_jornada.dart';
import '../widgets/seccion_acompaniamiento.dart';
import '../widgets/tarjeta_de_tendencia.dart';
import 'resumen_jornada_page.dart';

/// «Finalizar jornada», la pantalla de antes de cerrar (vista 21, 21J·01, 21J·02 y 21J·04; HU-JOR-003,
/// decisión de Cristian del 30/11, «Como el dibujo»): inicio, fin y duración de la jornada, cómo le fue contra la
/// anterior (casas visitadas y ventas) y «¿Te acompañó alguien?», que sigue disponible hasta cerrar. Se llega
/// desde «Hoy» con «Finalizar jornada»; la flecha ‹ vuelve sin cerrar nada.
///
/// El botón cierra con los estados de la vista 21A: «Finalizando…» mientras guarda, y si falla, qué pasó y qué
/// hacer, con la jornada todavía abierta y el botón otra vez disponible. La hora de fin la elige «Hoy» (hasta
/// 30 minutos hacia atrás): acá solo se ve; si el cierre la rechaza, el aviso manda a elegir otra allá.
///
/// En la primera jornada de la campaña (21J·04) no hay con qué comparar: se ven la duración, las casas y las
/// ventas del día y la frase que explica por qué no hay tendencia. Al cerrar, esta pantalla se reemplaza por el
/// cierre (21J·03), así «Volver a Hoy» no vuelve a una jornada ya cerrada.
class FinalizarJornadaPage extends ConsumerStatefulWidget {
  const FinalizarJornadaPage({
    super.key,
    required this.sesion,
    required this.jornada,
    this.horaFin,
    this.alSoltarLaHora,
  });

  final Sesion sesion;
  final Jornada jornada;

  /// La hora de fin que eligió en «Hoy», o `null` si es «ahora».
  final DateTime? horaFin;

  /// Se llama cuando esta pantalla suelta la hora elegida (ya no valía, o la jornada se cerró), para que «Hoy»
  /// no la guarde para la próxima jornada.
  final VoidCallback? alSoltarLaHora;

  @override
  ConsumerState<FinalizarJornadaPage> createState() => _FinalizarJornadaPageState();
}

class _FinalizarJornadaPageState extends ConsumerState<FinalizarJornadaPage>
    with FinDeJornada<FinalizarJornadaPage> {
  /// Ya se está volviendo a «Hoy» porque la jornada ya estaba cerrada: se hace una sola vez.
  bool _volviendo = false;

  /// Esta pantalla cerró la jornada: lo que viene es el cierre, no hay que volver a «Hoy».
  bool _cerroAca = false;

  @override
  Sesion get sesionDelFin => widget.sesion;

  @override
  void alCerrarLaJornada() => _cerroAca = true;

  @override
  void initState() {
    super.initState();
    horaFin = widget.horaFin;
    iniciarTic();
  }

  @override
  void dispose() {
    detenerTic();
    super.dispose();
  }

  /// La hora de fin se elige en «Hoy»: si el cierre la rechaza, el aviso manda a volver con la flecha.
  @override
  String get sugerenciaDeOtraHora => 'Volvé con ‹, elegí otra hora de fin y probá de nuevo.';

  @override
  void soltarHoraFin() {
    super.soltarHoraFin();
    widget.alSoltarLaHora?.call();
  }

  /// La jornada ya estaba cerrada (otro teléfono, o un doble toque): no hay nada que cerrar. Se vuelve a «Hoy»,
  /// que se relee y muestra lo guardado, con el motivo a la vista.
  @override
  void alYaEstarCerrada() {
    if (_volviendo || !mounted) return;
    _volviendo = true;
    ScaffoldMessenger.maybeOf(context)
      ?..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text(TextosAcompaniamiento.yaEstabaCerrada)));
    Navigator.of(context).pop();
  }

  /// Al cerrar, el cierre (21J·03) toma el lugar de esta pantalla: «Volver a Hoy» vuelve a «Hoy».
  @override
  Future<void> mostrarResumen(Jornada cerrada) => Navigator.of(context).pushReplacement<void, void>(
    MaterialPageRoute(builder: (_) => ResumenJornadaPage(jornada: cerrada)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;
    final ahora = ref.watch(relojJornadaProvider)();
    ahoraMostrado = ahora;
    final jornada = widget.jornada;
    // La jornada se cerró por otro lado (otro teléfono, la corrección de «¿A qué hora terminaste?») y «Hoy» la
    // releyó: no hay nada que cerrar. Cuando la cierra esta misma pantalla, el cierre ya toma su lugar.
    final actual = ref.watch(jornadaActualProvider(widget.sesion.usuarioId));
    if (actual is AsyncData && actual.value == null && !finalizando && !_cerroAca && !_volviendo) {
      WidgetsBinding.instance.addPostFrameCallback((_) => alYaEstarCerrada());
    }
    final fin = horaElegidaFin(jornada, ahora) ?? ahora;
    final duracion = fin.difference(jornada.inicio);
    final tendencia = ref
        .watch(
          tendenciaDeLaJornadaProvider((
            colportorId: jornada.colportorId,
            jornadaId: jornada.id,
            inicio: jornada.inicio,
            fin: horaFin,
          )),
        )
        .value;
    final esPrimera = tendencia?.esPrimera ?? false;
    final duracionTexto = duracion.isNegative ? 'menos de 1 min' : duracionCorta(duracion);

    // Mientras cierra no hay vuelta atrás: el cierre sigue y la pantalla de después se arma desde acá. El botón
    // va fijo al pie (`bottomNavigationBar`): el aviso flotante de «Anotamos que te acompaña…» se apoya encima
    // de él en vez de taparlo, y con letra grande sigue a la vista.
    return PopScope(
      canPop: !finalizando,
      child: Scaffold(
        bottomNavigationBar: SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                child: FilledButton(
                  key: const Key('finalizar_cerrar'),
                  onPressed: finalizando ? null : () => finalizarJornada(jornada),
                  style: finalizando ? ConEspera.estiloDelBoton(context) : null,
                  child: finalizando
                      ? const ConEspera('Finalizando…')
                      : const Text('Finalizar jornada'),
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        key: const Key('finalizar_atras'),
                        tooltip: 'Volver',
                        onPressed: finalizando ? null : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Text(
                            'FINALIZAR JORNADA',
                            style: theme.textTheme.labelSmall?.copyWith(color: colores.gris),
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              'Finalizar jornada',
                              key: const Key('finalizar_titulo'),
                              style: theme.textTheme.headlineMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Si el cierre falla: qué pasó y qué hacer, con la jornada todavía abierta (21A·05).
                    if (errorFin case final error?)
                      AvisoJornada(
                        key: const Key('jornada_error_fin'),
                        texto: error,
                        esError: true,
                      ),
                    if (esPrimera)
                      // 21J·04: sin tendencia, las cifras del día y la frase que lo explica.
                      _Datos(
                        filas: [
                          _Dato('Duración', duracionTexto, 'duracion', fuerte: true),
                          _Dato(
                            TextosAcompaniamiento.casasVisitadas,
                            '${tendencia!.casasVisitadas}',
                            'casas',
                          ),
                          _Dato(TextosAcompaniamiento.ventas, '${tendencia.ventas}', 'ventas'),
                        ],
                      )
                    else
                      _Datos(
                        filas: [
                          _Dato('Inicio', horaCorta(jornada.inicio), 'inicio'),
                          _Dato('Fin', horaCorta(fin), 'fin'),
                          _Dato('Duración', duracionTexto, 'duracion', fuerte: true),
                        ],
                      ),
                    if (esPrimera)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          TextosAcompaniamiento.primeraJornada,
                          key: const Key('finalizar_primera'),
                          style: theme.textTheme.bodyMedium?.copyWith(color: colores.gris),
                        ),
                      )
                    else
                      TarjetaDeTendencia(
                        colportorId: jornada.colportorId,
                        jornada: jornada,
                        finElegido: horaFin,
                        soloConComparacion: true,
                      ),
                    SeccionAcompaniamiento(colportorId: widget.sesion.usuarioId, jornada: jornada),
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

/// Una fila de la tarjeta de datos: rótulo, valor y la clave con la que lo busca un test.
class _Dato {
  const _Dato(this.rotulo, this.valor, this.clave, {this.fuerte = false});

  final String rotulo;
  final String valor;
  final String clave;
  final bool fuerte;
}

/// La tarjeta de datos de la jornada (rótulo a la izquierda, valor a la derecha). Con letra grande el valor baja
/// al renglón de abajo en vez de desbordar.
class _Datos extends StatelessWidget {
  const _Datos({required this.filas});

  final List<_Dato> filas;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;

    return Container(
      key: const Key('finalizar_datos'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colores.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final fila in filas)
            Semantics(
              container: true,
              excludeSemantics: true,
              label: '${fila.rotulo}: ${fila.valor}',
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text(fila.rotulo, style: theme.textTheme.bodyLarge),
                  Text(
                    fila.valor,
                    key: Key('finalizar_${fila.clave}'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: fila.fuerte ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
