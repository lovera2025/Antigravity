import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Cómo se imprime el plano.
typedef ComoImprimirPlano = ({bool blancoYNegro, bool familias, bool vertical});

/// La hoja de muestra del cartel: la primera hoja del PDF de verdad, pasada a
/// imagen (PNG). Null si no se pudo armar.
typedef VistaDelPlano = Future<Uint8List?> Function({
  required bool vertical,
  required bool familias,
});

/// Pregunta cómo se imprime el plano: la hoja **horizontal o vertical**
/// (3-dic-2026, pedido del usuario; viene elegida Horizontal, la hoja de siempre), en
/// color o en blanco y negro, y si van marcadas las familias con adicional. Null
/// si se cancela. La casilla sale solo si hay alguna ([hayFamilias]) y viene
/// prendida. Lo demás no se elige: el papel sale con el estilo de la fiesta.
///
/// Con [vistaPrevia] muestra la hoja tal como va a salir (el PDF de verdad, no un
/// dibujo aparte), y la vuelve a armar al cambiar la hoja o la casilla.
///
/// Se acomoda a la pantalla: en una angosta o parada, todo apilado, con los
/// botones a todo el ancho; en una acostada y ancha, la hoja a la izquierda y lo
/// que se elige a la derecha.
Future<ComoImprimirPlano?> elegirComoImprimirPlano(
  BuildContext context, {
  required int hojas,
  bool hayFamilias = false,
  VistaDelPlano? vistaPrevia,
}) {
  return showDialog<ComoImprimirPlano>(
    context: context,
    builder: (context) => _ImprimirPlanoDialog(
      hojas: hojas,
      hayFamilias: hayFamilias,
      vistaPrevia: vistaPrevia,
    ),
  );
}

class _ImprimirPlanoDialog extends StatefulWidget {
  const _ImprimirPlanoDialog({
    required this.hojas,
    required this.hayFamilias,
    required this.vistaPrevia,
  });

  final int hojas;
  final bool hayFamilias;
  final VistaDelPlano? vistaPrevia;

  @override
  State<_ImprimirPlanoDialog> createState() => _ImprimirPlanoDialogState();
}

class _ImprimirPlanoDialogState extends State<_ImprimirPlanoDialog> {
  late bool _familias = widget.hayFamilias;
  bool _vertical = false;

  /// Las hojas de muestra ya armadas, por hoja y casilla: volver a una que ya se
  /// vio no la arma de nuevo.
  final _vistas = <(bool, bool), Future<Uint8List?>>{};

  Future<Uint8List?>? get _vista {
    final armar = widget.vistaPrevia;
    if (armar == null) return null;
    return _vistas.putIfAbsent(
      (_vertical, _familias),
      () => armar(vertical: _vertical, familias: _familias),
    );
  }

  void _listo({required bool blancoYNegro}) => Navigator.of(context).pop((
        blancoYNegro: blancoYNegro,
        familias: _familias,
        vertical: _vertical,
      ));

  @override
  Widget build(BuildContext context) {
    final pantalla = MediaQuery.sizeOf(context);
    final ladoALado = pantalla.width >= pantalla.height && pantalla.width >= 700;
    // En una pantalla baja no entra el texto: lo dicen los botones.
    final conTexto = pantalla.height > 480;
    final angosta = pantalla.width < 520;
    final theme = Theme.of(context);

    final titulo = Text('Imprimir el plano', style: theme.textTheme.titleLarge);
    final texto = Text(
      '${widget.hojas == 1 ? 'Sale una hoja A4' : 'Salen ${widget.hojas} hojas A4'} '
      'con el plano completo: el número de cada mesa, el apellido de cada '
      'familia y la regla en metros. En blanco y negro las divisiones van en '
      'gris; en color, cada una con el suyo.',
    );
    final hoja = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('La hoja', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          key: const Key('imprimir_hoja'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: false,
              icon: Icon(Icons.crop_landscape),
              label: Text('Horizontal', key: Key('imprimir_horizontal')),
            ),
            ButtonSegment(
              value: true,
              icon: Icon(Icons.crop_portrait),
              label: Text('Vertical', key: Key('imprimir_vertical')),
            ),
          ],
          selected: {_vertical},
          onSelectionChanged: (s) => setState(() => _vertical = s.first),
        ),
      ],
    );
    final casilla = widget.hayFamilias
        ? CheckboxListTile(
            key: const Key('imprimir_familias'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _familias,
            onChanged: (v) => setState(() => _familias = v ?? true),
            title: const Text('Familias con adicional'),
          )
        : null;
    final cancelar = TextButton(
      key: const Key('imprimir_cancelar'),
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('CANCELAR'),
    );
    final bn = OutlinedButton.icon(
      key: const Key('imprimir_bn'),
      onPressed: () => _listo(blancoYNegro: true),
      icon: const Icon(Icons.contrast, size: 18),
      label: const Text('BLANCO Y NEGRO'),
    );
    final color = FilledButton.icon(
      key: const Key('imprimir_color'),
      onPressed: () => _listo(blancoYNegro: false),
      icon: const Icon(Icons.palette_outlined, size: 18),
      label: const Text('EN COLOR'),
    );
    // Angosta: uno debajo del otro, a todo el ancho, el de imprimir primero.
    // Si no, en un renglón a la derecha, y bajan de renglón si no entran.
    final botones = angosta
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              color,
              const SizedBox(height: 8),
              bn,
              const SizedBox(height: 4),
              cancelar,
            ],
          )
        : Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [cancelar, bn, color],
          );

    if (ladoALado) {
      return Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 1100,
            maxHeight: (pantalla.height - 48).clamp(200.0, 760.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _VistaDeLaHoja(vista: _vista, vertical: _vertical),
                ),
                const SizedBox(width: 20),
                // Lo que se elige, con un ancho donde los botones entran en uno
                // o dos renglones y el texto no queda en una tira angosta.
                SizedBox(
                  width: (pantalla.width * 0.34).clamp(300.0, 380.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              titulo,
                              if (conTexto) ...[
                                const SizedBox(height: 10),
                                texto,
                              ],
                              const SizedBox(height: 14),
                              hoja,
                              if (casilla != null) ...[
                                const SizedBox(height: 6),
                                casilla,
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      botones,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              titulo,
              if (conTexto) ...[
                const SizedBox(height: 10),
                texto,
              ],
              const SizedBox(height: 14),
              hoja,
              const SizedBox(height: 12),
              SizedBox(
                height: (pantalla.height * 0.32).clamp(150.0, 380.0),
                child: _VistaDeLaHoja(vista: _vista, vertical: _vertical),
              ),
              if (casilla != null) ...[
                const SizedBox(height: 6),
                casilla,
              ],
              const SizedBox(height: 12),
              botones,
            ],
          ),
        ),
      ),
    );
  }
}

/// La hoja de muestra, con la forma de la hoja elegida: mientras se arma, la
/// hoja en blanco con una ruedita.
class _VistaDeLaHoja extends StatelessWidget {
  const _VistaDeLaHoja({required this.vista, required this.vertical});

  final Future<Uint8List?>? vista;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      key: const Key('imprimir_vista'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: esquema.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: AspectRatio(
          aspectRatio: vertical ? 210 / 297 : 297 / 210,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: esquema.outlineVariant),
            ),
            child: vista == null
                ? Icon(
                    vertical ? Icons.crop_portrait : Icons.crop_landscape,
                    size: 40,
                    color: esquema.outline,
                  )
                : FutureBuilder<Uint8List?>(
                    future: vista,
                    builder: (context, s) {
                      final png = s.data;
                      if (png != null) {
                        return Image.memory(
                          png,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        );
                      }
                      if (s.connectionState != ConnectionState.done) {
                        return const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        );
                      }
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'No se pudo mostrar la hoja. Se imprime igual.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: esquema.outline),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
