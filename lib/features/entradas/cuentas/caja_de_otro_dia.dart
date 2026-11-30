import '../../../core/utils/ar_time.dart';

/// **Cuándo se cierra sola una caja de entradas que quedó abierta** (6.9.10).
///
/// Como cobros (lo eligió el usuario el 30-nov-2026): la caja de ayer no se usa
/// hoy; se cierra sola, sin contar, a las 23:59:59 de Argentina de su último día
/// con algo.
///
/// **Salvo la noche de su fiesta, que sigue hasta el mediodía siguiente**, como la
/// lista de las fiestas (`kLaFiestaSigueHasta`) y la barra: en la puerta se vende
/// de noche y la fiesta cruza la medianoche. Sin esto, a las 00:00 la caja de la
/// puerta se cerraba sola con la fiesta en marcha (lo encontró la revisión del
/// 30-nov): la venta a medio cobrar no se guardaba y la plata del cajón quedaba
/// partida en dos cajas.
class CajaDeOtroDia {
  const CajaDeOtroDia._();

  /// La noche de la fiesta: desde las 00:00 de su día hasta las 12:00 del
  /// siguiente, en hora de Argentina.
  static const _laNocheDura = Duration(hours: 36);

  /// Null: la caja sigue abierta. Si no, cuándo queda sellada.
  ///
  /// [ultima]: lo último que pasó en la caja (cuando se abrió o su última venta).
  /// [noche]: el día de su fiesta (la fecha, sin la hora), si se sabe.
  static DateTime? sello({
    required DateTime ultima,
    required DateTime ahora,
    DateTime? noche,
  }) {
    if (noche != null) {
      final inicio = DateTime.utc(noche.year, noche.month, noche.day).subtract(ArTime.offset);
      final finDelDia = inicio.add(const Duration(days: 1));
      final finDeLaNoche = inicio.add(_laNocheDura);
      if (!ultima.isBefore(inicio) && ultima.isBefore(finDeLaNoche)) {
        // Lo último fue en la noche de la fiesta: sigue hasta el mediodía.
        if (ahora.isBefore(finDeLaNoche)) return null;
        final unSegundo = const Duration(seconds: 1);
        // Si se vendió pasada la medianoche, se sella al final de la noche
        // (nunca antes de su última venta).
        return ultima.isBefore(finDelDia)
            ? finDelDia.subtract(unSegundo)
            : finDeLaNoche.subtract(unSegundo);
      }
    }
    if (!_diaAr(ultima).isBefore(_diaAr(ahora))) return null;
    return ArTime.finDeDiaArUtc(ultima);
  }

  /// El día calendario de Argentina de [momento].
  static DateTime _diaAr(DateTime momento) {
    final ar = ArTime.toAr(momento);
    return DateTime.utc(ar.year, ar.month, ar.day);
  }
}
