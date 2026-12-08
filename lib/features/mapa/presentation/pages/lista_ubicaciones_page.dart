import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../../auth/presentation/widgets/aviso_modulo_bloqueado.dart';
import '../../domain/entities/consulta_lista_ubicaciones.dart';
import '../../domain/entities/estado_casa.dart';
import '../../domain/entities/lista_ubicaciones.dart';
import '../../domain/entities/resultado_baja_ubicacion.dart';
import '../../domain/entities/ubicacion.dart';
import '../../domain/usecases/baja_ubicacion_use_cases.dart';
import '../formato_lista_ubicaciones.dart';
import '../formato_ubicaciones.dart';
import '../providers/baja_ubicacion_providers.dart';
import '../providers/duplicados_providers.dart';
import '../providers/fuera_del_area_providers.dart' show idsFueraDelAreaProvider;
import '../providers/lista_ubicaciones_notifier.dart';
import '../providers/lista_ubicaciones_providers.dart';
import '../providers/personas_providers.dart' show lectorUltimaVisitaDeLaUbicacionProvider;
import '../providers/ubicacion_colportor_provider.dart';
import '../providers/uniones_pendientes_notifier.dart';
import '../textos_personas.dart' show FormatoPersonas;
import '../widgets/aviso_con_deshacer.dart';
import '../widgets/hoja_filtros_lista.dart';
import '../widgets/hoja_reactivar.dart';
import '../widgets/mostrar_hoja_casa.dart';
import '../widgets/piezas_alta.dart' show AvisoAlta, EnlaceAlta;
import '../widgets/piezas_lista_ubicaciones.dart';
import '../widgets/textos_posibles_duplicados.dart';
import 'alta_ubicacion_page.dart';
import 'posibles_duplicados_page.dart';

/// Los textos de la pantalla que el canvas no dibuja (el vacío, el «sin resultados» y el error de
/// lectura). Los del canvas están en cada widget.
abstract final class TextosListaUbicaciones {
  static const titulo = 'Ubicaciones';
  static const buscar = 'Buscar por calle y número';
  static const registrarPrimera = 'Registrar tu primera ubicación';
  static const vacioTitulo = 'Todavía no registraste ubicaciones';
  static const vacioCuerpo =
      'Las casas, los negocios y los edificios que registres aparecen acá y también en el mapa.';
  static const registrarUna = 'Registrar una ubicación';
  static const soloBajasTitulo = 'No tenés ubicaciones activas';
  static const soloBajasCuerpo = 'Las que están dadas de baja se ven con «Mostrar bajas».';
  static const mostrarBajas = 'Mostrar bajas';
  static const sinResultadosTitulo = 'Sin resultados';
  static const sinResultadosCuerpo = 'Ninguna ubicación cumple los filtros o la búsqueda.';
  static const limpiarFiltros = 'Limpiar filtros';
  static const errorLectura = 'No pudimos leer tus ubicaciones.';
  static const reintentar = 'Reintentar';
  static const cargando = 'Cargando ubicaciones';
  static const cargandoMas = 'Cargando 50 más…';
  static const nueva = 'Nueva';
}

/// Qué se hace al abrir una ubicación de la Lista: su `id` y la distancia que muestra su fila (la
/// hoja de la ubicación dice «EDIFICIO · A 25 M» igual que desde el mapa), o `null` sin GPS.
typedef AlAbrirUbicacion = void Function(String ubicacionId, double? distanciaMetros);

/// La pestaña «Lista» (vista 05, HU-UBI-002): las ubicaciones del colportor con filtros combinables,
/// contadores, orden por cercanía, «Mostrar bajas», buscador y carga de a 50.
///
/// Vive dentro de la pantalla principal (`IndexedStack`): [activa] dice si la pestaña está a la
/// vista. El GPS no es de esta pestaña: lo lee de `ubicacionColportorProvider`, que solo el mapa pide.
class ListaUbicacionesPage extends ConsumerStatefulWidget {
  const ListaUbicacionesPage({
    super.key,
    required this.colportorId,
    this.activa = true,
    this.alAbrirUbicacion,
    this.casaAbreSuHoja = false,
    this.alRegistrar,
    this.alRevisarDuplicados,
    this.paraElegir = false,
    this.alActivarGps,
  });

  /// UUID del colportor con la sesión iniciada: la lista es «las que registré».
  final String colportorId;

  /// La pestaña está a la vista.
  final bool activa;

  /// Qué pasa al tocar una fila. Por defecto abre la hoja de la casa, «la misma que en el mapa»
  /// (vista 39, C·01); una pantalla de destino propia (las ubicaciones del espacio, vista 11) la
  /// reemplaza.
  final AlAbrirUbicacion? alAbrirUbicacion;

  /// Con [alAbrirUbicacion], una casa abre igual la hoja de la casa (vista 39, C·01) y el destino queda
  /// para lo que puede tener deptos (edificio y negocio): una casa no tiene espacios que gestionar, y la
  /// hoja de la ubicación (vista 11) solo le mostraría «Editar casa».
  final bool casaAbreSuHoja;

  /// Cómo se abre el alta («Nueva» y «Registrar tu primera ubicación»). Por defecto abre
  /// `AltaUbicacionPage`; un test lo reemplaza.
  final Future<void> Function()? alRegistrar;

  /// Cómo se abre «Posibles duplicados» desde el aviso «N posibles duplicados · Revisar». Por defecto
  /// abre `PosiblesDuplicadosPage`; un test lo reemplaza.
  final Future<void> Function()? alRevisarDuplicados;

  /// La lista hace de selector (el de la casa de «+ Agendar», #568): tiene su estado propio, aparte
  /// del de la pestaña Lista, que sigue viva debajo con su búsqueda y sus filtros.
  final bool paraElegir;

  /// «Activar GPS»: lleva al colportor a la pestaña Mapa, que es la única que pide el permiso (#651);
  /// nunca sale un diálogo sobre la Lista. Sin esto (la Lista de «+ Agendar», sin Mapa al lado) el
  /// chip solo informa.
  final VoidCallback? alActivarGps;

  /// La clave del estado de esta lista.
  String get clave =>
      paraElegir ? ListaUbicacionesNotifier.claveDeSeleccion(colportorId) : colportorId;

  @override
  ConsumerState<ListaUbicacionesPage> createState() => _ListaUbicacionesPageState();
}

class _ListaUbicacionesPageState extends ConsumerState<ListaUbicacionesPage>
    with WidgetsBindingObserver {
  final _busqueda = TextEditingController();
  final _desplazamiento = ScrollController();
  Timer? _espera;

  /// Una sola hoja de filtros y una sola alta a la vez: un segundo toque no abre otra encima.
  var _abriendoHoja = false;

  /// La baja sobre la que está abierta la hoja de «Reactivar»: su fila va resaltada (vista 09·03).
  String? _reactivandoId;
  var _abriendoAlta = false;
  var _abriendoDuplicados = false;

  /// Una sola hoja de la casa a la vez: un segundo toque (o dos filas seguidas) no abre otra encima.
  var _abriendoCasa = false;

  ListaUbicacionesNotifier get _notificador =>
      ref.read(listaUbicacionesProvider(widget.clave).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _espera?.cancel();
    _busqueda.dispose();
    _desplazamiento.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // Volvió de los ajustes del sistema: si estaba sin GPS, se vuelve a intentar.
    if (estado == AppLifecycleState.resumed && widget.activa) {
      unawaited(ref.read(ubicacionColportorProvider.notifier).reintentarGpsSiHaceFalta());
    }
  }

  void _alEscribir(String texto) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _notificador.buscar(texto);
    });
  }

  void _buscarYa(String texto) {
    _espera?.cancel();
    _notificador.buscar(texto);
  }

  Future<void> _abrirFiltros(ListaUbicacionesState estado) async {
    if (_abriendoHoja) return;
    _abriendoHoja = true;
    try {
      final elegidos = await mostrarHojaFiltrosLista(
        context,
        colportorId: widget.colportorId,
        actuales: estado.filtros,
        posicion: estado.posicion,
      );
      if (elegidos == null || !mounted) return;
      _notificador.aplicar(
        tipos: elegidos.tipos,
        estados: elegidos.estados,
        ciudadId: elegidos.ciudadId,
        proximidad: elegidos.proximidad,
        incluirBajas: elegidos.incluirBajas,
      );
    } finally {
      _abriendoHoja = false;
    }
  }

  Future<void> _abrirOrden(ListaUbicacionesState estado, OrdenListaUbicaciones actual) async {
    if (_abriendoHoja) return;
    _abriendoHoja = true;
    try {
      final elegido = await mostrarHojaOrdenLista(
        context,
        actual: actual,
        hayGps: estado.posicion != null,
      );
      if (elegido != null && mounted) _notificador.ordenar(elegido);
    } finally {
      _abriendoHoja = false;
    }
  }

  /// La distancia que muestra la fila de esa ubicación en la Lista, si está cargada y se conoce.
  double? _distanciaDe(String ubicacionId) {
    for (final item
        in ref.read(listaUbicacionesProvider(widget.clave)).lista?.items ??
            const <ItemListaUbicacion>[]) {
      if (item.ubicacion.id == ubicacionId) return item.distanciaMetros;
    }
    return null;
  }

  /// Tocar una fila (vista 05): se abre la hoja de la casa de la vista 39, o el destino que se pasó en
  /// [ListaUbicacionesPage.alAbrirUbicacion]. Una casa dada de baja se abre igual, para ver lo que
  /// pasó; su «Reactivar» es el de la fila.
  Future<void> _abrirCasa(ItemListaUbicacion item) async {
    final destino = widget.alAbrirUbicacion;
    if (destino != null && !_laCasaAbreSuHoja(item)) {
      destino(item.ubicacion.id, item.distanciaMetros);
      return;
    }
    if (_abriendoCasa) return;
    _abriendoCasa = true;
    try {
      await _mostrarHojaCasa(item);
    } finally {
      _abriendoCasa = false;
    }
  }

  bool _laCasaAbreSuHoja(ItemListaUbicacion item) =>
      widget.casaAbreSuHoja && item.ubicacion.tipo == TipoUbicacion.casa;

  Future<void> _mostrarHojaCasa(ItemListaUbicacion item) => mostrarHojaCasa(
    context,
    colportorId: widget.colportorId,
    item: item,
    alReactivar: _reactivar,
    // «Abrir la existente» desde «Editar casa» (#652): la hoja de esa otra ubicación.
    alAbrirOtra: _abrirLaExistente,
  );

  /// «Abrir la existente» del aviso de un duplicado: la hoja de esa ubicación, que es la de la casa si
  /// es una casa y [ListaUbicacionesPage.casaAbreSuHoja]. No pasa por la guarda de [_abrirCasa]: se
  /// llega desde la hoja de otra casa, que todavía se está cerrando.
  void _abrirLaExistente(String ubicacionId) {
    for (final item
        in ref.read(listaUbicacionesProvider(widget.colportorId)).lista?.items ??
            const <ItemListaUbicacion>[]) {
      if (item.ubicacion.id == ubicacionId && _laCasaAbreSuHoja(item)) {
        unawaited(_mostrarHojaCasa(item));
        return;
      }
    }
    widget.alAbrirUbicacion?.call(ubicacionId, _distanciaDe(ubicacionId));
  }

  /// «Reactivar» una baja (vista 09·03) y, ya reactivada, el aviso con «Deshacer» (09·04). Si la baja
  /// choca con otra casa activa (D1), la hoja lo dice y ofrece «Abrir la existente» solo si la Lista
  /// tiene a dónde abrirla ([ListaUbicacionesPage.alAbrirUbicacion]).
  Future<void> _reactivar(ItemListaUbicacion item) async {
    if (_abriendoHoja) return;
    _abriendoHoja = true;
    setState(() => _reactivandoId = item.ubicacion.id);
    SalidaHojaReactivar? salida;
    try {
      final ultimaVisita = await _ultimaVisitaDe(item.ubicacion.id);
      if (!mounted) return;
      salida = await mostrarHojaReactivar(
        context,
        colportorId: widget.colportorId,
        item: item,
        ultimaVisita: ultimaVisita,
        ofreceAbrirExistente: widget.alAbrirUbicacion != null,
      );
    } finally {
      _abriendoHoja = false;
      if (mounted) setState(() => _reactivandoId = null);
    }
    if (!mounted) return;
    switch (salida) {
      case ReactivacionRealizada(:final ubicacion):
        _avisarReactivada(ubicacion, item.motivoBaja);
      case AbrirExistenteElegida(:final ubicacionId):
        _abrirLaExistente(ubicacionId);
      case null:
        break;
    }
  }

  /// El renglón «Última visita» de «Reactivar» («No contestó · 02/09»), o `null` si la ubicación no
  /// tiene ninguna visita o no se pudo leer: el renglón no se dibuja, nunca se inventa (HU-UBI-005).
  Future<String?> _ultimaVisitaDe(String ubicacionId) async {
    try {
      final ultima = await ref.read(lectorUltimaVisitaDeLaUbicacionProvider).de(ubicacionId);
      return ultima == null ? null : FormatoPersonas.ultimaVisita(ultima);
    } on Object {
      return null;
    }
  }

  /// El aviso de la vista 09·04: «Av. Italia 1240 reactivada. Vuelve a aparecer en el mapa.» con
  /// «Deshacer», que dura 8 s. «Deshacer» vuelve a dar de baja con el mismo motivo; si no se puede,
  /// lo dice (y la baja se hace desde Editar).
  ///
  /// El aviso de una reactivación nueva reemplaza al anterior (cada «Deshacer» es de su ubicación). El
  /// caso de uso y el mensajero se toman acá, no al tocar «Deshacer»: la pestaña puede haberse ido.
  void _avisarReactivada(Ubicacion reactivada, String? motivo) {
    final mensajero = ScaffoldMessenger.maybeOf(context);
    if (mensajero == null) return;
    final darDeBaja = ref.read(darDeBajaUbicacionUseCaseProvider);
    final direccion = FormatoUbicaciones.direccion(reactivada);
    final mediaQuery = MediaQuery.of(context);
    mostrarAvisoConDeshacer(
      mensajero,
      mediaQuery: mediaQuery,
      texto: TextosReactivar.reactivada(direccion),
      etiquetaDeshacer: TextosReactivar.deshacer,
      duracion: TextosReactivar.duracionDeshacer,
      alDeshacer: () => unawaited(_deshacer(mensajero, darDeBaja, reactivada, motivo)),
    );
  }

  Future<void> _deshacer(
    ScaffoldMessengerState mensajero,
    DarDeBajaUbicacionUseCase darDeBaja,
    Ubicacion reactivada,
    String? motivo,
  ) async {
    var deshecha = false;
    try {
      final r = await darDeBaja(
        DarDeBajaUbicacionParams(
          id: reactivada.id,
          baseUpdatedAt: reactivada.auditoria.updatedAt,
          motivo: motivo,
          // Ya estuvo de baja: no se vuelve a preguntar por las visitas pendientes.
          confirmaPendientes: true,
        ),
      );
      deshecha = r.fold(
        (_) => false,
        (resultado) => resultado is UbicacionDadaDeBaja || resultado is BajaSinCambios,
      );
    } on Object {
      // Cualquier falla se dice igual: no se pudo deshacer.
      deshecha = false;
    }
    mensajero.showSnackBar(
      SnackBar(
        content: Text(deshecha ? TextosReactivar.deshecha : TextosReactivar.noPudimosDeshacer),
      ),
    );
  }

  Future<void> _registrar() async {
    if (_abriendoAlta) return;
    // Con la cuenta restringida mientras esta pantalla estaba abierta no se empieza un alta nueva.
    if (frenaPorCuentaRestringida(context, ref)) return;
    _abriendoAlta = true;
    try {
      final personalizado = widget.alRegistrar;
      if (personalizado != null) {
        await personalizado();
      } else {
        await AltaUbicacionPage.abrir(context, colportorId: widget.colportorId);
      }
    } finally {
      _abriendoAlta = false;
    }
  }

  /// Abre «Posibles duplicados» (vista 10). Uno solo a la vez. Con «Revisar» la colportora ya va a
  /// ver los pares: el aviso de una unión que falló fuera de la pantalla se da por leído.
  Future<void> _revisarDuplicados() async {
    if (_abriendoDuplicados) return;
    // Con la cuenta restringida no se abre otra revisión de duplicados.
    if (frenaPorCuentaRestringida(context, ref)) return;
    _abriendoDuplicados = true;
    try {
      ref.read(unionesFallidasFueraDePantallaProvider.notifier).olvidar();
      final personalizado = widget.alRevisarDuplicados;
      if (personalizado != null) {
        await personalizado();
      } else {
        await PosiblesDuplicadosPage.abrir(context, colportorId: widget.colportorId);
      }
    } finally {
      _abriendoDuplicados = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final proveedor = listaUbicacionesProvider(widget.clave);
    final estado = ref.watch(proveedor);
    // «Limpiar filtros» también vacía la búsqueda: el campo tiene que seguirla.
    ref.listen(proveedor.select((s) => s.filtros.busqueda), (_, texto) {
      if (_busqueda.text != texto) _busqueda.text = texto;
    });
    // Otra búsqueda u otros filtros son otra lista: se vuelve arriba (la anterior se conserva hasta
    // que llega la nueva, y su desplazamiento quedaría recortado al final de los resultados). El
    // orden, las páginas que se cargan y las emisiones de la base no mueven la lista.
    ref.listen(proveedor.select((s) => s.filtros), (anterior, nuevo) {
      if (anterior == null) return;
      if (anterior.copyWith(orden: nuevo.orden, limite: nuevo.limite) == nuevo) return;
      if (_desplazamiento.hasClients) _desplazamiento.jumpTo(0);
    });
    final ahora = ref.watch(relojListaUbicacionesProvider)();
    final lista = estado.lista;
    final sinUbicaciones = lista?.sinUbicaciones ?? false;
    // Sin pares para revisar la Lista queda como siempre: la franja no ocupa ni un lugar entre las filas.
    final hayDuplicados = ref.watch(cantidadParesParaRevisarProvider(widget.colportorId)) > 0;
    final fallasDeUnion = ref.watch(avisoUnionFallidaProvider(widget.colportorId));
    // Una unión que falló cuando ya se había salido de «Posibles duplicados»: se anuncia aunque la Lista
    // esté bajada y la franja (primer ítem del desplazamiento) no esté construida (WCAG 4.1.3). La
    // franja no se anuncia sola mientras muestra una falla (`liveRegion` apagado en `_AvisoDuplicados`),
    // así que sea cual sea el desplazamiento se oye una sola vez.
    ref.listen(avisoUnionFallidaProvider(widget.colportorId), (anterior, nuevo) {
      final llegoUna = nuevo.any((f) => !(anterior?.contains(f) ?? false));
      if (!llegoUna) return;
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          _AvisoDuplicados.etiquetaDeFallas(nuevo),
          Directionality.of(context),
        ),
      );
    });

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Cabecera(
              estado: estado,
              busqueda: _busqueda,
              alEscribir: _alEscribir,
              alEnviar: _buscarYa,
              alActivarGps: widget.alActivarGps,
            ),
            _FilaFiltros(
              estado: estado,
              colportorId: widget.colportorId,
              alAbrirFiltros: () => unawaited(_abrirFiltros(estado)),
              notificador: _notificador,
            ),
            if (lista != null && !sinUbicaciones)
              _FilaContador(
                lista: lista,
                alAbrirOrden: () => unawaited(_abrirOrden(estado, lista.ordenAplicado)),
              ),
            if (estado.fallaLectura && lista != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: _AvisoLectura(alReintentar: _notificador.reintentar),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, zona) {
                  final franja = sinUbicaciones || !hayDuplicados
                      ? null
                      : _AvisoDuplicados(
                          colportorId: widget.colportorId,
                          alRevisar: () => unawaited(_revisarDuplicados()),
                        );
                  // La franja de una unión fallida queda fija bajo el encabezado si entra y todavía
                  // deja lugar a las filas (#362); si no, es lo primero de lo que se desplaza. La de
                  // siempre («3 posibles duplicados») va siempre dentro del desplazamiento.
                  final fija =
                      franja != null &&
                      lista != null &&
                      fallasDeUnion.isNotEmpty &&
                      _AvisoDuplicados.entraFija(context, fallasDeUnion, zona);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Siempre hay un hijo en este lugar: al pasar de fija a desplazable el cuerpo
                      // conserva su estado.
                      if (fija)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: _AvisoDuplicados.separacionDeLaFija,
                          ),
                          child: franja,
                        )
                      else
                        const SizedBox.shrink(),
                      Expanded(
                        child: _Cuerpo(
                          estado: estado,
                          ahora: ahora,
                          // Lo primero de lo que se desplaza, no del encabezado fijo: a 320×568 con el
                          // texto al 200 % el encabezado ya ocupa casi toda la pantalla y la franja no
                          // entra (QA de #357).
                          avisoDuplicados: fija ? null : franja,
                          alAbrirUbicacion: (item) => unawaited(_abrirCasa(item)),
                          alReactivar: (item) => unawaited(_reactivar(item)),
                          reactivandoId: _reactivandoId,
                          alRegistrar: () => unawaited(_registrar()),
                          notificador: _notificador,
                          desplazamiento: _desplazamiento,
                          // #713 (decisión del 17/11, P1 §2): la etiqueta «FUERA DE TU ÁREA» como en
                          // «Cercanía», sin ocultar nada: ver u ocultar es solo del mapa.
                          fueraDelArea:
                              ref.watch(idsFueraDelAreaProvider).value ?? const <String>{},
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        if (!sinUbicaciones)
          Positioned(
            right: 16,
            bottom: 16,
            child: _BotonNueva(alPresionar: () => unawaited(_registrar())),
          ),
      ],
    );
  }
}

/// El título con el GPS, y el buscador.
class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.estado,
    required this.busqueda,
    required this.alEscribir,
    required this.alEnviar,
    required this.alActivarGps,
  });

  final ListaUbicacionesState estado;
  final TextEditingController busqueda;
  final ValueChanged<String> alEscribir;
  final ValueChanged<String> alEnviar;
  final VoidCallback? alActivarGps;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  TextosListaUbicaciones.titulo,
                  style: TextStyle(
                    fontFamily: 'SourceSerif4',
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _ChipGps(estado: estado, alActivar: alActivarGps),
            ],
          ),
          const SizedBox(height: 8),
          _CampoBusqueda(controlador: busqueda, alEscribir: alEscribir, alEnviar: alEnviar),
        ],
      ),
    );
  }
}

/// «◎ GPS ±8 m», o el estado del GPS si no hay lectura.
class _ChipGps extends StatelessWidget {
  const _ChipGps({required this.estado, required this.alActivar});

  final ListaUbicacionesState estado;
  final VoidCallback? alActivar;

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: context.colores.tinta);
    final lectura = estado.lectura;
    switch (estado.gps) {
      case EstadoGpsLista.buscando when lectura == null:
        return Text('◎ Buscando GPS…', style: estilo);
      // Todavía nadie pidió el GPS (el mapa no se abrió): se ofrece activarlo, igual que el alta.
      case EstadoGpsLista.sinPedir:
      case EstadoGpsLista.sinGps:
        final texto = estado.gps == EstadoGpsLista.sinPedir
            ? '◎ Sin GPS · Activar GPS'
            : '◎ Sin GPS';
        // Con el texto agrandado el chip no puede ser más ancho que la pantalla: se parte en dos
        // renglones en vez de empujar el título fuera de los costados.
        final tope = BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 40);
        if (alActivar == null) {
          return ConstrainedBox(
            constraints: tope,
            child: Text(texto, style: estilo),
          );
        }
        return ConstrainedBox(
          constraints: tope,
          child: Semantics(
            button: true,
            label: 'Sin GPS. Activar GPS',
            child: ExcludeSemantics(
              child: TextButton(
                onPressed: alActivar,
                style: TextButton.styleFrom(
                  foregroundColor: context.colores.azul,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: estilo.copyWith(fontWeight: FontWeight.w600),
                ),
                child: Text(texto, textAlign: TextAlign.center),
              ),
            ),
          ),
        );
      default:
        return Text(
          lectura == null ? '◎ GPS' : FormatoListaUbicaciones.gps(lectura.precisionMetros),
          style: estilo,
        );
    }
  }
}

class _CampoBusqueda extends StatelessWidget {
  const _CampoBusqueda({
    required this.controlador,
    required this.alEscribir,
    required this.alEnviar,
  });

  final TextEditingController controlador;
  final ValueChanged<String> alEscribir;
  final ValueChanged<String> alEnviar;

  @override
  Widget build(BuildContext context) {
    final colores = context.colores;
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: context.colores.tarjeta,
        border: Border.all(color: context.colores.bordeInput, width: 1.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(Icons.search, size: 20, color: colores.gris)),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const Key('lista_busqueda'),
              controller: controlador,
              onChanged: alEscribir,
              onSubmitted: alEnviar,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                hintText: TextosListaUbicaciones.buscar,
                hintStyle: theme.textTheme.bodyLarge?.copyWith(color: colores.gris),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                // El campo en sí llega a 48 de alto (el borde del contenedor va aparte).
                constraints: const BoxConstraints(minHeight: 48),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controlador,
            builder: (context, _) => controlador.text.isEmpty
                ? const SizedBox(width: 14)
                : IconButton(
                    key: const Key('lista_busqueda_borrar'),
                    tooltip: 'Borrar búsqueda',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () {
                      controlador.clear();
                      alEnviar('');
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// «☷ Filtros» y los filtros activos como chips (cada uno se quita con un toque).
class _FilaFiltros extends StatelessWidget {
  const _FilaFiltros({
    required this.estado,
    required this.colportorId,
    required this.alAbrirFiltros,
    required this.notificador,
  });

  final ListaUbicacionesState estado;
  final String colportorId;
  final VoidCallback alAbrirFiltros;
  final ListaUbicacionesNotifier notificador;

  @override
  Widget build(BuildContext context) {
    final f = estado.filtros;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Row(
        children: [
          BotonFiltrosLista(cantidad: f.cantidadActivos, alPresionar: alAbrirFiltros),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Consumer(
                builder: (context, ref, _) {
                  final ciudades = f.ciudadId == null
                      ? null
                      : ref.watch(ciudadesListaProvider(colportorId)).value;
                  return Row(
                    children: [
                      for (final t in TipoUbicacion.values)
                        if (f.tipos.contains(t))
                          _Chip(
                            texto: FormatoUbicaciones.tipo(t),
                            alQuitar: () => notificador.quitarTipo(t),
                          ),
                      for (final e in EstadoCasa.values)
                        if (f.estados.contains(e))
                          _Chip(
                            texto: FormatoListaUbicaciones.estado(e),
                            alQuitar: () => notificador.quitarEstado(e),
                          ),
                      if (f.ciudadId != null)
                        _Chip(
                          texto: FormatoListaUbicaciones.ciudad(ciudades, f.ciudadId!),
                          alQuitar: notificador.quitarCiudad,
                        ),
                      if (f.proximidad != ProximidadLista.cualquiera)
                        _Chip(
                          texto: FormatoListaUbicaciones.chipProximidad(f.proximidad),
                          alQuitar: notificador.quitarProximidad,
                        ),
                      if (f.incluirBajas)
                        _Chip(texto: 'Con bajas', alQuitar: notificador.quitarBajas),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.texto, required this.alQuitar});

  final String texto;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: ChipFiltroLista(texto: texto, alQuitar: alQuitar),
  );
}

/// «8 de 30 · 3 bajas» y el orden.
class _FilaContador extends StatelessWidget {
  const _FilaContador({required this.lista, required this.alAbrirOrden});

  final ListaUbicaciones lista;
  final VoidCallback alAbrirOrden;

  @override
  Widget build(BuildContext context) {
    final colores = context.colores;
    final orden = lista.ordenAplicado == OrdenListaUbicaciones.cercania
        ? TextosFiltrosLista.ordenCercania
        : TextosFiltrosLista.ordenRecientes;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colores.borde)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              FormatoListaUbicaciones.contador(lista),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Ordenar: $orden',
            child: ExcludeSemantics(
              child: InkWell(
                key: const Key('lista_orden'),
                onTap: alAbrirOrden,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      '$orden ▾',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.colores.azul,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// El botón secundario de los estados sin filas («Limpiar filtros», «Mostrar bajas»): el tema solo
/// fija el relleno vertical, y sin el horizontal el texto toca el borde de la píldora.
final _estiloBotonSecundario = OutlinedButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
);

/// Lo que ocupa el resto de la pantalla: cargando, error, vacío, sin resultados o las filas.
class _Cuerpo extends StatelessWidget {
  const _Cuerpo({
    required this.estado,
    required this.ahora,
    required this.alAbrirUbicacion,
    required this.alReactivar,
    required this.reactivandoId,
    required this.alRegistrar,
    required this.notificador,
    required this.desplazamiento,
    required this.avisoDuplicados,
    this.fueraDelArea = const {},
  });

  final ListaUbicacionesState estado;
  final DateTime ahora;

  /// «3 posibles duplicados · Revisar» (o el de la falla): va arriba de lo que se desplaza. No se
  /// muestra mientras se lee la lista por primera vez ni cuando esa lectura falla.
  final Widget? avisoDuplicados;
  final ValueChanged<ItemListaUbicacion> alAbrirUbicacion;
  final ValueChanged<ItemListaUbicacion> alReactivar;

  /// La baja que tiene abierta la hoja de «Reactivar»: su fila va resaltada.
  final String? reactivandoId;

  /// Las ubicaciones que el motor marcó fuera del área (#713): su fila lleva la etiqueta. La Lista no
  /// oculta ninguna (el interruptor de «Referencias» es solo del mapa).
  final Set<String> fueraDelArea;
  final VoidCallback alRegistrar;
  final ListaUbicacionesNotifier notificador;
  final ScrollController desplazamiento;

  @override
  Widget build(BuildContext context) {
    final lista = estado.lista;
    if (lista == null) {
      if (estado.fallaLectura) {
        return _Centrado(
          children: [
            // Se anuncia al aparecer: un lector de pantalla no tiene otra forma de enterarse.
            Semantics(
              liveRegion: true,
              child: const Text(TextosListaUbicaciones.errorLectura, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            EnlaceAlta(
              texto: TextosListaUbicaciones.reintentar,
              alPresionar: notificador.reintentar,
            ),
          ],
        );
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ExcludeSemantics(child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                TextosListaUbicaciones.cargando,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: context.colores.gris),
              ),
            ),
          ],
        ),
      );
    }
    if (lista.soloBajas) {
      return _Centrado(
        aviso: avisoDuplicados,
        children: [
          Semantics(
            header: true,
            child: const Text(
              TextosListaUbicaciones.soloBajasTitulo,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(TextosListaUbicaciones.soloBajasCuerpo, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('lista_registrar_una'),
            onPressed: alRegistrar,
            child: const Text(TextosListaUbicaciones.registrarUna, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('lista_mostrar_bajas'),
            onPressed: notificador.mostrarBajas,
            style: _estiloBotonSecundario,
            child: const Text(TextosListaUbicaciones.mostrarBajas, textAlign: TextAlign.center),
          ),
        ],
      );
    }
    if (lista.sinUbicaciones) {
      return _Centrado(
        children: [
          Semantics(
            header: true,
            child: const Text(
              TextosListaUbicaciones.vacioTitulo,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(TextosListaUbicaciones.vacioCuerpo, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('lista_registrar_primera'),
            onPressed: alRegistrar,
            child: const Text(TextosListaUbicaciones.registrarPrimera, textAlign: TextAlign.center),
          ),
        ],
      );
    }
    if (lista.sinResultados) {
      return _Centrado(
        aviso: avisoDuplicados,
        children: [
          Semantics(
            header: true,
            child: const Text(
              TextosListaUbicaciones.sinResultadosTitulo,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(TextosListaUbicaciones.sinResultadosCuerpo, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('lista_limpiar_filtros'),
            onPressed: notificador.limpiarTodo,
            style: _estiloBotonSecundario,
            child: const Text(TextosListaUbicaciones.limpiarFiltros),
          ),
        ],
      );
    }
    final items = lista.items;
    final aviso = avisoDuplicados;
    final delAviso = aviso == null ? 0 : 1;
    return ListView.builder(
      key: const Key('lista_filas'),
      controller: desplazamiento,
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: delAviso + items.length + (lista.hayMas ? 1 : 0),
      itemBuilder: (context, i) {
        if (aviso != null && i == 0) return aviso;
        final fila = i - delAviso;
        if (fila == items.length) {
          return _PieCargandoMas(key: const ValueKey('pie'), alLlegar: notificador.cargarMas);
        }
        final item = items[fila];
        final id = item.ubicacion.id;
        return FilaUbicacionLista(
          key: ValueKey(id),
          item: item,
          lista: lista,
          ahora: ahora,
          alTocar: () => alAbrirUbicacion(item),
          // Una baja por unión de duplicados no se reactiva: la fila dice «Unida a otra ubicación» y no
          // se toca (HU-UBI-005, «Reactivar»).
          alReactivar: item.puedeReactivarse ? () => alReactivar(item) : null,
          seleccionada: id == reactivandoId,
          fueraDelArea: fueraDelArea.contains(id),
        );
      },
    );
  }
}

/// El texto centrado de los estados sin filas (cargando aparte). Con [aviso] (la franja de posibles
/// duplicados) este va arriba y el texto sigue debajo: todo se desplaza junto.
class _Centrado extends StatelessWidget {
  const _Centrado({required this.children, this.aviso});

  final List<Widget> children;
  final Widget? aviso;

  @override
  Widget build(BuildContext context) {
    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: children,
    );
    const relleno = EdgeInsets.fromLTRB(32, 16, 32, 88);
    final conAviso = aviso;
    if (conAviso == null) {
      return Center(
        child: SingleChildScrollView(padding: relleno, child: contenido),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          conAviso,
          Padding(padding: relleno, child: contenido),
        ],
      ),
    );
  }
}

/// El pie «Cargando 50 más…»: cuando entra en pantalla pide la página siguiente.
class _PieCargandoMas extends StatefulWidget {
  const _PieCargandoMas({super.key, required this.alLlegar});

  final VoidCallback alLlegar;

  @override
  State<_PieCargandoMas> createState() => _PieCargandoMasState();
}

class _PieCargandoMasState extends State<_PieCargandoMas> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.alLlegar();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const ExcludeSemantics(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                TextosListaUbicaciones.cargandoMas,
                style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: context.colores.gris),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El error de lectura con la lista ya a la vista: la última lista se conserva y se ofrece reintentar.
class _AvisoLectura extends StatelessWidget {
  const _AvisoLectura({required this.alReintentar});

  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return AvisoAlta(
      color: context.colores.error,
      glyph: '!',
      texto: TextosListaUbicaciones.errorLectura,
      acciones: Align(
        alignment: Alignment.centerLeft,
        child: EnlaceAlta(texto: TextosListaUbicaciones.reintentar, alPresionar: alReintentar),
      ),
    );
  }
}

/// «3 posibles duplicados · Revisar»: el aviso de la Lista mientras queden pares para revisar
/// (HU-UBI-006, canvas de la vista 10). Lleva a «Posibles duplicados». Sin pares no ocupa lugar.
///
/// Si una unión falló cuando la colportora ya había salido de la pantalla (vio «quedaron unidas en
/// una» y no pasó), el aviso dice «No pudimos unir Av. Italia 1234 · Revisar» en su lugar (QA r1 de
/// #338, F3); con más de una, «No pudimos unir 2 pares · Revisar». Los pares siguen en «Revisar».
///
/// Es lo primero de lo que se desplaza en la Lista (no del encabezado fijo): con el texto agrandado
/// en un teléfono chico el encabezado ya ocupa casi toda la pantalla. La de una unión fallida es la
/// excepción (#362): si entra bajo el encabezado y deja lugar a las filas ([entraFija]) queda fija
/// ahí, a la vista aunque la Lista esté bajada; si no entra, se desplaza como siempre.
class _AvisoDuplicados extends ConsumerWidget {
  const _AvisoDuplicados({required this.colportorId, required this.alRevisar});

  final String colportorId;
  final VoidCallback alRevisar;

  /// Lo que el lector de pantalla dice de la franja cuando hay [fallas]: «No pudimos unir Av. Italia
  /// 1234. Revisar».
  static String etiquetaDeFallas(List<FallaUnion> fallas) =>
      '${TextosPosiblesDuplicados.avisoUnionesFallidas([for (final f in fallas) f.union.direccion])}. '
      '${TextosPosiblesDuplicados.revisar}';

  /// Lo que la Lista conserva como mínimo para las filas cuando la franja queda fija: una fila tocable
  /// (48 dp). Si no queda eso, la franja va dentro del desplazamiento.
  static const _alturaMinimaDeLasFilas = 48.0;

  /// Respiro entre la franja fija y las filas.
  static const separacionDeLaFija = 8.0;
  static const _margenLateral = 20.0;
  static const _rellenoLateral = 14.0;
  static const _margenSuperior = 8.0;
  static const _rellenoVertical = 8.0;
  static const _alturaTocable = 48.0;

  static TextStyle _estiloTexto(BuildContext context) =>
      TextStyle(fontFamily: 'Inter', fontSize: 13.5, color: context.colores.ambar);
  static TextStyle _estiloRevisar(BuildContext context) =>
      TextStyle(fontWeight: FontWeight.w700, color: context.colores.azul);

  /// Lo que mide la franja de [fallas] en un ancho de [ancho] dp con el texto de la persona: el margen
  /// de arriba más el cuadro (el texto en sus renglones o 48 dp, lo que sea más).
  static double alturaDeLaFranja(BuildContext context, double ancho, List<FallaUnion> fallas) {
    final base = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).merge(
      _estiloTexto(context),
    );
    final pintor = TextPainter(
      text: TextSpan(
        style: base,
        children: [
          TextSpan(text: '${_textoDeFallas(fallas)} · '),
          TextSpan(text: TextosPosiblesDuplicados.revisar, style: _estiloRevisar(context)),
        ],
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: ancho - 2 * (_margenLateral + _rellenoLateral));
    final alto = pintor.height + 2 * _rellenoVertical;
    pintor.dispose();
    return _margenSuperior + (alto < _alturaTocable ? _alturaTocable : alto);
  }

  /// Si la franja de [fallas] entra en [zona] (lo que queda bajo el encabezado) y deja a las filas al
  /// menos [_alturaMinimaDeLasFilas].
  static bool entraFija(BuildContext context, List<FallaUnion> fallas, BoxConstraints zona) {
    final alto = alturaDeLaFranja(context, zona.maxWidth, fallas) + separacionDeLaFija;
    return zona.maxHeight - alto >= _alturaMinimaDeLasFilas;
  }

  static String _textoDeFallas(List<FallaUnion> fallas) =>
      TextosPosiblesDuplicados.avisoUnionesFallidas([for (final f in fallas) f.union.direccion]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cantidad = ref.watch(cantidadParesParaRevisarProvider(colportorId));
    if (cantidad == 0) return const SizedBox.shrink();
    final fallas = ref.watch(avisoUnionFallidaProvider(colportorId));
    final hayFallas = fallas.isNotEmpty;
    final texto = hayFallas
        ? _textoDeFallas(fallas)
        : TextosPosiblesDuplicados.avisoEnLista(cantidad);
    return Padding(
      padding: const EdgeInsets.fromLTRB(_margenLateral, _margenSuperior, _margenLateral, 0),
      child: Semantics(
        button: true,
        // Con una falla no es región viva: la Lista la anuncia ella (`ref.listen` de arriba), esté o no
        // construida la franja, y así no se oye dos veces.
        liveRegion: !hayFallas,
        label: '$texto. ${TextosPosiblesDuplicados.revisar}',
        // La acción de tocar: sin ella el doble toque de TalkBack/VoiceOver no abre «Posibles
        // duplicados» (QA de #357).
        onTap: alRevisar,
        child: ExcludeSemantics(
          child: Material(
            color: context.colores.ambarFondo,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: Key(hayFallas ? 'lista_aviso_union_fallida' : 'lista_aviso_duplicados'),
              borderRadius: BorderRadius.circular(12),
              onTap: alRevisar,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _alturaTocable),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _rellenoLateral,
                    vertical: _rellenoVertical,
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '$texto · '),
                        TextSpan(
                          text: TextosPosiblesDuplicados.revisar,
                          style: _estiloRevisar(context),
                        ),
                      ],
                    ),
                    style: _estiloTexto(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El botón flotante «+ Nueva».
class _BotonNueva extends StatelessWidget {
  const _BotonNueva({required this.alPresionar});

  final VoidCallback alPresionar;

  @override
  Widget build(BuildContext context) {
    final navy = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: 'Nueva ubicación',
      child: ExcludeSemantics(
        child: Material(
          key: const Key('lista_nueva'),
          color: navy,
          elevation: 4,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: alPresionar,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+',
                      style: TextStyle(color: context.colores.sobreNavy, fontSize: 22, height: 1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      TextosListaUbicaciones.nueva,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.colores.sobreNavy,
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
