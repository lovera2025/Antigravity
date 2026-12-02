import 'dart:math';

import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../datos/anulacion_entradas.dart';
import '../datos/venta_entradas.dart';
import 'lugares_de_la_familia.dart' show anulacionesPorVenta;
import 'numeros_de_entradas.dart';

/// Qué tan firme es una sugerencia.
enum GradoDeSugerencia {
  /// Las cuentas cierran justo: los números que faltan son exactamente los de
  /// esa venta, a esa hora.
  muyProbable,

  /// Lo anotado no está repetido con nada: lo más probable es que esté bien.
  comoEsta,

  /// Hay lugar para esos números, pero no cierra justo.
  posible,

  /// No hay ninguna pista: se dice el primer número libre y hay que mirar el
  /// talón.
  sinPista;

  String get texto => switch (this) {
        muyProbable => 'muy probable',
        comoEsta => 'está bien como está',
        posible => 'posible',
        sinPista => 'sin pista: mirá el talón',
      };
}

/// **Qué números tiene de verdad un renglón de una venta**, según las cuentas
/// (1-dic-2026, pedido del usuario: "que me haga la sugerencia más inteligente
/// posible, porque es complicado llevar la cuenta").
///
/// **Es una sugerencia, nunca se aplica sola**: el jefe mira el talón y
/// confirma en REVISAR Y CORREGIR. [porque] lo dice con palabras.
class SugerenciaDeNumeros {
  /// La venta que se sugiere corregir y cuál de sus renglones.
  final VentaEntradas venta;
  final int renglon;

  /// De qué talonario habría salido el papel, y con qué números.
  final TalonarioDeEntradas talonario;
  final List<TramoTalonario> tramos;
  final GradoDeSugerencia grado;
  final String porque;

  /// Para elegir entre dos: más alto, más firme.
  final int puntos;

  const SugerenciaDeNumeros({
    required this.venta,
    required this.renglon,
    required this.talonario,
    required this.tramos,
    required this.grado,
    required this.porque,
    required this.puntos,
  });
}

/// Un número que está en dos ventas del mismo talonario: un caso de REVISAR Y
/// CORREGIR.
class CasoRepetido {
  final TalonarioDeEntradas talonario;

  /// El primer número que comparten.
  final int numero;

  /// Las dos ventas, la más vieja primero.
  final VentaEntradas vieja;
  final VentaEntradas nueva;

  /// La sugerencia para cada una (por id de la venta): cuál conviene corregir
  /// lo dice [sugerida].
  final Map<String, SugerenciaDeNumeros> sugerencias;

  const CasoRepetido({
    required this.talonario,
    required this.numero,
    required this.vieja,
    required this.nueva,
    required this.sugerencias,
  });

  List<VentaEntradas> get ventas => [vieja, nueva];

  /// La venta que conviene corregir: la de la pista más firme; a igualdad, la
  /// más vieja (la nueva se vendió con el papel en la mano).
  SugerenciaDeNumeros? get sugerida {
    final a = sugerencias[vieja.id];
    final b = sugerencias[nueva.id];
    if (a == null) return b;
    if (b == null) return a;
    return b.puntos > a.puntos ? b : a;
  }
}

/// **REVISAR Y CORREGIR, sin pantalla**: los números de las ventas de una
/// fiesta que hay que revisar, con la sugerencia de cada uno, y los números
/// que nadie tiene anotados.
///
/// Los talonarios (regla del usuario, 1-dic-2026): **las anticipadas, uno por
/// fiesta** (lo vendido sin descuento y lo dado para rendir); **la entrada
/// bonificada, uno solo para todas las fiestas** (por eso mira también lo
/// vendido en las otras).
///
/// De dónde salen las sugerencias (lo que pasó de verdad: a una familia sin
/// descuento se le dio el papel del talonario de bonificados y quedó anotado el
/// número propuesto de las anticipadas):
/// 1. **el hueco justo**: en un talonario faltan exactamente las que lleva esa
///    venta, y las ventas de los dos lados del hueco son de antes y de después
///    de su hora;
/// 2. **la corrida**: pisa a una venta anterior y, empezando en el número que
///    le sigue, cierra justo con la venta siguiente;
/// 3. un hueco más grande alrededor de esa hora, o los números libres que
///    siguen a la venta anterior;
/// 4. sin pista: el primer número libre después de lo último anotado antes.
class RevisionDeNumeros {
  /// Los números que están en dos ventas, del más bajo al más alto (primero
  /// la bonificada, como en VENDER).
  final List<CasoRepetido> casos;

  /// Ventas que no están repetidas pero conviene mirar: una familia sin
  /// descuento, sin corregir, con un hueco justo en bonificados a su hora.
  final List<SugerenciaDeNumeros> paraMirar;

  /// Los números que nadie tiene anotados, por talonario: entre el primero y
  /// el último anotado.
  final Map<TalonarioDeEntradas, List<TramoTalonario>> huecos;

  final _Cuenta _cuenta;

  const RevisionDeNumeros._(this.casos, this.paraMirar, this.huecos, this._cuenta);

  /// Cuántas cosas hay para revisar.
  int get cuantos => casos.length + paraMirar.length;

  /// La fiesta que se revisa.
  String get eventoId => _cuenta.eventoId;

  /// [eventoId]: la fiesta que se mira. [ventas] y [anulaciones]: las suyas
  /// (cada venta, con su corrección puesta). [deOtras] y
  /// [anulacionesDeOtras]: lo vendido en las otras fiestas de la temporada.
  /// [reservados]: los números de las anticipadas que alguien tiene para
  /// rendir (`NumerosDeEntradas.ocupadosParaRendir`). [fiesta]: el nombre de la
  /// fiesta de una venta.
  factory RevisionDeNumeros.de({
    required String eventoId,
    required Iterable<VentaEntradas> ventas,
    required Iterable<AnulacionEntradas> anulaciones,
    Iterable<VentaEntradas> deOtras = const [],
    Iterable<AnulacionEntradas> anulacionesDeOtras = const [],
    Map<String, List<TramoTalonario>> reservados = const {},
    String Function(String eventoId)? fiesta,
  }) {
    final cuenta = _Cuenta(
      eventoId: eventoId,
      ventas: ventas,
      anulaciones: anulaciones,
      deOtras: deOtras,
      anulacionesDeOtras: anulacionesDeOtras,
      reservados: reservados,
      fiesta: fiesta ?? (_) => 'la fiesta',
    );
    final casos = cuenta.casos();
    final enCasos = {for (final c in casos) ...[c.vieja.id, c.nueva.id]};
    return RevisionDeNumeros._(
      casos,
      cuenta.paraMirar(salvo: enCasos),
      {
        for (final t in TalonarioDeEntradas.values)
          if (cuenta.huecos(t).isNotEmpty) t: cuenta.huecos(t),
      },
      cuenta,
    );
  }

  /// La sugerencia para el renglón [renglon] de [venta], para el editor (el
  /// jefe abre CORREGIR NÚMEROS de una venta cualquiera, o elige la otra del
  /// caso). Null si ese renglón no existe.
  SugerenciaDeNumeros? sugerenciaPara(VentaEntradas venta, int renglon) =>
      _cuenta.sugerir(venta, renglon);

  /// Cómo se nombra un talonario en REVISAR Y CORREGIR.
  /// El talonario en dos renglones, para que entre en un celular: arriba cuál
  /// es ([tituloDelTalonario]) y abajo, chico, de dónde ([detalleDelTalonario]).
  static String tituloDelTalonario(TalonarioDeEntradas t) =>
      t == TalonarioDeEntradas.bonificada ? 'Bonificados' : 'Anticipadas';

  static String detalleDelTalonario(TalonarioDeEntradas t, String fiesta) =>
      t == TalonarioDeEntradas.bonificada
          ? 'Uno solo, para todas las fiestas'
          : 'De $fiesta';
}

/// Una venta anotada en un talonario.
class _Anotada {
  final VentaEntradas venta;
  final List<TramoTalonario> tramos;
  final DateTime? hora;

  _Anotada(this.venta, this.tramos)
      : hora = DateTime.tryParse(venta.createdAt)?.toUtc();
}

class _Cuenta {
  final String eventoId;
  final String Function(String eventoId) fiesta;
  final List<VentaEntradas> _deAca;
  final List<VentaEntradas> _todas;
  final Map<String, AnulacionEntradas> _anuladas;
  final List<TramoTalonario> _reservados;

  _Cuenta({
    required this.eventoId,
    required Iterable<VentaEntradas> ventas,
    required Iterable<AnulacionEntradas> anulaciones,
    required Iterable<VentaEntradas> deOtras,
    required Iterable<AnulacionEntradas> anulacionesDeOtras,
    required Map<String, List<TramoTalonario>> reservados,
    required this.fiesta,
  })  : _deAca = [for (final v in ventas) if (v.eventoId == eventoId) v],
        _todas = [
          for (final v in ventas) if (v.eventoId == eventoId) v,
          for (final v in deOtras) if (v.eventoId != eventoId) v,
        ],
        _anuladas = anulacionesPorVenta([...anulaciones, ...anulacionesDeOtras]),
        _reservados = [for (final l in reservados.values) ...l];

  /// Una venta anulada **con** las entradas devueltas no ocupa números.
  bool _cuenta(VentaEntradas v) => !(_anuladas[v.id]?.devueltas ?? false);

  /// Lo anotado en [talonario], sin [salvo]: las anticipadas, de esta fiesta;
  /// la bonificada, de todas.
  List<_Anotada> _anotadas(TalonarioDeEntradas talonario, {String? salvo}) => [
        for (final v
            in talonario == TalonarioDeEntradas.bonificada ? _todas : _deAca)
          if (v.id != salvo && _cuenta(v))
            if (NumerosDeEntradas.deLaVenta(v, talonario).isNotEmpty)
              _Anotada(v, NumerosDeEntradas.deLaVenta(v, talonario)),
      ];

  /// Los tramos ocupados sin venta (lo dado para rendir, en las anticipadas).
  List<TramoTalonario> _sinVenta(TalonarioDeEntradas talonario) =>
      talonario == TalonarioDeEntradas.anticipadas ? _reservados : const [];

  static int _cantidad(List<TramoTalonario> t) =>
      t.fold(0, (s, x) => s + x.cantidad);

  static int? _enComun(List<TramoTalonario> a, List<TramoTalonario> b) {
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

  static bool _esAntes(_Anotada a, _Anotada b) {
    final ha = a.hora, hb = b.hora;
    if (ha != null && hb != null && ha != hb) return ha.isBefore(hb);
    return a.venta.id.compareTo(b.venta.id) < 0;
  }

  // ── Los huecos ───────────────────────────────────────────────────────────

  /// Los números de [talonario] que nadie tiene anotados, entre el primero y
  /// el último anotado, sin contar lo de la venta [salvo].
  List<TramoTalonario> huecos(TalonarioDeEntradas talonario, {String? salvo}) {
    final ocupados = [
      for (final a in _anotadas(talonario, salvo: salvo)) ...a.tramos,
      ..._sinVenta(talonario),
    ]..sort((a, b) => a.desde.compareTo(b.desde));
    final out = <TramoTalonario>[];
    int? hasta;
    for (final t in ocupados) {
      if (hasta != null && t.desde > hasta + 1) {
        out.add(TramoTalonario(hasta + 1, t.desde - 1));
      }
      if (hasta == null || t.hasta > hasta) hasta = t.hasta;
    }
    return out;
  }

  /// La venta anotada que tiene el número [n] en [talonario], sin [salvo].
  _Anotada? _laQueTiene(TalonarioDeEntradas talonario, int n, {String? salvo}) {
    for (final a in _anotadas(talonario, salvo: salvo)) {
      if (a.tramos.any((t) => t.desde <= n && n <= t.hasta)) return a;
    }
    return null;
  }

  bool _libre(TalonarioDeEntradas talonario, TramoTalonario t, {String? salvo}) {
    for (final a in _anotadas(talonario, salvo: salvo)) {
      if (a.tramos.any(t.seCruzaCon)) return false;
    }
    return !_sinVenta(talonario).any(t.seCruzaCon);
  }

  // ── Las palabras ─────────────────────────────────────────────────────────

  String _nombre(TalonarioDeEntradas t) => t == TalonarioDeEntradas.bonificada
      ? 'bonificados'
      : 'anticipadas de ${fiesta(eventoId)}';

  /// "las 19:03", o "las 19:03 del 30/11" si es de otro día que [contra].
  static String _hora(DateTime h, DateTime? contra) {
    final ar = ArTime.toAr(h);
    String dos(int n) => n.toString().padLeft(2, '0');
    final hora = 'las ${dos(ar.hour)}:${dos(ar.minute)}';
    if (contra == null) return hora;
    final c = ArTime.toAr(contra);
    final mismoDia = c.year == ar.year && c.month == ar.month && c.day == ar.day;
    return mismoDia ? hora : '$hora del ${dos(ar.day)}/${dos(ar.month)}';
  }

  // ── Las sugerencias ──────────────────────────────────────────────────────

  /// Los talonarios de donde pudo salir el papel del renglón [i] de [v]: uno
  /// con descuento, del de bonificados; uno sin descuento, del de anticipadas
  /// de su fiesta o, si es de una familia, del de bonificados (lo que pasó).
  /// De una venta de otra fiesta solo se conoce el de bonificados.
  List<TalonarioDeEntradas> _posibles(VentaEntradas v, int i) {
    final r = v.renglones[i];
    final deAca = v.eventoId == eventoId;
    if (r.tipo == TipoRenglonEntradas.lugar) return const [TalonarioDeEntradas.bonificada];
    return [
      if (deAca) TalonarioDeEntradas.anticipadas,
      if (v.contratoAlumnoId != null) TalonarioDeEntradas.bonificada,
    ];
  }

  /// La mejor sugerencia para el renglón [i] de [v]. Null si no existe ese
  /// renglón.
  SugerenciaDeNumeros? sugerir(VentaEntradas v, int i) {
    if (i < 0 || i >= v.renglones.length) return null;
    final n = v.renglones[i].cantidad;
    if (n < 1) return null;
    final hora = DateTime.tryParse(v.createdAt)?.toUtc();
    final suyo = NumerosDeEntradas.talonarioDelRenglon(v, i);
    final suyos = NumerosDeEntradas.delRenglon(v, i);
    final candidatas = <SugerenciaDeNumeros>[];

    for (final t in _posibles(v, i)) {
      // 1 y 3: los huecos de ese talonario, a su hora.
      for (final hueco in huecos(t, salvo: v.id)) {
        final abajo = _laQueTiene(t, hueco.desde - 1, salvo: v.id);
        final arriba = _laQueTiene(t, hueco.hasta + 1, salvo: v.id);
        if (abajo == null || arriba == null || hora == null) continue;
        final ha = abajo.hora, hb = arriba.hora;
        if (ha == null || hb == null) continue;
        // El hueco se hizo a su hora: lo de abajo es de antes y lo de arriba,
        // de después.
        if (ha.isAfter(hora) || hb.isBefore(hora)) continue;
        if (hueco.cantidad < n) continue;
        final justo = hueco.cantidad == n;
        final tramo = TramoTalonario(hueco.desde, hueco.desde + n - 1);
        final faltan = justo
            ? (n == 1
                ? 'falta justo 1 número, el ${hueco.desde}'
                : 'faltan justo $n números, del ${hueco.texto}')
            : 'faltan ${hueco.cantidad} números, del ${hueco.texto}';
        final entre = 'entre una venta de ${_hora(ha, hora)} '
            '(${TramoTalonario.legible(abajo.tramos)}) y otra de '
            '${_hora(hb, hora)} (${TramoTalonario.legible(arriba.tramos)})';
        candidatas.add(SugerenciaDeNumeros(
          venta: v,
          renglon: i,
          talonario: t,
          tramos: [tramo],
          grado: justo ? GradoDeSugerencia.muyProbable : GradoDeSugerencia.posible,
          porque: justo
              ? 'En el talonario de ${_nombre(t)} $faltan, $entre. Esta venta '
                  'es de ${_hora(hora, null)} y lleva $n.'
              : 'En el talonario de ${_nombre(t)} $faltan, $entre: pueden ser '
                  '${n == 1 ? 'el primero' : 'los primeros $n'}.',
          // El hueco justo de varias entradas es la pista más firme; el de una
          // sola puede ser casualidad.
          puntos: justo ? 100 + min(n, 20) : 40 + min(n, 20),
        ));
      }
    }

    // Lo que tiene anotado, si no está repetido con nada: está bien como está,
    // salvo que haya una pista firme (un hueco justo) de otra cosa.
    if (suyos.isNotEmpty &&
        _cantidad(suyos) == n &&
        suyos.every((t) => _libre(suyo, t, salvo: v.id))) {
      candidatas.add(SugerenciaDeNumeros(
        venta: v,
        renglon: i,
        talonario: suyo,
        tramos: suyos,
        grado: GradoDeSugerencia.comoEsta,
        porque: 'Lo anotado (${TramoTalonario.legible(suyos)} de ${_nombre(suyo)}) '
            'no está repetido con ninguna otra venta.',
        puntos: 70,
      ));
    }

    // 2: la corrida. En su talonario pisa a una venta anterior: sus números
    // empezarían en el que sigue al de esa venta.
    if (suyos.isNotEmpty) {
      final yo = _Anotada(v, suyos);
      _Anotada? pisada;
      for (final otra in _anotadas(suyo, salvo: v.id)) {
        if (_enComun(suyos, otra.tramos) == null) continue;
        if (!_esAntes(otra, yo)) continue;
        if (pisada == null || _esAntes(pisada, otra)) pisada = otra;
      }
      if (pisada != null) {
        final desde = pisada.tramos.map((t) => t.hasta).reduce(max) + 1;
        final tramo = TramoTalonario(desde, desde + n - 1);
        if (_libre(suyo, tramo, salvo: v.id)) {
          final sigue = _laQueTiene(suyo, tramo.hasta + 1, salvo: v.id);
          final cierra = sigue != null;
          candidatas.add(SugerenciaDeNumeros(
            venta: v,
            renglon: i,
            talonario: suyo,
            tramos: [tramo],
            grado: cierra ? GradoDeSugerencia.muyProbable : GradoDeSugerencia.posible,
            porque: cierra
                ? 'Empezando en el número que sigue al de la venta anterior '
                    '(${desde - 1}), ${n == 1 ? 'cierra' : 'sus $n cierran'} justo '
                    'con la venta siguiente (${TramoTalonario.legible(sigue.tramos)}).'
                : '${n == 1 ? 'El número que sigue' : 'Los $n números que siguen'} '
                    'al de la venta anterior (${desde - 1}) '
                    '${n == 1 ? 'está libre' : 'están libres'}.',
            puntos: cierra ? 85 + min(n, 20) : 30 + min(n, 20),
          ));
        }
      }
    }

    if (candidatas.isNotEmpty) {
      candidatas.sort((a, b) => b.puntos.compareTo(a.puntos));
      return candidatas.first;
    }

    // 4: sin pista. El primer libre después de lo último anotado antes de su
    // hora, en su talonario.
    var desde = 1;
    for (final a in _anotadas(suyo, salvo: v.id)) {
      final h = a.hora;
      if (hora != null && h != null && h.isAfter(hora)) continue;
      desde = max(desde, a.tramos.map((t) => t.hasta).reduce(max) + 1);
    }
    var tramo = TramoTalonario(desde, desde + n - 1);
    while (!_libre(suyo, tramo, salvo: v.id)) {
      tramo = TramoTalonario(tramo.desde + 1, tramo.hasta + 1);
    }
    return SugerenciaDeNumeros(
      venta: v,
      renglon: i,
      talonario: suyo,
      tramos: [tramo],
      grado: GradoDeSugerencia.sinPista,
      porque: 'No hay una pista clara. Después de lo último anotado antes de esa '
          'hora, el primero libre en ${_nombre(suyo)} es el ${tramo.desde}: mirá '
          'el talón.',
      puntos: 0,
    );
  }

  /// El renglón de [v] que tiene números en [talonario] (el primero).
  int? _renglonEn(VentaEntradas v, TalonarioDeEntradas talonario) {
    for (var i = 0; i < v.renglones.length; i++) {
      if (NumerosDeEntradas.talonarioDelRenglon(v, i) == talonario &&
          NumerosDeEntradas.delRenglon(v, i).isNotEmpty) {
        return i;
      }
    }
    // Una venta de antes, sin números por renglón: el primero de ese tipo.
    for (var i = 0; i < v.renglones.length; i++) {
      if (TalonarioDeEntradas.delRenglon(v.renglones[i]) == talonario) return i;
    }
    return null;
  }

  // ── Los casos ────────────────────────────────────────────────────────────

  List<CasoRepetido> casos() {
    final out = <CasoRepetido>[];
    for (final talonario in [
      TalonarioDeEntradas.bonificada,
      TalonarioDeEntradas.anticipadas,
    ]) {
      final anotadas = _anotadas(talonario);
      final deEsteTalonario = <CasoRepetido>[];
      for (var i = 0; i < anotadas.length; i++) {
        for (var j = i + 1; j < anotadas.length; j++) {
          final a = anotadas[i], b = anotadas[j];
          // Dos ventas de otras fiestas entre sí salen en la suya.
          if (a.venta.eventoId != eventoId && b.venta.eventoId != eventoId) continue;
          final n = _enComun(a.tramos, b.tramos);
          if (n == null) continue;
          final vieja = _esAntes(a, b) ? a.venta : b.venta;
          final nueva = identical(vieja, a.venta) ? b.venta : a.venta;
          final sugerencias = <String, SugerenciaDeNumeros>{};
          for (final v in [vieja, nueva]) {
            final r = _renglonEn(v, talonario);
            final s = r == null ? null : sugerir(v, r);
            if (s != null) sugerencias[v.id] = s;
          }
          deEsteTalonario.add(CasoRepetido(
            talonario: talonario,
            numero: n,
            vieja: vieja,
            nueva: nueva,
            sugerencias: sugerencias,
          ));
        }
      }
      deEsteTalonario.sort((a, b) => a.numero.compareTo(b.numero));
      out.addAll(deEsteTalonario);
    }
    return out;
  }

  /// Las ventas de esta fiesta a una familia, sin descuento y sin corregir,
  /// que tienen **un hueco justo en bonificados a su hora**: no están
  /// repetidas, pero es lo mismo que pasó en el caso del 13.
  List<SugerenciaDeNumeros> paraMirar({required Set<String> salvo}) {
    final out = <SugerenciaDeNumeros>[];
    for (final v in _deAca) {
      if (salvo.contains(v.id) || !_cuenta(v) || _anuladas.containsKey(v.id)) continue;
      if (v.correccion != null || v.contratoAlumnoId == null) continue;
      for (var i = 0; i < v.renglones.length; i++) {
        if (v.renglones[i].tipo != TipoRenglonEntradas.suelta) continue;
        final s = sugerir(v, i);
        if (s == null ||
            s.grado != GradoDeSugerencia.muyProbable ||
            s.talonario != TalonarioDeEntradas.bonificada) {
          continue;
        }
        out.add(s);
      }
    }
    out.sort((a, b) => a.venta.createdAt.compareTo(b.venta.createdAt));
    return out;
  }
}
