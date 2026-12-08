import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/app_logger.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../domain/entities/destino_notificacion.dart';
import '../../domain/entities/notificacion.dart';
import '../../domain/entities/tipo_notificacion.dart';
import '../../domain/usecases/historial_notificaciones_use_cases.dart';
import '../formato_centro_notificaciones.dart';
import '../providers/conciliacion_recordatorios_providers.dart';
import '../providers/historial_notificaciones_providers.dart';
import '../widgets/aviso_notificaciones.dart';
import '../widgets/fila_notificacion.dart';
import '../widgets/fila_tipo_de_aviso.dart';
import '../widgets/hojas_centro_notificaciones.dart';
import '../widgets/textos_centro_notificaciones.dart';
import '../widgets/textos_filtro_tipo_notificacion.dart';

/// Centro de notificaciones (vista 24, grupo C; HU-NOT-005): los avisos de los últimos 90 días, el
/// más reciente primero y agrupados por día, con los que no se leyeron marcados «Nueva». Se entra por
/// la campana del encabezado de Hoy.
///
/// - Tocar un aviso lo marca como leído y lleva al mismo lugar que la notificación original. Si ese
///   lugar ya no existe (24C·07) la lista queda abierta y lo explica.
/// - «⋯» (24C·02): marcar todas como leídas, o borrarlas (24C·03, con confirmación). Solo con avisos.
/// - Sin avisos (24C·04), cargando (24C·05) y error al leer con «Reintentar» (24C·06).
/// - Filtro por tipo (grupo D, #484): la fila «Tipo de aviso» arriba de la lista (24D·01) abre la hoja
///   para elegirlo (24D·02); con un tipo elegido la fila lo dice y «✕ Quitar» vuelve a «Todos»
///   (24D·03); sin avisos de ese tipo el vacío lo dice y ofrece «Ver todos» (24D·04). El filtro vive
///   mientras la pantalla está abierta: al volver a entrar arranca en «Todos». «Borrar todas» borra
///   los avisos que se ven (los del filtro), no los que quedan ocultos.
class CentroNotificacionesPage extends ConsumerStatefulWidget {
  const CentroNotificacionesPage({super.key});

  /// El nombre de la ruta: quien lo abre desde una push mira si ya está arriba.
  static const nombreDeRuta = 'centro_notificaciones';

  static Route<void> ruta() => MaterialPageRoute<void>(
    settings: const RouteSettings(name: nombreDeRuta),
    builder: (_) => const CentroNotificacionesPage(),
  );

  @override
  ConsumerState<CentroNotificacionesPage> createState() => _CentroNotificacionesPageState();
}

class _CentroNotificacionesPageState extends ConsumerState<CentroNotificacionesPage> {
  /// Un aviso se está abriendo: un segundo toque (o el de otro aviso) no abre dos veces.
  bool _abriendo = false;

  /// El menú o una de sus acciones está en curso.
  bool _conMenu = false;

  /// El tipo de aviso que se está viendo; `null` es «Todos».
  TipoNotificacion? _filtro;

  /// La hoja del filtro está abierta: un segundo toque no abre otra encima.
  bool _conHojaFiltro = false;

  @override
  void initState() {
    super.initState();
    // Mantenimiento: lo que pasó de los 90 días se borra al abrir el centro. Lo vencido ya no se lee
    // aunque esto falle.
    unawaited(_purgar());
    // Los recordatorios que sonaron desde la última vez se guardan antes de mostrar la lista (HU-NOT-005,
    // #416). La lista se actualiza sola cuando llegan.
    unawaited(ref.read(conciliadorRecordatoriosProvider)?.pedir());
  }

  Future<void> _purgar() async {
    try {
      await ref.read(purgarHistorialNotificacionesUseCaseProvider)();
    } on Object catch (e) {
      AppLogger.instance.warn(
        LogModulo.db,
        'NOTIF_PURGA_FAIL',
        'no se pudo purgar el historial al abrir el centro',
        {'tipo': e.runtimeType.toString()},
      );
    }
  }

  /// Lo que el aviso (SnackBar) ocupa abajo mientras está a la vista: la lista se achica esa altura
  /// para que no tape al último aviso tocado (#156). Vuelve a 0 cuando el aviso se va.
  double _reservaDelAviso = 0;
  final ScrollController _scroll = ScrollController();
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _avisoActual;

  static const double _relleno = 14;

  /// Lo que el SnackBar suma alrededor de su contenido además del relleno (medido: ~15 dp).
  static const double _holgura = 16;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _avisar(String texto) {
    final mensajero = ScaffoldMessenger.of(context)..clearSnackBars();
    final aviso = mensajero.showSnackBar(
      SnackBar(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: _relleno),
        content: _MideAlto(
          alAlto: (alto) {
            if (!mounted || _avisoActual == null) return;
            // Si la persona había bajado hasta el final, el último aviso quedaría debajo del recorte:
            // se lo trae. Una lista que entera entra en pantalla no se mueve.
            final alFinal =
                _scroll.hasClients &&
                _scroll.position.extentBefore > 0 &&
                _scroll.position.extentAfter < 1;
            setState(() => _reservaDelAviso = alto + 2 * _relleno + _holgura);
            if (alFinal) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _scroll.hasClients) {
                  _scroll.jumpTo(_scroll.position.maxScrollExtent);
                }
              });
            }
          },
          child: Row(
            spacing: 12,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.info_outline,
                  color: glifoDelToast(context, delClaro: const Color(0xFFB9D3F2)),
                ),
              ),
              Expanded(child: Text(texto)),
            ],
          ),
        ),
      ),
    );
    _avisoActual = aviso;
    unawaited(
      aviso.closed.whenComplete(() {
        // El de ahora puede ser otro: `clearSnackBars` cierra el anterior después de abrir este.
        if (!mounted || !identical(_avisoActual, aviso)) return;
        _avisoActual = null;
        setState(() => _reservaDelAviso = 0);
      }),
    );
  }

  void _anunciar(String texto) {
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), texto, Directionality.of(context)),
    );
  }

  /// Tocar un aviso: lo marca como leído, comprueba que su destino exista y lo abre.
  Future<void> _abrir(Notificacion aviso) async {
    if (_abriendo) return;
    _abriendo = true;
    try {
      if (!aviso.leida) {
        // Si no se pudo marcar, igual se abre: el aviso sigue «Nueva» y se puede volver a tocar.
        final marcada = await ref.read(marcarNotificacionLeidaUseCaseProvider)(aviso.id);
        marcada.fold(
          (_) => AppLogger.instance.warn(
            LogModulo.db,
            'NOTIF_LEER_FAIL',
            'no se pudo marcar el aviso como leído',
            {'id': aviso.id},
          ),
          (_) {},
        );
      }
      final resuelto = await ref.read(resolverDestinoNotificacionUseCaseProvider)(aviso);
      if (!mounted) return;
      await resuelto.fold<Future<void>>(
        (_) async => _avisar(TextosCentroNotificaciones.errorAlAbrir),
        (r) async {
          switch (r) {
            case SinDestino():
              break;
            case DestinoYaNoExiste(:final destino):
              _avisar(switch (destino) {
                DestinoAgenda() => TextosCentroNotificaciones.agendaYaNoEsta,
              });
            case DestinoDisponible(:final destino):
              await ref.read(abridorDestinoNotificacionProvider)(context, destino);
          }
        },
      );
    } on Object catch (e) {
      AppLogger.instance.warn(
        LogModulo.db,
        'NOTIF_ABRIR_FAIL',
        'no se pudo abrir el destino del aviso',
        {'tipo': e.runtimeType.toString()},
      );
      if (mounted) _avisar(TextosCentroNotificaciones.errorAlAbrir);
    } finally {
      _abriendo = false;
    }
  }

  void _cambiarFiltro(TipoNotificacion? tipo) {
    if (tipo == _filtro) return;
    setState(() => _filtro = tipo);
    _anunciar(TextosFiltroTipoNotificacion.anuncioFiltro(tipo));
  }

  /// La fila «Tipo de aviso» (24D·01/03): abre la hoja y aplica lo que se confirme con «Listo».
  Future<void> _elegirTipo() async {
    if (_conHojaFiltro || _conMenu) return;
    _conHojaFiltro = true;
    try {
      final elegido = await mostrarHojaTipoDeAviso(context, actual: _filtro);
      if (!mounted || elegido == null) return;
      _cambiarFiltro(elegido.tipo);
    } finally {
      _conHojaFiltro = false;
    }
  }

  Future<void> _abrirMenu(List<Notificacion> avisos) async {
    if (_conMenu || _conHojaFiltro) return;
    _conMenu = true;
    // Con un filtro puesto «Marcar todas» alcanza lo que se veía al abrir el menú (decisión P2): lo
    // que el filtro oculta, o llegó con el menú abierto, queda «Nueva». Sin filtro, todos (`null`).
    final idsMarcar = _filtro == null ? null : {for (final a in avisos) a.id};
    try {
      final accion = await mostrarMenuCentroNotificaciones(
        context,
        haySinLeer: avisos.any((a) => !a.leida),
      );
      if (!mounted || accion == null) return;
      switch (accion) {
        case AccionMenuCentro.marcarTodas:
          await _marcarTodas(idsMarcar);
        case AccionMenuCentro.borrarTodas:
          await _confirmarBorrado(avisos);
      }
    } finally {
      _conMenu = false;
    }
  }

  Future<void> _marcarTodas(Set<String>? ids) async {
    final resultado = await ref.read(marcarTodasLeidasUseCaseProvider)(ids: ids);
    if (!mounted) return;
    resultado.fold(
      (_) => _avisar(TextosCentroNotificaciones.errorAlMarcar),
      (_) => _anunciar(TextosCentroNotificaciones.anuncioMarcadas),
    );
  }

  Future<void> _confirmarBorrado(List<Notificacion> avisos) async {
    // Lo que llegue con el menú o la confirmación abiertos no se borra: no estaba en la cuenta. Se
    // borran los avisos que se contaron, no «todo lo anterior a una hora» (un recordatorio nuevo
    // se guarda con la hora en que sonó, que puede ser anterior).
    final ids = {for (final a in avisos) a.id};
    final borrado = await mostrarHojaBorrarTodasLasNotificaciones(
      context,
      cantidad: avisos.length,
      borrar: () async {
        final r = await ref.read(borrarTodasLasNotificacionesUseCaseProvider)(ids: ids);
        return r.isRight();
      },
    );
    if (!mounted || borrado != true) return;
    _anunciar(TextosCentroNotificaciones.anuncioBorradas);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>() ?? ColoresColportaje.unica;
    final estado = ref.watch(historialNotificacionesProvider);
    final avisos = switch (estado) {
      AsyncData(:final value) => value,
      _ => null,
    };
    // Lo que se ve con el filtro puesto; sin filtro, todo.
    final visibles = avisos == null || _filtro == null
        ? avisos
        : [
            for (final a in avisos)
              if (a.tipo == _filtro) a,
          ];

    return Scaffold(
      key: const Key('centro_notificaciones_pagina'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('centro_atras'),
                    tooltip: 'Volver',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: ExcludeSemantics(
                        child: Text(
                          TextosCentroNotificaciones.rotulo,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // El menú solo tiene sentido con avisos que marcar o borrar (los que se ven).
                  if (visibles != null && visibles.isNotEmpty)
                    IconButton(
                      key: const Key('centro_menu'),
                      tooltip: TextosCentroNotificaciones.menu,
                      onPressed: () => unawaited(_abrirMenu(visibles)),
                      icon: const Icon(Icons.more_horiz),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 4, 26, 8),
              child: Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    TextosCentroNotificaciones.titulo,
                    maxLines: 1,
                    style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                  ),
                ),
              ),
            ),
            Expanded(
              child: switch (estado) {
                AsyncData(:final value) when value.isEmpty => _Vacio(colores: colores),
                AsyncData() => Padding(
                  padding: EdgeInsets.only(bottom: _reservaDelAviso),
                  child: _Lista(
                    avisos: visibles ?? const [],
                    filtro: _filtro,
                    onAbrir: _abrir,
                    onElegirTipo: () => unawaited(_elegirTipo()),
                    onQuitarFiltro: () => _cambiarFiltro(null),
                    controlador: _scroll,
                  ),
                ),
                AsyncError() => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  children: [
                    AvisoNotificaciones(
                      tono: TonoAviso.error,
                      texto: TextosCentroNotificaciones.errorAlLeer,
                      textoKey: const Key('centro_error'),
                      textoAccion: TextosCentroNotificaciones.reintentar,
                      accionKey: const Key('centro_reintentar'),
                      onAccion: () => ref.invalidate(historialNotificacionesProvider),
                    ),
                  ],
                ),
                _ => const _Cargando(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Lista extends ConsumerWidget {
  const _Lista({
    required this.avisos,
    required this.filtro,
    required this.onAbrir,
    required this.onElegirTipo,
    required this.onQuitarFiltro,
    required this.controlador,
  });

  final ScrollController controlador;

  /// Los avisos que se ven (ya filtrados). Vacía solo con un [filtro] sin avisos (24D·04).
  final List<Notificacion> avisos;
  final TipoNotificacion? filtro;
  final void Function(Notificacion aviso) onAbrir;
  final VoidCallback onElegirTipo;
  final VoidCallback onQuitarFiltro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = ref.watch(relojHistorialNotificacionesProvider)();
    // La fila del filtro, rótulo de día + avisos, en una sola lista para que se construya perezosa.
    final filas = <Object>[const _FilaFiltro()];
    String? ultimoDia;
    for (final aviso in avisos) {
      final dia = rotuloDelDia(aviso.recibidaEn, ahora: ahora);
      if (dia != ultimoDia) {
        filas.add(dia);
        ultimoDia = dia;
      }
      filas.add(aviso);
    }
    // Sin avisos de ese tipo (24D·04): la fila sigue arriba y el vacío dice qué tipo está filtrado.
    if (avisos.isEmpty && filtro != null) filas.add(_VacioDelFiltro(tipo: filtro!));
    return ListView.separated(
      key: const Key('centro_lista'),
      controller: controlador,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      itemCount: filas.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => switch (filas[i]) {
        _FilaFiltro() => FilaTipoDeAviso(
          tipo: filtro,
          onCambiar: onElegirTipo,
          onQuitar: onQuitarFiltro,
        ),
        final String dia => RotuloDiaNotificaciones(texto: dia),
        final _VacioDelFiltro vacio => _VacioDelFiltroVista(
          tipo: vacio.tipo,
          onVerTodos: onQuitarFiltro,
        ),
        final Notificacion aviso => FilaNotificacion(
          key: Key('centro_aviso_${aviso.id}'),
          notificacion: aviso,
          onAbrir: () => onAbrir(aviso),
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// El lugar de la fila «Tipo de aviso» en la lista.
class _FilaFiltro {
  const _FilaFiltro();
}

/// Marca, en la lista, el vacío de un filtro sin avisos.
class _VacioDelFiltro {
  const _VacioDelFiltro({required this.tipo});

  final TipoNotificacion tipo;
}

/// 24D·04: sin avisos de ese tipo. Dice cuál está filtrado, qué hace llegar uno y ofrece «Ver todos».
class _VacioDelFiltroVista extends StatelessWidget {
  const _VacioDelFiltroVista({required this.tipo, required this.onVerTodos});

  final TipoNotificacion tipo;
  final VoidCallback onVerTodos;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>() ?? ColoresColportaje.unica;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 40, 10, 0),
      child: Column(
        spacing: 12,
        children: [
          Semantics(
            key: const Key('filtro_vacio'),
            container: true,
            liveRegion: true,
            child: Column(
              spacing: 12,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: context.colores.azulFondo,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_none,
                      size: 28,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                Text(
                  TextosFiltroTipoNotificacion.vacioTitulo(tipo),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  TextosFiltroTipoNotificacion.vacioTexto(tipo),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: colores.gris, height: 1.5),
                ),
              ],
            ),
          ),
          BotonPildora(
            clave: const Key('filtro_ver_todos'),
            texto: TextosFiltroTipoNotificacion.verTodos,
            estilo: EstiloBotonPildora.secundario,
            onPressed: onVerTodos,
          ),
        ],
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.colores});

  final ColoresColportaje colores;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, restricciones) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(30, 40, 30, 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: restricciones.maxHeight - 60),
          child: Semantics(
            key: const Key('centro_vacio'),
            container: true,
            liveRegion: true,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 12,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: context.colores.azulFondo,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_none,
                      size: 28,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                Text(
                  TextosCentroNotificaciones.vacioTitulo,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  TextosCentroNotificaciones.vacioTexto,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: colores.gris, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const Key('centro_cargando'),
      container: true,
      label: TextosCentroNotificaciones.cargando,
      child: ExcludeSemantics(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          children: [
            for (final alto in const [20.0, 70.0, 70.0, 70.0])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  height: alto,
                  decoration: BoxDecoration(
                    color: context.colores.esqueleto,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Avisa la altura que ocupa su [child] una vez dibujado (la del texto del aviso, que depende del
/// tamaño de letra).
class _MideAlto extends StatefulWidget {
  const _MideAlto({required this.alAlto, required this.child});

  final ValueChanged<double> alAlto;
  final Widget child;

  @override
  State<_MideAlto> createState() => _MideAltoState();
}

class _MideAltoState extends State<_MideAlto> {
  double? _ultimo;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final alto = context.size?.height;
      if (alto == null || alto == _ultimo) return;
      _ultimo = alto;
      widget.alAlto(alto);
    });
    return widget.child;
  }
}
