import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../../domain/entities/duplicado_ubicacion.dart';
import '../../domain/entities/pendientes_ubicacion.dart';
import '../../domain/entities/resultado_modificacion_ubicacion.dart';
import '../../domain/entities/ubicacion.dart';
import '../../domain/value_objects/coordenadas.dart';
import '../mapa_base/mapa_base.dart' show AvisoDeCargaMapa;
import '../providers/alta_ubicacion_notifier.dart'
    show AltaConCandidatas, AltaCreada, AltaFallida, AltaIgnorada;
import '../providers/alta_ubicacion_providers.dart';
import '../providers/baja_ubicacion_providers.dart';
import '../providers/modificar_ubicacion_notifier.dart';
import '../providers/pantallas_sobre_el_mapa.dart' show RutasCapaDelMapa;
import '../widgets/aviso_punto_sin_mapa.dart';
import '../widgets/dialogos_modificar.dart';
import '../widgets/hoja_baja.dart';
import '../widgets/hoja_ciudad.dart';
import '../widgets/hoja_duplicado_alta.dart';
import '../widgets/hoja_modificar.dart';
import '../widgets/mapa_modificar.dart';
import '../widgets/medida_hoja.dart';
import '../widgets/medir_alto.dart';
import '../widgets/piezas_alta.dart';

/// Cómo se cerró la edición de una ubicación.
sealed class SalidaModificarUbicacion {
  const SalidaModificarUbicacion();
}

/// La ubicación quedó modificada en el teléfono: el mapa vuelve con ella seleccionada.
final class UbicacionEditada extends SalidaModificarUbicacion {
  const UbicacionEditada(this.ubicacion, {this.reactivada = false});

  final Ubicacion ubicacion;

  /// Estaba en baja y se reactivó al guardar.
  final bool reactivada;
}

/// El colportor eligió «Reutilizar esta» (o «Abrir la existente») en el aviso de duplicado: la
/// edición no se guardó y se abre esa otra ubicación.
final class UbicacionExistenteElegida extends SalidaModificarUbicacion {
  const UbicacionExistenteElegida(this.ubicacionId);

  final String ubicacionId;
}

/// El colportor dio de baja la ubicación desde el pie de la edición (vista 09·01, HU-UBI-005): ya
/// está de baja en el teléfono y el mapa tiene que dejar de mostrarla.
final class UbicacionBajaRealizada extends SalidaModificarUbicacion {
  const UbicacionBajaRealizada(this.ubicacion);

  final Ubicacion ubicacion;
}

/// La baja estaba bloqueada por una cobranza pendiente y el colportor eligió «Ir a la cobranza»
/// (vista 09·02): la edición no cambió nada y la pantalla que la abrió lleva a la cobranza.
final class IrALaCobranzaElegida extends SalidaModificarUbicacion {
  const IrALaCobranzaElegida(this.ubicacionId);

  final String ubicacionId;
}

/// Vista 07 (HU-UBI-004, #202): modificar una ubicación que ya está en el teléfono.
///
/// Pantalla completa, como el alta: el mapa arriba (quieto hasta tocar «Mover el punto») y abajo la
/// hoja con el tipo, la ciudad, la calle y el número. Lo que se cambia es un borrador: recién
/// «Guardar cambios» escribe en el teléfono y, si hay algo para confirmar (reactivar, cambiar la
/// ciudad, mover el punto más de 100 m) o la ubicación quedaría como otra, lo pregunta antes. Sale con
/// un [SalidaModificarUbicacion], o con `null` si el colportor cierra sin guardar.
///
/// Al pie, «Dar de baja» (vista 09, HU-UBI-005) abre la hoja del motivo sobre la ubicación **como se
/// guardó**: lo que se haya cambiado y no guardado no entra en la baja y se descarta al cerrar. No se
/// ofrece en una ubicación que ya está de baja (esa se reactiva desde la Lista).
class ModificarUbicacionPage extends ConsumerStatefulWidget {
  const ModificarUbicacionPage({
    super.key,
    required this.parametros,
    this.ofreceIrALaCobranza = false,
  });

  final ParametrosModificar parametros;

  /// La hoja de la baja bloqueada por una cobranza ofrece «Ir a la cobranza» (la pantalla que abrió la
  /// edición recibe [IrALaCobranzaElegida]). Sin esto, solo el aviso y «Entendido».
  final bool ofreceIrALaCobranza;

  static var _aperturas = 0;

  /// Abre la edición de [ubicacionId] encima de la pantalla actual.
  static Future<SalidaModificarUbicacion?> abrir(
    BuildContext context, {
    required String colportorId,
    required String ubicacionId,
    bool ofreceIrALaCobranza = false,
  }) => Navigator.of(context).push<SalidaModificarUbicacion>(
    MaterialPageRoute(
      settings: const RouteSettings(name: RutasCapaDelMapa.modificar),
      builder: (_) => ModificarUbicacionPage(
        parametros: ParametrosModificar(
          colportorId: colportorId,
          ubicacionId: ubicacionId,
          apertura: ++_aperturas,
        ),
        ofreceIrALaCobranza: ofreceIrALaCobranza,
      ),
    ),
  );

  /// Cuántas veces seguidas se vuelve a pedir el guardado con confirmaciones nuevas: hay tres
  /// posibles y cada una se pide una sola vez.
  static const _maximoRondas = 4;

  @override
  ConsumerState<ModificarUbicacionPage> createState() => _ModificarUbicacionPageState();
}

class _ModificarUbicacionPageState extends ConsumerState<ModificarUbicacionPage> {
  /// Un solo guardado a la vez, de «Guardar cambios» hasta que se cierra la pantalla o falla: un
  /// segundo toque no abre otra pregunta ni otra hoja encima.
  var _guardandoPagina = false;
  var _eligiendoCiudad = false;
  var _confirmandoSalida = false;
  var _abriendoBaja = false;

  /// El mapa no se dibuja («No pudimos mostrar el mapa»): «Guardar cambios» sigue habilitado y la hoja
  /// dice de dónde sale el punto que se guarda (#801).
  var _mapaSinDibujar = false;

  ModificarUbicacionNotifier get _notificador =>
      ref.read(modificarUbicacionProvider(widget.parametros).notifier);

  ModificarUbicacionState get _estado => ref.read(modificarUbicacionProvider(widget.parametros));

  // ---------------------------------------------------------------- salir

  /// ✕ o atrás: en «Mover el punto» cancela el ajuste; con cambios sin guardar pregunta antes de
  /// descartarlos (07·04); sin ellos, cierra.
  Future<void> _intentarSalir() async {
    final estado = _estado;
    if (estado.guardando || _guardandoPagina) return;
    if (estado.modo == ModoEdicion.moverPunto) {
      _notificador.cancelarMoverPunto();
      return;
    }
    if (!estado.hayCambios) {
      Navigator.of(context).pop();
      return;
    }
    if (_confirmandoSalida) return;
    _confirmandoSalida = true;
    try {
      final descartar = await confirmarDescartarCambios(context, estado.cambios);
      if (!mounted || !descartar) return;
      Navigator.of(context).pop();
    } finally {
      _confirmandoSalida = false;
    }
  }

  // ---------------------------------------------------------------- guardar

  Future<void> _guardar() async {
    if (_guardandoPagina) return;
    _guardandoPagina = true;
    try {
      var confirmadas = <ConfirmacionModificacion>{};
      for (var ronda = 0; ronda < ModificarUbicacionPage._maximoRondas; ronda++) {
        final resultado = await _notificador.guardar(confirmadas: confirmadas);
        if (!mounted) return;
        switch (resultado) {
          case EdicionGuardada(:final ubicacion, :final reactivada):
            _terminar(UbicacionEditada(ubicacion, reactivada: reactivada));
            return;
          case EdicionSinCambios(:final ubicacion):
            _terminar(UbicacionEditada(ubicacion));
            return;
          case EdicionRequiereConfirmacion(:final pendientes, :final metros):
            final dadas = await _pedirConfirmaciones(pendientes, metros);
            if (!mounted) return;
            // «Cancelar» en cualquiera de las preguntas: no se guarda y el borrador sigue acá.
            if (dadas == null) return;
            confirmadas = {...confirmadas, ...dadas};
          case EdicionConDuplicados(:final candidatas):
            await _mostrarDuplicados(candidatas, confirmadas);
            return;
          case EdicionFallida() || EdicionIgnorada():
            return;
        }
      }
    } finally {
      _guardandoPagina = false;
    }
  }

  /// Hace una pregunta por cada confirmación pendiente, con el aviso de la HU. `null` si el
  /// colportor canceló alguna.
  Future<Set<ConfirmacionModificacion>?> _pedirConfirmaciones(
    List<ConfirmacionModificacion> pendientes,
    double? metros,
  ) async {
    final dadas = <ConfirmacionModificacion>{};
    for (final pendiente in pendientes) {
      final texto = switch (pendiente) {
        ConfirmacionModificacion.reactivar => ModificacionRequiereConfirmacion.avisoReactivar,
        ConfirmacionModificacion.cambioCiudad => ModificacionRequiereConfirmacion.avisoCambioCiudad,
        ConfirmacionModificacion.desplazamiento =>
          ModificacionRequiereConfirmacion.avisoDesplazamiento(
            metros ?? _estado.metrosMovidos ?? 0,
          ),
      };
      final confirmo = await confirmarModificacion(context, texto: texto);
      if (!mounted || !confirmo) return null;
      dadas.add(pendiente);
    }
    return dadas;
  }

  Future<Map<String, String>> _nombresCiudad() async {
    try {
      final r = await ref
          .read(ciudadesParaAltaProvider)
          .deMiCampania(widget.parametros.colportorId);
      return r.fold<Map<String, String>>(
        (_) => const {},
        (ciudades) => {for (final c in ciudades) c.id: c.nombre},
      );
    } on Object {
      return const {};
    }
  }

  /// El aviso de la vista 04 sobre la edición. «Crear igual» repite el guardado con la justificación
  /// y las confirmaciones que ya se dieron; «Reutilizar esta» deja la edición sin guardar y abre la
  /// otra ubicación.
  Future<void> _mostrarDuplicados(
    List<CandidataDuplicado> candidatas,
    Set<ConfirmacionModificacion> confirmadas,
  ) async {
    final estado = _estado;
    final punto = estado.punto;
    if (punto == null) return;
    var reactivada = false;
    final nombres = await _nombresCiudad();
    if (!mounted) return;
    final decision = await mostrarHojaDuplicado(
      context,
      candidatas: candidatas,
      puntoNuevo: punto,
      nombresCiudad: nombres,
      ambito: estado.ambitoMapa,
      crearIgual: (justificacion) async {
        final r = await _notificador.guardar(
          confirmadas: confirmadas,
          justificacion: justificacion,
        );
        if (r is EdicionGuardada) reactivada = r.reactivada;
        return switch (r) {
          EdicionGuardada(:final ubicacion) ||
          EdicionSinCambios(:final ubicacion) => AltaCreada(ubicacion),
          EdicionConDuplicados(:final candidatas) => AltaConCandidatas(candidatas),
          EdicionFallida(:final falla) => AltaFallida(falla),
          EdicionRequiereConfirmacion() || EdicionIgnorada() => const AltaIgnorada(),
        };
      },
      ahora: ref.read(relojAltaUbicacionProvider),
    );
    if (!mounted) return;
    switch (decision) {
      case DecisionReutilizar(:final ubicacionId):
        Navigator.of(context).pop(UbicacionExistenteElegida(ubicacionId));
      case DecisionCreada(:final ubicacion):
        _terminar(UbicacionEditada(ubicacion, reactivada: reactivada));
      case null:
        break;
    }
  }

  // ---------------------------------------------------------------- dar de baja

  /// «Dar de baja» (vista 09): la hoja del motivo; con la baja hecha la pantalla se cierra (sin
  /// conexión, avisando que se sincroniza después), y con «Ir a la cobranza» vuelve a quien la abrió.
  /// Una sola hoja a la vez, y nunca mientras se guarda.
  Future<void> _darDeBaja() async {
    final original = _estado.original;
    if (original == null || _abriendoBaja || _guardandoPagina || _estado.guardando) return;
    _abriendoBaja = true;
    SalidaHojaBaja? salida;
    try {
      salida = await mostrarHojaBaja(
        context,
        ubicacion: original,
        ofreceIrALaCobranza: widget.ofreceIrALaCobranza,
      );
    } finally {
      _abriendoBaja = false;
    }
    if (!mounted) return;
    switch (salida) {
      case BajaRealizada(:final ubicacion):
        _terminar(UbicacionBajaRealizada(ubicacion));
      case IrALaCobranzaElegido(:final ubicacionId, :final cobranza):
        if (widget.ofreceIrALaCobranza) {
          Navigator.of(context).pop(IrALaCobranzaElegida(ubicacionId));
        } else if (cobranza != null) {
          await _irALaCobranza(cobranza);
        }
      case null:
        break;
    }
  }

  /// «Ir a la cobranza» con el destino de la app (`irALaCobranzaDesdeLaBajaProvider`): abre el cobro de
  /// la venta que se debe y, al volver, la edición sigue donde estaba (la baja se puede volver a
  /// intentar). Si el cobro no se puede abrir, lo dice.
  Future<void> _irALaCobranza(CobranzaPendiente cobranza) async {
    final destino = ref.read(irALaCobranzaDesdeLaBajaProvider);
    if (destino == null) return;
    try {
      await destino(cobranza);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(TextosBaja.noPudimosIrALaCobranza)));
    }
  }

  /// Los cambios quedaron en el teléfono: sin conexión se avisa que el estado se sincroniza después y
  /// la pantalla vuelve al mapa.
  void _terminar(SalidaModificarUbicacion salida) {
    final conexion = ref.read(conexionProvider).value;
    if (conexion == TipoConexion.sinConexion) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(TextosModificar.guardadoSinConexion)));
    }
    Navigator.of(context).pop(salida);
  }

  // ---------------------------------------------------------------- ciudad y GPS

  Future<void> _elegirCiudad() async {
    if (_eligiendoCiudad) return;
    _eligiendoCiudad = true;
    try {
      await mostrarHojaCiudad(
        context,
        colportorId: widget.parametros.colportorId,
        elegidaId: _estado.ciudadId,
        alElegir: _notificador.elegirCiudad,
      );
    } finally {
      _eligiendoCiudad = false;
    }
  }

  Future<void> _volverAMiUbicacion() async {
    final falla = await _notificador.volverAMiUbicacion();
    if (!mounted || falla == null) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(TextosModificar.sinGps)));
  }

  // ---------------------------------------------------------------- dibujo

  @override
  Widget build(BuildContext context) {
    final proveedor = modificarUbicacionProvider(widget.parametros);
    final estado = ref.watch(proveedor);
    final lista = estado.carga == CargaEdicion.lista && estado.original != null;
    final tecladoAbierto = MediaQuery.viewInsetsOf(context).bottom > 0;
    // La conexión se escucha desde que se abre la pantalla: al guardar, `_terminar` la lee ya
    // resuelta para saber si avisa que el estado se sincroniza después.
    ref.listen(conexionProvider, (_, _) {});

    return PopScope(
      // Mientras se guarda no se sale (el resultado se perdería); con un ajuste del punto abierto o
      // cambios sin guardar, primero se pregunta.
      canPop: !estado.guardando && estado.modo == ModoEdicion.datos && !estado.hayCambios,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_intentarSalir());
      },
      child: Scaffold(
        body: lista
            ? LayoutBuilder(
                builder: (context, caja) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      children: [
                        Expanded(
                          child: _ZonaMapa(
                            parametros: widget.parametros,
                            estado: estado,
                            tecladoAbierto: tecladoAbierto,
                            alMoverCentro: _notificador.moverPunto,
                            alTocar: _notificador.marcarPunto,
                            alMoverElPunto: _notificador.entrarAMoverPunto,
                            alVolverAMiUbicacion: () => unawaited(_volverAMiUbicacion()),
                            alCambiarAviso: (aviso) {
                              final sinDibujar = aviso == AvisoDeCargaMapa.noSeDibuja;
                              if (mounted && sinDibujar != _mapaSinDibujar) {
                                setState(() => _mapaSinDibujar = sinDibujar);
                              }
                            },
                          ),
                        ),
                        _Hoja(
                          parametros: widget.parametros,
                          estado: estado,
                          avisoDelPunto: _mapaSinDibujar && estado.punto != null
                              ? TextosPuntoSinMapa.deLaEdicion(cambiado: estado.puntoCambiado)
                              : null,
                          cuerpo: caja.maxHeight,
                          alGuardar: () => unawaited(_guardar()),
                          alElegirCiudad: () => unawaited(_elegirCiudad()),
                          alDarDeBaja: estado.original?.estaBorrada == false
                              ? () => unawaited(_darDeBaja())
                              : null,
                          tecladoAbierto: tecladoAbierto,
                        ),
                      ],
                    ),
                    // «Cerrar» va encima de la hoja y no adentro de la zona del mapa: con el teclado
                    // arriba y el texto grande (320×568) la hoja deja al mapa 54 dp, el centro de «Cerrar»
                    // (32 a 80 dp) cae sobre la hoja y el toque se lo llevaba ella (QA #390).
                    Positioned(
                      left: 14,
                      top: MediaQuery.paddingOf(context).top + 8,
                      child: BotonRedondoMapa(
                        tamano: 48,
                        icono: Icons.close,
                        etiqueta: TextosModificar.cerrar,
                        alPresionar: estado.guardando ? null : () => unawaited(_intentarSalir()),
                      ),
                    ),
                  ],
                ),
              )
            : _SinUbicacion(
                estado: estado,
                alCerrar: () => Navigator.of(context).maybePop(),
                alReintentar: () => unawaited(_notificador.reintentarCarga()),
              ),
      ),
    );
  }
}

/// La hoja de abajo: el formulario o el ajuste del punto. Ocupa el 62 % del cuerpo y, con el teclado
/// abierto, crece hasta lo que pida el campo que se escribe (#324, [HojaInferior]).
class _Hoja extends StatelessWidget {
  const _Hoja({
    required this.parametros,
    required this.estado,
    required this.cuerpo,
    required this.alGuardar,
    required this.alElegirCiudad,
    required this.alDarDeBaja,
    required this.tecladoAbierto,
    this.avisoDelPunto,
  });

  final ParametrosModificar parametros;
  final ModificarUbicacionState estado;

  /// De dónde sale el punto que se guarda, cuando el mapa no se dibuja (#801).
  final String? avisoDelPunto;

  /// El alto del cuerpo de la pantalla (ya sin el teclado).
  final double cuerpo;
  final VoidCallback alGuardar;
  final VoidCallback alElegirCiudad;
  final VoidCallback? alDarDeBaja;
  final bool tecladoAbierto;

  @override
  Widget build(BuildContext context) {
    final mover = estado.modo == ModoEdicion.moverPunto;
    // Cada hoja desplaza lo suyo y deja sus botones fijos al pie.
    return HojaInferior(
      cuerpo: cuerpo,
      tecladoAbierto: tecladoAbierto,
      hijo: mover
          ? HojaMoverPunto(parametros: parametros)
          : HojaModificarDatos(
              parametros: parametros,
              alGuardar: alGuardar,
              alElegirCiudad: alElegirCiudad,
              alDarDeBaja: alDarDeBaja,
              tecladoAbierto: tecladoAbierto,
              avisoDelPunto: avisoDelPunto,
            ),
    );
  }
}

/// El mapa y lo que flota encima: el título, «Mover el punto» o, ya moviendo, cuánto se movió y
/// «Volver a mi ubicación». «Cerrar» va aparte, encima de la zona y de la hoja (ver `build`).
class _ZonaMapa extends StatefulWidget {
  const _ZonaMapa({
    required this.parametros,
    required this.estado,
    required this.tecladoAbierto,
    required this.alMoverCentro,
    required this.alTocar,
    required this.alMoverElPunto,
    required this.alVolverAMiUbicacion,
    required this.alCambiarAviso,
  });

  final ParametrosModificar parametros;
  final ModificarUbicacionState estado;

  /// El mapa cambió de aviso de carga (la pantalla se entera de si no se dibuja).
  final ValueChanged<AvisoDeCargaMapa> alCambiarAviso;

  /// Con el teclado abierto el mapa queda muy chico: el botón «Mover el punto» y el título «EDITAR
  /// UBICACIÓN» se ocultan para no tapar el pin ni quedar a medio tapar bajo la hoja. El colportor
  /// está escribiendo, no moviendo el punto.
  final bool tecladoAbierto;
  final ValueChanged<Coordenadas> alMoverCentro;
  final ValueChanged<Coordenadas> alTocar;
  final VoidCallback alMoverElPunto;
  final VoidCallback alVolverAMiUbicacion;

  @override
  State<_ZonaMapa> createState() => _ZonaMapaState();
}

class _ZonaMapaState extends State<_ZonaMapa> {
  /// El aviso que el mapa tiene encima (#789): mientras hay uno, los botones que flotan sobre el
  /// mapa («Mover el punto» y «Volver a mi ubicación») no se dibujan. Sin mapa no sirven para nada y,
  /// con el texto grande, taparían «Reintentar» (un error sin salida).
  var _avisoDelMapa = AvisoDeCargaMapa.ninguno;

  /// Lo que miden los rótulos de arriba: el aviso del mapa se acomoda debajo de ellos.
  var _altoRotulos = 0.0;

  @override
  Widget build(BuildContext context) {
    final estado = widget.estado;
    final tecladoAbierto = widget.tecladoAbierto;
    final arriba = MediaQuery.paddingOf(context).top;
    final mover = estado.modo == ModoEdicion.moverPunto;
    final metros = estado.metrosMovidos ?? 0;

    return Stack(
      fit: StackFit.expand,
      children: [
        // El fondo del mapa: si el mapa baja para no quedar bajo los rótulos, arriba queda esto.
        const ColoredBox(color: ColoresAlta.fondoMapa),
        CustomMultiChildLayout(
          delegate: _DisposicionZona(),
          children: [
            LayoutId(
              id: _Parte.mapa,
              // Mientras se guarda el punto no se toca: si el guardado falla o devuelve candidatas,
              // el pin tiene que seguir donde estaba.
              child: IgnorePointer(
                ignoring: estado.guardando,
                child: MapaModificar(
                  colportorId: widget.parametros.colportorId,
                  estado: estado,
                  alMoverCentro: widget.alMoverCentro,
                  alTocar: widget.alTocar,
                  margenDelAviso: EdgeInsets.only(top: _altoRotulos),
                  alCambiarAviso: (aviso) {
                    if (mounted && aviso != _avisoDelMapa) setState(() => _avisoDelMapa = aviso);
                    widget.alCambiarAviso(aviso);
                  },
                ),
              ),
            ),
            LayoutId(
              id: _Parte.rotulos,
              child: MedirAlto(
                alMedir: (alto) {
                  if (mounted && alto != _altoRotulos) setState(() => _altoRotulos = alto);
                },
                child: _Rotulos(
                  arriba: arriba,
                  mover: mover,
                  metros: metros,
                  tecladoAbierto: tecladoAbierto,
                ),
              ),
            ),
          ],
        ),
        if (_avisoDelMapa.hay)
          const SizedBox.shrink()
        else if (mover)
          Positioned(
            right: 14,
            bottom: 36,
            child: BotonRedondoMapa(
              tamano: 52,
              icono: Icons.my_location,
              etiqueta: TextosModificar.volverAMiUbicacion,
              alPresionar: widget.alVolverAMiUbicacion,
            ),
          )
        else if (!tecladoAbierto)
          Positioned(
            right: 14,
            bottom: 36,
            child: _BotonMoverPunto(alPresionar: estado.guardando ? null : widget.alMoverElPunto),
          ),
      ],
    );
  }
}

enum _Parte { mapa, rotulos }

/// Los rótulos de arriba («EDITAR UBICACIÓN» o «MOVER EL PUNTO» y, ya moviendo, «Moviste el punto N
/// m»): uno bajo el otro, a la altura del canvas. Escalan con el texto; si no entran en una línea
/// pasan a dos.
///
/// Con el teclado abierto «EDITAR UBICACIÓN» no se dibuja, igual que «Mover el punto» (#345): la
/// hoja de abajo crece hasta el 80 % del cuerpo y, con el texto a 2× o 3× en un 360×640, le deja a
/// la zona del mapa tan poco que el rótulo, partido en dos renglones, quedaba a medio tapar. El
/// colportor está escribiendo, no mirando el título; al bajar el teclado vuelve.
class _Rotulos extends StatelessWidget {
  const _Rotulos({
    required this.arriba,
    required this.mover,
    required this.metros,
    required this.tecladoAbierto,
  });

  final double arriba;
  final bool mover;
  final double metros;
  final bool tecladoAbierto;

  @override
  Widget build(BuildContext context) {
    // En «Mover el punto» no hay campos de texto (no hay teclado) y los rótulos son la guía del
    // ajuste: siempre se dibujan.
    if (tecladoAbierto && !mover) return const SizedBox.shrink();
    final movido = metros >= MapaModificar.metrosParaFantasma;
    // Con el teclado abierto y el texto grande, la hoja de abajo puede llevarse el 80 % del cuerpo y
    // a la zona del mapa no le queda lugar para todos los rótulos (320×568 al 200 %: 54 dp): se
    // recortan en vez de desbordar. Con el teclado cerrado vuelven enteros. Los rótulos son solo texto
    // y se pintan encima del mapa: sin `IgnorePointer` el `SingleChildScrollView` (que se lleva el
    // puntero en todo su rectángulo aunque no se desplace) tapa el arrastre y el toque sobre el mapa
    // de «Mover el punto».
    return IgnorePointer(
      child: SingleChildScrollView(
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // «Moviste…» arranca 10 dp debajo de «Cerrar» (48 dp de alto, a 8 dp del borde de arriba) o,
            // si el título ocupa dos renglones, debajo del título.
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: mover ? arriba + 8 + 48 + 10 : 0),
              child: Padding(
                padding: EdgeInsets.fromLTRB(72, arriba + 14, 14, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _Pildora(
                    texto: mover ? TextosModificar.tituloMover : TextosModificar.tituloEditar,
                    encabezado: true,
                  ),
                ),
              ),
            ),
            if (mover)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Align(
                  alignment: Alignment.topCenter,
                  // Sin movimiento, el lugar queda reservado (un renglón en blanco del mismo tamaño):
                  // el mapa no se corre cuando el rótulo aparece.
                  child: movido
                      ? _Pildora(texto: TextosModificar.moviste(metros), aviso: true)
                      : const Opacity(
                          opacity: 0,
                          child: ExcludeSemantics(child: _Pildora(texto: '\u00A0')),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// La disposición de la zona del mapa: los rótulos arriba y el mapa debajo, que llega hasta arriba
/// salvo que los rótulos lleguen al pin.
///
/// El pin está fijo en el centro del mapa (su punta marca el punto) y mide 44 dp de alto. Si con el
/// texto grande los rótulos bajan hasta el pin, el mapa entero baja lo justo para que el pin quede
/// debajo de ellos: el punto que se guarda sigue siendo el centro del mapa, el que el pin marca.
class _DisposicionZona extends MultiChildLayoutDelegate {
  _DisposicionZona();

  static const _altoPin = 44.0;
  static const _holgura = 8.0;

  /// Lo mínimo que queda de mapa, por grandes que sean los rótulos.
  static const _mapaMinimo = 96.0;

  @override
  void performLayout(Size size) {
    final rotulos = layoutChild(_Parte.rotulos, BoxConstraints.loose(size));
    positionChild(_Parte.rotulos, Offset.zero);
    final hacerBajar = 2 * (rotulos.height + _holgura + _altoPin) - size.height;
    final baja = hacerBajar.clamp(0.0, math.max(0.0, size.height - _mapaMinimo)).toDouble();
    layoutChild(_Parte.mapa, BoxConstraints.tight(Size(size.width, size.height - baja)));
    positionChild(_Parte.mapa, Offset(0, baja));
  }

  @override
  bool shouldRelayout(_DisposicionZona anterior) => false;
}

/// «⤢ Mover el punto»: pasa a ajustar la posición (07·02).
class _BotonMoverPunto extends StatelessWidget {
  const _BotonMoverPunto({required this.alPresionar});

  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colores.tarjeta,
      elevation: 3,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: alPresionar,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.open_with, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    TextosModificar.moverElPunto,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Una píldora blanca sobre el mapa: el título de la vista («EDITAR UBICACIÓN») o el aviso de cuánto
/// se movió el punto.
class _Pildora extends StatelessWidget {
  const _Pildora({required this.texto, this.encabezado = false, this.aviso = false});

  final String texto;
  final bool encabezado;
  final bool aviso;

  @override
  Widget build(BuildContext context) {
    final cuerpo = Material(
      color: context.colores.tarjeta,
      elevation: 2,
      shape: const StadiumBorder(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: encabezado ? 12.5 : 13,
              fontWeight: FontWeight.w700,
              letterSpacing: encabezado ? .6 : 0,
              color: context.colores.tinta,
            ),
          ),
        ),
      ),
    );
    return Semantics(
      header: encabezado,
      liveRegion: aviso,
      container: true,
      label: texto,
      excludeSemantics: true,
      child: cuerpo,
    );
  }
}

/// Lo que se ve mientras la ubicación se lee, o si no está o no se pudo leer: una barra con «Cerrar»
/// y el estado al centro.
class _SinUbicacion extends StatelessWidget {
  const _SinUbicacion({required this.estado, required this.alCerrar, required this.alReintentar});

  final ModificarUbicacionState estado;
  final VoidCallback alCerrar;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    final arriba = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: ColoresAlta.fondoMapa,
      child: Stack(
        fit: StackFit.expand,
        children: [
          EstadoCargaModificar(estado: estado, alReintentar: alReintentar, alVolver: alCerrar),
          Positioned(
            left: 14,
            top: arriba + 8,
            child: BotonRedondoMapa(
              tamano: 48,
              icono: Icons.close,
              etiqueta: TextosModificar.cerrar,
              alPresionar: alCerrar,
            ),
          ),
          Positioned(
            left: 72,
            right: 14,
            top: arriba + 14,
            child: const Align(
              alignment: Alignment.centerLeft,
              child: _Pildora(texto: TextosModificar.tituloEditar, encabezado: true),
            ),
          ),
        ],
      ),
    );
  }
}
