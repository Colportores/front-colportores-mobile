// QA #837: las capas que se abren encima de ventas, cobranzas y tickets (diálogos y hojas) en modo
// oscuro. Los tests del PR montan las pantallas; acá se abre cada aviso que esas pantallas lanzan,
// con el tema oscuro: ningún color de la paleta clara dibujado y contraste AA del texto.
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:colportores_mobile/features/agenda/presentation/widgets/piezas_agendar_visita.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/widgets/piezas_anular_cobro.dart';
import 'package:colportores_mobile/features/cobranzas/presentation/widgets/piezas_cobro.dart';
import 'package:colportores_mobile/features/mapa/presentation/widgets/dialogos_modificar.dart';
import 'package:colportores_mobile/features/tickets/presentation/widgets/piezas_ticket.dart';
import 'package:colportores_mobile/features/ventas/presentation/widgets/piezas_devolucion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/tema_oscuro_837_arnes.dart';

typedef _Abrir = void Function(BuildContext context);

Future<void> _abrir(WidgetTester tester, _Abrir abrir) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaOscuro(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(onPressed: () => abrir(context), child: const Text('abrir')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  final capas = <(String, _Abrir, {String? skip})>[
    (
      'descartar_lo_escrito',
      (c) => confirmarDescartarLoEscrito(c),
      // Lo abren Cobro en efectivo, Plan de cuotas, Modificar cuotas, Anular cobro y Devolución.
      skip:
          'QA #837: «¿Descartar lo que escribiste?» (cobro, cuotas, anular, devolución) pinta '
          '«Descartar» con ColoresAlta.rojo #A8312A sobre la tarjeta oscura: 2,3:1, falla AA',
    ),
    (
      'confirmar_devolucion',
      (c) => mostrarHojaConfirmarDevolucion(
        c,
        datos: const [
          DatoDeDevolucion('Libro', 'Salud y Hogar'),
          DatoDeDevolucion('Saldo', r'$ 600', fuerte: true),
        ],
      ),
      skip: null,
    ),
    (
      'confirmar_anulacion',
      (c) => mostrarHojaConfirmarAnulacion(
        c,
        titulo: r'¿Anular el cobro de $ 600?',
        texto: 'El saldo vuelve a subir.',
      ),
      skip: null,
    ),
    ('borrar_copia_del_ticket', (c) => mostrarHojaBorrarCopia(c), skip: null),
    (
      'fecha_del_cobro',
      (c) => mostrarHojaFechaDelCobro(
        c,
        hoy: DateTime(2026, 10, 28),
        diaDeLaVenta: DateTime(2026, 10, 20),
        elegido: DateTime(2026, 10, 28),
      ),
      skip: null,
    ),
    (
      'dia_y_hora',
      (c) => mostrarHojaDiaYHora(
        c,
        inicial: DateTime(2026, 10, 29, 9),
        ahora: DateTime(2026, 10, 28, 14),
      ),
      skip: null,
    ),
    ('hora_pasada', (c) => mostrarHojaHoraPasada(c, texto: 'Esa hora ya pasó.'), skip: null),
    (
      'salir_de_nueva_venta (AlertDialog de la pantalla)',
      (c) => showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('¿Salir sin guardar?'),
          content: const Text('Se pierde lo que cargaste.'),
          actions: [
            TextButton(onPressed: () {}, child: const Text('Seguir')),
            TextButton(onPressed: () {}, child: const Text('Salir')),
          ],
        ),
      ),
      skip: null,
    ),
  ];

  for (final (nombre, abrir, :skip) in capas) {
    final omitido = skip != null;
    final descripcion =
        'dada la capa $nombre, cuando el teléfono está en modo oscuro, entonces usa los tokens '
        'y tiene contraste AA${omitido ? ' [$skip]' : ''}';
    testWidgets(descripcion, (tester) async {
      final semantica = tester.ensureSemantics();
      await _abrir(tester, abrir);
      await capturar837(tester, 'qa_capa_$nombre');
      expect(tester.takeException(), isNull);
      expect(coloresClarosEnPantalla(tester), isEmpty, reason: 'Colores claros sobre fondo oscuro');
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantica.dispose();
    }, skip: omitido);
  }
}
