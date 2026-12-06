import 'dart:math' as math;

import '../datos/receta_barra.dart';
import 'stock_de_la_barra.dart';

/// Con cuánto arranca un producto en la fiesta que sigue.
class QuedoDeUnProducto {
  final String productoId;

  /// Con cuánto arranca. Null: no se controla (no se controlaba, o es un combo o un trago:
  /// lo limitan sus botellas).
  final int? stock;

  /// Una botella que se sirve por cc en los tragos (el fernet, la coca de vidrio): la app
  /// no sabe exacto cuántas quedaron. Va con el cálculo "más o menos", y hay que contarlas.
  final bool aproximado;

  /// De una botella por cc: cuántas se calcula que se fueron en los tragos (redondeado
  /// hacia arriba: la abierta cuenta como usada). Null si no se sabe (falta cuántos cc trae).
  final int? usadasEnTragos;

  const QuedoDeUnProducto({
    required this.productoId,
    required this.stock,
    this.aproximado = false,
    this.usadasEnTragos,
  });
}

/// **Lo que quedó de una fiesta, para arrancar la que sigue** (6-dic-2026, el usuario: "lo
/// que queda de Técnica pasa a Rotonda y así, hasta que haya que comprar todo de nuevo").
///
/// No hace otra cuenta del stock: lo que quedó es [StockDeProducto.queda] (lo cargado + lo
/// que entró − todo lo vendido − lo que faltó, con los conteos), el mismo número que STOCK,
/// PRECIOS y GANANCIA. Encima de eso:
/// - **lo vendido de más pasa como 0** (no se arranca en negativo);
/// - lo que no se controlaba sigue sin control;
/// - **un combo o un trago no lleva stock propio**: lo limitan sus botellas y sus latas;
/// - **una botella que se sirve por cc** (que la barra no descuenta) arranca con lo que
///   quedó menos las que se calcula que se fueron en los tragos (lo vendido de cada trago ×
///   los cc de su receta ÷ lo que trae la botella, hacia arriba), marcada [aproximado]. Si
///   el repositor la contó (ANOTAR LO QUE HAY), va lo contado, sin restar nada.
abstract final class LoQueQuedo {
  /// [totales]: el total de cada producto en la fiesta que terminó (`StockPorBarra.totales`).
  /// [recetas]: las recetas de esa fiesta (las activas cuentan). [contenidos]: cuántos cc
  /// trae la botella de cada producto (`barra_costos`).
  static Map<String, QuedoDeUnProducto> de({
    required Map<String, StockDeProducto> totales,
    required Iterable<RecetaBarra> recetas,
    required Map<String, int?> contenidos,
  }) {
    final activas = [for (final r in recetas) if (r.activo) r];
    final tragos = {for (final r in activas) r.productoId};
    // Los cc que se sirvieron de cada botella: lo vendido de cada trago por su receta.
    final cc = <String, int>{};
    final porCc = <String>{};
    for (final r in activas) {
      if (r.unidad != UnidadDeReceta.cc) continue;
      porCc.add(r.ingredienteId);
      final vendidos = math.max(0, totales[r.productoId]?.vendido ?? 0);
      cc[r.ingredienteId] = (cc[r.ingredienteId] ?? 0) + vendidos * r.cantidad;
    }
    final r = <String, QuedoDeUnProducto>{};
    for (final t in totales.values) {
      final id = t.productoId;
      if (tragos.contains(id) || !t.controla) {
        r[id] = QuedoDeUnProducto(productoId: id, stock: null);
        continue;
      }
      final queda = math.max(0, t.queda!);
      if (!porCc.contains(id)) {
        r[id] = QuedoDeUnProducto(productoId: id, stock: queda);
        continue;
      }
      // Una botella de los tragos.
      if (t.porConteos != 0) {
        r[id] = QuedoDeUnProducto(productoId: id, stock: queda, aproximado: true);
        continue;
      }
      final trae = contenidos[id];
      final servidos = cc[id] ?? 0;
      final usadas = trae == null || trae <= 0 ? null : (servidos / trae).ceil();
      r[id] = QuedoDeUnProducto(
        productoId: id,
        stock: usadas == null ? queda : math.max(0, queda - usadas),
        aproximado: true,
        usadasEnTragos: usadas,
      );
    }
    return r;
  }
}
