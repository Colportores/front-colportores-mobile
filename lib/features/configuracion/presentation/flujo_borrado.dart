import '../../auth/domain/services/frase_borrado.dart';
import 'pages/borrar_datos_locales_page.dart' show TextosBorrado;

/// Los dos flujos que comparten las pantallas de la vista 19 (resumen con casillas, confirmación
/// final con frase y contraseña, progreso y fallas): borrar los datos de este teléfono (HU-AUTH-010)
/// y eliminar la cuenta (HU-AUTH-013), que además da de baja la cuenta en el servidor y por eso
/// **necesita conexión**.
///
/// Los textos de [datosLocales] son los de HU-AUTH-010 y la vista 19, sin cambios. Los de
/// [eliminarCuenta] son la propuesta con la vista 19 como base (pedido E1, docs#223); los que no
/// están en la HU ni en el canvas se confirman con el diseño.
enum FlujoBorrado {
  datosLocales,
  eliminarCuenta;

  bool get esBaja => this == eliminarCuenta;

  /// El prefijo de la frase que se escribe: `BORRAR-DATOS-` o `ELIMINAR-CUENTA-` (HU-AUTH-013).
  String get prefijoFrase => esBaja ? FraseBorrado.prefijoBaja : FraseBorrado.prefijo;

  String get titulo => esBaja ? 'Eliminar mi cuenta' : 'Borrar datos locales';

  String get tituloConfirmacion => esBaja ? 'Confirmá la baja de tu cuenta' : 'Confirmá el borrado';

  String get explicacion => esBaja
      ? 'Vamos a dar de baja tu cuenta, borrar todos los datos de este teléfono y cerrar tu '
            'sesión. En nuestro sistema se conservan tu nombre, tu correo y el historial de tu '
            'trabajo, y con esta cuenta ya no vas a poder entrar.'
      : TextosBorrado.explicacion;

  String get encabezadoResumen => TextosBorrado.encabezadoResumen;

  String get datosDelSistema => esBaja
      ? 'En nuestro sistema se conservan tu nombre, tu correo y el historial de tu trabajo. Tu '
            'coordinador conserva tus ventas.'
      : TextosBorrado.datosDelSistema;

  String get casillaPrimera => esBaja
      ? 'Entiendo que mi cuenta se da de baja y que ya no voy a poder entrar con ella.'
      : TextosBorrado.casillaSoloEsteTelefono;

  String get casillaIrreversible => TextosBorrado.casillaIrreversible;

  /// Lo que bloquea «Continuar» (artboard 02): operaciones sin sincronizar.
  String pendientes(int n) => esBaja
      ? (n == 1
            ? 'Tenés 1 operación sin sincronizar. Sincronizala antes de eliminar tu cuenta.'
            : 'Tenés $n operaciones sin sincronizar. Sincronizalas antes de eliminar tu cuenta.')
      : TextosBorrado.pendientes(n);

  /// Fotos de tickets sin subir (HU-AUTH-013; literal de la decisión «Foto sin sub», 03/11).
  static String fotosSinSubir(int n) => n == 1
      ? 'Tenés 1 foto de ticket sin subir. Conectate para que suba antes de seguir.'
      : 'Tenés $n fotos de tickets sin subir. Conectate para que suban antes de seguir.';

  /// Con fotos sin subir también en «Borrar datos locales» (HU-AUTH-010, decisión «Foto sin sub»): la
  /// misma frase que ya usa «Eliminar mi cuenta».
  static const leyendaConFotos =
      '“Continuar” se habilita cuando no quedan operaciones ni fotos sin subir.';

  /// Cuenta suspendida con algo sin subir (seguimiento #806, QA de #807 P1; decisión del orquestador,
  /// 01/12, por el mapa de decisiones): el push de una cuenta suspendida se rechaza (`CS004`), así que
  /// «Sincronizar ahora» no podría subir nada. Dice la causa y que lo pendiente se queda en el
  /// teléfono (HU-AUTH-013: nunca se pierde una venta).
  static const cuentaSuspendidaConPendientes =
      'Tu cuenta está suspendida: lo que tenés sin subir queda en este teléfono hasta que te la '
      'reactiven. No podés eliminarla hasta entonces.';

  /// Lo que se ofrece en el aviso de operaciones rechazadas (QA de #807 P2): la acción a mano.
  static const irAlEstadoDeSincronizacion = 'Ir al estado de sincronización';

  String get leyendaBloqueo => esBaja
      ? '“Continuar” se habilita cuando no quedan operaciones ni fotos sin subir.'
      : TextosBorrado.leyendaBloqueo;

  String get subtituloConfirmacion => esBaja
      ? 'Se da de baja tu cuenta, se cierra tu sesión y no se puede deshacer.'
      : TextosBorrado.subtituloConfirmacion;

  String get confirmarFinal => esBaja ? 'Sí, eliminar mi cuenta' : TextosBorrado.confirmarFinal;

  /// Sin conexión: la baja la da el servidor, así que no sigue (HU-AUTH-013; literal de la HU).
  static const sinConexionBaja = 'Necesitás conexión para eliminar tu cuenta.';

  String get tituloProgreso => esBaja ? 'Eliminando tu cuenta' : 'Borrando datos';

  String get tituloError =>
      esBaja ? 'No pudimos eliminar tu cuenta' : 'No pudimos borrar tus datos';

  String get textoVolver => esBaja ? 'Volver' : 'Volver a Configuración';

  /// Artboard 07: Drive no se borró y lo local sí.
  String get tituloFallaDrive =>
      esBaja ? 'Cuenta dada de baja y teléfono borrado' : 'Datos de este teléfono borrados';

  String get driveFallo => esBaja
      ? 'Tu cuenta quedó dada de baja y los datos de este teléfono se eliminaron. No pudimos '
            'borrar el backup en Drive; eliminalo manualmente desde drive.google.com o reintentá.'
      : TextosBorrado.driveFallo;

  /// Artboard 08 cuando no se tocó nada.
  String get errorNoSeBorroNada => esBaja
      ? 'No se dio de baja tu cuenta ni se borró nada, y tu sesión sigue abierta. Probá de nuevo.'
      : TextosBorrado.errorNoSeBorroNada;

  /// Artboard 08 cuando el borrado pudo haber empezado. Con la baja ya confirmada lo dice: la cuenta
  /// no vuelve atrás y lo que falta es terminar de borrar el teléfono.
  String get errorBorrado => esBaja
      ? 'Tu cuenta ya está dada de baja, pero no pudimos terminar de borrar los datos de este '
            'teléfono. Reintentá.'
      : TextosBorrado.errorBorrado;
}
