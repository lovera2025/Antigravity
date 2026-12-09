import 'dart:math' as math;

import '../datos/barra_repositorio.dart';
import '../datos/stock_del_dia.dart';
import 'stock_de_la_barra.dart';
import 'stock_por_barra.dart';

export '../datos/stock_del_dia.dart' show StockDelDia, diaDeLasFiestas;

// **El stock general: las fiestas del mismo día comparten el stock mientras el jefe no lo
// divida** (8-dic-2026, el usuario: "si el jefe no dividió, muestra el total en ambas
// fiestas; total va a decir cuánto gastaron y la idea es que se reste bien lo que se
// consumió"). El 12 y el 19 hay dos fiestas el mismo día.
//
// - **Compartido** (sin fila en `barra_stock_del_dia`, o `dividido` en false): cada fiesta
//   del día guarda el mismo `stock_inicial` (el total) y las dos muestran lo mismo: el total
//   menos lo vendido en las dos (`StockPorBarra.compartiendo`).
// - **Dividido**: cada fiesta tiene lo suyo (su `stock_inicial`) y lo que no se llevó
//   ninguna queda **sin repartir** ([RepartoDelDia.sinRepartir]); no se pierde: pasa a la
//   fiesta que sigue.
// - **Lo que sobra pasa a la próxima, como hoy**, y lo compartido se cuenta una sola vez.
//
// Dividir es "necesario, no obligatorio": PRECIOS lo recuerda ([AvisoDeDividir]).

/// Una fiesta, para saber cuáles son del mismo día.
typedef FiestaDelDia = ({String id, DateTime fecha, bool cancelada});

/// Las otras fiestas del mismo día que [eventoId] (con la misma cuenta del día que el
/// arranque: el año, el mes y el día de su fecha), sin las canceladas.
List<String> hermanasDelDia({
  required String eventoId,
  required DateTime fecha,
  required Iterable<FiestaDelDia> fiestas,
}) {
  final dia = diaDeLasFiestas(fecha);
  return [
    for (final f in fiestas)
      if (f.id != eventoId && !f.cancelada && diaDeLasFiestas(f.fecha) == dia) f.id,
  ];
}

/// Los productos que [propios] comparte con las fiestas del mismo día: los que llevan stock
/// acá y en alguna hermana ([deLasHermanas]), salvo los que el jefe dividió ([delDia]).
Set<String> productosCompartidos({
  required Iterable<PrecioBarra> propios,
  required Iterable<PrecioBarra> deLasHermanas,
  required Iterable<StockDelDia> delDia,
}) {
  final divididos = {for (final d in delDia) if (d.dividido) d.productoId};
  final enHermanas = {for (final p in deLasHermanas) if (p.stockInicial != null) p.productoId};
  return {
    for (final p in propios)
      if (p.stockInicial != null && enHermanas.contains(p.productoId) && !divididos.contains(p.productoId))
        p.productoId,
  };
}

/// Un producto dividido entre las fiestas de un día: lo que había, lo que lleva cada una y
/// lo que quedó sin repartir.
class RepartoDelDia {
  final String productoId;

  /// Lo que había para repartir (anotado al dividir). Si no se sabe, lo que llevan.
  final int total;
  final Map<String, int> lleva;

  const RepartoDelDia({required this.productoId, required this.total, required this.lleva});

  int get llevan => lleva.values.fold(0, (s, n) => s + n);

  /// Lo que no se llevó ninguna: queda en el depósito de la empresa y pasa a la que sigue.
  int get sinRepartir => math.max(0, total - llevan);

  /// Lo que llevan de más (entró mercadería después de dividir).
  int get deMas => math.max(0, llevan - total);
}

/// Lo que quedó sin repartir de cada producto dividido en un día: [delDia] (las filas de
/// ese día) y [precios] (los de las fiestas de ese día).
Map<String, int> sinRepartirDelDia({
  required Iterable<StockDelDia> delDia,
  required Iterable<PrecioBarra> precios,
}) {
  final r = <String, int>{};
  for (final d in delDia) {
    if (!d.dividido) continue;
    final reparto = RepartoDelDia(
      productoId: d.productoId,
      total: d.total ?? 0,
      lleva: {
        for (final p in precios)
          if (p.productoId == d.productoId && p.stockInicial != null) p.eventoId: p.stockInicial!,
      },
    );
    if (reparto.sinRepartir > 0) r[d.productoId] = reparto.sinRepartir;
  }
  return r;
}

/// **El renglón de STOCK GENERAL de un producto** en un día.
class FilaDelStockGeneral {
  final String productoId;
  final String nombre;
  final bool dividido;

  /// Compartido: el total que cargaron las fiestas. Dividido: lo que había al dividir.
  final int hay;

  /// Lo que lleva cada fiesta (su `stock_inicial`), y lo que vendió cada una.
  final Map<String, int?> lleva;
  final Map<String, int> vendido;

  /// Lo mínimo que puede llevar cada fiesta al dividir: lo que ya sacó de su depósito
  /// (vendido, repartido en sus barras, faltante).
  final Map<String, int> minimo;

  /// Lo que queda entre todas: compartido, el total menos lo de todas; dividido, lo que les
  /// queda a cada una más lo sin repartir.
  final int quedan;

  const FilaDelStockGeneral({
    required this.productoId,
    required this.nombre,
    required this.dividido,
    required this.hay,
    required this.lleva,
    required this.vendido,
    required this.minimo,
    required this.quedan,
  });

  int get llevan => lleva.values.whereType<int>().fold(0, (s, n) => s + n);
  int get sinRepartir => dividido ? math.max(0, hay - llevan) : 0;
  int get deMas => dividido ? math.max(0, llevan - hay) : 0;
}

/// **STOCK GENERAL de un día**: un renglón por producto con stock en alguna de las
/// [fiestas] del día. [stocks]: la cuenta de cada fiesta **sola**, sin compartir
/// (`StockPorBarra.deLaNoche`); [precios], los de cada una; [delDia], las filas del día.
List<FilaDelStockGeneral> stockGeneralDelDia({
  required List<String> fiestas,
  required Map<String, List<PrecioBarra>> precios,
  required Map<String, StockPorBarra> stocks,
  required Iterable<StockDelDia> delDia,
  required Map<String, String> nombres,
}) {
  final divididos = {for (final d in delDia) if (d.dividido) d.productoId: d};
  final productos = <String>{
    for (final f in fiestas)
      for (final p in precios[f] ?? const <PrecioBarra>[])
        if (p.stockInicial != null) p.productoId,
  };
  final filas = <FilaDelStockGeneral>[];
  for (final p in productos) {
    final lleva = <String, int?>{};
    final vendido = <String, int>{};
    final minimo = <String, int>{};
    var quedaDeCadaUna = 0;
    var inicialDeCadaUna = 0;
    int? primero;
    for (final f in fiestas) {
      final fila = (precios[f] ?? const <PrecioBarra>[]).where((x) => x.productoId == p).firstOrNull;
      final s = stocks[f];
      final t = s?.totales[p];
      lleva[f] = fila?.stockInicial;
      vendido[f] = t?.vendido ?? 0;
      final dep = s?.en(kDeposito, p);
      minimo[f] = dep == null ? 0 : math.max(0, dep.inicial - dep.queda);
      if (fila?.stockInicial != null && t != null && t.controla) {
        // Un solo total para todas: el más alto (como `StockPorBarra.compartiendo`).
        primero = math.max(primero ?? 0, fila!.stockInicial!);
        quedaDeCadaUna += t.queda!;
        inicialDeCadaUna += fila!.stockInicial!;
      }
    }
    final d = divididos[p];
    final int hay;
    final int quedan;
    if (d != null) {
      final llevan = lleva.values.whereType<int>().fold(0, (s, n) => s + n);
      hay = d.total ?? llevan;
      quedan = quedaDeCadaUna + math.max(0, hay - llevan);
    } else {
      // Compartido: el total una sola vez, menos lo de todas.
      hay = primero ?? 0;
      quedan = hay + (quedaDeCadaUna - inicialDeCadaUna);
    }
    filas.add(FilaDelStockGeneral(
      productoId: p,
      nombre: nombres[p] ?? 'Producto',
      dividido: d != null,
      hay: hay,
      lleva: lleva,
      vendido: vendido,
      minimo: minimo,
      quedan: quedan,
    ));
  }
  filas.sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
  return filas;
}

/// Por qué no se puede guardar lo que lleva cada fiesta de un producto dividido, o null.
String? errorAlDividir(FilaDelStockGeneral fila, Map<String, int> lleva, Map<String, String> nombresDeFiestas) {
  for (final e in lleva.entries) {
    if (e.value < 0) return 'Lo que lleva una fiesta no puede ser negativo.';
    final min = fila.minimo[e.key] ?? 0;
    if (e.value < min) {
      return '${nombresDeFiestas[e.key] ?? 'Una fiesta'} ya usó $min de ${fila.nombre}: no puede llevar menos.';
    }
  }
  return null;
}

/// **El recordatorio para dividir** (8-dic-2026: "necesario, no obligatorio … que el jefe no
/// se olvide"). Lo dice PRECIOS arriba y al guardar, y BARRA en una línea, mientras la
/// fiesta comparta algún producto con otra del mismo día.
abstract final class AvisoDeDividir {
  /// Null: no hay que recordar nada (ninguna otra fiesta ese día, o ya está todo dividido).
  static String? texto({required Set<String> compartidos, required List<String> conQuien}) {
    if (compartidos.isEmpty || conQuien.isEmpty) return null;
    final otras = _juntar(conQuien);
    return 'Ese día también está $otras. El stock está compartido entre ${conQuien.length == 1 ? 'las dos' : 'todas'}: '
        'lo que se vende en cualquiera se resta del mismo total.';
  }

  /// La pregunta al tocar GUARDAR CAMBIOS en PRECIOS.
  static String pregunta(List<String> conQuien) => '¿Dividís el stock con ${_juntar(conQuien)} antes de la fiesta?';

  /// La línea de BARRA.
  static String linea(List<String> conQuien) => 'Stock compartido con ${_juntar(conQuien)}';

  static String _juntar(List<String> nombres) => nombres.length <= 1
      ? nombres.join()
      : '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';
}

/// Lo compartido en palabras, para STOCK ("Se vendieron 120 en GREGORIA y 95 en BUENA
/// VISTA"), con lo vendido de cada fiesta.
String vendidoEnCadaUna(Map<String, int> vendido, Map<String, String> nombresDeFiestas) => [
      for (final e in vendido.entries) '${e.value} en ${nombresDeFiestas[e.key] ?? 'otra fiesta'}',
    ].join(' y ');

/// Lo que cuenta de cada producto compartido para la fiesta que sigue: una sola vez.
/// [stocks]: la cuenta compartida de cada fiesta del día (todas dan lo mismo).
Map<String, StockDeProducto> totalesDelDia(List<Map<String, StockDeProducto>> stocks) {
  final r = <String, StockDeProducto>{};
  for (final s in stocks) {
    for (final e in s.entries) {
      r.putIfAbsent(e.key, () => e.value);
    }
  }
  return r;
}
