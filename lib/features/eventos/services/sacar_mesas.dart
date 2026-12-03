import 'dart:math';

import '../../../models/contrato_alumno.dart';
import '../../barra/cuentas/pesos.dart';
import 'cobro_abono_acumulado.dart';
import 'edicion_de_alumno.dart' show BajaDeAdicional;
import 'mesas_extra_utils.dart';
import 'retiro_entradas.dart' show RetiroEntradas;
import 'salon_mesas.dart';

/// Sacar mesas y sillas del contrato de una familia, y devolver lo pagado de
/// más (6.9.13, decidido por el usuario el 3-dic-2026). **Cuenta pura**: recibe
/// cómo está todo y devuelve cómo quedaría, o por qué no se puede. La pantalla
/// es "Mesas y sillas del contrato", en Editar alumno, y el que guarda es
/// `sacar_mesas_de_la_app.dart`.
///
/// Las reglas del usuario:
/// - **la plata pagada de más se devuelve**;
/// - **sale de la caja donde entró, cada caja lo suyo**, nunca de la de hoy:
///   cada pedazo es un renglón en negativo de `pagos_contrato_alumno` con la
///   caja y la fecha del cobro que devuelve ([PedazoDeDevolucion]);
/// - las sillas extra pagadas van igual que las mesas.
///
/// **Lo que se devuelve es lo pagado de más**: lo pagado de esa clase (mesas o
/// sillas) que pasa lo que cuesta lo que queda. Lo pagado de las mesas se
/// reparte de la primera adicional a la última (como en la cuenta del alumno),
/// así que sacar una mesa paga cuando queda otra sin pagar no devuelve nada:
/// esa plata ya paga la que queda.
///
/// Todo sale de los pagos, nunca de los campos de la ficha
/// (`mesa_extra_pagado` y compañía pueden no coincidir).
class SacarMesas {
  SacarMesas._();

  /// El renglón de una devolución de mesa empieza así (la mora no lo toma por
  /// un pago: no dice "cuota", "abono", "entrega" ni "completada").
  static const conceptoMesa = 'Devolución Mesa Extra';
  static const conceptoSillas = 'Devolución Sillas extra';

  /// Si un renglón de pago es una devolución (6.9.13).
  static bool esDevolucion(Map<String, dynamic> pago) =>
      MesasExtraUtils.esConceptoDevolucion(pago['concepto']?.toString());

  /// Las filas de la sección, de arriba abajo: la principal, cada adicional,
  /// los números de más y las sillas extra. **Sin los pagos (null), ninguna**:
  /// la sección dice que no se pudieron leer y no deja sacar nada.
  static List<FilaDelContrato>? filas(ContextoDelContrato c) {
    final pagos = c.pagos;
    if (pagos == null) return null;
    final a = c.ficha;
    final numeros = SalonMesas.enOrdenDelContrato(a);
    final extra = SalonMesas.mesasExtra(a);
    final reparto = _repartoMesas(a, pagos);
    final out = <FilaDelContrato>[
      FilaDelContrato(
        tipo: TipoDeFila.principal,
        rotulo: numeros.isEmpty
            ? 'Principal · sin número'
            : 'Principal · mesa ${numeros.first}',
        mesa: numeros.isEmpty ? null : numeros.first,
        detalle: 'La mesa del contrato: no se saca.',
      ),
    ];
    for (var n = 1; n <= extra; n++) {
      final mesa = n < numeros.length ? numeros[n] : null;
      final pagado = n <= reparto.length ? reparto[n - 1] : 0.0;
      final precio = SalonMesas.precioUnitarioMesa(a) ?? 0;
      final r = sacarAdicional(c, n);
      out.add(FilaDelContrato(
        tipo: TipoDeFila.adicional,
        n: n,
        mesa: mesa,
        rotulo: 'Adicional $n · '
            '${mesa == null ? 'sin número' : 'mesa $mesa'} · '
            '${_textoPagado(pagado, precio, plural: false)}',
        detalle: r.sePuede ? r.resumen : null,
        porQueNo: r.problema,
        devolveria: r.sePuede ? r.devolver : 0,
      ));
    }
    for (var i = 1 + extra; i < numeros.length; i++) {
      final r = sacarNumeroDeMas(c, numeros[i]);
      out.add(FilaDelContrato(
        tipo: TipoDeFila.numeroDeMas,
        mesa: numeros[i],
        rotulo: 'Número de más · ${numeros[i]}',
        detalle: r.sePuede
            ? 'Está en su N° de mesa pero no en su contrato.'
            : null,
        porQueNo: r.problema,
      ));
    }
    final sillas = SalonMesas.sillasExtra(a);
    if (sillas > 0) {
      final r = sacarSillas(c, 1);
      out.add(FilaDelContrato(
        tipo: TipoDeFila.sillas,
        cantidad: sillas,
        rotulo: 'Sillas extra: $sillas · '
            '${_textoPagado(grossHistoricoClaseCobro(pagos, CobroConceptoClase.sillas), a.sillasExtraPrecioTotal, plural: sillas != 1)}',
        detalle: r.sePuede ? '${pesos(_unitarioSilla(a))} cada una.' : null,
        porQueNo: r.problema,
      ));
    }
    return out;
  }

  /// "pagada $70.000", "pagado $35.000 de $70.000", "sin pagos".
  static String _textoPagado(double pagado, double precio,
      {required bool plural}) {
    if (pagado <= 0.01) return 'sin pagos';
    if (precio > 0.01 && pagado >= precio - 0.01) {
      return '${plural ? 'pagadas' : 'pagada'} ${pesos(pagado)}';
    }
    return 'pagado ${pesos(pagado)} de ${pesos(precio)}';
  }

  /// Lo pagado de cada adicional, de la primera a la última (bruto).
  static List<double> _repartoMesas(
    ContratoAlumno a,
    Iterable<Map<String, dynamic>> pagos,
  ) {
    final extra = SalonMesas.mesasExtra(a);
    final unit = SalonMesas.precioUnitarioMesa(a);
    if (extra < 1 || unit == null) return const [];
    return [
      for (final m in MesasExtraUtils.repartirPagadoFifo(
        cantidad: extra,
        precioUnitario: unit,
        cuotasPlan: max(1, a.mesaExtraCuotas),
        pagadoTotal: max(0, grossHistoricoClaseCobro(pagos, CobroConceptoClase.mesa)),
      ))
        m.pagado,
    ];
  }

  static double _unitarioSilla(ContratoAlumno a) =>
      SalonMesas.precioUnitarioSilla(a) ?? 0;

  static double _r2(double v) => double.parse(v.toStringAsFixed(2));

  // ── Las tres cuentas ─────────────────────────────────────────────────────

  /// Sacar la adicional [n] (1 es la primera adicional): el contrato queda con
  /// una adicional menos y, si esa adicional tenía número, el número sale del
  /// N° de mesa. Lo pagado de más se devuelve.
  static SacarDelContrato sacarAdicional(ContextoDelContrato c, int n) {
    const que = QueSeSaca.adicional;
    final pagos = c.pagos;
    final a = c.ficha;
    if (pagos == null) return SacarDelContrato.noSePuede(que, _sinPagos);
    if (_faltaUnaDevolucion(c)) {
      return const SacarDelContrato.noSePuede(que, _devolucionSinBajar);
    }
    final extra = SalonMesas.mesasExtra(a);
    if (n < 1 || n > extra) {
      return const SacarDelContrato.noSePuede(
        que,
        'Ya no tiene esa mesa adicional en su contrato.',
      );
    }
    final unit = SalonMesas.precioUnitarioMesa(a);
    if (unit == null || unit <= 0.01) {
      return const SacarDelContrato.noSePuede(
        que,
        'Su mesa adicional no tiene precio: corregila en Editar alumno.',
      );
    }
    final numeros = SalonMesas.enOrdenDelContrato(a);
    final mesa = n < numeros.length ? numeros[n] : null;
    if (mesa != null && c.fijadas.contains(mesa)) {
      return const SacarDelContrato.noSePuede(
        que,
        'Está fijada en el plano: se suelta desde el PLANO.',
      );
    }
    final quedan = extra - 1;
    final sillas = SalonMesas.sillasExtra(a);
    final entran = SalonMesas.maxSillasExtraPara(1 + quedan);
    if (sillas > entran) {
      return SacarDelContrato.noSePuede(
        que,
        'Tiene $sillas sillas extra y con una mesa menos entran $entran: '
        'primero sacá ${sillas - entran} con SACAR SILLAS.',
      );
    }
    final baja = BajaDeAdicional.de(a, conPagos: true);
    final base = baja.editado;
    if (base == null) return SacarDelContrato.noSePuede(que, baja.problema!);

    final pagado = max(0.0, grossHistoricoClaseCobro(pagos, CobroConceptoClase.mesa));
    final devolverGross = _r2(min(unit, max(0.0, pagado - quedan * unit)));
    final pedazos = _pedazos(
      c,
      CobroConceptoClase.mesa,
      devolverGross,
    );
    if (pedazos == null) return const SacarDelContrato.noSePuede(que, _sinCobros);
    // El saldo, sin recortarlo antes de sumar lo devuelto: con la familia
    // debiendo, recortarlo en 0 dejaba un saldo de más.
    final editado = base.copyWith(
      saldoDeudor: _r2(max(
        0.0,
        a.saldoDeudor +
            (base.montoTotalPactado - a.montoTotalPactado) +
            devolverGross,
      )),
    );
    final restantes = [
      for (final x in numeros)
        if (x != mesa) x,
    ];
    return _comprobar(
      c,
      SacarDelContrato._(
        que: que,
        antes: a,
        editado: editado,
        adicional: n,
        mesaQueSale: mesa,
        numeroMesaNuevo: mesa == null
            ? null
            : MesasExtraUtils.formatearAsignacionMesas(restantes),
        cantidad: 1,
        pedazos: pedazos,
        pagadoDeLaClase: pagado,
      ),
    );
  }

  /// Sacar un número de mesa que no está en su contrato: solo cambia el N° de
  /// mesa. Ni el contrato ni la plata.
  static SacarDelContrato sacarNumeroDeMas(ContextoDelContrato c, int mesa) {
    const que = QueSeSaca.numeroDeMas;
    final a = c.ficha;
    final numeros = SalonMesas.enOrdenDelContrato(a);
    final i = numeros.indexOf(mesa);
    if (i < 0) {
      return SacarDelContrato.noSePuede(que, 'Ya no tiene la mesa $mesa.');
    }
    if (i < SalonMesas.mesas(a)) {
      return SacarDelContrato.noSePuede(
        que,
        'La mesa $mesa está en su contrato: no es un número de más.',
      );
    }
    if (c.fijadas.contains(mesa)) {
      return const SacarDelContrato.noSePuede(
        que,
        'Está fijada en el plano: se suelta desde el PLANO.',
      );
    }
    return SacarDelContrato._(
      que: que,
      antes: a,
      editado: a,
      mesaQueSale: mesa,
      numeroMesaNuevo: MesasExtraUtils.formatearAsignacionMesas([
        for (final x in numeros)
          if (x != mesa) x,
      ]),
      cantidad: 1,
      pedazos: const [],
      pagadoDeLaClase: 0,
    );
  }

  /// Sacar [cuantas] sillas extra. Lo pagado de más se devuelve.
  static SacarDelContrato sacarSillas(ContextoDelContrato c, int cuantas) {
    const que = QueSeSaca.sillas;
    final pagos = c.pagos;
    final a = c.ficha;
    if (pagos == null) return SacarDelContrato.noSePuede(que, _sinPagos);
    if (_faltaUnaDevolucion(c)) {
      return const SacarDelContrato.noSePuede(que, _devolucionSinBajar);
    }
    final sillas = SalonMesas.sillasExtra(a);
    if (sillas < 1) {
      return const SacarDelContrato.noSePuede(
        que,
        'Ya no tiene sillas extra en su contrato.',
      );
    }
    if (cuantas < 1 || cuantas > sillas) {
      return SacarDelContrato.noSePuede(
        que,
        sillas == 1
            ? 'Tiene una sola silla extra.'
            : 'Tiene $sillas sillas extra: se sacan de 1 a $sillas.',
      );
    }
    final unit = _unitarioSilla(a);
    final quedan = sillas - cuantas;
    final totalQueda = _r2(unit * quedan);
    final pagado =
        max(0.0, grossHistoricoClaseCobro(pagos, CobroConceptoClase.sillas));
    final devolverGross =
        _r2(min(unit * cuantas, max(0.0, pagado - totalQueda)));
    final pedazos = _pedazos(c, CobroConceptoClase.sillas, devolverGross);
    if (pedazos == null) return const SacarDelContrato.noSePuede(que, _sinCobros);
    final total = _r2(a.montoTotalPactado - a.sillasExtraPrecioTotal + totalQueda);
    final saldo = _r2(a.saldoDeudor + (total - a.montoTotalPactado) + devolverGross);
    final editado = a.copyWith(
      sillasExtraCantidad: quedan,
      sillasExtraPrecioTotal: totalQueda,
      montoTotalPactado: total,
      saldoDeudor: max(0.0, saldo),
    );
    return _comprobar(
      c,
      SacarDelContrato._(
        que: que,
        antes: a,
        editado: editado,
        cantidad: cuantas,
        pedazos: pedazos,
        pagadoDeLaClase: pagado,
      ),
    );
  }

  static const _sinPagos =
      'No se pudieron leer sus pagos: sin ellos no se sabe cuánto devolver.';
  static const _devolucionSinBajar =
      'Una devolución anterior todavía no bajó entera de la otra PC: probá en un '
      'momento.';

  /// Hay un renglón de devolución cuya fila de `devoluciones` todavía no está:
  /// sin ella no se sabe de qué cobro salió, y se podría devolver dos veces.
  static bool _faltaUnaDevolucion(ContextoDelContrato c) {
    final conocidos = c.renglonesDeDevolucion;
    if (conocidos == null) return false;
    return c.pagos!.any((p) =>
        esDevolucion(p) &&
        ((p['anulado'] as num?)?.toInt() ?? 0) == 0 &&
        !conocidos.contains(p['id']?.toString()));
  }
  static const _sinCobros =
      'No se encuentran los cobros de esa plata: revisá sus pagos antes de '
      'sacar.';

  /// Lo que se mira con la ficha como quedaría, igual para mesas y sillas:
  /// que entren sus personas, que no haya comprado más entradas de las que le
  /// quedan, y que la cuenta cierre con la devolución.
  static SacarDelContrato _comprobar(ContextoDelContrato c, SacarDelContrato s) {
    final editado = s.editado!;
    final que = s.que;
    final oc = SalonMesas.ocupacion(editado);
    if (!oc.entran) {
      return SacarDelContrato.noSePuede(
        que,
        'Sin ${que == QueSeSaca.sillas ? (s.cantidad == 1 ? 'esa silla' : 'esas sillas') : 'esa mesa'} '
        'no entran sus ${oc.personas} personas.',
      );
    }
    final quedanEntradas = RetiroEntradas.entradasDe(editado).aComprar;
    if (c.entradasCompradasAparte > quedanEntradas) {
      return SacarDelContrato.noSePuede(
        que,
        'Ya compró ${c.entradasCompradasAparte} entradas de sus lugares '
        'adicionales y sin ${que == QueSeSaca.sillas ? (s.cantidad == 1 ? 'esa silla' : 'esas sillas') : 'esta mesa'} '
        'le ${quedanEntradas == 1 ? 'queda 1' : 'quedan $quedanEntradas'}: '
        'primero anulá esa venta en VENTAS.',
      );
    }
    final pagos = [...c.pagos!, ...s.renglonesDePrueba()];
    if (que == QueSeSaca.adicional) {
      // Que la cantidad de mesas que dicen los pagos no vuelva a subir sola.
      final segunPagos = editado.mesaExtraPrecio <= 0.01
          ? 0
          : MesasExtraUtils.inferirCantidadMesasExtraContrato(
              editado.copyWith(mesasExtraEstadoRaw: const []),
              pagos: pagos,
            );
      if (segunPagos != SalonMesas.mesasExtra(editado)) {
        return SacarDelContrato.noSePuede(
          que,
          'Sus pagos de mesas no dicen bien de qué mesa es cada uno (entregas '
          'viejas o anotados en otra mesa): así la cuenta quedaría mal. Revisá '
          'sus pagos antes de sacar.',
        );
      }
    }
    final r = recalcularSaldoDesdePagos(
      montoTotalPactado: editado.montoTotalPactado,
      totalCuotas: editado.totalCuotas,
      mesaExtraPrecio: editado.mesaExtraPrecio,
      sillasExtraPrecioTotal: editado.sillasExtraPrecioTotal,
      precioUnitarioMesaExtra: editado.precioUnitarioMesaExtra,
      mesaExtraCuotas: editado.mesaExtraCuotas,
      mesaExtraCantidad: editado.mesaExtraCantidad,
      sillasExtraCuotas: editado.sillasExtraCuotas,
      pagos: pagos,
    );
    final pagadoTotal = r.totalRecaudado;
    if (pagadoTotal > editado.montoTotalPactado + 0.01) {
      return SacarDelContrato.noSePuede(
        que,
        'Lo que ya pagó pasa el total sin eso: revisá su cuenta antes de '
        'sacar.',
      );
    }
    return s;
  }

  /// Los pedazos de [gross] a devolver: se recorren los cobros de [clase] —
  /// primero los de la mesa de número más alto, y de cada una del más nuevo al
  /// más viejo— hasta juntar el monto. Cada pedazo, de la caja de su cobro.
  /// Null si los cobros no alcanzan.
  static List<PedazoDeDevolucion>? _pedazos(
    ContextoDelContrato c,
    CobroConceptoClase clase,
    double gross,
  ) {
    if (gross <= 0.004) return const [];
    final cobros = [
      for (final p in c.pagos!)
        if (pagoCuentaParaClaseCobro(p, clase) &&
            _gross(p) > 0.004 &&
            !esDevolucion(p))
          p,
    ]..sort((x, y) {
        if (clase == CobroConceptoClase.mesa) {
          final nx = MesasExtraUtils.mesaNumeroDesdeTexto(x['concepto']?.toString()) ?? 0;
          final ny = MesasExtraUtils.mesaNumeroDesdeTexto(y['concepto']?.toString()) ?? 0;
          if (nx != ny) return ny.compareTo(nx);
        }
        return _cuando(y).compareTo(_cuando(x));
      });
    var falta = gross;
    final out = <PedazoDeDevolucion>[];
    for (final p in cobros) {
      if (falta <= 0.004) break;
      final id = p['id']?.toString() ?? '';
      final disponible = _r2(_gross(p) - (c.yaDevuelto[id] ?? 0));
      if (disponible <= 0.004) continue;
      final g = _r2(min(disponible, falta));
      final neto = (p['monto'] as num?)?.toDouble() ?? _gross(p);
      final proporcion = _gross(p) > 0.004 ? neto / _gross(p) : 1.0;
      out.add(PedazoDeDevolucion(
        pagoId: id,
        sesionCajaId: (p['sesion_caja_id']?.toString().trim().isEmpty ?? true)
            ? null
            : p['sesion_caja_id'].toString().trim(),
        fechaCobro: (p['fecha_pago'] ?? p['created_at'])?.toString() ?? '',
        conceptoCobro: p['concepto']?.toString() ?? '',
        mesaDelCobro: clase == CobroConceptoClase.mesa
            ? MesasExtraUtils.mesaNumeroDesdeTexto(p['concepto']?.toString())
            : null,
        gross: g,
        monto: _r2(g * proporcion),
        medioCobro: p['medio_pago']?.toString(),
        clase: clase,
      ));
      falta = _r2(falta - g);
    }
    return falta > 0.004 ? null : out;
  }

  static double _gross(Map<String, dynamic> p) =>
      (p['monto_gross'] as num?)?.toDouble() ??
      (p['monto'] as num?)?.toDouble() ??
      0.0;

  static DateTime _cuando(Map<String, dynamic> p) =>
      DateTime.tryParse((p['created_at'] ?? p['fecha_pago'])?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);

  /// Si el − de Mesa Extra de Editar alumno tiene que mandar a la sección: la
  /// adicional que baja ([ahora]: cuántas se ven en el contador; baja la
  /// última) es de las guardadas y tiene número o pagos. Una que se sumó en la
  /// misma ficha y todavía no se guardó baja como siempre. Sin los pagos (la
  /// sección todavía los está leyendo), alcanza con que la ficha diga algo
  /// pagado de las mesas.
  static bool menosDeMesaVaPorSacar(
    ContratoAlumno a,
    Iterable<Map<String, dynamic>>? pagos, {
    required int ahora,
  }) {
    final extra = SalonMesas.mesasExtra(a);
    if (ahora < 1 || ahora > extra) return false;
    final numeros = SalonMesas.enOrdenDelContrato(a);
    if (ahora < numeros.length) return true;
    if (pagos == null) return a.mesaExtraPagado > 0.01;
    final reparto = _repartoMesas(a, pagos);
    return ahora <= reparto.length && reparto[ahora - 1] > 0.01;
  }

  /// Si el − de Sillas Extras tiene que mandar a la sección: la silla que baja
  /// ([ahora]: cuántas se ven en el contador) es de las guardadas y tiene algo
  /// pagado. Sin los pagos, alcanza con que la ficha diga algo pagado.
  static bool menosDeSillaVaPorSacar(
    ContratoAlumno a,
    Iterable<Map<String, dynamic>>? pagos, {
    required int ahora,
  }) {
    final sillas = SalonMesas.sillasExtra(a);
    if (ahora < 1 || ahora > sillas) return false;
    if (pagos == null) return a.sillasExtraPagado > 0.01;
    final pagado = grossHistoricoClaseCobro(pagos, CobroConceptoClase.sillas);
    return pagado > _unitarioSilla(a) * (ahora - 1) + 0.01;
  }
}

/// Lo que [SacarMesas] necesita saber de una familia.
class ContextoDelContrato {
  /// Su ficha, como está hoy.
  final ContratoAlumno ficha;

  /// Sus pagos (filas de `pagos_contrato_alumno`). Null: no se pudieron leer.
  final List<Map<String, dynamic>>? pagos;

  /// Lo ya devuelto de cada cobro (id del cobro → bruto), de la tabla
  /// `devoluciones`: un cobro no se devuelve dos veces.
  final Map<String, double> yaDevuelto;

  /// Las mesas fijadas para ella en el plano: esas se sueltan desde el PLANO.
  final Set<int> fijadas;

  /// Los renglones en negativo que tienen su fila en `devoluciones`. Si hay un
  /// renglón de devolución que no está acá, la fila todavía no bajó de la otra
  /// PC y no se saca. Null: no se mira (las cuentas que no guardan).
  final Set<String>? renglonesDeDevolucion;

  /// Las entradas de sus lugares adicionales que ya compró (con y sin
  /// descuento), en ventas que cuentan.
  final int entradasCompradasAparte;

  const ContextoDelContrato({
    required this.ficha,
    required this.pagos,
    this.yaDevuelto = const {},
    this.fijadas = const {},
    this.entradasCompradasAparte = 0,
    this.renglonesDeDevolucion,
  });
}

enum TipoDeFila { principal, adicional, numeroDeMas, sillas }

/// Un renglón de la sección "Mesas y sillas del contrato".
class FilaDelContrato {
  final TipoDeFila tipo;
  final String rotulo;

  /// Lo que se dice debajo, en gris. Null si no se puede ([porQueNo]).
  final String? detalle;

  /// Por qué no se saca. Null si se puede (la principal no se saca nunca y
  /// tampoco tiene botón).
  final String? porQueNo;

  /// La adicional (1, 2…).
  final int? n;
  final int? mesa;

  /// Las sillas extra que tiene.
  final int? cantidad;

  /// Lo que se devolvería sacándola (la plata). Cero: se saca sin devolver.
  final double devolveria;

  const FilaDelContrato({
    required this.tipo,
    required this.rotulo,
    this.detalle,
    this.porQueNo,
    this.n,
    this.mesa,
    this.cantidad,
    this.devolveria = 0,
  });

  bool get seSaca => tipo != TipoDeFila.principal && porQueNo == null;
}

enum QueSeSaca { adicional, numeroDeMas, sillas }

/// Un pedazo de la devolución: lo que sale de un cobro, en la caja de ese
/// cobro.
class PedazoDeDevolucion {
  /// El cobro que se devuelve.
  final String pagoId;

  /// Su caja. Null: un cobro viejo, de antes de las cajas.
  final String? sesionCajaId;

  /// Su fecha (`fecha_pago`): el renglón en negativo va con esta, así Finanzas
  /// lo resta de aquel día y el de hoy no cambia.
  final String fechaCobro;
  final String conceptoCobro;

  /// El número de "Mesa Extra N" del cobro, si lo dice.
  final int? mesaDelCobro;

  /// Lo que baja de lo pagado (bruto, como `monto_gross`).
  final double gross;

  /// La plata que se devuelve (como `monto`): lo que entró a la caja.
  final double monto;
  final String? medioCobro;
  final CobroConceptoClase clase;

  const PedazoDeDevolucion({
    required this.pagoId,
    required this.sesionCajaId,
    required this.fechaCobro,
    required this.conceptoCobro,
    required this.mesaDelCobro,
    required this.gross,
    required this.monto,
    required this.medioCobro,
    required this.clase,
  });

  /// El concepto del renglón en negativo: "Devolución Mesa Extra 2",
  /// "Devolución Mesa Extra" (un cobro sin número) o "Devolución Sillas
  /// extra".
  String get concepto => clase == CobroConceptoClase.sillas
      ? SacarMesas.conceptoSillas
      : mesaDelCobro == null
          ? SacarMesas.conceptoMesa
          : '${SacarMesas.conceptoMesa} $mesaDelCobro';

  bool esIgualA(PedazoDeDevolucion o) =>
      pagoId == o.pagoId &&
      sesionCajaId == o.sesionCajaId &&
      (gross - o.gross).abs() < 0.005 &&
      (monto - o.monto).abs() < 0.005;
}

/// Lo que se va a hacer, ya calculado, o por qué no se puede.
class SacarDelContrato {
  final QueSeSaca que;
  final String? problema;
  final ContratoAlumno? antes;

  /// La ficha como queda (antes de rehacer la cuenta desde los pagos).
  final ContratoAlumno? editado;

  /// La adicional que se saca (1, 2…), con [QueSeSaca.adicional].
  final int? adicional;

  /// El número que sale del N° de mesa. Null: ninguno.
  final int? mesaQueSale;

  /// El N° de mesa como queda, con [mesaQueSale]. Vacío: sin mesa.
  final String? numeroMesaNuevo;

  /// 1 mesa, o cuántas sillas.
  final int cantidad;
  final List<PedazoDeDevolucion> pedazos;

  /// Lo pagado de la clase antes de sacar (bruto).
  final double pagadoDeLaClase;

  const SacarDelContrato._({
    required this.que,
    required this.antes,
    required this.editado,
    this.adicional,
    this.mesaQueSale,
    this.numeroMesaNuevo,
    required this.cantidad,
    required this.pedazos,
    required this.pagadoDeLaClase,
  }) : problema = null;

  const SacarDelContrato.noSePuede(this.que, String this.problema)
      : antes = null,
        editado = null,
        adicional = null,
        mesaQueSale = null,
        numeroMesaNuevo = null,
        cantidad = 0,
        pedazos = const [],
        pagadoDeLaClase = 0;

  bool get sePuede => problema == null;

  /// La plata que se devuelve.
  double get devolver =>
      double.parse(pedazos.fold(0.0, (s, p) => s + p.monto).toStringAsFixed(2));

  /// Lo que baja de lo pagado.
  double get devolverGross =>
      double.parse(pedazos.fold(0.0, (s, p) => s + p.gross).toStringAsFixed(2));

  bool get hayQueDevolver => devolver > 0.004;

  /// Lo que se saca, en palabras: "la mesa 12", "la Adicional 2", "el número
  /// 15", "2 sillas extra".
  String get queSeSaca => switch (que) {
        QueSeSaca.adicional =>
          mesaQueSale == null ? 'la Adicional $adicional' : 'la mesa $mesaQueSale',
        QueSeSaca.numeroDeMas => 'el número $mesaQueSale',
        QueSeSaca.sillas =>
          cantidad == 1 ? '1 silla extra' : '$cantidad sillas extra',
      };

  /// "Sacar la mesa 12 y devolver $70.000".
  String get titulo => hayQueDevolver
      ? 'Sacar $queSeSaca y devolver ${pesos(devolver)}'
      : 'Sacar $queSeSaca';

  /// La línea gris del renglón de la sección.
  String get resumen => switch (que) {
        QueSeSaca.numeroDeMas => 'Está en su N° de mesa pero no en su contrato.',
        _ when hayQueDevolver => 'Si se saca, se devuelven ${pesos(devolver)}.',
        _ when pagadoDeLaClase > 0.01 =>
          'Si se saca, lo pagado sigue pagando lo que queda: no se devuelve nada.',
        _ => 'Sin pagos: se saca sin devolver nada.',
      };

  /// Es lo mismo que [otro]: lo mismo que sale y la misma plata, de los mismos
  /// cobros. Entre que se muestra y se guarda, la otra PC pudo cobrar o
  /// cambiar la ficha: si ya no es lo que se mostró, no se guarda.
  bool esElMismoQue(SacarDelContrato otro) {
    if (que != otro.que ||
        sePuede != otro.sePuede ||
        mesaQueSale != otro.mesaQueSale ||
        numeroMesaNuevo != otro.numeroMesaNuevo ||
        cantidad != otro.cantidad ||
        adicional != otro.adicional ||
        pedazos.length != otro.pedazos.length) {
      return false;
    }
    for (var i = 0; i < pedazos.length; i++) {
      if (!pedazos[i].esIgualA(otro.pedazos[i])) return false;
    }
    return true;
  }

  /// Los renglones en negativo, sin ids ni fecha: para hacer la cuenta con la
  /// devolución adentro.
  List<Map<String, dynamic>> renglonesDePrueba() => [
        for (final p in pedazos)
          {
            'id': 'prueba-${p.pagoId}',
            'concepto': p.concepto,
            'monto': -p.monto,
            'monto_gross': -p.gross,
            'fecha_pago': p.fechaCobro,
            'anulado': 0,
          },
      ];
}
