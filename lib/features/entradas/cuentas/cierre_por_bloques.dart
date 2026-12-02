import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../../models/entrega_entradas.dart' show ParteEntrega;
import '../../barra/cuentas/pesos.dart';
import '../../eventos/services/caja_de_entregas.dart' show EntregaDeLaCaja;
import '../datos/entradas_repositorio.dart';
import 'cierre_de_entradas.dart';
import 'lugares_de_la_familia.dart';
import 'numeros_de_entradas.dart';

/// Los bloques del cierre de caja de entradas (6.9.10, pedido del usuario el
/// 30-nov-2026: "diferenciar quién es de afuera, las entregas sin cargo y las
/// bonificadas"). Lo vendido va siempre separado de lo sin cargo, para
/// controlar la plata.
enum BloqueDeEntradas {
  /// Lo de la mesa adicional y las sillas extra de una familia, con el
  /// descuento de la fiesta (el renglón `lugar`; talonario de la bonificada).
  bonificadas('Bonificadas', 'Bonificada'),

  /// Lo que una familia agregó después del sorteo: entrada entera (el renglón
  /// `suelta` con familia; talonario de las anticipadas).
  precioEntero('Precio entero', 'Precio entero'),

  /// Alguien ajeno al contrato, también lo que se rinde de "para rendir" (el
  /// renglón `suelta` sin familia; talonario de las anticipadas).
  deAfuera('De afuera', 'De afuera'),

  /// Un renglón que esta versión no conoce, o una venta cuyos renglones no dan
  /// su total: se cuenta entera acá, así nada se pierde de la plata.
  otras('Otras', 'Otra');

  final String titulo;
  final String etiqueta;
  const BloqueDeEntradas(this.titulo, this.etiqueta);

  /// El talonario de los números de este bloque.
  TalonarioDeEntradas get talonario => this == BloqueDeEntradas.bonificadas
      ? TalonarioDeEntradas.bonificada
      : TalonarioDeEntradas.anticipadas;
}

/// Qué va en el papel o en la lista: todo, o un solo bloque (pedido del
/// usuario, 30-nov-2026: "que me dé a elegir un filtrador").
enum FiltroDelCierre {
  todo('Todo'),
  sinCargo('Sin cargo'),
  bonificadas('Bonificadas'),
  precioEntero('Precio entero'),
  deAfuera('De afuera');

  final String titulo;
  const FiltroDelCierre(this.titulo);

  /// Si muestra lo sin cargo.
  bool get conSinCargo => this == todo || this == sinCargo;

  /// Si muestra [b] ("Otras" va solo con todo).
  bool incluye(BloqueDeEntradas b) => switch (this) {
        todo => true,
        sinCargo => false,
        bonificadas => b == BloqueDeEntradas.bonificadas,
        precioEntero => b == BloqueDeEntradas.precioEntero,
        deAfuera => b == BloqueDeEntradas.deAfuera,
      };
}

/// Lo de una venta que va a un bloque (una venta con renglones de dos bloques
/// aparece en los dos, cada uno con su parte).
class LineaDelCierre {
  final VentaEntradas venta;
  final BloqueDeEntradas bloque;
  final int cantidad;

  /// Los números de este bloque en esta venta.
  final List<TramoTalonario> numeros;

  /// Lo cobrado de esta parte, repartido en centavos por la parte de cada
  /// renglón: el efectivo y la transferencia (con su parte del recargo).
  final double efectivo;
  final double transferencia;

  const LineaDelCierre({
    required this.venta,
    required this.bloque,
    required this.cantidad,
    required this.numeros,
    required this.efectivo,
    required this.transferencia,
  });

  double get total => deCentavos(centavos(efectivo) + centavos(transferencia));
  DateTime get hora => DateTime.tryParse(venta.createdAt)?.toUtc() ?? DateTime.utc(1970);
}

/// Un bloque del cierre: sus líneas y sus totales.
class TotalDelBloque {
  final BloqueDeEntradas bloque;
  final List<LineaDelCierre> lineas;

  const TotalDelBloque(this.bloque, this.lineas);

  int get cantidad => lineas.fold(0, (s, l) => s + l.cantidad);
  int get ventas => {for (final l in lineas) l.venta.id}.length;

  /// Familias distintas (las de afuera no cuentan).
  int get familias => {
        for (final l in lineas)
          if (l.venta.contratoAlumnoId != null) l.venta.contratoAlumnoId,
      }.length;

  double get efectivo => deCentavos(lineas.fold(0, (s, l) => s + centavos(l.efectivo)));
  double get transferencia =>
      deCentavos(lineas.fold(0, (s, l) => s + centavos(l.transferencia)));
  double get total => deCentavos(centavos(efectivo) + centavos(transferencia));

  /// Todos los números del bloque, juntos.
  List<TramoTalonario> get numeros => [for (final l in lineas) ...l.numeros];

  bool get vacio => lineas.isEmpty;
}

/// VENTAS con un tipo elegido (6.9.10): lo de ese tipo en las ventas que se
/// miran, para la línea de totales (que no sume lo que no se ve). Una venta
/// con renglones de dos tipos cuenta solo con su parte; una anulada no suma
/// entradas ni plata, y se cuenta aparte.
class TotalDelTipo {
  final int ventas;
  final int entradas;
  final double total;
  final int anuladas;

  const TotalDelTipo({
    required this.ventas,
    required this.entradas,
    required this.total,
    required this.anuladas,
  });

  /// [ventas]: las que se miran, con si están anuladas.
  static TotalDelTipo de(
    Iterable<({VentaEntradas venta, bool anulada})> ventas,
    FiltroDelCierre tipo,
  ) {
    var cuantas = 0, entradas = 0, plata = 0, anuladas = 0;
    for (final v in ventas) {
      final lineas = [
        for (final l in CierrePorBloques.lineasDeLaVenta(v.venta))
          if (tipo.incluye(l.bloque)) l,
      ];
      if (lineas.isEmpty) continue;
      if (v.anulada) {
        anuladas++;
        continue;
      }
      cuantas++;
      for (final l in lineas) {
        entradas += l.cantidad;
        plata += centavos(l.total);
      }
    }
    return TotalDelTipo(
      ventas: cuantas,
      entradas: entradas,
      total: deCentavos(plata),
      anuladas: anuladas,
    );
  }
}

/// Una venta anulada, con su anulación.
class AnuladaDelCierre {
  final VentaEntradas venta;
  final AnulacionEntradas anulacion;
  const AnuladaDelCierre(this.venta, this.anulacion);
}

/// Lo sin cargo del cierre: las entregas de pulseras VIP y generales.
class SinCargoDelCierre {
  /// Todas, también las anuladas (cada una dice cómo quedó).
  final List<EntregaDeLaCaja> entregas;

  const SinCargoDelCierre(this.entregas);

  /// Las que siguen en pie.
  int get pulseras => entregas.fold(0, (s, e) => s + (e.pulserasVigentes ? e.pulseras : 0));
  int get generales => entregas.fold(0, (s, e) => s + (e.generalesVigentes ? e.generales : 0));
  int get familias => {
        for (final e in entregas)
          if (e.pulserasVigentes || e.generalesVigentes) e.alumnoId,
      }.length;

  /// Los números de las generales que siguen en pie.
  List<TramoTalonario> get numerosDeGenerales => [
        for (final e in entregas)
          if (e.generalesVigentes) ...e.tramos,
      ];

  bool get vacio => entregas.isEmpty;
}

/// **El cierre de una caja de entradas, en bloques** (6.9.10): lo que usan el
/// cartel de CERRAR CAJA, el papel A4, VENTAS y el cierre del jefe por día. Es
/// la única cuenta de los bloques: ninguna pantalla los arma por su lado.
///
/// - **Las anuladas no cuentan**, tampoco en el efectivo que tiene que haber;
///   van aparte, con su motivo (como `CierreDeEntradas`).
/// - El efectivo y la transferencia de una venta se reparten entre sus bloques
///   en centavos, por la parte de cada renglón; lo que sobra va al último. Si
///   los renglones no dan el total de la venta, la venta entera va a "Otras".
/// - **El día es el día calendario de Argentina** ([diaAr]). Con [dia], cuenta
///   solo lo de ese día, y el cambio solo si la caja se abrió ese día.
/// - Lo sin cargo son las [entregas] que se le pasen (quien arma el cierre
///   elige cuáles: las de la persona de la caja mientras estuvo abierta, o las
///   del día entero).
class CierrePorBloques {
  final CajaEntradas? caja;

  /// El día, o null si es la caja entera.
  final DateTime? dia;
  final Map<BloqueDeEntradas, TotalDelBloque> bloques;
  final SinCargoDelCierre sinCargo;
  final List<AnuladaDelCierre> anuladas;

  /// El cambio con que abrió (0 si es otro día de la caja).
  final double cambio;

  /// Lo que dice la cuenta de siempre de la caja: el "anulado después del
  /// cierre", los recargos y los descuentos a mano.
  final CierreDeEntradas cuentas;

  const CierrePorBloques({
    required this.caja,
    required this.dia,
    required this.bloques,
    required this.sinCargo,
    required this.anuladas,
    required this.cambio,
    required this.cuentas,
  });

  /// Los bloques en el orden en que se muestran, sin los vacíos de "Otras".
  List<TotalDelBloque> get enOrden => [
        for (final b in BloqueDeEntradas.values)
          if (b != BloqueDeEntradas.otras || !bloques[b]!.vacio) bloques[b]!,
      ];

  TotalDelBloque bloque(BloqueDeEntradas b) => bloques[b]!;

  int get entradasVendidas => bloques.values.fold(0, (s, b) => s + b.cantidad);
  double get efectivo => deCentavos(bloques.values.fold(0, (s, b) => s + centavos(b.efectivo)));
  double get transferencia =>
      deCentavos(bloques.values.fold(0, (s, b) => s + centavos(b.transferencia)));
  double get vendido => deCentavos(centavos(efectivo) + centavos(transferencia));

  /// Lo que tiene que haber en el cajón: el cambio más el efectivo de lo
  /// vendido que cuenta.
  double get tieneQueHaber => deCentavos(centavos(cambio) + centavos(efectivo));

  /// Lo contado al cerrar, o null (abierta, o se cerró sola sin contar).
  double? get contado => dia == null || _esElDiaDelCierre ? caja?.efectivoContado : null;

  /// La diferencia que se anotó al cerrar (positivo sobra, negativo falta), o
  /// null si no se contó.
  double? get diferencia => dia == null || _esElDiaDelCierre ? caja?.diferencia : null;

  bool get _esElDiaDelCierre {
    final c = caja?.cerradaAt;
    final cerrada = c == null ? null : DateTime.tryParse(c);
    return cerrada != null && dia != null && diaAr(cerrada) == dia;
  }

  bool get sinNada => entradasVendidas == 0 && anuladas.isEmpty && sinCargo.vacio;

  /// El día calendario de Argentina de [momento] (a las 0 h, sin hora).
  static DateTime diaAr(DateTime momento) {
    final ar = ArTime.toAr(momento);
    return DateTime.utc(ar.year, ar.month, ar.day);
  }

  /// Desde cuándo y hasta cuándo (en UTC) es [dia] en Argentina.
  static (DateTime, DateTime) ventanaDelDia(DateTime dia) {
    final desde = DateTime.utc(dia.year, dia.month, dia.day).subtract(ArTime.offset);
    return (desde, desde.add(const Duration(days: 1)));
  }

  /// Los días (de Argentina) en que la caja tuvo ventas o anulaciones de sus
  /// ventas, del primero al último. Siempre está el día en que se abrió.
  static List<DateTime> diasDeLaCaja(CajaEntradas caja, Iterable<VentaEntradas> ventas) {
    final dias = <DateTime>{};
    final abierta = DateTime.tryParse(caja.abiertaAt);
    if (abierta != null) dias.add(diaAr(abierta));
    for (final v in ventas) {
      if (v.cajaEntradasId != caja.id) continue;
      final m = DateTime.tryParse(v.createdAt);
      if (m != null) dias.add(diaAr(m));
    }
    return dias.toList()..sort();
  }

  /// El cierre de [caja]. [ventas] y [anulaciones] pueden ser las de toda la
  /// fiesta: se miran solo las de la caja (y, con [dia], las de ese día).
  /// [entregas]: lo sin cargo que va en este cierre (ya elegido por quien
  /// llama), filtrado acá por [dia] si lo hay.
  factory CierrePorBloques.deLaCaja(
    CajaEntradas caja,
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    Iterable<EntregaDeLaCaja> entregas = const [],
    DateTime? dia,
  }) {
    final abierta = DateTime.tryParse(caja.abiertaAt);
    final cambio = dia == null || (abierta != null && diaAr(abierta) == dia)
        ? caja.cambioInicial
        : 0.0;
    final listaVentas = ventas.toList();
    final listaAnulaciones = anulaciones.toList();
    return CierrePorBloques._contar(
      caja: caja,
      dia: dia,
      ventas: [
        for (final v in listaVentas)
          if (v.cajaEntradasId == caja.id) v,
      ],
      anulaciones: listaAnulaciones,
      entregas: entregas,
      cambio: cambio,
      cuentas: CierreDeEntradas.de(caja, listaVentas, listaAnulaciones),
    );
  }

  /// Todo lo de un día, de todas las cajas (de todas las fiestas): el cierre
  /// del jefe. [cajas] son las que tuvieron algo ese día.
  factory CierrePorBloques.delDia(
    DateTime dia,
    Iterable<CajaEntradas> cajas,
    Iterable<VentaEntradas> ventas,
    Iterable<AnulacionEntradas> anulaciones, {
    Iterable<EntregaDeLaCaja> entregas = const [],
  }) {
    final listaCajas = cajas.toList();
    final ids = {for (final c in listaCajas) c.id};
    final listaVentas = ventas.toList();
    final listaAnulaciones = anulaciones.toList();
    var cambio = 0;
    for (final c in listaCajas) {
      final a = DateTime.tryParse(c.abiertaAt);
      if (a != null && diaAr(a) == dia) cambio += centavos(c.cambioInicial);
    }
    return CierrePorBloques._contar(
      caja: null,
      dia: dia,
      ventas: [
        for (final v in listaVentas)
          if (ids.contains(v.cajaEntradasId)) v,
      ],
      anulaciones: listaAnulaciones,
      entregas: entregas,
      cambio: deCentavos(cambio),
      cuentas: CierreDeEntradas.deLaFiesta(listaCajas, listaVentas, listaAnulaciones),
    );
  }

  factory CierrePorBloques._contar({
    required CajaEntradas? caja,
    required DateTime? dia,
    required List<VentaEntradas> ventas,
    required List<AnulacionEntradas> anulaciones,
    required Iterable<EntregaDeLaCaja> entregas,
    required double cambio,
    required CierreDeEntradas cuentas,
  }) {
    bool delDia(DateTime? momento) =>
        dia == null || (momento != null && diaAr(momento) == dia);
    final anuladasPorVenta = anulacionesPorVenta(anulaciones);
    final lineas = {for (final b in BloqueDeEntradas.values) b: <LineaDelCierre>[]};
    final anuladas = <AnuladaDelCierre>[];
    final ordenadas = [...ventas]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (final v in ordenadas) {
      if (!delDia(DateTime.tryParse(v.createdAt))) continue;
      final anulacion = anuladasPorVenta[v.id];
      if (anulacion != null) {
        anuladas.add(AnuladaDelCierre(v, anulacion));
        continue;
      }
      for (final l in lineasDeLaVenta(v)) {
        lineas[l.bloque]!.add(l);
      }
    }
    return CierrePorBloques(
      caja: caja,
      dia: dia,
      bloques: {
        for (final b in BloqueDeEntradas.values) b: TotalDelBloque(b, lineas[b]!),
      },
      sinCargo: SinCargoDelCierre([
        for (final e in [...entregas]..sort((a, b) => a.cuando.compareTo(b.cuando)))
          if (delDia(e.cuando)) e,
      ]),
      anuladas: anuladas,
      cambio: cambio,
      cuentas: cuentas,
    );
  }

  /// En qué bloque va un renglón de [v].
  static BloqueDeEntradas bloqueDe(VentaEntradas v, RenglonEntradas r) => switch (r.tipo) {
        TipoRenglonEntradas.lugar => BloqueDeEntradas.bonificadas,
        TipoRenglonEntradas.suelta => v.contratoAlumnoId != null
            ? BloqueDeEntradas.precioEntero
            : BloqueDeEntradas.deAfuera,
        TipoRenglonEntradas.otro => BloqueDeEntradas.otras,
      };

  /// Los números de lo de [v] que va en el bloque [b]. Si el jefe corrigió
  /// la venta (v87), los de sus renglones de ese bloque **sea cual sea el
  /// talonario del papel** (lo sin descuento de una familia pudo salir del de
  /// bonificados: sigue siendo "precio entero", con esos números).
  static List<TramoTalonario> _numerosDelBloque(VentaEntradas v, BloqueDeEntradas b) {
    if (v.correccion == null) return NumerosDeEntradas.deLaVenta(v, b.talonario);
    return [
      for (var i = 0; i < v.renglones.length; i++)
        if (bloqueDe(v, v.renglones[i]) == b) ...NumerosDeEntradas.delRenglon(v, i),
    ];
  }

  /// Las partes de [v] por bloque, con su plata repartida en centavos.
  static List<LineaDelCierre> lineasDeLaVenta(VentaEntradas v) {
    final efectivo = centavos(v.efectivo);
    final transferencia = centavos(v.transferencia);
    final enRenglones = v.renglones.fold(0, (s, r) => s + r.cantidad);
    final plataEnRenglones = v.renglones.fold(0, (s, r) => s + centavos(r.subtotal));
    if (v.renglones.isEmpty ||
        enRenglones != v.cantidad ||
        plataEnRenglones != centavos(v.total)) {
      return [
        LineaDelCierre(
          venta: v,
          bloque: BloqueDeEntradas.otras,
          cantidad: v.cantidad,
          numeros: const [],
          efectivo: v.efectivo,
          transferencia: v.transferencia,
        ),
      ];
    }
    // Por bloque: cuántas y su plata de lista.
    final porBloque = <BloqueDeEntradas, ({int cantidad, int plata})>{};
    for (final r in v.renglones) {
      final b = bloqueDe(v, r);
      final antes = porBloque[b] ?? (cantidad: 0, plata: 0);
      porBloque[b] = (cantidad: antes.cantidad + r.cantidad, plata: antes.plata + centavos(r.subtotal));
    }
    final bloques = [
      for (final b in BloqueDeEntradas.values)
        if (porBloque.containsKey(b)) b,
    ];
    var quedaEfectivo = efectivo;
    var quedaTransferencia = transferencia;
    final out = <LineaDelCierre>[];
    for (var i = 0; i < bloques.length; i++) {
      final b = bloques[i];
      final ultimo = i == bloques.length - 1;
      final parte = porBloque[b]!;
      // Un total en 0 (todo con descuento a mano): la plata va al primero.
      final int ef;
      final int tr;
      if (ultimo) {
        ef = quedaEfectivo;
        tr = quedaTransferencia;
      } else if (plataEnRenglones == 0) {
        ef = i == 0 ? efectivo : 0;
        tr = i == 0 ? transferencia : 0;
      } else {
        ef = (efectivo * parte.plata / plataEnRenglones).round();
        tr = (transferencia * parte.plata / plataEnRenglones).round();
      }
      quedaEfectivo -= ef;
      quedaTransferencia -= tr;
      out.add(LineaDelCierre(
        venta: v,
        bloque: b,
        cantidad: parte.cantidad,
        numeros: b == BloqueDeEntradas.otras ? const [] : _numerosDelBloque(v, b),
        efectivo: deCentavos(ef),
        transferencia: deCentavos(tr),
      ));
    }
    return out;
  }

  /// Lo sin cargo de [caja]: lo que entregó **la misma persona** que abrió la
  /// caja (el operador, o el jefe) **mientras la caja estuvo abierta** (hasta
  /// [hasta] si sigue abierta). Es "lo que hice en esa sesión".
  static List<EntregaDeLaCaja> entregasDeLaCaja(
    CajaEntradas caja,
    Iterable<EntregaDeLaCaja> todas, {
    DateTime? hasta,
  }) {
    String normal(String s) => s.trim().toUpperCase();
    final quien = normal(caja.operadorNombre ?? 'Jefe');
    final desde = DateTime.tryParse(caja.abiertaAt);
    final fin = DateTime.tryParse(caja.cerradaAt ?? '') ?? hasta;
    return [
      for (final e in todas)
        if (normal(e.quien) == quien &&
            (desde == null || !e.cuando.isBefore(desde)) &&
            (fin == null || !e.cuando.isAfter(fin)))
          e,
    ];
  }

  /// "Efectivo", "Transferencia" o "Mixto".
  static String medio(VentaEntradas v) => switch (v.medio) {
        MedioBarra.efectivo => 'Efectivo',
        MedioBarra.transferencia => 'Transferencia',
        MedioBarra.mixto => 'Mixto',
        MedioBarra.otro => 'Otro',
      };

  /// Para un aviso de lo sin cargo: "60 pulseras VIP · 148 generales".
  String get textoSinCargo {
    final p = sinCargo.pulseras, g = sinCargo.generales;
    return '${ParteEntrega.pulseras.cuantas(p)} · ${ParteEntrega.generales.cuantas(g)}';
  }
}
