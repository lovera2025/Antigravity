import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pedidos_de_la_puerta.dart' show kLasDosTeles, kTelesDeLaNoche, nombreDeLaTele;

/// **Quién ocupa cada tele** (2-dic-2026, para la Técnica del 4-dic).
///
/// La noche tiene dos recepcionistas, una en cada tele: **la que escanea el QR de una tele la
/// ocupa**, y la sigue ocupando hasta que se desvincula (DESVINCULARME, en su celular) o la
/// tele la libera (LIBERAR ESTA TELE, con el control). Nada se suelta solo por el tiempo.
///
/// - **El último que escanea manda** ([ocupar] con `tomar`): una tele ocupada por un celular
///   de una prueba pasa en el momento a quien escanea ahora. Al que la tenía se le dice, pero
///   su conexión sigue: lo que tenía sin mandar llega igual.
/// - **Volver a conectarse no toma nada** (se cortó el wifi, se apagó la pantalla): si la tele
///   sigue siendo suya, sigue; si es de otro, no se la saca; si está libre, la vuelve a ocupar.
/// - **El cartel ("te tomaron la tele") es solo para aquel a quien se la sacaron** (revisión
///   del 2-dic): con un escaneo de otro celular o con LIBERAR ESTA TELE ([sacadas]). Al
///   volver a conectarse sigue con el cartel hasta VOLVER A TOMAR, aunque la tele haya quedado
///   libre (si no, un celular liberado la volvía a ocupar solo). Otro celular que llega sin
///   escanear a una tele ocupada (el salto a la Tele 2, con las dos teles en la misma escuela)
///   **sigue marcando sin quedársela**: nadie queda trabado.
/// - **Escanear el QR de la otra tele suelta la de antes** ([AlOcupar.dejadas]).
///
/// Solo cuentas: sin pantalla ni red. La usan la central (`CentralPuerta`) y, para decir lo
/// mismo en todos lados, la tele y el celular ([TeleOcupada]).
class OcupacionDeLasTeles {
  OcupacionDeLasTeles([Map<int, OcupanteDeTele>? de, Map<String, Set<int>>? sacadas]) {
    if (de != null) _de.addAll(de);
    if (sacadas != null) {
      for (final e in sacadas.entries) {
        if (e.value.isNotEmpty) _sacadas[e.key] = {...e.value};
      }
    }
  }

  final _de = <int, OcupanteDeTele>{};

  /// A qué celular se le sacó qué tele (un escaneo de otro, o LIBERAR), hasta que la vuelve a
  /// tomar o se desvincula.
  final _sacadas = <String, Set<int>>{};

  /// Las teles que se le sacaron a [celular] y no volvió a tomar.
  Set<int> sacadas(String celular) => Set.unmodifiable(_sacadas[celular] ?? const <int>{});

  void _sacar(String celular, int n) => (_sacadas[celular] ??= <int>{}).add(n);

  /// Quién ocupa la tele [n], o null: libre.
  OcupanteDeTele? de(int n) => _de[n];

  Map<int, OcupanteDeTele> get todas => Map.unmodifiable(_de);

  /// Las teles que pide quien elige [tele]: la suya, o todas con "Las dos".
  static List<int> telesDe(int tele) => tele == kLasDosTeles
      ? [for (var n = 1; n <= kTelesDeLaNoche; n++) n]
      : [tele];

  /// El celular [celular] quiere la tele [tele] (o "Las dos").
  ///
  /// [tomar]: la eligió recién (escaneó su QR, la tocó en TU TELE o VOLVER A TOMAR): se le da
  /// aunque la tenga otro. Sin [tomar] (se volvió a conectar) solo la que está libre o ya es
  /// suya, y nunca una que se le sacó ([AlOcupar.perdidas]). Lo de quien ya la tenía (el
  /// momento en que la tomó) no cambia. Las teles de este celular que no pide quedan libres.
  AlOcupar ocupar({
    required String celular,
    required String nombre,
    required int tele,
    required bool tomar,
    required DateTime ahora,
    String? pestana,
  }) {
    final quedo = <int>[];
    final sacadas = <int, OcupanteDeTele>{};
    final deOtro = <int, OcupanteDeTele>{};
    final perdidas = <int, OcupanteDeTele?>{};
    final pide = telesDe(tele);
    // Escaneó el QR de la otra tele (o se volvió a conectar con otra): la de antes queda libre.
    final dejadas = [
      for (final e in _de.entries)
        if (e.value.celular == celular && !pide.contains(e.key)) e.key,
    ];
    for (final n in dejadas) {
      _de.remove(n);
    }
    final suyasSacadas = _sacadas[celular];
    for (final n in pide) {
      final antes = _de[n];
      final esSuya = antes != null && antes.celular == celular;
      if (tomar) {
        suyasSacadas?.remove(n);
        if (antes == null || esSuya) {
          _de[n] = OcupanteDeTele(
            celular: celular,
            nombre: nombre,
            desde: antes?.desde ?? ahora,
            pestana: pestana ?? antes?.pestana,
          );
        } else {
          sacadas[n] = antes;
          _sacar(antes.celular, n);
          _de[n] = OcupanteDeTele(celular: celular, nombre: nombre, desde: ahora, pestana: pestana);
        }
        quedo.add(n);
      } else if (esSuya) {
        _de[n] = OcupanteDeTele(
          celular: celular,
          nombre: nombre,
          desde: antes.desde,
          pestana: pestana ?? antes.pestana,
        );
        quedo.add(n);
      } else if (suyasSacadas != null && suyasSacadas.contains(n)) {
        // Se la sacaron: sigue con el cartel, aunque haya quedado libre.
        perdidas[n] = antes;
        if (antes != null) deOtro[n] = antes;
      } else if (antes == null) {
        _de[n] = OcupanteDeTele(celular: celular, nombre: nombre, desde: ahora, pestana: pestana);
        quedo.add(n);
      } else {
        // La tiene otro y a este no se la sacaron: marca sin quedársela.
        deOtro[n] = antes;
      }
    }
    if (suyasSacadas != null && suyasSacadas.isEmpty) _sacadas.remove(celular);
    return AlOcupar(quedo: quedo, sacadas: sacadas, deOtro: deOtro, perdidas: perdidas, dejadas: dejadas);
  }

  /// El celular dejó la tele [n] (eligió otra en TU TELE): queda libre, solo si era suya.
  bool dejar(int n, String celular) {
    if (_de[n]?.celular != celular) return false;
    _de.remove(n);
    return true;
  }

  /// DESVINCULARME: las teles de [celular] quedan libres. Devuelve cuáles.
  List<int> soltar(String celular) {
    final suyas = [
      for (final e in _de.entries)
        if (e.value.celular == celular) e.key,
    ];
    for (final n in suyas) {
      _de.remove(n);
    }
    _sacadas.remove(celular);
    return suyas;
  }

  /// LIBERAR ESTA TELE, desde el menú de la tele: devuelve quién la tenía. A ese celular le
  /// sigue el cartel hasta VOLVER A TOMAR, aunque se vuelva a conectar.
  OcupanteDeTele? liberar(int n) {
    final antes = _de.remove(n);
    if (antes != null) _sacar(antes.celular, n);
    return antes;
  }

  /// Otro código (todos vuelven a escanear): ninguna queda ocupada.
  void vaciar() {
    _de.clear();
    _sacadas.clear();
  }

  Map<String, Object?> toJson() => {
        for (final e in _de.entries) '${e.key}': e.value.toJson(),
        if (_sacadas.isNotEmpty)
          'sacadas': {
            for (final e in _sacadas.entries) e.key: [...e.value]..sort(),
          },
      };

  /// Lo guardado en la tele. Lo que no se entiende, libre. (`sacadas` va con una clave que no
  /// es un número: una versión anterior la saltea.)
  static OcupacionDeLasTeles fromJson(Object? j) {
    final de = <int, OcupanteDeTele>{};
    final sacadas = <String, Set<int>>{};
    if (j is Map) {
      for (final e in j.entries) {
        final n = int.tryParse('${e.key}');
        final o = OcupanteDeTele.fromJson(e.value);
        if (n != null && n >= 1 && n <= kTelesDeLaNoche && o != null) de[n] = o;
      }
      final s = j['sacadas'];
      if (s is Map) {
        for (final e in s.entries) {
          final celular = e.key;
          final lista = e.value;
          if (celular is! String || celular.isEmpty || celular.length > 64 || lista is! List) continue;
          final teles = {
            for (final x in lista)
              if (x is int && x >= 1 && x <= kTelesDeLaNoche) x,
          };
          if (teles.isNotEmpty) sacadas[celular] = teles;
        }
      }
    }
    return OcupacionDeLasTeles(de, sacadas);
  }
}

/// Quién ocupa una tele: el celular que la tomó, con su nombre y desde cuándo.
@immutable
class OcupanteDeTele {
  const OcupanteDeTele({
    required this.celular,
    required this.nombre,
    required this.desde,
    this.pestana,
  });

  /// El id que inventó el celular la primera vez (`ClienteCentral`).
  final String celular;
  final String nombre;

  /// Cuándo la tomó, con el reloj de la tele.
  final DateTime desde;

  /// La pestaña del navegador con que la tomó: otra pestaña del mismo celular no se la
  /// roba al volver a conectarse.
  final String? pestana;

  Map<String, Object?> toJson() => {
        'celular': celular,
        'nombre': nombre,
        'desde': desde.toUtc().toIso8601String(),
        'pestana': ?pestana,
      };

  static OcupanteDeTele? fromJson(Object? j) {
    if (j is! Map) return null;
    final celular = j['celular'];
    final nombre = j['nombre'];
    final desde = DateTime.tryParse('${j['desde']}');
    final pestana = j['pestana'];
    if (celular is! String || celular.isEmpty || celular.length > 64) return null;
    if (nombre is! String || nombre.trim().isEmpty || nombre.length > 40) return null;
    if (desde == null) return null;
    return OcupanteDeTele(
      celular: celular,
      nombre: nombre,
      desde: desde.toLocal(),
      pestana: pestana is String && pestana.isNotEmpty && pestana.length <= 64 ? pestana : null,
    );
  }
}

/// Lo que pasó al ocupar.
@immutable
class AlOcupar {
  const AlOcupar({
    required this.quedo,
    required this.sacadas,
    required this.deOtro,
    this.perdidas = const {},
    this.dejadas = const [],
  });

  /// Las teles que el celular quedó ocupando.
  final List<int> quedo;

  /// Las que se le sacaron a otro celular (el último que escanea manda).
  final Map<int, OcupanteDeTele> sacadas;

  /// Las que quería y tiene otro: al volver a conectarse no se toma nada.
  final Map<int, OcupanteDeTele> deOtro;

  /// Las que se le habían sacado a este celular (un escaneo de otro, o LIBERAR): le sigue el
  /// cartel. Con quién la tiene ahora, o null si quedó libre.
  final Map<int, OcupanteDeTele?> perdidas;

  /// Las que tenía este celular y ya no pide (escaneó el QR de la otra tele): quedaron libres.
  final List<int> dejadas;
}

/// **Cómo está una tele, para mostrarlo** (la tele, su menú y el celular dicen lo mismo):
/// quién la ocupa, desde cuándo, y si su celular está conectado.
@immutable
class TeleOcupada {
  const TeleOcupada({
    required this.nombre,
    required this.desde,
    required this.conectado,
    this.celular,
    this.sinSenalDesde,
  });

  final String nombre;

  /// El id del celular que la ocupa (el celular lo compara con el suyo: "la ocupás vos").
  final String? celular;
  final DateTime desde;

  /// Si su celular está conectado ahora.
  final bool conectado;

  /// Desde cuándo no se sabe de su celular (si no está conectado).
  final DateTime? sinSenalDesde;

  Map<String, Object?> toJson() => {
        'nombre': nombre,
        'celular': ?celular,
        'desde': desde.toUtc().toIso8601String(),
        'conectado': conectado,
        'sinSenalDesde': ?sinSenalDesde?.toUtc().toIso8601String(),
      };

  static TeleOcupada? fromJson(Object? j) {
    if (j is! Map) return null;
    final nombre = j['nombre'];
    final desde = DateTime.tryParse('${j['desde']}');
    if (nombre is! String || nombre.isEmpty || desde == null) return null;
    final celular = j['celular'];
    final sinSenal = j['sinSenalDesde'] is String ? DateTime.tryParse(j['sinSenalDesde'] as String) : null;
    return TeleOcupada(
      nombre: nombre,
      celular: celular is String ? celular : null,
      desde: desde.toLocal(),
      conectado: j['conectado'] == true,
      sinSenalDesde: sinSenal?.toLocal(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TeleOcupada &&
      other.nombre == nombre &&
      other.celular == celular &&
      other.desde == desde &&
      other.conectado == conectado &&
      other.sinSenalDesde == sinSenalDesde;

  @override
  int get hashCode => Object.hash(nombre, celular, desde, conectado, sinSenalDesde);
}

String _hora(DateTime d) {
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// "Juli · desde las 21:40", o "Juli · sin señal desde las 21:52" si su celular no está.
String textoDeQuienLaOcupa(TeleOcupada o) => o.conectado || o.sinSenalDesde == null
    ? '${o.nombre} · desde las ${_hora(o.desde)}'
    : '${o.nombre} · sin señal desde las ${_hora(o.sinSenalDesde!)}';

/// La línea chica de la tele y del menú: "Tele 1 · libre" o "Tele 1 · Juli · desde las 21:40".
String textoDeLaTele(int n, TeleOcupada? o) =>
    o == null ? '${nombreDeLaTele(n)} · libre' : '${nombreDeLaTele(n)} · ${textoDeQuienLaOcupa(o)}';

/// En el celular que la ocupa: "Ocupás la Tele 1 desde las 21:40".
String textoDeLaQueOcupo(int n, TeleOcupada o) =>
    'Ocupás la ${nombreDeLaTele(n)} desde las ${_hora(o.desde)}';

/// **Lo ocupado, guardado en la tele por noche** (como el código): reiniciar la Tele 1 no la
/// deja libre. Otra noche, nada.
abstract final class OcupacionGuardada {
  static const clave = 'tele_ocupacion_v1';

  static Future<OcupacionDeLasTeles?> leer(String noche) async {
    try {
      final texto = (await SharedPreferences.getInstance()).getString(clave);
      if (texto == null) return null;
      final j = jsonDecode(texto);
      if (j is! Map || j['noche'] != noche) return null;
      return OcupacionDeLasTeles.fromJson(j['ocupa']);
    } catch (e) {
      debugPrint('OcupacionGuardada.leer: $e');
      return null;
    }
  }

  static Future<void> guardar(String noche, OcupacionDeLasTeles o) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(clave, jsonEncode({'noche': noche, 'ocupa': o.toJson()}));
    } catch (e) {
      debugPrint('OcupacionGuardada.guardar: $e');
    }
  }
}

/// **Los celulares sacados desde la tele, guardados por noche** (5-dic-2026, como lo ocupado):
/// reiniciar la tele no los deja volver solos. Otra noche, nada. En la notebook, la clave es
/// el evento.
abstract final class SacadosGuardados {
  static const clave = 'central_sacados_v1';

  static Future<Set<String>> leer(String noche) async {
    try {
      final texto = (await SharedPreferences.getInstance()).getString(clave);
      if (texto == null) return {};
      final j = jsonDecode(texto);
      if (j is! Map || j['noche'] != noche || j['sacados'] is! List) return {};
      return {for (final c in j['sacados'] as List) if (c is String && c.isNotEmpty) c};
    } catch (e) {
      debugPrint('SacadosGuardados.leer: $e');
      return {};
    }
  }

  static Future<void> guardar(String noche, Set<String> sacados) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(clave, jsonEncode({'noche': noche, 'sacados': sacados.toList()}));
    } catch (e) {
      debugPrint('SacadosGuardados.guardar: $e');
    }
  }
}
