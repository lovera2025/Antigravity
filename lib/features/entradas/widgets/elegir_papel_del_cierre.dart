import 'package:flutter/material.dart';

import '../cuentas/cierre_por_bloques.dart';

/// Qué va en el papel del cierre de entradas (6.9.10, pedido del usuario:
/// "que me dé a elegir un filtrador"): solo el resumen (una hoja) o con el
/// detalle, y todo o un solo bloque. Null si se canceló.
Future<({bool conDetalle, FiltroDelCierre filtro})?> elegirPapelDelCierre(
  BuildContext context,
) {
  return showDialog<({bool conDetalle, FiltroDelCierre filtro})>(
    context: context,
    builder: (_) => const _ElegirPapel(),
  );
}

class _ElegirPapel extends StatefulWidget {
  const _ElegirPapel();

  @override
  State<_ElegirPapel> createState() => _ElegirPapelState();
}

class _ElegirPapelState extends State<_ElegirPapel> {
  bool _conDetalle = true;
  FiltroDelCierre _filtro = FiltroDelCierre.todo;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('¿Qué va en el papel?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Solo el resumen', key: Key('papel_resumen')),
              ),
              ButtonSegment(
                value: true,
                label: Text('Con el detalle', key: Key('papel_detalle')),
              ),
            ],
            selected: {_conDetalle},
            onSelectionChanged: (s) => setState(() => _conDetalle = s.first),
          ),
          const SizedBox(height: 12),
          for (final f in FiltroDelCierre.values)
            ListTile(
              key: Key('papel_filtro_${f.name}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                _filtro == f ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: _filtro == f ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(f == FiltroDelCierre.todo ? 'Todo' : 'Solo ${f.titulo.toLowerCase()}'),
              onTap: () => setState(() => _filtro = f),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCELAR'),
        ),
        FilledButton.icon(
          key: const Key('papel_imprimir'),
          onPressed: () => Navigator.of(context).pop((conDetalle: _conDetalle, filtro: _filtro)),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('ABRIR LA HOJA'),
        ),
      ],
    );
  }
}
