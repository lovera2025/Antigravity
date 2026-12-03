import '../../../core/utils/ar_time.dart';
import '../../barra/cuentas/pesos.dart';
import '../../eventos/services/mesas_extra_utils.dart';
import '../models/medio_pago_caja.dart';

/// Lo devuelto desde una caja (6.9.13): los renglones en negativo de
/// `pagos_contrato_alumno` que dejó SACAR Y DEVOLVER en la caja del cobro que
/// devolvieron (`SacarMesas`).
///
/// **Una devolución nunca cuenta como cobro.** Lo que hace en la caja depende
/// de cuándo se hizo:
/// - **con la caja todavía abierta** (se cobró hoy y se devuelve hoy): la plata
///   salió de ese cajón, así que resta de lo que tiene que haber. Va en el
///   bloque DEVOLUCIONES;
/// - **con la caja ya cerrada**: la caja queda como cerró —lo que tenía que
///   haber, lo contado y la diferencia—, y suma una línea: "Devuelto el 03/12:
///   $ 35.000 · Mesa adicional de LAPACHO · efectivo".
class DevolucionEnLaCaja {
  /// El renglón en negativo.
  final String renglonId;
  final String? sesionCajaId;

  /// Lo devuelto (positivo).
  final double monto;
  final String? medioPago;
  final String concepto;
  final String alumno;

  /// Cuándo se devolvió (el `created_at` del renglón).
  final DateTime creada;

  /// Cuándo se cerró su caja. Null: sigue abierta.
  final DateTime? cerradaAt;

  const DevolucionEnLaCaja({
    required this.renglonId,
    required this.sesionCajaId,
    required this.monto,
    required this.medioPago,
    required this.concepto,
    required this.alumno,
    required this.creada,
    required this.cerradaAt,
  });

  /// Se devolvió con la caja ya cerrada: no cambia nada de la caja.
  bool get despuesDelCierre {
    final c = cerradaAt;
    return c != null && creada.isAfter(c);
  }

  bool get esTransferencia => esTransferenciaCaja(medioPago);

  /// "Mesa adicional de LAPACHO", "Sillas extra de LAPACHO".
  String get queYDeQuien {
    final que = concepto.toLowerCase().contains('silla')
        ? 'Sillas extra'
        : 'Mesa adicional';
    final nombre = alumno.replaceFirst('[BAJA]', '').trim();
    final i = nombre.indexOf(',');
    final apellido = (i < 0 ? nombre : nombre.substring(0, i)).trim();
    return '$que de $apellido';
  }

  String get medioEnPalabras => esTransferencia ? 'transferencia' : 'efectivo';

  /// "Devuelto el 03/12: $ 35.000 · Mesa adicional de LAPACHO · efectivo".
  String get linea {
    final dia = ArTime.formatFechaCorta(creada);
    final ddmm = dia.length >= 5 ? dia.substring(0, 5) : dia;
    return 'Devuelto el $ddmm: ${pesos(monto)} · $queYDeQuien · '
        '$medioEnPalabras';
  }

  /// Si un renglón de los pagos es una devolución.
  static bool esDevolucion(String? concepto) =>
      MesasExtraUtils.esConceptoDevolucion(concepto);

  /// Los pedazos de un mismo SACAR Y DEVOLVER en la misma caja, juntos: dos
  /// cobros de la misma caja devueltos a la vez son una sola línea.
  static List<DevolucionEnLaCaja> juntar(Iterable<DevolucionEnLaCaja> todas) {
    final out = <DevolucionEnLaCaja>[];
    for (final d in todas) {
      final i = out.indexWhere((o) =>
          o.sesionCajaId == d.sesionCajaId &&
          o.alumno == d.alumno &&
          o.concepto.toLowerCase().contains('silla') ==
              d.concepto.toLowerCase().contains('silla') &&
          o.esTransferencia == d.esTransferencia &&
          o.creada.difference(d.creada).abs() <= const Duration(seconds: 10));
      if (i < 0) {
        out.add(d);
        continue;
      }
      final o = out[i];
      out[i] = DevolucionEnLaCaja(
        renglonId: o.renglonId,
        sesionCajaId: o.sesionCajaId,
        monto: double.parse((o.monto + d.monto).toStringAsFixed(2)),
        medioPago: o.medioPago,
        concepto: o.concepto,
        alumno: o.alumno,
        creada: o.creada.isBefore(d.creada) ? o.creada : d.creada,
        cerradaAt: o.cerradaAt,
      );
    }
    out.sort((a, b) => a.creada.compareTo(b.creada));
    return out;
  }
}
