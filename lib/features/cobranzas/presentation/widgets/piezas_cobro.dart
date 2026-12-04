import 'package:flutter/material.dart';

import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../../../agenda/presentation/formato_agendar_visita.dart';
import '../../../ventas/presentation/formato_venta.dart' show FormatoVenta;
import '../textos_cobro.dart';

// Las piezas de la vista 28 (Cobro en efectivo). Todas crecen con el texto (`textScaler` 2.0): nada
// tiene alto fijo salvo el mínimo táctil de 48.

TextStyle _estiloRotulo(BuildContext context) => TextStyle(
  fontFamily: 'JetBrainsMono',
  fontSize: 10.5,
  letterSpacing: 1.6,
  color: context.colores.gris,
);

/// El resumen de la venta que se cobra: «Venta 0042 · 12/10», lo pagado y el saldo.
class ResumenDeLaVenta extends StatelessWidget {
  const ResumenDeLaVenta({
    super.key,
    required this.titulo,
    required this.totalCentavos,
    required this.cobradoCentavos,
    required this.saldoCentavos,
  });

  final String titulo;
  final int totalCentavos;
  final int cobradoCentavos;
  final int saldoCentavos;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('cobro_resumen'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.colores.tarjeta,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colores.borde),
      ),
      child: Column(
        children: [
          _Fila(clave: 'cobro_total', rotulo: titulo, valor: FormatoVenta.monto(totalCentavos)),
          _Fila(
            clave: 'cobro_pagado',
            rotulo: TextosCobro.pagado,
            valor: FormatoVenta.monto(cobradoCentavos),
          ),
          _Fila(
            clave: 'cobro_saldo',
            rotulo: TextosCobro.saldo,
            valor: FormatoVenta.monto(saldoCentavos),
            fuerte: true,
          ),
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.clave,
    required this.rotulo,
    required this.valor,
    this.fuerte = false,
  });

  final String clave;
  final String rotulo;
  final String valor;
  final bool fuerte;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$rotulo: $valor',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  rotulo,
                  style: TextStyle(
                    fontSize: 14,
                    color: fuerte ? context.colores.tinta : context.colores.gris,
                    fontWeight: fuerte ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                valor,
                key: Key(clave),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: fuerte ? 16 : 14,
                  fontWeight: fuerte ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El campo FECHA: el día del cobro y «Cambiar», que abre la hoja «¿Cuándo te pagó?» (28·04).
class CampoDeFechaDelCobro extends StatelessWidget {
  const CampoDeFechaDelCobro({super.key, required this.texto, required this.alCambiar, this.error});

  final String texto;

  /// `null` = el campo no responde (se está registrando).
  final VoidCallback? alCambiar;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final conError = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: ExcludeSemantics(child: Text(TextosCobro.fecha, style: _estiloRotulo(context))),
        ),
        Semantics(
          button: true,
          enabled: alCambiar != null,
          label: '${TextosCobro.fecha}: $texto. ${TextosCobro.cambiar}',
          excludeSemantics: true,
          onTap: alCambiar,
          child: InkWell(
            key: const Key('cobro_fecha'),
            onTap: alCambiar,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: context.colores.tarjeta,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: conError ? context.colores.error : context.colores.borde,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(texto, style: const TextStyle(fontSize: 16))),
                  const SizedBox(width: 10),
                  Text(
                    TextosCobro.cambiar,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: alCambiar == null ? context.colores.gris : context.colores.azul,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (conError)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                error!,
                key: const Key('cobro_fecha_error'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.colores.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// El aviso verde de lo que quedó hecho (28·06).
class AvisoDeCobroHecho extends StatelessWidget {
  const AvisoDeCobroHecho({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        key: const Key('cobro_aviso_ok'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: context.colores.exitoFondo,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colores.exito, width: 1.5),
        ),
        child: Text(
          texto,
          style: TextStyle(fontSize: 13.5, height: 1.35, color: context.colores.exito),
        ),
      ),
    );
  }
}

/// La marca grande de «Venta pagada» (28·07).
class MarcaDeVentaPagada extends StatelessWidget {
  const MarcaDeVentaPagada({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        key: const Key('cobro_venta_pagada'),
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: context.colores.exito, shape: BoxShape.circle),
                child: Text('★', style: TextStyle(fontSize: 28, color: context.colores.sobreExito)),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'SourceSerif4',
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.4, color: context.colores.gris),
            ),
          ],
        ),
      ),
    );
  }
}

/// Las filas grises mientras se lee la venta.
class EsqueletoDelCobro extends StatelessWidget {
  const EsqueletoDelCobro({super.key, this.etiqueta = TextosCobro.cargandoLaVenta});

  /// Lo que dice el lector de pantalla mientras carga.
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    Widget bloque(double alto) => Container(
      height: alto,
      decoration: BoxDecoration(
        color: context.colores.esqueleto,
        borderRadius: BorderRadius.circular(14),
      ),
    );
    return Semantics(
      liveRegion: true,
      label: etiqueta,
      child: ExcludeSemantics(
        child: Column(
          key: const Key('cobro_cargando'),
          children: [
            bloque(92),
            const SizedBox(height: 10),
            bloque(56),
            const SizedBox(height: 10),
            bloque(56),
          ],
        ),
      ),
    );
  }
}

const _formaHoja = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
);

/// La hoja «¿Cuándo te pagó?» (28·04): Hoy, Ayer, anteayer y «Otro día…», sin días antes de la venta.
/// Devuelve el día elegido al tocar «Listo», o `null` si se la cierra sin confirmar (no cambia nada).
/// [hoy], [diaDeLaVenta] y [elegido] son fechas sin hora (día de Montevideo).
Future<DateTime?> mostrarHojaFechaDelCobro(
  BuildContext context, {
  required DateTime hoy,
  required DateTime diaDeLaVenta,
  required DateTime elegido,
  String titulo = TextosCobro.hojaTitulo,
  String? pista,
}) => mostrarHojaInferior<DateTime>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.colores.tarjeta,
  shape: _formaHoja,
  builder: (_) => HojaFechaDelCobro(
    hoy: hoy,
    diaDeLaVenta: diaDeLaVenta,
    elegido: elegido,
    titulo: titulo,
    pista: pista,
  ),
);

class HojaFechaDelCobro extends StatefulWidget {
  const HojaFechaDelCobro({
    super.key,
    required this.hoy,
    required this.diaDeLaVenta,
    required this.elegido,
    this.titulo = TextosCobro.hojaTitulo,
    this.pista,
  });

  final DateTime hoy;
  final DateTime diaDeLaVenta;
  final DateTime elegido;

  /// «¿Cuándo te pagó?» en el cobro; el ticket de tarjeta pregunta de qué día es.
  final String titulo;

  /// La línea de abajo con el rango permitido; sin ella, la del cobro («No puede ser antes de la
  /// venta…»).
  final String? pista;

  @override
  State<HojaFechaDelCobro> createState() => _HojaFechaDelCobroState();
}

class _HojaFechaDelCobroState extends State<HojaFechaDelCobro> {
  late DateTime _dia = widget.elegido;
  var _abriendoElCalendario = false;

  bool _sePuede(DateTime d) => !d.isBefore(widget.diaDeLaVenta) && !d.isAfter(widget.hoy);

  Future<void> _otroDia() async {
    if (_abriendoElCalendario) return;
    _abriendoElCalendario = true;
    try {
      final elegido = await showDatePicker(
        context: context,
        initialDate: _sePuede(_dia) ? _dia : widget.hoy,
        firstDate: widget.diaDeLaVenta,
        lastDate: widget.hoy,
      );
      if (elegido != null && mounted) {
        setState(() => _dia = DateTime(elegido.year, elegido.month, elegido.day));
      }
    } finally {
      _abriendoElCalendario = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Hoy (0), ayer (1) y anteayer (2), menos los que quedan antes de la venta.
    final atajos = <({int atras, DateTime dia})>[
      for (var i = 0; i < 3; i++)
        if (_sePuede(FormatoCobro.diasAntes(widget.hoy, i)))
          (atras: i, dia: FormatoCobro.diasAntes(widget.hoy, i)),
    ];
    final hayMas = widget.diaDeLaVenta.isBefore(FormatoCobro.diasAntes(widget.hoy, 2));
    final fueraDeAtajo = !atajos.any((a) => FormatoAgendarVisita.mismoDia(a.dia, _dia));

    Widget chip(String texto, DateTime dia, Key clave) {
      final elegido = FormatoAgendarVisita.mismoDia(dia, _dia);
      return Semantics(
        selected: elegido,
        button: true,
        excludeSemantics: true,
        label: texto,
        onTap: () => setState(() => _dia = dia),
        child: ChoiceChip(
          key: clave,
          label: Text(texto),
          selected: elegido,
          showCheckmark: false,
          selectedColor: context.colores.navy,
          backgroundColor: context.colores.tarjeta,
          side: BorderSide(color: elegido ? context.colores.navy : context.colores.bordeInput),
          labelStyle: TextStyle(color: elegido ? context.colores.sobreNavy : context.colores.tinta),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() => _dia = dia),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(widget.titulo, style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in atajos)
                  chip(
                    switch (a.atras) {
                      0 => TextosCobro.hoy,
                      1 => TextosCobro.ayer,
                      _ => FormatoAgendarVisita.diaCorto(a.dia),
                    },
                    a.dia,
                    Key('cobro_dia_${a.atras}'),
                  ),
                if (fueraDeAtajo)
                  chip(
                    FormatoAgendarVisita.diaCortoYMes(_dia),
                    _dia,
                    const Key('cobro_dia_elegido'),
                  ),
                if (hayMas)
                  ActionChip(
                    key: const Key('cobro_otro_dia'),
                    label: const Text(TextosCobro.otroDia),
                    backgroundColor: context.colores.tarjeta,
                    side: BorderSide(color: context.colores.bordeInput),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onPressed: _otroDia,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              widget.pista ??
                  TextosCobro.fechaFueraDeRango(FormatoAgendarVisita.diaYMes(widget.diaDeLaVenta)),
              key: const Key('cobro_rango'),
              style: TextStyle(fontSize: 12.5, color: context.colores.gris),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('cobro_hoja_listo'),
              onPressed: () => Navigator.of(context).pop(_dia),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: context.colores.navy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                TextosCobro.listo,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
