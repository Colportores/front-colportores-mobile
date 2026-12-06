// Mi Cuenta en modo oscuro (#838, vistas 33 y 38C): la cuenta con sus tarjetas, «Mi plata», la deuda con
// la casa editora y «Mi alquiler» dibujan sus tarjetas, bordes, chips y avisos con los tokens del tema,
// no con la paleta clara. Se recorren los estados de cada canvas.
import 'package:colportores_mobile/features/cuenta/presentation/widgets/piezas_mi_plata.dart'
    show CategoriaDeMiPlata;

import '../helpers/alquiler_arnes.dart';
import '../helpers/cuenta_arnes.dart';
import '../helpers/deuda_casa_arnes.dart';
import '../helpers/qa_vista33_deuda_441_arnes.dart';
import '../helpers/tema_oscuro_838_arnes.dart';

void main() {
  // Vista 33 A: Mi Cuenta con la tarjeta de la deuda en cada estado.
  for (final e in EstadoQa33A.values) {
    probarClaroYOscuro838(
      'cuenta ${e.name}',
      (t) => montarCuentaEnEstado(t, e, tamano: telefono838),
    );
  }
  probarClaroYOscuro838(
    'cuenta con depositado',
    (t) => montarCuentaEnEstado(
      t,
      EstadoQa33A.conDeuda,
      tamano: telefono838,
      resumen: resumenConDepositado,
    ),
  );
  probarClaroYOscuro838(
    'cuenta nueva',
    (t) => montarCuenta(t, RepositorioDeCuentaControlable(inicial: resumenCuentaNueva)),
  );
  probarClaroYOscuro838(
    'cuenta cargando',
    (t) => montarCuenta(t, RepositorioDeCuentaControlable()),
  );
  probarClaroYOscuro838('cuenta con error', (t) async {
    final repo = RepositorioDeCuentaControlable();
    await montarCuenta(t, repo);
    repo.fallar();
    await t.pump();
    await t.pump();
  });

  // Vista 33 C: «Mi plata», cada categoría desplegada, cargando y con error.
  for (final c in CategoriaDeMiPlata.values) {
    probarClaroYOscuro838(
      'mi plata ${c.name}',
      (t) =>
          montarMiPlata(t, RepositorioDeDetalleControlable(inicial: detalleDelCanvas), abierta: c),
    );
  }
  // Vista 33 B: la deuda con la casa editora en cada estado.
  for (final e in EstadoQa33B.values) {
    probarClaroYOscuro838(
      'deuda ${e.name}',
      (t) => repoEnEstado(
        t,
        e,
        (repo, conexion) => montarDeuda(t, repo, tamano: telefono838, conexion: conexion),
      ),
    );
  }

  // Vista 38 C: «Mi alquiler».
  final alquileres = {
    'por pagar': alquilerDelCanvas,
    'con un pago por validar': alquilerConPorValidar,
    'pagado': alquilerPagado,
    'de baja por decidir': alquilerDeBajaPorDecidir,
  };
  for (final MapEntry(key: nombre, value: alquiler) in alquileres.entries) {
    probarClaroYOscuro838(
      'alquiler $nombre',
      (t) => montarAlquiler(
        t,
        RepositorioDeAlquilerControlable(inicial: alquiler),
        tamano: telefono838,
      ),
    );
  }
  probarClaroYOscuro838(
    'alquiler cargando',
    (t) => montarAlquiler(t, RepositorioDeAlquilerControlable(), tamano: telefono838),
  );
  probarClaroYOscuro838(
    'alquiler con error',
    (t) => montarAlquiler(
      t,
      RepositorioDeAlquilerControlable()..fallaAlSuscribir = true,
      tamano: telefono838,
    ),
  );
}
