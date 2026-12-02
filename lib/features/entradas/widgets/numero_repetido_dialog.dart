import 'package:flutter/material.dart';

import '../cuentas/numeros_de_entradas.dart';

/// La pregunta de VENDER cuando un número que se está por vender **figura en
/// otra venta** del mismo talonario (1-dic-2026, pedido del usuario: no se
/// podía vender la anticipada 13 porque una venta vieja la tenía anotada, y el
/// papel estaba en la mano).
///
/// **No frena:** el papel en la mano manda. Con VENDER IGUAL la venta se guarda
/// y los dos quedan para revisar; lo corrige el jefe. Devuelve true solo con
/// VENDER IGUAL.
Future<bool?> confirmarNumeroRepetido(
  BuildContext context,
  List<NumeroYaDado> repetidos,
) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _NumeroRepetidoDialog(repetidos: repetidos),
    );

class _NumeroRepetidoDialog extends StatelessWidget {
  final List<NumeroYaDado> repetidos;

  const _NumeroRepetidoDialog({required this.repetidos});

  static String _talonario(NumeroYaDado r) =>
      r.talonario == TalonarioDeEntradas.bonificada
          ? 'Talonario de bonificados'
          : 'Talonario de anticipadas';

  @override
  Widget build(BuildContext context) {
    final rojo = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: Text(
        repetidos.length == 1
            ? 'Ese número figura en otra venta'
            : 'Esos números figuran en otras ventas',
        key: const Key('repetido_titulo'),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < repetidos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _talonario(repetidos[i]),
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                      Text(
                        repetidos[i].texto,
                        key: Key('repetido_$i'),
                        style: TextStyle(fontWeight: FontWeight.w800, color: rojo),
                      ),
                    ],
                  ),
                ),
              const Text(
                'Mirá el papel. Si lo tenés en la mano, lo de antes quedó mal '
                'anotado: vendelo igual. Los dos quedan para revisar y lo '
                'corrige el jefe.',
                key: Key('repetido_explicacion'),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          key: const Key('repetido_cambiar'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('CAMBIAR EL NÚMERO'),
        ),
        FilledButton(
          key: const Key('repetido_vender_igual'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('TENGO EL PAPEL: VENDER IGUAL'),
        ),
      ],
    );
  }
}
