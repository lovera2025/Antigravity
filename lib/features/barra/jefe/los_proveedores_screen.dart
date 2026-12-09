import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/utils/solo_jefe.dart';
import '../cuentas/proveedor_del_producto.dart';
import '../datos/barra_repositorio.dart';
import '../estilos/disenio_barra.dart';
import '../providers/barra_del_jefe_provider.dart';
import '../providers/barra_providers.dart';
import 'barra_jefe_providers.dart';
import 'proveedores_providers.dart';

/// **LOS PROVEEDORES** (8-dic-2026, el usuario: "que pueda marcar qué es y qué corresponde
/// según los proveedores, porque si no tendría que estar uno por uno"): cada proveedor con
/// sus marcas, y cada producto con el suyo. Un producto toma solo su proveedor por la marca;
/// si sale mal, se elige otro con un toque, y vale para todas las fiestas.
///
/// **Solo el jefe, en modo jefe.** Ningún vale ni papel de la cajera nombra a un proveedor.
class LosProveedoresScreen extends ConsumerStatefulWidget {
  const LosProveedoresScreen({super.key});

  @override
  ConsumerState<LosProveedoresScreen> createState() => _LosProveedoresScreenState();
}

class _LosProveedoresScreenState extends ConsumerState<LosProveedoresScreen> {
  ({String texto, bool error})? _dicho;
  bool _guardando = false;

  /// La llave: los proveedores los pone el jefe, en modo jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    if (mounted) setState(() => _dicho = (texto: kSoloEnModoJefe, error: true));
    return true;
  }

  Future<void> _guardarProveedor(ProveedorBarra? viejo) async {
    if (_guardando) return;
    if (_frenaSinModoJefe()) return;
    final listo = await showDialog<ProveedorBarra>(
      context: context,
      builder: (_) => _EditarProveedor(viejo: viejo),
    );
    if (listo == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      final g = await ref.read(barraDelJefeProvider).guardarProveedor(listo, quien: quienEsElJefe(ref));
      unawaited(ref.read(subirDeLaBarraProvider)('barra_proveedores', g.id));
    } catch (_) {
      if (mounted) setState(() => _dicho = (texto: 'No se pudo guardar el proveedor.', error: true));
    }
    ref.invalidate(proveedoresDeLaBarraProvider);
    if (mounted) {
      setState(() {
        _guardando = false;
        _dicho ??= (texto: 'Guardado: ${listo.nombre}.', error: false);
      });
    }
  }

  /// [proveedorId] null: vuelve a "por la marca".
  Future<void> _elegirProveedor(ProductoBarra producto, String? proveedorId) async {
    if (_guardando) return;
    if (_frenaSinModoJefe()) return;
    setState(() => _guardando = true);
    try {
      final g = await ref.read(barraDelJefeProvider).guardarProveedorDeProducto(
            ProveedorDeProducto.para(productoId: producto.id, proveedorId: proveedorId, ahora: DateTime.now()),
            quien: quienEsElJefe(ref),
          );
      unawaited(ref.read(subirDeLaBarraProvider)('barra_proveedor_de_producto', g.id));
    } catch (_) {
      if (mounted) setState(() => _dicho = (texto: 'No se pudo guardar.', error: true));
    }
    ref.invalidate(proveedoresDeLaBarraProvider);
    if (mounted) setState(() => _guardando = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = temaDeVender(ref.watch(disenioDeLaBarraProvider), base: Theme.of(context));
    return Theme(data: tema, child: Builder(builder: _pantalla));
  }

  Widget _pantalla(BuildContext context) {
    final esJefe = ref.watch(esRolJefeProvider);
    final proveedores = ref.watch(proveedoresDeLaBarraProvider);
    final productos = ref.watch(catalogoDelJefeProvider);
    final margen = CortesPantalla.esCelular(MediaQuery.sizeOf(context).width) ? 12.0 : 24.0;
    final t = TemaBarra.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('LOS PROVEEDORES', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: switch ((proveedores.value, productos.value)) {
            (final ProveedoresDeLaBarra p?, final List<ProductoBarra> c?) => ListView(
                key: const Key('proveedores_lista'),
                padding: EdgeInsets.fromLTRB(margen, 12, margen, 24),
                children: [
                  Text(
                    'Cada proveedor con sus marcas: un producto toma solo el suyo por el nombre. Si alguno sale '
                    'mal, elegí otro: vale para todas las fiestas. Nada de esto sale en los vales ni lo ve la cajera.',
                    style: TextStyle(fontSize: 13, color: t.textoSuave, height: 1.4),
                  ),
                  if (!esJefe)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('$kSoloEnModoJefe: se ve, pero para cambiarlo hace falta el modo jefe.',
                          style: TextStyle(color: t.atencion)),
                    ),
                  const SizedBox(height: 14),
                  const Text('PROVEEDORES', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .6)),
                  const SizedBox(height: 6),
                  if (p.proveedores.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Todavía no hay ninguno.', key: Key('proveedores_ninguno')),
                    ),
                  for (final pr in p.proveedores)
                    Card(
                      key: Key('proveedor_${pr.id}'),
                      child: ListTile(
                        title: Text(
                          pr.activo ? pr.nombre : '${pr.nombre} (de baja)',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            pr.marcas.isEmpty ? 'Sin marcas' : 'Marcas: ${pr.marcas.join(', ')}',
                            if ((pr.notas ?? '').isNotEmpty) pr.notas!,
                          ].join('\n'),
                        ),
                        isThreeLine: (pr.notas ?? '').isNotEmpty,
                        trailing: TextButton(
                          key: Key('proveedor_editar_${pr.id}'),
                          onPressed: esJefe && !_guardando ? () => _guardarProveedor(pr) : null,
                          child: const Text('EDITAR'),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('proveedor_agregar'),
                      onPressed: esJefe && !_guardando ? () => _guardarProveedor(null) : null,
                      icon: const Icon(Icons.add),
                      label: const Text('AGREGAR UN PROVEEDOR'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('DE QUIÉN ES CADA PRODUCTO', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .6)),
                  const SizedBox(height: 6),
                  for (final pr in c)
                    if (pr.activo) _producto(pr, p, esJefe: esJefe),
                  if (_dicho case final d?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        d.texto,
                        key: const Key('proveedores_dicho'),
                        style: TextStyle(color: d.error ? t.mal : t.bien, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            _ when proveedores.hasError || productos.hasError =>
              const Center(child: Text('No se pudieron leer los proveedores.')),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  Widget _producto(ProductoBarra producto, ProveedoresDeLaBarra p, {required bool esJefe}) {
    final t = TemaBarra.of(context);
    final elegido = p.de(producto.id, producto.nombre);
    final porLaMarca = p.porLaMarca(producto.nombre);
    final (etiqueta, color) = switch (elegido.porQue) {
      PorQueEsDeEse.aMano => ('A MANO', t.textoSuave),
      PorQueEsDeEse.porLaMarca => ('POR LA MARCA', t.bien),
      null => ('SIN PROVEEDOR', t.atencion),
    };
    return Padding(
      key: Key('proveedor_producto_${producto.id}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 240, child: Text(producto.nombre, style: const TextStyle(fontWeight: FontWeight.w600))),
          DropdownButton<String?>(
            key: Key('proveedor_elegir_${producto.id}'),
            value: elegido.porQue == PorQueEsDeEse.aMano ? elegido.proveedor?.id : null,
            hint: Text(elegido.proveedor?.nombre ?? 'Elegir'),
            onChanged: esJefe && !_guardando ? (id) => _elegirProveedor(producto, id) : null,
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(porLaMarca == null ? 'Por la marca (ninguno)' : 'Por la marca (${porLaMarca.nombre})'),
              ),
              for (final pr in p.proveedores)
                if (pr.activo) DropdownMenuItem<String?>(value: pr.id, child: Text(pr.nombre)),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: color)),
            child: Text(etiqueta, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
          ),
        ],
      ),
    );
  }
}

/// Alta o cambio de un proveedor: el nombre, sus marcas (separadas por coma) y una nota
/// (teléfono, CUIT) que sale en el comprobante.
class _EditarProveedor extends StatefulWidget {
  final ProveedorBarra? viejo;

  const _EditarProveedor({this.viejo});

  @override
  State<_EditarProveedor> createState() => _EditarProveedorState();
}

class _EditarProveedorState extends State<_EditarProveedor> {
  late final _nombre = TextEditingController(text: widget.viejo?.nombre ?? '');
  late final _marcas = TextEditingController(text: widget.viejo?.marcas.join(', ') ?? '');
  late final _notas = TextEditingController(text: widget.viejo?.notas ?? '');
  late bool _activo = widget.viejo?.activo ?? true;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _marcas.dispose();
    _notas.dispose();
    super.dispose();
  }

  void _listo() {
    if (_nombre.text.trim().isEmpty) {
      setState(() => _error = 'Falta el nombre.');
      return;
    }
    final v = widget.viejo;
    Navigator.of(context).pop(v == null
        ? ProveedorBarra.nuevo(nombre: _nombre.text, marcas: [_marcas.text], notas: _notas.text, ahora: DateTime.now())
        : v.conCambios(nombre: _nombre.text, marcas: [_marcas.text], notas: _notas.text, activo: _activo));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.viejo == null ? 'Agregar un proveedor' : 'Editar el proveedor'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('proveedor_nombre'),
                controller: _nombre,
                decoration: InputDecoration(labelText: 'Nombre', errorText: _error),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('proveedor_marcas'),
                controller: _marcas,
                decoration: const InputDecoration(
                  labelText: 'Marcas',
                  helperText: 'Separadas por coma: coca, sprite, fanta',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('proveedor_notas'),
                controller: _notas,
                decoration: const InputDecoration(labelText: 'Nota (teléfono, CUIT), si querés'),
              ),
              if (widget.viejo != null)
                SwitchListTile(
                  key: const Key('proveedor_activo'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Activo'),
                  value: _activo,
                  onChanged: (v) => setState(() => _activo = v),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('VOLVER')),
          FilledButton(key: const Key('proveedor_guardar'), onPressed: _listo, child: const Text('GUARDAR')),
        ],
      );
}
