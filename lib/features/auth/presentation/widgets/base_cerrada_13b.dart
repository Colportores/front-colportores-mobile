import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../jornada/presentation/widgets/con_espera.dart';
import '../../../respaldo/presentation/textos_recuperacion.dart';
import '../../../respaldo/presentation/widgets/aviso_drive.dart';
import '../providers/base_cerrada_notifier.dart';

/// Textos de la vista 13, sección B («La base no abre», HU-AUTH-009 «Base cerrada»). Son los del
/// diseño del 30/11; los de estados que el diseño no dibuja están marcados **para confirmar**.
abstract final class TextosBaseCerrada {
  static const eyebrow = 'TUS DATOS';

  /// El literal de HU-AUTH-009 (escenario «Edge - el envoltorio por contraseña falta o está
  /// dañado»): B·02 y B·11.
  static const noAbre =
      'No pudimos abrir los datos guardados en este teléfono: se perdieron la llave que los '
      'protege y la copia que se abre con tu contraseña. No se borró nada.';

  /// Qué se pierde si empieza de nuevo (B·09), el literal del diseño: las personas y las notas nunca
  /// se suben, y las ventas se pierden solo si todavía no se subieron.
  static const pierde =
      'Los datos guardados en este teléfono no se pueden abrir sin la llave que los protege. Si '
      'empezás de nuevo, se borran: se pierden las personas y las notas (que nunca se suben) y las '
      'ventas que todavía no se subieron. Lo que ya se subió no se pierde. No se puede deshacer.';

  // B·02
  static const tituloNoAbre = 'No pudimos abrir tus datos';
  static const explicacion =
      'Vamos a intentar abrirlos con la copia de la llave que viaja con tu respaldo de Drive. No se '
      'borra nada sin que vos lo confirmes.';
  static const recuperar = 'Recuperar mis datos';

  // Los pasos (B·03, B·04, B·05, B·08).
  static const pasoCopia = 'Copia en Drive';
  static const pasoContrasena = 'Tu contraseña';
  static const pasoRespaldo = 'Respaldo';

  /// Para el lector de pantalla: cómo está cada paso (para confirmar).
  static const pasoHecho = 'listo';
  static const pasoEnCurso = 'en curso';
  static const pasoPendiente = 'pendiente';

  // B·03
  static const tituloBuscando = 'Buscando tu copia';
  static const soloLaCopia = 'Traemos solo la copia de la llave, no tu respaldo.';
  static const buscando = 'Buscando…';

  // B·04
  static const tituloConectar = 'Conectá tu Drive';
  static const perdioPermiso =
      'Este teléfono perdió el permiso para leer tu respaldo. Elegí la cuenta de Google de tu '
      'respaldo.';
  static const conectar = 'Conectar con Google';

  /// Para confirmar: la pantalla de Google abierta.
  static const conectando = 'Conectando…';

  /// B·04 con el Drive en otra cuenta de Google (#847; el diseño no lo dibuja, la hoja es la de
  /// 16E). Textos definitivos (decisión del 06/12, mapa §2): lo que se ve mientras se abre la hoja.
  static const otraCuenta =
      'Tu Drive quedó conectado a otra cuenta de Google, distinta de la de tu respaldo. Elegí '
      'con cuál seguir para buscar tu copia.';
  static const elegirCuenta = 'Elegir la cuenta';

  // B·05 y B·06
  static const tituloContrasena = 'Confirmá tu contraseña';
  static const encontramos = 'Encontramos la copia de la llave. Se abre con tu contraseña.';
  static const campo = 'CONTRASEÑA';
  static const abrir = 'Abrir mis datos';

  /// Para confirmar: probando la contraseña con la copia (1 a 2 s por copia).
  static const abriendo = 'Abriendo…';
  static const contrasenaNoAbre =
      'Esa contraseña no abre la copia. Probá de nuevo con la de tu cuenta.';

  // B·07
  static const tituloAbiertos = 'Tus datos están de vuelta';
  static const abiertos = 'Abrimos tus datos como estaban';
  static const abiertosDetalle =
      'Con la copia de tu respaldo. No se perdió nada, ni lo que no llegó a subirse.';
  static const seguir = 'Seguir';

  // B·08
  static const tituloRestaurar = 'Restaurá tu último respaldo';
  static const ultimoRespaldo = 'Último respaldo';

  /// La fecha del último respaldo como en el diseño (13B·08): «hoy 21:00», «ayer 21:00» y, si es más
  /// vieja, «22/10 a las 03:10». Todo en la hora del teléfono.
  static String fechaDelRespaldo(DateTime fecha, DateTime ahora) {
    final f = fecha.toLocal();
    final a = ahora.toLocal();
    final hora = '${_dos(f.hour)}:${_dos(f.minute)}';
    if (_mismoDia(f, a)) return 'hoy $hora';
    if (_mismoDia(f, DateTime(a.year, a.month, a.day - 1))) return 'ayer $hora';
    return TextosRecuperacion.diaYHora(f);
  }

  /// «Se pierde lo que cargaste después de ayer a las 21:00 y no se subió.» (con «de hoy a las …» o,
  /// si el respaldo es más viejo, «del 22/10 a las 03:10»).
  static String sePierdeDespuesDe(DateTime fecha, DateTime ahora) {
    final f = fecha.toLocal();
    final a = ahora.toLocal();
    final hora = '${_dos(f.hour)}:${_dos(f.minute)}';
    final cuando = _mismoDia(f, a)
        ? 'de hoy a las $hora'
        : _mismoDia(f, DateTime(a.year, a.month, a.day - 1))
        ? 'de ayer a las $hora'
        : 'del ${TextosRecuperacion.diaYHora(f)}';
    return 'Se pierde lo que cargaste después $cuando y no se subió.';
  }

  static String _dos(int n) => n.toString().padLeft(2, '0');

  static bool _mismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static const restaurar = 'Restaurar el respaldo';

  /// Para confirmar: el instante entre el toque y la preparación de la base nueva.
  static const restaurando = 'Restaurando…';

  // B·09 y B·10
  static const tituloSinRespaldo = 'No tenés respaldo';
  static const empezarDeNuevo = 'Empezar de nuevo';
  static const hojaTitulo = '¿Borrar los datos de este teléfono?';
  static const hojaTexto =
      'Se borran las personas, las notas y las ventas que no se subieron. Lo que ya se subió '
      'vuelve cuando entres.';
  static const hojaSi = 'Sí, borrar y empezar de nuevo';
  static const hojaNo = 'No, volver';

  // B·11
  static const sinConexion =
      'Necesitás conexión para buscar la copia en tu respaldo. Conectate y tocá «Reintentar».';
  static const reintentar = 'Reintentar';

  /// Para confirmar: la búsqueda en Drive falló por otra cosa (el diseño no lo dibuja).
  static const falloBusqueda =
      'No pudimos buscar la copia en tu Drive. Probá de nuevo en unos minutos.';
}

/// El cuerpo y las acciones de «la base no abre» (vista 13, B·02 a B·11), para la pantalla de la
/// preparación de la DB local: va con su eyebrow ([TextosBaseCerrada.eyebrow]), su título arriba y
/// las acciones al pie.
///
/// La pantalla le pasa lo que es suyo: el campo de la contraseña ([password]), el estilo del título
/// ([titulo]), «Contactar a soporte» con el código del error y su aviso, «Cerrar sesión» y la hoja
/// de «Empezar de nuevo» ([alEmpezarDeNuevo], B·10). «Cerrar sesión» está en todos los estados
/// salvo mientras busca y en «Tus datos están de vuelta»: nadie queda encerrado.
({List<Widget> cuerpo, List<Widget> acciones}) piezasBaseCerrada({
  required BuildContext context,
  required EstadoBaseCerrada estado,
  required BaseCerradaNotifier notifier,
  required TextEditingController password,
  required Widget Function(String texto) titulo,
  required Widget botonSoporte,
  required Widget botonCerrarSesion,
  required VoidCallback alEmpezarDeNuevo,
  required VoidCallback alElegirLaCuenta,
  Widget? avisoSoporte,
}) {
  final theme = Theme.of(context);
  // El título se anuncia al cambiar de paso.
  Widget tituloVivo(String texto) => Semantics(liveRegion: true, child: titulo(texto));
  final soporte = [?avisoSoporte];

  switch (estado) {
    case BaseCerradaNoAbre():
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloNoAbre),
          const AvisoDrive(
            key: Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.error,
            texto: TextosBaseCerrada.noAbre,
          ),
          Text(TextosBaseCerrada.explicacion, style: theme.textTheme.bodyMedium),
          ...soporte,
        ],
        acciones: [
          FilledButton(
            key: const Key('base_cerrada_recuperar'),
            onPressed: () => unawaited(notifier.recuperar()),
            child: const Text(TextosBaseCerrada.recuperar),
          ),
          botonSoporte,
          botonCerrarSesion,
        ],
      );

    case BaseCerradaBuscando():
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloBuscando),
          const PasosBaseCerrada(
            copia: EstadoPasoBaseCerrada.enCurso,
            contrasena: EstadoPasoBaseCerrada.pendiente,
            respaldo: EstadoPasoBaseCerrada.pendiente,
          ),
          _apoyo(theme, TextosBaseCerrada.soloLaCopia),
          ...soporte,
        ],
        acciones: [
          _botonPrincipal(
            context,
            clave: 'base_cerrada_buscando',
            texto: TextosBaseCerrada.buscando,
            ocupado: true,
            alTocar: null,
          ),
          botonSoporte,
        ],
      );

    case BaseCerradaSinPermisoDeDrive(:final aviso, :final conectando):
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloConectar),
          const PasosBaseCerrada(
            copia: EstadoPasoBaseCerrada.enCurso,
            contrasena: EstadoPasoBaseCerrada.pendiente,
            respaldo: EstadoPasoBaseCerrada.pendiente,
          ),
          const AvisoDrive(
            key: Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.info,
            texto: TextosBaseCerrada.perdioPermiso,
          ),
          if (aviso != null)
            AvisoDrive(
              key: const Key('base_cerrada_aviso_drive'),
              clase: aviso is FailureDriveCancelado ? ClaseAvisoDrive.info : ClaseAvisoDrive.error,
              texto: aviso.mensaje,
            ),
          ...soporte,
        ],
        acciones: [
          _botonPrincipal(
            context,
            clave: 'base_cerrada_conectar',
            texto: conectando ? TextosBaseCerrada.conectando : TextosBaseCerrada.conectar,
            ocupado: conectando,
            alTocar: () => unawaited(notifier.conectarDrive()),
          ),
          botonSoporte,
          botonCerrarSesion,
        ],
      );

    case BaseCerradaOtraCuentaDeDrive():
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloConectar),
          const PasosBaseCerrada(
            copia: EstadoPasoBaseCerrada.enCurso,
            contrasena: EstadoPasoBaseCerrada.pendiente,
            respaldo: EstadoPasoBaseCerrada.pendiente,
          ),
          const AvisoDrive(
            key: Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.info,
            texto: TextosBaseCerrada.otraCuenta,
          ),
          ...soporte,
        ],
        acciones: [
          FilledButton(
            key: const Key('base_cerrada_elegir_cuenta'),
            onPressed: alElegirLaCuenta,
            child: const Text(TextosBaseCerrada.elegirCuenta),
          ),
          botonSoporte,
          botonCerrarSesion,
        ],
      );

    case BaseCerradaPideContrasena(:final error, :final abriendo):
      final noAbre = error is FailurePasswordNoAbreDatos;
      void enviar() => unawaited(notifier.abrir(password.text));
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloContrasena),
          const PasosBaseCerrada(
            copia: EstadoPasoBaseCerrada.hecho,
            contrasena: EstadoPasoBaseCerrada.enCurso,
            respaldo: EstadoPasoBaseCerrada.pendiente,
          ),
          // B·06 no lo repite: el error del campo dice qué hacer.
          if (!noAbre) Text(TextosBaseCerrada.encontramos, style: theme.textTheme.bodyMedium),
          CampoContrasenaBaseCerrada(
            controller: password,
            error: switch (error) {
              null => null,
              FailurePasswordNoAbreDatos() => TextosBaseCerrada.contrasenaNoAbre,
              FailureValidacion(:final campos) => campos['password'] ?? error.mensaje,
              Failure(:final mensaje) => mensaje,
            },
            habilitado: !abriendo,
            alEnviar: enviar,
          ),
          if (noAbre) ...soporte,
        ],
        acciones: [
          _botonPrincipal(
            context,
            clave: 'base_cerrada_abrir',
            texto: abriendo ? TextosBaseCerrada.abriendo : TextosBaseCerrada.abrir,
            ocupado: abriendo,
            alTocar: enviar,
          ),
          // B·05 no lleva soporte; B·06 sí (el diseño).
          if (noAbre && !abriendo) botonSoporte,
          if (!abriendo) botonCerrarSesion,
        ],
      );

    case BaseCerradaAbierta():
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloAbiertos),
          const _Logrado(
            titulo: TextosBaseCerrada.abiertos,
            detalle: TextosBaseCerrada.abiertosDetalle,
          ),
        ],
        acciones: [
          FilledButton(
            key: const Key('base_cerrada_seguir'),
            onPressed: () => unawaited(notifier.continuar()),
            child: const Text(TextosBaseCerrada.seguir),
          ),
        ],
      );

    case BaseCerradaRestaurar(:final fecha, :final restaurando):
      final ahora = DateTime.now();
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloRestaurar),
          const PasosBaseCerrada(
            copia: EstadoPasoBaseCerrada.hecho,
            contrasena: EstadoPasoBaseCerrada.hecho,
            respaldo: EstadoPasoBaseCerrada.enCurso,
          ),
          _Dato(
            etiqueta: TextosBaseCerrada.ultimoRespaldo,
            valor: TextosBaseCerrada.fechaDelRespaldo(fecha, ahora),
          ),
          AvisoDrive(
            key: const Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.advertencia,
            texto: TextosBaseCerrada.sePierdeDespuesDe(fecha, ahora),
          ),
          ...soporte,
        ],
        acciones: [
          _botonPrincipal(
            context,
            clave: 'base_cerrada_restaurar',
            texto: restaurando ? TextosBaseCerrada.restaurando : TextosBaseCerrada.restaurar,
            ocupado: restaurando,
            alTocar: () => unawaited(notifier.restaurar()),
          ),
          botonSoporte,
          if (!restaurando) botonCerrarSesion,
        ],
      );

    case BaseCerradaSinRespaldo(:final borrando):
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloSinRespaldo),
          const AvisoDrive(
            key: Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.advertencia,
            texto: TextosBaseCerrada.pierde,
          ),
          ...soporte,
        ],
        acciones: [
          // El único lugar donde el botón que borra es el principal (B·09).
          FilledButton(
            key: const Key('base_cerrada_empezar_de_nuevo'),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: borrando ? null : alEmpezarDeNuevo,
            child: const Text(TextosBaseCerrada.empezarDeNuevo),
          ),
          botonSoporte,
          if (!borrando) botonCerrarSesion,
        ],
      );

    case BaseCerradaSinConexion():
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloNoAbre),
          const AvisoDrive(
            key: Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.error,
            texto: TextosBaseCerrada.noAbre,
          ),
          const AvisoDrive(
            key: Key('base_cerrada_sin_conexion'),
            clase: ClaseAvisoDrive.sinConexion,
            texto: TextosBaseCerrada.sinConexion,
          ),
          ...soporte,
        ],
        acciones: [
          FilledButton(
            key: const Key('base_cerrada_reintentar'),
            onPressed: () => unawaited(notifier.recuperar()),
            child: const Text(TextosBaseCerrada.reintentar),
          ),
          botonSoporte,
          botonCerrarSesion,
        ],
      );

    case BaseCerradaFallo(:final falla):
      return (
        cuerpo: [
          tituloVivo(TextosBaseCerrada.tituloNoAbre),
          AvisoDrive(
            key: const Key('base_cerrada_aviso'),
            clase: ClaseAvisoDrive.error,
            texto: falla?.mensaje ?? TextosBaseCerrada.falloBusqueda,
          ),
          ...soporte,
        ],
        acciones: [
          FilledButton(
            key: const Key('base_cerrada_reintentar'),
            onPressed: () => unawaited(notifier.recuperar()),
            child: const Text(TextosBaseCerrada.reintentar),
          ),
          botonSoporte,
          botonCerrarSesion,
        ],
      );
  }
}

/// B·10: «¿Borrar los datos de este teléfono?». Devuelve `true` solo con «Sí, borrar y empezar de
/// nuevo»; «No, volver», atrás o tocar afuera la cierran sin borrar nada.
Future<bool> preguntarBorrarLosDatosDelTelefono(BuildContext context) async {
  final si = await mostrarHojaInferior<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const HojaBorrarLosDatosDelTelefono(),
  );
  return si ?? false;
}

/// La hoja de B·10. El botón que borra va primero y en rojo; «No, volver» debajo.
class HojaBorrarLosDatosDelTelefono extends StatelessWidget {
  const HojaBorrarLosDatosDelTelefono({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    // Un segundo toque mientras la hoja se cierra no cierra la pantalla de abajo.
    void cerrar(bool valor) {
      if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(valor);
    }

    return SingleChildScrollView(
      key: const Key('base_cerrada_hoja'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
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
          ),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(TextosBaseCerrada.hojaTitulo, style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: 8),
          Text(TextosBaseCerrada.hojaTexto, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('base_cerrada_confirmar_borrar'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => cerrar(true),
            child: const Text(TextosBaseCerrada.hojaSi),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('base_cerrada_no_borrar'),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => cerrar(false),
            child: const Text(TextosBaseCerrada.hojaNo),
          ),
        ],
      ),
    );
  }
}

/// El campo «CONTRASEÑA» de B·05 y B·06, con el ojo para mostrarla. El [controller] es de la
/// pantalla; el error va debajo del campo.
class CampoContrasenaBaseCerrada extends StatefulWidget {
  const CampoContrasenaBaseCerrada({
    super.key,
    required this.controller,
    required this.error,
    required this.habilitado,
    required this.alEnviar,
  });

  final TextEditingController controller;
  final String? error;
  final bool habilitado;
  final VoidCallback alEnviar;

  @override
  State<CampoContrasenaBaseCerrada> createState() => _CampoContrasenaBaseCerradaState();
}

class _CampoContrasenaBaseCerradaState extends State<CampoContrasenaBaseCerrada> {
  bool _mostrar = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          TextosBaseCerrada.campo,
          style: theme.textTheme.labelMedium?.copyWith(color: colores.gris),
        ),
        Semantics(
          label: 'Contraseña',
          textField: true,
          child: TextField(
            key: const Key('base_cerrada_password'),
            controller: widget.controller,
            enabled: widget.habilitado,
            obscureText: !_mostrar,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => widget.alEnviar(),
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              errorText: widget.error,
              errorMaxLines: 6,
              suffixIcon: IconButton(
                key: const Key('base_cerrada_mostrar_password'),
                tooltip: _mostrar ? 'Ocultar contraseña' : 'Mostrar contraseña',
                icon: Icon(
                  _mostrar ? Icons.visibility_off : Icons.visibility,
                  color: colores.placeholder,
                  size: 20,
                ),
                onPressed: () => setState(() => _mostrar = !_mostrar),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cómo está cada uno de los tres caminos.
enum EstadoPasoBaseCerrada { hecho, enCurso, pendiente }

/// Los tres caminos de «la base no abre»: la copia en Drive, la contraseña y el respaldo. Uno por
/// renglón, para que con la letra grande en un teléfono angosto nada se corte.
class PasosBaseCerrada extends StatelessWidget {
  const PasosBaseCerrada({
    super.key,
    required this.copia,
    required this.contrasena,
    required this.respaldo,
  });

  final EstadoPasoBaseCerrada copia;
  final EstadoPasoBaseCerrada contrasena;
  final EstadoPasoBaseCerrada respaldo;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('base_cerrada_pasos'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      _Paso(TextosBaseCerrada.pasoCopia, copia),
      _Paso(TextosBaseCerrada.pasoContrasena, contrasena),
      _Paso(TextosBaseCerrada.pasoRespaldo, respaldo),
    ],
  );
}

class _Paso extends StatelessWidget {
  const _Paso(this.texto, this.estado);

  final String texto;
  final EstadoPasoBaseCerrada estado;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    final (icono, color, fondo, como) = switch (estado) {
      EstadoPasoBaseCerrada.hecho => (
        Icons.check,
        colores.exito,
        colores.exitoFondo,
        TextosBaseCerrada.pasoHecho,
      ),
      EstadoPasoBaseCerrada.enCurso => (
        Icons.more_horiz,
        theme.colorScheme.onPrimary,
        theme.colorScheme.primary,
        TextosBaseCerrada.pasoEnCurso,
      ),
      EstadoPasoBaseCerrada.pendiente => (
        Icons.lock_outline,
        colores.gris,
        colores.rellenoSuave,
        TextosBaseCerrada.pasoPendiente,
      ),
    };
    return Semantics(
      label: '$texto, $como',
      excludeSemantics: true,
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
            child: Icon(icono, size: 16, color: color),
          ),
          Expanded(
            child: Text(
              texto,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: estado == EstadoPasoBaseCerrada.enCurso ? FontWeight.w600 : null,
                color: estado == EstadoPasoBaseCerrada.pendiente ? colores.gris : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «Último respaldo · 22/10 a las 03:10» (B·08).
class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    return MergeSemantics(
      child: Wrap(
        key: const Key('base_cerrada_ultimo_respaldo'),
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(etiqueta, style: theme.textTheme.bodyMedium?.copyWith(color: colores.gris)),
          Text(valor, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// El ✓ de «Tus datos están de vuelta» (B·07).
class _Logrado extends StatelessWidget {
  const _Logrado({required this.titulo, required this.detalle});

  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colores = context.colores;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        spacing: 12,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: colores.exitoFondo, shape: BoxShape.circle),
              child: Icon(Icons.check, size: 32, color: colores.exito),
            ),
          ),
          Semantics(
            liveRegion: true,
            child: Text(
              titulo,
              key: const Key('base_cerrada_abiertos'),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ),
          Text(detalle, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

Widget _apoyo(ThemeData theme, String texto) => Text(
  texto,
  style: theme.textTheme.bodyMedium?.copyWith(color: theme.extension<ColoresColportaje>()!.gris),
);

/// El botón principal; [ocupado] lo apaga con el círculo girando y el texto de lo que hace.
Widget _botonPrincipal(
  BuildContext context, {
  required String clave,
  required String texto,
  required bool ocupado,
  required VoidCallback? alTocar,
}) => FilledButton(
  key: Key(clave),
  style: ocupado ? ConEspera.estiloDelBoton(context) : null,
  onPressed: ocupado ? null : alTocar,
  child: ocupado ? ConEspera(texto) : Text(texto),
);
