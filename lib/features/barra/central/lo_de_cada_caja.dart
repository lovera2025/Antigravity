import 'filas_de_la_red.dart';

/// **Cuánto tiene un equipo de cada caja** (5-dic-2026, etapa 3d): para que la central
/// diga, antes de irse, si ya tiene todo lo de cada tablet ("Todo está en este celular")
/// o cuánto le falta ("Faltan 3 ventas por pasar a este celular"). Hasta acá la central
/// mostraba lo que cada tablet tenía **sin subir a la nube**, que no dice si la central lo
/// tiene.
///
/// La tablet cuenta lo de **sus** cajas (las que se abrieron en ella, `device_id`) y se lo
/// manda en su latido (`{t:'tengo', cajas:{id:{v, o}}}`); la central cuenta lo mismo de esas
/// cajas en su base y compara. Por caja: las ventas y lo demás (anulaciones, vales, pasos del
/// cierre, retiros y cambio, la caja y si está cerrada). Lo que la central tiene de más no
/// cuenta (lo hizo otro aparato: la encargada anuló desde su iPhone).
abstract final class LoDeCadaCaja {
  /// Las tablas que se cuentan por caja, con la columna que dice de qué caja es.
  static const _porCaja = [
    'barra_anulaciones',
    'barra_vales',
    'barra_cierres',
    'barra_caja_movimientos',
  ];

  /// Las cajas que se abrieron en [equipo].
  static Set<String> cajasDe(Map<String, List<Map<String, Object?>>> filas, String equipo) => {
        for (final c in filas['barra_cajas'] ?? const <Map<String, Object?>>[])
          if (c['device_id'] == equipo && c['id'] is String) c['id'] as String,
      };

  /// Cuánto hay de cada una de [cajas] en [filas]: las ventas, y lo demás.
  static Map<String, PendientesDeLaBarra> contar(
    Map<String, List<Map<String, Object?>>> filas,
    Set<String> cajas,
  ) {
    final ventas = <String, int>{for (final c in cajas) c: 0};
    final otros = <String, int>{for (final c in cajas) c: 0};
    for (final c in filas['barra_cajas'] ?? const <Map<String, Object?>>[]) {
      final id = c['id'];
      if (id is! String || !cajas.contains(id)) continue;
      // La caja misma, y su cierre: una caja cerrada en la tablet y abierta en la central
      // es algo que falta pasar.
      otros[id] = otros[id]! + 1 + (c['cerrada_at'] != null ? 1 : 0);
    }
    for (final v in filas['barra_ventas'] ?? const <Map<String, Object?>>[]) {
      final caja = v['caja_barra_id'];
      if (caja is String && cajas.contains(caja)) ventas[caja] = ventas[caja]! + 1;
    }
    for (final tabla in _porCaja) {
      for (final f in filas[tabla] ?? const <Map<String, Object?>>[]) {
        final caja = f['caja_barra_id'];
        if (caja is String && cajas.contains(caja)) otros[caja] = otros[caja]! + 1;
      }
    }
    return {for (final c in cajas) c: PendientesDeLaBarra(ventas: ventas[c]!, otros: otros[c]!)};
  }

  /// **Lo que le falta a la central** de lo que tiene la tablet: por caja, lo que la tablet
  /// tiene de más (nunca negativo), sumado.
  static PendientesDeLaBarra faltan({
    required Map<String, PendientesDeLaBarra> enLaTablet,
    required Map<String, PendientesDeLaBarra> enLaCentral,
  }) {
    var ventas = 0, otros = 0;
    for (final e in enLaTablet.entries) {
      final aca = enLaCentral[e.key] ?? PendientesDeLaBarra.nada;
      if (e.value.ventas > aca.ventas) ventas += e.value.ventas - aca.ventas;
      if (e.value.otros > aca.otros) otros += e.value.otros - aca.otros;
    }
    return PendientesDeLaBarra(ventas: ventas, otros: otros);
  }

  /// Lo que viaja en el latido de la tablet.
  static Map<String, Object?> aMensaje(Map<String, PendientesDeLaBarra> cuenta) => {
        't': 'tengo',
        'cajas': {
          for (final e in cuenta.entries) e.key: {'v': e.value.ventas, 'o': e.value.otros},
        },
      };

  /// Lo que llegó: lo que no se entiende se deja afuera.
  static Map<String, PendientesDeLaBarra> deMensaje(Object? cajas) {
    if (cajas is! Map) return const {};
    final r = <String, PendientesDeLaBarra>{};
    for (final e in cajas.entries) {
      final id = e.key, n = e.value;
      if (id is! String || id.length != 36 || n is! Map) continue;
      final v = n['v'], o = n['o'];
      if (v is! int || o is! int || v < 0 || o < 0) continue;
      r[id] = PendientesDeLaBarra(ventas: v, otros: o);
    }
    return r;
  }
}
