import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/utils/solo_jefe.dart';
import '../cuentas/deuda_con_proveedores.dart';
import '../cuentas/pesos.dart';
import '../datos/proveedores_barra.dart';
import '../estilos/disenio_barra.dart';
import '../providers/barra_providers.dart';
import 'barra_jefe_providers.dart';
import 'ganancia_del_jefe.dart' show gananciaDelJefeProvider;
import 'pagos_a_proveedores.dart';
import 'proveedores_providers.dart';

String _plata(int centavos) => pesos(deCentavos(centavos));

/// "10,67", "183".
String _cuantas(double n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2).replaceAll('.', ',');

/// **PAGAR A UN PROVEEDOR** (8-dic-2026, pedido del usuario): se elige el proveedor, aparecen
/// solo sus productos con lo que se le debe de todas las fiestas, lo ya pagado y lo que falta;
/// se tilda lo que se paga (o "Seleccionar todos") y el total se ve en el momento. REGISTRAR
/// EL PAGO guarda el pago y el egreso de Finanzas juntos y abre el comprobante A4.
///
/// Solo el jefe, en modo jefe, desde la PC (en la web se mira). Pide internet: que esté todo
/// lo vendido.
class PagarAProveedorScreen extends ConsumerStatefulWidget {
  /// Las fiestas que se juntan (todas las que ya empezaron).
  final List<Evento> fiestas;

  /// El proveedor con que abre. Null: el primero al que se le debe.
  final String? proveedorId;

  const PagarAProveedorScreen({super.key, required this.fiestas, this.proveedorId});

  @override
  ConsumerState<PagarAProveedorScreen> createState() => _PagarAProveedorScreenState();
}

class _PagarAProveedorScreenState extends ConsumerState<PagarAProveedorScreen> {
  late String? _proveedor = widget.proveedorId;
  final _tildados = <String>{};
  String _medio = 'Efectivo';
  final _referencia = TextEditingController();
  bool _pagando = false;
  ({String texto, bool error})? _dicho;

  String get _clave => claveDeFiestas(widget.fiestas);

  @override
  void dispose() {
    _referencia.dispose();
    super.dispose();
  }

  /// La llave: pagar es del jefe, en modo jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    if (mounted) setState(() => _dicho = (texto: kSoloEnModoJefe, error: true));
    return true;
  }

  int _elegido(DeudaConUnProveedor d) => [
        for (final p in d.productos)
          if (_tildados.contains(p.productoId) && p.sePuedePagar) p.falta,
      ].fold(0, (s, n) => s + n);

  /// **Registra el pago.** Primero baja de la nube lo vendido y lo ya pagado (solo en la app)
  /// y **vuelve a hacer la cuenta**: si otra PC ya pagó algo de lo tildado o llegaron ventas,
  /// lo dice y no paga (revisión del 9-dic: el monto salía de la pantalla, de antes de bajar,
  /// y se podía pagar dos veces). Recién con la cuenta al día pregunta y guarda.
  Future<void> _registrarElPago(DeudaConUnProveedor deuda) async {
    if (_pagando) return;
    if (_frenaSinModoJefe()) return;
    final proveedor = deuda.proveedor;
    final pagos = ref.read(pagosAProveedoresProvider);
    if (proveedor == null || pagos == null) return;
    final enPantalla = DeudaConLosProveedores.renglonesPara(deuda, _tildados).fold(0, (s, r) => s + r.centavos);
    if (enPantalla == 0) {
      setState(() => _dicho = (texto: 'Tildá lo que pagás.', error: true));
      return;
    }
    setState(() {
      _pagando = true;
      _dicho = null;
    });
    if (ref.read(bajarParaPagarProvider) case final bajar?) {
      final bajo = await bajar().timeout(const Duration(seconds: 30), onTimeout: () => false);
      if (!bajo) {
        if (mounted) {
          setState(() {
            _pagando = false;
            _dicho = (
              texto: 'Sin internet no se paga: hace falta que esté todo lo vendido y lo ya pagado. Probá cuando vuelva.',
              error: true,
            );
          });
        }
        return;
      }
    }
    // La cuenta otra vez, con lo que acaba de bajar.
    ref.invalidate(pagosAProveedoresListaProvider);
    ref.invalidate(proveedoresDeLaBarraProvider);
    ref.invalidate(gananciaDelJefeProvider(_clave));
    final DeudaConLosProveedores fresca;
    try {
      fresca = await ref.read(deudaConProveedoresProvider(_clave).future);
    } catch (_) {
      if (mounted) {
        setState(() {
          _pagando = false;
          _dicho = (texto: 'No se pudo volver a hacer la cuenta. No se pagó nada: probá de nuevo.', error: true);
        });
      }
      return;
    }
    final deudaFresca = fresca.delProveedor(proveedor.id);
    final renglones = deudaFresca == null ? const <RenglonDelPago>[] : DeudaConLosProveedores.renglonesPara(deudaFresca, _tildados);
    final total = renglones.fold(0, (s, r) => s + r.centavos);
    if (!mounted) return;
    if (total != enPantalla) {
      setState(() {
        _pagando = false;
        _dicho = (
          texto: 'Cambió lo que se le debe (otra PC pagó algo o llegaron ventas): ahora es ${_plata(total)}. '
              'Revisalo y tocá REGISTRAR EL PAGO de nuevo.',
          error: true,
        );
      });
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('pagar_confirmar'),
        title: const Text('Registrar el pago'),
        content: Text(
          'A ${proveedor.nombre}: ${_plata(total)} en ${_medio.toLowerCase()}.\n\n'
          'Se guarda también el egreso en Finanzas (Proveedores), sin tocar la caja de cobros.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('VOLVER')),
          FilledButton(
            key: const Key('pagar_confirmar_si'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('SÍ, REGISTRAR'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      if (mounted) setState(() => _pagando = false);
      return;
    }
    final PagoAProveedor pago;
    try {
      pago = await pagos.pagar(
        proveedor: proveedor,
        renglones: renglones,
        medio: _medio,
        referencia: _referencia.text,
        quien: quienEsElJefe(ref),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _pagando = false;
          _dicho = (texto: 'No se pudo registrar el pago. No se guardó nada: probá de nuevo.', error: true);
        });
      }
      return;
    }
    unawaited(ref.read(subirDeLaBarraProvider)('egresos', pago.egresoId!));
    unawaited(ref.read(subirDeLaBarraProvider)('barra_pagos_proveedor', pago.id));
    ref.invalidate(pagosAProveedoresListaProvider);
    if (!mounted) return;
    setState(() {
      _pagando = false;
      _tildados.clear();
      _referencia.clear();
      _dicho = (texto: 'Pago registrado: ${ComprobanteN.de(pago)} por ${_plata(pago.centavos)}.', error: false);
    });
    await ref.read(abrirComprobanteDePagoProvider)(pago, notasDelProveedor: proveedor.notas, context: context);
  }

  @override
  Widget build(BuildContext context) {
    final tema = temaDeVender(ref.watch(disenioDeLaBarraProvider), base: Theme.of(context));
    return Theme(data: tema, child: Builder(builder: _pantalla));
  }

  Widget _pantalla(BuildContext context) {
    final deuda = ref.watch(deudaConProveedoresProvider(_clave));
    final esJefe = ref.watch(esRolJefeProvider);
    final puedePagar = ref.watch(pagosAProveedoresProvider) != null;
    final margen = CortesPantalla.esCelular(MediaQuery.sizeOf(context).width) ? 12.0 : 24.0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('PAGAR A UN PROVEEDOR', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: deuda.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('No se pudo armar lo que se le debe a cada proveedor.')),
            data: (d) => _cuerpo(d, esJefe: esJefe, puedePagar: puedePagar, margen: margen),
          ),
        ),
      ),
    );
  }

  Widget _cuerpo(DeudaConLosProveedores d, {required bool esJefe, required bool puedePagar, required double margen}) {
    final t = TemaBarra.of(context);
    final conProveedor = [for (final p in d.porProveedor) if (p.proveedor != null) p];
    // Lo sin proveedor no se paga: nunca queda elegido (se elige en LOS PROVEEDORES).
    final elegido = (_proveedor == null ? null : d.delProveedor(_proveedor)) ??
        conProveedor.where((p) => p.falta > 0).firstOrNull ??
        conProveedor.firstOrNull;
    final sin = d.sinProveedor;
    final dicho = _dicho;
    return ListView(
      key: const Key('pagar_lista'),
      padding: EdgeInsets.fromLTRB(margen, 12, margen, 24),
      children: [
        if (conProveedor.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Todavía no hay proveedores con algo para pagar. Cargalos en LOS PROVEEDORES.',
              key: Key('pagar_sin_proveedores'),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in conProveedor)
                ChoiceChip(
                  key: Key('pagar_proveedor_${p.proveedor!.id}'),
                  label: Text(p.falta > 0 ? '${p.nombre} · ${_plata(p.falta)}' : '${p.nombre} · al día'),
                  selected: elegido?.proveedor?.id == p.proveedor!.id,
                  onSelected: (_) => setState(() {
                    _proveedor = p.proveedor!.id;
                    _tildados.clear();
                    _dicho = null;
                  }),
                ),
            ],
          ),
        if (sin != null && sin.falta > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${sin.productos.length == 1 ? '1 producto no tiene' : '${sin.productos.length} productos no tienen'} '
              'proveedor (${_plata(sin.falta)}): elegilo en LOS PROVEEDORES para poder pagarlo.',
              key: const Key('pagar_sin_proveedor'),
              style: TextStyle(color: t.atencion, fontWeight: FontWeight.w600),
            ),
          ),
        if (elegido != null) ...[
          const SizedBox(height: 14),
          _tabla(elegido, esJefe: esJefe && puedePagar),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                key: const Key('pagar_medio'),
                segments: const [
                  ButtonSegment(value: 'Efectivo', label: Text('Efectivo')),
                  ButtonSegment(value: 'Transferencia', label: Text('Transferencia')),
                ],
                selected: {_medio},
                onSelectionChanged: (s) => setState(() => _medio = s.first),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  key: const Key('pagar_referencia'),
                  controller: _referencia,
                  decoration: const InputDecoration(
                    labelText: 'Referencia (si querés)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Elegido: ', style: TextStyle(color: t.textoSuave)),
                  TextSpan(
                    text: _plata(_elegido(elegido)),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ]),
                key: const Key('pagar_total'),
              ),
              FilledButton.icon(
                key: const Key('pagar_registrar'),
                onPressed: !esJefe || !puedePagar || _pagando || _elegido(elegido) == 0
                    ? null
                    : () => _registrarElPago(elegido),
                icon: const Icon(Icons.payments_outlined),
                label: Text(_pagando ? 'REGISTRANDO…' : 'REGISTRAR EL PAGO'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ],
          ),
          if (!puedePagar)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Se paga desde la PC.', style: TextStyle(color: t.textoSuave)),
            ),
          if (!esJefe)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$kSoloEnModoJefe: se ve, pero para pagar hace falta el modo jefe.',
                  style: TextStyle(color: t.atencion)),
            ),
        ],
        if (dicho != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              dicho.texto,
              key: const Key('pagar_dicho'),
              style: TextStyle(color: dicho.error ? t.mal : t.bien, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  Widget _tabla(DeudaConUnProveedor d, {required bool esJefe}) {
    final t = TemaBarra.of(context);
    final pagables = [for (final p in d.productos) if (p.sePuedePagar) p.productoId];
    final todos = pagables.isNotEmpty && pagables.every(_tildados.contains);
    final angosto = MediaQuery.sizeOf(context).width < 720;
    TextStyle enc() => TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .5, color: t.textoSuave);
    Widget fila(DeudaDeUnProducto p) {
      final tilde = Checkbox(
        key: Key('pagar_tilde_${p.productoId}'),
        value: _tildados.contains(p.productoId),
        onChanged: !esJefe || !p.sePuedePagar
            ? null
            : (v) => setState(() {
                  v == true ? _tildados.add(p.productoId) : _tildados.remove(p.productoId);
                  _dicho = null;
                }),
      );
      final lista = p.faltaLaLista ? 'falta' : (p.lista == null ? 'varía' : _plata(p.lista!));
      final sinLista = p.fiestas.where((f) => f.faltaLaLista).length;
      final Widget falta;
      if (p.falta > 0) {
        falta = Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_plata(p.falta), style: const TextStyle(fontWeight: FontWeight.w800)),
            // Lo de una fiesta sin precio de lista no entra hasta que se cargue.
            if (sinLista > 0)
              Text(
                'sin precio de lista en ${sinLista == 1 ? '1 fiesta' : '$sinLista fiestas'}',
                style: TextStyle(color: t.atencion, fontSize: 11.5),
              ),
          ],
        );
      } else if (p.faltaLaLista) {
        falta = Text('Falta el precio de lista', style: TextStyle(color: t.atencion, fontWeight: FontWeight.w700));
      } else {
        falta = Text('Pagado', style: TextStyle(color: t.bien, fontWeight: FontWeight.w800));
      }
      if (angosto) {
        // En el celular, lo de la fiesta sin precio de lista va abajo: al costado no entra.
        return ListTile(
          key: Key('pagar_fila_${p.productoId}'),
          contentPadding: EdgeInsets.zero,
          leading: tilde,
          title: Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            [
              '${_cuantas(p.usadas)} × $lista · Le debo ${_plata(p.debe)} · Ya pagado ${_plata(p.pagado)}',
              if (p.falta > 0 && sinLista > 0) 'sin precio de lista en ${sinLista == 1 ? '1 fiesta' : '$sinLista fiestas'}',
            ].join('\n'),
          ),
          trailing: p.falta > 0
              ? Text(_plata(p.falta), style: const TextStyle(fontWeight: FontWeight.w800))
              : (p.faltaLaLista
                  ? Text('Sin lista', style: TextStyle(color: t.atencion, fontWeight: FontWeight.w700))
                  : Text('Pagado', style: TextStyle(color: t.bien, fontWeight: FontWeight.w800))),
        );
      }
      return Padding(
        key: Key('pagar_fila_${p.productoId}'),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(width: 48, child: tilde),
            Expanded(flex: 4, child: Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w700))),
            Expanded(flex: 2, child: Text(_cuantas(p.usadas), textAlign: TextAlign.right)),
            Expanded(flex: 2, child: Text(lista, textAlign: TextAlign.right)),
            Expanded(flex: 3, child: Text(_plata(p.debe), textAlign: TextAlign.right)),
            Expanded(flex: 3, child: Text(_plata(p.pagado), textAlign: TextAlign.right)),
            Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: falta)),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 48,
                  child: Checkbox(
                    key: const Key('pagar_todos'),
                    value: todos,
                    onChanged: !esJefe || pagables.isEmpty
                        ? null
                        : (v) => setState(() {
                              v == true ? _tildados.addAll(pagables) : _tildados.removeAll(pagables);
                              _dicho = null;
                            }),
                  ),
                ),
                if (angosto)
                  Text('SELECCIONAR TODOS', style: enc())
                else ...[
                  Expanded(flex: 4, child: Text('SELECCIONAR TODOS · PRODUCTO', style: enc())),
                  Expanded(flex: 2, child: Text('CUÁNTAS', style: enc(), textAlign: TextAlign.right)),
                  Expanded(flex: 2, child: Text('PRECIO DE LISTA', style: enc(), textAlign: TextAlign.right)),
                  Expanded(flex: 3, child: Text('LE DEBO', style: enc(), textAlign: TextAlign.right)),
                  Expanded(flex: 3, child: Text('YA PAGADO', style: enc(), textAlign: TextAlign.right)),
                  Expanded(flex: 3, child: Text('FALTA', style: enc(), textAlign: TextAlign.right)),
                ],
              ],
            ),
            const Divider(height: 8),
            for (final p in d.productos) fila(p),
          ],
        ),
      ),
    );
  }
}

/// "N° 0003".
abstract final class ComprobanteN {
  static String de(PagoAProveedor p) => 'N° ${p.numero.toString().padLeft(4, '0')}';
}
