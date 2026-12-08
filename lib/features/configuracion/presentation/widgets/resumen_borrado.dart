import 'package:flutter/material.dart';

import '../../../../core/theme/colores_colportaje.dart';
import '../../../auth/domain/entities/resumen_datos_locales.dart';
import '../flujo_borrado.dart';
import '../pages/borrar_datos_locales_page.dart' show TextosBorrado;

/// Primera parte de «Borrar datos locales» (vista 19, artboards 01 a 04): lo que hay en el
/// teléfono, el bloqueo si hay operaciones sin sincronizar (o no se pudieron contar) y las dos
/// casillas. "Continuar" solo se habilita sin pendientes y con las dos casillas marcadas.
class ResumenBorrado extends StatelessWidget {
  const ResumenBorrado({
    super.key,
    required this.resumen,
    required this.soloEsteTelefono,
    required this.irreversible,
    required this.sincronizando,
    required this.recontando,
    required this.avisoSincronizacion,
    required this.onSoloEsteTelefono,
    required this.onIrreversible,
    required this.onSincronizar,
    required this.onReintentarConteo,
    required this.onContinuar,
    this.flujo = FlujoBorrado.datosLocales,
    this.sinConexion = false,
    this.cuentaSuspendida = false,
    this.hayRechazadas = false,
    this.onIrASincronizacion,
  });

  /// Qué se está haciendo: borrar los datos del teléfono o, además, eliminar la cuenta (HU-AUTH-013).
  final FlujoBorrado flujo;

  /// Sin conexión. Solo importa al eliminar la cuenta: la baja la da el servidor, así que no sigue.
  final bool sinConexion;

  /// Eliminar la cuenta de una cuenta suspendida (18·A06, HU-AUTH-013): lo que tiene sin subir no se
  /// puede subir (el push de una cuenta suspendida se rechaza), así que el aviso lo dice y no ofrece
  /// «Sincronizar ahora» (seguimiento #806, QA de #807 P1).
  final bool cuentaSuspendida;

  /// Después de «Sincronizar ahora» quedaron operaciones rechazadas (`INVALID`): el aviso suma el
  /// botón que lleva a corregirlas (seguimiento #806, QA de #807 P2).
  final bool hayRechazadas;

  /// Abre el estado de sincronización (HU-SYNC-007), donde se corrigen las rechazadas.
  final VoidCallback? onIrASincronizacion;

  /// Lo contado, o `null` si no se pudo contar nada (artboard 03): las filas muestran «—» y, como
  /// con el conteo de pendientes fallido, "Continuar" queda apagado hasta que el conteo funcione.
  final ResumenDatosLocales? resumen;
  final bool soloEsteTelefono;
  final bool irreversible;

  /// "Sincronizar ahora" en curso.
  final bool sincronizando;

  /// Volviendo a contar lo pendiente (después de sincronizar o de "Reintentar").
  final bool recontando;

  /// Lo que dejó el último "Sincronizar ahora", para guiar qué hacer. `null` si no hay.
  final String? avisoSincronizacion;

  final ValueChanged<bool> onSoloEsteTelefono;
  final ValueChanged<bool> onIrreversible;
  final VoidCallback onSincronizar;
  final VoidCallback onReintentarConteo;
  final VoidCallback onContinuar;

  /// No se pudo contar lo pendiente: se trata como "posiblemente pendiente" y bloquea.
  bool get _sinConteo => resumen?.operacionesSinSincronizar == null;

  int get _pendientes => resumen?.operacionesSinSincronizar ?? 0;

  /// Fotos de tickets sin subir: bloquean en los dos flujos (HU-AUTH-010 y HU-AUTH-013, decisión de
  /// Cristian «Foto sin sub», 03/11).
  int get _fotos => resumen?.fotosDeTicketsSinSubir ?? 0;

  /// Una cuenta suspendida con algo sin subir no puede eliminarse hasta que la reactiven.
  bool get _suspendidaConPendientes =>
      flujo.esBaja && cuentaSuspendida && (_pendientes > 0 || _fotos > 0);

  bool get _bloqueado => _sinConteo || _pendientes > 0 || _fotos > 0;

  bool get _casillasMarcadas => soloEsteTelefono && irreversible;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;
    final ocupado = sincronizando || recontando;
    final resumen = this.resumen;
    final sinRed = flujo.esBaja && sinConexion;
    final puedeContinuar = !_bloqueado && _casillasMarcadas && !ocupado && !sinRed;

    return Column(
      key: const Key('borrar_datos_resumen'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(flujo.explicacion, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        Text(flujo.encabezadoResumen, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: colores.borde),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              _Fila(
                icono: Icons.people_outline,
                titulo: 'Personas registradas en este teléfono',
                valor: resumen == null || _sinConteo ? '—' : '${resumen.personas}',
                valorKey: const Key('borrar_datos_personas'),
              ),
              const Divider(),
              _Fila(
                icono: Icons.event_note_outlined,
                titulo: 'Visitas registradas en este teléfono',
                valor: resumen == null || _sinConteo ? '—' : '${resumen.visitas}',
                valorKey: const Key('borrar_datos_visitas'),
              ),
              const Divider(),
              _Fila(
                icono: Icons.cloud_upload_outlined,
                titulo: 'Operaciones sin sincronizar',
                valor: _sinConteo ? '— ${TextosBorrado.noSePudieronContar}' : '$_pendientes',
                valorKey: const Key('borrar_datos_pendientes'),
              ),
              if (flujo.esBaja || _fotos > 0) ...[
                const Divider(),
                _Fila(
                  icono: Icons.photo_camera_outlined,
                  titulo: 'Fotos de tickets sin subir',
                  valor: resumen == null ? '—' : '$_fotos',
                  valorKey: const Key('borrar_datos_fotos'),
                ),
              ],
              const Divider(),
              _Fila(
                icono: Icons.cloud_outlined,
                titulo: 'Backup en Drive',
                valor: resumen == null
                    ? '—'
                    : resumen.hayBackupEnDrive
                    ? 'Sí, vas a elegir si se borra'
                    : 'No hay',
                valorKey: const Key('borrar_datos_backup'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_sinConteo)
          _BloqueoSinConteo(recontando: recontando, onReintentar: onReintentarConteo)
        else if (_pendientes > 0 || _fotos > 0)
          _BloqueoPendientes(
            // Una cuenta suspendida no puede subir nada: el aviso dice la causa en vez de mandar a
            // sincronizar (lo que mentiría) y no hay «Sincronizar ahora».
            mensajes: _suspendidaConPendientes
                ? const [FlujoBorrado.cuentaSuspendidaConPendientes]
                : [
                    if (_pendientes > 0) flujo.pendientes(_pendientes),
                    if (_fotos > 0) FlujoBorrado.fotosSinSubir(_fotos),
                  ],
            sincronizando: sincronizando,
            recontando: recontando,
            aviso: _suspendidaConPendientes ? null : avisoSincronizacion,
            onSincronizar: _suspendidaConPendientes ? null : onSincronizar,
            onIrASincronizacion: hayRechazadas && !_suspendidaConPendientes
                ? onIrASincronizacion
                : null,
          ),
        if (!_sinConteo && !_suspendidaConPendientes && (_pendientes > 0 || _fotos > 0)) ...[
          const SizedBox(height: 12),
          Text(
            _fotos > 0 && !flujo.esBaja ? FlujoBorrado.leyendaConFotos : flujo.leyendaBloqueo,
            key: const Key('borrar_datos_leyenda_bloqueo'),
            style: theme.textTheme.bodySmall?.copyWith(color: colores.gris),
          ),
        ],
        if (sinRed) ...[
          const SizedBox(height: 12),
          const _Aviso(
            key: Key('borrar_datos_resumen_sin_conexion'),
            icono: Icons.cloud_off_outlined,
            texto: FlujoBorrado.sinConexionBaja,
            anuncia: true,
          ),
        ],
        const SizedBox(height: 12),
        _Aviso(icono: Icons.info_outline, texto: flujo.datosDelSistema),
        const SizedBox(height: 8),
        const _Aviso(icono: Icons.lock_outline, texto: TextosBorrado.limiteBorrado),
        const SizedBox(height: 12),
        CheckboxListTile(
          key: const Key('borrar_datos_checkbox'),
          value: soloEsteTelefono,
          onChanged: ocupado ? null : (v) => onSoloEsteTelefono(v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(flujo.casillaPrimera),
        ),
        CheckboxListTile(
          key: const Key('borrar_datos_checkbox_irreversible'),
          value: irreversible,
          onChanged: ocupado ? null : (v) => onIrreversible(v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(flujo.casillaIrreversible),
        ),
        if (!_bloqueado && !_casillasMarcadas) ...[
          const SizedBox(height: 4),
          Text(
            TextosBorrado.faltanCasillas,
            key: const Key('borrar_datos_faltan_casillas'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('borrar_datos_continuar'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: puedeContinuar ? onContinuar : null,
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}

/// Artboard 02: hay operaciones sin subir. Se sincroniza antes de borrar; las que no se pueden
/// subir (`INVALID`) piden corregirlas.
class _BloqueoPendientes extends StatelessWidget {
  const _BloqueoPendientes({
    required this.mensajes,
    required this.sincronizando,
    required this.recontando,
    required this.aviso,
    required this.onSincronizar,
    this.onIrASincronizacion,
  });

  /// Lo que falta subir, uno por renglón (operaciones y, al eliminar la cuenta, fotos de tickets).
  final List<String> mensajes;
  final bool sincronizando;
  final bool recontando;
  final String? aviso;

  /// `null` si no se puede subir nada (cuenta suspendida): no hay «Sincronizar ahora».
  final VoidCallback? onSincronizar;

  /// «Ir al estado de sincronización»: solo con operaciones rechazadas que corregir.
  final VoidCallback? onIrASincronizacion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          key: const Key('borrar_datos_aviso_pendientes'),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      for (final mensaje in mensajes)
                        Text(
                          mensaje,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (aviso != null) ...[
          const SizedBox(height: 8),
          Text(
            aviso!,
            key: const Key('borrar_datos_aviso_sync'),
            style: theme.textTheme.bodyMedium,
          ),
        ],
        if (onSincronizar != null) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('borrar_datos_sincronizar'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: sincronizando || recontando ? null : onSincronizar,
            child: sincronizando || recontando
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          key: Key('borrar_datos_sincronizando'),
                          strokeWidth: 2.5,
                          semanticsLabel: 'Sincronizando',
                        ),
                      ),
                      SizedBox(width: 10),
                      Flexible(child: Text('Sincronizando…')),
                    ],
                  )
                : const Text('Sincronizar ahora'),
          ),
        ],
        if (onIrASincronizacion != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('borrar_datos_ir_a_sincronizacion'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: sincronizando || recontando ? null : onIrASincronizacion,
            child: const Text(FlujoBorrado.irAlEstadoDeSincronizacion, textAlign: TextAlign.center),
          ),
        ],
      ],
    );
  }
}

/// Artboard 03: no se pudo contar lo pendiente. Decisión de Cristian (29/09): también bloquea.
class _BloqueoSinConteo extends StatelessWidget {
  const _BloqueoSinConteo({required this.recontando, required this.onReintentar});

  final bool recontando;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('borrar_datos_sin_conteo'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(Icons.help_outline, color: theme.colorScheme.onErrorContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${TextosBorrado.noSePudieronContar}. ${TextosBorrado.reintentarConteo}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('borrar_datos_reintentar_conteo'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: recontando ? null : onReintentar,
          child: recontando
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    key: Key('borrar_datos_recontando'),
                    strokeWidth: 2.5,
                    semanticsLabel: 'Contando',
                  ),
                )
              : const Text('Reintentar'),
        ),
      ],
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.icono,
    required this.titulo,
    required this.valor,
    required this.valorKey,
  });

  final IconData icono;
  final String titulo;
  final String valor;
  final Key valorKey;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icono),
    title: Text(titulo),
    subtitle: Text(valor, key: valorKey, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Aviso extends StatelessWidget {
  const _Aviso({super.key, required this.icono, required this.texto, this.anuncia = false});

  final IconData icono;
  final String texto;

  /// El aviso aparece solo (se cortó la conexión): el lector de pantalla lo anuncia.
  final bool anuncia;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fila = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icono, size: 20)),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: theme.textTheme.bodyMedium)),
      ],
    );
    return anuncia ? Semantics(liveRegion: true, child: fila) : fila;
  }
}
