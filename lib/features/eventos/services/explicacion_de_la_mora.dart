import '../../../core/utils/ar_time.dart';
import '../../../models/contrato_alumno.dart';
import 'cobro_abono_acumulado.dart';
import 'concepto_pago_display.dart';
import 'mora_congelada.dart';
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
  bool get leTocoElMesSaldado => diasConMoraPagada.any(
        (d) => cuotas.any((c) => c.vence.isBefore(d) && (c.completa == null || c.completa!.isAfter(d))),
      );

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
      fechas = 'En esta cuenta, la primera cuota ${_venceOVencio(primera)} el '
          '${_fechaLarga(primera.vence)} y la última ${_venceOVencio(ultima)} el ${_fechaLarga(ultima.vence)}.';
    }
    return [
      'Cada cuota vence el último día del mes que le corresponde. $fechas',
      if (leTocoLaEntregaParcial)
        'Una cuota se considera paga recién cuando se abona completa. Si se entrega una parte, ese dinero se '
            'descuenta del saldo, pero la cuota sigue vencida y sigue generando mora hasta que se termina de pagar.',
      [
        'La mora es del 1 % del valor de la cuota por cada día de atraso. Como la cuota es de ${pesos(cuota)}, '
            'son ${pesos(porDia)} por día. Se cuenta desde el día siguiente al vencimiento hasta el día en que '
            'la cuota queda completa.',
        if (tieneExtras) 'Las mesas y sillas extra no generan mora.',
        if (tuvoCongelada) 'Los días en que la mora estuvo congelada no se cuentan.',
      ].join(' '),
      if (leTocoElMesSaldado)
        'Cuando se paga toda la mora que había hasta ese momento, el resto de ese mes ya no suma. Si la cuota '
            'todavía no está completa, la mora vuelve a contar desde el primer día del mes siguiente.',
      'La mora se cobra aparte de las cuotas: por eso no forma parte del total abonado del plan.',
    ];
  }

  /// "Por qué hubo mora", un renglón por historia: las cuotas pagadas a tiempo, después qué pasó con cada una
  /// que se pagó tarde o está vencida (con sus entregas), las que todavía no vencieron y cuánta mora hubo.
  List<String> get porQue {
    final aTiempo = [for (final c in cuotas) if (c.aTiempo) c.numero];
    final porVencer = [for (final c in cuotas) if (c.porVencer(hoy)) c.numero];

    final frases = <String>[
      if (aTiempo.isNotEmpty)
        aTiempo.length == 1
            ? 'La cuota ${aTiempo.first} se pagó a tiempo.'
            : 'Las cuotas ${_lista(aTiempo)} se pagaron a tiempo.',
      ..._historias(),
      if (porVencer.isNotEmpty)
        porVencer.length == 1
            ? 'La cuota ${porVencer.first} todavía no venció.'
            : 'Las cuotas ${_lista(porVencer)} todavía no vencieron.',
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
  List<String> _historias() {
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
    return [for (final g in grupos) _historia(g)];
  }

  String _historia(List<CuotaDeLaCuenta> g) {
    final c = g.first;
    if (g.length > 1) {
      final vencian = _listaDeFechas([for (final x in g) x.vence]);
      final numeros = _lista([for (final x in g) x.numero]);
      return c.completa == null
          ? 'Las cuotas $numeros vencían $vencian, y todavía no se pagaron.'
          : 'Las cuotas $numeros vencían $vencian, y se pagaron el ${_dia(c.completa!)}.';
    }
    final vencia = 'La cuota ${c.numero} vencía el ${_dia(c.vence)}';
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
  /// Si no da justo (un pago parcial de la mora, por ejemplo), null: no se explica lo que no se puede mostrar
  /// exacto.
  String? lineaDeUnaMora(double monto, {String? concepto}) {
    final dias = diasDeUnaMora(monto);
    if (dias == null) return null;
    final cuantas = concepto == null ? 0 : cuotasNombradas(concepto);
    final atraso = dias == 1 ? '1 día de atraso' : '$dias días de atraso';
    final sumando = cuantas >= 2 ? ' sumando las ${_cantidad(cuantas)} cuotas' : '';
    return 'Corresponde a $atraso$sumando, a ${pesos(porDia)} por día.';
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
