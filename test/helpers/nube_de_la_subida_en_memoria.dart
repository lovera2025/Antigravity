import 'package:arguello_events/features/barra/central/subida_de_lo_de_otros.dart';

/// La nube de la barra en memoria, para la central que sube lo de todas las cajas
/// (`SubidaDeLoDeOtros`, 5-dic-2026): guarda por tabla y por id, y anota cada pedido.
class NubeDeLaSubidaEnMemoria implements NubeDeLaSubida {
  /// Lo que tiene la nube: tabla → id → fila.
  final tablas = <String, Map<String, Map<String, Object?>>>{};

  /// Cada pedido: "agregar barra_ventas 200", "poner barra_cajas 1", "leer barra_cajas".
  final pedidos = <String>[];

  /// Si es true, la nube no contesta (tira).
  bool caida = false;

  /// Cuántos pedidos más contesta antes de caerse (null: todos).
  int? contestaHasta;

  void _contestar(String pedido) {
    if (caida) throw StateError('la nube no contesta');
    final hasta = contestaHasta;
    if (hasta != null) {
      if (hasta <= 0) throw StateError('la nube se cayó a mitad');
      contestaHasta = hasta - 1;
    }
    pedidos.add(pedido);
  }

  Map<String, Map<String, Object?>> de(String tabla) => tablas[tabla] ??= {};

  /// Pone una fila en la nube sin contar el pedido (lo que ya estaba).
  void yaTiene(String tabla, Map<String, Object?> fila) => de(tabla)[fila['id'] as String] = {...fila};

  @override
  Future<void> agregarSinPisar(String tabla, List<Map<String, Object?>> filas) async {
    _contestar('agregar $tabla ${filas.length}');
    for (final f in filas) {
      de(tabla).putIfAbsent(f['id'] as String, () => {...f});
    }
  }

  @override
  Future<void> poner(String tabla, List<Map<String, Object?>> filas) async {
    _contestar('poner $tabla ${filas.length}');
    for (final f in filas) {
      de(tabla)[f['id'] as String] = {...f};
    }
  }

  @override
  Future<Map<String, Map<String, Object?>>> deLaFiesta(String tabla, String eventoId, List<String> columnas) async {
    _contestar('leer $tabla');
    return {
      for (final e in de(tabla).entries)
        if (e.value['evento_id'] == eventoId) e.key: {for (final c in columnas) c: e.value[c]},
    };
  }
}
