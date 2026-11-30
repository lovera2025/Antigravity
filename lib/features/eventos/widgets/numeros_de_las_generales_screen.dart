import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart';
import '../../../models/evento.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/quien_opera.dart';
import '../../common/utils/solo_jefe.dart';
import '../../entradas/services/nombre_de_la_fiesta.dart';
import '../repositories/entregar_parte_de_la_app.dart';
import '../services/entregar_parte.dart';
import '../services/numeros_de_las_generales.dart';

/// **NÚMEROS DE LAS GENERALES** (6.9.9, pedido del usuario el 30-nov-2026): la
/// primera y la última entrega de generales de la fiesta, en qué número empezó
/// el talonario y **todas se recalculan solas**, en el orden en que se
/// entregaron. Una entrega se toca si el talonario saltó ahí (las que siguen
/// continúan desde ella), y con ▲▼ se pone en el orden en que se cortaron los
/// papeles (una entrega cargada tarde). Nada se guarda hasta GUARDAR.
///
/// **Solo el jefe en modo jefe**: el botón está apagado sin él, y
/// [_frenaSinModoJefe] frena otra vez antes de guardar. Lo guarda
/// `EntregarParte.corregirNumeros`, con internet.
class NumerosDeLasGeneralesScreen extends ConsumerStatefulWidget {
  final Evento evento;

  const NumerosDeLasGeneralesScreen({super.key, required this.evento});

  @override
  ConsumerState<NumerosDeLasGeneralesScreen> createState() =>
      _NumerosDeLasGeneralesScreenState();
}

class _NumerosDeLasGeneralesScreenState
    extends ConsumerState<NumerosDeLasGeneralesScreen> {
  final _inicio = TextEditingController();
  final _papel = TextEditingController();
  final _ajusteDesde = TextEditingController();
  final _ajusteHasta1 = TextEditingController();
  final _ajusteDesde2 = TextEditingController();

  List<GeneralesEntregadas>? _orden;
  Object? _errorCarga;
  Map<String, AjusteDeNumeros> _ajustes = {};
  String? _abierta;
  bool _ajusteDosTramos = false;
  String? _errorAjuste;
  bool _guardando = false;

  /// La lista de las entregas: null, se abre sola si hay que mirar; si no, lo
  /// que eligió quien mira.
  bool? _verLista;

  /// Alguna entrega se movió con las flechas.
  bool _movida = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_inicio, _papel, _ajusteDesde, _ajusteHasta1, _ajusteDesde2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final lista =
          await ref.read(entregarParteProvider).generalesEntregadas(widget.evento.id);
      if (!mounted) return;
      setState(() {
        _orden = lista;
        _errorCarga = null;
        _ajustes = {};
        _abierta = null;
        // Si la primera ya tiene números, de ahí; si no, se escribe.
        final primera = lista.isEmpty ? null : lista.first;
        _inicio.text = primera == null || primera.tramos.isEmpty
            ? ''
            : '${primera.tramos.first.desde}';
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = e);
    }
  }

  int? get _desde => int.tryParse(_inicio.text.trim());
  int? get _delPapel => int.tryParse(_papel.text.trim());

  NumerosRecalculados? _recalculo() {
    final orden = _orden;
    final desde = _desde;
    if (orden == null || orden.isEmpty || desde == null) return null;
    return NumerosDeLasGenerales.recalcular(orden, desde: desde, ajustes: _ajustes);
  }

  /// Doble llave: la pantalla ya se abre en modo jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(kSoloEnModoJefe)),
    );
    return true;
  }

  void _mover(int i, int a) {
    final orden = [...?_orden];
    if (a < 0 || a >= orden.length) return;
    final e = orden.removeAt(i);
    orden.insert(a, e);
    setState(() {
      _orden = orden;
      _movida = true;
    });
  }

  void _abrirAjuste(GeneralesEntregadas e, List<TramoTalonario> ahora) {
    if (_abierta == e.clave) {
      setState(() => _abierta = null);
      return;
    }
    final ajuste = _ajustes[e.clave];
    setState(() {
      _abierta = e.clave;
      _errorAjuste = null;
      _ajusteDosTramos = ajuste?.dosTramos ?? false;
      _ajusteDesde.text = '${ajuste?.desde ?? ahora.first.desde}';
      _ajusteHasta1.text = ajuste?.hasta1 == null ? '' : '${ajuste!.hasta1}';
      _ajusteDesde2.text = ajuste?.desde2 == null ? '' : '${ajuste!.desde2}';
    });
  }

  void _aplicarAjuste(int i, GeneralesEntregadas e) {
    final desde = int.tryParse(_ajusteDesde.text.trim());
    final h1 = int.tryParse(_ajusteHasta1.text.trim());
    final d2 = int.tryParse(_ajusteDesde2.text.trim());
    final ajuste = desde == null
        ? null
        : (_ajusteDosTramos
            ? AjusteDeNumeros(desde, hasta1: h1, desde2: d2)
            : AjusteDeNumeros(desde));
    if (ajuste == null ||
        (_ajusteDosTramos && (h1 == null || d2 == null)) ||
        ajuste.tramosPara(e.cantidad) == null) {
      setState(() => _errorAjuste = 'Revisá los números: no se entienden.');
      return;
    }
    setState(() {
      // La primera sin salto es "Empezó en el".
      if (i == 0 && !ajuste.dosTramos) {
        _inicio.text = '${ajuste.desde}';
        _ajustes = {..._ajustes}..remove(e.clave);
      } else {
        _ajustes = {..._ajustes, e.clave: ajuste};
      }
      _abierta = null;
    });
  }

  void _quitarAjuste(GeneralesEntregadas e) {
    setState(() {
      _ajustes = {..._ajustes}..remove(e.clave);
      _abierta = null;
    });
  }

  void _contarDesdeElPapel() {
    final orden = _orden;
    final papel = _delPapel;
    if (orden == null || papel == null) return;
    setState(() {
      _inicio.text = '${NumerosDeLasGenerales.desdeElPapel(orden, papel)}';
      _ajustes = {};
      _abierta = null;
    });
  }

  Future<void> _guardar() async {
    if (_frenaSinModoJefe()) return;
    final orden = _orden;
    final r = _recalculo();
    if (orden == null || r == null || r.error != null) return;
    final cambios = NumerosDeLasGenerales.cambios(orden, r.tramos);
    if (cambios.isEmpty) return;
    final n = cambios.length;
    final seguir = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Guardar los números?'),
        content: Text(
          'Cambian los números de ${n == 1 ? '1 entrega' : '$n entregas'}. Lo '
          'anotado antes queda en el historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            key: const Key('numeros_confirmar'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('GUARDAR'),
          ),
        ],
      ),
    );
    if (seguir != true || !mounted) return;
    // Otra vez, por si venció el modo jefe mientras estaba el cartel.
    if (_frenaSinModoJefe()) return;
    setState(() => _guardando = true);
    final resultado = await ref.read(entregarParteProvider).corregirNumeros(
          eventoId: widget.evento.id,
          vistas: orden,
          nuevos: r.tramos,
          quien: quienOpera(ref),
          esJefe: ref.read(esRolJefeProvider),
        );
    if (!mounted) return;
    setState(() => _guardando = false);
    final texto = switch (resultado) {
      NumerosGuardados(:final cambiadas, :final subio) =>
        'Listo: ${cambiadas == 1 ? 'quedó corregida 1 entrega' : 'quedaron corregidas $cambiadas entregas'}.'
            '${subio ? '' : ' Quedó en esta PC: sube sola cuando haya internet.'}',
      NoSeCorrigieron(:final motivo) => motivo,
    };
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(texto, key: const Key('numeros_resultado')),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
        ],
      ),
    );
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final orden = _orden;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Números de las generales'),
            Text(
              nombreDeLaFiesta(widget.evento),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: _errorCarga != null
          ? Center(child: Text('No se pudo cargar: $_errorCarga'))
          : orden == null
              ? const Center(child: CircularProgressIndicator())
              : orden.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Todavía no se entregó ninguna general en esta fiesta.',
                          key: Key('numeros_vacio'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _cuerpo(orden),
      bottomNavigationBar: orden == null || orden.isEmpty ? null : _pie(orden),
    );
  }

  Widget _pie(List<GeneralesEntregadas> orden) {
    final r = _recalculo();
    final cambios = r == null || r.error != null
        ? const <String, List<TramoTalonario>>{}
        : NumerosDeLasGenerales.cambios(orden, r.tramos);
    final esJefe = ref.watch(esRolJefeProvider);
    final puede = esJefe && !_guardando && cambios.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('VOLVER'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Tooltip(
                message: !esJefe
                    ? kSoloEnModoJefe
                    : (cambios.isEmpty
                        ? 'No cambió ningún número'
                        : 'Guardar los números nuevos'),
                child: FilledButton(
                  key: const Key('numeros_guardar'),
                  onPressed: puede ? _guardar : null,
                  child: _guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          cambios.isEmpty
                              ? 'GUARDAR'
                              : 'GUARDAR (${cambios.length})',
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo(List<GeneralesEntregadas> orden) {
    final r = _recalculo();
    final gris = TextStyle(fontSize: 12.5, color: Colors.grey.shade700);
    final total = NumerosDeLasGenerales.total(orden);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _extremo(
                'La primera',
                orden.first,
                r?.tramos.first,
                const Key('numeros_primera'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _extremo(
                'La última',
                orden.last,
                r?.tramos.last,
                const Key('numeros_ultima'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 16,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _campo('Empezó en el', _inicio, const Key('numeros_inicio')),
            _campo(
              'Próximo del papel',
              _papel,
              const Key('numeros_papel'),
              ayuda: 'Opcional',
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_desde == null)
          Text(
            'Escribí en qué número empezó la primera.',
            key: const Key('numeros_falta_inicio'),
            style: TextStyle(color: Colors.amber.shade900, fontWeight: FontWeight.w600),
          )
        else if (r != null) ...[
          Text(
            'Total: $total generales · el próximo número es el ${r.proximo}',
            key: const Key('numeros_proximo'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          if (_delPapel != null) ...[
            const SizedBox(height: 8),
            _contraElPapel(orden, r.proximo, _delPapel!),
          ],
          if (r.error != null) ...[
            const SizedBox(height: 8),
            Text(
              r.error!,
              key: const Key('numeros_error'),
              style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600),
            ),
          ],
        ],
        const SizedBox(height: 12),
        ..._lista(orden, r, gris),
      ],
    );
  }

  /// Hay que mirar entrega por entrega: no coincide con el papel, o algo está
  /// mal. Entonces la lista se abre sola.
  bool _hayQueMirar(NumerosRecalculados? r) {
    if (r == null) return false;
    if (r.error != null) return true;
    final papel = _delPapel;
    return papel != null &&
        NumerosDeLasGenerales.contraElPapel(r.proximo, papel).como !=
            ComoDaElPapel.coincide;
  }

  /// La lista de todas las entregas **no está siempre a la vista** (pedido del
  /// usuario el 30-nov: "parece una lista infinita"): se abre con VER Y
  /// ACOMODAR, o sola cuando hay que mirar ([_hayQueMirar]).
  List<Widget> _lista(
    List<GeneralesEntregadas> orden,
    NumerosRecalculados? r,
    TextStyle gris,
  ) {
    final abierta = _verLista ?? _hayQueMirar(r);
    final movidas = <String>[
      if (_ajustes.isNotEmpty)
        _ajustes.length == 1 ? '1 salto' : '${_ajustes.length} saltos',
      if (_movida) 'orden cambiado',
    ];
    return [
      Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ListTile(
          key: const Key('numeros_ver_lista'),
          dense: true,
          title: Text(
            'Las ${orden.length} entregas, de la primera a la última',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: movidas.isEmpty ? null : Text(movidas.join(' · ')),
          trailing: Text(
            abierta ? 'ESCONDER' : 'VER Y ACOMODAR',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          onTap: () => setState(() => _verLista = !abierta),
        ),
      ),
      if (abierta) ...[
        const SizedBox(height: 8),
        Text(
          'Tocá una entrega si el talonario saltó ahí: desde esa, se recalculan '
          'las que siguen. Con las flechas de la derecha la ponés en el orden '
          'en que se cortaron los papeles.',
          style: gris,
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < orden.length; i++) _fila(i, orden[i], r?.tramos[i]),
      ],
    ];
  }

  Widget _campo(
    String etiqueta,
    TextEditingController c,
    Key clave, {
    String? ayuda,
  }) =>
      SizedBox(
        width: 210,
        child: TextField(
          key: clave,
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: etiqueta,
            helperText: ayuda,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
      );

  Widget _extremo(
    String titulo,
    GeneralesEntregadas e,
    List<TramoTalonario>? ahora,
    Key clave,
  ) =>
      Container(
        key: clave,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            const SizedBox(height: 2),
            Text(
              e.familia,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              '${ArTime.formatHora(e.hora)} · ${e.cantidad} generales',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
            Text(
              ahora == null ? 'Hoy: ${_legible(e.tramos)}' : 'Del ${_legible(ahora)}',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );

  Widget _contraElPapel(List<GeneralesEntregadas> orden, int proximo, int papel) {
    final (:como, :cuantos) = NumerosDeLasGenerales.contraElPapel(proximo, papel);
    final bien = como == ComoDaElPapel.coincide;
    final color = bien ? Colors.green.shade800 : Colors.amber.shade900;
    final texto = switch (como) {
      ComoDaElPapel.coincide => 'Coincide con el papel: el próximo es el $papel.',
      ComoDaElPapel.faltan =>
        'El papel dice $papel: faltan $cuantos ${cuantos == 1 ? 'número' : 'números'}. '
            'Mirá dónde saltó el talonario o qué entrega falta cargar.',
      ComoDaElPapel.sobran =>
        'El papel dice $papel: sobran $cuantos ${cuantos == 1 ? 'número' : 'números'}. '
            'Revisá en qué número empezó.',
    };
    return Container(
      key: const Key('numeros_contra_papel'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bien ? Colors.green.shade50 : Colors.amber.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: bien ? Colors.green.shade200 : Colors.amber.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          if (!bien)
            TextButton(
              key: const Key('numeros_desde_el_papel'),
              onPressed: _contarDesdeElPapel,
              child: const Text('CONTAR DESDE EL PAPEL PARA ATRÁS'),
            ),
        ],
      ),
    );
  }

  Widget _fila(int i, GeneralesEntregadas e, List<TramoTalonario>? ahora) {
    final antes = _legible(e.tramos);
    final nuevo = ahora == null ? null : _legible(ahora);
    final cambia = nuevo != null && nuevo != antes;
    final abierta = _abierta == e.clave;
    final conAjuste = _ajustes.containsKey(e.clave);
    return Container(
      key: Key('numeros_fila_$i'),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: ahora == null ? null : () => _abrirAjuste(e, ahora),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 50,
                    child: Text(
                      ArTime.formatHora(e.hora).replaceAll(' hs', ''),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                e.familia,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (conAjuste) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.call_split, size: 15, color: Colors.blue.shade700),
                            ],
                          ],
                        ),
                        Text(
                          '${e.cantidad} · antes: $antes',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    nuevo ?? '—',
                    key: Key('numeros_ahora_$i'),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cambia ? Colors.blue.shade800 : null,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _flecha(Icons.arrow_drop_up, 'Subir', Key('numeros_subir_$i'),
                          i == 0 ? null : () => _mover(i, i - 1)),
                      _flecha(Icons.arrow_drop_down, 'Bajar', Key('numeros_bajar_$i'),
                          i == (_orden?.length ?? 0) - 1 ? null : () => _mover(i, i + 1)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (abierta) _editorDelAjuste(i, e),
        ],
      ),
    );
  }

  Widget _flecha(IconData icono, String ayuda, Key clave, VoidCallback? alTocar) =>
      SizedBox(
        width: 36,
        height: 24,
        child: IconButton(
          key: clave,
          tooltip: ayuda,
          padding: EdgeInsets.zero,
          iconSize: 22,
          onPressed: alTocar,
          icon: Icon(icono),
        ),
      );

  Widget _editorDelAjuste(int i, GeneralesEntregadas e) {
    Widget numero(TextEditingController c, String etiqueta, Key clave) => SizedBox(
          width: 100,
          child: TextField(
            key: clave,
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: etiqueta,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() => _errorAjuste = null),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(50, 0, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Esta entrega empieza en:',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              numero(_ajusteDesde, 'Del', const Key('numeros_ajuste_desde')),
              if (_ajusteDosTramos) ...[
                numero(_ajusteHasta1, 'Al', const Key('numeros_ajuste_hasta1')),
                numero(_ajusteDesde2, 'Sigue en el', const Key('numeros_ajuste_desde2')),
              ],
            ],
          ),
          TextButton(
            onPressed: () => setState(() {
              _ajusteDosTramos = !_ajusteDosTramos;
              _errorAjuste = null;
            }),
            child: Text(_ajusteDosTramos ? 'Un solo tramo' : 'El talonario salta en el medio'),
          ),
          if (_errorAjuste != null)
            Text(_errorAjuste!, style: TextStyle(color: Colors.red.shade700)),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                key: const Key('numeros_ajuste_aplicar'),
                onPressed: () => _aplicarAjuste(i, e),
                child: const Text('APLICAR'),
              ),
              if (_ajustes.containsKey(e.clave))
                OutlinedButton(
                  key: const Key('numeros_ajuste_quitar'),
                  onPressed: () => _quitarAjuste(e),
                  child: const Text('QUITAR EL SALTO'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _legible(List<TramoTalonario> tramos) =>
      tramos.isEmpty ? '—' : TramoTalonario.legible(tramos);
}
