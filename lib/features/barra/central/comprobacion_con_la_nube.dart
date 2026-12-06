import 'package:flutter/foundation.dart';

import 'subida_de_lo_de_otros.dart';

/// **La comprobación final con la nube** (6-dic-2026, "que suba y confirme que realmente
/// subió lo pendiente"): la red de seguridad.
///
/// Cuando la cola de la barra de este equipo queda vacía después de subir, se lee una vez
/// de la nube lo de **sus** cajas (las que se abrieron en este equipo en los últimos días):
/// las cajas, las ventas, las anulaciones, los vales, los pasos del cierre y los retiros.
/// Lo que la nube no tiene **vuelve a la cola y sube**. Así, si algo salió de la cola sin
/// llegar (por un error que todavía no se conoce), no se pierde: se ve y se sube.
///
/// - De lo que solo se agrega se mira que esté (una venta nunca cambia).
/// - Una caja vuelve a subir solo si la nube no la tiene, o la tiene abierta y acá está
///   cerrada ([cajaParaSubir]): un cambio que hizo otro (el jefe corrigió el cambio) no se
///   pisa.
/// - En reposo no se hace: solo después de subir algo.
class ComprobacionConLaNube {
  ComprobacionConLaNube({required this.aca, required this.nube, DateTime Function()? ahora})
      : _ahora = ahora ?? DateTime.now;

  final LoDeMisCajas aca;
  final NubeParaComprobar nube;
  final DateTime Function() _ahora;

  /// Cuánto para atrás se miran las cajas de este equipo.
  static const cuantoAtras = Duration(days: 3);

  /// Las tablas que se miran por caja (además de las cajas).
  static const tablasPorCaja = [
    'barra_ventas',
    'barra_anulaciones',
    'barra_vales',
    'barra_cierres',
    'barra_caja_movimientos',
  ];

  /// Compara y vuelve a encolar lo que falta. Tira si no se puede leer la base o la nube
  /// (entonces no se comprobó: no se dice "comprobado").
  Future<ResultadoDeLaComprobacion> comprobar() async {
    final lo = await aca.loDeMisCajas(desde: _ahora().subtract(cuantoAtras));
    final cajas = [
      for (final c in lo['barra_cajas'] ?? const <Map<String, Object?>>[])
        if (c['id'] is String) c,
    ];
    if (cajas.isEmpty) return ResultadoDeLaComprobacion(a: _ahora(), volvieronASubir: 0);
    final ids = {for (final c in cajas) c['id'] as String};
    var n = 0;
    final enLaNube = await nube.cajas(ids);
    for (final c in cajas) {
      if (cajaParaSubir(aca: c, enLaNube: enLaNube[c['id']]) != QueHacerConLaFila.subir) continue;
      if (await aca.volverASubir('barra_cajas', c)) n++;
    }
    for (final tabla in tablasPorCaja) {
      final filas = lo[tabla] ?? const <Map<String, Object?>>[];
      if (filas.isEmpty) continue;
      final estan = await nube.idsDeLasCajas(tabla, ids);
      for (final f in filas) {
        final id = f['id'];
        if (id is! String || estan.contains(id)) continue;
        if (await aca.volverASubir(tabla, f)) n++;
      }
    }
    if (n > 0) debugPrint('Barra: la comprobación con la nube volvió a encolar $n filas que no estaban');
    return ResultadoDeLaComprobacion(a: _ahora(), volvieronASubir: n);
  }
}

/// Cómo salió una comprobación.
@immutable
class ResultadoDeLaComprobacion {
  /// Cuándo se comprobó.
  final DateTime a;

  /// Cuántas filas no estaban en la nube y volvieron a la cola.
  final int volvieronASubir;

  const ResultadoDeLaComprobacion({required this.a, required this.volvieronASubir});
}

/// Lo de este equipo para comprobar (en la app, la base: `BarraLocal`).
abstract interface class LoDeMisCajas {
  /// Lo de las cajas que se abrieron en este equipo desde [desde], por tabla (también
  /// `barra_cajas`). Tira si no se puede leer.
  Future<Map<String, List<Map<String, Object?>>>> loDeMisCajas({required DateTime desde});

  /// Vuelve a encolar [fila] de [tabla] para subirla entera, si no está ya en la cola.
  /// True si la encoló.
  Future<bool> volverASubir(String tabla, Map<String, Object?> fila);
}

/// Lo que se le pregunta a la nube para comprobar.
abstract interface class NubeParaComprobar {
  /// Las cajas con esos ids, por id, con las columnas que se comparan
  /// ([columnasDeLaCaja]).
  Future<Map<String, Map<String, Object?>>> cajas(Iterable<String> ids);

  /// Los ids de [tabla] que la nube tiene de esas [cajas].
  Future<Set<String>> idsDeLasCajas(String tabla, Iterable<String> cajas);
}
