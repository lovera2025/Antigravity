import 'dart:math';

import '../../../models/entradas_retiro.dart';
import '../../barra/cuentas/cobro_barra.dart';
import '../../barra/cuentas/pesos.dart';
import '../datos/entradas_repositorio.dart';
import 'lugares_de_la_familia.dart';
import 'numeros_de_entradas.dart';
import 'precio_de_entradas.dart';

/// Lo que se está por vender en VENDER, **sin pantalla**: a quién, cuántas de
/// sus lugares adicionales y cuántas sueltas, el descuento a mano, quién compra
/// y los números del talonario. Dice los renglones, el total y, si todavía no
/// se puede confirmar, **por qué**, con las palabras que lee quien vende.
///
/// No cambia nunca: cada cambio da un pedido nuevo (como `CobroBarra`).
///
/// Los precios salen de [PrecioDeEntradas]; cuántas le quedan a la familia, de
/// [LugaresDeLaFamilia]; los números, de [NumerosDeEntradas]. Acá no se repite
/// ninguna de esas cuentas.
class PedidoDeEntradas {
  /// El precio de la fiesta. Null: el jefe todavía no puso nada.
  final ConfigEntradas? config;

  /// El momento de la venta en el reloj de Argentina
  /// (`PrecioDeEntradas.hoyEnArgentina`): decide si rige la anticipada.
  final DateTime hoyAr;

  /// Si quien vende está en modo jefe: puede descontar siempre.
  final bool esJefe;

  /// La familia de la fiesta que compra. Null: alguien de afuera.
  final String? familiaId;

  /// Las de los lugares adicionales de esa familia.
  final LugaresDeLaFamilia lugares;

  /// Cuántas de sus lugares adicionales lleva con el descuento (nunca más de
  /// las que le quedan pagas).
  final int deLugar;

  /// Cuántas sueltas lleva, al precio de hoy. **En una venta de familia son
  /// las de lo que agregó después del sorteo, sin descuento**, con el tope de
  /// las que le quedan pagas (`LugaresDeLaFamilia.quedanSinDescuento`): las
  /// entradas para otra gente van por "Alguien de afuera".
  final int sueltas;

  /// El descuento a mano sobre las sueltas, de 0 a 100. Viene en 0.
  final double descuentoPct;

  /// Nombre y apellido de quien compra y retira.
  final String comprador;
  final String dni;

  /// Los números del talonario de las anticipadas: los de las [sueltas] (lo
  /// sin descuento). **Obligatorios** desde el 22-nov-2026: vacío, no se puede
  /// confirmar ([falta]). Una venta vieja sin números se sigue leyendo igual.
  final List<TramoTalonario> tramos;

  /// Los números del talonario de la entrada bonificada: los de [deLugar] (lo
  /// que la familia compra con descuento, 30-nov-2026). Obligatorios igual.
  final List<TramoTalonario> tramosBonificada;

  /// Los números de las anticipadas que figuran en otra venta
  /// (`NumerosDeEntradas.ocupadosDeLaVenta`). **Avisan, no frenan**
  /// (1-dic-2026): el papel en la mano manda, y lo anotado antes puede estar
  /// mal. Salen en [repetidos], y la venta se guarda solo si quien vende
  /// aceptó venderlos igual ([conRepetidosAceptados]).
  final Map<String, List<TramoTalonario>> ocupados;

  /// Los de la entrada bonificada que figuran en otra venta, de cualquier
  /// fiesta (`NumerosDeEntradas.ocupadosDeLaBonificada`). Avisan igual. **Un
  /// talonario no frena el otro**, y lo entregado sin cargo, ninguno.
  final Map<String, List<TramoTalonario>> ocupadosBonificada;

  /// Los números de las anticipadas que alguien tiene **para rendir**
  /// (`NumerosDeEntradas.ocupadosParaRendir`). **Estos sí frenan**: es una
  /// reserva con dueño, que vuelve con plata.
  final Map<String, List<TramoTalonario>> reservados;

  /// La firma de los [repetidos] que quien vende aceptó vender igual
  /// ([firmaDeLosRepetidos] de ese momento). Si después cambia un número o
  /// quién lo tiene, la firma ya no coincide y hay que volver a aceptar.
  final String? repetidosAceptados;

  const PedidoDeEntradas._({
    required this.config,
    required this.hoyAr,
    required this.esJefe,
    required this.familiaId,
    required this.lugares,
    required this.deLugar,
    required this.sueltas,
    required this.descuentoPct,
    required this.comprador,
    required this.dni,
    required this.tramos,
    required this.tramosBonificada,
    required this.ocupados,
    required this.ocupadosBonificada,
    required this.reservados,
    required this.repetidosAceptados,
  });

  /// Un pedido vacío, para alguien de afuera.
  factory PedidoDeEntradas.nuevo({
    required ConfigEntradas? config,
    required DateTime hoyAr,
    bool esJefe = false,
    Map<String, List<TramoTalonario>> ocupados = const {},
    Map<String, List<TramoTalonario>> ocupadosBonificada = const {},
    Map<String, List<TramoTalonario>> reservados = const {},
  }) =>
      PedidoDeEntradas._(
        config: config,
        hoyAr: hoyAr,
        esJefe: esJefe,
        familiaId: null,
        lugares: LugaresDeLaFamilia.ninguno,
        deLugar: 0,
        sueltas: 0,
        descuentoPct: 0,
        comprador: '',
        dni: '',
        tramos: const [],
        tramosBonificada: const [],
        ocupados: ocupados,
        ocupadosBonificada: ocupadosBonificada,
        reservados: reservados,
        repetidosAceptados: null,
      );

  /// Cómo se llama cada renglón en el comprobante.
  static const nombreSuelta = 'Entrada';
  static const nombreAnticipada = 'Entrada anticipada';

  /// "Entrada de lugar adicional (50 %)": lo que paga del valor de la entrada.
  static String nombreDeLugar(double descuentoPct) {
    final paga = 100 - descuentoPct;
    final texto = paga == paga.roundToDouble()
        ? paga.round().toString()
        : paga.toStringAsFixed(1).replaceAll('.', ',');
    return 'Entrada de lugar adicional ($texto %)';
  }

  PedidoDeEntradas _con({
    String? familiaId,
    bool sinFamilia = false,
    LugaresDeLaFamilia? lugares,
    int? deLugar,
    int? sueltas,
    double? descuentoPct,
    String? comprador,
    String? dni,
    List<TramoTalonario>? tramos,
    List<TramoTalonario>? tramosBonificada,
    Map<String, List<TramoTalonario>>? ocupados,
    Map<String, List<TramoTalonario>>? ocupadosBonificada,
    Map<String, List<TramoTalonario>>? reservados,
    String? repetidosAceptados,
  }) =>
      PedidoDeEntradas._(
        config: config,
        hoyAr: hoyAr,
        esJefe: esJefe,
        familiaId: sinFamilia ? null : (familiaId ?? this.familiaId),
        lugares: lugares ?? this.lugares,
        deLugar: deLugar ?? this.deLugar,
        sueltas: sueltas ?? this.sueltas,
        descuentoPct: descuentoPct ?? this.descuentoPct,
        comprador: comprador ?? this.comprador,
        dni: dni ?? this.dni,
        tramos: tramos ?? this.tramos,
        tramosBonificada: tramosBonificada ?? this.tramosBonificada,
        ocupados: ocupados ?? this.ocupados,
        ocupadosBonificada: ocupadosBonificada ?? this.ocupadosBonificada,
        reservados: reservados ?? this.reservados,
        repetidosAceptados: repetidosAceptados ?? this.repetidosAceptados,
      );

  /// Compra una familia de la fiesta. **Viene con todo lo que le queda de lo
  /// pago**: las de sus lugares con descuento y las sin descuento (sueltas);
  /// quien vende baja la cantidad si lleva menos.
  PedidoDeEntradas paraLaFamilia(String id, LugaresDeLaFamilia lugares) => _con(
        familiaId: id,
        lugares: lugares,
        deLugar: lugares.quedan,
        sueltas: lugares.quedanSinDescuento,
      );

  /// Compra alguien de afuera: sin entradas de lugares adicionales.
  PedidoDeEntradas paraAlguienDeAfuera() =>
      _con(sinFamilia: true, lugares: LugaresDeLaFamilia.ninguno, deLugar: 0);

  /// **No se le venden más de las que le quedan**: lo de más queda en el tope.
  PedidoDeEntradas conDeLugar(int n) =>
      _con(deLugar: familiaId == null ? 0 : n.clamp(0, lugares.quedan));

  /// A alguien de afuera, las que quiera. A una familia, **no más de las que
  /// le quedan sin descuento**: lo de más queda en el tope.
  PedidoDeEntradas conSueltas(int n) => _con(
        sueltas: familiaId == null
            ? max(0, n)
            : n.clamp(0, lugares.quedanSinDescuento),
      );

  /// Lo negativo queda en 0; más de 100, en 100.
  PedidoDeEntradas conDescuento(double pct) =>
      _con(descuentoPct: pct.isNaN ? 0 : pct.clamp(0, 100).toDouble());

  PedidoDeEntradas conComprador(String nombre) => _con(comprador: nombre);
  PedidoDeEntradas conDni(String dni) => _con(dni: dni);
  /// Los números de las anticipadas (lo sin descuento).
  PedidoDeEntradas conTramos(List<TramoTalonario> tramos) =>
      _con(tramos: List.unmodifiable(tramos));

  /// Los números de la entrada bonificada (lo con descuento de la familia).
  PedidoDeEntradas conTramosBonificada(List<TramoTalonario> tramos) =>
      _con(tramosBonificada: List.unmodifiable(tramos));
  PedidoDeEntradas conOcupados(Map<String, List<TramoTalonario>> ocupados) =>
      _con(ocupados: ocupados);
  PedidoDeEntradas conOcupadosBonificada(
    Map<String, List<TramoTalonario>> ocupados,
  ) =>
      _con(ocupadosBonificada: ocupados);
  PedidoDeEntradas conReservados(Map<String, List<TramoTalonario>> reservados) =>
      _con(reservados: reservados);

  /// Quien vende aceptó vender igual los [repetidos] de [firma] (la
  /// [firmaDeLosRepetidos] que vio en el aviso). Sin [firma], los de ahora.
  PedidoDeEntradas conRepetidosAceptados([String? firma]) =>
      _con(repetidosAceptados: firma ?? firmaDeLosRepetidos);

  /// Si la fiesta tiene precio. Sin precio no se vende.
  bool get tienePrecio => config?.tienePrecio ?? false;

  bool get rigeLaAnticipada => PrecioDeEntradas.rigeLaAnticipada(config, hoyAr);

  /// Lo que vale hoy cada suelta, antes del descuento a mano. Null sin precio.
  double? get precioDeHoy => PrecioDeEntradas.deHoy(config, hoyAr);

  /// Lo que vale cada una de sus lugares adicionales. Null sin precio.
  double? get precioDeLugar => PrecioDeEntradas.deLugar(config);

  /// **El descuento a mano, solo con permiso:** en modo jefe, o si el jefe
  /// tildó "Quien vende puede poner descuentos" en PRECIOS.
  bool get puedeDescontar => esJefe || (config?.descuentoAMano ?? false);

  /// El descuento que de verdad va: sin permiso, ninguno.
  double get descuentoQueVa => puedeDescontar ? descuentoPct : 0;

  /// Las de sus lugares adicionales que de verdad van: con familia, y con el
  /// tope de las que le quedan.
  int get deLugarQueVan =>
      familiaId == null ? 0 : deLugar.clamp(0, lugares.quedan);

  /// Las sueltas que de verdad van: a una familia, con el tope de las que le
  /// quedan sin descuento (la segunda llave, por si un pedido llega armado de
  /// otra forma).
  int get sueltasQueVan => familiaId == null
      ? max(0, sueltas)
      : sueltas.clamp(0, lugares.quedanSinDescuento);

  /// Los renglones de la venta, con el nombre y el precio de este momento, y
  /// **cada uno con los números de su talonario** (30-nov-2026): el de la
  /// mesa adicional, los de la bonificada; las sueltas, los de las
  /// anticipadas. Vacío sin precio o sin entradas.
  ///
  /// Lo sin descuento de una familia va como suelta, **al precio del día**
  /// (la anticipada mientras rige; si no, la General), igual que lo vende la
  /// 6.9.x: sin marca nueva en la venta. Lo con descuento va sobre la General
  /// (`valor_entrada`), nunca sobre la anticipada.
  List<RenglonEntradas> get renglones {
    final c = config;
    final deHoy = precioDeHoy;
    if (c == null || deHoy == null) return const [];
    return [
      if (deLugarQueVan > 0)
        RenglonEntradas.lugar(
          nombre: nombreDeLugar(c.descuentoLugaresPct),
          precioLista: c.valorEntrada!,
          descuentoPct: c.descuentoLugaresPct,
          cantidad: deLugarQueVan,
        ).conNumeros(_texto(tramosBonificada)),
      if (sueltasQueVan > 0)
        RenglonEntradas.suelta(
          nombre: rigeLaAnticipada ? nombreAnticipada : nombreSuelta,
          precioLista: deHoy,
          descuentoPct: descuentoQueVa,
          cantidad: sueltasQueVan,
        ).conNumeros(_texto(tramos)),
    ];
  }

  static String? _texto(List<TramoTalonario> t) =>
      t.isEmpty ? null : TramoTalonario.aTexto(t);

  /// Si la venta lleva de los dos talonarios: cada casillero nombra los suyos.
  bool get llevaDeLosDos => deLugarQueVan > 0 && sueltasQueVan > 0;

  /// Las entradas de toda la venta.
  int get cantidad => renglones.fold(0, (s, r) => s + r.cantidad);

  /// Lo que valen, ya con los descuentos. El recargo lo pone el cobro.
  double get total =>
      deCentavos(renglones.fold(0, (s, r) => s + centavos(r.subtotal)));

  /// La plata que se deja de cobrar por el descuento a mano.
  double get descontado => deCentavos(renglones
      .where((r) => r.tipo == TipoRenglonEntradas.suelta)
      .fold(0, (s, r) => s + centavos(r.descontado)));

  /// Con un descuento del 100 % la venta vale 0: se guarda igual (queda
  /// anotada, con el descuento), sin pasar por el cobro.
  bool get esSinCargo => cantidad > 0 && centavos(total) == 0;

  /// El recargo por transferencia de la fiesta. En 0: sin recargo.
  double get recargoPct => config?.recargoPct ?? 0;
  bool get recargoPrendido => recargoPct > 0;

  /// El cobro de este pedido por [medio], con el recargo de la fiesta.
  CobroBarra cobroPor(MedioBarra medio) => CobroBarra.de(
        total,
        medio: medio,
        recargo: recargoPrendido,
        recargoPct: recargoPct,
      );

  /// El error de los números, o null. **Cada talonario con su cantidad**
  /// (30-nov-2026): primero el de la bonificada, después el de las
  /// anticipadas, como en la pantalla.
  ///
  /// **Que un número figure en otra venta no es un error** (1-dic-2026): eso
  /// lo dicen [repetidos], que avisan y no frenan. Acá frena lo mal escrito,
  /// la cantidad que no coincide y lo que alguien tiene para rendir
  /// ([reservados]).
  String? get errorDeLosNumeros {
    if (deLugarQueVan > 0 || tramosBonificada.isNotEmpty) {
      final e = NumerosDeEntradas.error(
        tramos: tramosBonificada,
        cantidad: deLugarQueVan,
        cuales: llevaDeLosDos ? 'bonificadas' : null,
      );
      if (e != null) return e;
    }
    return NumerosDeEntradas.error(
      tramos: tramos,
      cantidad: sueltasQueVan,
      ocupados: reservados,
      cuales: llevaDeLosDos ? 'anticipadas' : null,
    );
  }

  /// Los números de este pedido que **figuran en otra venta** del mismo
  /// talonario: primero los de la bonificada, después los de las anticipadas,
  /// como en la pantalla. Vacío si los números todavía están mal escritos
  /// ([errorDeLosNumeros]): primero se arregla eso.
  ///
  /// **No frenan** (por eso no están en [falta]): VENDER los avisa y pregunta
  /// "vender igual"; aceptado ([conRepetidosAceptados]), la venta se guarda y
  /// los dos quedan para revisar.
  List<NumeroYaDado> get repetidos {
    if (errorDeLosNumeros != null) return const [];
    return [
      if (deLugarQueVan > 0)
        ...NumerosDeEntradas.yaDados(
          tramos: tramosBonificada,
          ocupados: ocupadosBonificada,
          talonario: TalonarioDeEntradas.bonificada,
        ),
      if (sueltasQueVan > 0)
        ...NumerosDeEntradas.yaDados(
          tramos: tramos,
          ocupados: ocupados,
          talonario: TalonarioDeEntradas.anticipadas,
        ),
    ];
  }

  /// Los [repetidos] de un talonario, para su casillero.
  List<NumeroYaDado> repetidosDe(TalonarioDeEntradas talonario) =>
      [for (final r in repetidos) if (r.talonario == talonario) r];

  /// Lo que identifica a los [repetidos] de ahora. Vacía sin repetidos.
  String get firmaDeLosRepetidos => repetidos.map((r) => r.firma).join(';');

  /// Si hay [repetidos] que quien vende todavía no aceptó vender igual.
  bool get repetidosSinAceptar {
    final firma = firmaDeLosRepetidos;
    return firma.isNotEmpty && firma != repetidosAceptados;
  }

  /// Por qué no se puede confirmar todavía, de arriba hacia abajo en la
  /// pantalla. Null: se puede.
  String? get falta {
    if (!tienePrecio) {
      return 'El jefe todavía no puso el precio de la entrada de esta fiesta';
    }
    // La familia va arriba de quien compra: si no tiene nada pago para
    // comprar, eso es lo primero que hay que saber.
    if (familiaId != null) {
      final nada = lugares.porQueNoSeVende;
      if (nada != null) return nada;
    }
    final palabras =
        comprador.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length;
    if (palabras < 2) return 'Escribí nombre y apellido de quien compra';
    if (cantidad < 1) return 'Elegí cuántas entradas lleva';
    // El número del talonario es obligatorio (pedido del usuario, 22-nov-2026:
    // "si no, cómo se lleva la cuenta"), con las mismas palabras que DAR.
    if (deLugarQueVan > 0 && tramosBonificada.isEmpty) {
      return kTalonarioBonificadaObligatorio;
    }
    if (sueltasQueVan > 0 && tramos.isEmpty) {
      return llevaDeLosDos ? kTalonarioAnticipadasObligatorio : kTalonarioObligatorio;
    }
    return errorDeLosNumeros;
  }

  bool get puedeConfirmar => falta == null;

  /// La venta de este pedido cobrada con [cobro], con su [numero]. **Tira
  /// `ArgumentError` si no se puede confirmar o si no cierra**
  /// (`VentaEntradas.nueva`): nada a medias llega a guardarse.
  ///
  /// Del cobro se toma lo mismo que la barra: el efectivo, lo transferido **con
  /// el recargo adentro**, lo que entregó y el recargo aparte.
  VentaEntradas venta({
    required CajaEntradas caja,
    required int numero,
    required CobroBarra cobro,
    required DateTime ahora,
    String? hechoPor,
    String? deviceId,
  }) {
    final porQue = falta;
    if (porQue != null) {
      throw ArgumentError('la venta no se puede confirmar: $porQue');
    }
    // La segunda llave del aviso: un número que figura en otra venta se
    // guarda solo si quien vende aceptó venderlo igual.
    if (repetidosSinAceptar) {
      throw ArgumentError(
          'hay números que figuran en otra venta y no se aceptó venderlos igual');
    }
    if (config!.eventoId != caja.eventoId) {
      throw ArgumentError('la caja es de otra fiesta');
    }
    if (centavos(cobro.total) != centavos(total)) {
      throw ArgumentError(
          'el cobro es por ${cobro.total} y la venta vale $total');
    }
    return VentaEntradas.nueva(
      cajaEntradasId: caja.id,
      eventoId: caja.eventoId,
      numero: numero,
      contratoAlumnoId: familiaId,
      compradorNombre: comprador,
      compradorDni: dni,
      renglones: renglones,
      medio: cobro.medio,
      efectivo: cobro.efectivo,
      transferencia: cobro.transfiere,
      recibe: cobro.recibeQueCuenta,
      recargo: cobro.recargo,
      recargoPct: cobro.recargoPctQueQueda,
      // Todos juntos, como antes: los leen las versiones anteriores y los
      // papeles. Cuáles son de cada talonario lo dice cada renglón.
      numeros: _texto([
        if (deLugarQueVan > 0) ...tramosBonificada,
        if (sueltasQueVan > 0) ...tramos,
      ]),
      hechoPor: hechoPor,
      deviceId: deviceId,
      ahora: ahora,
    );
  }

  /// Guarda la venta en [caja]. El número lo da el repositorio, en la misma
  /// transacción.
  ///
  /// **Lo que se guarda es lo que arma [venta]**: se arma primero (y tira si
  /// algo no cierra) y al repositorio va eso mismo, campo por campo. Así la
  /// pantalla no tiene una segunda cuenta.
  Future<VentaEntradas> guardarEn(
    EntradasDeLaCaja repositorio, {
    required CajaEntradas caja,
    required CobroBarra cobro,
    required String quien,
  }) {
    final v = venta(caja: caja, numero: 1, cobro: cobro, ahora: hoyAr);
    return repositorio.vender(
      caja: caja,
      contratoAlumnoId: v.contratoAlumnoId,
      compradorNombre: v.compradorNombre,
      compradorDni: v.compradorDni,
      renglones: v.renglones,
      medio: v.medio,
      efectivo: v.efectivo,
      transferencia: v.transferencia,
      recibe: v.recibe,
      recargo: v.recargo,
      recargoPct: v.recargoPct,
      numeros: v.numeros,
      quien: quien,
    );
  }
}
