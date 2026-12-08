import 'package:flutter/material.dart';

import '../../../../core/presentation/hoja_inferior.dart';
import '../../../../core/theme/colores_colportaje.dart';
import '../textos_anular_cobro.dart';

// Las piezas de la vista 30 B (Detalle del cobro y Anular un cobro, HU-COB-006). Todas crecen con el
// texto (`textScaler` 2.0): nada tiene alto fijo salvo el mínimo táctil.

/// Una línea del detalle: «Fecha · Hoy 14:10».
class DatoDelCobro {
  const DatoDelCobro({
    required this.clave,
    required this.rotulo,
    required this.valor,
    this.rojo,
    this.envolver = false,
  });

  final String clave;
  final String rotulo;
  final String valor;

  /// El valor va en rojo y en negrita (el estado «Anulado · …»).
  final bool? rojo;

  /// Si el rótulo y el valor no entran en una línea (texto grande), el valor pasa a la de abajo en vez de
  /// desbordar: lo usa «Ahora dice» de 30 C, que tiene un rótulo largo y un valor con tres datos.
  final bool envolver;
}

/// La tarjeta con las líneas rótulo / valor del detalle (30B-01).
class FilasDelCobro extends StatelessWidget {
  const FilasDelCobro({super.key, required this.datos});

  final List<DatoDelCobro> datos;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('detalle_cobro_filas'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.colores.tarjeta,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colores.borde),
      ),
      child: Column(
        children: [
          for (final d in datos)
            Semantics(
              container: true,
              label: '${d.rotulo}: ${d.valor}',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: _linea(context, d),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static Widget _linea(BuildContext context, DatoDelCobro d) {
    final rotulo = Text(d.rotulo, style: TextStyle(fontSize: 14, color: context.colores.gris));
    final valor = Text(
      d.valor,
      key: Key(d.clave),
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 14,
        fontWeight: d.rojo == true ? FontWeight.w600 : FontWeight.w400,
        color: d.rojo == true ? context.colores.error : context.colores.tinta,
      ),
    );
    if (d.envolver) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 2,
        children: [rotulo, valor],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        rotulo,
        const SizedBox(width: 12),
        Expanded(child: valor),
      ],
    );
  }
}

/// El aviso informativo (30B-06, 30C-03, 30C-05, 30C-10 y 30C-11): fondo azul claro, sin ser un error ni una advertencia.
class AvisoInformativo extends StatelessWidget {
  const AvisoInformativo({
    super.key,
    required this.texto,
    this.clave = const Key('detalle_cobro_aviso_info'),
  });

  final String texto;

  /// La clave del aviso: con dos a la vez en una pantalla (30 C) cada uno lleva la suya.
  final Key clave;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        key: clave,
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: context.colores.azulFondo,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colores.azul, width: 1.5),
        ),
        child: Text(
          texto,
          style: TextStyle(fontSize: 13.5, height: 1.35, color: context.colores.azul),
        ),
      ),
    );
  }
}

/// El botón rojo de «Anular cobro» del detalle (30B-01), debajo de la nota del plazo. Apagado, no se
/// toca.
class BotonAnularCobro extends StatelessWidget {
  const BotonAnularCobro({super.key, required this.alPresionar});

  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: const Key('detalle_cobro_anular'),
      onPressed: alPresionar,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        foregroundColor: context.colores.error,
        side: BorderSide(color: context.colores.error, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: const Text(
        TextosAnularCobro.anularCobro,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }
}

const _formaHoja = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
);

/// La segunda confirmación (30B-04): «¿Anular el cobro de $ 600?». Devuelve `true` con «Sí, anular» y
/// `false` con «No, volver» o al cerrarla sin elegir. Un segundo toque no vuelve a contestar.
Future<bool> mostrarHojaConfirmarAnulacion(
  BuildContext context, {
  required String titulo,
  required String texto,
}) async {
  final confirmo = await mostrarHojaInferior<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colores.tarjeta,
    shape: _formaHoja,
    builder: (_) => HojaConfirmarAnulacion(titulo: titulo, texto: texto),
  );
  return confirmo ?? false;
}

class HojaConfirmarAnulacion extends StatefulWidget {
  const HojaConfirmarAnulacion({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  State<HojaConfirmarAnulacion> createState() => _HojaConfirmarAnulacionState();
}

class _HojaConfirmarAnulacionState extends State<HojaConfirmarAnulacion> {
  var _respondio = false;

  void _responder(bool si) {
    if (_respondio) return;
    _respondio = true;
    Navigator.of(context).pop(si);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.titulo,
                key: const Key('anular_cobro_confirmar_titulo'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.texto,
              key: const Key('anular_cobro_confirmar_texto'),
              style: TextStyle(fontSize: 14, height: 1.4, color: context.colores.tinta),
            ),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('anular_cobro_si'),
              onPressed: () => _responder(true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: context.colores.error,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                TextosAnularCobro.siAnular,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              key: const Key('anular_cobro_no'),
              onPressed: () => _responder(false),
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(
                TextosAnularCobro.noVolver,
                style: TextStyle(fontWeight: FontWeight.w600, color: context.colores.azul),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
