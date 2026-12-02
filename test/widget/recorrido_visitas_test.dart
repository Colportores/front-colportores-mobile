// Las visitas del recorrido de iOS (#815) corridas en Linux, sin simulador: la app real (`ColportoresApp`) con la
// cuenta de demostración, una base de Drift en memoria y la semilla del recorrido
// (`integration_test/recorrido/semilla.dart`), con el robot de `test/helpers/robot_de_pruebas.dart` (la misma
// semántica que el robot de iOS, con el reloj falso de `flutter_test`).
//
// Qué comprueba cada visita: que cada clave (`K`, `Espera`, `W`) exista, que cada toque con `navega: true`
// abra una pantalla, que los datos sembrados alcancen para lo que la visita fotografía y que al final se vuelva a
// Inicio. Si un paso falla el test falla con la visita, el paso, el error y los textos que se veían.
//
// Cada visita es un `testWidgets` que monta la app y siembra de cero (así lo destructivo de una no altera a las
// otras: más robusto que el recorrido de iOS, que las corre en orden sobre los mismos datos). Se corre un grupo o
// una visita con `--plain-name`:
//
//   flutter test test/widget/recorrido_visitas_test.dart --plain-name 'grupo A'
//   flutter test test/widget/recorrido_visitas_test.dart --plain-name 'grupo A visita ventas-cobro'
//
// Los grupos A, B, C y D son los de `integration_test/recorrido/visitas_{a,b,c,d}.dart`; con la lista vacía el grupo
// no tiene tests. El grupo «arnés» prueba cada tipo de paso con visitas de juguete. Lo que Linux no puede hacer
// (mapa de MapLibre, GPS, el selector de fotos del sistema —acá lo suple `CapturadorDelRecorrido`—, notificaciones del sistema, Keystore) está en la cabecera de
// `test/helpers/robot_de_pruebas.dart`.
import 'dart:io';

import 'package:colportores_mobile/features/auth/presentation/providers/sesion_notifier.dart';
import 'package:colportores_mobile/features/tickets/domain/services/captura_de_foto.dart';
import 'package:colportores_mobile/features/tickets/presentation/providers/tickets_providers.dart'
    show capturadorDeFotoProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/recorrido/foto_falsa.dart';
import '../../integration_test/recorrido/pasos.dart';
import '../../integration_test/recorrido/semilla.dart';
import '../../integration_test/recorrido/visitas_a.dart';
import '../../integration_test/recorrido/visitas_b.dart';
import '../../integration_test/recorrido/visitas_c.dart';
import '../../integration_test/recorrido/visitas_d.dart';
import '../helpers/robot_de_pruebas.dart';

/// Solo se comprueba la cobertura del inventario cuando se pide (ver el último grupo de `main`).
const _conCobertura = bool.fromEnvironment('RECORRIDO_COBERTURA');

/// Lo que vio cada visita: las pantallas (`…Page`) que se veían en cada captura, por visita. Lo usa el test de
/// cobertura del final del archivo (los tests de un archivo corren en orden y en el mismo proceso).
final _vistoPorVisita = <String, Map<String, List<String>>>{};

/// Las pantallas del inventario de #815 (las 50 que la primera tanda de #814 no alcanzaba): el recorrido tiene que
/// fotografiar cada una al menos una vez. Cuando una pasa a la lista de `_sinCaptura` es porque no se puede
/// alcanzar con el robot y el PR dice por qué.
const _inventario = <String>[
  'AgendarVisitaPage',
  'AlquilerPage',
  'AltaPersonaPage',
  'ElegirCasaParaAgendarPage',
  'FichaPersonaPage',
  'ModificarUbicacionPage',
  'RegistrarDepositoPage',
  'TicketDeTarjetaPage',
  'AgregarProductosPage',
  'AnularCobroPage',
  'ArmarColeccionPage',
  'AsiQuedoLaVentaPage',
  'CobroEfectivoPage',
  'ConfirmarRecibidoPage',
  'ConfirmarRecuperacionPasswordPage',
  'CorregirJornadaPage',
  'CuandoCobrarPage',
  'CuentaAsignadaPage',
  'CuotasDeLaVentaPage',
  'DetalleAgendaPage',
  'DetalleDePedidoPage',
  'DetalleDeTicketPage',
  'DetalleDeTransferenciaPage',
  'DetalleDelCobroPage',
  'DeudaCasaPage',
  'DevolucionPage',
  'ElegirUbicacionAlternativaPage',
  'EntregarAhoraPage',
  'EntregarOtroDiaPage',
  'EsperandoAsignacionPage',
  'FormularioDeNotaPage',
  'JornadasPorCerrarPage',
  'MarcarEntregadoPage',
  'ModificarAgendaPage',
  'ModificarCuotasPage',
  'ModificarPersonaPage',
  'NotaPersonaFormPage',
  'NotaUbicacionFormPage',
  'NotasBorradasDelLugarPage',
  'NotasBorradasPage',
  'NotasDePersonaPage',
  'NuevaVentaPage',
  'PersonasDelEspacioPage',
  'PlanDeCuotasPage',
  'PosiblesDuplicadosPage',
  'PreparacionDbLocalPage',
  'ResumenJornadaPage',
  'RevisandoCuentaPage',
  'VentaRegistradaPage',
  'VerificacionEmailPage',
];

/// Monta la app, siembra, corre [visita] y cierra la raíz.
Future<void> _correr(WidgetTester tester, Visita visita) async {
  final app = await montarAppDemo(tester);
  final robot = RobotDePruebas(tester);
  await robot.sembrar();
  await robot.pausa(const Duration(seconds: 2));
  await correrVisita(tester, robot, visita);
  _vistoPorVisita[visita.nombre] = Map.of(robot.paginasPorCaptura);
  await cerrarAppDemo(tester, app);
}

void _grupo(String nombre, List<Visita> visitas) {
  if (visitas.isEmpty) return;
  group('grupo $nombre', () {
    for (final visita in visitas) {
      testWidgets(
        'visita ${visita.nombre}',
        (tester) => _correr(tester, visita),
        timeout: const Timeout(Duration(minutes: 4)),
      );
    }
  });
}

void main() {
  _grupo('A', visitasA);
  _grupo('B', visitasB);
  _grupo('C', visitasC);
  _grupo('D', visitasD);

  // Al final: necesita que hayan corrido TODAS las visitas en el mismo proceso. CI reparte los tests de cada archivo
  // entre las tandas (`--total-shards`), así que ahí no puede correr: es opt-in, con
  //   flutter test test/widget/recorrido_visitas_test.dart --dart-define=RECORRIDO_COBERTURA=true
  // (sin `--plain-name`). Imprime `COBERTURA|<Page>|<visita>/<captura>` (con «*» la pantalla de arriba de todo).
  group('cobertura del inventario', skip: !_conCobertura, () {
    test('cada pantalla del inventario de #815 sale en alguna captura', () {
      final dondeSale = <String, List<String>>{};
      _vistoPorVisita.forEach((visita, capturas) {
        capturas.forEach((captura, paginas) {
          // La de arriba de todo va marcada con «*»: es la pantalla de la captura.
          for (var i = 0; i < paginas.length; i++) {
            (dondeSale[paginas[i]] ??= []).add(
              '$visita/$captura${i == paginas.length - 1 ? '*' : ''}',
            );
          }
        });
      });
      for (final pagina in _inventario) {
        // ignore: avoid_print
        print('COBERTURA|$pagina|${(dondeSale[pagina] ?? const <String>[]).join(', ')}');
      }
      expect(
        _inventario.where((p) => !dondeSale.containsKey(p)).toList(),
        isEmpty,
        reason: 'pantallas del inventario que ninguna captura de ninguna visita muestra',
      );
    });
  });

  // La cámara y la galería del recorrido (#824, P1 de #815): la foto del ticket de punta a punta.
  group('foto del ticket (#824)', () {
    test(
      'dado un capturador del recorrido, cuando se pide la cámara o la galería, contesta con la imagen',
      () async {
        final imagen = File(imagenDelRecorrido).readAsBytesSync();
        final capturador = CapturadorDelRecorrido(leer: () async => imagen);

        final camara = await capturador.sacarFoto();
        final galeria = await capturador.elegirDeLaGaleria();
        await capturador.abrirLosAjustes();

        expect(camara, isA<FotoCapturada>().having((f) => f.bytes, 'bytes', imagen));
        expect(galeria, isA<FotoCapturada>().having((f) => f.bytes, 'bytes', imagen));
        expect((capturador.vecesCamara, capturador.vecesGaleria), (1, 1));
      },
    );

    test(
      'dado que la imagen no se puede leer, cuando se pide la foto, contesta que falló y no lanza',
      () async {
        final capturador = CapturadorDelRecorrido(leer: () => throw StateError('sin asset'));

        expect(await capturador.sacarFoto(), isA<CapturaFallida>());
        expect(await capturador.elegirDeLaGaleria(), isA<CapturaFallida>());
      },
    );

    test('la imagen del recorrido es un PNG de la app que viaja en el .app', () {
      final imagen = File(imagenDelRecorrido).readAsBytesSync();

      expect(imagen.sublist(1, 4), 'PNG'.codeUnits);
      expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/marca/'));
    });

    testWidgets('el ticket de tarjeta llega a «Subiendo» con vista previa, galería y datos', (
      tester,
    ) async {
      final visita = visitasC.firstWhere((v) => v.nombre == 'ticket-de-tarjeta-con-foto');
      final app = await montarAppDemo(tester);
      final robot = RobotDePruebas(tester);
      await robot.sembrar();

      await correrVisita(tester, robot, visita);

      expect(robot.capturas, [
        'ticket-de-tarjeta-vista-previa',
        'ticket-de-tarjeta-vista-previa-de-la-galeria',
        'ticket-de-tarjeta-datos-vacios',
        'ticket-de-tarjeta-con-datos',
        'ticket-de-tarjeta-subiendo',
      ]);
      for (final captura in robot.capturas) {
        expect(robot.paginasPorCaptura[captura], contains('TicketDeTarjetaPage'), reason: captura);
      }
      final capturador = app.contenedor.read(capturadorDeFotoProvider)! as CapturadorDelRecorrido;
      expect((capturador.vecesCamara, capturador.vecesGaleria), (1, 1));
      await cerrarAppDemo(tester, app);
    }, timeout: const Timeout(Duration(minutes: 4)));

    testWidgets('el depósito en el banco con foto elegida de la galería queda registrado', (
      tester,
    ) async {
      final visita = visitasC.firstWhere((v) => v.nombre == 'registrar-deposito-con-ticket');
      final app = await montarAppDemo(tester);
      final robot = RobotDePruebas(tester);
      await robot.sembrar();

      await correrVisita(tester, robot, visita);

      expect(robot.capturas, [
        'registrar-deposito-con-la-foto',
        'registrar-deposito-ticket-con-datos',
        'registrar-deposito-con-ticket-registrado',
        'mis-tickets-con-el-deposito-con-foto',
      ]);
      expect(
        robot.paginasPorCaptura['registrar-deposito-con-la-foto'],
        contains('RegistrarDepositoPage'),
      );
      expect(
        robot.paginasPorCaptura['registrar-deposito-ticket-con-datos'],
        contains('RegistrarDepositoPage'),
      );
      final capturador = app.contenedor.read(capturadorDeFotoProvider)! as CapturadorDelRecorrido;
      expect((capturador.vecesCamara, capturador.vecesGaleria), (0, 1));
      await cerrarAppDemo(tester, app);
    }, timeout: const Timeout(Duration(minutes: 4)));
  });

  group('arnés', () {
    testWidgets('la semilla deja a la vista el colportor de la sesión y la casa sembrada', (
      tester,
    ) async {
      final app = await montarAppDemo(tester);
      final robot = RobotDePruebas(tester);
      await robot.sembrar();
      expect(sembrado.colportorId, app.contenedor.read(sesionProvider).value?.usuarioId);
      await cerrarAppDemo(tester, app);
    });

    testWidgets('K, C, Espera y Pausa: la pestaña Lista y sus casas sembradas', (tester) async {
      final robot = RobotDePruebas(tester);
      final app = await montarAppDemo(tester);
      await robot.sembrar();
      await correrVisita(
        tester,
        robot,
        const Visita('juguete-lista', 'lista', [
          Espera('lista_nueva'),
          C('juguete-lista'),
          Pausa(Duration(milliseconds: 500)),
        ]),
      );
      expect(robot.capturas, ['juguete-lista']);
      await cerrarAppDemo(tester, app);
    });

    testWidgets('K con navega: abre una pantalla; Atras vuelve; T toca por texto', (tester) async {
      final robot = RobotDePruebas(tester);
      final app = await montarAppDemo(tester);
      await robot.sembrar();
      await correrVisita(
        tester,
        robot,
        const Visita('juguete-configuracion', 'hoy', [
          K('inicio_configuracion'),
          C('configuracion'),
          Atras(),
          K('inicio_configuracion'),
          C('otra-vez'),
        ]),
      );
      expect(robot.capturas, ['configuracion', 'otra-vez']);
      await cerrarAppDemo(tester, app);
    });

    testWidgets('Fn y empujar: una pantalla empujada y la lectura de la semilla', (tester) async {
      final robot = RobotDePruebas(tester);
      final app = await montarAppDemo(tester);
      await robot.sembrar();
      var vistoEnFn = false;
      await correrVisita(
        tester,
        robot,
        Visita('juguete-empujar', 'hoy', [
          Fn('empujar una pantalla', (r) async {
            await r.empujar(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  key: const Key('pantalla_empujada'),
                  appBar: AppBar(title: const Text('Una pantalla empujada')),
                  body: Text('Colportor ${sembrado.colportorId}'),
                ),
              ),
            );
            vistoEnFn = r.hayClave('pantalla_empujada') && r.hayTexto('Una pantalla empujada');
          }),
          const C('pantalla-empujada'),
        ]),
      );
      expect(vistoEnFn, isTrue);
      await cerrarAppDemo(tester, app);
    });

    testWidgets('un paso que falla hace fallar la visita con un mensaje claro', (tester) async {
      final robot = RobotDePruebas(tester);
      final app = await montarAppDemo(tester);
      await robot.sembrar();
      Object? falla;
      try {
        await correrVisita(
          tester,
          robot,
          const Visita('juguete-que-falla', 'hoy', [K('una_clave_que_no_existe')]),
        );
      } on TestFailure catch (e) {
        falla = e;
      }
      expect(falla, isNotNull);
      final mensaje = falla.toString();
      expect(mensaje, contains('juguete-que-falla'));
      expect(mensaje, contains('K(una_clave_que_no_existe)'));
      expect(mensaje, contains('En pantalla'));
      // Y la visita dejó la app en Inicio.
      expect(robot.hayClave('inicio_principal'), isTrue);
      await cerrarAppDemo(tester, app);
    });
  });
}
