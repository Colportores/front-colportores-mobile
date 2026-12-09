import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/conectividad/conectividad_providers.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/presentation/mensaje_para.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../jornada/presentation/widgets/con_espera.dart';
import '../../../respaldo/presentation/widgets/aviso_drive.dart';
import '../../../tiles/domain/services/puertos_descarga.dart' show TipoConexion;
import '../providers/copia_de_la_llave_notifier.dart';

/// Textos de la vista 13, sección C («Copia llave», HU-AUTH-009).
abstract final class TextosCopiaDeLaLlave {
  /// La franja de «Hoy» (13C·01) y el título de la hoja (13C·02): el literal de la HU.
  static const pedido = 'Confirmá tu contraseña para proteger tus datos.';
  static const confirmarAhora = 'Confirmar ahora';
  static const noSePudo =
      'No pudimos confirmar tu contraseña. Seguí trabajando y probá de nuevo con «Confirmar ahora».';
  static const explicacion =
      'Rehacemos la copia de la llave que te deja abrir tus datos si el teléfono pierde la suya. '
      'Podés seguir trabajando igual.';
  static const campo = 'CONTRASEÑA';
  static const confirmar = 'Confirmar';
  static const confirmando = 'Confirmando…';
  static const cancelar = 'Cancelar';
  static const equivocada =
      'Esa no es tu contraseña. Probá de nuevo, o tocá «Cancelar» y seguí trabajando.';
  static const listo = 'Listo: tus datos quedaron protegidos.';

  /// Sin conexión: «Necesitás conexión para confirmar tu contraseña.» (`mensajePara`).
  static const accionConfirmar = 'confirmar tu contraseña.';
}

/// La franja de la copia de la llave arriba de «Hoy» (vista 13, 13C·01 y 13C·06; HU-AUTH-009, «Copia
/// llave»): la DB abrió, pero la copia de la llave falta o está dañada. «Confirmar ahora» abre la
/// hoja que pide la contraseña (13C·02). Está mientras la copia siga caída y haya señal (sin señal no
/// se muestra: la pide cuando vuelva), y **nunca bloquea nada**: es un aviso más de la franja de Hoy. Sin nada que pedir no ocupa lugar.
///
/// Si la última confirmación falló por algo que no es la contraseña, arriba va el aviso de error
/// (13C·06). Al rehacerse la copia, la franja se va y sale «Listo: tus datos quedaron protegidos.»
/// (13C·05).
///
/// Con [visible] en `false` (el teclado abierto en «Hoy», como los demás avisos) no dibuja nada pero
/// sigue montada: el aviso de listo sale aunque la hoja se haya cerrado con el teclado abierto.
class FranjaCopiaDeLaLlave extends ConsumerStatefulWidget {
  const FranjaCopiaDeLaLlave({super.key, this.visible = true});

  final bool visible;

  @override
  ConsumerState<FranjaCopiaDeLaLlave> createState() => _FranjaCopiaDeLaLlaveState();
}

class _FranjaCopiaDeLaLlaveState extends ConsumerState<FranjaCopiaDeLaLlave> {
  /// La hoja está abierta: un segundo toque en «Confirmar ahora» no abre otra.
  bool _hojaAbierta = false;

  Future<void> _abrirHoja() async {
    if (_hojaAbierta) return;
    _hojaAbierta = true;
    ref.read(copiaDeLaLlaveProvider.notifier).alAbrirLaHoja();
    try {
      await mostrarHojaInferior<void>(
        context: context,
        isScrollControlled: true,
        // Con el campo y el teclado, arrastrar no la cierra: se cierra con «Cancelar» o atrás.
        enableDrag: false,
        builder: (_) => const HojaCopiaDeLaLlave(),
      );
    } finally {
      _hojaAbierta = false;
    }
  }

  void _avisarListo() {
    if (!mounted) return;
    ref.read(copiaDeLaLlaveProvider.notifier).listoAvisado();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(key: Key('copia_llave_listo'), content: Text(TextosCopiaDeLaLlave.listo)),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(copiaDeLaLlaveProvider.select((e) => e.listo), (antes, ahora) {
      // Después del cuadro: la hoja puede estar cerrándose todavía.
      if (ahora) WidgetsBinding.instance.addPostFrameCallback((_) => _avisarListo());
    });
    final estado = ref.watch(copiaDeLaLlaveProvider);
    // Sin señal la franja no sale (HU-AUTH-009: «sin señal, me la pide cuando haya»); vuelve sola al
    // volver la señal. Mientras no se sabe cómo está el teléfono, se muestra.
    final sinSenal = ref.watch(conexionProvider).value == TipoConexion.sinConexion;
    if (!estado.caida || !widget.visible || sinSenal) return const SizedBox.shrink();
    return Padding(
      key: const Key('copia_llave_franja'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (estado.noSePudo)
            const AvisoDrive(
              key: Key('copia_llave_error'),
              clase: ClaseAvisoDrive.error,
              texto: TextosCopiaDeLaLlave.noSePudo,
            ),
          AvisoDrive(
            key: const Key('copia_llave_pedido'),
            clase: ClaseAvisoDrive.info,
            texto: TextosCopiaDeLaLlave.pedido,
            accion: TextosCopiaDeLaLlave.confirmarAhora,
            alAccionar: () => unawaited(_abrirHoja()),
          ),
        ],
      ),
    );
  }
}

/// La hoja de «Confirmar ahora» (13C·02 a 13C·04): pide la contraseña de la cuenta, la confirma
/// contra el servidor y rehace la copia de la llave. «Cancelar» la cierra y la franja sigue. Con la
/// contraseña equivocada, vacía o sin conexión, el error va debajo del campo y la hoja sigue
/// abierta; mientras confirma, el botón dice «Confirmando…», está apagado y la hoja no se cierra.
class HojaCopiaDeLaLlave extends ConsumerStatefulWidget {
  const HojaCopiaDeLaLlave({super.key});

  @override
  ConsumerState<HojaCopiaDeLaLlave> createState() => _HojaCopiaDeLaLlaveState();
}

class _HojaCopiaDeLaLlaveState extends ConsumerState<HojaCopiaDeLaLlave> {
  final _password = TextEditingController();
  bool _mostrarPassword = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    final notifier = ref.read(copiaDeLaLlaveProvider.notifier);
    // Doble toque, o el «Listo» del teclado durante la confirmación: el notifier no manda otro.
    if (ref.read(copiaDeLaLlaveProvider).confirmando) return;
    final resultado = await notifier.confirmar(_password.text);
    if (!mounted) return;
    switch (resultado) {
      case ResultadoConfirmarCopia.listo || ResultadoConfirmarCopia.noSePudo:
        Navigator.of(context).pop();
      case ResultadoConfirmarCopia.errorDeContrasena:
        break;
      case ResultadoConfirmarCopia.ignorado:
        // Se cerró la sesión o la copia ya no está caída: no queda nada que confirmar.
        if (!ref.read(copiaDeLaLlaveProvider).caida) Navigator.of(context).pop();
    }
  }

  static String? _textoDelError(Failure? error) => switch (error) {
    null => null,
    FailureValidacion(:final campos) => campos['password'] ?? error.mensaje,
    FailureCredencialesInvalidas() => TextosCopiaDeLaLlave.equivocada,
    FailureSinConexion() => mensajePara(error, accion: TextosCopiaDeLaLlave.accionConfirmar),
    Failure(:final mensaje) => mensaje,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    final estado = ref.watch(copiaDeLaLlaveProvider);
    final confirmando = estado.confirmando;
    return PopScope(
      // Mientras confirma no se cierra: ni con atrás ni tocando afuera (13C·04).
      canPop: !confirmando,
      // El teclado achica el alto de la hoja (no se suma como relleno adentro del scroll): el campo
      // enfocado se desplaza hasta quedar sobre el teclado, también con el texto al 200 %.
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          key: const Key('copia_llave_hoja'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Asa(),
              const SizedBox(height: 14),
              Semantics(
                header: true,
                child: Text(TextosCopiaDeLaLlave.pedido, style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 8),
              Text(TextosCopiaDeLaLlave.explicacion, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              Text(
                TextosCopiaDeLaLlave.campo,
                style: theme.textTheme.labelMedium?.copyWith(color: colores.gris),
              ),
              const SizedBox(height: 6),
              Semantics(
                label: 'Contraseña',
                textField: true,
                child: TextField(
                  key: const Key('copia_llave_password'),
                  controller: _password,
                  autofocus: true,
                  enabled: !confirmando,
                  obscureText: !_mostrarPassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => unawaited(_confirmar()),
                  style: theme.textTheme.bodyLarge,
                  decoration: InputDecoration(
                    errorText: _textoDelError(estado.errorDeContrasena),
                    errorMaxLines: 6,
                    suffixIcon: IconButton(
                      key: const Key('copia_llave_mostrar_password'),
                      tooltip: _mostrarPassword ? 'Ocultar contraseña' : 'Mostrar contraseña',
                      icon: Icon(
                        _mostrarPassword ? Icons.visibility_off : Icons.visibility,
                        color: colores.placeholder,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _mostrarPassword = !_mostrarPassword),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('copia_llave_confirmar'),
                style: confirmando
                    ? ConEspera.estiloDelBoton(
                        context,
                      ).merge(FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)))
                    : FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: confirmando ? null : () => unawaited(_confirmar()),
                child: confirmando
                    ? const ConEspera(TextosCopiaDeLaLlave.confirmando)
                    : const Text(TextosCopiaDeLaLlave.confirmar),
              ),
              if (!confirmando) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('copia_llave_cancelar'),
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(TextosCopiaDeLaLlave.cancelar),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Asa extends StatelessWidget {
  const _Asa();

  @override
  Widget build(BuildContext context) {
    final colores = context.colores;
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: colores.bordeInput,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}
