import 'package:flutter/material.dart';

import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../../models/entrega_entradas.dart' show ParteEntrega;
import '../../barra/cuentas/pesos.dart';
import '../cuentas/cierre_por_bloques.dart';

/// Lo de una caja (o de un día) en bloques, como lo muestran el cartel de
/// CERRAR CAJA, VENTAS y el cierre del jefe (6.9.10): **lo sin cargo** (sin
/// plata) y, aparte, **lo vendido** en bonificadas, precio entero y de afuera,
/// cada uno con cuántas, sus números y su plata.
///
/// [conPlata] false: sin ningún monto (quien vende no ve plata en VENTAS).
class ResumenDelCierre extends StatelessWidget {
  final CierrePorBloques cierre;
  final FiltroDelCierre filtro;
  final bool conPlata;

  const ResumenDelCierre({
    super.key,
    required this.cierre,
    this.filtro = FiltroDelCierre.todo,
    this.conPlata = true,
  });

  static String _numeros(List<TramoTalonario> t) => t.isEmpty ? '' : ' · ${TramoTalonario.legible(t)}';

  static const _colores = {
    BloqueDeEntradas.bonificadas: Color(0xFF5B3FA8),
    BloqueDeEntradas.precioEntero: Color(0xFF0F6E66),
    BloqueDeEntradas.deAfuera: Color(0xFF1A5FB4),
    BloqueDeEntradas.otras: Color(0xFF5F6368),
  };

  static const _iconos = {
    BloqueDeEntradas.bonificadas: Icons.percent,
    BloqueDeEntradas.precioEntero: Icons.add_card_outlined,
    BloqueDeEntradas.deAfuera: Icons.confirmation_number_outlined,
    BloqueDeEntradas.otras: Icons.help_outline,
  };

  @override
  Widget build(BuildContext context) {
    final sc = cierre.sinCargo;
    final gris = Theme.of(context).hintColor;
    Widget tarjeta({
      required Key key,
      required IconData icono,
      required Color color,
      required String titulo,
      required String detalle,
      String? monto,
      String? debajo,
    }) =>
        Container(
          key: key,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icono, size: 17, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(detalle, style: TextStyle(fontSize: 12.5, color: gris)),
                    if (debajo != null)
                      Text(debajo, style: TextStyle(fontSize: 12, color: gris)),
                  ],
                ),
              ),
              if (monto != null) ...[
                const SizedBox(width: 8),
                Text(monto, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
              ],
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (filtro.conSinCargo)
          tarjeta(
            key: const Key('bloque_sin_cargo'),
            icono: Icons.card_giftcard,
            color: Colors.blueGrey,
            titulo: 'Sin cargo',
            detalle: '${ParteEntrega.pulseras.cuantas(sc.pulseras)} · '
                '${ParteEntrega.generales.cuantas(sc.generales)}'
                '${_numeros(sc.numerosDeGenerales)}',
            debajo: sc.familias == 1 ? '1 familia' : '${sc.familias} familias',
            monto: conPlata ? r'$ 0' : null,
          ),
        for (final t in cierre.enOrden)
          if (filtro.incluye(t.bloque))
            tarjeta(
              key: Key('bloque_${t.bloque.name}'),
              icono: _iconos[t.bloque]!,
              color: _colores[t.bloque]!,
              titulo: t.bloque.titulo,
              detalle: '${t.cantidad} ${t.cantidad == 1 ? 'entrada' : 'entradas'}'
                  '${_numeros(t.numeros)}',
              debajo: conPlata && !t.vacio
                  ? 'Efectivo ${pesos(t.efectivo)} · Transferencia ${pesos(t.transferencia)}'
                  : null,
              monto: conPlata ? pesos(t.total) : null,
            ),
        if (filtro == FiltroDelCierre.todo && cierre.anuladas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              cierre.anuladas.length == 1
                  ? '1 venta anulada: no cuenta.'
                  : '${cierre.anuladas.length} ventas anuladas: no cuentan.',
              key: const Key('bloque_anuladas'),
              style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
