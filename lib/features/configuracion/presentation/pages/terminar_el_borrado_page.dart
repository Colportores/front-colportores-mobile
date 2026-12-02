import 'dart:async';

import 'package:dartz/dartz.dart' show Either;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart' show Failure, FailureBackupDriveNoBorrado;
import '../../../../core/theme/colores_colportaje.dart';
import '../../../auth/domain/entities/borrado_por_terminar.dart';
import '../../../auth/domain/entities/resumen_datos_locales.dart';
import '../../../auth/domain/usecases/borrar_datos_locales_use_case.dart' show PasoBorrado;
import '../../../auth/presentation/providers/aviso_sesion_notifier.dart';
import '../../../auth/presentation/providers/baja_cuenta_providers.dart';
import '../../../auth/presentation/providers/sesion_notifier.dart';
import '../flujo_borrado.dart';
import '../widgets/progreso_borrado.dart';
import 'borrar_datos_locales_page.dart' show TextosBorrado;
import 'configuracion_page.dart' show colorEncabezado;

/// Textos de «Terminar el borrado» (HU-AUTH-013, seguimiento #806). El diseño del pedido E1 todavía
/// no llegó a `main`: son una propuesta que dice qué pasó y qué hacer, con la vista 19 como base
/// (decisión del agente de decisiones, 01/12, P1 de #791: se reemplazan con el canvas).
abstract final class TextosTerminarBorrado {
  static const titulo = 'Terminar el borrado';
  static const encabezado = 'PRIVACIDAD Y DATOS';
  static const explicacion =
      'Tu cuenta ya está dada de baja y con ella ya no podés entrar. Falta terminar de borrar los '
      'datos de este teléfono y cerrar tu sesión. Para esto no necesitás conexión ni contraseña.';
  static const conDrive =
      'También vamos a borrar tu backup en Drive, como elegiste. Para eso sí hace falta conexión.';
  static const boton = 'Terminar el borrado';
}

/// «Terminar el borrado» (HU-AUTH-013, seguimiento #806; decisión del agente de decisiones, 01/12,
/// P2 de #791: nunca un callejón sin salida).
///
/// Es lo que ve la persona al abrir la app cuando el servidor ya confirmó la baja de su cuenta y la
/// app se cerró (o falló) antes de terminar de borrar el teléfono: con la baja, sus sesiones se
/// revocaron y no puede entrar ni sincronizar, así que lo único que le queda es esto. **No pide
/// conexión ni sesión ni contraseña**: la baja ya salió. Termina con el mismo caso de uso que
/// «Eliminar mi cuenta», en su reintento (no vuelve a pedir la baja, no cuenta lo pendiente: la
/// base no se abre), y al terminar la raíz muestra el login.
class TerminarElBorradoPage extends ConsumerStatefulWidget {
  const TerminarElBorradoPage({super.key, required this.borrado});

  /// Lo que quedó escrito al confirmarse la baja.
  final BorradoPorTerminar borrado;

  @override
  ConsumerState<TerminarElBorradoPage> createState() => _TerminarElBorradoPageState();
}

enum _Fase { inicio, borrando, fallaDrive, error }

class _TerminarElBorradoPageState extends ConsumerState<TerminarElBorradoPage> {
  _Fase _fase = _Fase.inicio;
  PasoBorrado _paso = PasoBorrado.borrandoDatos;
  ResultadoBorradoDatosLocales? _resultado;

  /// Si ya hubo un primer intento: el reintento de la falla de Drive pide borrarlo sí o sí.
  bool _incluirDrive = false;

  @override
  void initState() {
    super.initState();
    _incluirDrive = widget.borrado.incluirBackupDrive;
  }

  Future<void> _terminar({required bool incluirDrive}) async {
    // Doble toque, o un reintento encimado: una sola vez.
    if (_fase == _Fase.borrando) return;
    setState(() {
      _fase = _Fase.borrando;
      _paso = PasoBorrado.borrandoDatos;
      _incluirDrive = incluirDrive;
    });
    final Either<Failure, ResultadoBorradoDatosLocales> resultado;
    try {
      resultado = await ref
          .read(sesionProvider.notifier)
          .eliminarMiCuenta(
            incluirBackupDrive: incluirDrive,
            reintento: true,
            alAvanzar: (paso) {
              if (mounted) setState(() => _paso = paso);
            },
          );
    } on Object {
      // El dominio devuelve `Left`, pero la pantalla no puede quedar en «Borrando…» sin salida.
      if (mounted) setState(() => _fase = _Fase.error);
      return;
    }
    if (!mounted) return;
    resultado.fold((_) => setState(() => _fase = _Fase.error), (r) {
      if (r == ResultadoBorradoDatosLocales.completo) {
        _irAlLogin();
        return;
      }
      // Lo local ya se borró y no se restaura: de acá solo se reintenta Drive o se va al login.
      setState(() {
        _fase = _Fase.fallaDrive;
        _resultado = r;
      });
    });
  }

  /// El teléfono terminó de borrarse y la sesión se cerró: la marca ya no está, y la raíz vuelve a
  /// mirarla para mostrar el login.
  void _irAlLogin() {
    if (_fase == _Fase.fallaDrive) {
      // Se sale sin haber borrado el backup: el login lo recuerda (canvas de la vista 19).
      ref.read(avisoSesionProvider.notifier).mostrar(const FailureBackupDriveNoBorrado());
    }
    ref.invalidate(borradoPorTerminarAlAbrirProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = theme.extension<ColoresColportaje>()!;
    final trabajando = _fase == _Fase.borrando || _fase == _Fase.fallaDrive;

    return PopScope(
      // Mientras borra no se sale: el «atrás» dejaría el borrado corriendo sin nadie que muestre
      // cómo terminó.
      canPop: !trabajando,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (!trabajando) ...[
                const SizedBox(height: 16),
                Text(
                  TextosTerminarBorrado.encabezado,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorEncabezado(theme, colores),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(
                    TextosTerminarBorrado.titulo,
                    key: const Key('terminar_borrado_titulo'),
                    style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                  ),
                ),
                const SizedBox(height: 12),
              ] else
                const SizedBox(height: 48),
              _cuerpo(theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cuerpo(ThemeData theme) => switch (_fase) {
    _Fase.inicio => Column(
      key: const Key('terminar_borrado_inicio'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(TextosTerminarBorrado.explicacion, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        Text(FlujoBorrado.eliminarCuenta.datosDelSistema, style: theme.textTheme.bodyMedium),
        if (widget.borrado.incluirBackupDrive) ...[
          const SizedBox(height: 12),
          Text(
            TextosTerminarBorrado.conDrive,
            key: const Key('terminar_borrado_drive'),
            style: theme.textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('terminar_borrado_boton'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed: () => unawaited(_terminar(incluirDrive: widget.borrado.incluirBackupDrive)),
          child: const Text(TextosTerminarBorrado.boton, textAlign: TextAlign.center),
        ),
      ],
    ),
    _Fase.borrando => BorrandoDatos(paso: _paso, flujo: FlujoBorrado.eliminarCuenta),
    _Fase.fallaDrive => FallaBackupDrive(
      titulo: FlujoBorrado.eliminarCuenta.tituloFallaDrive,
      mensaje: _resultado == ResultadoBorradoDatosLocales.backupDriveNoBorradoSinConexion
          ? TextosBorrado.driveSinConexion
          : FlujoBorrado.eliminarCuenta.driveFallo,
      reintentando: false,
      onReintentar: () => unawaited(_terminar(incluirDrive: true)),
      onIrAlLogin: _irAlLogin,
    ),
    _Fase.error => ErrorAlBorrar(
      mensaje: FlujoBorrado.eliminarCuenta.errorBorrado,
      titulo: FlujoBorrado.eliminarCuenta.tituloError,
      // Reintentar es seguro: el borrado es idempotente y no vuelve a pedir la baja.
      onReintentar: () => unawaited(_terminar(incluirDrive: _incluirDrive)),
      // Esta pantalla es la primera de la app: no hay otra a la que volver.
      onVolver: null,
    ),
  };
}
