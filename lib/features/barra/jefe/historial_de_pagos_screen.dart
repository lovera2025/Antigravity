import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/ar_time.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/utils/solo_jefe.dart';
import '../cuentas/deuda_con_proveedores.dart';
import '../cuentas/pesos.dart';
import '../datos/proveedores_barra.dart';
import '../estilos/disenio_barra.dart';
import '../providers/barra_providers.dart';
import 'barra_jefe_providers.dart';
import 'comprobante_pago_proveedor_pdf.dart';
import 'pagos_a_proveedores.dart';
import 'proveedores_providers.dart';

/// **HISTORIAL DE PAGOS a los proveedores** (8-dic-2026): cada pago con su comprobante.
/// REIMPRIMIR sale con COPIA. ANULAR es solo del jefe, con motivo: lo pagado vuelve a
/// figurar como deuda y se borra el egreso de Finanzas.
class HistorialDePagosScreen extends ConsumerStatefulWidget {
  const HistorialDePagosScreen({super.key});

  @override
  ConsumerState<HistorialDePagosScreen> createState() => _HistorialDePagosScreenState();
}

class _HistorialDePagosScreenState extends ConsumerState<HistorialDePagosScreen> {
  bool _trabajando = false;
  ({String texto, bool error})? _dicho;

  /// La llave: anular un pago es del jefe, en modo jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    if (mounted) setState(() => _dicho = (texto: kSoloEnModoJefe, error: true));
    return true;
  }

  String? _notasDe(PagoAProveedor p) =>
      ref.read(proveedoresDeLaBarraProvider).value?.porId(p.proveedorId)?.notas;

  Future<void> _anular(PagoAProveedor pago) async {
    if (_trabajando) return;
    if (_frenaSinModoJefe()) return;
    final pagos = ref.read(pagosAProveedoresProvider);
    if (pagos == null) return;
    final motivo = await showDialog<String>(context: context, builder: (_) => _MotivoDeAnular(pago: pago));
    if (motivo == null || !mounted) return;
    setState(() => _trabajando = true);
    try {
      final a = await pagos.anular(pago, motivo: motivo, quien: quienEsElJefe(ref));
      unawaited(ref.read(subirDeLaBarraProvider)('barra_pagos_proveedor', a.id));
      if (pago.egresoId != null) unawaited(ref.read(subirDeLaBarraProvider)('egresos', pago.egresoId!));
    } catch (_) {
      if (mounted) {
        setState(() {
          _trabajando = false;
          _dicho = (texto: 'No se pudo anular. No se cambió nada: probá de nuevo.', error: true);
        });
      }
      return;
    }
    ref.invalidate(pagosAProveedoresListaProvider);
    if (mounted) {
      setState(() {
        _trabajando = false;
        _dicho = (texto: 'Anulado el ${ComprobantePagoProveedorPdf.numeroDe(pago.numero)}.', error: false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = temaDeVender(ref.watch(disenioDeLaBarraProvider), base: Theme.of(context));
    return Theme(data: tema, child: Builder(builder: _pantalla));
  }

  Widget _pantalla(BuildContext context) {
    final esJefe = ref.watch(esRolJefeProvider);
    final puede = ref.watch(pagosAProveedoresProvider) != null;
    final lista = ref.watch(pagosAProveedoresListaProvider);
    final margen = CortesPantalla.esCelular(MediaQuery.sizeOf(context).width) ? 12.0 : 24.0;
    final t = TemaBarra.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('HISTORIAL DE PAGOS', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: lista.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('No se pudieron leer los pagos.')),
            data: (todos) {
              final pagos = [for (final p in todos) if (!p.esAnulacion) p]
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              final dicho = _dicho;
              return ListView(
                key: const Key('historial_pagos'),
                padding: EdgeInsets.fromLTRB(margen, 12, margen, 24),
                children: [
                  if (pagos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Todavía no se le pagó a ningún proveedor.', key: Key('historial_vacio')),
                    ),
                  for (final p in pagos) _pago(p, todos, esJefe: esJefe && puede),
                  if (dicho != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        dicho.texto,
                        key: const Key('historial_dicho'),
                        style: TextStyle(color: dicho.error ? t.mal : t.bien, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _pago(PagoAProveedor p, List<PagoAProveedor> todos, {required bool esJefe}) {
    final t = TemaBarra.of(context);
    final anulacion = todos.where((a) => a.esAnulacion && a.anulaA == p.id).firstOrNull;
    final fecha = DateTime.tryParse(p.fecha);
    final cuando = fecha == null ? '' : ArTime.formatFechaHora(fecha);
    final anulado = DeudaConLosProveedores.anulado(p, todos);
    return Card(
      key: Key('historial_${p.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${ComprobantePagoProveedorPdf.numeroDe(p.numero)} · ${p.proveedorNombre}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    decoration: anulado ? TextDecoration.lineThrough : null,
                  ),
                ),
                Text('$cuando · ${p.medio ?? ''} · ${pesos(p.total)}', style: TextStyle(color: t.textoSuave)),
                if (anulacion != null)
                  Text('ANULADO: ${anulacion.motivo ?? ''}', style: TextStyle(color: t.mal, fontWeight: FontWeight.w700)),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  key: Key('historial_reimprimir_${p.id}'),
                  onPressed: () => ref.read(abrirComprobanteDePagoProvider)(
                    p,
                    notasDelProveedor: _notasDe(p),
                    copia: true,
                    anulado: anulacion?.motivo,
                    context: context,
                  ),
                  child: const Text('REIMPRIMIR'),
                ),
                if (!anulado)
                  TextButton(
                    key: Key('historial_anular_${p.id}'),
                    onPressed: esJefe && !_trabajando ? () => _anular(p) : null,
                    child: const Text('ANULAR'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MotivoDeAnular extends StatefulWidget {
  final PagoAProveedor pago;

  const _MotivoDeAnular({required this.pago});

  @override
  State<_MotivoDeAnular> createState() => _MotivoDeAnularState();
}

class _MotivoDeAnularState extends State<_MotivoDeAnular> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Anular el ${ComprobantePagoProveedorPdf.numeroDe(widget.pago.numero)}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A ${widget.pago.proveedorNombre}, ${pesos(widget.pago.total)}. Lo pagado vuelve a figurar como deuda y se '
                'borra el egreso de Finanzas.',
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('historial_motivo'),
                controller: _motivo,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Motivo'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('VOLVER')),
          FilledButton(
            key: const Key('historial_anular_si'),
            onPressed: _motivo.text.trim().isEmpty ? null : () => Navigator.of(context).pop(_motivo.text.trim()),
            child: const Text('ANULAR'),
          ),
        ],
      );
}
