import 'package:flutter/foundation.dart';

// **Cuánto va la subida, y si avanza** (6-dic-2026, pedido del usuario: "dice por subir y
// no sé si avanza o quedó trabado").
//
// Una sola cuenta para todas las líneas que dicen lo que espera subir, y las palabras en
// un solo lugar. **Cuenta como subido solo lo que la nube confirmó** (`subirConfirmando`):
// lo que salió de la cola por otro motivo no suma. Sin pantalla ni base: se prueba sola
// (`test/avance_de_la_subida_test.dart`).

/// Una tanda de subida: arranca cuando hay algo por subir, crece si se suma algo y
/// termina (null) cuando no queda nada.
@immutable
class AvanceDeLaSubida {
  /// Las confirmaciones de la nube que ya se habían contado al empezar la tanda (el
  /// contador crece toda la sesión: `SyncQueue.confirmadasDe`).
  final int base;

  /// Lo que la nube confirmó en esta tanda.
  final int subidas;

  /// Lo que todavía espera subir.
  final int quedan;

  /// Desde cuándo no avanza: la última confirmación, el comienzo de la tanda o la vuelta
  /// de internet (el reloj de "no avanza" cuenta solo el tiempo con internet).
  final DateTime desde;

  /// Si la última cuenta fue con internet.
  final bool conInternet;

  const AvanceDeLaSubida({
    required this.base,
    required this.subidas,
    required this.quedan,
    required this.desde,
    required this.conInternet,
  });

  /// Cuánto tiempo con internet y sin ninguna confirmación es "no avanza". La subida se
  /// reintenta cada 30 s: son 6 vueltas sin que la nube tome nada.
  static const sinAvance = Duration(minutes: 3);

  /// La tanda: lo confirmado más lo que queda.
  int get total => subidas + quedan;

  /// Lo subido sobre el total, sin pasarse de 0 a 100.
  int get porcentaje => total <= 0 ? 100 : ((subidas * 100) ~/ total).clamp(0, 100);

  /// Si con internet pasaron [sinAvance] sin ninguna confirmación.
  bool noAvanza(DateTime ahora) => conInternet && ahora.difference(desde) >= sinAvance;

  /// La cuenta siguiente, con lo que queda ([quedan]), el contador de confirmaciones de la
  /// nube ([confirmadas], solo crece) y si hay internet. Null: no queda nada.
  static AvanceDeLaSubida? siguiente(
    AvanceDeLaSubida? antes, {
    required int quedan,
    required int confirmadas,
    required bool conInternet,
    required DateTime ahora,
  }) {
    if (quedan <= 0) return null;
    if (antes == null) {
      return AvanceDeLaSubida(
        base: confirmadas,
        subidas: 0,
        quedan: quedan,
        desde: ahora,
        conInternet: conInternet,
      );
    }
    final subidas = confirmadas - antes.base;
    final avanzo = subidas > antes.subidas;
    // Sin internet no corre el reloj; al volver, arranca de nuevo.
    final reloj = avanzo || !conInternet || !antes.conInternet;
    return AvanceDeLaSubida(
      base: antes.base,
      subidas: subidas < 0 ? 0 : subidas,
      quedan: quedan,
      desde: reloj ? ahora : antes.desde,
      conInternet: conInternet,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AvanceDeLaSubida &&
      other.base == base &&
      other.subidas == subidas &&
      other.quedan == quedan &&
      other.desde == desde &&
      other.conInternet == conInternet;

  @override
  int get hashCode => Object.hash(base, subidas, quedan, desde, conInternet);
}

/// Cómo se ve lo que dice la subida.
enum TonoDeLaSubida {
  /// Todo subido.
  bien,

  /// Subiendo.
  avanza,

  /// Esperando internet, o contando: no es un problema.
  espera,

  /// No avanza, la nube no aceptó algo, o no se pudo contar: hay que mirar.
  mal,
}

/// **Las palabras de la subida, en un solo lugar** (6-dic-2026):
///
/// | Cómo está | Qué dice |
/// |---|---|
/// | Con internet, subiendo | Subiendo 12 de 40 · 30 % |
/// | Con internet, 3 minutos sin ninguna confirmación | No avanza desde las 23:10 · quedan 28 |
/// | La nube no aceptó algo | La nube no aceptó 1 venta: hay que volver a entrar |
/// | Sin internet (o un wifi sin internet) | Sin internet · 40 por subir: se suben cuando vuelva |
/// | Nada por subir, comprobado | Todo subido · comprobado con la nube a las 23:41 |
/// | Nada por subir, sin internet | Sin internet · nada por subir |
/// | No se pudo contar | No se pudo contar lo que falta subir |
@immutable
class PalabrasDeLaSubida {
  final String texto;
  final TonoDeLaSubida tono;

  const PalabrasDeLaSubida(this.texto, this.tono);

  static const todoSubido = 'Todo subido';
  static const contando = 'Contando lo que falta subir…';
  static const noSePudoContar = 'No se pudo contar lo que falta subir';

  /// Lo que dice una tablet que le entregó todo a la central (10-dic-2026).
  static const nadaPorEntregar = 'Nada por entregar · lo sube la central';

  /// [quedan]: lo que espera subir (null: no se sabe). [rechazadas]: de eso, lo que la
  /// nube no aceptó, en palabras ("1 venta"), con su [motivo]. [porLaCentral]: lo subió
  /// la central. [comprobadoA]: la última vez que se comprobó con la nube que estaba todo.
  static PalabrasDeLaSubida de({
    required int? quedan,
    required AvanceDeLaSubida? avance,
    required bool conInternet,
    required DateTime ahora,
    bool noSePudo = false,
    String rechazadas = '',
    String? motivo,
    bool porLaCentral = false,
    DateTime? comprobadoA,
    bool entregado = false,
  }) {
    if (noSePudo) return const PalabrasDeLaSubida(noSePudoContar, TonoDeLaSubida.mal);
    if (quedan == null) return const PalabrasDeLaSubida(contando, TonoDeLaSubida.espera);
    if (quedan <= 0) {
      if (comprobadoA != null) {
        return PalabrasDeLaSubida(
          '$todoSubido · comprobado con la nube a las ${horaDe(comprobadoA)}',
          TonoDeLaSubida.bien,
        );
      }
      // **Lo entregó a la central y la nube todavía no lo confirmó** (10-dic-2026): nunca
      // "Todo subido". Lo sube la central; queda la marca hasta compararlo con la nube.
      if (entregado) return const PalabrasDeLaSubida(nadaPorEntregar, TonoDeLaSubida.bien);
      if (porLaCentral) return const PalabrasDeLaSubida('$todoSubido · por la central', TonoDeLaSubida.bien);
      // Sin internet y sin nada esperando: lo de siempre (7-nov).
      if (!conInternet) return const PalabrasDeLaSubida('Sin internet · nada por subir', TonoDeLaSubida.espera);
      return const PalabrasDeLaSubida(todoSubido, TonoDeLaSubida.bien);
    }
    if (rechazadas.isNotEmpty && conInternet) {
      return PalabrasDeLaSubida(
        'La nube no aceptó $rechazadas${motivo == null ? '' : ': $motivo'}',
        TonoDeLaSubida.mal,
      );
    }
    if (!conInternet) {
      return PalabrasDeLaSubida('Sin internet · $quedan por subir: se suben cuando vuelva', TonoDeLaSubida.espera);
    }
    final a = avance;
    if (a != null && a.noAvanza(ahora)) {
      return PalabrasDeLaSubida('No avanza desde las ${horaDe(a.desde)} · quedan $quedan', TonoDeLaSubida.mal);
    }
    final subidas = a?.subidas ?? 0;
    final total = a?.total ?? quedan;
    final porcentaje = a?.porcentaje ?? 0;
    return PalabrasDeLaSubida('Subiendo $subidas de $total · $porcentaje %', TonoDeLaSubida.avanza);
  }

  /// "23:10", en la hora de este equipo.
  static String horaDe(DateTime d) {
    String dos(int n) => n.toString().padLeft(2, '0');
    final l = d.toLocal();
    return '${dos(l.hour)}:${dos(l.minute)}';
  }

  @override
  bool operator ==(Object other) => other is PalabrasDeLaSubida && other.texto == texto && other.tono == tono;

  @override
  int get hashCode => Object.hash(texto, tono);

  @override
  String toString() => texto;
}
