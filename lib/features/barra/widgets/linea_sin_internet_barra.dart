import 'package:flutter/material.dart';

import '../services/barra_sin_internet.dart';

/// La línea "Lista para trabajar sin internet" de la barra, arriba de la pantalla de
/// la cajera. Lo que dice lo decide [EstadoSinInternetBarra].
class LineaSinInternetBarra extends StatelessWidget {
  final PuestaAlDiaBarra puesta;
  final DateTime Function() ahora;

  const LineaSinInternetBarra({super.key, required this.puesta, this.ahora = DateTime.now});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: puesta,
    builder: (context, _) {
      final estado = EstadoSinInternetBarra.de(puesta.datos, ahora: ahora());
      final (icono, color) = switch (estado.tipo) {
        TipoSinInternet.lista => (Icons.cloud_done_outlined, Colors.green.shade700),
        TipoSinInternet.falta => (Icons.cloud_sync_outlined, Colors.orange.shade800),
        TipoSinInternet.sinInternet => (Icons.cloud_off_outlined, Colors.blueGrey.shade700),
        TipoSinInternet.sinLista => (Icons.error_outline, Colors.red.shade700),
      };
      return Material(
        key: const Key('barra_sin_internet'),
        color: color.withValues(alpha: 0.08),
        // Tocarla dice qué tiene este equipo para trabajar sin internet (5-dic-2026).
        child: InkWell(
          onTap: () => mostrarQueTieneEsteEquipo(context, puesta.datos, ahora: ahora()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(icono, size: 18, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(estado.texto, style: TextStyle(fontSize: 13, color: color)),
                ),
                Icon(Icons.chevron_right, size: 18, color: color),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// **Qué tiene este equipo para trabajar sin internet** (5-dic-2026, etapa 3d): los precios,
/// los PIN, cuándo se puso al día y lo que espera subir. En rojo lo que falta.
Future<void> mostrarQueTieneEsteEquipo(BuildContext context, DatosSinInternetBarra d, {required DateTime ahora}) {
  final renglones = RenglonesSinInternet.de(d, ahora: ahora);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Para trabajar sin internet'),
      content: Column(
        key: const Key('barra_que_tiene'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in renglones)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    r.falta ? Icons.error_outline : Icons.check_circle_outline,
                    size: 18,
                    color: r.falta ? Colors.red.shade700 : Colors.green.shade700,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(r.texto, style: TextStyle(color: r.falta ? Colors.red.shade700 : null)),
                  ),
                ],
              ),
            ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('LISTO'))],
    ),
  );
}
