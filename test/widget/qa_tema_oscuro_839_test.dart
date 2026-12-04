// QA #839 (tema oscuro 3/4): una auditoría de píxeles, con las fuentes reales, de cada pantalla que
// cambió el PR y de los artboards del canvas que sus tests no montaban (26·05, 26·06, 26·11, 15·02,
// 18·02 a 18·05, Configuración). No mira de qué token sale cada color: mide lo que se dibuja (contraste
// de cada texto e ícono contra su fondo pintado y bloques claros que no son de la paleta oscura).
// Con `--dart-define=QA_CAPTURAS=true` deja un PNG por estado en `.dart_tool/qa_capturas/qa839_*`;
// con `--dart-define=QA_HALLAZGOS=true` corre también los estados que hoy fallan (los de `skip`).
import 'dart:async';
import 'dart:typed_data';

import 'package:colportores_mobile/app.dart';
import 'package:colportores_mobile/core/error/failure.dart';
import 'package:colportores_mobile/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/estado_cuenta_local_data_source.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/asignacion_campania_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/auth_data_sources_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/estado_cuenta_en_memoria.dart';
import 'package:colportores_mobile/features/auth/data/datasources/fakes/recuperacion_password_en_memoria.dart';
import 'package:colportores_mobile/features/auth/domain/entities/enlace_recuperacion.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_cuenta.dart';
import 'package:colportores_mobile/features/auth/domain/entities/estado_db_local.dart';
import 'package:colportores_mobile/features/auth/domain/entities/resumen_datos_locales.dart';
import 'package:colportores_mobile/features/auth/domain/repositories/datos_locales_repository.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/asignacion_campania_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/auth_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/db_local_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/estado_cuenta_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/recuperacion_password_providers.dart';
import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/catalogo_local.dart';
import 'package:colportores_mobile/features/catalogo/domain/entities/ciudad_consultable.dart';
import 'package:colportores_mobile/features/tiles/domain/services/puertos_descarga.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/db_local_repository_en_memoria.dart';
import '../helpers/precios_falsos.dart';
import '../helpers/qa_cerrar_sesion_828_arnes.dart';
import '../helpers/qa_drive_184_arnes.dart';
import '../helpers/qa_mapas_offline_132_arnes.dart';
import '../helpers/qa_precios_561_arnes.dart';
import '../helpers/qa_recuperacion_175_arnes.dart';
import '../helpers/qa_recuperacion_610_arnes.dart';
import '../helpers/qa_tema_oscuro_839_auditoria.dart';
import '../helpers/qa_vista16_550_arnes.dart';
import '../helpers/qa_vista16g_691_arnes.dart';
import '../helpers/qa_vista25_174_arnes.dart';
import '../helpers/qa_vista33_deposito_443_arnes.dart';
import '../helpers/tema_oscuro_839_arnes.dart';

const _hallazgos = bool.fromEnvironment('QA_HALLAZGOS');
const _tamano = Size(390, 844);

// skip: QA #839 H1 — los chips de las categorías de Precios (`ChipAgenda`) siguen con los colores del
// tema claro: tres píldoras blancas con texto navy y la elegida navy sobre el fondo oscuro.
const _h1 = 'QA #839: chips de Precios blancos y el elegido navy sobre fondo oscuro (ChipAgenda)';
const _email = 'ana@example.com';

String _archivo(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

/// Un estado y su motivo de `skip` si hoy falla (`QA #839: …`): corre solo con `QA_HALLAZGOS=true`.
typedef _Montar = Future<Future<void> Function()?> Function(WidgetTester tester);

/// [contraste] en `false` donde la cortina de una hoja deja filas pintadas debajo de ella (el contraste
/// de lo que está tapado no se mide y la auditoría lo cuenta igual): se miró cada captura.
void _oscuro(
  String area,
  String nombre,
  _Montar montar, {
  String? hallazgo,
  bool contraste = true,
}) {
  testWidgets(
    'dado $area · $nombre en modo oscuro, cuando se dibuja, entonces cada texto e ícono contrasta '
    'con su fondo y no hay tarjetas claras',
    (tester) async {
      usarTemaOscuroEnElTest();
      telefonoEnModoOscuro(tester);
      final limpiar = await montar(tester);
      // Los botones y avisos se animan al cambiar de estado (200 ms): se mide ya asentado.
      await tester.pump(const Duration(milliseconds: 500));
      final captura = await tomarCaptura839(tester, guardarComo: '${area}_${_archivo(nombre)}');
      final res = auditar839(tester, captura, contraste: contraste);
      expect(tester.takeException(), isNull);
      expect(res.limpia, isTrue, reason: res.toString());
      await limpiar?.call();
    },
    // skip: QA #839: ver `hallazgo` (el motivo va en el comentario: `skip` es bool).
    skip: hallazgo != null && !_hallazgos,
  );
}

// ---------------------------------------------------------------------------------------------
// Auth: «Esperando asignación» (18) y «Nueva contraseña» (15)

final class _SinDatosLocales implements DatosLocalesRepository {
  @override
  Future<Either<Failure, ResumenDatosLocales>> resumen() async => const Right(
    ResumenDatosLocales(
      personas: 0,
      visitas: 0,
      operacionesSinSincronizar: 0,
      hayBackupEnDrive: false,
    ),
  );

  @override
  Future<Either<Failure, ResultadoBorradoDatosLocales>> borrar({
    required bool incluirBackupDrive,
    bool reintento = false,
  }) async => const Right(ResultadoBorradoDatosLocales.completo);
}

void _pantalla(WidgetTester tester) {
  tester.view.physicalSize = _tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// La app con la cuenta de Ana entrada y en [estado]; devuelve el backend para tocarlo.
Future<EstadoCuentaEnMemoria> _espera(WidgetTester tester, EstadoCuenta estado) async {
  _pantalla(tester);
  final backend = EstadoCuentaEnMemoria(estado: estado);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dbLocalRepositoryProvider.overrideWithValue(dbLocalYaPreparada()),
        authRemoteDataSourceProvider.overrideWithValue(
          AuthRemoteDataSourceEnMemoria(credenciales: const {_email: 'secreto123'}),
        ),
        authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
        ahoraEsperaProvider.overrideWithValue(() => DateTime(2026, 9, 30, 14, 30)),
        asignacionCampaniaDataSourceProvider.overrideWithValue(AsignacionCampaniaEnMemoria()),
        estadoCuentaRemoteDataSourceProvider.overrideWithValue(backend),
        estadoCuentaLocalDataSourceProvider.overrideWithValue(EstadoCuentaLocalEnMemoria()),
        datosLocalesRepositoryProvider.overrideWithValue(_SinDatosLocales()),
      ],
      child: const ColportoresApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('login_email')), _email);
  await tester.enterText(find.byKey(const Key('login_password')), 'secreto123');
  await tester.tap(find.byKey(const Key('login_enviar')));
  await tester.pumpAndSettle();
  return backend;
}

/// «Nueva contraseña» (vista 15), con o sin datos locales en el teléfono.
Future<void> _nuevaContrasena(WidgetTester tester, {bool conBaseLocal = false}) async {
  _pantalla(tester);
  final recuperacion = RecuperacionPasswordEnMemoria(passwordActual: 'Vieja1234');
  final dbLocal = DbLocalRepositoryEnMemoria();
  if (conBaseLocal) {
    final dek = Uint8List.fromList(List<int>.filled(32, 77));
    dbLocal
      ..marca = MarcaDbLocal.puesta
      ..archivo = true
      ..claveDelArchivo = dek
      ..dekEnAlmacen = dek
      ..envoltorio = (dek: dek, password: 'Vieja1234');
  }
  final container = ProviderContainer(
    overrides: [
      authRemoteDataSourceProvider.overrideWithValue(
        AuthRemoteDataSourceEnMemoria(credenciales: const {_email: 'Vieja1234'}),
      ),
      authLocalDataSourceProvider.overrideWithValue(AuthLocalDataSourceEnMemoria()),
      recuperacionPasswordRemoteDataSourceProvider.overrideWithValue(recuperacion),
      dbLocalRepositoryProvider.overrideWithValue(dbLocal),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sesionProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ColportoresApp()),
  );
  await tester.pumpAndSettle();
  recuperacion.simularEnlace(EnlaceRecuperacion.valido);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(cargarFuentes839QA);

  // ------------------------------------------------------------------ 26 · Precios (los que faltan)
  group('26 · Precios', () {
    Entorno561 entorno({ConsultaDePreciosFalsa? repo, TipoConexion conexion = TipoConexion.wifi}) =>
        Entorno561(repo: repo ?? ConsultaDePreciosFalsa(), conexion: conexion);

    Future<Entorno561> montar(WidgetTester tester, Entorno561 e) async {
      await montar561(tester, e, tamano: _tamano);
      return e;
    }

    _oscuro('26', '05_viendo_otra_ciudad', (tester) async {
      final e = entorno();
      e.repo.porCiudad['cc-can'] = const CatalogoLocal(
        productos: [
          ProductoDelCatalogo(
            id: 'p-camino',
            nombre: 'El Camino a Cristo',
            categoria: CategoriaDeProducto.espirituales,
          ),
        ],
        excepciones: [
          PrecioDelCatalogo(
            id: 'e-c',
            productoId: 'p-camino',
            centavos: 99900,
            validoDesde: '2026-01-01',
          ),
        ],
      );
      await montar(tester, e);
      await tester.tap(find.byKey(const Key('precios_ver_otra')));
      await asentar561(tester);
      await tester.tap(find.byKey(const Key('precios_opcion_cc-can')));
      await asentar561(tester);
      await tester.tap(find.byKey(const Key('precios_aplicar_ciudad')));
      await asentar561(tester);
      return null;
    }, hallazgo: _h1);

    _oscuro('26', '06_sin_ubicacion', (tester) async {
      final e = entorno();
      e.gps.respuesta = const Left(FailureGpsNoDisponible(motivo: MotivoSinGps.servicioApagado));
      await montar(tester, e);
      return null;
    }, hallazgo: _h1);

    _oscuro('26', '02_libros', (tester) async {
      await montar(tester, entorno(repo: ConsultaDePreciosFalsa(catalogoLimite561())));
      await irA561(tester, 'libros');
      return null;
    }, hallazgo: _h1);

    _oscuro('26', '03_detalle_de_una_coleccion', (tester) async {
      await montar(tester, entorno());
      await tester.tap(find.byKey(const ValueKey('k-2')));
      await asentar561(tester);
      return null;
    }, contraste: false);

    _oscuro('26', '04_ver_precios_de', (tester) async {
      await montar(tester, entorno());
      await tester.tap(find.byKey(const Key('precios_ver_otra')));
      await asentar561(tester);
      return null;
    }, contraste: false);

    _oscuro('26', '07_busqueda_sin_resultados', (tester) async {
      await montar(tester, entorno());
      await irA561(tester, 'libros');
      await tester.enterText(find.byKey(const Key('precios_busqueda')), 'zzzz');
      await asentar561(tester);
      return null;
    }, hallazgo: _h1);

    _oscuro('26', '08_cargando', (tester) async {
      final repo = ConsultaDePreciosFalsa()..bloqueo = Completer<void>();
      await montar(tester, entorno(repo: repo));
      return () async {
        repo.bloqueo!.complete();
        await asentar561(tester);
      };
    }, hallazgo: _h1);

    _oscuro('26', '10_error_al_leer', (tester) async {
      await montar(tester, entorno(repo: ConsultaDePreciosFalsa()..fallas = 1));
      return null;
    });

    _oscuro('26', '11_solo_una_campania_terminada', (tester) async {
      final e = entorno();
      e.fuente.respuesta = Right(
        ContextoDeCiudades(
          campaniaTerminada: CampaniaTerminada(
            nombre: 'Primavera 2026',
            terminoEl: DateTime(2026, 12, 15),
          ),
        ),
      );
      await montar(tester, e);
      return null;
    });

    _oscuro('26', '01_colecciones', (tester) async {
      await montar(tester, entorno());
      return null;
    }, hallazgo: _h1);

    _oscuro('26', '09_sin_conexion_precios_viejos', (tester) async {
      final e = entorno(conexion: TipoConexion.sinConexion);
      e.fecha.fecha = DateTime(2026, 10, 10, 9);
      await montar(tester, e);
      return null;
    }, hallazgo: _h1);
  });

  // ------------------------------------------------------------------ 15 y 18 · auth
  group('15 y 18 · acceso', () {
    _oscuro('18', '01_pendiente', (tester) async {
      await _espera(tester, EstadoCuenta.pendienteAsignacion);
      return null;
    });
    _oscuro('18', '02_consultando', (tester) async {
      final b = await _espera(tester, EstadoCuenta.pendienteAsignacion);
      b.demora = Completer<void>();
      await tester.tap(find.byKey(const Key('espera_actualizar')));
      await tester.pump();
      return () async {
        b.demora!.complete();
        await tester.pumpAndSettle();
      };
    });
    _oscuro('18', '03_aun_no_asignado', (tester) async {
      await _espera(tester, EstadoCuenta.pendienteAsignacion);
      await tester.tap(find.byKey(const Key('espera_actualizar')));
      await tester.pumpAndSettle();
      return null;
    });
    _oscuro('18', '04_sin_conexion', (tester) async {
      final b = await _espera(tester, EstadoCuenta.pendienteAsignacion);
      b.simularSinConexion = true;
      await tester.tap(find.byKey(const Key('espera_actualizar')));
      await tester.pumpAndSettle();
      return null;
    });
    _oscuro('18', '05_error', (tester) async {
      final b = await _espera(tester, EstadoCuenta.pendienteAsignacion);
      b.falla = const ServidorException(status: 503);
      await tester.tap(find.byKey(const Key('espera_actualizar')));
      await tester.pumpAndSettle();
      return null;
    });
    _oscuro('18', '06_suspendida', (tester) async {
      await _espera(tester, EstadoCuenta.suspendida);
      return null;
    });
    _oscuro('16', '01_configuracion_principal', (tester) async {
      await _espera(tester, EstadoCuenta.pendienteAsignacion);
      await tester.tap(find.byKey(const Key('espera_configuracion')));
      await tester.pumpAndSettle();
      return null;
    });
    _oscuro('15', '01_sin_base_local', (tester) async {
      await _nuevaContrasena(tester);
      return null;
    });
    _oscuro('15', '02_con_base_local', (tester) async {
      await _nuevaContrasena(tester, conBaseLocal: true);
      return null;
    });
  });

  // ------------------------------------------------------------------ las áreas del PR, completas
  group('25 · Sincronización', () {
    for (final e in Estado25.values) {
      _oscuro('25', e.name, (tester) async {
        await llegar25(tester, e);
        return null;
      }, contraste: e != Estado25.a07Detalle);
    }
  });

  group('33 D · Registrar depósito', () {
    for (final e in Estado443.values) {
      _oscuro('33D', e.name, (tester) async {
        final arnes = await llegarA443(tester, e, tamano: _tamano);
        return () => soltar443(tester, arnes);
      });
    }
  });

  group('16 · ¿Cerrar sesión?', () {
    for (final e in Estado828.values) {
      _oscuro('16A', e.name, (tester) async {
        final hoja = await llegarA828(tester, e, tamano: _tamano);
        return () => liberar828(tester, hoja);
      });
    }
  });

  group('16 · respaldo en Drive y 34 · recuperación', () {
    for (final e in Estado184.values) {
      _oscuro('16D', e.name, (tester) async {
        await montar184(tester, e, tamano: _tamano);
        return null;
      });
    }
    for (final e in Estado550.values) {
      _oscuro('16EF', e.name, (tester) async {
        await armarEstado550(tester, e);
        return null;
      }, contraste: false);
    }
    for (final e in Estado16G.values) {
      _oscuro('16G', e.name, (tester) async {
        final arnes = ArnesRecuperacion();
        await abrirApp(tester, arnes);
        await armarEstado(tester, arnes, e);
        await tester.pump(const Duration(milliseconds: 400));
        return null;
      }, contraste: false);
    }
    for (final e in Estado175.values) {
      _oscuro('34', e.name, (tester) async {
        await llegarA175(tester, e, tamano: _tamano);
        return null;
      });
    }
    for (final e in Estado610.values) {
      _oscuro('34v', e.name, (tester) async {
        await llegarA610(tester, e, tamano: _tamano);
        return null;
      });
    }
  });

  group('35 · Mapas sin conexión', () {
    for (final e in QaEstado.values) {
      _oscuro('35', e.name, (tester) async {
        await qaLlegar(tester, e, tamano: _tamano);
        return null;
      });
    }
  });
}
