import '../../../models/contrato_alumno.dart';
import '../../../models/entradas_retiro.dart';
import '../../../models/entrega_entradas.dart';
import 'entrega_por_partes.dart';
import 'retiro_entradas.dart';

/// Una entrega de generales que sigue en pie, para NÚMEROS DE LAS GENERALES
/// (6.9.9): a quién, cuándo, cuántas y qué números tiene hoy.
class GeneralesEntregadas {
  final String alumnoId;

  /// El egresado, como está cargado ("ACOSTA, LUCÍA"), sin "[BAJA]".
  final String familia;

  /// Cuándo se entregó.
  final DateTime hora;
  final int cantidad;

  /// Los números de hoy (con la última corrección, si tiene).
  final List<TramoTalonario> tramos;

  /// El renglón de la entrega; null si es la fila de `entradas_retiro` (las 8
  /// juntas de una 6.9.x).
  final String? renglonId;

  /// Quién la anotó.
  final String? anotadoPor;

  const GeneralesEntregadas({
    required this.alumnoId,
    required this.familia,
    required this.hora,
    required this.cantidad,
    this.tramos = const [],
    this.renglonId,
    this.anotadoPor,
  });

  /// Cómo se nombra esta entrega para decir qué números lleva: el renglón, o
  /// la fila del alumno.
  String get clave => renglonId ?? 'fila:$alumnoId';
}

/// Dónde empieza una entrega cuando el talonario saltó ahí (CAMBIAR en NÚMEROS
/// DE LAS GENERALES): [desde] y, si el talonario salta en el medio de la
/// entrega, [hasta1] y [desde2] (dos tramos, como en ENTREGAR).
class AjusteDeNumeros {
  final int desde;
  final int? hasta1;
  final int? desde2;

  const AjusteDeNumeros(this.desde, {this.hasta1, this.desde2});

  bool get dosTramos => hasta1 != null && desde2 != null;

  /// Los números de una entrega de [cantidad] que empieza acá, o null si no se
  /// entienden (un tramo al revés, o el primero más largo que la entrega).
  List<TramoTalonario>? tramosPara(int cantidad) {
    if (desde < 1 || cantidad <= 0) return null;
    if (!dosTramos) return [TramoTalonario(desde, desde + cantidad - 1)];
    final h1 = hasta1!, d2 = desde2!;
    if (h1 < desde || d2 < 1) return null;
    final resto = cantidad - (h1 - desde + 1);
    if (resto < 0) return null;
    if (resto == 0) return [TramoTalonario(desde, h1)];
    return [TramoTalonario(desde, h1), TramoTalonario(d2, d2 + resto - 1)];
  }

  @override
  bool operator ==(Object other) =>
      other is AjusteDeNumeros &&
      other.desde == desde &&
      other.hasta1 == hasta1 &&
      other.desde2 == desde2;

  @override
  int get hashCode => Object.hash(desde, hasta1, desde2);
}

/// Lo que dio el recálculo: los números de cada entrega, en el orden de la
/// lista, el próximo número del talonario y lo que está mal (null si nada).
class NumerosRecalculados {
  final List<List<TramoTalonario>> tramos;
  final int proximo;
  final String? error;

  const NumerosRecalculados({
    required this.tramos,
    required this.proximo,
    this.error,
  });
}

/// Cómo da el próximo número de la cuenta contra el que dice el papel.
enum ComoDaElPapel { coincide, faltan, sobran }

/// **NÚMEROS DE LAS GENERALES** (6.9.9, pedido del usuario el 30-nov-2026): en
/// la Técnica, la que entregaba empezó a numerar en el 100 y lo anotado quedó
/// corrido; después, una tanda quedó sin número. Se dice en qué número empezó
/// y las entregas se recalculan solas, en el orden en que se entregaron, cada
/// una con sus generales seguidas.
///
/// Todo es puro: sin pantalla ni base. Lo que se guarda lo hace
/// `EntregarParte.corregirNumeros`.
class NumerosDeLasGenerales {
  NumerosDeLasGenerales._();

  /// Las entregas de generales en pie de la fiesta, **de la primera a la
  /// última** (por la hora de la entrega; a la misma hora, por el nombre).
  /// [alumnos]: todos, también los de baja (lo que se les entregó, se
  /// entregó). Una entrega sin generales (una familia de 8 o más con cena) no
  /// está: no lleva números.
  static List<GeneralesEntregadas> entregas({
    required Iterable<ContratoAlumno> alumnos,
    required Map<String, EntradasRetiro> retiros,
    required Iterable<EntregaEntradas> renglones,
  }) {
    final porAlumno = EntregaEntradas.porAlumno(renglones);
    final out = <GeneralesEntregadas>[];
    for (final a in alumnos) {
      final g = EstadoDeLaEntrega.deAlumno(
        a,
        retiro: retiros[a.id],
        renglones: porAlumno[a.id] ?? const [],
      ).generales;
      if (!g.entregada || g.cantidad <= 0) continue;
      out.add(GeneralesEntregadas(
        alumnoId: a.id,
        familia: a.nombreAlumno.replaceAll('[BAJA]', '').trim(),
        hora: g.entregadaAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        cantidad: g.cantidad,
        tramos: g.tramos,
        renglonId: g.renglonId,
        anotadoPor: g.anotadoPor,
      ));
    }
    out.sort((x, y) {
      final c = x.hora.compareTo(y.hora);
      return c != 0 ? c : x.familia.compareTo(y.familia);
    });
    return out;
  }

  /// Cuántas generales hay en [orden].
  static int total(Iterable<GeneralesEntregadas> orden) =>
      orden.fold(0, (s, e) => s + e.cantidad);

  /// Los números de cada entrega de [orden], seguidos desde [desde]. Una
  /// entrega con su [ajustes] (por [GeneralesEntregadas.clave]) empieza donde
  /// dice el ajuste, y **las que siguen continúan desde ahí**.
  ///
  /// [NumerosRecalculados.error] dice lo primero que está mal: un número
  /// menor que 1, un ajuste que no se entiende, o dos entregas con el mismo
  /// número (con un ajuste, una puede pisar a otra).
  static NumerosRecalculados recalcular(
    List<GeneralesEntregadas> orden, {
    required int desde,
    Map<String, AjusteDeNumeros> ajustes = const {},
  }) {
    final tramos = <List<TramoTalonario>>[];
    var n = desde;
    String? error = desde < 1 ? 'Los números del talonario empiezan en 1.' : null;
    for (final e in orden) {
      final ajuste = ajustes[e.clave];
      List<TramoTalonario> estos;
      if (ajuste != null) {
        final t = ajuste.tramosPara(e.cantidad);
        if (t == null) {
          error ??= 'Los números de ${e.familia} no se entienden: revisá dónde '
              'empieza y dónde salta.';
          estos = [TramoTalonario(n, n + e.cantidad - 1)];
        } else {
          estos = t;
        }
      } else {
        estos = [TramoTalonario(n, n + e.cantidad - 1)];
      }
      tramos.add(estos);
      n = estos.last.hasta + 1;
    }
    error ??= repetidos(orden, tramos);
    return NumerosRecalculados(tramos: tramos, proximo: n, error: error);
  }

  /// Dos entregas con el mismo número, o null si no hay: "El 230 lo tienen
  /// PÉREZ, ANA y GÓMEZ, LUIS".
  static String? repetidos(
    List<GeneralesEntregadas> orden,
    List<List<TramoTalonario>> tramos,
  ) {
    for (var i = 0; i < orden.length; i++) {
      for (var j = i + 1; j < orden.length; j++) {
        for (final a in tramos[i]) {
          for (final b in tramos[j]) {
            if (a.seCruzaCon(b)) {
              final numero = a.desde > b.desde ? a.desde : b.desde;
              return 'El $numero lo tienen ${orden[i].familia} y '
                  '${orden[j].familia}.';
            }
          }
        }
      }
    }
    return null;
  }

  /// Dónde empieza la primera para que **la última termine justo antes del
  /// número que dice el papel** ([proximoDelPapel]), sin saltos.
  static int desdeElPapel(List<GeneralesEntregadas> orden, int proximoDelPapel) =>
      proximoDelPapel - total(orden);

  /// Cómo da [proximo] (el de la cuenta) contra el del papel, y por cuántos.
  static ({ComoDaElPapel como, int cuantos}) contraElPapel(
    int proximo,
    int proximoDelPapel,
  ) {
    final d = proximoDelPapel - proximo;
    if (d == 0) return (como: ComoDaElPapel.coincide, cuantos: 0);
    return d > 0
        ? (como: ComoDaElPapel.faltan, cuantos: d)
        : (como: ComoDaElPapel.sobran, cuantos: -d);
  }

  /// Las entregas de [orden] cuyos números cambian con [nuevos] (en el mismo
  /// orden), por su clave.
  static Map<String, List<TramoTalonario>> cambios(
    List<GeneralesEntregadas> orden,
    List<List<TramoTalonario>> nuevos,
  ) =>
      {
        for (var i = 0; i < orden.length; i++)
          if (TramoTalonario.aTexto(orden[i].tramos) != TramoTalonario.aTexto(nuevos[i]))
            orden[i].clave: nuevos[i],
      };

  /// Qué está mal en los números de [e] con lo demás de la fiesta ([deOtros],
  /// por familia), con la regla de siempre (`RetiroEntradas.errorTramos`).
  static String? errorDe(
    GeneralesEntregadas e,
    List<TramoTalonario> tramos,
    Map<String, List<TramoTalonario>> deOtros,
  ) =>
      RetiroEntradas.errorTramos(
        tramos: tramos,
        generales: e.cantidad,
        deOtros: deOtros,
      );
}
