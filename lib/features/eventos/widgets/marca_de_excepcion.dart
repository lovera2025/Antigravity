import 'package:flutter/material.dart';

import '../../../core/utils/ar_time.dart';
import '../../../models/excepcion_de_entrega.dart';
import '../../barra/cuentas/pesos.dart';
import '../services/entrega_por_excepcion.dart';

/// Los colores de la marca: ámbar mientras debe, verde cuando terminó de pagar.
Color colorDeExcepcion(EstadoDeExcepcion e) => e == EstadoDeExcepcion.saldada
    ? Colors.green.shade700
    : const Color(0xFFA85D00);

/// "Excepción · debe $ 33.333" o "Excepción saldada". El ícono va aparte
/// ([iconoDeExcepcion]): la letra de la app no trae el "⚠" (salía un cuadradito).
String textoDeExcepcion(ExcepcionDeLaFamilia e) {
  if (e.estado == EstadoDeExcepcion.saldada) return 'Excepción saldada';
  final debe = e.debeHoy;
  return debe == null ? 'Excepción' : 'Excepción · debe ${pesos(debe)}';
}

/// El ícono de la marca: el aviso mientras debe, el tilde cuando ya no.
IconData iconoDeExcepcion(EstadoDeExcepcion e) =>
    e == EstadoDeExcepcion.saldada ? Icons.check : Icons.warning_amber_rounded;

/// La marca de una familia a la que se le entregó algo por excepción, con el PIN
/// del jefe (2-dic-2026): **ámbar mientras debe, verde cuando termina de
/// pagar**. Va al lado del nombre en VENDER (la lista y la tarjeta) y en la
/// grilla del evento masivo. Tocándola se ve el detalle
/// ([mostrarDetalleDeExcepcion]).
///
/// Sin excepción no dibuja nada. **No guarda nada.**
class MarcaDeExcepcion extends StatelessWidget {
  const MarcaDeExcepcion({
    super.key,
    required this.excepcion,
    required this.alumno,
    this.compacta = false,
  });

  final ExcepcionDeLaFamilia excepcion;

  /// El nombre del egresado, para el título del detalle.
  final String alumno;

  /// Más chica, para la grilla.
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    if (!excepcion.hay) return const SizedBox.shrink();
    final color = colorDeExcepcion(excepcion.estado);
    return Tooltip(
      message: 'Ver el detalle de la excepción',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => mostrarDetalleDeExcepcion(context, excepcion, alumno: alumno),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compacta ? 6 : 8,
            vertical: compacta ? 1.5 : 3,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            border: Border.all(color: color.withValues(alpha: 0.55)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(iconoDeExcepcion(excepcion.estado), size: compacta ? 11 : 13, color: color),
              const SizedBox(width: 3),
              // Flexible: en un celular angosto el texto baja de renglón en vez de
              // salirse.
              Flexible(
                child: Text(
                  textoDeExcepcion(excepcion),
                  style: TextStyle(
                    fontSize: compacta ? 10.5 : 12,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "el jefe, con su PIN" / "el jefe (modo jefe)".
String quienAutorizo(String? autorizo) => switch (autorizo) {
      ExcepcionDeEntrega.kModoJefe => 'el jefe (modo jefe)',
      ExcepcionDeEntrega.kConElPin => 'el jefe, con su PIN',
      _ => 'el jefe',
    };

/// Los renglones del detalle, en orden: lo que dice la ventana. Aparte para
/// probarlo sin pantalla.
List<(String, String)> renglonesDelDetalle(ExcepcionDeLaFamilia e) {
  final u = e.ultima;
  if (u == null) return const [];
  final partes = <String>{
    for (final a in e.autorizadas)
      if (a.parte != null) a.parte!.nombre,
  };
  final saldada = e.estado == EstadoDeExcepcion.saldada;
  final s = e.saldada;
  return [
    ('Autorizó', quienAutorizo(u.autorizo)),
    ('Cuándo', ArTime.formatFechaHora(u.createdAt)),
    if ((u.hechoPor ?? '').isNotEmpty) ('Entregó', u.hechoPor!),
    if (partes.isNotEmpty) ('Qué se llevó', partes.join(' y ')),
    ('Debía al entregar', pesos(u.deuda)),
    if (!saldada && e.debeHoy != null) ('Debe hoy', pesos(e.debeHoy!)),
    if (saldada)
      (
        'Saldó',
        s == null
            ? 'ya no debe nada'
            : 'cobró ${s.hechoPor ?? '—'} el ${ArTime.formatFechaHora(s.createdAt)}',
      ),
    ('Observación', (u.observacion ?? '').isEmpty ? '—' : u.observacion!),
  ];
}

/// El detalle de la excepción de [alumno]: quién autorizó, cuándo, quién
/// entregó, cuánto debía, la observación y, si está saldada, quién cobró.
Future<void> mostrarDetalleDeExcepcion(
  BuildContext context,
  ExcepcionDeLaFamilia excepcion, {
  required String alumno,
}) =>
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final color = colorDeExcepcion(excepcion.estado);
        return AlertDialog(
          key: const Key('excepcion_detalle'),
          title: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  border: Border.all(color: color.withValues(alpha: 0.55)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(iconoDeExcepcion(excepcion.estado), size: 13, color: color),
                    const SizedBox(width: 3),
                    Text(
                      excepcion.estado == EstadoDeExcepcion.saldada
                          ? 'Excepción saldada'
                          : 'Excepción',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
                    ),
                  ],
                ),
              ),
              Text(alumno, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (k, v) in renglonesDelDetalle(excepcion))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(k, style: TextStyle(color: Colors.grey.shade700)),
                        ),
                        Expanded(
                          child: Text(
                            v,
                            key: Key('excepcion_detalle_$k'),
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: k == 'Debe hoy' ? color : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CERRAR'),
            ),
          ],
        );
      },
    );
