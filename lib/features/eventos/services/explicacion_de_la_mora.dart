import '../../../core/utils/ar_time.dart';
import '../../../models/contrato_alumno.dart';
import 'cobro_abono_acumulado.dart';
import 'concepto_pago_display.dart';
import 'mora_congelada.dart';
import 'mora_concepto_rotulo.dart';
import 'mora_cuota_calculator.dart';

/// Lo que el Estado de cuenta dice de la mora, debajo del total (9-dic-2026).
///
/// Salió de un reclamo: una familia tenía que mostrarle a la muni cómo funciona la mora y por qué le tocó la
/// que pagó. El papel lo explica con palabras simples, como lo explicaría la empresa, y con los números de esa
/// cuenta: cuándo vencía cada cuota y cuándo se terminó de pagar.
///
/// **No calcula la mora**: la cuenta sigue siendo la de [MoraCuotaCalculator], y acá solo se la explica. Lo que
/// se pagó y cuándo sale de los pagos (nunca de los campos del contrato): la cuota N queda completa el día en
/// que lo pagado del plan llega a N cuotas.
class ExplicacionDeLaMora {
  /// El 1 % diario que usa [MoraCuotaCalculator] (`porcentajeDiario: 1.0`). Una prueba compara las dos cuentas.
  static const double porcentajeDiario = 1.0;

  /// El valor de la cuota del plan, sin mesas ni sillas extra (sobre eso corre la mora).
  final double cuota;

  /// Lo que suma cada día de atraso de una cuota.
  final double porDia;

  /// Las cuotas del plan, de la primera a la última.
  final List<CuotaDeLaCuenta> cuotas;

  final double moraCobrada;
  final double moraPendiente;

  /// El contrato tiene mesa o sillas extra (esas no generan mora).
  final bool tieneExtras;

  /// La mora estuvo congelada alguna vez.
  final bool tuvoCongelada;

  /// Los días (de Argentina) en que se pagó mora.
  final List<DateTime> diasConMoraPagada;

  /// El día desde el que se mira (hoy, en Argentina).
  final DateTime hoy;

  const ExplicacionDeLaMora._({
    required this.cuota,
    required this.porDia,
    required this.cuotas,
    required this.moraCobrada,
    required this.moraPendiente,
    required this.tieneExtras,
    required this.tuvoCongelada,
    required this.diasConMoraPagada,
    required this.hoy,
  });

  /// La regla de la entrega parcial le tocó: una cuota que se pagó tarde, o que está vencida, recibió una parte
  /// antes de completarse.
  bool get leTocoLaEntregaParcial => cuotas.any(
        (c) => (c.conAtraso || c.vencidaSinCompletar(hoy)) && c.entregas.isNotEmpty,
      );

  /// La regla del mes saldado le tocó: alguna vez pagó mora mientras una cuota vencida seguía sin completar.
  bool get leTocoElMesSaldado => _diasDelMesSaldado.isNotEmpty;

  /// Los días en que se pagó mora con una cuota vencida que seguía sin completar después.
  List<DateTime> get _diasDelMesSaldado => [
        for (final d in diasConMoraPagada)
          if (cuotas.any((c) => c.vence.isBefore(d) && (c.completa == null || c.completa!.isAfter(d)))) d,
      ];

  /// De esos días, alguno completó una cuota: la cuenta ([MoraCuotaCalculator.postCobroTrackedOffset]) deja
  /// que la mora de las que siguen vencidas vuelva a contar desde el mes siguiente (`reinicia`).
  bool get leTocoVolverAContar =>
      _diasDelMesSaldado.any((d) => cuotas.any((c) => c.completa == d));

  /// De esos días, alguno no completó ninguna cuota: para la cuenta, las cuotas que ya estaban vencidas dejan
  /// de sumar mora (la eximición "permanente", `reinicia` en falso). El papel lo tiene que decir: si no, quien
  /// lo lea cuenta más días de los que se cobraron (revisión del 10-dic).
  bool get leTocoDejarDeContar =>
      _diasDelMesSaldado.any((d) => !cuotas.any((c) => c.completa == d));

  /// Solo se explica la mora de una cuenta que la tuvo: sin mora, el papel sale como siempre.
  bool get hayQueExplicar =>
      cuotas.isNotEmpty && (moraCobrada > 0.01 || moraPendiente > 0.01);

  static ExplicacionDeLaMora de({
    required ContratoAlumno alumno,
    required Iterable<Map<String, dynamic>> pagos,
    required double moraCobrada,
    required double moraPendiente,
    DateTime? hoyAr,
  }) {
    final ahora = hoyAr ?? ArTime.nowAr();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final cuota = MoraCuotaCalculator.cuotaBaseDe(alumno);
    final porDia = double.parse(
      interesSugeridoSimpleSobreMonto(
        cuota,
        porcentajeDiario: porcentajeDiario,
        diasMora: 1,
      ).toStringAsFixed(2),
    );
    final total = alumno.totalCuotas > 0 ? alumno.totalCuotas : 1;
    final inscripcion = alumno.createdAt != null ? ArTime.toAr(alumno.createdAt!) : hoy;

    final recorrido = _recorrerLoPagado(pagos, cuota, total);
    final cuotas = [
      for (var n = 1; n <= total; n++)
        CuotaDeLaCuenta(
          numero: n,
          vence: _soloElDia(MoraCuotaCalculator.vencimientoCuotaDesdeRegAr(inscripcion, n)),
          completa: recorrido.completas[n],
          entregas: [
            // Lo entregado el mismo día en que se completó no es "una parte": ese día se terminó de pagar.
            for (final d in recorrido.entregas[n] ?? const <DateTime>[])
              if (recorrido.completas[n] == null || d.isBefore(recorrido.completas[n]!)) d,
          ],
        ),
    ];

    final diasDeMora = <DateTime>{
      for (final p in pagos)
        if (((p['anulado'] as num?)?.toInt() ?? 0) == 0 && ConceptoPagoDisplay.esMora(p) && _fecha(p) != null)
          _soloElDia(ArTime.toAr(_fecha(p)!)),
    }.toList()
      ..sort();

    return ExplicacionDeLaMora._(
      cuota: cuota,
      porDia: porDia,
      cuotas: cuotas,
      moraCobrada: moraCobrada,
      moraPendiente: moraPendiente,
      tieneExtras: alumno.mesaExtraPrecio > 0.01 || alumno.sillasExtraPrecioTotal > 0.01,
      tuvoCongelada: !MoraCongelada.de(alumno.id).vacia,
      diasConMoraPagada: diasDeMora,
      hoy: hoy,
    );
  }

  /// Lo pagado del plan, en orden: el día (de Argentina) en que se completó cada cuota y los días en que
  /// recibió una parte sin completarse.
  static ({Map<int, DateTime> completas, Map<int, List<DateTime>> entregas}) _recorrerLoPagado(
    Iterable<Map<String, dynamic>> pagos,
    double cuota,
    int total,
  ) {
    final delPlan = [
      for (final p in pagos)
        if (pagoCuentaParaClaseCobro(p, CobroConceptoClase.base) && _fecha(p) != null) p,
    ]..sort((a, b) {
        final c = _fecha(a)!.compareTo(_fecha(b)!);
        if (c != 0) return c;
        return (a['created_at']?.toString() ?? '').compareTo(b['created_at']?.toString() ?? '');
      });
    final completas = <int, DateTime>{};
    final entregas = <int, List<DateTime>>{};
    if (cuota <= 0.01) return (completas: completas, entregas: entregas);
    const tol = kToleranciaCuotaPura;
    var acumulado = 0.0;
    for (final p in delPlan) {
      final antes = acumulado;
      final monto = (p['monto_gross'] as num?)?.toDouble() ?? (p['monto'] as num?)?.toDouble() ?? 0;
      acumulado += monto;
      final dia = _soloElDia(ArTime.toAr(_fecha(p)!));
      final hasta = ((acumulado + tol) / cuota).floor().clamp(0, total);
      for (var n = 1; n <= hasta; n++) {
        completas.putIfAbsent(n, () => dia);
      }
      // La cuota que este pago tocó sin completarla recibió una parte.
      if (monto > tol && hasta < total) {
        final n = hasta + 1;
        final empiezaEn = (n - 1) * cuota;
        if (acumulado > empiezaEn + tol && antes + tol < n * cuota) {
          final dias = entregas.putIfAbsent(n, () => []);
          if (!dias.contains(dia)) dias.add(dia);
        }
      }
    }
    return (completas: completas, entregas: entregas);
  }

  static DateTime? _fecha(Map<String, dynamic> p) {
    final f = p['fecha_pago']?.toString() ?? p['created_at']?.toString();
    return f == null ? null : DateTime.tryParse(f);
  }

  static DateTime _soloElDia(DateTime d) => DateTime(d.year, d.month, d.day);

  // ── Lo que dice el papel ──────────────────────────────────────────────────

  static const tituloComoSeCalcula = '¿CÓMO SE CALCULA LA MORA?';
  static const tituloPorQue = '¿POR QUÉ HUBO MORA EN ESTA CUENTA?';

  /// Los párrafos de "cómo se calcula", con los números de esta cuenta y solo las reglas que le tocaron.
  List<String> get comoSeCalcula {
    final primera = cuotas.first;
    final ultima = cuotas.last;
    final String fechas;
    if (cuotas.length == 1) {
      fechas = 'En esta cuenta, la cuota ${_venceOVencio(primera)} el ${_fechaLarga(primera.vence)}.';
    } else {
      fechas = 'En esta cuenta, la primera ${_venceOVencio(primera)} el '
          '${_fechaLarga(primera.vence)} y la última ${_venceOVencio(ultima)} el ${_fechaLarga(ultima.vence)}.';
    }
    // Sin repetir "cuota" en cada frase (pedido del usuario, 10-dic): se nombra una vez por párrafo y después
    // se sobreentiende.
    return [
      'Cada cuota vence el último día de su mes. $fechas',
      if (leTocoLaEntregaParcial)
        'Una cuota recién se considera paga cuando se completa. Si se entrega una parte, ese dinero se descuenta '
            'del saldo, pero sigue vencida y generando mora hasta que se termina de pagar'
            '${leTocoDejarDeContar ? ', salvo en el caso que se explica más abajo' : ''}.',
      [
        'La mora es del 1 % del valor de la cuota por cada día de atraso: sobre ${pesos(cuota)}, son '
            '${pesos(porDia)} por día. Se cuenta desde el día siguiente al vencimiento hasta que se completa.',
        if (tieneExtras) 'Las mesas y sillas extra no generan mora.',
        if (tuvoCongelada) 'Los días en que la mora estuvo congelada no se cuentan.',
      ].join(' '),
      if (leTocoElMesSaldado)
        [
          'Cuando se paga toda la mora que había hasta ese momento, el resto de ese mes ya no suma.',
          if (leTocoVolverAContar)
            'Si en ese mismo pago se completa una cuota, la mora de las que siguen pendientes vuelve a contar '
                'desde el primer día del mes siguiente.',
          if (leTocoDejarDeContar)
            leTocoVolverAContar
                ? 'Si no se completa ninguna, las que ya estaban vencidas dejan de sumar mora.'
                : 'Si en ese pago no se completa ninguna cuota, las que ya estaban vencidas dejan de sumar mora.',
        ].join(' '),
      'La mora se cobra aparte: por eso no forma parte del total abonado del plan.',
    ];
  }

  /// "Por qué hubo mora", un renglón por historia: las cuotas pagadas a tiempo, después qué pasó con cada una
  /// que se pagó tarde o está vencida (con sus entregas), las que todavía no vencieron y cuánta mora hubo.
  List<String> get porQue {
    final aTiempo = [for (final c in cuotas) if (c.aTiempo) c.numero];
    final porVencer = [for (final c in cuotas) if (c.porVencer(hoy)) c.numero];

    // La primera frase nombra la cuota ("La cuota 4", "Las cuotas 1, 2 y 3"); las que siguen, solo el número
    // ("La 5", "Las 6 y 7"): repetir "cuota" en cada renglón cansaba (pedido del usuario, 10-dic).
    var nombrada = false;
    String las(List<int> ns) {
      final corto = nombrada;
      nombrada = true;
      if (ns.length == 1) return corto ? 'La ${ns.first}' : 'La cuota ${ns.first}';
      return corto ? 'Las ${_lista(ns)}' : 'Las cuotas ${_lista(ns)}';
    }

    final frases = <String>[
      if (aTiempo.isNotEmpty)
        '${las(aTiempo)} ${aTiempo.length == 1 ? 'se pagó' : 'se pagaron'} a tiempo.',
      for (final g in _grupos()) _historia(g, las([for (final x in g) x.numero])),
      if (porVencer.isNotEmpty)
        '${las(porVencer)} todavía no ${porVencer.length == 1 ? 'venció' : 'vencieron'}.',
    ];
    final cobrada = moraCobrada > 0.01;
    final pendiente = moraPendiente > 0.01;
    if (cobrada && pendiente) {
      frases.add('Por esos días de atraso se cobraron ${pesos(moraCobrada)} de mora, y quedan '
          '${pesos(moraPendiente)} por abonar.');
    } else if (cobrada) {
      frases.add('Por esos días de atraso se cobraron ${pesos(moraCobrada)} de mora.');
    } else if (pendiente) {
      frases.add('Por esos días de atraso quedan ${pesos(moraPendiente)} de mora por abonar.');
    }
    return frases;
  }

  /// Qué pasó con cada cuota que se pagó tarde o está vencida. Las que se pagaron enteras el mismo día (o las
  /// vencidas sin nada pagado) van juntas en un renglón.
  List<List<CuotaDeLaCuenta>> _grupos() {
    final grupos = <List<CuotaDeLaCuenta>>[];
    for (final c in cuotas) {
      final atrasada = c.conAtraso || c.vencidaSinCompletar(hoy);
      if (!atrasada) continue;
      final previo = grupos.isEmpty ? null : grupos.last;
      final seJunta = previo != null &&
          c.entregas.isEmpty &&
          previo.last.entregas.isEmpty &&
          previo.last.numero == c.numero - 1 &&
          previo.last.completa == c.completa;
      if (seJunta) {
        previo.add(c);
      } else {
        grupos.add([c]);
      }
    }
    return grupos;
  }

  /// [quien]: "La cuota 4" o "La 4" (ver [porQue]).
  String _historia(List<CuotaDeLaCuenta> g, String quien) {
    final c = g.first;
    if (g.length > 1) {
      final vencian = _listaDeFechas([for (final x in g) x.vence]);
      return c.completa == null
          ? '$quien vencían $vencian, y todavía no se pagaron.'
          : '$quien vencían $vencian, y se pagaron el ${_dia(c.completa!)}.';
    }
    final vencia = '$quien vencía el ${_dia(c.vence)}';
    if (c.entregas.isEmpty) {
      return c.completa == null
          ? '$vencia y todavía no se pagó.'
          : '$vencia y se pagó el ${_dia(c.completa!)}.';
    }
    final cuando = _listaDeFechas(c.entregas);
    final partes = c.entregas.length == 1 ? 'se entregó una parte' : 'se entregaron partes';
    final inicio = '${cuando[0].toUpperCase()}${cuando.substring(1)}';
    return c.completa == null
        ? '$vencia. $inicio $partes, y todavía no está completa.'
        : '$vencia. $inicio $partes y se terminó de pagar el ${_dia(c.completa!)}.';
  }

  /// Todas las fechas que nombra la explicación caen en el mismo año: entonces el año no se repite.
  bool get _todoEnUnAnio => {
        for (final c in cuotas) ...[
          c.vence.year,
          if (c.completa != null) c.completa!.year,
          for (final d in c.entregas) d.year,
        ],
      }.length <= 1;

  /// "31 de julio", o "31 de julio de 2026" si la cuenta cruza de año.
  String _dia(DateTime d) => _todoEnUnAnio ? '${d.day} de ${_meses[d.month - 1]}' : _fechaLarga(d);

  /// "el 30 de septiembre y el 31 de octubre".
  String _listaDeFechas(List<DateTime> ds) {
    final partes = [for (final d in ds) 'el ${_dia(d)}'];
    if (partes.length == 1) return partes.first;
    return '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}';
  }

  /// La línea chica de un renglón de mora: a cuántos días de atraso corresponde, solo si el monto da justo.
  /// Si no da justo, null: no se explica lo que no se puede mostrar exacto.
  ///
  /// **Una mora cobrada en parte no lleva la línea**, aunque el monto dé un número justo de días: su concepto
  /// lleva "(parcial)" ([MoraConceptoRotulo.sufijoParcial]) y los días serían los de lo cobrado, no los del
  /// atraso (revisión del 10-dic). [partes]: los renglones en que se cobró la misma mora (un cobro mixto la
  /// parte en dos, uno por medio de pago); [monto] es lo que suman.
  String? lineaDeUnaMora(double monto, {String? concepto, int partes = 1}) {
    if (concepto != null && concepto.contains(MoraConceptoRotulo.sufijoParcial.trim())) return null;
    final dias = diasDeUnaMora(monto);
    if (dias == null) return null;
    final cuantas = concepto == null ? 0 : cuotasNombradas(concepto);
    final atraso = dias == 1 ? '1 día de atraso' : '$dias días de atraso';
    final sumando = cuantas >= 2 ? ' sumando las ${_cantidad(cuantas)} cuotas' : '';
    final inicio = partes >= 2 ? 'Entre los ${_cantidad(partes)} pagos, corresponde' : 'Corresponde';
    return '$inicio a $atraso$sumando, a ${pesos(porDia)} por día.';
  }

  /// La línea de cada renglón de [pagos] (por su posición; null en los que no la llevan).
  ///
  /// Una mora cobrada con dos medios de pago (un cobro mixto) queda en dos renglones con el mismo concepto y
  /// la misma hora: cada uno solo es una parte, y sus días no serían los del atraso (revisión del 10-dic). Se
  /// explica una sola vez, debajo del último, con lo que suman.
  List<String?> lineasDeLasMoras(List<Map<String, dynamic>> pagos) {
    final r = List<String?>.filled(pagos.length, null);
    if (!hayQueExplicar) return r;
    String concepto(Map<String, dynamic> p) =>
        (p['concepto_detallado'] as String?) ?? p['concepto']?.toString() ?? '';
    final grupos = <String, List<int>>{};
    for (var i = 0; i < pagos.length; i++) {
      final p = pagos[i];
      if (!ConceptoPagoDisplay.esMora(p) || ConceptoPagoDisplay.esAnulado(p)) continue;
      final cuando = p['fecha_pago']?.toString() ?? p['created_at']?.toString() ?? '';
      grupos.putIfAbsent('$cuando|${concepto(p)}', () => []).add(i);
    }
    for (final g in grupos.values) {
      final suma = g.fold(0.0, (s, i) => s + ((pagos[i]['monto'] as num?)?.toDouble() ?? 0));
      // "(parcial)" puede estar en el concepto guardado aunque el que se muestra no lo diga.
      final parcial = g.any((i) => (pagos[i]['concepto']?.toString() ?? '').contains(MoraConceptoRotulo.sufijoParcial.trim()));
      if (parcial) continue;
      r[g.last] = lineaDeUnaMora(suma, concepto: concepto(pagos[g.last]), partes: g.length);
    }
    return r;
  }

  /// Los días de atraso que da [monto], o null si no es un número justo de días.
  int? diasDeUnaMora(double monto) {
    if (porDia <= 0.009 || monto <= 0.009) return null;
    final dias = (monto / porDia).round();
    if (dias < 1) return null;
    // Cada cuota se redondea a centavos: con varias cuotas en un renglón puede
    // haber unos centavos de diferencia, nunca un día.
    if ((dias * porDia - monto).abs() > 0.05) return null;
    return dias;
  }

  /// Cuántas cuotas nombra el concepto de una mora ("Interés mora cuotas 5, 6, 7 (vto …)" da 3).
  static int cuotasNombradas(String concepto) {
    final m = RegExp(r'cuotas?\s+([\d,\sy]+)', caseSensitive: false).firstMatch(concepto);
    if (m == null) return 0;
    return RegExp(r'\d+').allMatches(m.group(1)!).length;
  }

  String _venceOVencio(CuotaDeLaCuenta c) => c.vence.isBefore(hoy) ? 'venció' : 'vence';

  static const _meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  static String _fechaLarga(DateTime d) => '${d.day} de ${_meses[d.month - 1]} de ${d.year}';

  /// "dd/mm/aaaa", para la tabla.
  static String fechaCorta(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _lista(List<int> ns) {
    if (ns.length == 1) return '${ns.first}';
    return '${ns.sublist(0, ns.length - 1).join(', ')} y ${ns.last}';
  }

  static const _numeros = ['', 'una', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez'];

  static String _cantidad(int n) => n < _numeros.length ? _numeros[n] : '$n';

  /// "$35.000" o "$333,33": en un párrafo, sin los ",00".
  static String pesos(double v) {
    final centavos = (v * 100).round();
    final enteros = (centavos ~/ 100).abs();
    final resto = (centavos % 100).abs();
    final miles = enteros.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    final signo = centavos < 0 ? '-' : '';
    return resto == 0 ? '$signo\$$miles' : '$signo\$$miles,${resto.toString().padLeft(2, '0')}';
  }
}

/// Una cuota del plan: cuándo vencía, si ya se completó qué día, y los días en que recibió una parte antes.
class CuotaDeLaCuenta {
  final int numero;
  final DateTime vence;
  final DateTime? completa;

  /// Los días (de Argentina) en que se entregó una parte, antes del día en que se completó.
  final List<DateTime> entregas;

  const CuotaDeLaCuenta({
    required this.numero,
    required this.vence,
    this.completa,
    this.entregas = const [],
  });

  bool get aTiempo => completa != null && !completa!.isAfter(vence);
  bool get conAtraso => completa != null && completa!.isAfter(vence);
  bool vencidaSinCompletar(DateTime hoy) => completa == null && hoy.isAfter(vence);
  bool porVencer(DateTime hoy) => completa == null && !hoy.isAfter(vence);

  /// Lo que dice la última columna de la tabla.
  String estado(DateTime hoy) {
    if (aTiempo) return 'A tiempo';
    if (conAtraso) return 'Con atraso';
    if (vencidaSinCompletar(hoy)) return 'Vencida';
    return 'Pendiente';
  }

  /// En rojo: lo que tuvo o tiene atraso.
  bool marcada(DateTime hoy) => conAtraso || vencidaSinCompletar(hoy);
}
