import '../datos/barra_repositorio.dart';
import 'cierre_de_barra.dart';
import 'dia_de_operacion.dart';

/// Dónde va lo vendido en una caja que no es de ninguna barra (una caja vieja, o que todavía
/// no llegó a este equipo), en [StockDeProducto.vendidoPorBarra].
const kSinBarra = 'Sin barra';

/// Cuánto queda de un producto en una fiesta: **el total**, lo que cargó el jefe más lo que
/// entró menos todo lo vendido en todas las barras y lo que faltó.
///
/// Desde el 5-dic-2026 (después de la Técnica) el total sale de [StockPorBarra.totales] y
/// no depende del reparto ni del repositor. [StockDeLaBarra.de] sigue armándolo solo con
/// lo vendido (sin movimientos del repositor).
class StockDeProducto {
  final String productoId;

  /// Lo que cargó el jefe. Null: no se controla.
  final int? inicial;
  final int? aviso;

  /// Lo vendido que cuenta: sin las ventas anuladas con el vale de vuelta. Con lo que va
  /// entero adentro de los combos y tragos ([vendidoAdentro]).
  final int vendido;

  /// De [vendido], lo que fue adentro de un combo o un trago (el Speed del vodka).
  final int vendidoAdentro;

  /// Lo que entró de afuera (ENTRÓ MERCADERÍA).
  final int entro;

  /// Lo que se anotó que faltó (rotas, regaladas…).
  final int falto;

  /// Lo que corrigieron los conteos del repositor (negativo: faltaban).
  final int porConteos;

  /// Lo vendido por cada barra ("Barra 1" → 92). Lo de una caja sin barra va en
  /// [kSinBarra].
  final Map<String, int> vendidoPorBarra;

  const StockDeProducto({
    required this.productoId,
    required this.inicial,
    required this.aviso,
    required this.vendido,
    this.vendidoAdentro = 0,
    this.entro = 0,
    this.falto = 0,
    this.porConteos = 0,
    this.vendidoPorBarra = const {},
  });

  /// Lo que se vendió suelto (sin lo de adentro de los combos y tragos).
  int get vendidoSolo => vendido - vendidoAdentro;

  bool get controla => inicial != null;

  /// Puede dar negativo (se vendió más de lo cargado): **el stock avisa; lo que frena la
  /// venta es lo repartido por barra** ([StockParaVender]).
  int? get queda => inicial == null ? null : inicial! + entro - vendido - falto + porConteos;

  bool get agotado => controla && queda! <= 0;

  /// Llegó al mínimo que puso el jefe, o se terminó.
  bool get enAviso => controla && (agotado || (aviso != null && queda! <= aviso!));
}

/// El stock de la barra en una fiesta: lo que cargó el jefe menos lo vendido.
///
/// **Sin internet cada equipo descuenta solo lo que vendió él**: las ventas de las otras
/// cajas llegan cuando vuelve el internet. La pantalla lo dice; esta cuenta usa las
/// ventas que tenga el equipo.
abstract final class StockDeLaBarra {
  /// Uno por producto con precio en [eventoId].
  static Map<String, StockDeProducto> de({
    required String eventoId,
    required Iterable<PrecioBarra> precios,
    required Iterable<VentaBarra> ventas,
    required Iterable<AnulacionBarra> anulaciones,
  }) {
    // Solo las anuladas con el vale de vuelta devuelven el stock ("¿Volvió el vale?").
    final anuladas = ventasAnuladasConElVale(anulaciones);
    final vendido = <String, int>{};
    for (final v in ventas) {
      if (v.eventoId != eventoId || anuladas.contains(v.id)) continue;
      for (final r in v.renglones) {
        vendido[r.productoId] = (vendido[r.productoId] ?? 0) + r.cantidad;
      }
    }
    return {
      for (final p in precios)
        if (p.eventoId == eventoId)
          p.productoId: StockDeProducto(
            productoId: p.productoId,
            inicial: p.stockInicial,
            aviso: p.avisoStock,
            vendido: vendido[p.productoId] ?? 0,
          ),
    };
  }

  /// **El stock de una noche** (25-nov-2026): lo que cargó el jefe menos lo vendido por
  /// las cajas de [dia] ([CajasPorDia.diaDeLaVenta]: cada venta con su caja, aunque sea de
  /// madrugada). Lo vendido en cajas de prueba de otro día no descuenta. Es el de LAS
  /// CAJAS y el "Quedan" de VENDER.
  static Map<String, StockDeProducto> deLaNoche({
    required String eventoId,
    required Iterable<PrecioBarra> precios,
    required Iterable<VentaBarra> ventas,
    required Iterable<AnulacionBarra> anulaciones,
    required CajasPorDia cajas,
    required DiaDeOperacion dia,
  }) =>
      de(
        eventoId: eventoId,
        precios: precios,
        ventas: cajas.ventasDelDia(ventas, dia),
        anulaciones: anulaciones,
      );

  /// Para CAJAS del jefe: solo los que se controlan, **los que están en aviso arriba**,
  /// y entre ellos los que tienen menos.
  static List<StockDeProducto> paraElJefe(Map<String, StockDeProducto> stock) =>
      stock.values.where((s) => s.controla).toList()
        ..sort((a, b) {
          if (a.enAviso != b.enAviso) return a.enAviso ? -1 : 1;
          return a.queda!.compareTo(b.queda!);
        });
}

/// Las fiestas que la cajera puede elegir: las que tienen al menos un precio activo.
Set<String> fiestasConPrecios(Iterable<PrecioBarra> precios) =>
    {for (final p in precios) if (p.activo) p.eventoId};
