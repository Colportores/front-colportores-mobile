// Visitas del grupo D del recorrido de iOS (#815): los estados de la cuenta antes y fuera del flujo normal.
//
// Pantallas: verificación de email (vista 12), «Esperando asignación» (vista 18) con «Ya te asignaron» y
// «Revisando con el servidor…», nueva contraseña por enlace (vista 15) y preparación de la base local (vista 13).
//
// ## Cómo se llega a cada una
//
// - Esperando asignación (pendiente, suspendida y sus avisos): llegada REAL. Se mueve el fake de la cuenta
//   (`EstadoCuentaEnMemoria`) y se refresca: la raíz de la app (`_Principal`) reemplaza Inicio por la pantalla de
//   espera, que no es un `push` (el contador de navegación no cambia), así que acá se espera por clave, nunca por
//   el contador. Con Inicio desmontado no hay claves `inicio_pestana_*` repetidas.
// - Esperando sin estado conocido, «Ya te asignaron», «Revisando con el servidor…», verificación pendiente /
//   expirada / enlace inútil y preparación de la base: se empujan directo encima de Inicio con `robot.empujar`
//   (no hay camino real con la cuenta de demostración). Encima de Inicio SÍ hay dos barras con las mismas claves
//   `inicio_pestana_*`: el toque lleva `ultimo: true` (la de la pantalla de más arriba).
// - Verificación «verificado» y «ya verificado», y nueva contraseña (formulario, enlace vencido, sin conexión):
//   llegada REAL por el deep link simulado de los fakes (`simularEnlace…`), con la sesión demo abierta.
//
// ## Qué mueve y cómo se restaura
//
// Todo lo que toca un fake va en un `Fn` con `try/finally` que lo deja como estaba ANTES de que el robot vuelva a
// Inicio (si no, Inicio no vuelve a aparecer y las visitas que siguen quedan rotas):
// - `EstadoCuentaEnMemoria` (`estado`, `demora`, `simularSinConexion`, `falla`): `_restaurarCuenta` los apaga, deja
//   la cuenta `activa`, refresca y espera a Inicio (pasa 2,4 s por «Ya te asignaron»).
// - `AuthRemoteDataSourceEnMemoria` (`fallaAlReenviar`, `simularSinConexion`): se apagan en el `finally`.
// - `AsignacionCampaniaEnMemoria.asignacion`: se vuelve a poner la que estaba.
// - `RecuperacionPasswordEnMemoria`: solo se simula la llegada del enlace; salir de la pantalla suelta la sesión.
// Ninguna visita de este grupo cierra la sesión demo ni toca la base local: el orden entre ellas da igual.
//
// ## Lo que NO se toca (cierra la sesión, borra, o es irreversible)
//
// - `verificacion_email_ya_verifique`: `iniciarSesion` con otra clave cierra la sesión demo.
// - `confirmar_recuperacion_guardar`: marca el envoltorio de la clave de la base como desactualizado, cambia la
//   contraseña y CIERRA la sesión demo (15-A09 «éxito», 15-A04 «guardando», sin conexión al guardar y errores del
//   servidor quedan fuera por eso).
// - Ningún botón de `PreparacionDbLocalPage`: todos operan sobre la sesión real (cerrar sesión, reintentar,
//   empezar de nuevo = BORRA la base local).
// - `espera_eliminar_mi_cuenta`, `espera_ir_a_configuracion`: abren otras pantallas ya cubiertas.
// - No se registra una cuenta (el fake crearía una sesión nueva y se perdería la demo).
//
// ## Efectos que quedan
//
// - El Keychain del teléfono guarda una espera de 60 s (reenvío) y un candado de 1 h (límite) por dirección de
//   correo de verificación: cada corrida usa direcciones propias (`_correo`), así lo de una corrida no aparece en
//   la siguiente.
// - Si antes de este grupo quedó una jornada abierta (la visita `jornada-en-curso`), «Esperando asignación» muestra
//   además la sección «Terminar jornada» (#472): es otro estado válido de la vista 18.
import 'dart:async';

import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart'
    show ServidorException;
import 'package:colportores_mobile/features/auth/data/datasources/fakes/asignacion_campania_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/estado_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/asignacion_campania.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/usecases/inicializar_db_local_use_case.dart'
    show PasoInicializacionDb;
import 'package:colportores_mobile/features/auth/presentation/pages/cuenta_asignada_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/esperando_asignacion_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/preparacion_db_local_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/revisando_cuenta_page.dart';
import 'package:colportores_mobile/features/auth/presentation/pages/verificacion_email_page.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/asignacion_campania_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/preparacion_db_local_notifier.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:flutter/material.dart';

import 'pasos.dart';

// ---------------------------------------------------------------------------------------------------------
// Piezas comunes

/// Cuánto se espera, como mucho, a que aparezca algo que depende de la app (una consulta, una animación).
const _tope = Duration(seconds: 30);

/// Identifica la corrida: las direcciones de correo de verificación llevan este número para que lo que el
/// Keychain recuerda de una corrida (espera de 60 s, candado de 1 h) no salga en la siguiente.
final _corrida = DateTime.now().millisecondsSinceEpoch;

String _correo(String etiqueta) => 'recorrido.$etiqueta.$_corrida@example.com';

Future<void> _espera(ManosDelRobot r, String clave, {Duration tope = _tope}) =>
    r.esperar(() => r.hayClave(clave), 'la clave $clave', tope: tope);

Future<void> _esperaQueNoHaya(ManosDelRobot r, String clave, {Duration tope = _tope}) =>
    r.esperar(() => !r.hayClave(clave), 'que desaparezca la clave $clave', tope: tope);

/// Empuja [pagina] encima de Inicio y, si se da [espera], espera a esa clave. Se vuelve con [_volver].
Fn _empujar(String que, Widget Function() pagina, {String? espera}) =>
    Fn('empujar $que', (r) async {
      await r.empujar(MaterialPageRoute<void>(builder: (_) => pagina()));
      if (espera != null) await _espera(r, espera);
    });

/// Toca una pestaña de la barra de la pantalla de más arriba (encima de Inicio hay dos barras con las mismas
/// claves `inicio_pestana_*`). Va como `Fn` y no como `K` porque `lib/` arma la clave con el nombre de la pestaña.
Fn _tocarPestana(String pestana) =>
    Fn('tocar la pestaña $pestana', (r) => r.tocarClave('inicio_pestana_$pestana', ultimo: true));

/// Cierra lo que se empujó (queda Inicio).
final _volver = Fn('volver a Inicio', (r) async {
  r.navegador.popUntil((ruta) => ruta.isFirst);
  await r.pausa(const Duration(milliseconds: 800));
});

/// El fake del estado de la cuenta (la cuenta demo arranca `activa`).
EstadoCuentaEnMemoria _cuenta(ManosDelRobot r) =>
    r.contenedor.read(estadoCuentaRemoteDataSourceProvider) as EstadoCuentaEnMemoria;

/// El fake de auth (el de la cuenta demo).
AuthRemoteDataSourceEnMemoria _auth(ManosDelRobot r) =>
    r.contenedor.read(authRemoteDataSourceProvider) as AuthRemoteDataSourceEnMemoria;

/// El fake de la recuperación de contraseña (sin deep links reales).
RecuperacionPasswordEnMemoria _recuperacion(ManosDelRobot r) =>
    r.contenedor.read(recuperacionPasswordRemoteDataSourceProvider)
        as RecuperacionPasswordEnMemoria;

/// Hace [cuerpo] con el fake de la cuenta y, pase lo que pase, lo deja como estaba y espera a Inicio.
Fn _conCuenta(
  String nombre,
  Future<void> Function(ManosDelRobot r, EstadoCuentaEnMemoria cuenta) cuerpo,
) => Fn(nombre, (r) async {
  final cuenta = _cuenta(r);
  try {
    await cuerpo(r, cuenta);
  } finally {
    await _restaurarCuenta(r, cuenta);
  }
});

/// Apaga los avisos del fake, lo deja `activa`, refresca y espera a Inicio (si venía de pendiente pasa 2,4 s por
/// «Ya te asignaron»).
Future<void> _restaurarCuenta(ManosDelRobot r, EstadoCuentaEnMemoria cuenta) async {
  cuenta
    ..simularSinConexion = false
    ..falla = null;
  final demora = cuenta.demora;
  cuenta.demora = null;
  if (demora != null && !demora.isCompleted) demora.complete();
  cuenta.estado = EstadoCuenta.activa;
  try {
    await r.contenedor.read(estadoCuentaProvider.notifier).refrescar();
  } on Object {
    // Sin poder refrescar, lo que sigue espera a Inicio igual y dice qué se veía.
  }
  await r.esperar(
    () => r.hayClave('inicio_principal'),
    'Inicio (la cuenta vuelve a activa)',
    tope: _tope,
  );
}

/// Pone la cuenta en [estado] y espera a la pantalla de espera (reemplaza a Inicio: no es un `push`).
Future<void> _llevarALaEspera(
  ManosDelRobot r,
  EstadoCuentaEnMemoria cuenta,
  EstadoCuenta estado,
) async {
  cuenta.estado = estado;
  unawaited(r.contenedor.read(estadoCuentaProvider.notifier).refrescar());
  await _espera(r, 'espera_titulo');
  await r.pausa(const Duration(milliseconds: 1500));
}

// ---------------------------------------------------------------------------------------------------------
// Esperando asignación (vista 18)

/// La cuenta pendiente de asignación con todos los resultados de «Actualizar» y el aviso del módulo bloqueado.
final _esperaPendiente = _conCuenta('esperando asignación: pendiente y sus avisos', (
  r,
  cuenta,
) async {
  await _llevarALaEspera(r, cuenta, EstadoCuenta.pendienteAsignacion);
  await _espera(r, 'espera_actualizar');
  await r.capturar('espera-pendiente');

  // Tocar un módulo bloqueado: el aviso dura 4 s y tapa el botón «Actualizar»: se espera a que se vaya.
  await r.tocarClave('inicio_pestana_mapa');
  await _espera(r, 'modulo_bloqueado_aviso');
  await r.capturar('espera-modulo-bloqueado');
  await _esperaQueNoHaya(r, 'modulo_bloqueado_aviso', tope: const Duration(seconds: 15));

  // 18-A03: «Aún no asignado».
  await r.tocarClave('espera_actualizar');
  await _espera(r, 'espera_aun_no_asignado');
  await r.pausa(const Duration(milliseconds: 500));
  await r.capturar('espera-aun-no-asignado');

  // 18-A02: «Consultando…» (el caso de uso espera como mucho 15 s: se captura enseguida).
  final demora = Completer<void>();
  cuenta.demora = demora;
  await r.tocarClave('espera_actualizar');
  await _espera(r, 'espera_revisando');
  await r.capturar('espera-consultando');
  demora.complete();
  cuenta.demora = null;
  await _esperaQueNoHaya(r, 'espera_revisando');
  await _espera(r, 'espera_aun_no_asignado');

  // 18-A04: sin conexión (con el estado conocido).
  cuenta.simularSinConexion = true;
  await r.tocarClave('espera_actualizar');
  await _espera(r, 'espera_sin_conexion');
  cuenta.simularSinConexion = false;
  await r.pausa(const Duration(milliseconds: 500));
  await r.capturar('espera-sin-conexion');

  // 18-A05: error del servidor.
  cuenta.falla = const ServidorException(status: 500);
  await r.tocarClave('espera_actualizar');
  await _espera(r, 'espera_error');
  cuenta.falla = null;
  await r.pausa(const Duration(milliseconds: 500));
  await r.capturar('espera-error');
});

/// 18-A06: la cuenta suspendida y el aviso de su módulo bloqueado.
final _esperaSuspendida = _conCuenta('esperando asignación: suspendida', (r, cuenta) async {
  await _llevarALaEspera(r, cuenta, EstadoCuenta.suspendida);
  await _espera(r, 'espera_ir_a_configuracion');
  await r.capturar('espera-suspendida');

  await r.tocarClave('inicio_pestana_agenda');
  await _espera(r, 'modulo_bloqueado_aviso');
  await r.capturar('espera-suspendida-modulo-bloqueado');
});

/// «Ya te asignaron» con la campaña y la zona, sin zona y sin ninguna de las dos (la fuente no sabe todavía).
final _cuentaAsignada = Fn('ya te asignaron: con zona, sin zona y sin datos', (r) async {
  final fuente =
      r.contenedor.read(asignacionCampaniaDataSourceProvider) as AsignacionCampaniaEnMemoria;
  final original = fuente.asignacion;
  Future<void> abrir() async {
    // `onTerminar` vacío: la pantalla se queda con la barra al 100 % hasta que se la cierre.
    await r.empujar(MaterialPageRoute<void>(builder: (_) => CuentaAsignadaPage(onTerminar: () {})));
    await _espera(r, 'asignada_progreso');
    await r.pausa(const Duration(seconds: 3));
  }

  try {
    await abrir();
    await r.capturar('cuenta-asignada');
    await _volver.accion(r);

    fuente.asignacion = const AsignacionCampania(campania: 'Campaña Primavera 2026');
    await abrir();
    await r.capturar('cuenta-asignada-sin-zona');
    await _volver.accion(r);

    fuente.asignacion = null;
    await abrir();
    await r.capturar('cuenta-asignada-sin-datos');
  } finally {
    fuente.asignacion = original;
  }
});

// ---------------------------------------------------------------------------------------------------------
// Verificación de email (vista 12)

/// La pantalla de verificación como la abre el registro (con el correo y la clave), o con el [estado] que le da un
/// enlace.
Widget Function() _verificacion({
  String email = '',
  String? password,
  EstadoVerificacionEmail estado = EstadoVerificacionEmail.pendiente,
  DateTime Function()? envioDelAlta,
}) =>
    () => VerificacionEmailPage(
      email: email,
      password: password,
      estadoInicial: estado,
      envioDelAlta: envioDelAlta?.call(),
    );

/// Un alta recién hecha: el primer correo salió hace un instante (12-A02: «Reenviar en 60s»).
DateTime _reciente() => DateTime.now();

/// Un alta de hace más de un minuto: el botón de reenviar ya se puede tocar (12-A01).
DateTime _hace61Segundos() => DateTime.now().subtract(const Duration(seconds: 61));

/// 12-A06: el servidor rechaza el reenvío por límite y el botón queda con el candado de una hora.
final _verificacionLimite = Fn('verificación: límite de reenvíos', (r) async {
  final auth = _auth(r);
  try {
    await r.empujar(
      MaterialPageRoute<void>(
        builder: (_) => VerificacionEmailPage(
          email: _correo('limite'),
          password: 'Demo1234',
          envioDelAlta: _hace61Segundos(),
        ),
      ),
    );
    await _espera(r, 'verificacion_email_reenviar');
    await r.pausa(const Duration(seconds: 1));
    auth.fallaAlReenviar = const ServidorException(status: 429);
    await r.tocarClave('verificacion_email_reenviar');
    await _espera(r, 'verificacion_email_limite');
    auth.fallaAlReenviar = null;
    await r.pausa(const Duration(milliseconds: 500));
    await r.capturar('verificacion-email-limite');
  } finally {
    auth.fallaAlReenviar = null;
  }
});

/// 12-A08: el reenvío falla por falta de conexión. El fake sin conexión afecta a TODO el remoto de auth: se apaga
/// apenas llega el aviso.
final _verificacionSinConexion = Fn('verificación: reenvío sin conexión', (r) async {
  final auth = _auth(r);
  try {
    await r.empujar(
      MaterialPageRoute<void>(
        builder: (_) => VerificacionEmailPage(
          email: _correo('sinconexion'),
          password: 'Demo1234',
          envioDelAlta: _hace61Segundos(),
        ),
      ),
    );
    await _espera(r, 'verificacion_email_reenviar');
    await r.pausa(const Duration(seconds: 1));
    auth.simularSinConexion = true;
    await r.tocarClave('verificacion_email_reenviar');
    await _espera(r, 'verificacion_email_error_general');
    auth.simularSinConexion = false;
    await r.pausa(const Duration(milliseconds: 500));
    await r.capturar('verificacion-email-sin-conexion');
  } finally {
    auth.simularSinConexion = false;
  }
});

/// 12-A07: el enlace de verificación llegó y era válido (llegada real: el deep link simulado).
final _enlaceVerificacionValido = Fn('verificación: enlace válido', (r) async {
  _auth(r).simularEnlaceVerificacionExitoso('demo@colportores.app');
});

/// «Tu email ya está verificado»: el enlace ya se había usado y hay sesión (llegada real).
final _enlaceVerificacionUsado = Fn('verificación: enlace ya usado', (r) async {
  _auth(r).simularEnlaceVerificacionInvalido();
});

// ---------------------------------------------------------------------------------------------------------
// Nueva contraseña por enlace (vista 15)

Fn _enlaceDeRecuperacion(EnlaceRecuperacion enlace) =>
    Fn('recuperación: enlace ${enlace.name}', (r) async {
      _recuperacion(r).simularEnlace(enlace);
    });

// ---------------------------------------------------------------------------------------------------------
// Preparación de la base local (vista 13)

/// Empuja la pantalla de preparación con [estado] (la base real sigue lista: la ruta es independiente) y espera a
/// [espera].
Fn _preparacion(EstadoPreparacionDbLocal estado, String espera) => _empujar(
  'preparación ${estado.runtimeType}',
  () => PreparacionDbLocalPage(estado: estado),
  espera: espera,
);

/// Las visitas del grupo D, en el orden en que corren.
final visitasD = <Visita>[
  // ---- Esperando asignación ------------------------------------------------------------------------------
  Visita('espera-pendiente', 'hoy', [_esperaPendiente]),
  Visita('espera-suspendida', 'hoy', [_esperaSuspendida]),
  // Sin estado conocido (nunca se pudo consultar): solo se alcanza empujando la pantalla con la falla.
  Visita('espera-sin-estado', 'hoy', [
    _empujar(
      'esperando sin estado: sin conexión',
      () => const EsperandoAsignacionPage(falla: FailureSinConexion()),
      espera: 'espera_sin_conexion',
    ),
    const C('espera-sin-estado-sin-conexion'),
    // Con la pantalla encima de Inicio hay dos barras: se toca la de arriba. El aviso trae «Reintentar» y no se va
    // solo: queda hasta que se cierre la pantalla.
    _tocarPestana('mapa'),
    const Espera('modulo_bloqueado_reintentar'),
    const C('espera-sin-estado-aviso-reintentar'),
    _volver,
    _empujar(
      'esperando sin estado: error',
      () => const EsperandoAsignacionPage(falla: FailureInesperado(causa: 'recorrido')),
      espera: 'espera_error',
    ),
    const C('espera-sin-estado-error'),
    _tocarPestana('lista'),
    const Espera('modulo_bloqueado_reintentar'),
    const C('espera-sin-estado-error-aviso-reintentar'),
  ]),
  Visita('cuenta-asignada', 'hoy', [_cuentaAsignada]),
  Visita('revisando-cuenta', 'hoy', [
    _empujar(
      'revisando la cuenta',
      () => const RevisandoCuentaPage(),
      espera: 'revisando_cuenta_texto',
    ),
    const C('revisando-cuenta'),
  ]),

  // ---- Verificación de email -----------------------------------------------------------------------------
  // 12-A02: el alta acaba de mandar el correo, el botón cuenta 60 s. Después, 12-A01 con el botón activo y 12-A03
  // tras reenviar (no se toca «Ya verifiqué mi email»: con otra clave cierra la sesión demo).
  Visita('verificacion-email-pendiente', 'hoy', [
    _empujar(
      'verificación pendiente con espera',
      _verificacion(email: _correo('espera'), password: 'Demo1234', envioDelAlta: _reciente),
      espera: 'verificacion_email_ya_verifique',
    ),
    const C('verificacion-email-espera-60s'),
    _volver,
    _empujar(
      'verificación pendiente, botón activo',
      _verificacion(email: _correo('reenvio'), password: 'Demo1234', envioDelAlta: _hace61Segundos),
      espera: 'verificacion_email_ya_verifique',
    ),
    const Pausa(Duration(seconds: 1)),
    const C('verificacion-email-pendiente'),
    const K('verificacion_email_reenviar', navega: false),
    const Espera('verificacion_email_mensaje_reenvio'),
    const C('verificacion-email-reenviado'),
  ]),
  Visita('verificacion-email-limite', 'hoy', [_verificacionLimite]),
  Visita('verificacion-email-sin-conexion', 'hoy', [_verificacionSinConexion]),
  Visita('verificacion-email-verificado', 'hoy', [
    _enlaceVerificacionValido,
    const Espera('verificacion_email_continuar'),
    const Pausa(Duration(seconds: 1)),
    const C('verificacion-email-verificado'),
  ]),
  Visita('verificacion-email-ya-verificado', 'hoy', [
    _enlaceVerificacionUsado,
    const Espera('verificacion_email_ir_login'),
    const Pausa(Duration(seconds: 1)),
    const C('verificacion-email-ya-verificado'),
  ]),
  // 12-A04: el enlace expiró, sin correo conocido (campo para escribirlo) y con él (y su cuenta de 60 s).
  Visita('verificacion-email-expirado', 'hoy', [
    _empujar(
      'verificación expirada, sin correo',
      _verificacion(estado: EstadoVerificacionEmail.expirado),
      espera: 'verificacion_email_campo',
    ),
    const C('verificacion-email-expirado'),
    const W('verificacion_email_campo', 'ana.demo@example.com'),
    const C('verificacion-email-expirado-con-correo-escrito'),
    _volver,
    _empujar(
      'verificación expirada, con correo y cuenta',
      _verificacion(
        email: _correo('expirado'),
        estado: EstadoVerificacionEmail.expirado,
        envioDelAlta: _reciente,
      ),
      espera: 'verificacion_email_barra',
    ),
    const C('verificacion-email-expirado-con-cuenta'),
  ]),
  // El enlace ya no sirve y no se sabe por qué: «Ir al login» y reenviar.
  Visita('verificacion-email-enlace-inutil', 'hoy', [
    _empujar(
      'verificación con enlace inútil, sin correo',
      _verificacion(estado: EstadoVerificacionEmail.enlaceInutil),
      espera: 'verificacion_email_campo',
    ),
    const C('verificacion-email-enlace-inutil'),
    _volver,
    _empujar(
      'verificación con enlace inútil, con correo',
      _verificacion(email: _correo('inutil'), estado: EstadoVerificacionEmail.enlaceInutil),
      espera: 'verificacion_email_tarjeta',
    ),
    const C('verificacion-email-enlace-inutil-con-correo'),
  ]),

  // ---- Nueva contraseña por enlace ------------------------------------------------------------------------
  // 15-A01 a A03: el formulario vacío, con una clave floja, sin coincidir y con datos que cumplen. No se toca
  // «Guardar contraseña»: cambia la contraseña y cierra la sesión demo.
  Visita('confirmar-recuperacion-formulario', 'hoy', [
    _enlaceDeRecuperacion(EnlaceRecuperacion.valido),
    const Espera('confirmar_recuperacion_nueva'),
    const Pausa(Duration(seconds: 1)),
    const C('confirmar-recuperacion-formulario'),
    const W('confirmar_recuperacion_nueva', 'abc'),
    const W('confirmar_recuperacion_repetida', 'abd'),
    const C('confirmar-recuperacion-clave-floja'),
    const W('confirmar_recuperacion_nueva', 'Colportor2026'),
    const W('confirmar_recuperacion_repetida', 'Colportor2027'),
    const C('confirmar-recuperacion-no-coinciden'),
    const W('confirmar_recuperacion_repetida', 'Colportor2026'),
    const C('confirmar-recuperacion-con-datos'),
  ]),
  // 15-A06: el enlace venció o ya se usó.
  Visita('confirmar-recuperacion-vencido', 'hoy', [
    _enlaceDeRecuperacion(EnlaceRecuperacion.vencido),
    const Espera('confirmar_recuperacion_vencido'),
    const Pausa(Duration(seconds: 1)),
    const C('confirmar-recuperacion-vencido'),
  ]),
  // 15-A08: se abrió el enlace sin conexión.
  Visita('confirmar-recuperacion-sin-conexion', 'hoy', [
    _enlaceDeRecuperacion(EnlaceRecuperacion.sinConexion),
    const Espera('confirmar_recuperacion_sin_conexion'),
    const Pausa(Duration(seconds: 1)),
    const C('confirmar-recuperacion-sin-conexion'),
  ]),

  // ---- Preparación de la base local (ningún botón se toca) -------------------------------------------------
  // A01 a A03: el progreso, y la recuperación y la confirmación de contraseña en curso.
  Visita('preparacion-db-progreso', 'hoy', [
    _preparacion(const PreparandoDbLocal(), 'preparacion_db_progreso'),
    const C('preparacion-db-preparando'),
    _preparacion(
      const PreparandoDbLocal(paso: PasoInicializacionDb.generandoClave),
      'preparacion_db_progreso',
    ),
    const C('preparacion-db-paso-1'),
    _preparacion(
      const PreparandoDbLocal(paso: PasoInicializacionDb.protegiendoClave),
      'preparacion_db_progreso',
    ),
    const C('preparacion-db-paso-2'),
    _preparacion(
      const PreparandoDbLocal(paso: PasoInicializacionDb.abriendoDb),
      'preparacion_db_progreso',
    ),
    const C('preparacion-db-paso-3'),
    _preparacion(const RecuperandoDbLocal(), 'preparacion_db_progreso'),
    const C('preparacion-db-recuperando'),
    _preparacion(const ConfirmandoPasswordDbLocal(), 'preparacion_db_progreso'),
    const C('preparacion-db-confirmando-password'),
  ]),
  // A04 y el consentimiento del almacén por software (S10).
  Visita('preparacion-db-bloqueo-y-consentimiento', 'hoy', [
    _preparacion(
      const PreparacionDbLocalFallida(FailureSinBloqueoPantalla()),
      'preparacion_db_mensaje',
    ),
    const C('preparacion-db-sin-bloqueo'),
    _preparacion(
      const PreparacionDbLocalFallida(FailureAlmacenPocoSeguro()),
      'preparacion_db_entiendo_riesgo',
    ),
    const C('preparacion-db-consentimiento'),
    _preparacion(const AlmacenSoftwareRechazado(), 'preparacion_db_continuar_con_este'),
    const C('preparacion-db-consentimiento-rechazado'),
  ]),
  // La recuperación guiada y la confirmación de la contraseña (con su error y con texto escrito).
  Visita('preparacion-db-contrasena', 'hoy', [
    _preparacion(
      const PreparacionDbLocalFallida(FailureAlmacenSeguroRecuperable()),
      'preparacion_db_recuperar',
    ),
    const C('preparacion-db-recuperacion'),
    const W('preparacion_db_password', 'ClaveDeEjemplo1'),
    const C('preparacion-db-recuperacion-con-clave'),
    _volver,
    _preparacion(
      const PreparacionDbLocalFallida(
        FailureAlmacenSeguroRecuperable(),
        errorRecuperacion: FailurePasswordNoAbreDatos(),
      ),
      'preparacion_db_recuperar',
    ),
    const C('preparacion-db-recuperacion-clave-no-abre'),
    _preparacion(
      const PreparacionDbLocalFallida(FailurePasswordParaProteger()),
      'preparacion_db_confirmar_password',
    ),
    const C('preparacion-db-confirmar-password'),
    _preparacion(
      const PreparacionDbLocalFallida(
        FailurePasswordParaProteger(),
        errorRecuperacion: FailureCredencialesInvalidas(),
      ),
      'preparacion_db_confirmar_password',
    ),
    const C('preparacion-db-confirmar-password-incorrecta'),
    _preparacion(
      const PreparacionDbLocalFallida(
        FailurePasswordParaProteger(porPreparacionInterrumpida: true),
      ),
      'preparacion_db_confirmar_password',
    ),
    const C('preparacion-db-confirmar-password-interrumpida'),
  ]),
  // Las fallas: esquema posterior, sin recuperación (primer paso de la base cerrada), sin espacio, interrumpida y la genérica.
  Visita('preparacion-db-fallas', 'hoy', [
    _preparacion(
      const PreparacionDbLocalFallida(FailureEsquemaPosterior()),
      'preparacion_db_actualizar',
    ),
    const C('preparacion-db-esquema-posterior'),
    // «No pudimos abrir tus datos» (vista 13, base cerrada: #846/#847) es un flujo por pasos (B·02 a B·11) con sus
    // propias claves; acá se fotografía el primero. Los demás pasos: pendiente de alcance (ver el cuerpo del PR).
    _preparacion(
      const PreparacionDbLocalFallida(FailureAlmacenSeguroSinRecuperacion()),
      'base_cerrada_recuperar',
    ),
    const C('preparacion-db-sin-recuperacion'),
    _preparacion(const PreparacionDbLocalFallida(FailureSinEspacio()), 'preparacion_db_reintentar'),
    const C('preparacion-db-sin-espacio'),
    _preparacion(
      const PreparacionDbLocalFallida(FailurePreparacionInterrumpida()),
      'preparacion_db_empezar_interrumpida',
    ),
    const C('preparacion-db-interrumpida'),
    _preparacion(
      const PreparacionDbLocalFallida(FailureInesperado(causa: 'recorrido')),
      'preparacion_db_reintentar',
    ),
    const C('preparacion-db-falla'),
  ]),
];
