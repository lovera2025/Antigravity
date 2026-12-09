import 'package:supabase_flutter/supabase_flutter.dart';

import 'misma_fila.dart';
import 'respuesta_de_la_nube.dart';

// **Lo viejo de una PC no le gana a lo nuevo de la nube** (8-dic-2026, el usuario: "hay que
// resolver eso, porque si no siempre estaremos solucionando todo";
// `docs/SPEC_subir_sin_pisar_2026-12-08.md`).
//
// El 8-dic la PC B volvió a entrar a la nube y subió 49 filas que tenía en la cola desde el
// 6-dic, tal cual estaban ese día: CORONA 710 de ROTONDA volvió de $12.000 a $10.000 y a stock
// 0. La cola guarda una foto de la fila y no vence; la subida hacía `upsert` a ciegas; y la
// bajada no toca lo que está en la cola, así que esa PC nunca se enteró de lo nuevo.
//
// En las tablas que se editan en el lugar, con id fijo (todos los equipos escriben la misma
// fila), **una fila sube solo si es más nueva que la que tiene la nube**. Lo que la app arma
// sola (`_solo_si_no_esta`) nunca reemplaza lo que la nube ya tiene. Y cuando algo no sube
// por eso, gana la nube: este equipo se queda con lo de allá y se dice.

/// Las tablas que se suben comparando. Las que solo agregan filas (ventas, vales,
/// anulaciones, cierres, movimientos), `barra_cajas` (que tiene su regla) y lo de cobros van
/// por el camino de siempre (`subirConfirmando`).
const tablasSinPisar = <String>{
  'barra_productos',
  'barra_precios',
  'barra_costos',
  'barra_recetas',
  'barra_recargos',
  'barra_stock_barras',
  // La v90: si el stock se dividió entre las fiestas del día, los proveedores y el de
  // cada producto. (Lo que se le pagó a un proveedor solo agrega filas.)
  'barra_stock_del_dia',
  'barra_proveedores',
  'barra_proveedor_de_producto',
};

/// La marca, adentro del payload de la cola, de una fila que **armó la app sola** (el
/// arranque de una fiesta, lo que le faltaba): sube solo si la nube no la tiene. La cola no
/// tiene columna para eso; la limpieza para la nube la saca (no es una columna).
///
/// Va **siempre**, `true` o `false`: la cola mezcla el payload nuevo con el que ya estaba, y
/// una edición de una persona sobre una fila armada tiene que borrar la marca.
const kSoloSiNoEsta = '_solo_si_no_esta';

/// Lo que no se mira para decir que dos filas son iguales: la hora y quién la escribió.
const columnasQueNoCuentanAlSubir = {'updated_at', 'created_at', 'hecho_por', 'device_id'};

/// Qué hacer con una fila de la cola, mirando lo que tiene la nube.
enum QueHacerAlSubir {
  /// La nube no la tiene: se da de alta (sin pisar, por si otro la sube en el medio).
  alta,

  /// La nube la tiene igual: no se escribe nada y sale de la cola.
  igual,

  /// La nube la tiene distinta y lo de acá es más nuevo: se escribe, con candado.
  escribir,

  /// La nube la tiene distinta y es más nueva (o lo de acá lo armó la app sola): gana la
  /// nube. Este equipo se queda con lo de allá.
  ganaLaNube,
}

/// La regla, sin red. [aca] es la fila de la cola lista para la nube; [enLaNube], la que
/// tiene la nube (null si no la tiene). [editadoAca] es cuándo se editó acá, **ya corregido
/// por la diferencia de relojes**.
///
/// **Si lo de la nube lo subió este mismo equipo** ([esteEquipo], su `device_id`), es una
/// versión anterior de lo que está en la cola: lo de acá es más nuevo aunque la hora de la
/// nube (la del servidor al guardar) sea posterior. Si no, una corrección rápida del jefe
/// mientras subía la anterior se perdía (revisión independiente del 9-dic).
QueHacerAlSubir queHacerAlSubir({
  required Map<String, Object?> aca,
  required Map<String, Object?>? enLaNube,
  required DateTime editadoAca,
  required bool soloSiNoEsta,
  String? esteEquipo,
}) {
  if (enLaNube == null) return QueHacerAlSubir.alta;
  if (igualesAlSubir(aca, enLaNube)) return QueHacerAlSubir.igual;
  if (soloSiNoEsta) return QueHacerAlSubir.ganaLaNube;
  if (esteEquipo != null && esteEquipo.isNotEmpty && enLaNube['device_id']?.toString() == esteEquipo) {
    return QueHacerAlSubir.escribir;
  }
  final deLaNube = DateTime.tryParse('${enLaNube['updated_at'] ?? ''}');
  if (deLaNube == null) return QueHacerAlSubir.escribir;
  return editadoAca.isAfter(deLaNube) ? QueHacerAlSubir.escribir : QueHacerAlSubir.ganaLaNube;
}

/// Si las dos dicen lo mismo, sin mirar la hora ni quién la escribió.
bool igualesAlSubir(Map<String, Object?> aca, Map<String, Object?> enLaNube) =>
    mismaFila({
      for (final e in aca.entries)
        if (!columnasQueNoCuentanAlSubir.contains(e.key)) e.key: e.value,
    }, enLaNube);

/// Cuándo se editó acá una entrada de la cola: el `updated_at` de su payload (lo pone
/// `sellado` al guardar); si no lo trae, cuándo se encoló.
DateTime cuandoSeEditoAca(Map<String, dynamic> payload, DateTime encolada) =>
    DateTime.tryParse('${payload['updated_at'] ?? ''}')?.toUtc() ?? encolada.toUtc();

/// Lo que pasó al subir una fila comparando.
enum QuePasoAlSubir {
  subio,
  yaEstabaIgual,
  ganoLaNube,

  /// Lo armó la app sola y otra PC ya armó esa fiesta: no se sube y se saca de acá.
  sobraLoArmado,
}

class ResultadoSinPisar {
  const ResultadoSinPisar._(this.que, {this.updatedAt, this.fila, this.leida});

  /// La nube la tiene: se subió (alta o cambio) o ya estaba igual. [updatedAt] es el que
  /// devolvió la nube, **tal cual** (con sus microsegundos).
  const ResultadoSinPisar.subio(String? updatedAt) : this._(QuePasoAlSubir.subio, updatedAt: updatedAt);
  const ResultadoSinPisar.igual(String? updatedAt)
      : this._(QuePasoAlSubir.yaEstabaIgual, updatedAt: updatedAt);

  /// Ganó la nube: [fila] es lo que tiene allá, y [leida] lo que este equipo quería subir.
  const ResultadoSinPisar.gano(Map<String, dynamic> fila, Map<String, dynamic> leida)
      : this._(QuePasoAlSubir.ganoLaNube, fila: fila, leida: leida);

  const ResultadoSinPisar.sobra(Map<String, dynamic> leida) : this._(QuePasoAlSubir.sobraLoArmado, leida: leida);

  final QuePasoAlSubir que;
  final String? updatedAt;
  final Map<String, dynamic>? fila;
  final Map<String, dynamic>? leida;
}

/// Lo que se sabe de la nube antes de subir: lo leído de a tandas al empezar la pasada. Una
/// fila que no está en [filas] de una tabla de [leidas] **no está en la nube**.
class LoLeidoDeLaNube {
  LoLeidoDeLaNube();

  final filas = <String, Map<String, Map<String, dynamic>>>{};
  final leidas = <String>{};

  /// (sabe, fila): si se leyó esa tabla y, si está, la fila. La primera vez se usa; después
  /// se vuelve a leer (la fila pudo cambiar con la subida).
  (bool, Map<String, dynamic>?) usar(String tabla, String id) {
    if (!leidas.contains(tabla)) return (false, null);
    final f = filas[tabla]?.remove(id);
    return (true, f);
  }
}

/// Lee de a tandas lo que la nube tiene de esas filas: un pedido por tabla y por cada 100.
/// Si falla, no se sabe nada y cada fila se lee sola al subir.
Future<LoLeidoDeLaNube> leerAntesDeSubir(
  SupabaseClient nube,
  Map<String, Set<String>> idsPorTabla,
) async {
  final leido = LoLeidoDeLaNube();
  for (final e in idsPorTabla.entries) {
    final ids = e.value.toList();
    final filas = <String, Map<String, dynamic>>{};
    try {
      for (var i = 0; i < ids.length; i += 100) {
        final tanda = ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100);
        final r = await nube.from(e.key).select().inFilter('id', tanda);
        for (final f in r) {
          final fila = Map<String, dynamic>.from(f);
          filas['${fila['id']}'] = fila;
        }
      }
    } catch (_) {
      continue; // Sin saber: se lee al subir.
    }
    leido.filas[e.key] = filas;
    leido.leidas.add(e.key);
  }
  return leido;
}

/// **Sube una fila sin pisar lo más nuevo de la nube.**
///
/// [payload] va limpio para la nube. [editadoAca] da cuándo se editó acá, corregido por la
/// diferencia de relojes: se pide **solo si hace falta comparar fechas** (medir la hora de la
/// nube es un pedido más). [sabe] y [leida]: lo leído antes, de a tandas
/// ([LoLeidoDeLaNube]); si no se sabe, se lee.
///
/// - La nube no la tiene → alta con `upsert` sin pisar duplicados, pidiendo de vuelta el id.
///   Si no vuelve, otro la subió en el medio: se vuelve a mirar.
/// - Igual → no se escribe.
/// - Lo de acá es más nuevo → `update` con candado: solo si la nube sigue con el `updated_at`
///   que se leyó (se manda **tal cual lo devolvió la nube**). Si no toca nada, alguien
///   escribió en el medio: se vuelve a mirar.
/// - Lo de la nube es más nuevo, o lo de acá lo armó la app sola → gana la nube.
///
/// Tres vueltas como mucho; después tira [NoLaConfirmo] y la entrada queda en la cola,
/// contada. Los errores de la nube salen como son: quien llama decide con [queDijoLaNube].
Future<ResultadoSinPisar> subirSinPisar(
  SupabaseClient nube, {
  required String tabla,
  required String id,
  required Map<String, dynamic> payload,
  required Future<DateTime> Function() editadoAca,
  required bool soloSiNoEsta,
  String? esteEquipo,
  bool otraPcLaArmo = false,
  bool sabe = false,
  Map<String, dynamic>? leida,
  int vueltas = 3,
}) async {
  var conocida = sabe;
  Map<String, dynamic>? enLaNube = leida;
  for (var vuelta = 0; vuelta < vueltas; vuelta++) {
    if (!conocida) {
      final r = await nube.from(tabla).select().eq('id', id);
      enLaNube = r.isEmpty ? null : Map<String, dynamic>.from(r.first);
    }
    conocida = false;
    final deEsteEquipo = esteEquipo != null && enLaNube?['device_id']?.toString() == esteEquipo;
    final hayQueComparar = enLaNube != null && !soloSiNoEsta && !deEsteEquipo && !igualesAlSubir(payload, enLaNube);
    switch (queHacerAlSubir(
      aca: payload,
      enLaNube: enLaNube,
      editadoAca: hayQueComparar ? await editadoAca() : DateTime.utc(1970),
      soloSiNoEsta: soloSiNoEsta,
      esteEquipo: esteEquipo,
    )) {
      case QueHacerAlSubir.alta:
        // Lo armó la app sola y otra PC ya armó esa fiesta (revisión del 9-dic): no se mezcla
        // lo de las dos. Lo que esta PC agregaría de más no se sube.
        if (soloSiNoEsta && otraPcLaArmo) return ResultadoSinPisar.sobra(payload);
        final r = await nube.from(tabla).upsert(payload, ignoreDuplicates: true).select('id, updated_at');
        final f = _laFila(r, id);
        if (f != null) return ResultadoSinPisar.subio(f['updated_at']?.toString());
      case QueHacerAlSubir.igual:
        return ResultadoSinPisar.igual(enLaNube!['updated_at']?.toString());
      case QueHacerAlSubir.ganaLaNube:
        return ResultadoSinPisar.gano(enLaNube!, payload);
      case QueHacerAlSubir.escribir:
        // La fecha de alta es de la nube: un cambio no la pisa.
        final cambio = Map<String, dynamic>.from(payload)
          ..remove('id')
          ..remove('created_at');
        final leidoAt = enLaNube!['updated_at'];
        var q = nube.from(tabla).update(cambio).eq('id', id);
        q = leidoAt == null ? q.isFilter('updated_at', null) : q.eq('updated_at', '$leidoAt');
        final r = await q.select('id, updated_at');
        final f = _laFila(r, id);
        if (f != null) return ResultadoSinPisar.subio(f['updated_at']?.toString());
    }
  }
  throw NoLaConfirmo('$tabla/$id cambió en la nube mientras se subía, $vueltas veces');
}

Map<String, dynamic>? _laFila(Object? respuesta, String id) {
  if (respuesta is! List) return null;
  for (final f in respuesta) {
    if (f is Map && f['id']?.toString() == id) return Map<String, dynamic>.from(f);
  }
  return null;
}
