import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/ar_time.dart';
import '../../barra/cuentas/cierre_de_barra.dart' show diferenciaEnPalabras;
import '../../barra/cuentas/pesos.dart';
import '../../barra/jefe/barra_jefe_providers.dart';
import '../../entradas/cuentas/cierre_por_bloques.dart';
import '../../entradas/cuentas/entradas_del_dia.dart';
import '../../entradas/pdf/cierre_caja_entradas_pdf.dart';
import '../../entradas/pdf/papeles_de_entradas.dart';
import '../../entradas/providers/entradas_providers.dart';
import '../../entradas/services/nombre_de_la_fiesta.dart';
import '../../entradas/widgets/elegir_papel_del_cierre.dart';
import '../../entradas/widgets/resumen_del_cierre.dart';
import '../providers/entradas_del_dia_provider.dart';
import 'entregas_del_cierre.dart';
import 'estilo_del_sector.dart';

/// **ENTRADAS en el cierre de caja, por día, como COBROS** (6.9.10, pedido del
/// usuario el 30-nov-2026: "hoy en entradas sería todas las entradas que vendí
/// y entregué con sus detalles"): el día elegido arriba ([diaDelCierre]; sin
/// él, hoy), **todas las cajas de entradas que tuvieron algo ese día, de todas
/// las fiestas**, cada una con su fiesta, lo suyo de ese día en bloques (sin
/// cargo, bonificadas, precio entero, de afuera), lo contado y la diferencia
/// si cerró ese día, y la hoja de su cierre. Arriba, el total del día con todo
/// lo entregado sin cargo.
///
/// Anular, verificar y reimprimir una venta están en VENTAS. Acá no se escribe
/// nada. La web no tiene la base del equipo: ahí lo dice ([kEntradasDesdeLaPc]).
class SectorEntradasDelCierre extends ConsumerWidget {
  final bool isDark;

  /// El día elegido en el cierre (de Argentina, sin la hora); null: hoy.
  final DateTime? diaDelCierre;

  const SectorEntradasDelCierre({super.key, required this.isDark, this.diaDelCierre});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = isDark ? Colors.white60 : Colors.black54;
    Widget aviso(String clave, String texto) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            texto,
            key: Key(clave),
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
        );
    if (!ref.watch(entradasEnEsteEquipoProvider)) {
      return aviso('cierre_entradas_web', kEntradasDesdeLaPc);
    }
    final elegido = diaDelCierre;
    final dia = elegido != null
        ? DateTime.utc(elegido.year, elegido.month, elegido.day)
        : CierrePorBloques.diaAr(ref.watch(relojDelJefeProvider)());
    final delDia = ref.watch(entradasDelDiaProvider(dia));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Entradas del ${_fecha(dia)}',
          key: const Key('cierre_entradas_titulo'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        Text(
          'Todo lo vendido y lo entregado sin cargo ese día, de todas las fiestas. '
          'Anular, verificar y reimprimir una venta están en VENTAS.',
          style: TextStyle(fontSize: 12, color: muted),
        ),
        const SizedBox(height: 14),
        delDia.when(
          skipLoadingOnRefresh: true,
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: oroDelSector)),
          ),
          error: (_, _) => const Text('No se pudieron leer las entradas de ese día.'),
          data: (d) => d.sinNada
              ? aviso('cierre_entradas_sin_nada', 'Ese día no se vendió ni se entregó ninguna entrada.')
              : _ElDia(datos: d, isDark: isDark),
        ),
      ],
    );
  }

  static String _fecha(DateTime dia) =>
      '${dia.day.toString().padLeft(2, '0')}/${dia.month.toString().padLeft(2, '0')}/${dia.year}';
}

class _ElDia extends ConsumerWidget {
  final EntradasDelDia datos;
  final bool isDark;

  const _ElDia({required this.datos, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = datos.total;
    final muted = isDark ? Colors.white60 : Colors.black54;
    Widget fila(String a, String b, {Key? key, bool negrita = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(a)),
              Text(
                b,
                key: key,
                style: TextStyle(
                  fontWeight: negrita ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── El total del día ──
        Container(
          key: const Key('cierre_entradas_total'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: oroDelSector.withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('EL DÍA', style: TextStyle(fontWeight: FontWeight.w800, color: oroDelSector)),
              const SizedBox(height: 8),
              ResumenDelCierre(cierre: t),
              fila('Efectivo', pesos(t.efectivo)),
              fila('Transferencia', pesos(t.transferencia)),
              fila('Vendido', pesos(t.vendido), key: const Key('cierre_entradas_vendido'), negrita: true),
              if (t.cuentas.hayAnuladoDespues)
                fila(
                  'Anulado después del cierre',
                  pesos(t.cuentas.anuladoDespues),
                  color: Theme.of(context).colorScheme.error,
                ),
              Text(
                datos.cajas.length == 1 ? '1 caja' : '${datos.cajas.length} cajas',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // ── Cada caja ──
        for (final c in datos.cajas) _LaCaja(caja: c, isDark: isDark),
        // ── La caja de entregas (20-nov-2026): lo sin cargo por quién, de cada
        // fiesta que tuvo algo ese día ──
        for (final f in datos.fiestas) ...[
          const SizedBox(height: 18),
          EntregasDelCierre(fiesta: f, isDark: isDark),
        ],
      ],
    );
  }
}

class _LaCaja extends ConsumerWidget {
  final CajaDelDia caja;
  final bool isDark;

  const _LaCaja({required this.caja, required this.isDark});

  static String _hora(String iso) {
    final m = DateTime.tryParse(iso);
    return m == null ? '' : ArTime.formatHora(m).replaceAll(' hs', '');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = caja.caja;
    final muted = isDark ? Colors.white60 : Colors.black54;
    final estado = c.abierta
        ? 'abierta'
        : c.seCerroSola
            ? 'se cerró sola'
            : 'cerró ${_hora(c.cerradaAt!)}';
    final diferencia = c.diferencia;
    final textoCierre = c.abierta
        ? null
        : !caja.cerroEseDia
            ? null
            : diferencia == null
                ? 'Sin contar'
                : 'Contó ${pesos(c.efectivoContado ?? 0)} · ${diferenciaEnPalabras(diferencia)}';
    final colorCierre = diferencia == null || centavos(diferencia) == 0
        ? null
        : (centavos(diferencia) < 0 ? Theme.of(context).colorScheme.error : Colors.orange.shade800);
    return Container(
      key: Key('cierre_entradas_caja_${c.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Caja de ${c.operadorNombre ?? 'Jefe'}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${nombreDeLaFiesta(caja.fiesta)} · abrió ${_hora(c.abiertaAt)} · $estado',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              if (!c.abierta)
                IconButton(
                  key: Key('cierre_entradas_papel_${c.id}'),
                  tooltip: 'La hoja del cierre de esta caja',
                  onPressed: () => _papel(context, ref),
                  icon: const Icon(Icons.print_outlined),
                ),
            ],
          ),
          if (textoCierre != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                textoCierre,
                key: Key('cierre_entradas_diferencia_${c.id}'),
                style: TextStyle(fontWeight: FontWeight.w800, color: colorCierre),
              ),
            ),
          const SizedBox(height: 6),
          ResumenDelCierre(cierre: caja.delDia),
        ],
      ),
    );
  }

  /// La hoja del cierre de la caja (entera): elegir qué va y se abre.
  Future<void> _papel(BuildContext context, WidgetRef ref) async {
    final eleccion = await elegirPapelDelCierre(context);
    if (eleccion == null || !context.mounted) return;
    try {
      await ref.read(abrirCierreDeEntradasProvider)(
        DatosDelCierreDeEntradas(
          caja: caja.caja,
          bloques: caja.entera,
          fiesta: nombreDeLaFiesta(caja.fiesta),
          fechaFiesta: caja.fiesta.fechaEvento,
          conDetalle: eleccion.conDetalle,
          filtro: eleccion.filtro,
        ),
        context: context,
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la hoja del cierre. Probá de nuevo.')),
      );
    }
  }
}
