import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// **La Tele 2 toma la lista sola** (29-nov-2026, pedido del usuario: esa noche no hay
/// nadie con el PIN, "el único jefe va a ser la misma tele").
///
/// La noche: se apaga la Tele 1. La Tele 2 lo nota y espera [espera] (3 minutos, para
/// que alguien la prenda de nuevo: si vuelve, todo vuelve solo y no pasa nada). Si no
/// vuelve, la Tele 2 pasa sola a principal y los celulares y el locutor se pasan solos
/// (`SaltoALaTele2`). Si la Tele 1 se prende después, ve que otra tomó la lista de su
/// escuela y se pone sola como Tele 2 ([OtraTeleTomoLaLista]): nunca quedan dos listas.
///
/// Solo una Tele 2 que **estuvo conectada** a la Tele 1 esa noche la toma sola: una que
/// recién arranca y todavía no la encontró no se adelanta.
class TomaLaLista {
  TomaLaLista._();

  static const espera = Duration(minutes: 3);

  /// Cuánto falta para tomar la lista, `Duration.zero` si ya, o null si no corresponde
  /// (conectada, o nunca se conectó a la Tele 1).
  static Duration? falta({
    required bool estuvoConectada,
    required bool conectada,
    required DateTime? sinLaTele1Desde,
    required DateTime ahora,
  }) {
    if (!estuvoConectada || conectada || sinLaTele1Desde == null) return null;
    final queda = espera - ahora.difference(sinLaTele1Desde);
    return queda.isNegative ? Duration.zero : queda;
  }

  /// "2:41".
  static String reloj(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// Lo que dice la Tele 2, chico, abajo a la izquierda.
  static String aviso(Duration falta) => falta == Duration.zero
      ? 'Tele 2 · sin la Tele 1: tomando la lista…'
      : 'Tele 2 · sin la Tele 1 · en ${reloj(falta)} esta tele toma la lista '
          '(si prenden la Tele 1, todo vuelve solo)';
}

/// **Otra tele ya tomó la lista de esta escuela** (29-nov-2026): lo ve la central de una
/// Tele 1 que se volvió a prender por el wifi (`tomo` en la respuesta de la búsqueda), y
/// la pantalla de la tele la pasa sola a Tele 2.
class OtraTeleTomoLaLista extends Notifier<bool> {
  @override
  bool build() => false;

  void vio() => state = true;

  void olvidar() => state = false;
}

final otraTeleTomoLaListaProvider = NotifierProvider<OtraTeleTomoLaLista, bool>(OtraTeleTomoLaLista.new);

/// **La Tele 1 de verdad estaba viva** (29-nov-2026): la ve la tele que tomó la lista (a esa
/// se le había cortado el wifi), le devuelve la lista y la pantalla la pasa a Tele 2.
final laTele1EstaVivaProvider = NotifierProvider<OtraTeleTomoLaLista, bool>(OtraTeleTomoLaLista.new);

/// **Lo que tomó esta tele, guardado** (29-nov-2026): si se reinicia esa noche, vuelve a tomar
/// la escuela de la Tele 1; la noche siguiente vuelve a ser la Tele 2 (si no, las dos teles
/// arrancaban como principales).
class TomaGuardada {
  TomaGuardada._();

  static const clave = 'tele_tomo_la_lista_v1';

  static Future<void> anotar(String noche, String escuela) async {
    try {
      await (await SharedPreferences.getInstance()).setString(clave, '$noche|$escuela');
    } catch (e) {
      debugPrint('TomaGuardada.anotar: $e');
    }
  }

  /// La noche y la escuela, o null.
  static Future<({String noche, String escuela})?> leer() async {
    try {
      final partes = (await SharedPreferences.getInstance()).getString(clave)?.split('|');
      if (partes == null || partes.length != 2 || partes[0].isEmpty || partes[1].length != 36) return null;
      return (noche: partes[0], escuela: partes[1]);
    } catch (_) {
      return null;
    }
  }

  static Future<void> borrar() async {
    try {
      await (await SharedPreferences.getInstance()).remove(clave);
    } catch (_) {}
  }
}
