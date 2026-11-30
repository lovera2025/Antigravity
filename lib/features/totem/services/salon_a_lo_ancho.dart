import 'dart:math' as math;

import '../../plano/modelo/armado_salon.dart';
import 'camino_a_la_mesa.dart';

/// El salón en una pantalla acostada, a todo lo ancho (pedido del usuario el
/// 27-nov-2026: "el plano debe tomar toda la tele en horizontal, en lo
/// posible"; aprobado con un dibujo el 28-nov: "grande y que muestre todo").
///
/// Cada hoja con mesas se recorta a lo dibujado: las mesas con sus sillas,
/// **todos** los sectores (el escenario, las barras, el Ingreso, los baños…) y
/// el punto de ingreso, con un [margenEnRadios] alrededor. Lo vacío del playón
/// (el hormigón sin nada de arriba) queda afuera y el salón se agranda hasta
/// donde da el alto. **No se acuesta ni se deforma, y nada cambia de lugar**:
/// solo la caja de la hoja, que es lo que se encaja en la pantalla.
///
/// El recorte nunca es más grande que la hoja. Sin mesas en una hoja, esa hoja
/// queda como estaba.
///
/// Lo usa [EscenaTotem] acostada y parada (28-nov: "horizontal y vertical deben
/// verse bien"): parada el salón ya ocupa todo el ancho, y el recorte saca la
/// franja vacía del playón y le deja ese lugar al nombre y las frases. El camino a
/// la mesa se busca sobre el salón recortado, así nunca pasa por donde no se ve.
///
/// **Acostada, el plano completo, tal como lo armó el jefe** (el usuario, 29-nov-2026,
/// mirando la Técnica: "en horizontal muestre el plano completo y vertical quede como
/// esté"): con [recortar]`(conElBorde: true)` también entra el borde del playón, y
/// solo queda afuera lo vacío más allá del borde. Sin eso las puntas del trapecio
/// salían cortadas contra el marco cuando las mesas no llegaban hasta ellas.
///
/// Sin pantalla ni base: solo cuentas, en coordenadas del plano.
class SalonALoAncho {
  const SalonALoAncho._();

  /// Lo que se deja alrededor de lo dibujado, en radios de mesa, más allá de
  /// las sillas: un pasillo por donde el camino puede dar la vuelta y lugar
  /// para el número de la mesa del borde.
  static const margenEnRadios = 0.5;

  /// [armado] con cada hoja recortada a lo dibujado. Devuelve el mismo objeto
  /// si ninguna hoja cambia. Con [conElBorde], cada hoja con borde del playón lo
  /// muestra entero; una hoja sin borde (un armado del Canva) no tiene nada que
  /// cortar y queda igual que sin él.
  static ArmadoSalon recortar(ArmadoSalon armado, {bool conElBorde = false}) {
    var cambio = false;
    final hojas = [
      for (final h in armado.hojas)
        () {
          final r = recorteDe(armado, h.id, conElBorde: conElBorde);
          if (r == null || r == h.caja) return h;
          cambio = true;
          return h.copyWith(caja: r);
        }(),
    ];
    return cambio ? armado.copyWith(hojas: hojas) : armado;
  }

  /// La caja de [hoja] recortada a lo dibujado, adentro de la caja de la hoja.
  /// Null si la hoja no existe o no tiene mesas. Con [conElBorde], entra también
  /// el borde del playón, si la hoja lo tiene.
  static RectPlano? recorteDe(
    ArmadoSalon armado,
    String hoja, {
    bool conElBorde = false,
  }) {
    final h = armado.hoja(hoja);
    if (h == null) return null;
    final mesas = armado.mesasDeHoja(hoja);
    if (mesas.isEmpty) return null;
    final r = armado.radio * CaminoALaMesa.conSillas;
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = -double.infinity, y1 = -double.infinity;
    void sumar(double a, double b, double c, double d) {
      x0 = math.min(x0, a);
      y0 = math.min(y0, b);
      x1 = math.max(x1, c);
      y1 = math.max(y1, d);
    }

    for (final m in mesas) {
      sumar(m.x - r, m.y - r, m.x + r, m.y + r);
    }
    for (final s in armado.sectoresDeHoja(hoja)) {
      sumar(s.caja.x, s.caja.y, s.caja.derecha, s.caja.abajo);
    }
    final ingreso = armado.ingreso;
    if (ingreso != null && ingreso.hoja == hoja) {
      sumar(ingreso.x, ingreso.y, ingreso.x, ingreso.y);
    }
    final borde = conElBorde ? h.contorno : null;
    if (borde != null) {
      for (final p in borde.puntos) {
        sumar(p.x, p.y, p.x, p.y);
      }
    }
    final margen = armado.radio * margenEnRadios;
    final caja = h.caja;
    final a = math.max(caja.x, x0 - margen);
    final b = math.max(caja.y, y0 - margen);
    final c = math.min(caja.derecha, x1 + margen);
    final d = math.min(caja.abajo, y1 + margen);
    if (c <= a || d <= b) return null;
    return RectPlano(a, b, c - a, d - b);
  }
}
