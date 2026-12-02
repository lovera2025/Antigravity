import 'dart:math';

import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart';
import '../../eventos/services/retiro_entradas.dart';
import '../datos/anulacion_entradas.dart';
import '../datos/venta_entradas.dart';
import 'lugares_de_la_familia.dart';
import 'para_rendir.dart' show BloqueParaRendir;

/// Lo que se dice si falta el número del talonario: al vender (desde el
/// 22-nov-2026, pedido del usuario) y al dar entradas para rendir.
const kTalonarioObligatorio = 'Escribí el primer número del talonario: son obligatorios.';

/// Lo mismo para el casillero de la entrada bonificada (30-nov-2026).
const kTalonarioBonificadaObligatorio =
    'Escribí el primer número del talonario de la entrada bonificada: son obligatorios.';

/// Lo mismo para el de las anticipadas, cuando la venta lleva de los dos.
const kTalonarioAnticipadasObligatorio =
    'Escribí el primer número del talonario de las anticipadas: son obligatorios.';

/// Un número anotado dos veces **en el mismo talonario**: en dos ventas de las
/// anticipadas, en dos ventas de la entrada bonificada, o en dos entregas sin
/// cargo de antes (cuando las generales se entregaban con número). Pasa cuando
/// dos equipos venden o entregan sin internet: **no se puede evitar, se avisa
/// cuando se juntan.**
///
/// El mismo número en dos talonarios distintos no es un repetido (ver
/// [NumerosDeEntradas]).
class NumeroRepetido {
  /// El primer número que comparten.
  final int numero;

  /// A nombre de quién está cada uno.
  final String uno;
  final String otro;

  /// Si son dos entregas sin cargo y no dos ventas.
  final bool enEntregas;

  /// Si son dos ventas de la entrada bonificada y no de las anticipadas.
  final bool bonificada;

  const NumeroRepetido({
    required this.numero,
    required this.uno,
    required this.otro,
    this.enEntregas = false,
    this.bonificada = false,
  });

  /// "El 1043 está en dos ventas (A y B): revisar." Lo de las anticipadas
  /// dice lo de siempre (así no cambia un historial ya impreso); lo de la
  /// bonificada, "El 3 de la entrada bonificada está en dos ventas (A y B)".
  String get texto {
    final donde = enEntregas ? 'entregas' : 'ventas';
    final cual = bonificada ? '$numero de la entrada bonificada' : '$numero';
    if (uno == otro) return 'El $cual está en dos $donde de $uno: revisar.';
    return 'El $cual está en dos $donde ($uno y $otro): revisar.';
  }
}

/// Un número de las entradas para rendir que está también en una venta o en
/// otro bloque (21-nov-2026). Pasa cuando el jefe da sin internet, o cuando una
/// tablet que no conocía el bloque vende ese número: **no se puede evitar, se
/// avisa en PARA RENDIR cuando se juntan.**
class NumeroCruzado {
  /// El primer número que comparten.
  final int numero;

  /// El bloque y a quién se le dio.
  final String bloqueId;
  final String persona;

  /// El otro: el comprador de la venta, o a quién se le dio el otro bloque.
  final String otro;

  /// La venta, si el cruce es con una venta.
  final String? ventaId;

  /// El otro bloque, si el cruce es entre dos bloques.
  final String? otroBloqueId;

  const NumeroCruzado({
    required this.numero,
    required this.bloqueId,
    required this.persona,
    required this.otro,
    this.ventaId,
    this.otroBloqueId,
  });

  bool get conUnaVenta => otroBloqueId == null;

  String get texto {
    if (conUnaVenta) {
      return 'El $numero se le dio a $persona para rendir y también está en una '
          'venta a $otro: revisar.';
    }
    if (persona == otro) {
      return 'El $numero está dos veces en las que se le dieron a $persona para '
          'rendir: revisar.';
    }
    return 'El $numero se le dio para rendir a $persona y también a $otro: revisar.';
  }
}

/// Un número de lo que se está por vender que **figura en otra venta del mismo
/// talonario** (1-dic-2026). **No frena la venta**: el papel en la mano manda,
/// y lo anotado antes puede estar mal (el número venía propuesto y el papel
/// salió de otro talonario). VENDER lo avisa, pregunta "vender igual" y los dos
/// quedan para revisar; el jefe lo corrige.
class NumeroYaDado {
  /// El primer número que comparten.
  final int numero;

  /// A nombre de quién figura (con la fiesta, si es de otra: "X, en ROTONDA").
  final String aQuien;

  /// El tramo del otro donde está.
  final TramoTalonario tramo;

  final TalonarioDeEntradas talonario;

  const NumeroYaDado({
    required this.numero,
    required this.aQuien,
    required this.tramo,
    required this.talonario,
  });

  /// "El 13 figura dado a GOMEZ CARLA (13 al 21)."
  String get texto => 'El $numero figura dado a $aQuien (${tramo.texto}).';

  /// Lo que lo identifica: si cambia (otro número, otro dueño), lo aceptado
  /// antes ya no vale.
  String get firma => '${talonario.name}|$numero|$aQuien|${tramo.texto}';
}

/// La temporada de un talonario que es **de todas las fiestas** (el de la
/// entrada bonificada): **el año calendario de Argentina**. Las fiestas son a
/// fin de año y el talonario del año siguiente vuelve a empezar: lo vendido el
/// año pasado no ocupa números este año. El corte está acá, en un solo lugar.
class TemporadaDeEntradas {
  TemporadaDeEntradas._();

  /// El primer instante (UTC) de la temporada de [hoyAr] (un momento en el
  /// reloj de Argentina, `PrecioDeEntradas.hoyEnArgentina`).
  static DateTime desde(DateTime hoyAr) => ArTime.arToUtc(DateTime(hoyAr.year));

  /// Si algo anotado en [createdAt] es de la temporada de [hoyAr]. Lo que no
  /// tiene una fecha que se entienda cuenta: así ningún número queda libre de
  /// más.
  static bool esDeEsta(String? createdAt, DateTime hoyAr) {
    final m = DateTime.tryParse(createdAt ?? '');
    if (m == null) return true;
    return !m.toUtc().isBefore(desde(hoyAr));
  }
}

/// Los dos talonarios de lo que se vende (30-nov-2026, regla del usuario;
/// confirmada el 1-dic-2026):
/// - **las anticipadas, un talonario por fiesta**;
/// - **la entrada bonificada, un solo talonario para todas las fiestas** (por
///   eso sus ocupados y su número propuesto miran las ventas de todas, ver
///   [NumerosDeEntradas.ocupadosDeLaBonificada] y
///   [NumerosDeEntradas.siguienteDeLaBonificada]).
enum TalonarioDeEntradas {
  /// Todo lo que va **sin descuento**: lo de afuera, lo de "para rendir" y lo
  /// que una familia agregó después del sorteo (el renglón `suelta`).
  anticipadas,

  /// Lo que una familia compra **con descuento**: las entradas de la mesa
  /// adicional y de las sillas que tenía al sorteo (el renglón `lugar`).
  bonificada;

  /// El talonario de un renglón: lo decide su tipo, **nunca un descuento a
  /// mano** (una suelta con descuento a mano sigue siendo anticipada). Un tipo
  /// que esta versión no conoce va con las anticipadas, como hasta ahora.
  static TalonarioDeEntradas delRenglon(RenglonEntradas r) =>
      r.tipo == TipoRenglonEntradas.lugar ? bonificada : anticipadas;
}

/// Los números del talonario de las entradas. **Lo vendido son dos talonarios,
/// y cada uno se mira solo consigo mismo** (regla del usuario, 30-nov-2026:
/// VENDER no dejaba anotar el 1 de una mesa adicional porque el 1 "ya se vendió
/// a alguien de afuera"):
/// - **el de las anticipadas** ([TalonarioDeEntradas.anticipadas]): todo lo
///   que va sin descuento, a alguien de afuera o lo que una familia agregó
///   después del sorteo, y lo que alguien se lleva para rendir;
/// - **el de la entrada bonificada** ([TalonarioDeEntradas.bonificada]): lo
///   que una familia compra con descuento (la mesa adicional y las sillas que
///   tenía al sorteo).
///
/// Cada renglón de la venta trae sus números (`RenglonEntradas.numeros`), y
/// [deLaVenta] es **la única cuenta** que dice cuáles son de cada talonario;
/// `entradas_ventas.numeros` sigue con todos juntos, para las versiones de
/// antes y los papeles. **Un número de un talonario no frena el otro**: que no
/// vuelva una cuenta que los junte.
///
/// **Las generales sin cargo de la mesa principal no comparten talonario con
/// lo vendido**: ENTREGAR deja anotar sus números si vienen numeradas ("Vienen
/// con número", opcional; en la Técnica se usó), y se miran solo consigo mismos
/// ([ocupadosDeLaEntrega], [repetidosDeLaEntrega]). No frenan lo vendido ni lo
/// vendido las frena. (La 6.9.8 había sacado el tilde; la 6.9.9 lo volvió a
/// poner, pedido del usuario el 30-nov.)
///
/// **Las entradas para rendir son del talonario de las anticipadas** (21-nov):
/// los números de un bloque que alguien se llevó para vender por su cuenta
/// quedan reservados ([ocupadosParaRendir]) y VENDER no los vende
/// ([ocupadosAlVender]). La bonificada no los mira.
///
/// Los números se validan con las mismas reglas y las mismas palabras que la
/// entrega (`RetiroEntradas.errorTramos`).
class NumerosDeEntradas {
  NumerosDeEntradas._();

  /// Cómo se nombra al comprador de una venta anulada cuyas entradas no
  /// volvieron: esos números quedan anulados para siempre.
  static const sinDevolver = '(venta anulada, sin devolver)';

  /// Los números de [v] que son del [talonario].
  ///
  /// - Si algún renglón trae sus números (desde el 30-nov-2026), los de los
  ///   renglones de ese talonario.
  /// - Si no (una venta de antes), los de la venta, por el tipo de sus
  ///   renglones: todo `suelta` (o renglones ilegibles), anticipadas; todo
  ///   `lugar`, bonificada; **una venta de antes que mezcla los dos, en los
  ///   dos** (no se sabe cuál es cuál, y así ningún número queda libre de más).
  ///
  /// **Si el jefe corrigió sus números** (`VentaEntradas.correccion`, v87,
  /// 1-dic-2026), valen los de la corrección, **con el talonario que dice la
  /// corrección** (el papel de una suelta pudo salir del de bonificados): lo
  /// anotado al vender ya no ocupa nada.
  static List<TramoTalonario> deLaVenta(
    VentaEntradas v,
    TalonarioDeEntradas talonario,
  ) {
    final corregida = v.correccion;
    if (corregida != null) {
      return [
        for (final r in corregida.renglones)
          if (r.talonario == talonario.name) ...r.tramos,
      ];
    }
    if (v.renglones.any((r) => r.numeros != null)) {
      return [
        for (final r in v.renglones)
          if (TalonarioDeEntradas.delRenglon(r) == talonario)
            ...TramoTalonario.deTexto(r.numeros),
      ];
    }
    final tramos = TramoTalonario.deTexto(v.numeros);
    if (tramos.isEmpty) return const [];
    final hay = v.renglones.isEmpty
        ? {TalonarioDeEntradas.anticipadas}
        : {for (final r in v.renglones) TalonarioDeEntradas.delRenglon(r)};
    return hay.contains(talonario) ? tramos : const [];
  }

  /// Los números de [v] para leer, en pantalla y en papel: los de siempre
  /// ("1043 al 1058"); si la venta trae de los dos talonarios, cada uno con
  /// su nombre ("Bonificada 1 al 2 · Anticipadas 5 al 6"). Null sin números.
  /// [escribir] arma cada tramo (por defecto, `TramoTalonario.legible`).
  ///
  /// **Una venta corregida por el jefe dice siempre de qué talonario es y que
  /// está corregida** ("Bonificada 114 al 122 (corregido)"): el papel pudo
  /// salir de un talonario que no es el de su renglón.
  static String? legibleDeLaVenta(
    VentaEntradas v, {
    String Function(List<TramoTalonario>)? escribir,
  }) {
    final como = escribir ?? TramoTalonario.legible;
    if (estaCorregida(v)) {
      final bon = deLaVenta(v, TalonarioDeEntradas.bonificada);
      final ant = deLaVenta(v, TalonarioDeEntradas.anticipadas);
      if (bon.isEmpty && ant.isEmpty) return null;
      return '${[
        if (bon.isNotEmpty) 'Bonificada ${como(bon)}',
        if (ant.isNotEmpty) 'Anticipadas ${como(ant)}',
      ].join(' · ')} $corregido';
    }
    if (llevaDeLosDos(v)) {
      return 'Bonificada ${como(deLaVenta(v, TalonarioDeEntradas.bonificada))} · '
          'Anticipadas ${como(deLaVenta(v, TalonarioDeEntradas.anticipadas))}';
    }
    final todos = TramoTalonario.deTexto(v.numeros);
    return todos.isEmpty ? null : como(todos);
  }

  /// Cómo se marca, en pantalla y en papel, una venta con los números
  /// corregidos por el jefe.
  static const corregido = '(corregido)';

  /// Los números del renglón [i] de [v] **como se anotaron al vender**, sin
  /// mirar la corrección. Una venta de antes, de un solo renglón, los tiene
  /// todos juntos en la venta.
  static List<TramoTalonario> anotadosAlVender(VentaEntradas v, int i) {
    if (i < 0 || i >= v.renglones.length) return const [];
    final suyos = TramoTalonario.deTexto(v.renglones[i].numeros);
    if (suyos.isNotEmpty || v.renglones.length > 1) return suyos;
    return TramoTalonario.deTexto(v.numeros);
  }

  /// Si la corrección de [v] **cambia algo** de lo que se anotó al vender (un
  /// número o el talonario de algún renglón). Una corrección que deja todo
  /// igual es un "revisado: está bien": la venta se lee y se imprime como
  /// siempre, sin "(corregido)".
  static bool estaCorregida(VentaEntradas v) {
    final corregida = v.correccion;
    if (corregida == null) return false;
    for (var i = 0; i < v.renglones.length; i++) {
      if (talonarioDelRenglon(v, i) != TalonarioDeEntradas.delRenglon(v.renglones[i])) {
        return true;
      }
      final antes = TramoTalonario.aTexto(anotadosAlVender(v, i));
      final ahora = TramoTalonario.aTexto(delRenglon(v, i));
      if (antes != ahora) return true;
    }
    return false;
  }

  /// Todos los números de [v], de los dos talonarios juntos: los corregidos si
  /// el jefe la corrigió; si no, los que se anotaron al vender. Para quien solo
  /// los cuenta o los lista sin separar por talonario.
  static List<TramoTalonario> todosDeLaVenta(VentaEntradas v) {
    final corregida = v.correccion;
    if (corregida == null) return TramoTalonario.deTexto(v.numeros);
    return [for (final r in corregida.renglones) ...r.tramos];
  }

  /// Los números del renglón [i] de [v] (los corregidos, si el jefe la
  /// corrigió), sea cual sea su talonario. Vacío si ese renglón no trae los
  /// suyos (una venta de antes: los tiene la venta, todos juntos).
  static List<TramoTalonario> delRenglon(VentaEntradas v, int i) {
    final corregida = v.correccion;
    if (corregida != null) {
      return i < corregida.renglones.length ? corregida.renglones[i].tramos : const [];
    }
    return i < v.renglones.length
        ? TramoTalonario.deTexto(v.renglones[i].numeros)
        : const [];
  }

  /// El talonario del renglón [i] de [v]: el de la corrección, si el jefe la
  /// corrigió; si no, el de su tipo ([TalonarioDeEntradas.delRenglon]).
  static TalonarioDeEntradas talonarioDelRenglon(VentaEntradas v, int i) {
    final corregida = v.correccion;
    if (corregida != null && i < corregida.renglones.length) {
      return corregida.renglones[i].talonario == TalonarioDeEntradas.bonificada.name
          ? TalonarioDeEntradas.bonificada
          : TalonarioDeEntradas.anticipadas;
    }
    return TalonarioDeEntradas.delRenglon(v.renglones[i]);
  }

  /// Si [v] trae números de los dos talonarios, cada renglón con los suyos
  /// (una venta de familia con lo de la mesa adicional y lo agregado después).
  /// Una venta de antes, sin números por renglón, nunca: se lee como siempre.
  static bool llevaDeLosDos(VentaEntradas v) =>
      (v.correccion != null || v.renglones.any((r) => r.numeros != null)) &&
      deLaVenta(v, TalonarioDeEntradas.bonificada).isNotEmpty &&
      deLaVenta(v, TalonarioDeEntradas.anticipadas).isNotEmpty;

  /// A nombre de quién quedan [tramos] de [v], o null si no ocupan nada: sin
  /// números, o una venta anulada **con** las entradas devueltas.
  static String? _aNombreDe(
    VentaEntradas v,
    AnulacionEntradas? anulacion,
    List<TramoTalonario> tramos,
  ) {
    if (tramos.isEmpty) return null;
    if (anulacion == null) return v.compradorNombre;
    return anulacion.devueltas ? null : '${v.compradorNombre} $sinDevolver';
  }

  /// Los números del [talonario] que ya tienen dueño (comprador → tramos).
  /// [fiesta] dice el nombre de la fiesta de una venta, o null si es la de
  /// acá: con él, el dueño de una venta de otra fiesta va como "X, en ROTONDA".
  static Map<String, List<TramoTalonario>> _ocupados(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones,
    TalonarioDeEntradas talonario, {
    String? salvo,
    String? Function(String eventoId)? fiesta,
  }) {
    final anuladas = anulacionesPorVenta(anulaciones);
    final out = <String, List<TramoTalonario>>{};
    for (final v in ventas) {
      if (v.id == salvo) continue;
      final tramos = deLaVenta(v, talonario);
      final nombre = _aNombreDe(v, anuladas[v.id], tramos);
      if (nombre == null) continue;
      final donde = fiesta?.call(v.eventoId);
      out
          .putIfAbsent(donde == null ? nombre : '$nombre, en $donde', () => [])
          .addAll(tramos);
    }
    return out;
  }

  /// Los números de [tramos] que figuran en [ocupados] (lo que da
  /// [ocupadosDeLaVenta] u [ocupadosDeLaBonificada]), uno por dueño, del más
  /// bajo al más alto. **Solo dice**: VENDER avisa y pregunta, no frena
  /// (1-dic-2026). Un tramo mal escrito (al revés) no se mira: eso lo dice
  /// [error].
  static List<NumeroYaDado> yaDados({
    required List<TramoTalonario> tramos,
    required Map<String, List<TramoTalonario>> ocupados,
    required TalonarioDeEntradas talonario,
  }) {
    final out = <NumeroYaDado>[];
    for (final e in ocupados.entries) {
      NumeroYaDado? primero;
      for (final otro in e.value) {
        for (final t in tramos) {
          if (t.hasta < t.desde || !t.seCruzaCon(otro)) continue;
          final n = max(t.desde, otro.desde);
          if (primero == null || n < primero.numero) {
            primero = NumeroYaDado(
              numero: n,
              aQuien: e.key,
              tramo: otro,
              talonario: talonario,
            );
          }
        }
      }
      if (primero != null) out.add(primero);
    }
    out.sort((a, b) => a.numero.compareTo(b.numero));
    return out;
  }

  /// Los números de las anticipadas que ya tienen dueño (comprador → tramos).
  /// Cuentan los de una venta que cuenta y los de una **anulada sin
  /// devolver**; los de una anulada con las entradas devueltas vuelven a
  /// quedar libres. [salvo] es el id de una venta que no se mira.
  ///
  /// **No mira la entrada bonificada ni lo entregado sin cargo**: son otros
  /// talonarios.
  static Map<String, List<TramoTalonario>> ocupadosDeLaVenta(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    String? salvo,
  }) =>
      _ocupados(ventas, anulaciones, TalonarioDeEntradas.anticipadas, salvo: salvo);

  /// Los números de la entrada bonificada que ya tienen dueño (comprador →
  /// tramos), con las mismas reglas que [ocupadosDeLaVenta]. **Es el `deOtros`
  /// del casillero de la bonificada en VENDER**: no mira las anticipadas, ni
  /// lo que alguien tiene para rendir, ni lo entregado sin cargo.
  ///
  /// **La entrada bonificada es un solo talonario para todas las fiestas**
  /// (1-dic-2026): quien llama pasa las ventas de todas las de la temporada
  /// ([TemporadaDeEntradas]) y [fiesta], que da el nombre de la fiesta de una
  /// venta (null si es la de acá): el dueño va como "X, en ROTONDA".
  static Map<String, List<TramoTalonario>> ocupadosDeLaBonificada(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    String? salvo,
    String? Function(String eventoId)? fiesta,
  }) =>
      _ocupados(
        ventas,
        anulaciones,
        TalonarioDeEntradas.bonificada,
        salvo: salvo,
        fiesta: fiesta,
      );

  /// El número de la entrada bonificada que VENDER propone (1-dic-2026): **el
  /// que sigue a la última bonificada que se vendió, en cualquier fiesta**
  /// (es un solo talonario), o null si todavía no se vendió ninguna.
  ///
  /// "La última" es la venta más nueva (por su hora) con números de la
  /// bonificada, y de esa el más alto: **no el número más alto de todas**, que
  /// un 9001 mal escrito arruinaría la propuesta para siempre. No cuenta una
  /// anulada con las entradas devueltas.
  static int? siguienteDeLaBonificada(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones,
  ) {
    final anuladas = anulacionesPorVenta(anulaciones);
    VentaEntradas? ultima;
    List<TramoTalonario> susTramos = const [];
    for (final v in ventas) {
      final tramos = deLaVenta(v, TalonarioDeEntradas.bonificada);
      if (_aNombreDe(v, anuladas[v.id], tramos) == null) continue;
      if (ultima == null || v.createdAt.compareTo(ultima.createdAt) > 0) {
        ultima = v;
        susTramos = tramos;
      }
    }
    if (ultima == null) return null;
    return susTramos.map((t) => t.hasta).reduce(max) + 1;
  }

  /// Cómo se nombra a quien tiene números para rendir: "PÉREZ, JUAN, para
  /// rendir". Así VENDER y DAR dicen "El 1205 ya se le dio a PÉREZ, JUAN, para
  /// rendir (1201 al 1220)." con las palabras de siempre. Con una coma y no
  /// entre paréntesis (21-nov-2026): el tramo ya va entre paréntesis, y dos
  /// seguidos se leían mal.
  static const paraRendir = 'para rendir';

  /// Los números de las anticipadas que están en manos de alguien para rendir
  /// (nombre → tramos): los de cada bloque menos los que devolvió. **Lo
  /// vendido y lo que no volvió siguen ocupados**; un bloque anulado no ocupa
  /// nada (`BloqueParaRendir.numerosOcupados`). Dos bloques de la misma
  /// persona juntan sus números.
  static Map<String, List<TramoTalonario>> ocupadosParaRendir(
    Iterable<BloqueParaRendir> bloques,
  ) {
    final out = <String, List<TramoTalonario>>{};
    for (final b in bloques) {
      if (b.numerosOcupados.isEmpty) continue;
      out.putIfAbsent('${b.persona}, $paraRendir', () => []).addAll(b.numerosOcupados);
    }
    return out;
  }

  /// **El `deOtros` de VENDER y de DAR ENTRADAS PARA RENDIR**: todo lo del
  /// talonario de las anticipadas que ya tiene dueño, lo vendido
  /// ([ocupadosDeLaVenta]) y lo que está para rendir ([ocupadosParaRendir]).
  /// No mira lo entregado sin cargo: es el otro talonario.
  static Map<String, List<TramoTalonario>> ocupadosAlVender(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones,
    Iterable<BloqueParaRendir> bloques,
  ) {
    final out = ocupadosDeLaVenta(ventas, anulaciones);
    for (final e in ocupadosParaRendir(bloques).entries) {
      out.putIfAbsent(e.key, () => []).addAll(e.value);
    }
    return out;
  }

  /// El primer número desde [desde] (del 1 en adelante) que no tiene dueño en
  /// [ocupados], con lugar para [cantidad] seguidos. Lo usa VENDER al proponer
  /// el "del" (21-nov-2026): el que sigue al último de la caja puede ser de un
  /// bloque para rendir, y entonces propone el primero después.
  static int primeroLibreDesde(
    int desde,
    Map<String, List<TramoTalonario>> ocupados, {
    int cantidad = 1,
  }) {
    final tomados = [for (final l in ocupados.values) ...l];
    final largo = max(1, cantidad);
    var n = max(1, desde);
    while (true) {
      final pedido = TramoTalonario(n, n + largo - 1);
      final pisa = [
        for (final t in tomados)
          if (pedido.seCruzaCon(t)) t.hasta,
      ];
      if (pisa.isEmpty) return n;
      // Cada vuelta salta detrás de un tramo ocupado: termina siempre.
      n = pisa.reduce(max) + 1;
    }
  }

  /// Los números de los bloques para rendir que están también en una venta o
  /// en otro bloque, del más bajo al más alto. **Solo avisa** (en PARA
  /// RENDIR): nada se corrige solo. Cuenta lo mismo que frena VENDER: los
  /// números que el bloque todavía ocupa, y los de las anticipadas de una
  /// venta que cuenta o anulada sin devolver (la entrada bonificada es otro
  /// talonario: no se cruza).
  static List<NumeroCruzado> repetidosConParaRendir(
    Iterable<BloqueParaRendir> bloques,
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones,
  ) {
    final anuladas = anulacionesPorVenta(anulaciones);
    final vendidos = <({String id, String nombre, List<TramoTalonario> tramos})>[];
    for (final v in ventas) {
      final tramos = deLaVenta(v, TalonarioDeEntradas.anticipadas);
      final nombre = _aNombreDe(v, anuladas[v.id], tramos);
      if (nombre == null) continue;
      vendidos.add((id: v.id, nombre: nombre, tramos: tramos));
    }
    final conNumeros = [
      for (final b in bloques)
        if (b.numerosOcupados.isNotEmpty) b,
    ];

    final out = <NumeroCruzado>[];
    for (var i = 0; i < conNumeros.length; i++) {
      final b = conNumeros[i];
      for (final v in vendidos) {
        final n = _primeroEnComun(b.numerosOcupados, v.tramos);
        if (n == null) continue;
        out.add(NumeroCruzado(
          numero: n,
          bloqueId: b.id,
          persona: b.persona,
          otro: v.nombre,
          ventaId: v.id,
        ));
      }
      for (var j = i + 1; j < conNumeros.length; j++) {
        final otro = conNumeros[j];
        final n = _primeroEnComun(b.numerosOcupados, otro.numerosOcupados);
        if (n == null) continue;
        out.add(NumeroCruzado(
          numero: n,
          bloqueId: b.id,
          persona: b.persona,
          otro: otro.persona,
          otroBloqueId: otro.id,
        ));
      }
    }
    out.sort((a, b) => a.numero.compareTo(b.numero));
    return out;
  }

  /// Los números de las generales que ya se entregaron sin cargo (nombre →
  /// tramos). [entregados] llega armado: hoy, lo que da
  /// `RetiroEntradas.tramosDeOtros` sin el alumno que se está entregando.
  ///
  /// **Es el `deOtros` de la entrega**: no mira lo vendido (las anticipadas y
  /// la entrada bonificada). Devuelve una copia, sin los nombres que no tienen
  /// números.
  static Map<String, List<TramoTalonario>> ocupadosDeLaEntrega(
    Map<String, List<TramoTalonario>> entregados,
  ) =>
      {
        for (final e in entregados.entries)
          if (e.value.isNotEmpty) e.key: [...e.value],
      };

  /// El número del [talonario] que VENDER propone (20-nov-2026): **el que
  /// sigue al último que la caja [cajaId] anotó en ese talonario**, o null si
  /// esa caja todavía no vendió nada con números de ese talonario. Quien vende
  /// lo puede cambiar.
  ///
  /// "El último" es el de su venta más nueva con números de ese talonario (por
  /// el número del comprobante, que es de la caja), y de esa venta el más
  /// alto. No cuenta una venta anulada con las entradas devueltas: esos
  /// números volvieron al talonario y se pueden volver a vender. **Cada
  /// talonario sigue el suyo** (30-nov-2026): después del 500 de una
  /// bonificada, a alguien de afuera no se le propone el 501.
  static int? siguienteDeLaCaja(
    String cajaId,
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    TalonarioDeEntradas talonario = TalonarioDeEntradas.anticipadas,
  }) {
    final anuladas = anulacionesPorVenta(anulaciones);
    final deLaCaja = [
      for (final v in ventas)
        if (v.cajaEntradasId == cajaId) v,
    ]..sort((a, b) => b.numero.compareTo(a.numero));
    for (final v in deLaCaja) {
      final tramos = deLaVenta(v, talonario);
      if (_aNombreDe(v, anuladas[v.id], tramos) == null) continue;
      return tramos.map((t) => t.hasta).reduce(max) + 1;
    }
    return null;
  }

  /// Qué está mal en los números de una venta de [cantidad] entradas, o null
  /// si están bien. **Sin números no hay nada mal escrito**: que en una venta
  /// nueva son obligatorios lo dice `PedidoDeEntradas.falta`
  /// ([kTalonarioObligatorio], 22-nov-2026). [ocupados] es lo que da
  /// [ocupadosDeLaVenta] (o [ocupadosDeLaBonificada]). [cuales] nombra las
  /// entradas de ese talonario cuando la venta lleva de los dos
  /// ("bonificadas"): "Son 3 números y la venta lleva 2 entradas
  /// bonificadas."
  static String? error({
    required List<TramoTalonario> tramos,
    required int cantidad,
    Map<String, List<TramoTalonario>> ocupados = const {},
    String? cuales,
  }) {
    if (tramos.isEmpty) return null;
    if (cantidad < 1) return 'La venta no lleva entradas: sacá los números.';
    final bienEscritos = tramos.every((t) => t.desde >= 1 && t.hasta >= t.desde);
    if (bienEscritos) {
      final total = tramos.fold<int>(0, (s, t) => s + t.cantidad);
      if (total != cantidad) {
        final de = cuales == null ? '' : ' $cuales';
        return '${total == 1 ? 'Es 1 número' : 'Son $total números'} y la venta '
            'lleva ${cantidad == 1 ? '1 entrada' : '$cantidad entradas'}$de.';
      }
    }
    // Todo lo demás (al revés, pisados, ya dados a otro) lo dice la entrega,
    // con sus palabras.
    return RetiroEntradas.errorTramos(
      tramos: tramos,
      generales: cantidad,
      deOtros: ocupados,
    );
  }

  /// El número más bajo que está en [a] y en [b], o null si no comparten
  /// ninguno.
  static int? _primeroEnComun(List<TramoTalonario> a, List<TramoTalonario> b) {
    int? menor;
    for (final x in a) {
      for (final y in b) {
        if (!x.seCruzaCon(y)) continue;
        final n = max(x.desde, y.desde);
        if (menor == null || n < menor) menor = n;
      }
    }
    return menor;
  }

  /// Los números anotados en dos ventas **del mismo talonario** (las
  /// anticipadas, o la entrada bonificada), del más bajo al más alto. El
  /// mismo número en una anticipada y en una bonificada no es un repetido.
  /// **Solo avisa**: nada se corrige solo.
  ///
  /// **La entrada bonificada es un solo talonario para todas las fiestas**
  /// (1-dic-2026): con [bonificadasDeOtrasFiestas] (las ventas de las otras
  /// fiestas de la temporada, con sus [anulacionesDeOtrasFiestas]) también
  /// sale una bonificada de acá que está en una venta de otra fiesta, con su
  /// nombre ([fiesta]: "X, en ROTONDA"). Dos ventas de otras fiestas entre sí
  /// no se listan acá: salen en la suya.
  static List<NumeroRepetido> repetidosDeLaVenta(
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    Iterable<VentaEntradas> bonificadasDeOtrasFiestas = const [],
    Iterable<AnulacionEntradas> anulacionesDeOtrasFiestas = const [],
    String? Function(String eventoId)? fiesta,
  }) {
    final anuladas = anulacionesPorVenta(anulaciones);
    final out = <NumeroRepetido>[];
    for (final talonario in TalonarioDeEntradas.values) {
      final conNumeros = <({String nombre, List<TramoTalonario> tramos})>[];
      for (final v in ventas) {
        final tramos = deLaVenta(v, talonario);
        final nombre = _aNombreDe(v, anuladas[v.id], tramos);
        if (nombre == null) continue;
        conNumeros.add((nombre: nombre, tramos: tramos));
      }
      for (var i = 0; i < conNumeros.length; i++) {
        for (var j = i + 1; j < conNumeros.length; j++) {
          final n = _primeroEnComun(conNumeros[i].tramos, conNumeros[j].tramos);
          if (n == null) continue;
          out.add(NumeroRepetido(
            numero: n,
            uno: conNumeros[i].nombre,
            otro: conNumeros[j].nombre,
            bonificada: talonario == TalonarioDeEntradas.bonificada,
          ));
        }
      }
      if (talonario != TalonarioDeEntradas.bonificada) continue;
      final deAca = {for (final v in ventas) v.id};
      final deOtras = _ocupados(
        [
          for (final v in bonificadasDeOtrasFiestas)
            if (!deAca.contains(v.id)) v,
        ],
        anulacionesDeOtrasFiestas,
        talonario,
        fiesta: fiesta,
      );
      for (final uno in conNumeros) {
        for (final e in deOtras.entries) {
          final n = _primeroEnComun(uno.tramos, e.value);
          if (n == null) continue;
          out.add(NumeroRepetido(
            numero: n,
            uno: uno.nombre,
            otro: e.key,
            bonificada: true,
          ));
        }
      }
    }
    out.sort((a, b) => a.numero.compareTo(b.numero));
    return out;
  }

  /// Los números de las generales anotados en dos entregas sin cargo, del más
  /// bajo al más alto. [entregados] es nombre → tramos de **todas** las
  /// entregas vigentes (`RetiroEntradas.tramosDeOtros` con `salvo: ''`).
  /// **Solo avisa**: nada se corrige solo.
  ///
  /// Hasta la 6.9.2 no se miraba: dos entregas sin internet con los mismos
  /// números no se avisaban nunca. Como `tramosDeOtros` junta a los alumnos
  /// del mismo nombre, también se mira dentro de cada nombre: ahí, dos tramos
  /// que se pisan son dos entregas (una sola entrega no deja pisarlos).
  static List<NumeroRepetido> repetidosDeLaEntrega(
    Map<String, List<TramoTalonario>> entregados,
  ) {
    final conNumeros = [
      for (final e in entregados.entries)
        if (e.value.isNotEmpty) (nombre: e.key, tramos: e.value),
    ];

    final out = <NumeroRepetido>[];
    for (var i = 0; i < conNumeros.length; i++) {
      final (:nombre, :tramos) = conNumeros[i];
      int? dentro;
      for (var a = 0; a < tramos.length; a++) {
        for (var b = a + 1; b < tramos.length; b++) {
          if (!tramos[a].seCruzaCon(tramos[b])) continue;
          final n = max(tramos[a].desde, tramos[b].desde);
          if (dentro == null || n < dentro) dentro = n;
        }
      }
      if (dentro != null) {
        out.add(NumeroRepetido(
          numero: dentro,
          uno: nombre,
          otro: nombre,
          enEntregas: true,
        ));
      }
      for (var j = i + 1; j < conNumeros.length; j++) {
        final n = _primeroEnComun(tramos, conNumeros[j].tramos);
        if (n == null) continue;
        out.add(NumeroRepetido(
          numero: n,
          uno: nombre,
          otro: conNumeros[j].nombre,
          enEntregas: true,
        ));
      }
    }
    out.sort((a, b) => a.numero.compareTo(b.numero));
    return out;
  }
}
