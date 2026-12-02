import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/entradas_retiro.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../cuentas/numeros_de_entradas.dart';
import '../cuentas/sugerencia_de_numeros.dart';
import '../datos/entradas_repositorio.dart';
import '../pdf/comprobante_entradas_pdf.dart';

/// Lo que eligió el jefe en CORREGIR NÚMEROS. **La ventana no guarda**: lo
/// devuelve, y guarda quien la abrió, con su llave.
class CorreccionPedida {
  final VentaEntradas venta;

  /// Uno por renglón de la venta. Null: volver a lo que se anotó al vender.
  final List<NumerosCorregidos>? renglones;
  final String motivo;

  const CorreccionPedida({
    required this.venta,
    required this.renglones,
    required this.motivo,
  });

  bool get esVuelta => renglones == null;
}

/// Qué números de [tramos] figuran en otra venta del [talonario], sin contar
/// la venta que se corrige. Lo arma quien abre la ventana, con lo que leyó.
typedef YaDadosAlCorregir = List<NumeroYaDado> Function(
  VentaEntradas venta,
  TalonarioDeEntradas talonario,
  List<TramoTalonario> tramos,
);

/// **CORREGIR NÚMEROS** (1-dic-2026, solo el jefe): qué números tiene de verdad
/// una venta y de qué talonario salió el papel. Con [opciones] de un caso
/// repetido, el desplegable "¿Cuál corrijo?" elige la venta.
///
/// Viene escrito con **la sugerencia** de [revision], con su porqué: el jefe
/// mira el talón, cambia lo que haga falta y confirma. **No toca la plata ni la
/// caja.** Una venta ya corregida se abre con lo que quedó (EDITAR) y ofrece
/// VOLVER A LO ANOTADO AL VENDER.
Future<CorreccionPedida?> pedirCorreccionDeNumeros(
  BuildContext context, {
  required List<VentaEntradas> opciones,
  required VentaEntradas elegida,
  required RevisionDeNumeros revision,
  required String Function(String eventoId) fiesta,
  required YaDadosAlCorregir yaDados,
  Set<String> sugeridas = const {},
}) =>
    showDialog<CorreccionPedida>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CorregirNumerosDialog(
        opciones: opciones,
        elegida: elegida,
        revision: revision,
        fiesta: fiesta,
        yaDados: yaDados,
        sugeridas: sugeridas,
      ),
    );

/// Los casilleros de un renglón.
class _Renglon {
  TalonarioDeEntradas talonario = TalonarioDeEntradas.anticipadas;
  final del = TextEditingController();
  final al = TextEditingController();
  final del2 = TextEditingController();
  bool dosTramos = false;
  SugerenciaDeNumeros? sugerencia;

  void poner(TalonarioDeEntradas t, List<TramoTalonario> tramos) {
    talonario = t;
    dosTramos = tramos.length > 1;
    del.text = tramos.isEmpty ? '' : '${tramos.first.desde}';
    al.text = dosTramos ? '${tramos.first.hasta}' : '';
    del2.text = dosTramos ? '${tramos[1].desde}' : '';
  }

  /// Como en VENDER: con un solo tramo, el "al" se calcula solo.
  List<TramoTalonario> tramos(int cantidad) {
    final d = int.tryParse(del.text.trim());
    if (d == null) return const [];
    if (!dosTramos) return [TramoTalonario(d, d + cantidad - 1)];
    final a = int.tryParse(al.text.trim());
    if (a == null) return [TramoTalonario(d, d)];
    final primero = TramoTalonario(d, a);
    final resto = cantidad - primero.cantidad;
    final d2 = int.tryParse(del2.text.trim());
    if (d2 == null || resto < 1) return [primero];
    return [primero, TramoTalonario(d2, d2 + resto - 1)];
  }

  void dispose() {
    del.dispose();
    al.dispose();
    del2.dispose();
  }
}

class _CorregirNumerosDialog extends StatefulWidget {
  final List<VentaEntradas> opciones;
  final VentaEntradas elegida;
  final RevisionDeNumeros revision;
  final String Function(String eventoId) fiesta;
  final YaDadosAlCorregir yaDados;
  final Set<String> sugeridas;

  const _CorregirNumerosDialog({
    required this.opciones,
    required this.elegida,
    required this.revision,
    required this.fiesta,
    required this.yaDados,
    required this.sugeridas,
  });

  @override
  State<_CorregirNumerosDialog> createState() => _CorregirNumerosDialogState();
}

class _CorregirNumerosDialogState extends State<_CorregirNumerosDialog> {
  late VentaEntradas _venta = widget.elegida;
  var _renglones = <_Renglon>[];
  final _motivo = TextEditingController();
  bool _motivoTocado = false;

  @override
  void initState() {
    super.initState();
    _elegir(widget.elegida);
  }

  @override
  void dispose() {
    for (final r in _renglones) {
      r.dispose();
    }
    _motivo.dispose();
    super.dispose();
  }

  /// Arma los casilleros de [venta]: con la sugerencia si hay una pista (muy
  /// probable o posible); si no, con lo que la venta tiene hoy.
  void _elegir(VentaEntradas venta) {
    for (final r in _renglones) {
      r.dispose();
    }
    _venta = venta;
    _renglones = [
      for (var i = 0; i < venta.renglones.length; i++) _armar(venta, i),
    ];
    _motivoTocado = false;
    _motivo.text = _motivoSugerido();
  }

  _Renglon _armar(VentaEntradas venta, int i) {
    final r = _Renglon();
    final s = widget.revision.sugerenciaPara(venta, i);
    r.sugerencia = s;
    final conPista = s != null &&
        (s.grado == GradoDeSugerencia.muyProbable || s.grado == GradoDeSugerencia.posible);
    if (conPista) {
      r.poner(s.talonario, s.tramos);
    } else {
      var hoy = NumerosDeEntradas.delRenglon(venta, i);
      if (hoy.isEmpty) hoy = NumerosDeEntradas.anotadosAlVender(venta, i);
      r.poner(NumerosDeEntradas.talonarioDelRenglon(venta, i), hoy);
    }
    return r;
  }

  String _nombreCorto(TalonarioDeEntradas t) =>
      t == TalonarioDeEntradas.bonificada ? 'bonificados' : 'anticipadas';

  /// El motivo que se propone: si el papel salió de otro talonario que el de
  /// su renglón, eso; si no, que el número estaba mal anotado.
  String _motivoSugerido() {
    for (var i = 0; i < _renglones.length; i++) {
      final suyo = TalonarioDeEntradas.delRenglon(_venta.renglones[i]);
      if (_renglones[i].talonario != suyo) {
        return 'El papel salió del talonario de ${_nombreCorto(_renglones[i].talonario)}';
      }
    }
    return 'Número mal anotado';
  }

  void _cambio(VoidCallback f) => setState(() {
        f();
        if (!_motivoTocado) _motivo.text = _motivoSugerido();
      });

  List<TramoTalonario> _tramos(int i) =>
      _renglones[i].tramos(_venta.renglones[i].cantidad);

  /// Qué está mal escrito en el renglón [i], o null.
  String? _error(int i) {
    final tramos = _tramos(i);
    if (tramos.isEmpty) return 'Escribí el primer número del papel.';
    return NumerosDeEntradas.error(
      tramos: tramos,
      cantidad: _venta.renglones[i].cantidad,
    );
  }

  bool get _sePuedeGuardar =>
      _motivo.text.trim().isNotEmpty &&
      [for (var i = 0; i < _renglones.length; i++) _error(i)].every((e) => e == null);

  void _guardar() {
    if (!_sePuedeGuardar) return;
    Navigator.pop(
      context,
      CorreccionPedida(
        venta: _venta,
        renglones: [
          for (var i = 0; i < _renglones.length; i++)
            NumerosCorregidos(
              talonario: _renglones[i].talonario.name,
              numeros: TramoTalonario.aTexto(_tramos(i)),
            ),
        ],
        motivo: _motivo.text.trim(),
      ),
    );
  }

  void _volver() {
    final motivo = _motivo.text.trim();
    Navigator.pop(
      context,
      CorreccionPedida(
        venta: _venta,
        renglones: null,
        motivo: motivo.isEmpty || motivo == _motivoSugerido()
            ? 'Se vuelve a lo anotado al vender'
            : motivo,
      ),
    );
  }

  /// Cuándo se vendió, cuántas y, si es de otra fiesta, de cuál.
  String _detalle(VentaEntradas v) {
    final otra = v.eventoId == widget.revision.eventoId
        ? ''
        : ' · ${widget.fiesta(v.eventoId)}';
    return '${ComprobanteEntradasPdf.cuando(v.createdAt)} · '
        '${v.cantidad == 1 ? '1 entrada' : '${v.cantidad} entradas'}$otra';
  }

  String _resumen(VentaEntradas v) => '${v.compradorNombre} · ${_detalle(v)}';

  /// Una opción de un desplegable, **en dos renglones**: en un celular, en uno
  /// solo se cortaba y no se llegaba a leer la [marca] ("← sugerida"). Arriba
  /// va lo que se elige y la marca; abajo, chico, el resto. Nada se recorta:
  /// si no entra, baja de renglón.
  Widget _opcion(String arriba, String abajo, Color gris, {String? marca}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: arriba),
                  if (marca != null)
                    TextSpan(
                      text: '  $marca',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1B7F3B),
                      ),
                    ),
                ],
              ),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(abajo, style: TextStyle(fontSize: 12, color: gris)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final gris = Theme.of(context).hintColor;
    final rojo = Theme.of(context).colorScheme.error;
    final yaCorregida = _venta.correccion != null;
    final anotado = NumerosDeEntradas.legibleDeLaVenta(_venta.conCorreccion(null));
    final enCelular = CortesPantalla.esCelular(MediaQuery.sizeOf(context).width);
    return AlertDialog(
      // En un celular, la ventana casi de borde a borde: con el margen de
      // siempre quedaban 230 px para leer.
      insetPadding: EdgeInsets.symmetric(horizontal: enCelular ? 12 : 40, vertical: 24),
      title: Text(
        yaCorregida ? 'Editar los números' : 'Corregir los números',
        key: const Key('corregir_titulo'),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.opciones.length > 1) ...[
                _rotulo('¿CUÁL CORRIJO?', gris),
                DropdownButtonFormField<String>(
                  key: const Key('corregir_cual'),
                  initialValue: _venta.id,
                  isExpanded: true,
                  itemHeight: null,
                  // Sin esto el botón mide un renglón y la opción de dos se sale.
                  isDense: false,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    for (final v in widget.opciones)
                      DropdownMenuItem(
                        value: v.id,
                        child: _opcion(
                          v.compradorNombre,
                          _detalle(v),
                          gris,
                          marca: widget.sugeridas.contains(v.id) ? '← sugerida' : null,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() {
                    _elegir(widget.opciones.firstWhere((v) => v.id == id));
                  }),
                ),
                const SizedBox(height: 12),
              ] else
                Text(
                  _resumen(_venta),
                  key: const Key('corregir_venta'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              Text(
                'Anotado al vender: ${anotado ?? 'sin números'}'
                '${yaCorregida ? ' · Ahora: ${NumerosDeEntradas.legibleDeLaVenta(_venta) ?? 'sin números'}' : ''}',
                key: const Key('corregir_anotado'),
                style: TextStyle(fontSize: 12.5, color: gris),
              ),
              for (var i = 0; i < _renglones.length; i++) ..._renglon(i, gris, rojo),
              const SizedBox(height: 14),
              _rotulo('MOTIVO (queda anotado, con quién y cuándo)', gris),
              TextField(
                key: const Key('corregir_motivo'),
                controller: _motivo,
                // En un celular el motivo sugerido no entra en un renglón.
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(isDense: true),
                onChanged: (_) => setState(() => _motivoTocado = true),
              ),
              const SizedBox(height: 8),
              Text(
                'No toca la plata ni la caja: solo qué números tiene la venta y de '
                'qué talonario salió el papel.',
                style: TextStyle(fontSize: 12, color: gris),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsOverflowButtonSpacing: 6,
      actions: [
        TextButton(
          key: const Key('corregir_cancelar'),
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
        if (yaCorregida)
          TextButton(
            key: const Key('corregir_volver'),
            onPressed: _volver,
            child: const Text('VOLVER A LO ANOTADO AL VENDER'),
          ),
        FilledButton(
          key: const Key('corregir_guardar'),
          onPressed: _sePuedeGuardar ? _guardar : null,
          child: const Text('GUARDAR LA CORRECCIÓN'),
        ),
      ],
    );
  }

  Widget _rotulo(String texto, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          texto,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
        ),
      );

  List<Widget> _renglon(int i, Color gris, Color rojo) {
    final r = _renglones[i];
    final renglon = _venta.renglones[i];
    final tramos = _tramos(i);
    final error = _error(i);
    final s = r.sugerencia;
    final fiesta = widget.fiesta(_venta.eventoId);
    // De una venta de otra fiesta solo se conoce el talonario de bonificados.
    final deAca = _venta.eventoId == widget.revision.eventoId;
    final talonarios = [
      if (deAca || r.talonario == TalonarioDeEntradas.anticipadas)
        TalonarioDeEntradas.anticipadas,
      TalonarioDeEntradas.bonificada,
    ];
    final repetidos =
        error == null ? widget.yaDados(_venta, r.talonario, tramos) : const <NumeroYaDado>[];
    final esLaSugerencia = s != null &&
        s.talonario == r.talonario &&
        TramoTalonario.aTexto(s.tramos) == TramoTalonario.aTexto(tramos);
    final ultimo = tramos.isEmpty ? null : tramos.last;
    Widget campo(String clave, TextEditingController control, String rotulo) => SizedBox(
          width: 110,
          child: TextField(
            key: Key(clave),
            controller: control,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: rotulo, isDense: true),
            onChanged: (_) => _cambio(() {}),
          ),
        );
    return [
      const Divider(height: 24),
      Text(
        '${renglon.nombre} · '
        '${renglon.cantidad == 1 ? '1 entrada' : '${renglon.cantidad} entradas'}',
        key: Key('corregir_renglon_$i'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      _rotulo('¿DE QUÉ TALONARIO SALIÓ EL PAPEL?', gris),
      DropdownButtonFormField<TalonarioDeEntradas>(
        key: Key('corregir_talonario_$i'),
        initialValue: r.talonario,
        isExpanded: true,
        itemHeight: null,
        // Sin esto el botón mide un renglón y la opción de dos se sale.
        isDense: false,
        decoration: const InputDecoration(isDense: true),
        items: [
          for (final t in talonarios)
            DropdownMenuItem(
              value: t,
              child: _opcion(
                RevisionDeNumeros.tituloDelTalonario(t),
                RevisionDeNumeros.detalleDelTalonario(t, fiesta),
                gris,
                marca: s != null &&
                        s.talonario == t &&
                        s.grado != GradoDeSugerencia.sinPista &&
                        s.grado != GradoDeSugerencia.comoEsta
                    ? '← sugerido'
                    : null,
              ),
            ),
        ],
        onChanged: (t) => _cambio(() => r.talonario = t ?? r.talonario),
      ),
      const SizedBox(height: 10),
      _rotulo('LOS NÚMEROS QUE TIENE EL PAPEL', gris),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          campo('corregir_del_$i', r.del, 'Del'),
          if (r.dosTramos) ...[
            campo('corregir_al_$i', r.al, 'Al'),
            campo('corregir_del2_$i', r.del2, 'Del'),
          ],
          Text(
            ultimo == null || ultimo.hasta < ultimo.desde || (r.dosTramos && tramos.length < 2)
                ? 'al …'
                : 'al ${ultimo.hasta}',
            key: Key('corregir_al_calculado_$i'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          TextButton(
            key: Key('corregir_dos_tramos_$i'),
            onPressed: () => _cambio(() {
              r.dosTramos = !r.dosTramos;
              r.al.clear();
              r.del2.clear();
            }),
            child: Text(r.dosTramos ? 'Un solo tramo' : 'El talonario salta: dos tramos'),
          ),
        ],
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            error,
            key: Key('corregir_error_$i'),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: rojo),
          ),
        ),
      if (repetidos.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${repetidos.map((x) => x.texto).join(' ')} Se puede guardar igual: '
            'sigue para revisar.',
            key: Key('corregir_repetido_$i'),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: rojo),
          ),
        ),
      if (s != null)
        Container(
          key: Key('corregir_sugerencia_$i'),
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: BoxDecoration(
            color: _colorDe(s.grado).withValues(alpha: 0.08),
            border: Border.all(color: _colorDe(s.grado).withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Sugerencia · ${s.grado.texto}. ',
                      style: TextStyle(fontWeight: FontWeight.w800, color: _colorDe(s.grado)),
                    ),
                    TextSpan(text: s.porque),
                  ],
                ),
                key: Key('corregir_porque_$i'),
                style: const TextStyle(fontSize: 13),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mirá el talón antes de guardar: es una sugerencia.',
                      style: TextStyle(fontSize: 12, color: gris),
                    ),
                  ),
                  if (!esLaSugerencia)
                    TextButton(
                      key: Key('corregir_usar_$i'),
                      onPressed: () => _cambio(() => r.poner(s.talonario, s.tramos)),
                      child: const Text('USAR LA SUGERENCIA'),
                    ),
                ],
              ),
            ],
          ),
        ),
    ];
  }

  static Color _colorDe(GradoDeSugerencia g) => switch (g) {
        GradoDeSugerencia.muyProbable || GradoDeSugerencia.comoEsta => const Color(0xFF1B7F3B),
        GradoDeSugerencia.posible => const Color(0xFF8A6200),
        GradoDeSugerencia.sinPista => const Color(0xFF5F6368),
      };
}
