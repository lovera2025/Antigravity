import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/utils/cortes_pantalla.dart';
import '../cuentas/cobro_barra.dart';
import '../cuentas/pesos.dart';
import '../datos/venta_barra.dart';
import 'pesos_enteros_formatter.dart';

/// **El consumo personal** que se anotó en el cobro (6-dic-2026): quién y una nota.
class ConsumoPedido {
  final String deQuien;
  final String? nota;
  const ConsumoPedido({required this.deQuien, this.nota});
}

/// Lo que ofrece el cobro de la barra para el consumo personal (6-dic-2026). Sin esto (la
/// venta de entradas) el tilde no aparece.
class OpcionDeConsumo {
  /// Los nombres que ya se anotaron como consumo en esta caja: botones para no escribir.
  final List<String> nombres;

  /// Por qué no se puede (las sillas de la noche se cobran siempre); null: se puede.
  final String? porQueNo;

  /// Lo que se lleva, para la pregunta: "1 Coca-Cola 600".
  final String resumen;

  const OpcionDeConsumo({this.nombres = const [], this.porQueNo, required this.resumen});
}

/// El cobro que abre EFECTIVO, TRANSFERENCIA o MIXTO: en el celular, una hoja desde
/// abajo; en la tablet y la PC, un diálogo al centro. Devuelve el cobro confirmado, o
/// null si volvió a la cuenta. Las cuentas las hace [CobroBarra].
Future<CobroBarra?> pedirCobro(
  BuildContext context, {
  required double total,
  required MedioBarra medio,
  required bool recargoPrendido,
  required double recargoPct,
}) async {
  final r = await pedirCobroOConsumo(
    context,
    total: total,
    medio: medio,
    recargoPrendido: recargoPrendido,
    recargoPct: recargoPct,
  );
  return r is CobroBarra ? r : null;
}

/// El cobro de la barra, con el tilde del **consumo personal** ([consumo]): devuelve un
/// [CobroBarra], un [ConsumoPedido] (después del "¿Seguro?"), o null si volvió.
Future<Object?> pedirCobroOConsumo(
  BuildContext context, {
  required double total,
  required MedioBarra medio,
  required bool recargoPrendido,
  required double recargoPct,
  OpcionDeConsumo? consumo,
}) {
  final hoja = CobrarHoja(
    total: total,
    medio: medio,
    recargoPrendido: recargoPrendido,
    recargoPct: recargoPct,
    consumo: consumo,
  );
  if (CortesPantalla.esCelular(MediaQuery.sizeOf(context).width)) {
    return showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => hoja,
    );
  }
  return showDialog<Object>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: hoja),
    ),
  );
}

class CobrarHoja extends StatefulWidget {
  final double total;
  final MedioBarra medio;
  final bool recargoPrendido;
  final double recargoPct;

  /// El tilde del consumo personal (6-dic-2026); null: no se ofrece.
  final OpcionDeConsumo? consumo;

  const CobrarHoja({
    super.key,
    required this.total,
    required this.medio,
    required this.recargoPrendido,
    required this.recargoPct,
    this.consumo,
  });

  @override
  State<CobrarHoja> createState() => _CobrarHojaState();
}

class _CobrarHojaState extends State<CobrarHoja> {
  late CobroBarra _cobro = CobroBarra.de(
    widget.total,
    medio: widget.medio,
    recargo: widget.recargoPrendido,
    recargoPct: widget.recargoPct,
  );
  final _recibe = TextEditingController();
  final _efectivo = TextEditingController();
  final _transfiere = TextEditingController();
  late final _pct = TextEditingController(text: _numero(widget.recargoPct));
  final _recargoPesos = TextEditingController();

  /// En el mixto, si ya se escribió alguna de las dos partes.
  bool _mixtoEscrito = false;

  /// **El consumo personal** (6-dic-2026): tildado, no se cobra. Viene siempre destildado.
  bool _esConsumo = false;

  /// Quién consume: uno de los botones, o lo escrito en [_otro].
  String? _quien;
  bool _escribeOtro = false;
  final _otro = TextEditingController();
  final _nota = TextEditingController();

  String get _quienConsume => (_escribeOtro ? _otro.text : (_quien ?? '')).trim();

  @override
  void dispose() {
    for (final c in [_recibe, _efectivo, _transfiere, _pct, _recargoPesos, _otro, _nota]) {
      c.dispose();
    }
    super.dispose();
  }

  /// "¿Seguro que es consumo personal?" (pedido del jefe, 4-dic): sin el SÍ no se anota
  /// nada; con VOLVER el cobro sigue abierto para cobrarlo normal.
  Future<void> _anotarConsumo() async {
    final quien = _quienConsume;
    if (quien.isEmpty) return;
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('consumo_seguro'),
        title: const Text('¿Seguro que es consumo personal?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${quien.toUpperCase()} · ${widget.consumo?.resumen ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            const Text('No se cobra', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('consumo_volver'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('VOLVER'),
          ),
          FilledButton(
            key: const Key('consumo_si'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('SÍ, ANOTAR'),
          ),
        ],
      ),
    );
    if (si != true || !mounted) return;
    final nota = _nota.text.trim();
    Navigator.pop(context, ConsumoPedido(deQuien: quien, nota: nota.isEmpty ? null : nota));
  }

  Widget _elConsumo(ThemeData tema) {
    final op = widget.consumo!;
    final grande = tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Quién consume?', style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final n in op.nombres)
              ChoiceChip(
                key: Key('consumo_quien_$n'),
                label: Text(n.toUpperCase()),
                selected: !_escribeOtro && _quien == n,
                onSelected: (_) => setState(() {
                  _quien = n;
                  _escribeOtro = false;
                }),
              ),
            ChoiceChip(
              key: const Key('consumo_otro'),
              label: const Text('+ OTRO'),
              selected: _escribeOtro || op.nombres.isEmpty,
              onSelected: (_) => setState(() => _escribeOtro = true),
            ),
          ],
        ),
        if (_escribeOtro || op.nombres.isEmpty) ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('consumo_nombre'),
            controller: _otro,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre', border: OutlineInputBorder(), isDense: true),
            onChanged: (_) => setState(() => _escribeOtro = true),
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          key: const Key('consumo_nota'),
          controller: _nota,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nota (si querés)',
            border: OutlineInputBorder(),
            isDense: true,
            counterText: '',
          ),
        ),
        const Divider(height: 28),
        Row(
          children: [
            const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))),
            Text('No se cobra', key: const Key('consumo_no_se_cobra'), style: grande),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            TextButton(
              key: const Key('cobro_volver'),
              onPressed: () => Navigator.pop(context),
              child: const Text('VOLVER'),
            ),
            const SizedBox(width: 8),
            // Ocupa lo que queda: en un celular angosto el rótulo no empuja a VOLVER afuera.
            Expanded(
              child: FilledButton(
                key: const Key('cobro_anotar_consumo'),
                onPressed: _quienConsume.isEmpty ? null : _anotarConsumo,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'ANOTAR CONSUMO',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// El tilde: siempre destildado; con algo que no puede ser consumo (las sillas),
  /// apagado y con el porqué.
  Widget _tilde(ThemeData tema) {
    final op = widget.consumo!;
    final apagado = op.porQueNo != null;
    return CheckboxListTile(
      key: const Key('cobro_consumo_tilde'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: _esConsumo,
      onChanged: apagado ? null : (v) => setState(() => _esConsumo = v ?? false),
      title: const Text('Es consumo personal', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: apagado ? Text(op.porQueNo!) : null,
    );
  }

  static String _numero(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');

  void _poner(TextEditingController c, String texto) =>
      c.value = TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));

  /// Después de cambiar el recargo, en el mixto la transferencia se vuelve a mostrar con
  /// el recargo nuevo; lo que se pagó en efectivo no se toca.
  void _rehacerMixto() {
    if (_cobro.medio == MedioBarra.mixto && _mixtoEscrito) {
      _poner(_transfiere, PesosEnterosFormatter.escribir(_cobro.transfiere));
    }
  }

  void _cambiarRecargo(CobroBarra nuevo) => setState(() {
        _cobro = nuevo;
        _rehacerMixto();
      });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = _cobro;
    final titulo = switch (c.medio) {
      MedioBarra.efectivo => 'Pagar en efectivo',
      MedioBarra.transferencia => 'Pagar por transferencia',
      _ => 'Pagar mixto',
    };
    final hayTransferencia = c.medio != MedioBarra.efectivo;
    final hayEfectivo = c.medio != MedioBarra.transferencia;
    final grande = tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold);

    if (widget.consumo != null && _esConsumo) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Consumo personal', style: tema.textTheme.titleLarge),
            _tilde(tema),
            _elConsumo(tema),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo, style: tema.textTheme.titleLarge)),
              Text('Total ${pesos(c.total)}', key: const Key('cobro_total')),
            ],
          ),
          if (widget.consumo != null) _tilde(tema),
          const SizedBox(height: 12),
          if (c.medio == MedioBarra.mixto) ...[
            _Plata(
              key: const Key('cobro_mixto_efectivo'),
              etiqueta: 'En efectivo',
              controller: _efectivo,
              onChanged: (v) => setState(() {
                _mixtoEscrito = true;
                _cobro = c.conEfectivoDelMixto((v ?? 0).toDouble());
                _poner(_transfiere, v == null ? '' : PesosEnterosFormatter.escribir(_cobro.transfiere));
              }),
            ),
            const SizedBox(height: 10),
            _Plata(
              key: const Key('cobro_mixto_transferencia'),
              etiqueta: 'Por transferencia',
              ayuda: c.recargo > 0 ? '${pesos(c.transferencia)} + recargo ${pesos(c.recargo)}' : null,
              controller: _transfiere,
              onChanged: (v) => setState(() {
                _mixtoEscrito = true;
                _cobro = c.conTransfiereDelMixto((v ?? 0).toDouble());
                _poner(_efectivo, v == null ? '' : PesosEnterosFormatter.escribir(_cobro.efectivo));
              }),
            ),
            const SizedBox(height: 10),
          ],
          if (hayTransferencia) ...[
            _Recargo(
              cobro: c,
              pct: _pct,
              pesosCtrl: _recargoPesos,
              alCambiar: _cambiarRecargo,
            ),
            const SizedBox(height: 10),
          ],
          if (c.medio == MedioBarra.transferencia)
            Row(
              children: [
                const Expanded(child: Text('Transfiere')),
                Text(pesos(c.transfiere), key: const Key('cobro_transfiere'), style: grande),
              ],
            ),
          if (hayEfectivo) ...[
            _Plata(
              key: const Key('cobro_recibe'),
              etiqueta: 'Recibe',
              ayuda: 'Vacío: paga justo',
              controller: _recibe,
              onChanged: (v) => setState(() => _cobro = c.conRecibe(v?.toDouble())),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Vuelto')),
                Text(
                  c.vuelto == null ? '—' : pesos(c.vuelto!),
                  key: const Key('cobro_vuelto'),
                  style: grande,
                ),
              ],
            ),
          ],
          const Divider(height: 28),
          Row(
            children: [
              const Expanded(child: Text('A cobrar', style: TextStyle(fontWeight: FontWeight.bold))),
              Text(pesos(c.aCobrar), key: const Key('cobro_a_cobrar'), style: grande),
            ],
          ),
          if (c.falta != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                c.falta!,
                key: const Key('cobro_falta'),
                style: TextStyle(color: tema.colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                key: const Key('cobro_volver'),
                onPressed: () => Navigator.pop(context),
                child: const Text('VOLVER'),
              ),
              const Spacer(),
              FilledButton(
                key: const Key('cobro_confirmar'),
                onPressed: c.puedeConfirmar ? () => Navigator.pop(context, c) : null,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text('CONFIRMAR', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Una casilla de plata: el "$" puesto y los puntos al escribir, en pesos enteros.
///
/// **Al entrar, queda todo marcado**: lo que se escribe reemplaza lo que había. En el
/// mixto la otra casilla se completa sola, y si la cajera la tocaba para corregirla, lo
/// que escribía se pegaba al número que había (con $ 5.400, escribir 5000 dejó
/// $ 55.400.000; lo encontró el recorrido con el mouse del 7-nov).
class _Plata extends StatefulWidget {
  final String etiqueta;
  final String? ayuda;
  final TextEditingController controller;
  final ValueChanged<int?> onChanged;

  const _Plata({
    super.key,
    required this.etiqueta,
    this.ayuda,
    required this.controller,
    required this.onChanged,
  });

  @override
  State<_Plata> createState() => _PlataState();
}

class _PlataState extends State<_Plata> {
  final _foco = FocusNode();

  @override
  void initState() {
    super.initState();
    _foco.addListener(_alEntrar);
  }

  @override
  void dispose() {
    _foco
      ..removeListener(_alEntrar)
      ..dispose();
    super.dispose();
  }

  /// Después del cuadro: el toque pone el cursor donde cayó, y esto lo pisa.
  void _alEntrar() {
    if (!_foco.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_foco.hasFocus) return;
      final c = widget.controller;
      c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    });
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        focusNode: _foco,
        keyboardType: TextInputType.number,
        inputFormatters: const [PesosEnterosFormatter()],
        textAlign: TextAlign.right,
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(
          labelText: widget.etiqueta,
          helperText: widget.ayuda,
          prefixText: r'$ ',
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (t) => widget.onChanged(PesosEnterosFormatter.leer(t)),
      );
}

/// El check del recargo por transferencia, por % o en $.
class _Recargo extends StatelessWidget {
  final CobroBarra cobro;
  final TextEditingController pct;
  final TextEditingController pesosCtrl;
  final ValueChanged<CobroBarra> alCambiar;

  const _Recargo({
    required this.cobro,
    required this.pct,
    required this.pesosCtrl,
    required this.alCambiar,
  });

  @override
  Widget build(BuildContext context) {
    final c = cobro;
    final porPct = c.modoRecargo == ModoRecargo.porcentaje;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            key: const Key('cobro_recargo'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: c.recargoPrendido,
            title: const Text('Recargo por transferencia'),
            onChanged: (v) => alCambiar(c.conRecargo(v ?? false)),
          ),
          if (c.recargoPrendido)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<ModoRecargo>(
                    key: const Key('cobro_recargo_modo'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: ModoRecargo.porcentaje, label: Text('%')),
                      ButtonSegment(value: ModoRecargo.pesos, label: Text(r'$')),
                    ],
                    selected: {c.modoRecargo},
                    onSelectionChanged: (s) => alCambiar(c.conModoRecargo(s.first)),
                  ),
                  SizedBox(
                    width: porPct ? 90 : 140,
                    child: porPct
                        ? TextField(
                            key: const Key('cobro_recargo_pct'),
                            controller: pct,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                            textAlign: TextAlign.right,
                            decoration: const InputDecoration(suffixText: '%', isDense: true),
                            onChanged: (t) => alCambiar(
                              c.conRecargoPct(double.tryParse(t.replaceAll(',', '.')) ?? 0),
                            ),
                          )
                        : TextField(
                            key: const Key('cobro_recargo_pesos'),
                            controller: pesosCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: const [PesosEnterosFormatter()],
                            textAlign: TextAlign.right,
                            decoration: const InputDecoration(prefixText: r'$ ', isDense: true),
                            onChanged: (t) => alCambiar(
                              c.conRecargoPesos((PesosEnterosFormatter.leer(t) ?? 0).toDouble()),
                            ),
                          ),
                  ),
                  if (c.transferencia > 0)
                    Text(
                      porPct
                          ? '${pesos(c.transferencia)} + ${_numero(c.recargoPct)} % = ${pesos(c.transfiere)}'
                          : '${pesos(c.transferencia)} + ${pesos(c.recargo)} = ${pesos(c.transfiere)}',
                      key: const Key('cobro_recargo_cuenta'),
                      style: const TextStyle(fontSize: 13),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _numero(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');
}
