import 'dart:convert';

// **Si una fila de este equipo es la misma que tiene la nube** (6-dic-2026, "que suba y
// confirme que realmente subió lo pendiente").
//
// Lo usa la central de la barra antes de decirle a una tablet "eso ya está en la nube":
// compara lo que la tablet tiene en su cola con lo que la nube tiene **en ese momento**,
// columna por columna. Hasta acá le alcanzaba con haberlo mandado (y la nube puede
// quedarse con otra versión: "agregar sin pisar" no pisa).
//
// Se comparan las columnas que tienen las dos. Una columna que la nube no tiene es solo
// de este equipo (no se sube); una que la nube tiene y este equipo no, no la cambió este
// equipo. `updated_at` no se compara: la nube le pone su hora al guardar.

/// Las columnas que no se comparan.
const columnasQueNoSeComparan = {'updated_at'};

/// Si [aca] (lista para la nube) y [enLaNube] dicen lo mismo en las columnas que tienen las
/// dos (salvo [columnasQueNoSeComparan]). Tienen que tener el mismo `id`.
bool mismaFila(Map<String, Object?> aca, Map<String, Object?> enLaNube) {
  if (aca['id']?.toString() != enLaNube['id']?.toString()) return false;
  for (final e in aca.entries) {
    if (columnasQueNoSeComparan.contains(e.key)) continue;
    if (!enLaNube.containsKey(e.key)) continue;
    if (!mismoValor(e.value, enLaNube[e.key])) return false;
  }
  return true;
}

/// Si dos valores son el mismo, con las diferencias de forma entre la base del equipo y la
/// nube: 1 y 0 contra true y false, un número con o sin decimales, una fecha escrita de
/// otra manera, una lista guardada como texto contra la misma lista.
bool mismoValor(Object? a, Object? b) {
  if (a == null || b == null) return a == null && b == null;
  if (a is bool || b is bool) return _comoBool(a) != null && _comoBool(a) == _comoBool(b);
  if (a is num || b is num) {
    final na = a is num ? a : num.tryParse('$a');
    final nb = b is num ? b : num.tryParse('$b');
    if (na == null || nb == null) return false;
    return (na - nb).abs() < 0.0005;
  }
  if (a is String && b is String) {
    if (a == b) return true;
    final fa = _fecha(a), fb = _fecha(b);
    if (fa != null && fb != null) return fa.isAtSameMomentAs(fb);
    final ja = _json(a), jb = _json(b);
    if (ja != null && jb != null) return mismoValor(ja, jb);
    return false;
  }
  if (a is String) return _json(a) != null && mismoValor(_json(a), b);
  if (b is String) return _json(b) != null && mismoValor(a, _json(b));
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!mismoValor(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    final claves = {...a.keys, ...b.keys};
    for (final k in claves) {
      if (!mismoValor(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

bool? _comoBool(Object? v) {
  if (v is bool) return v;
  if (v is num) return v == 1 ? true : (v == 0 ? false : null);
  if (v is String) {
    if (v == 'true' || v == '1') return true;
    if (v == 'false' || v == '0') return false;
  }
  return null;
}

/// Una fecha con hora ("2026-12-04T23:00:00.000Z", "2026-12-04 23:00:00+00"); null si no
/// lo parece.
DateTime? _fecha(String s) {
  if (s.length < 16 || !RegExp(r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}').hasMatch(s)) return null;
  return DateTime.tryParse(s);
}

Object? _json(String s) {
  final t = s.trimLeft();
  if (!(t.startsWith('[') || t.startsWith('{'))) return null;
  try {
    return jsonDecode(t);
  } catch (_) {
    return null;
  }
}
