import 'dart:async';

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

  /// Si está, la nube contesta con este error (uno que no es de la red: la sesión, una
  /// regla suya).
  Object? rechaza;

  /// Cuántos pedidos más contesta antes de caerse (null: todos).
  int? contestaHasta;

  void _contestar(String pedido) {
    // Como un corte de red (6-dic-2026): la central lo distingue de un rechazo.
    if (caida) throw TimeoutException('la nube no contesta (prueba)');
    final rechazo = rechaza;
    if (rechazo != null) throw rechazo;
    final hasta = contestaHasta;
    if (hasta != null) {
      if (hasta <= 0) throw TimeoutException('la nube se cayó a mitad (prueba)');
      contestaHasta = hasta - 1;
    }
    pedidos.add(pedido);
  }

  Map<String, Map<String, Object?>> de(String tabla) => tablas[tabla] ??= {};

  /// Pone una fila en la nube sin contar el pedido (lo que ya estaba).
  void yaTiene(String tabla, Map<String, Object?> fila) => de(tabla)[fila['id'] as String] = {...fila};

  /// Cuando la nube guarda, le pone su hora a `updated_at` (como el disparador de la
  /// nube de verdad). Null: la deja como vino.
  String? horaDeLaNube;

  /// Lo que la nube hace después de guardar y antes de que se relea (otro equipo que
  /// pisa la fila): para probar que la central confirma lo que quedó, no lo que mandó.
  void Function()? despuesDeGuardar;

  Map<String, Object?> _guardada(Map<String, Object?> f) =>
      {...f, if (horaDeLaNube != null) 'updated_at': horaDeLaNube};

  @override
  Future<Set<String>> agregarSinPisar(String tabla, List<Map<String, Object?>> filas) async {
    _contestar('agregar $tabla ${filas.length}');
    final agregadas = <String>{};
    for (final f in filas) {
      final id = f['id'] as String;
      if (de(tabla).containsKey(id)) continue;
      de(tabla)[id] = _guardada(f);
      agregadas.add(id);
    }
    despuesDeGuardar?.call();
    return agregadas;
  }

  @override
  Future<void> poner(String tabla, List<Map<String, Object?>> filas) async {
    _contestar('poner $tabla ${filas.length}');
    for (final f in filas) {
      de(tabla)[f['id'] as String] = _guardada(f);
    }
    despuesDeGuardar?.call();
  }

  @override
  Future<Map<String, Map<String, Object?>>> porId(String tabla, Iterable<String> ids) async {
    _contestar('releer $tabla');
    return {
      for (final id in ids)
        if (de(tabla)[id] case final f?) id: {...f},
    };
  }

  /// Sin columnas que limpiar: la fila como viene.
  @override
  Map<String, Object?> limpia(String tabla, Map<String, Object?> fila) => {...fila};

  @override
  Future<Map<String, Map<String, Object?>>> deLaFiesta(String tabla, String eventoId, List<String> columnas) async {
    _contestar('leer $tabla');
    return {
      for (final e in de(tabla).entries)
        if (e.value['evento_id'] == eventoId) e.key: {for (final c in columnas) c: e.value[c]},
    };
  }
}
