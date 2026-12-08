import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/marca/logo_colportores.dart';
import '../../../agenda/presentation/pages/agenda_page.dart';
import '../../../auth/domain/entities/sesion.dart';
import '../../../auth/presentation/providers/avisos_zona_notifier.dart';
import '../../../auth/presentation/widgets/aviso_zona_banner.dart';
import '../../../auth/presentation/widgets/franja_copia_de_la_llave.dart';
import '../../../catalogo/presentation/formato_precios.dart' show TextosPrecios;
import '../../../catalogo/presentation/pages/precios_page.dart';
import '../../../configuracion/presentation/pages/configuracion_page.dart';
import '../../../cuenta/presentation/pages/cuenta_page.dart';
import '../../../jornada/presentation/pages/jornada_page.dart';
import '../../../mapa/presentation/pages/lista_ubicaciones_page.dart';
import '../../../mapa/presentation/pages/mapa_ubicaciones_page.dart';
import '../../../mapa/presentation/pages/modificar_ubicacion_page.dart'
    show UbicacionExistenteElegida;
import '../../../mapa/presentation/providers/mapa_ubicaciones_notifier.dart';
import '../../../mapa/presentation/providers/ubicacion_colportor_provider.dart';
import '../../../mapa/presentation/widgets/hoja_ubicacion.dart';
import '../../../notificaciones/presentation/widgets/aviso_notificaciones_apagadas.dart';
import '../../../notificaciones/presentation/widgets/campana_notificaciones.dart';
import '../../../respaldo/domain/entities/estado_respaldo_drive.dart';
import '../../../respaldo/presentation/providers/respaldo_drive_providers.dart';
import '../../../respaldo/presentation/textos_respaldo_drive.dart';
import '../../../respaldo/presentation/widgets/aviso_drive_en_hoy.dart';
import '../../../respaldo/presentation/widgets/aviso_sin_respaldo.dart';
import '../../../respaldo/presentation/widgets/hojas_drive.dart';
import '../../../tiles/presentation/widgets/hoja_sugerencia_mapa.dart';
import '../../../ventas/presentation/formato_entrega_diferida.dart' show TextosEntregaDiferida;
import '../../../ventas/presentation/pages/elegir_persona_para_vender_page.dart';
import '../../../ventas/presentation/pages/entregas_pendientes_page.dart';
import '../../../ventas/presentation/textos_elegir_persona.dart';
import '../providers/navegacion_inicio_provider.dart';
import '../widgets/barra_pestanas_inicio.dart';

export '../widgets/barra_pestanas_inicio.dart' show PestanaInicio;

/// Estructura de la app una vez con sesión: la marca, la campana de las notificaciones y el engranaje
/// de Configuración arriba, la barra inferior Hoy · Mapa · Lista · Agenda · Ventas · Cuenta abajo, y en el
/// medio la pestaña elegida.
///
/// "Hoy" es la jornada (HU-JOR-001/002), "Mapa" y "Lista" las ubicaciones del colportor sobre el mapa
/// y en una lista (HU-UBI-003 y HU-UBI-002), "Agenda" las visitas de los próximos días (HU-VIS-002) y
/// "Cuenta" la plata del colportor (HU-CTA-001). Ventas todavía no tiene pantalla: queda con
/// [PestanaProvisoria] («Esta sección llega pronto.») hasta que llegue su HU. El atrás
/// del sistema desde las pestañas vuelve a "Hoy", y desde
/// "Hoy" cierra la app (decisión de Cristian, 29/09). Las pestañas se mantienen vivas al cambiar (`IndexedStack`): no se pierde lo que el
/// colportor estaba haciendo en "Hoy", como la hora de inicio elegida.
///
/// La pestaña a la vista no vive acá sino en `navegacionInicioProvider` (#649): cualquier pantalla o
/// flujo le puede pedir «ir a la casa» (llevarla al mapa principal) sin conocer esta pantalla.
class InicioPage extends ConsumerStatefulWidget {
  const InicioPage({super.key, required this.sesion});

  final Sesion sesion;

  @override
  ConsumerState<InicioPage> createState() => _InicioPageState();
}

class _InicioPageState extends ConsumerState<InicioPage> {
  @override
  void initState() {
    super.initState();
    // La pestaña vive en `navegacionInicioProvider` (#649) y ese provider dura toda la sesión: una
    // pantalla principal nueva arranca en «Hoy», como siempre.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(navegacionInicioProvider.notifier).reiniciar();
    });
  }

  /// La pestaña a la vista la guarda el shell (`navegacionInicioProvider`), no esta pantalla: así las
  /// otras pestañas y los flujos le piden «llevame a esta casa en el mapa» (`irALaCasa`).
  void _ir(PestanaInicio pestana) => ref.read(navegacionInicioProvider.notifier).ir(pestana);

  /// «Activar GPS» de la Lista (#651): el permiso solo se pide desde el Mapa, así que lleva al
  /// colportor ahí y es el Mapa quien lo activa; nunca sale un diálogo sobre la Lista. Si todavía
  /// nadie pidió el GPS, al abrirse el Mapa lo lee y pide el permiso solo; si ya falló, «Activar GPS»
  /// lo manda al permiso o a los ajustes que correspondan.
  void _activarGpsEnElMapa() {
    final gps = ref.read(ubicacionColportorProvider.notifier);
    final yaPedido = ref.read(ubicacionColportorProvider).gps != EstadoGpsLista.sinPedir;
    _ir(PestanaInicio.mapa);
    if (yaPedido) unawaited(gps.activarGps());
  }

  /// Evita abrir dos veces la hoja de una ubicación con dos toques seguidos en una fila de la Lista.
  var _abriendoUbicacion = false;

  /// «›» de una fila de edificio o negocio de la Lista (HU-UBI-007): la hoja de la ubicación con sus
  /// deptos (vista 11). Una casa abre la hoja de la casa (vista 39, C·01). Si desde la edición el aviso de duplicado
  /// manda a otra ubicación, se abre la hoja de esa otra. Lo demás que pase en la edición (cambios,
  /// baja) la Lista lo ve sola al releer.
  Future<void> _abrirUbicacion(String ubicacionId, double? distanciaMetros) async {
    if (_abriendoUbicacion) return;
    _abriendoUbicacion = true;
    try {
      var id = ubicacionId;
      var distancia = distanciaMetros;
      while (mounted) {
        final salida = await mostrarHojaUbicacion(
          context,
          colportorId: widget.sesion.usuarioId,
          ubicacionId: id,
          distanciaMetros: distancia,
        );
        if (salida is! UbicacionExistenteElegida) break;
        id = salida.ubicacionId;
        // La distancia era la de la otra ubicación: de esta no se conoce desde acá.
        distancia = null;
      }
    } finally {
      _abriendoUbicacion = false;
    }
  }

  /// Evita abrir dos veces «Precios» con dos toques seguidos.
  var _abriendoPrecios = false;

  /// «Precios» (vista 26, HU-CAT-006), desde la pestaña Ventas. Como Configuración, devuelve la
  /// pestaña elegida en su barra inferior, o `null` con «volver».
  Future<void> _abrirPrecios() async {
    if (_abriendoPrecios) return;
    _abriendoPrecios = true;
    try {
      final pestana = await Navigator.of(
        context,
      ).push(PreciosPage.ruta(colportorId: widget.sesion.usuarioId));
      if (pestana != null && mounted) _ir(pestana);
    } finally {
      _abriendoPrecios = false;
    }
  }

  /// Evita abrir dos veces «¿A quién le vendés?» con dos toques seguidos en «+ Registrar venta».
  var _abriendoVenta = false;

  /// «+ Registrar venta» (HU-VEN-001, #546), desde la pestaña Ventas: elige a la persona y abre la
  /// venta. Devuelve la pestaña elegida (si no hay personas, «Ir al mapa»), o `null` al terminar o
  /// con «volver».
  Future<void> _registrarVenta() async {
    if (_abriendoVenta) return;
    _abriendoVenta = true;
    try {
      final pestana = await Navigator.of(
        context,
      ).push(ElegirPersonaParaVenderPage.ruta(colportorId: widget.sesion.usuarioId));
      if (pestana != null && mounted) _ir(pestana);
    } finally {
      _abriendoVenta = false;
    }
  }

  /// Evita abrir dos veces «Entregas pendientes» con dos toques seguidos.
  var _abriendoEntregas = false;

  /// «Entregas pendientes» (vista 27, 27C·02, HU-VEN-003), desde la pestaña Ventas. Como «Precios»,
  /// devuelve la pestaña elegida en su barra inferior, o `null` con «volver».
  Future<void> _abrirEntregas() async {
    if (_abriendoEntregas) return;
    _abriendoEntregas = true;
    try {
      final pestana = await Navigator.of(
        context,
      ).push(EntregasPendientesPage.ruta(colportorId: widget.sesion.usuarioId));
      if (pestana != null && mounted) _ir(pestana);
    } finally {
      _abriendoEntregas = false;
    }
  }

  /// Evita abrir dos veces la hoja de otra cuenta con dos toques seguidos en «Elegir cuenta».
  var _abriendoOtraCuenta = false;

  /// «Elegir cuenta» de la franja del Drive (otra cuenta de Google por confirmar): la misma hoja que
  /// la fila «Cuenta Drive» de Configuración, y lo que avisa al volver.
  Future<void> _elegirCuentaDrive() async {
    final estado = ref.read(estadoRespaldoDriveProvider).value;
    if (_abriendoOtraCuenta || estado is! DriveCuentaPorConfirmar) return;
    _abriendoOtraCuenta = true;
    try {
      final salida = await mostrarHojaOtraCuentaDrive(context, cuenta: estado);
      final aviso = avisoDeOtraCuenta(salida);
      if (!mounted || aviso == null) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(key: Key(aviso.clave), content: Text(aviso.texto)));
    } finally {
      _abriendoOtraCuenta = false;
    }
  }

  /// Evita abrir dos veces Configuración con dos toques seguidos (el engranaje y la franja del Drive).
  var _abriendoConfiguracion = false;

  /// Configuración devuelve la pestaña elegida en su barra inferior (vista 16), o `null` si se
  /// salió con "volver".
  Future<void> _abrirConfiguracion() async {
    if (_abriendoConfiguracion) return;
    _abriendoConfiguracion = true;
    try {
      final pestana = await Navigator.of(context).push(ConfiguracionPage.ruta());
      if (pestana != null && mounted) _ir(pestana);
    } finally {
      _abriendoConfiguracion = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final actual = ref.watch(navegacionInicioProvider.select((n) => n.actual));
    // Con la vista previa del mapa abierta el atrás es de ella (la cierra, como su ✕): la pantalla
    // principal no vuelve a «Hoy». Flutter avisa a todos los `PopScope` de la ruta, así que no
    // alcanza con que el del mapa también atienda: esta pantalla tiene que saber, al construirse y
    // no al atender el atrás (el del mapa ya pudo haber cerrado la vista previa), que no le toca.
    final mapaConVistaPrevia =
        actual == PestanaInicio.mapa &&
        ref.watch(
          mapaUbicacionesProvider(
            widget.sesion.usuarioId,
          ).select((estado) => estado.hayVistaPrevia),
        );
    return PopScope(
      canPop: actual == PestanaInicio.hoy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !mapaConVistaPrevia) _ir(PestanaInicio.hoy);
      },
      child: _LectorTeclado(child: _scaffold(context, actual)),
    );
  }

  Widget _scaffold(BuildContext context, PestanaInicio actual) {
    final theme = Theme.of(context);
    final esquema = theme.colorScheme;

    return Scaffold(
      key: const Key('inicio_principal'),
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        foregroundColor: esquema.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleSpacing: 26,
        // El logo de la marca (#795), a su tamaño mínimo: la barra mide 56 y deja más que la zona de
        // respeto (1x = 10,6) arriba y abajo.
        title: const Align(
          alignment: Alignment.centerLeft,
          child: LogoColportores(alto: ReglasDeMarca.altoMinimo),
        ),
        actions: [
          // El centro de notificaciones (HU-NOT-005, 24C·01), con el número de avisos sin leer.
          const CampanaNotificaciones(),
          // Cerrar sesión (con confirmación) y borrar datos viven en Configuración (HU-AUTH-006/010).
          _EngranajeDeConfiguracion(alTocar: () => unawaited(_abrirConfiguracion())),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // La franja de avisos tiene un tope conjunto (QA #185): con texto grande y varios avisos a la
          // vez, la pestaña de abajo (la acción principal de Hoy) seguía quedando sin lugar. Pasado el
          // tope, la franja se desplaza sola y deja el resto a la pestaña.
          _FranjaDeAvisos(
            children: [
              // La copia de la llave de la DB falta o está dañada (vista 13, 13C·01, HU-AUTH-009): pide
              // la contraseña para rehacerla, sin bloquear nada. Solo en Hoy; con el teclado abierto
              // gana el campo.
              if (actual == PestanaInicio.hoy) const _FranjaCopiaDeLaLlave(),
              // El respaldo en Drive dejó de hacerse (16F·01 a 16F·04, #550): va primero porque avisa
              // de datos sin copia. Solo en Hoy; con el teclado abierto gana el campo.
              if (actual == PestanaInicio.hoy)
                _AvisoDriveEnHoy(
                  alAbrirConfiguracion: () => unawaited(_abrirConfiguracion()),
                  alElegirCuenta: () => unawaited(_elegirCuentaDrive()),
                ),
              // El aviso de zona (HU-CAM-006, #251) va arriba de la pestaña, en cualquiera de ellas.
              _AvisosDeZona(colportorId: widget.sesion.usuarioId),
              // Más de 7 días sin un respaldo exitoso (HU-SYNC-005): sin nada que avisar no ocupa
              // lugar. Solo en Hoy (decisión del 29/10); con el teclado abierto gana el campo.
              if (actual == PestanaInicio.hoy) const _AvisoSinRespaldo(),
              // El aviso de las notificaciones apagadas (HU-NOT-001, 24A·03) es de Hoy.
              if (actual == PestanaInicio.hoy) const _AvisoNotificaciones(),
            ],
          ),
          // La sugerencia de bajar el mapa de la zona nueva (vista 35, 35-10, HU-SYNC-010): no dibuja
          // nada, abre su hoja cuando corresponde.
          SugerenciaMapaZona(colportorId: widget.sesion.usuarioId),
          Expanded(
            child: IndexedStack(
              index: actual.index,
              children: [
                JornadaPage(sesion: widget.sesion, onAbrirMapa: () => _ir(PestanaInicio.mapa)),
                for (final pestana in PestanaInicio.values.skip(1))
                  switch (pestana) {
                    // El mapa de ubicaciones (HU-UBI-003, #199) y la lista (HU-UBI-002, #196). El GPS se
                    // pide al abrir la pestaña, no antes.
                    PestanaInicio.mapa => MapaUbicacionesPage(
                      key: Key('pestana_${pestana.name}'),
                      colportorId: widget.sesion.usuarioId,
                      activa: actual == PestanaInicio.mapa,
                    ),
                    PestanaInicio.lista => ListaUbicacionesPage(
                      key: Key('pestana_${pestana.name}'),
                      colportorId: widget.sesion.usuarioId,
                      activa: actual == PestanaInicio.lista,
                      casaAbreSuHoja: true,
                      alActivarGps: _activarGpsEnElMapa,
                      alAbrirUbicacion: (id, distancia) =>
                          unawaited(_abrirUbicacion(id, distancia)),
                    ),
                    // La agenda de hoy y los próximos 7 días (HU-VIS-002, vista 23B).
                    PestanaInicio.agenda => AgendaPage(
                      key: Key('pestana_${pestana.name}'),
                      colportorId: widget.sesion.usuarioId,
                      activa: actual == PestanaInicio.agenda,
                    ),
                    // Mi Cuenta (HU-CTA-001, vista 33A): las cifras de la plata, con la diferencia contra
                    // la semana pasada.
                    PestanaInicio.cuenta => CuentaPage(
                      key: Key('pestana_${pestana.name}'),
                      colportorId: widget.sesion.usuarioId,
                      activa: actual == PestanaInicio.cuenta,
                    ),
                    // Ventas todavía no tiene su pantalla: por ahora lleva a «Precios» (vista 26) y a
                    // «Entregas pendientes» (vista 27, grupo C).
                    PestanaInicio.ventas => PestanaProvisoria(
                      key: Key('pestana_${pestana.name}'),
                      pestana: pestana,
                      alRegistrarVenta: () => unawaited(_registrarVenta()),
                      alAbrirPrecios: () => unawaited(_abrirPrecios()),
                      alAbrirEntregas: () => unawaited(_abrirEntregas()),
                    ),
                    _ => PestanaProvisoria(key: Key('pestana_${pestana.name}'), pestana: pestana),
                  },
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraPestanasInicio(seleccionada: actual, onSeleccionar: _ir),
    );
  }
}

/// Los avisos de Inicio, juntos, con un tope de alto conjunto (QA #185).
///
/// Cada aviso puede ocupar mucho con el texto al 200 %; todos a la vez dejaban 12 dp a la pestaña de
/// abajo y «Iniciar jornada» no se alcanzaba hasta cerrar uno. Sin avisos no ocupa lugar; con pocos,
/// tampoco pasa del tope; pasado el tope, la franja se desplaza sola.
class _FranjaDeAvisos extends StatelessWidget {
  const _FranjaDeAvisos({required this.children});

  /// Qué parte de la pantalla puede tomar la franja entera.
  static const fraccionMaxima = 0.4;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tope = MediaQuery.sizeOf(context).height * fraccionMaxima;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: tope),
      child: SingleChildScrollView(
        key: const Key('inicio_franja_avisos'),
        child: Column(children: children),
      ),
    );
  }
}

/// Los avisos de zona pendientes (HU-CAM-006, #251). Es un widget aparte para que un aviso nuevo, o
/// uno cerrado, reconstruya solo esta franja y no la pestaña de abajo.
class _AvisosDeZona extends ConsumerWidget {
  const _AvisosDeZona({required this.colportorId});

  final String colportorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = avisosZonaProvider(colportorId);
    // Se mira siempre, aunque la franja se oculte: así el estado de los avisos (y lo cerrado en la
    // sesión) no se pierde mientras el teclado está abierto.
    final avisos = ref.watch(provider);
    // Con el teclado abierto gana el campo que se escribe (precedente: #322): la franja se oculta y
    // vuelve sola al cerrarlo. El aviso sigue pendiente; solo «Entendido» lo anota como avisado.
    if (_EstadoTeclado.abiertoEn(context)) return const SizedBox.shrink();
    return AvisosZonaPendientes(
      avisos: avisos,
      onCerrar: (aviso) => unawaited(ref.read(provider.notifier).cerrar(aviso)),
    );
  }
}

/// El aviso de las notificaciones apagadas (HU-NOT-001, 24A·03). Con el teclado abierto gana el campo
/// que se escribe, como con los avisos de zona: se oculta y vuelve al cerrarlo.
class _AvisoNotificaciones extends StatelessWidget {
  const _AvisoNotificaciones();

  @override
  Widget build(BuildContext context) {
    if (_EstadoTeclado.abiertoEn(context)) return const SizedBox.shrink();
    return const AvisoNotificacionesApagadas();
  }
}

/// La franja de la copia de la llave (vista 13, 13C·01). Con el teclado abierto no se dibuja, como
/// los demás avisos, pero sigue montada (ver `FranjaCopiaDeLaLlave.visible`).
class _FranjaCopiaDeLaLlave extends StatelessWidget {
  const _FranjaCopiaDeLaLlave();

  @override
  Widget build(BuildContext context) =>
      FranjaCopiaDeLaLlave(visible: !_EstadoTeclado.abiertoEn(context));
}

/// La franja del Drive de Hoy (16F, #550). Con el teclado abierto gana el campo que se escribe, como
/// con los demás avisos: se oculta y vuelve al cerrarlo.
class _AvisoDriveEnHoy extends StatelessWidget {
  const _AvisoDriveEnHoy({required this.alAbrirConfiguracion, required this.alElegirCuenta});

  final VoidCallback alAbrirConfiguracion;
  final VoidCallback alElegirCuenta;

  @override
  Widget build(BuildContext context) {
    if (_EstadoTeclado.abiertoEn(context)) return const SizedBox.shrink();
    return AvisoDriveEnHoy(
      alAbrirConfiguracion: alAbrirConfiguracion,
      alElegirCuenta: alElegirCuenta,
    );
  }
}

/// El engranaje de Configuración. Con la franja del Drive oculta hasta mañana y el problema todavía
/// ahí, lleva la marca roja (16F·04): la persona sabe que algo sigue pendiente sin la franja.
class _EngranajeDeConfiguracion extends ConsumerWidget {
  const _EngranajeDeConfiguracion({required this.alTocar});

  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conMarca = leerFranjaDriveEnHoy(ref).marca;
    const engranaje = Icon(Icons.settings_outlined);
    return IconButton(
      key: const Key('inicio_configuracion'),
      tooltip: conMarca ? TextosRespaldoDrive.configuracionConAviso : 'Configuración',
      icon: conMarca
          ? Badge(
              key: const Key('inicio_configuracion_marca'),
              label: const Text('!'),
              backgroundColor: Theme.of(context).colorScheme.error,
              child: engranaje,
            )
          : engranaje,
      onPressed: alTocar,
    );
  }
}

/// El aviso de más de 7 días sin respaldo (HU-SYNC-005). Con el teclado abierto gana el campo que se
/// escribe, como con los demás avisos: se oculta y vuelve al cerrarlo.
class _AvisoSinRespaldo extends StatelessWidget {
  const _AvisoSinRespaldo();

  @override
  Widget build(BuildContext context) {
    if (_EstadoTeclado.abiertoEn(context)) return const SizedBox.shrink();
    return const AvisoSinRespaldo();
  }
}

/// Le dice a la franja de avisos si el teclado está abierto. Se lee arriba del `Scaffold` porque el
/// `MediaQuery` de su cuerpo ya viene sin el alto del teclado (el `Scaffold` lo descuenta al
/// redimensionarse). [child] llega armado de afuera: mientras el teclado se anima no se reconstruye
/// nada más que lo que depende de «abierto o cerrado».
class _LectorTeclado extends StatelessWidget {
  const _LectorTeclado({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _EstadoTeclado(abierto: MediaQuery.viewInsetsOf(context).bottom > 0, child: child);
}

class _EstadoTeclado extends InheritedWidget {
  const _EstadoTeclado({required this.abierto, required super.child});

  final bool abierto;

  static bool abiertoEn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EstadoTeclado>()?.abierto ?? false;

  @override
  bool updateShouldNotify(_EstadoTeclado oldWidget) => abierto != oldWidget.abierto;
}

/// Pantalla de una pestaña cuya HU todavía no está: el ícono de la sección y «Esta sección llega
/// pronto.», sin contenido inventado. Se reemplaza en el issue de cada HU.
class PestanaProvisoria extends StatelessWidget {
  const PestanaProvisoria({
    super.key,
    required this.pestana,
    this.alRegistrarVenta,
    this.alAbrirPrecios,
    this.alAbrirEntregas,
  });

  final PestanaInicio pestana;

  /// Solo Ventas: «+ Registrar venta» (vista 27, `00 Navegacion`: Ventas → 27A·01). Abre la lista para
  /// elegir a la persona. `null`: sin botón.
  final VoidCallback? alRegistrarVenta;

  /// Solo Ventas: abre la consulta de precios (vista 26, «Ventas → Precios»), que es lo único que
  /// tiene esa pestaña hasta que llegue su pantalla (vista 27). `null`: sin botón.
  final VoidCallback? alAbrirPrecios;

  /// Solo Ventas: abre «Entregas pendientes» (vista 27, grupo C). `null`: sin botón.
  final VoidCallback? alAbrirEntregas;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: pestana.etiqueta,
      container: true,
      child: Center(
        // Con Ventas lleva tres botones: con la letra grande en un teléfono chico no entran sin scroll.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              ExcludeSemantics(
                child: Icon(pestana.icono, size: 48, color: theme.colorScheme.primary),
              ),
              Text(
                'Esta sección llega pronto.',
                key: const Key('pestana_pronto'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (alRegistrarVenta != null)
                FilledButton(
                  key: const Key('ventas_registrar'),
                  onPressed: alRegistrarVenta,
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text(TextosElegirPersona.registrarVenta),
                ),
              if (alAbrirPrecios != null)
                OutlinedButton(
                  key: const Key('ventas_precios'),
                  onPressed: alAbrirPrecios,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text(TextosPrecios.titulo),
                ),
              if (alAbrirEntregas != null)
                OutlinedButton(
                  key: const Key('ventas_entregas'),
                  onPressed: alAbrirEntregas,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text(TextosEntregaDiferida.tituloPendientes),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
