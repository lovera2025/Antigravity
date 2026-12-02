import 'package:flutter/material.dart';

import '../../../models/excepcion_de_entrega.dart';
import '../../barra/cuentas/pesos.dart';
import '../../eventos/services/entrega_por_excepcion.dart';

/// ENTREGAR POR EXCEPCIÓN (2-dic-2026): la ventana que pide **el PIN del jefe**
/// (el PIN maestro de este equipo, el del modo jefe: anda sin internet) y una
/// observación opcional, para entregarle lo sin cargo a [nombre], que debe
/// [debe] de su contrato.
///
/// Si este equipo ya está en modo jefe ([enModoJefe]) no pide el PIN: el jefe
/// está ahí. Con un PIN incorrecto dice "PIN incorrecto" y no avanza.
///
/// **No guarda nada**: devuelve la autorización (para esta visita) o null si se
/// volvió. La entrega la guarda VENDER por `EntregarParte`, con la autorización.
Future<AutorizacionDeExcepcion?> pedirAutorizacionDeExcepcion(
  BuildContext context, {
  required String alumnoId,
  required String nombre,
  required double debe,
  required bool enModoJefe,
  required Future<bool> Function(String pin) esElPinDelJefe,
  required DateTime Function() ahora,
}) =>
    showDialog<AutorizacionDeExcepcion>(
      context: context,
      builder: (_) => _AutorizarExcepcion(
        alumnoId: alumnoId,
        nombre: nombre,
        debe: debe,
        enModoJefe: enModoJefe,
        esElPinDelJefe: esElPinDelJefe,
        ahora: ahora,
      ),
    );

class _AutorizarExcepcion extends StatefulWidget {
  const _AutorizarExcepcion({
    required this.alumnoId,
    required this.nombre,
    required this.debe,
    required this.enModoJefe,
    required this.esElPinDelJefe,
    required this.ahora,
  });

  final String alumnoId;
  final String nombre;
  final double debe;
  final bool enModoJefe;
  final Future<bool> Function(String pin) esElPinDelJefe;
  final DateTime Function() ahora;

  @override
  State<_AutorizarExcepcion> createState() => _AutorizarExcepcionState();
}

class _AutorizarExcepcionState extends State<_AutorizarExcepcion> {
  final _pin = TextEditingController();
  final _observacion = TextEditingController();
  String? _error;
  bool _mirando = false;

  static const _ambar = Color(0xFFC77700);

  @override
  void dispose() {
    _pin.dispose();
    _observacion.dispose();
    super.dispose();
  }

  Future<void> _autorizar() async {
    if (_mirando) return;
    if (!widget.enModoJefe) {
      final pin = _pin.text.trim();
      if (pin.isEmpty) {
        setState(() => _error = 'Escribí el PIN del jefe.');
        return;
      }
      setState(() => _mirando = true);
      final bien = await widget.esElPinDelJefe(pin);
      if (!mounted) return;
      if (!bien) {
        setState(() {
          _mirando = false;
          _error = 'PIN incorrecto.';
          _pin.clear();
        });
        return;
      }
    }
    Navigator.of(context).pop(
      AutorizacionDeExcepcion(
        contratoAlumnoId: widget.alumnoId,
        deuda: widget.debe,
        autorizo: widget.enModoJefe
            ? ExcepcionDeEntrega.kModoJefe
            : ExcepcionDeEntrega.kConElPin,
        observacion: ExcepcionDeEntrega.observacionLimpia(_observacion.text),
        cuando: widget.ahora(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rojo = Colors.red.shade700;
    return AlertDialog(
      key: const Key('excepcion_ventana'),
      title: const Text('Entregar por excepción'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                decoration: BoxDecoration(
                  color: rojo.withValues(alpha: 0.07),
                  border: Border.all(color: rojo.withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${widget.nombre} debe ${pesos(widget.debe)} de su contrato.',
                  key: const Key('excepcion_debe'),
                  style: TextStyle(color: rojo, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Se le entregan igual las pulseras y las generales. Queda anotado '
                'quién lo autorizó, cuándo y cuánto debía. Cuando termine de pagar, '
                'se marca solo.',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade800),
              ),
              if (widget.enModoJefe) ...[
                const SizedBox(height: 10),
                Text(
                  'Este equipo está en modo jefe: no hace falta el PIN.',
                  key: const Key('excepcion_modo_jefe'),
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
              ] else ...[
                const SizedBox(height: 14),
                TextField(
                  key: const Key('excepcion_pin'),
                  controller: _pin,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  enabled: !_mirando,
                  decoration: InputDecoration(
                    labelText: 'PIN del jefe',
                    errorText: _error,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _autorizar(),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('excepcion_observacion'),
                controller: _observacion,
                maxLength: ExcepcionDeEntrega.kLargoDeLaObservacion,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Observación (opcional)',
                  hintText: 'Ej.: paga el lunes; el jefe lo conoce',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          key: const Key('excepcion_volver'),
          onPressed: _mirando ? null : () => Navigator.of(context).pop(),
          child: const Text('VOLVER'),
        ),
        FilledButton(
          key: const Key('excepcion_autorizar'),
          style: FilledButton.styleFrom(backgroundColor: _ambar),
          onPressed: _mirando ? null : _autorizar,
          child: const Text('AUTORIZAR'),
        ),
      ],
    );
  }
}
