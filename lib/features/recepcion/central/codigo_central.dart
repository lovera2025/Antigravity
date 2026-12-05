import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// El código de la central de la puerta: cuatro cifras que van en el QR y que
/// se escriben si el celular entra con la dirección.
///
/// **Es uno por evento y por noche, y se guarda en la PC.** Si la notebook se
/// reinicia en medio de la fiesta, la central vuelve con el mismo código y los
/// celulares se reconectan solos, sin volver a escanear. Al día siguiente
/// (pasadas [kCodigoDura]) sale otro: un celular de la fiesta anterior no entra.
///
/// No es una contraseña: en el router de ustedes solo están ustedes. Es para
/// que un celular de alguien que se conectó al router no pueda marcar
/// ingresos. La central además frena a quien erra muchas veces seguidas.
const kCodigoDura = Duration(hours: 18);

/// Cuatro cifras, de 1000 a 9999: sin ceros adelante que alguien se coma al
/// escribirlo.
String nuevoCodigo([Random? azar]) =>
    ((azar ?? Random.secure()).nextInt(9000) + 1000).toString();

/// Si un código creado en [creado] sigue sirviendo en [ahora].
bool codigoVigente(DateTime creado, DateTime ahora) {
  final pasaron = ahora.difference(creado);
  return !pasaron.isNegative && pasaron < kCodigoDura;
}

/// El código de cada evento, guardado en esta PC.
///
/// **En la tele, uno por noche y no por escuela** (25-nov-2026): la Tele 1
/// atiende las dos escuelas de la noche y cambia de escuela sin que los
/// celulares vuelvan a escanear. Va guardado como el de un evento más, con la
/// clave de la noche ([claveDeLaNoche]).
class CodigoCentral {
  static const _prefijo = 'central_puerta_codigo_v1_';

  /// En lugar del id de un evento: **el código de la noche de la tele**, con
  /// la noche en la clave (revisión del 26-nov). La noche va del mediodía al
  /// mediodía siguiente: a las 3 de la mañana sigue siendo la de la fiesta.
  /// Con la noche en la clave, la noche siguiente sale otro código aunque la
  /// tele no se haya apagado: un celular de la fiesta de ayer no entra.
  static String claveDeLaNoche(DateTime ahora) {
    final l = ahora.toLocal();
    final dia = l.hour < 12 ? DateTime(l.year, l.month, l.day - 1) : DateTime(l.year, l.month, l.day);
    String dos(int n) => n.toString().padLeft(2, '0');
    return 'tele-${dia.year}-${dos(dia.month)}-${dos(dia.day)}';
  }

  static String _clave(String eventoId) => '$_prefijo$eventoId';

  /// El de [eventoId] si sigue vigente; si no, uno nuevo que queda guardado.
  static Future<String> delEvento(
    String eventoId, {
    DateTime? ahora,
    Random? azar,
  }) async {
    final cuando = ahora ?? DateTime.now();
    return await vigente(eventoId, ahora: cuando) ??
        await cambiar(eventoId, ahora: cuando, azar: azar);
  }

  /// El de [eventoId] si se sacó esta noche, sin sacar uno nuevo. Que haya
  /// uno quiere decir que la central se usó: al reabrir el programa vuelve
  /// sola (`CentralDeLaPuerta.reanudar`).
  static Future<String?> vigente(String eventoId, {DateTime? ahora}) async {
    final cuando = ahora ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final partes = prefs.getString(_clave(eventoId))?.split('|');
      if (partes != null && partes.length == 2) {
        final creado = DateTime.tryParse(partes[1]);
        if (creado != null &&
            RegExp(r'^\d{4}$').hasMatch(partes[0]) &&
            codigoVigente(creado, cuando)) {
          return partes[0];
        }
      }
    } catch (e) {
      debugPrint('CodigoCentral.vigente: $e');
    }
    return null;
  }

  // ── El salto a la Tele 2 (29-nov-2026) ─────────────────────────────────────

  static const _prefijoTele1 = 'central_puerta_codigos_de_la_tele1_v1_';

  /// La Tele 2 guarda **los códigos de la Tele 1** de la noche [noche] (el de los
  /// celulares y el del locutor), aparte de los suyos: si la Tele 1 se apaga y esta
  /// pasa a principal, prende su central con esos ([usarLosDeLaTele1]) y nadie
  /// vuelve a escanear. Guardados en la tele: aunque se reinicie, los tiene.
  static Future<void> guardarLosDeLaTele1(
    String noche, {
    required String codigo,
    String? codigoLocutor,
    DateTime? ahora,
  }) async {
    if (!RegExp(r'^\d{4}$').hasMatch(codigo)) return;
    final cuando = (ahora ?? DateTime.now()).toUtc().toIso8601String();
    final locutor = codigoLocutor != null && RegExp(r'^\d{4}$').hasMatch(codigoLocutor) ? codigoLocutor : '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefijoTele1$noche', '$codigo|$locutor|$cuando');
    } catch (e) {
      debugPrint('CodigoCentral.guardarLosDeLaTele1: $e');
    }
  }

  /// Al pasar a principal: los códigos de la Tele 1 de la noche [noche] pasan a ser los
  /// de esta tele (el de los celulares con la clave de la noche, el del locutor con
  /// `locutor_` adelante, como los lee la central). Devuelve si había.
  static Future<bool> usarLosDeLaTele1(String noche, {DateTime? ahora}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final partes = prefs.getString('$_prefijoTele1$noche')?.split('|');
      if (partes == null || partes.length != 3) return false;
      final creado = DateTime.tryParse(partes[2]);
      final cuando = ahora ?? DateTime.now();
      if (creado == null || !codigoVigente(creado, cuando)) return false;
      if (!RegExp(r'^\d{4}$').hasMatch(partes[0])) return false;
      final hora = cuando.toUtc().toIso8601String();
      await prefs.setString(_clave(noche), '${partes[0]}|$hora');
      if (RegExp(r'^\d{4}$').hasMatch(partes[1]) && partes[1] != partes[0]) {
        await prefs.setString(_clave('locutor_$noche'), '${partes[1]}|$hora');
      }
      return true;
    } catch (e) {
      debugPrint('CodigoCentral.usarLosDeLaTele1: $e');
      return false;
    }
  }

  /// Deja [codigo] como el de [clave], desde ahora (5-dic-2026): **el equipo que pasa de la
  /// central de Recepción a la de la tele** (o al revés) sigue con el código que ya tenían los
  /// celulares, y queda guardado por si se reinicia esa noche.
  static Future<void> poner(String clave, String codigo, {DateTime? ahora}) async {
    if (!RegExp(r'^\d{4}$').hasMatch(codigo)) return;
    final cuando = (ahora ?? DateTime.now()).toUtc().toIso8601String();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_clave(clave), '$codigo|$cuando');
    } catch (e) {
      debugPrint('CodigoCentral.poner: $e');
    }
  }

  /// Saca uno nuevo para [eventoId], distinto de [anterior]: los celulares que
  /// estaban conectados tienen que volver a escanear.
  static Future<String> cambiar(
    String eventoId, {
    String? anterior,
    DateTime? ahora,
    Random? azar,
  }) async {
    final sorteo = azar ?? Random.secure();
    var codigo = nuevoCodigo(sorteo);
    while (codigo == anterior) {
      codigo = nuevoCodigo(sorteo);
    }
    final cuando = (ahora ?? DateTime.now()).toUtc().toIso8601String();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_clave(eventoId), '$codigo|$cuando');
    } catch (e) {
      debugPrint('CodigoCentral.cambiar: $e');
    }
    return codigo;
  }
}
