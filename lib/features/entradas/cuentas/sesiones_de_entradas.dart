import 'dart:math';

import '../../../core/utils/ar_time.dart';
import '../../barra/cuentas/pesos.dart';
import '../datos/caja_entradas.dart';

/// Lo que le toca a una caja al cerrar la sesión: lo que tenía que haber, y
/// la parte de lo contado y de la diferencia que se anota en ella.
class ParteDelCierre {
  final CajaEntradas caja;
  final double esperado;

  /// Null los dos si no se contó.
  final double? contado;
  final double? diferencia;

  const ParteDelCierre({
    required this.caja,
    required this.esperado,
    this.contado,
    this.diferencia,
  });
}

/// **La sesión de quien vende entradas** (1-dic-2026, pedido del usuario: "un
/// botón afuera de las fiestas que englobe todo lo vendido en esa sesión; abre
/// a la mañana, vende y cierra al mediodía, después abre a la tarde y cierra a
/// la noche, como pasa en cobros").
///
/// **La sesión son todas las cajas abiertas de esa persona en ese equipo**, de
/// cualquier fiesta. Por debajo sigue habiendo una caja por fiesta
/// (`entradas_cajas`, sin columnas ni tablas nuevas): un equipo con una
/// versión anterior las sigue leyendo, cada una coherente.
class SesionDeEntradas {
  SesionDeEntradas._();

  /// [cajas], la que se abrió primero adelante: esa es la principal (la que
  /// tiene el cambio con que se abrió la sesión).
  static List<CajaEntradas> enOrden(Iterable<CajaEntradas> cajas) => [...cajas]..sort((a, b) {
      final porHora = a.abiertaAt.compareTo(b.abiertaAt);
      return porHora != 0 ? porHora : a.id.compareTo(b.id);
    });

  /// Si alguna de las cajas [abiertas] **se abrió hoy** (el día de Argentina de
  /// [hoyAr]). Con una así, entrar a VENDER de otra fiesta abre su caja sola,
  /// con cambio 0: es la misma sesión y el cambio ya se dijo. **La caja de la
  /// noche de una fiesta de ayer** (que sigue abierta hasta el mediodía) no
  /// cuenta: a la mañana siguiente se pregunta el cambio como siempre.
  static bool hayUnaDeHoy(Iterable<CajaEntradas> abiertas, DateTime hoyAr) {
    for (final c in abiertas) {
      final abrio = DateTime.tryParse(c.abiertaAt);
      if (abrio == null) continue;
      final ar = ArTime.toAr(abrio);
      if (ar.year == hoyAr.year && ar.month == hoyAr.month && ar.day == hoyAr.day) {
        return true;
      }
    }
    return false;
  }

  /// Desde cuándo está abierta la sesión: la caja más vieja de [abiertas].
  static DateTime? desde(Iterable<CajaEntradas> abiertas) {
    final orden = enOrden(abiertas);
    return orden.isEmpty ? null : DateTime.tryParse(orden.first.abiertaAt)?.toUtc();
  }

  /// Reparte **lo contado de toda la sesión** entre sus cajas, para anotarlo en
  /// cada una. [cajas]: cada caja con lo que tenía que haber en ella
  /// (`CierreDeEntradas.efectivoEsperado`), **la principal primero**
  /// ([enOrden]).
  ///
  /// - Sin contar ([contado] null): ninguna lleva contado ni diferencia.
  /// - A cada caja, lo suyo; **lo que sobra va entero a la principal**, y **lo
  ///   que falta baja en cascada** desde la principal (ninguna queda con lo
  ///   contado en negativo).
  ///
  /// Siempre: la suma de lo contado es [contado], la suma de las diferencias es
  /// la de la sesión, y en cada caja `contado − diferencia` es lo que tenía que
  /// haber (así `CierreDeEntradas.esperadoAlCerrar` y lo anulado después del
  /// cierre siguen bien, caja por caja).
  static List<ParteDelCierre> repartir(
    List<({CajaEntradas caja, double esperado})> cajas, {
    double? contado,
  }) {
    if (contado == null) {
      return [
        for (final c in cajas) ParteDelCierre(caja: c.caja, esperado: c.esperado),
      ];
    }
    // En centavos. A cada una lo suyo (nunca en negativo).
    final suyo = [for (final c in cajas) max(0, centavos(c.esperado))];
    final total = centavos(contado);
    final suma = suyo.fold(0, (s, x) => s + x);
    if (suyo.isNotEmpty) {
      if (total >= suma) {
        suyo[0] += total - suma;
      } else {
        var falta = suma - total;
        for (var i = 0; i < suyo.length && falta > 0; i++) {
          final quita = min(falta, suyo[i]);
          suyo[i] -= quita;
          falta -= quita;
        }
      }
    }
    return [
      for (var i = 0; i < cajas.length; i++)
        ParteDelCierre(
          caja: cajas[i].caja,
          esperado: cajas[i].esperado,
          contado: deCentavos(suyo[i]),
          diferencia: deCentavos(suyo[i] - centavos(cajas[i].esperado)),
        ),
    ];
  }
}
