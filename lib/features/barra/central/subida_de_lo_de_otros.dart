import 'package:flutter/foundation.dart';

import 'filas_de_la_red.dart';

/// **La central sube lo de todas las cajas** (5-dic-2026, después de la Técnica). Hasta acá
/// la notebook guardaba lo de las tablets sin subirlo ("ya lo sube la tablet que lo hizo"):
/// en la Técnica, sin internet en el salón, lo de cada tablet llegó a la nube recién a las
/// 6 de la mañana, cuando cada una encontró señal. En el campo (Buena Vista, Puerto Viejo)
/// una tablet puede no volver a tener internet en días.
///
/// **No hay cola "de paso": la central compara con la nube.** Así no hace falta una tabla
/// nueva ni una migración, y aguanta que la central se reinicie o tenga internet días
/// después.
/// - Lo que solo agrega ([tablasQueSoloAgregan]) se sube **sin pisar** (si ya estaba, la
///   nube no lo toca ni avisa nada).
/// - **Una caja** ([cajaParaSubir]) se sube si la nube no la tiene, o si la nube la tiene
///   abierta y acá está cerrada. Si en la nube ya está cerrada, no se toca: la cerró su
///   tablet con internet, y una caja la cambia solo su tablet.
/// - **El reparto del jefe** (`barra_stock_barras`), solo si la nube no lo tiene.
/// - Lo que este equipo tiene en su propia cola no se toca: lo sube el motor.
///
/// Lo que la nube confirma ([EnLaNube]) se les avisa a las tablets, que lo sacan de su
/// cola si dice lo mismo: así VENDER dice "Todo subido · por la central".

/// Las tablas donde solo se agregan filas: subir una que ya estaba no cambia nada.
const tablasQueSoloAgregan = {
  'barra_caja_movimientos',
  'barra_cierres',
  'barra_ventas',
  'barra_vales',
  'barra_anulaciones',
  'barra_stock_movimientos',
};

/// Qué hacer con una caja o un reparto de esta central, según cómo lo tiene la nube.
enum QueHacerConLaFila {
  /// La nube no la tiene (o, una caja, la tiene abierta y acá está cerrada).
  subir,

  /// La nube la tiene igual: ya está.
  yaEsta,

  /// La nube tiene otra (más nueva, o no se sabe cuál es la última): no se toca. La
  /// sube el equipo que la hizo.
  noTocar,
}

/// Las columnas de una caja que se comparan con la nube.
const columnasDeLaCaja = ['id', 'cerrada_at', 'efectivo_contado', 'diferencia', 'nota_cierre', 'cambio_inicial'];

/// Qué hacer con la caja [aca] (de esta central) si la nube tiene [enLaNube] (null: no la
/// tiene). **Una caja la cambia solo su tablet**: la versión de la nube es la última que
/// subió ella; si acá está cerrada y allá abierta, la de acá es más nueva.
QueHacerConLaFila cajaParaSubir({required Map<String, Object?> aca, Map<String, Object?>? enLaNube}) {
  if (enLaNube == null) return QueHacerConLaFila.subir;
  final cerradaAca = aca['cerrada_at'] != null;
  final cerradaNube = enLaNube['cerrada_at'] != null;
  if (cerradaAca && !cerradaNube) return QueHacerConLaFila.subir;
  if (_mismoMomento(aca['cerrada_at'], enLaNube['cerrada_at']) &&
      _mismoNumero(aca['efectivo_contado'], enLaNube['efectivo_contado']) &&
      _mismoNumero(aca['diferencia'], enLaNube['diferencia']) &&
      _mismoNumero(aca['cambio_inicial'], enLaNube['cambio_inicial']) &&
      (aca['nota_cierre'] ?? '') == (enLaNube['nota_cierre'] ?? '')) {
    return QueHacerConLaFila.yaEsta;
  }
  return QueHacerConLaFila.noTocar;
}

/// Qué hacer con un reparto del jefe (`barra_stock_barras`) según cómo lo tiene la nube.
/// Lo cambia solo el jefe, desde su equipo: si la nube tiene otro, no se toca.
QueHacerConLaFila repartoParaSubir({required Map<String, Object?> aca, Map<String, Object?>? enLaNube}) {
  if (enLaNube == null) return QueHacerConLaFila.subir;
  return _mismoNumero(aca['arranque'], enLaNube['arranque']) &&
          _mismoNumero(aca['aviso'], enLaNube['aviso']) &&
          _mismoNumero(_numero(aca['activo']), _numero(enLaNube['activo']))
      ? QueHacerConLaFila.yaEsta
      : QueHacerConLaFila.noTocar;
}

/// Las columnas de un reparto que se comparan con la nube.
const columnasDelReparto = ['id', 'arranque', 'aviso', 'activo'];

/// Un sí o no como número: la base del equipo guarda 1 y 0, la nube true y false.
Object? _numero(Object? v) => v is bool ? (v ? 1 : 0) : v;

bool _mismoMomento(Object? a, Object? b) {
  if (a == null || b == null) return a == null && b == null;
  final da = DateTime.tryParse('$a'), db = DateTime.tryParse('$b');
  if (da == null || db == null) return '$a' == '$b';
  return da.isAtSameMomentAs(db);
}

bool _mismoNumero(Object? a, Object? b) {
  if (a == null || b == null) return a == null && b == null;
  final na = a is num ? a : num.tryParse('$a'), nb = b is num ? b : num.tryParse('$b');
  if (na == null || nb == null) return '$a' == '$b';
  return (na - nb).abs() < 0.005;
}

/// Lo que la central le pide a la nube. En la app, Supabase; en las pruebas, una nube en
/// memoria que cuenta lo que se le pidió.
abstract interface class NubeDeLaSubida {
  /// Sube [filas] de [tabla] **sin pisar** las que ya están (`ignoreDuplicates`).
  Future<void> agregarSinPisar(String tabla, List<Map<String, Object?>> filas);

  /// Sube [filas] de [tabla] pisando lo que haya (las cajas que se decidió subir).
  Future<void> poner(String tabla, List<Map<String, Object?>> filas);

  /// Las filas de [tabla] de la fiesta, por id, con solo [columnas].
  Future<Map<String, Map<String, Object?>>> deLaFiesta(String tabla, String eventoId, List<String> columnas);
}

/// Cómo quedó una vuelta de la subida.
@immutable
class ResultadoDeLaSubida {
  /// Lo que la nube tiene igual que esta central (subido ahora o ya estaba).
  final List<EnLaNube> enLaNube;

  /// Lo que se subió en esta vuelta (para las pruebas y el registro).
  final int subidas;

  /// Filas de otros equipos que la nube tiene distintas y esta central no toca (una caja
  /// que la nube ya tiene cerrada): quedan para que las suba su tablet.
  final int sinConfirmar;

  const ResultadoDeLaSubida({required this.enLaNube, required this.subidas, required this.sinConfirmar});
}

/// La cuenta de una vuelta, sin pantalla: qué subir, en tandas, y qué quedó confirmado.
class SubidaDeLoDeOtros {
  SubidaDeLoDeOtros({required NubeDeLaSubida nube, this.tanda = 200}) : _nube = nube;

  final NubeDeLaSubida _nube;
  final int tanda;

  /// Lo que ya se confirmó en esta sesión, por clave: el `updated_at` con que se confirmó.
  /// Lo que sigue igual no se vuelve a mandar. Solo en memoria: al reiniciar, la primera
  /// vuelta manda todo otra vez (sin pisar, no cambia nada).
  final _confirmadas = <String, String?>{};

  /// Lo que la nube tiene distinto y esta central no toca (una caja que la nube ya tiene
  /// cerrada, un reparto que el jefe cambió): lo sube el equipo que lo hizo. Con el
  /// `updated_at` con que se decidió: si cambia, se vuelve a mirar.
  final _noSeTocan = <String, String?>{};

  bool _decidida(String tabla, String id, Object? actualizada) {
    final clave = '$tabla/$id', u = actualizada?.toString();
    return (_confirmadas.containsKey(clave) && _confirmadas[clave] == u) ||
        (_noSeTocan.containsKey(clave) && _noSeTocan[clave] == u);
  }

  /// Si [fila] de [tabla] ya se confirmó tal como está.
  bool yaConfirmada(String tabla, String id, Object? actualizada) {
    final clave = '$tabla/$id';
    return _confirmadas.containsKey(clave) && _confirmadas[clave] == actualizada?.toString();
  }

  /// Lo confirmado de [pedidas] (lo que una tablet tiene en su cola), si dice lo mismo.
  List<EnLaNube> confirmadasDe(Iterable<EnLaNube> pedidas) => [
        for (final p in pedidas)
          if (_confirmadas.containsKey(p.clave) && _confirmadas[p.clave] == p.actualizada) p,
      ];

  /// Una vuelta: [filas] son las de la fiesta en este equipo (`filasDeLaFiesta`) y
  /// [propias] los ids que este equipo tiene en su cola (`idsEnLaCola`): esos los sube su
  /// motor. Tira si la nube no
  /// contesta: lo confirmado hasta ahí queda.
  Future<ResultadoDeLaSubida> subir(
    String eventoId, {
    required Map<String, List<Map<String, Object?>>> filas,
    required Set<String> propias,
  }) async {
    final confirmadas = <EnLaNube>[];
    var subidas = 0, sinConfirmar = 0;

    void noTocar(String tabla, Map<String, Object?> fila) {
      _noSeTocan['$tabla/${fila['id']}'] = fila['updated_at']?.toString();
      sinConfirmar++;
    }

    EnLaNube confirmar(String tabla, Map<String, Object?> fila) {
      final e = EnLaNube(tabla: tabla, id: fila['id'] as String, actualizada: fila['updated_at']?.toString());
      _confirmadas[e.clave] = e.actualizada;
      confirmadas.add(e);
      return e;
    }

    List<Map<String, Object?>> pendientes(String tabla) => [
          for (final f in filas[tabla] ?? const <Map<String, Object?>>[])
            if (f['id'] is String &&
                (f['id'] as String).length == 36 &&
                !propias.contains(f['id']) &&
                !_decidida(tabla, f['id'] as String, f['updated_at']))
              f,
        ];

    // Las cajas primero: una venta de una caja que la nube no tiene se sube igual (no hay
    // clave foránea), pero así la nube queda en el orden de siempre.
    final cajas = pendientes('barra_cajas');
    if (cajas.isNotEmpty) {
      final enLaNube = await _nube.deLaFiesta('barra_cajas', eventoId, columnasDeLaCaja);
      final aSubir = <Map<String, Object?>>[];
      for (final c in cajas) {
        switch (cajaParaSubir(aca: c, enLaNube: enLaNube[c['id']])) {
          case QueHacerConLaFila.subir:
            aSubir.add(c);
          case QueHacerConLaFila.yaEsta:
            confirmar('barra_cajas', c);
          case QueHacerConLaFila.noTocar:
            noTocar('barra_cajas', c);
        }
      }
      for (final t in _enTandas(aSubir)) {
        await _nube.poner('barra_cajas', t);
        subidas += t.length;
        for (final c in t) {
          confirmar('barra_cajas', c);
        }
      }
    }

    for (final tabla in tablasDeLaRed) {
      if (!tablasQueSoloAgregan.contains(tabla)) continue;
      for (final t in _enTandas(pendientes(tabla))) {
        await _nube.agregarSinPisar(tabla, t);
        subidas += t.length;
        for (final f in t) {
          confirmar(tabla, f);
        }
      }
    }

    final repartos = pendientes('barra_stock_barras');
    if (repartos.isNotEmpty) {
      final enLaNube = await _nube.deLaFiesta('barra_stock_barras', eventoId, columnasDelReparto);
      final faltan = <Map<String, Object?>>[];
      for (final r in repartos) {
        switch (repartoParaSubir(aca: r, enLaNube: enLaNube[r['id']])) {
          case QueHacerConLaFila.subir:
            faltan.add(r);
          case QueHacerConLaFila.yaEsta:
            confirmar('barra_stock_barras', r);
          case QueHacerConLaFila.noTocar:
            noTocar('barra_stock_barras', r);
        }
      }
      for (final t in _enTandas(faltan)) {
        await _nube.agregarSinPisar('barra_stock_barras', t);
        subidas += t.length;
        for (final r in t) {
          confirmar('barra_stock_barras', r);
        }
      }
    }

    return ResultadoDeLaSubida(enLaNube: confirmadas, subidas: subidas, sinConfirmar: sinConfirmar);
  }

  /// Cuántas filas de otros equipos de la fiesta quedan sin confirmar en la nube.
  int faltan({
    required Map<String, List<Map<String, Object?>>> filas,
    required Set<String> propias,
  }) {
    var n = 0;
    for (final tabla in tablasDeLaRed) {
      for (final f in filas[tabla] ?? const <Map<String, Object?>>[]) {
        final id = f['id'];
        if (id is! String || propias.contains(id)) continue;
        if (!_decidida(tabla, id, f['updated_at'])) n++;
      }
    }
    return n;
  }

  Iterable<List<Map<String, Object?>>> _enTandas(List<Map<String, Object?>> filas) sync* {
    for (var i = 0; i < filas.length; i += tanda) {
      yield filas.sublist(i, i + tanda > filas.length ? filas.length : i + tanda);
    }
  }
}
