import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/dispositivo/abridor_ajustes_sistema.dart';
import '../../../../core/dispositivo/ajustes_en_esta_plataforma.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../tiles/domain/entities/paquete_tiles.dart';
import '../../domain/entities/situacion_mapa.dart';
import '../providers/situacion_mapa_providers.dart';

/// Los textos del aviso del mapa (HU-UBI-003, vista 06: artboards 06C·05, 06C·06 y 06C·07). Los de
/// 06C·05, 06C·06 y 06C·07 son los del canvas, letra por letra; el de «No pudimos cargar…» lo pidió
/// Cristian en el issue #190 y su forma no está dibujada (ver `pendientes`).
abstract final class TextosAvisoMapa {
  // 06C·05 — sin conexión.
  static const sinConexionTitulo = 'Sin conexión a internet';
  static const sinConexionCuerpo =
      'Tus ubicaciones se siguen viendo. Para ver las calles, activá tus datos móviles o '
      'descargá el mapa.';
  static const descargarMapa = 'Descargar mapa';
  static const activarDatos = 'Activar datos';
  static const minimizarAviso = 'Minimizar aviso';

  // 06C·06 — aviso minimizado.
  static const pildoraSinConexion = 'Sin conexión · Descargar mapa';

  // Vista 06 sin la ciudad: no hay descarga que ofrecer (decisión del 06/10 en el #199), así que el
  // texto no manda a «descargá el mapa» y la píldora no es un botón.
  static const sinConexionCuerpoSinCiudad =
      'Tus ubicaciones se siguen viendo. Para ver las calles, activá tus datos móviles.';
  static const pildoraSinConexionSinCiudad = 'Sin conexión';

  // 06C·07 — con datos móviles.
  static const datosMovilesTitulo = 'Estás viendo el mapa con datos móviles';
  static const datosMovilesCuerpo =
      'Descargalo para usarlo aunque no tengas señal. Conviene hacerlo con Wi-Fi.';
  static const ahoraNo = 'Ahora no';
  static String descargarMapaConPeso(int megabytes) => 'Descargar mapa · $megabytes MB';

  // Con conexión y el mapa no carga (issue #190, comentario del 06/10).
  static const noCargaTitulo = 'No pudimos cargar el mapa de esta ciudad';
  static const noCargaCuerpo =
      'Tus ubicaciones se siguen viendo. Para ver las calles, probá de nuevo.';
  static const reintentar = 'Reintentar';

  /// El botón mientras «Reintentar» vuelve a preguntar el catálogo y a probar el archivo (hasta
  /// ~50 s sin señal): dice qué pasa en vez de quedar apagado sin explicación. Decisión del
  /// 16/10 sobre el pendiente P1 de #299; suena como «Revisando con el servidor…» y «Revisando la
  /// ubicación…».
  static const revisandoElMapa = 'Revisando el mapa…';

  // Entre tocar «Descargar mapa» y tener el mapa (decisión del 06/10 sobre el pendiente P1).
  static const seDescargaSola = 'Se descarga sola cuando vuelva la señal.';
  static const descargandoMapa = 'Descargando el mapa…';

  // El mapa no se dibuja (#780): la vista no pudo preparar lo que necesita, o el mapa nativo no
  // avisó a tiempo que cargó. No es «No pudimos cargar el mapa de esta ciudad»: acá tampoco se ven
  // las ubicaciones, y no depende de la ciudad ni de la descarga. Literales de la decisión del
  // orquestador del 30/11 (P10 de #780, por el mapa de decisiones: avisos de error). El cuerpo guía
  // cuando «Reintentar» no alcanza; el botón es [reintentar].
  static const noSeDibujaTitulo = 'No pudimos mostrar el mapa';
  static const noSeDibujaCuerpo = 'Si sigue sin verse, cerrá la app y abrila otra vez.';
  static const cargandoElMapa = 'Cargando el mapa…';

  /// Se suma a una falla del servidor, que dice qué pasó pero no qué hacer.
  static const probarDeNuevoEnUnosMinutos = 'Probá de nuevo en unos minutos.';

  /// «Activar datos» no pudo abrir los ajustes de red del teléfono. Propuesta: el mismo texto de la
  /// pantalla de preparación (`TextosPreparacionDbLocal.noPudimosAbrirAjustes`).
  static const noPudimosAbrirAjustes =
      'No pudimos abrir los ajustes. Abrilos a mano desde el menú del teléfono.';

  /// En iOS la app no puede abrir Ajustes (#789): no hay «Activar datos» y el aviso dice dónde está
  /// el ajuste. Se suma al cuerpo del canvas: [RutasDeAjustesEnIos.datosMoviles] + esto.
  static const paraActivarlos = 'para activarlos.';
}

/// Las claves de cada aviso (para los tests y la QA).
abstract final class ClavesAvisoMapa {
  static const sinConexion = Key('aviso_mapa_sin_conexion');
  static const pildora = Key('aviso_mapa_pildora');
  static const datosMoviles = Key('aviso_mapa_datos_moviles');
  static const noCarga = Key('aviso_mapa_no_carga');

  /// El contenido del botón «Reintentar» mientras revisa (círculo + «Revisando el mapa…»).
  static const revisando = Key('aviso_mapa_revisando');

  /// «No pudimos mostrar el mapa» y «Cargando el mapa…», sobre el mapa (#780).
  static const noSeDibuja = Key('aviso_mapa_no_se_dibuja');
  static const cargando = Key('aviso_mapa_cargando');
}

/// Dónde va el aviso.
enum AvisoMapaModo {
  /// Dentro de la hoja de la vista 03 (alta), arriba del formulario: sin ✕ ni píldora.
  enHoja,

  /// Flotando sobre el mapa de la vista 06, abajo de la barra de estado: con ✕, píldora y los
  /// descartes de la sesión.
  flotante,
}

/// El aviso del mapa de [ambito] según la conexión, lo descargado y el catálogo: «Sin conexión»
/// (06C·05 y, minimizado, 06C·06), «Estás viendo el mapa con datos móviles» (06C·07) o «No pudimos
/// cargar el mapa de esta ciudad». Sin nada que avisar no ocupa lugar.
///
/// Con [AvisoMapaModo.flotante] hay que ponerlo en un `Stack` que cubra el mapa: se acomoda arriba
/// (top 8, a 14 de los costados) y no tapa los toques fuera de sí mismo.
class AvisoMapaConectado extends ConsumerStatefulWidget {
  const AvisoMapaConectado({
    super.key,
    required this.ambito,
    this.modo = AvisoMapaModo.enHoja,
    this.altoLibre,
  });

  /// Con menos de estos dp libres arriba, la tarjeta «Sin conexión» no se ve más que su título en una
  /// tira: pasa a la píldora, que descarga de un toque (decisión del 07/10 en el #294).
  static const altoMinimoDeLaTarjeta = 100.0;

  final AmbitoTrabajo ambito;
  final AvisoMapaModo modo;

  /// Solo en [AvisoMapaModo.flotante]: los dp que la vista le deja al aviso, entre el borde de arriba
  /// y lo que tiene debajo (los botones y la hoja). `null` si no hay tope.
  final double? altoLibre;

  @override
  ConsumerState<AvisoMapaConectado> createState() => _AvisoMapaConectadoState();
}

class _AvisoMapaConectadoState extends ConsumerState<AvisoMapaConectado> {
  bool _abriendoAjustes = false;
  bool _reintentando = false;

  bool get _flotante => widget.modo == AvisoMapaModo.flotante;

  /// La tarjeta «Sin conexión» no tiene lugar (la hoja a 1/2 en un teléfono chico): se ofrece la
  /// píldora. Es un estado derivado, no se guarda: con lugar vuelve la tarjeta (salvo que se haya
  /// minimizado con la ✕). Las tarjetas de datos móviles y de error siguen deslizables.
  bool get _sinLugarParaLaTarjeta {
    final libre = widget.altoLibre;
    return _flotante && libre != null && libre < AvisoMapaConectado.altoMinimoDeLaTarjeta;
  }

  /// «Descargar mapa» se ofrece si la app sabe de qué ciudad es el mapa. En la vista 06 (flotante)
  /// no hay dónde elegirla: sin ciudad no se ofrece, ni en la tarjeta ni en la píldora. El alta
  /// (en la hoja) tiene «Elegir», y ahí el pedido sin ciudad dice qué falta.
  bool get _ofreceDescarga => !_flotante || widget.ambito.conocido;

  Future<void> _descargar() => ref.read(solicitudMapaProvider(widget.ambito).notifier).pedir();

  Future<void> _activarDatos() async {
    if (_abriendoAjustes) return;
    final mensajero = ScaffoldMessenger.maybeOf(context);
    setState(() => _abriendoAjustes = true);
    var abierta = false;
    try {
      abierta = await ref.read(abridorAjustesSistemaProvider).abrirRed();
    } on Object {
      abierta = false;
    } finally {
      if (mounted) setState(() => _abriendoAjustes = false);
    }
    if (!abierta) {
      mensajero?.showSnackBar(const SnackBar(content: Text(TextosAvisoMapa.noPudimosAbrirAjustes)));
    }
  }

  Future<void> _reintentar() async {
    if (_reintentando) return;
    setState(() => _reintentando = true);
    try {
      // Vuelve a preguntar el catálogo y a probar el archivo del mapa (#299): si el aviso salió
      // porque el archivo no contestó, el catálogo igual da lo mismo y solo la prueba lo corrige.
      final consulta = paqueteDelAmbitoProvider(widget.ambito);
      final prueba = pruebaDelMapaProvider(widget.ambito);
      ref
        ..invalidate(consulta)
        ..invalidate(prueba);
      await ref.read(consulta.future);
      await ref.read(prueba.future);
    } on Object {
      // El proveedor ya convierte sus fallos en un valor; si igual llega un error, el aviso sigue.
    } finally {
      if (mounted) setState(() => _reintentando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final aviso = ref.watch(situacionMapaProvider(widget.ambito).select((s) => s.aviso));
    final descartes = ref.watch(descartesAvisoMapaProvider);
    final descartador = ref.read(descartesAvisoMapaProvider.notifier);
    // «Ahora no» oculta la tarjeta de datos móviles toda la sesión pero la descarga pedida sigue: si
    // falla, no puede quedar sin decirlo. (Con la tarjeta a la vista la falla va en la tarjeta, y en
    // la píldora, en su propio aviso pasajero.)
    ref.listen(solicitudMapaProvider(widget.ambito).select((s) => s.falla), (_, falla) {
      if (falla == null) return;
      final oculta =
          ref.read(descartesAvisoMapaProvider).datosMovilesOculto &&
          ref.read(situacionMapaProvider(widget.ambito)).aviso is AvisoDatosMoviles;
      final texto = _textoDeFalla(falla);
      if (oculta && texto != null) _avisarPasajero(context, texto);
    });
    return switch (aviso) {
      null => const SizedBox.shrink(),
      AvisoSinConexion() =>
        _flotante && (descartes.sinConexionMinimizado || _sinLugarParaLaTarjeta)
            ? _ubicar(
                _PildoraSinConexion(
                  ambito: widget.ambito,
                  alPresionar: _ofreceDescarga ? _descargar : null,
                ),
                ancho: false,
              )
            : _ubicar(
                _TarjetaSinConexion(
                  ambito: widget.ambito,
                  alDescargar: _ofreceDescarga ? _descargar : null,
                  alActivarDatos: _activarDatos,
                  alMinimizar: _flotante ? descartador.minimizarSinConexion : null,
                  abriendoAjustes: _abriendoAjustes,
                ),
                // Con la letra grande la tarjeta no entra en lo que deja la hoja: queda abierta
                // en su final, donde está la ruta de Ajustes que dice qué hacer (#815, M1), y la ✕
                // queda fija arriba a la derecha.
                abiertaAlFinal: true,
                minimizar: _flotante ? descartador.minimizarSinConexion : null,
              ),
      AvisoDatosMoviles(:final megabytes) =>
        descartes.datosMovilesOculto
            ? const SizedBox.shrink()
            : _ubicar(
                _TarjetaDatosMoviles(
                  ambito: widget.ambito,
                  megabytes: megabytes,
                  alDescargar: _descargar,
                  alDescartar: descartador.ocultarDatosMoviles,
                ),
              ),
      AvisoMapaNoCarga() => _ubicar(
        _TarjetaNoCarga(alReintentar: _reintentar, reintentando: _reintentando),
      ),
    };
  }

  /// En la hoja, un renglón más con aire abajo; sobre el mapa, anclado arriba a la izquierda (la
  /// píldora) o a todo el ancho menos 14 (las tarjetas).
  ///
  /// [abiertaAlFinal]: si la tarjeta no entra en lo que se ve, se muestra desde su final (lo que
  /// dice qué hacer y los botones) y se desliza hacia arriba para el título; si entra, no cambia nada.
  Widget _ubicar(
    Widget aviso, {
    bool ancho = true,
    bool abiertaAlFinal = false,
    VoidCallback? minimizar,
  }) {
    if (!_flotante) return Padding(padding: const EdgeInsets.only(bottom: 12), child: aviso);
    final altoMaximo = MediaQuery.sizeOf(context).height * .8;
    return Align(
      alignment: ancho ? Alignment.topCenter : Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, ancho ? 8 : 6, ancho ? 14 : 0, 0),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: altoMaximo),
          child: ancho
              ? SizedBox(
                  width: double.infinity,
                  child: Stack(
                    children: [
                      SingleChildScrollView(reverse: abiertaAlFinal, child: aviso),
                      // Mismo lugar que tenía dentro de la tarjeta (14 de arriba, 16 del costado).
                      if (minimizar != null)
                        Positioned(
                          top: 14,
                          right: 16,
                          child: _BotonMinimizar(
                            alMinimizar: minimizar,
                            color: context.colores.sobreNavy,
                          ),
                        ),
                    ],
                  ),
                )
              : aviso,
        ),
      ),
    );
  }
}

/// Qué dice el aviso mientras el mapa está pedido y todavía no está: en cola o bajando. `null` si no
/// hay nada que decir.
String? _textoDelPedido(EstadoSolicitudMapa solicitud) {
  if (solicitud.esperaSenal) return TextosAvisoMapa.seDescargaSola;
  if (solicitud.bajando) return TextosAvisoMapa.descargandoMapa;
  return null;
}

/// Por qué falló el pedido, siempre con qué hacer: el mensaje del servidor dice qué pasó y no qué
/// hacer, así que se le suma. `null` si no falló.
String? _textoDeFalla(Failure? falla) {
  if (falla == null) return null;
  if (falla is! FailureServidor) return falla.mensaje;
  final mensaje = falla.mensaje;
  return '${mensaje.endsWith('.') ? mensaje : '$mensaje.'} '
      '${TextosAvisoMapa.probarDeNuevoEnUnosMinutos}';
}

/// Un aviso pasajero del pedido (la píldora y la tarjeta oculta no tienen lugar para decirlo): si
/// había otro en pantalla se lo reemplaza, para que no se junten.
void _avisarPasajero(BuildContext context, String texto) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

/// Lo que cambia entre las tarjetas: colores, insignia, textos y botones.
class _TarjetaAvisoMapa extends StatelessWidget {
  const _TarjetaAvisoMapa({
    super.key,
    required this.fondo,
    required this.insignia,
    required this.titulo,
    this.cuerpo,
    required this.colorTitulo,
    required this.colorCuerpo,
    required this.pesoTitulo,
    required this.tamanoTitulo,
    required this.botones,
    this.borde,
    this.avance,
    this.falla,
    this.colorFalla,
    this.alMinimizar,
    this.minimizarFijo = false,
  });

  final Color fondo;
  final Color? borde;
  final Widget insignia;
  final String titulo;

  /// `null`: la tarjeta es el título y sus botones («No pudimos mostrar el mapa»).
  final String? cuerpo;
  final Color colorTitulo;
  final Color colorCuerpo;
  final FontWeight pesoTitulo;
  final double tamanoTitulo;
  final List<Widget> botones;

  /// En qué está el pedido de «Descargar mapa»: «Se descarga sola…» o «Descargando el mapa…».
  final String? avance;

  /// El motivo de que el último pedido no saliera: «Espacio insuficiente…», etc.
  final String? falla;
  final Color? colorFalla;

  /// La ✕ de «Minimizar aviso»; `null` en la hoja del alta y en el aviso de datos móviles.
  final VoidCallback? alMinimizar;

  /// La ✕ no se dibuja acá sino arriba a la derecha de la ventana que desliza la tarjeta
  /// ([_BotonMinimizar]): si la tarjeta se abre desde su final, la ✕ sigue a la vista. Acá queda su lugar.
  final bool minimizarFijo;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(16),
          border: borde == null ? null : Border.all(color: borde!, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                insignia,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: TextStyle(
                          fontSize: tamanoTitulo,
                          fontWeight: pesoTitulo,
                          color: colorTitulo,
                        ),
                      ),
                      if (cuerpo != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          cuerpo!,
                          style: TextStyle(fontSize: 13.5, height: 1.45, color: colorCuerpo),
                        ),
                      ],
                      if (avance != null) ...[
                        const SizedBox(height: 6),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            avance!,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: colorTitulo,
                            ),
                          ),
                        ),
                      ],
                      if (falla != null) ...[
                        const SizedBox(height: 6),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            falla!,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: colorFalla ?? colorCuerpo,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (alMinimizar != null)
                  minimizarFijo
                      ? const SizedBox(width: 48, height: 48)
                      : _BotonMinimizar(alMinimizar: alMinimizar!, color: colorTitulo),
              ],
            ),
            if (botones.isNotEmpty) const SizedBox(height: 12),
            for (var i = 0; i < botones.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              botones[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// La ✕ de «Minimizar aviso» (48 × 48, sin pisar nada de la tarjeta).
class _BotonMinimizar extends StatelessWidget {
  const _BotonMinimizar({required this.alMinimizar, required this.color});

  final VoidCallback alMinimizar;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      // El lector de pantalla dice «Minimizar aviso», no «✕»; el tooltip es para
      // quien mantiene el dedo apretado.
      child: Semantics(
        // Su propio nodo: si no, el nombre se mezcla con el texto de la tarjeta y el
        // lector no llega a decir «Minimizar aviso, botón».
        container: true,
        button: true,
        label: TextosAvisoMapa.minimizarAviso,
        onTap: alMinimizar,
        excludeSemantics: true,
        child: IconButton(
          onPressed: alMinimizar,
          tooltip: TextosAvisoMapa.minimizarAviso,
          padding: EdgeInsets.zero,
          color: color,
          icon: Text('✕', style: TextStyle(fontSize: 15, color: color)),
        ),
      ),
    );
  }
}

/// El círculo de la insignia de las tarjetas: [fondo] liso con [glyph] adentro.
class _Insignia extends StatelessWidget {
  const _Insignia({
    required this.fondo,
    required this.colorGlyph,
    required this.glyph,
    this.tamano = 26,
    this.radio,
  });

  final Color fondo;
  final Color colorGlyph;
  final String glyph;
  final double tamano;

  /// Esquinas redondeadas en vez de círculo (la insignia «⇩» de 06C·07).
  final double? radio;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: tamano,
        height: tamano,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fondo,
          shape: radio == null ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: radio == null ? null : BorderRadius.circular(radio!),
        ),
        child: Text(
          glyph,
          style: TextStyle(
            fontSize: tamano <= 22 ? 12 : 14,
            fontWeight: FontWeight.w700,
            color: colorGlyph,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// [enEspera]: el botón está apagado porque trabaja, no porque no se pueda usar; se queda con el
/// texto en blanco pleno sobre el azul al 85 % (como `ConEspera.estiloDelBoton`), porque el apagado
/// de siempre (60 %) deja un texto que ya no se lee, y acá el texto dice qué pasa.
ButtonStyle _estiloPildora({
  required Color fondo,
  required Color texto,
  required FontWeight peso,
  BorderSide? borde,
  bool enEspera = false,
}) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
  shape: const WidgetStatePropertyAll(StadiumBorder()),
  side: borde == null ? null : WidgetStatePropertyAll(borde),
  backgroundColor: WidgetStateProperty.resolveWith(
    (estados) => estados.contains(WidgetState.disabled)
        ? fondo.withValues(alpha: enEspera ? .85 : .6)
        : fondo,
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (estados) =>
        estados.contains(WidgetState.disabled) && !enEspera ? texto.withValues(alpha: .6) : texto,
  ),
  textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: peso)),
);

/// 06C·05 — la tarjeta roja de «Sin conexión a internet».
class _TarjetaSinConexion extends ConsumerWidget {
  const _TarjetaSinConexion({
    required this.ambito,
    required this.alDescargar,
    required this.alActivarDatos,
    required this.alMinimizar,
    required this.abriendoAjustes,
  });

  final AmbitoTrabajo ambito;

  /// `null`: no se ofrece «Descargar mapa» (la app no sabe la ciudad y no hay dónde elegirla).
  final VoidCallback? alDescargar;
  final VoidCallback alActivarDatos;
  final VoidCallback? alMinimizar;
  final bool abriendoAjustes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final solicitud = ref.watch(solicitudMapaProvider(ambito));
    // iOS no deja abrir los ajustes de red desde la app: sin «Activar datos», y el cuerpo dice dónde
    // está el ajuste (#789).
    final puedeAbrirAjustes = ref.watch(puedeAbrirAjustesDelSistemaProvider);
    final cuerpo = alDescargar == null
        ? TextosAvisoMapa.sinConexionCuerpoSinCiudad
        : TextosAvisoMapa.sinConexionCuerpo;
    return _TarjetaAvisoMapa(
      key: ClavesAvisoMapa.sinConexion,
      fondo: context.colores.error,
      insignia: _Insignia(
        fondo: context.colores.tarjeta,
        colorGlyph: context.colores.error,
        glyph: '!',
      ),
      titulo: TextosAvisoMapa.sinConexionTitulo,
      cuerpo: puedeAbrirAjustes
          ? cuerpo
          : '$cuerpo ${RutasDeAjustesEnIos.datosMoviles} ${TextosAvisoMapa.paraActivarlos}',
      colorTitulo: context.colores.sobreNavy,
      colorCuerpo: context.colores.sobreNavy,
      pesoTitulo: FontWeight.w700,
      tamanoTitulo: 15.5,
      avance: _textoDelPedido(solicitud),
      falla: _textoDeFalla(solicitud.falla),
      alMinimizar: alMinimizar,
      minimizarFijo: alMinimizar != null,
      botones: [
        if (alDescargar != null)
          FilledButton(
            onPressed: solicitud.enMarcha ? null : alDescargar,
            style: _estiloPildora(
              fondo: context.colores.tarjeta,
              texto: context.colores.error,
              peso: FontWeight.w700,
            ),
            child: const Text(TextosAvisoMapa.descargarMapa, textAlign: TextAlign.center),
          ),
        if (puedeAbrirAjustes)
          OutlinedButton(
            onPressed: abriendoAjustes ? null : alActivarDatos,
            style: _estiloPildora(
              fondo: Colors.transparent,
              texto: context.colores.sobreNavy,
              peso: FontWeight.w600,
              borde: BorderSide(color: context.colores.sobreNavy, width: 1.5),
            ),
            child: const Text(TextosAvisoMapa.activarDatos, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

/// 06C·06 — la píldora roja que queda cuando se minimiza el aviso, mientras no haya conexión.
class _PildoraSinConexion extends ConsumerWidget {
  const _PildoraSinConexion({required this.ambito, required this.alPresionar})
    : super(key: ClavesAvisoMapa.pildora);

  final AmbitoTrabajo ambito;

  /// `null`: no se ofrece «Descargar mapa» (sin ciudad): la píldora solo avisa, no es un botón.
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alPresionar = this.alPresionar;
    if (alPresionar == null) return const _PildoraInformativa();
    final solicitud = ref.watch(solicitudMapaProvider(ambito));
    // La píldora no tiene lugar para el motivo de una falla ni para decir en qué está el pedido: sale
    // como aviso pasajero.
    ref.listen(solicitudMapaProvider(ambito).select((s) => s.falla), (_, falla) {
      final texto = _textoDeFalla(falla);
      if (texto != null) _avisarPasajero(context, texto);
    });
    ref.listen(solicitudMapaProvider(ambito).select(_textoDelPedido), (anterior, texto) {
      if (texto == null || texto == anterior) return;
      _avisarPasajero(context, texto);
    });
    // Con el pedido en marcha la píldora no pide otra descarga: el toque repite en qué está, así el
    // colportor que volvió a mirarla no se queda sin respuesta.
    final alTocar = solicitud.enMarcha
        ? () {
            final texto = _textoDelPedido(solicitud);
            if (texto != null) _avisarPasajero(context, texto);
          }
        : alPresionar;
    // El área de toque es de 48 y la píldora dibujada de 44, como en el canvas.
    return Semantics(
      liveRegion: true,
      container: true,
      button: true,
      // Siempre se puede tocar: sin pedido pide la descarga, con pedido repite en qué está.
      enabled: true,
      excludeSemantics: true,
      label: TextosAvisoMapa.pildoraSinConexion,
      onTap: alTocar,
      child: _CuerpoPildora(texto: TextosAvisoMapa.pildoraSinConexion, alTocar: alTocar),
    );
  }
}

/// La píldora roja de la vista 06 sin la ciudad: dice «Sin conexión» y nada más. No ofrece descargar
/// el mapa (no hay dónde elegir la ciudad) ni es un botón. La clave [ClavesAvisoMapa.pildora] la
/// lleva la [_PildoraSinConexion] que la contiene.
class _PildoraInformativa extends StatelessWidget {
  const _PildoraInformativa();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      excludeSemantics: true,
      label: TextosAvisoMapa.pildoraSinConexionSinCiudad,
      child: const _CuerpoPildora(texto: TextosAvisoMapa.pildoraSinConexionSinCiudad),
    );
  }
}

/// Lo que se ve de la píldora roja: la insignia «!» y el [texto]. Con [alTocar] responde al toque.
class _CuerpoPildora extends StatelessWidget {
  const _CuerpoPildora({required this.texto, this.alTocar});

  final String texto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Material(
          color: context.colores.error,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alTocar,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Insignia(
                      fondo: context.colores.tarjeta,
                      colorGlyph: context.colores.error,
                      glyph: '!',
                      tamano: 22,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        texto,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.colores.sobreNavy,
                        ),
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

/// 06C·07 — la tarjeta blanca de «Estás viendo el mapa con datos móviles».
class _TarjetaDatosMoviles extends ConsumerWidget {
  const _TarjetaDatosMoviles({
    required this.ambito,
    required this.megabytes,
    required this.alDescargar,
    required this.alDescartar,
  });

  final AmbitoTrabajo ambito;
  final int megabytes;
  final VoidCallback alDescargar;
  final VoidCallback alDescartar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final solicitud = ref.watch(solicitudMapaProvider(ambito));
    return _TarjetaAvisoMapa(
      key: ClavesAvisoMapa.datosMoviles,
      fondo: context.colores.tarjeta,
      borde: context.colores.bordeInput,
      insignia: _Insignia(
        fondo: context.colores.navy,
        colorGlyph: context.colores.sobreNavy,
        glyph: '⇩',
        radio: 7,
      ),
      titulo: TextosAvisoMapa.datosMovilesTitulo,
      cuerpo: TextosAvisoMapa.datosMovilesCuerpo,
      colorTitulo: context.colores.texto,
      colorCuerpo: context.colores.tinta,
      pesoTitulo: FontWeight.w600,
      tamanoTitulo: 15,
      avance: _textoDelPedido(solicitud),
      falla: _textoDeFalla(solicitud.falla),
      colorFalla: context.colores.error,
      botones: [
        FilledButton(
          onPressed: solicitud.enMarcha ? null : alDescargar,
          style: _estiloPildora(
            fondo: context.colores.navy,
            texto: context.colores.sobreNavy,
            peso: FontWeight.w600,
          ),
          child: Text(TextosAvisoMapa.descargarMapaConPeso(megabytes), textAlign: TextAlign.center),
        ),
        TextButton(
          onPressed: alDescartar,
          style: _estiloPildora(
            fondo: Colors.transparent,
            texto: context.colores.azul,
            peso: FontWeight.w600,
          ),
          child: const Text(TextosAvisoMapa.ahoraNo, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Con conexión y el mapa no carga: la forma no está en el canvas, así que usa la de 06C·07 (tarjeta
/// blanca) con la insignia roja de «!» del aviso de conexión y un solo botón. Fondo liso, sin gris.
class _TarjetaNoCarga extends StatelessWidget {
  const _TarjetaNoCarga({required this.alReintentar, required this.reintentando});

  final VoidCallback alReintentar;
  final bool reintentando;

  @override
  Widget build(BuildContext context) {
    return _TarjetaAvisoMapa(
      key: ClavesAvisoMapa.noCarga,
      fondo: context.colores.tarjeta,
      borde: context.colores.bordeInput,
      insignia: _Insignia(
        fondo: context.colores.error,
        colorGlyph: context.colores.sobreNavy,
        glyph: '!',
      ),
      titulo: TextosAvisoMapa.noCargaTitulo,
      cuerpo: TextosAvisoMapa.noCargaCuerpo,
      colorTitulo: context.colores.texto,
      colorCuerpo: context.colores.tinta,
      pesoTitulo: FontWeight.w600,
      tamanoTitulo: 15,
      botones: [
        // Mientras revisa sigue apagado (un doble toque es una sola prueba), pero dice qué pasa.
        FilledButton(
          onPressed: reintentando ? null : alReintentar,
          style: _estiloPildora(
            fondo: context.colores.navy,
            texto: context.colores.sobreNavy,
            peso: FontWeight.w600,
            enEspera: reintentando,
          ),
          child: reintentando
              ? const _RevisandoElMapa()
              : const Text(TextosAvisoMapa.reintentar, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// El mapa no se pudo dibujar (#780): la vista no pudo preparar lo que necesita o el mapa nativo no
/// avisó a tiempo que cargó. La misma tarjeta de «No pudimos cargar el mapa de esta ciudad» (blanca,
/// «!» roja, un botón), con su título y el cuerpo que dice qué hacer si «Reintentar» no alcanza.
///
/// La pone `MapaBase` encima del mapa, centrada en lo que queda a la vista. No tapa los toques fuera
/// de sí misma, y si no entra (un mapa chico, el texto grande) se desliza.
class AvisoMapaSinDibujar extends StatelessWidget {
  const AvisoMapaSinDibujar({super.key, required this.alReintentar});

  /// El ancho máximo de la tarjeta: en una pantalla ancha no se estira de lado a lado.
  static const anchoMaximo = 360.0;

  /// Con menos alto libre que esto (las vistas previas de 150 dp de las hojas de duplicados), la
  /// tarjeta no entra con su cuerpo: queda el título y «Reintentar», que dicen qué pasó y qué hacer
  /// (#789). Con más lugar lleva también «Si sigue sin verse, cerrá la app y abrila otra vez».
  static const altoParaElCuerpo = 200.0;

  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, restricciones) {
        final conCuerpo = restricciones.maxHeight >= altoParaElCuerpo;
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: anchoMaximo),
              child: SingleChildScrollView(
                child: _TarjetaAvisoMapa(
                  key: ClavesAvisoMapa.noSeDibuja,
                  fondo: context.colores.tarjeta,
                  borde: context.colores.bordeInput,
                  insignia: _Insignia(
                    fondo: context.colores.error,
                    colorGlyph: context.colores.sobreNavy,
                    glyph: '!',
                  ),
                  titulo: TextosAvisoMapa.noSeDibujaTitulo,
                  cuerpo: conCuerpo ? TextosAvisoMapa.noSeDibujaCuerpo : null,
                  colorTitulo: context.colores.texto,
                  colorCuerpo: context.colores.tinta,
                  pesoTitulo: FontWeight.w600,
                  tamanoTitulo: 15,
                  botones: [
                    FilledButton(
                      onPressed: alReintentar,
                      style: _estiloPildora(
                        fondo: context.colores.navy,
                        texto: context.colores.sobreNavy,
                        peso: FontWeight.w600,
                      ),
                      child: const Text(TextosAvisoMapa.reintentar, textAlign: TextAlign.center),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// «Cargando el mapa…» (#780): lo que se ve sobre el mapa mientras la vista prepara lo que necesita
/// o el mapa nativo tarda en dibujar, en vez de un color liso sin explicación. Un círculo girando y
/// el texto, con los colores de la tarjeta blanca; el lector de pantalla lo anuncia (región viva) y
/// el círculo no le suma nada. No recibe toques: el mapa de abajo sigue respondiendo.
class AvisoCargandoMapa extends StatelessWidget {
  const AvisoCargandoMapa({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: SingleChildScrollView(
            child: Semantics(
              liveRegion: true,
              container: true,
              child: Container(
                key: ClavesAvisoMapa.cargando,
                padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.colores.tarjeta,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: context.colores.bordeInput, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    ExcludeSemantics(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.colores.navy,
                          backgroundColor: context.colores.borde,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        TextosAvisoMapa.cargandoElMapa,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.colores.texto,
                        ),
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

/// Lo que dice «Reintentar» mientras trabaja: un círculo chico girando y «Revisando el mapa…», con
/// el mismo patrón que «Revisando la ubicación…» de la hoja de baja. El texto es una región viva:
/// el lector de pantalla lo anuncia al cambiar la etiqueta del botón (que sigue apagado, así que
/// dice «Revisando el mapa…, botón, deshabilitado»). El círculo no suma nada al lector. Si el texto
/// no entra (texto grande), baja de renglón entre palabras y el círculo se queda a su lado.
class _RevisandoElMapa extends StatelessWidget {
  const _RevisandoElMapa() : super(key: ClavesAvisoMapa.revisando);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.colores.sobreNavy,
              backgroundColor: context.colores.sobreNavy.withValues(alpha: .35),
            ),
          ),
        ),
        Flexible(
          child: Semantics(
            liveRegion: true,
            child: const Text(TextosAvisoMapa.revisandoElMapa, textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}
