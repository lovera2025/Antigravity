import '../datos/barra_repositorio.dart';
import 'dia_de_operacion.dart';
import 'pesos.dart';
import 'silla_de_la_puerta.dart';

/// Los ids de las ventas anuladas: una venta anulada no cuenta. **Es la de la plata**
/// (el cierre, VENTAS, el papel, el OK): toda anulada deja de contar, volviera o no el
/// vale.
Set<String> ventasAnuladas(Iterable<AnulacionBarra> anulaciones) =>
    {for (final a in anulaciones) a.ventaId};

/// **La del stock** (28-nov-2026, "¿Volvió el vale?"): solo las anuladas **con el vale
/// de vuelta** devuelven lo vendido al stock. La anulada con el vale ya entregado sigue
/// descontando: la bebida salió. Las cuentas del stock (`StockDeLaBarra`,
/// `StockPorBarra`) usan esta y nunca [ventasAnuladas]
/// (`test/volvio_el_vale_test.dart` lo vigila).
Set<String> ventasAnuladasConElVale(Iterable<AnulacionBarra> anulaciones) =>
    {for (final a in anulaciones) if (a.valeVolvio) a.ventaId};

/// Las unidades de cada producto que se entregaron con una venta anulada **sin el vale
/// de vuelta**: para GANANCIA son perdidas (al proveedor se le pagan igual). **Sin el
/// consumo personal** (6-dic-2026), que va aparte: [consumidasSinCobrar].
Map<String, int> entregadasSinCobrar(Iterable<VentaBarra> ventas, Iterable<AnulacionBarra> anulaciones) =>
    _unidadesDe(ventas, {for (final a in anulaciones) if (!a.valeVolvio && !a.esConsumo) a.ventaId});

/// Las unidades de cada producto que tomó el equipo (**el consumo personal**, 6-dic-2026):
/// no se cobraron, se entregaron y al proveedor se le pagan.
Map<String, int> consumidasSinCobrar(Iterable<VentaBarra> ventas, Iterable<AnulacionBarra> anulaciones) =>
    _unidadesDe(ventas, {for (final a in anulaciones) if (a.esConsumo) a.ventaId});

Map<String, int> _unidadesDe(Iterable<VentaBarra> ventas, Set<String> sinVale) {
  final unidades = <String, int>{};
  if (sinVale.isEmpty) return unidades;
  for (final v in ventas) {
    if (!sinVale.contains(v.id)) continue;
    for (final r in v.renglones) {
      // La silla de la noche no es bebida ni se le compra al proveedor.
      if (esSillaDeLaPuerta(r.nombre)) continue;
      unidades[r.productoId] = (unidades[r.productoId] ?? 0) + r.cantidad;
    }
  }
  return unidades;
}

/// **El consumo personal de una persona** (6-dic-2026): lo que tomó (cada bebida y cuántas)
/// y cuánto vale a precio de venta. No se cobró: no entra en la plata de la caja.
class ConsumoDeUnaPersona {
  final String quien;
  final int unidades;
  final double vale;

  /// "2 Coca-Cola 600", en el orden en que se anotaron.
  final List<({String nombre, int cantidad})> bebidas;

  const ConsumoDeUnaPersona({
    required this.quien,
    required this.unidades,
    required this.vale,
    this.bebidas = const [],
  });

  /// "2 Coca-Cola 600 · 1 Fernet con coca".
  String get detalle => [for (final b in bebidas) '${b.cantidad} ${b.nombre}'].join(' · ');
}

/// Lo vendido de un producto en una caja: cuántas unidades y cuánta plata, con el nombre
/// de la última venta (si el jefe le cambió el nombre en el medio, sale el último).
class VendidoDeProducto {
  final String productoId;
  final String nombre;
  final int unidades;
  final double plata;

  /// La categoría del catálogo ("Tragos"). Vacía si no tiene o si el producto ya no
  /// está en el catálogo de este equipo.
  final String categoria;

  const VendidoDeProducto({
    required this.productoId,
    required this.nombre,
    required this.unidades,
    required this.plata,
    this.categoria = '',
  });
}

/// Lo vendido de una categoría del catálogo: el renglón del **cierre corto** (11-nov-2026),
/// que no crece con las ventas. Lleva adentro sus productos, para el detalle en la app.
class VendidoDeCategoria {
  /// "Tragos"; [sinCategoria] para lo que no tiene.
  final String nombre;
  final int unidades;
  final double plata;
  final List<VendidoDeProducto> productos;

  const VendidoDeCategoria({
    required this.nombre,
    required this.unidades,
    required this.plata,
    this.productos = const [],
  });

  /// Cómo se llama el grupo de lo que no tiene categoría.
  static const sinCategoria = 'Otros';
}

/// Las cuentas de una caja de barra: qué se vendió, cómo se cobró y cuánto efectivo
/// tiene que haber. Es lo que ve la cajera después de contar a ciegas, y lo que ve el
/// jefe por caja.
///
/// **Una venta anulada no cuenta, tampoco en el efectivo esperado:** se supone que esa
/// plata se devolvió (decisión del 3-nov). Lo anulado se muestra aparte.
class CierreDeBarra {
  final double cambioInicial;

  /// El cambio que la encargada le dio después de abrir, y los ajustes del cambio
  /// (`barra_caja_movimientos`, v84): suman al efectivo que tiene que haber.
  final double cambioAgregado;

  /// El efectivo que la encargada (o el jefe) se llevó de la caja: resta.
  final double retirado;

  /// Quiénes dieron cambio (o lo corrigieron) y quiénes sacaron efectivo, sin repetir y en el
  /// orden en que llegaron (`MovimientoDeCaja.hechoPor`). 28-nov-2026, el usuario: el papel y
  /// las pantallas dicen quién lo hizo, no "la encargada" (también cuando fue el jefe).
  final List<String> dieronCambio;
  final List<String> retiraron;

  /// "Cambio que dio Romi": para el papel y las pantallas.
  String get rotuloDelCambio => 'Cambio que dio ${quienesLoHicieron(dieronCambio)}';

  /// "Sacó Romi y el jefe": para el papel y las pantallas.
  String get rotuloDeLoSacado => 'Sacó ${quienesLoHicieron(retiraron)}';

  /// Las que cuentan: sin las anuladas.
  final int ventas;

  /// Las anuladas de verdad: **sin los consumos personales**, que van en [consumos].
  final int anuladas;

  /// **El consumo personal** (6-dic-2026), por persona: lo que tomó el equipo, sin cobrar.
  /// La plata no cuenta en la caja (es una venta anulada sin el vale de vuelta), y no se
  /// suma a [anuladas] ni a [efectivoAnulado].
  final List<ConsumoDeUnaPersona> consumos;

  /// Cuántas bebidas se anotaron como consumo, y cuánto valen.
  int get unidadesDeConsumo => consumos.fold(0, (s, c) => s + c.unidades);
  double get valeElConsumo => deCentavos(consumos.fold(0, (s, c) => s + centavos(c.vale)));
  final int mixtos;
  final double efectivo;
  final double transferencia;
  final double efectivoAnulado;
  final double transferenciaAnulada;

  /// De lo cobrado por transferencia, lo que fue recargo: no es de ninguna bebida.
  final double recargos;

  /// Lo vendido que cuenta, por producto: el que más salió primero.
  final List<VendidoDeProducto> porProducto;

  /// Lo mismo, junto por categoría del catálogo: la que más salió primero, y "Otros"
  /// al final. Es lo que va al papel corto.
  final List<VendidoDeCategoria> porCategoria;

  /// Cuántas ventas que cuentan tuvieron algo por transferencia (las mixtas también):
  /// las que hay que mirar en Mercado Pago.
  final int conTransferencia;

  /// Cuántas unidades salieron, y de ellas cuántas sillas de la noche
  /// ([esSillaDeLaPuerta]): la puerta tiene que haber anotado esas mismas.
  /// [sillas] son las que van a una mesa; [sillasSueltas] ([esSillaSuelta],
  /// 6.5.0), las que no.
  final int unidades;
  final int sillas;
  final int sillasSueltas;

  const CierreDeBarra({
    required this.cambioInicial,
    this.cambioAgregado = 0,
    this.retirado = 0,
    this.dieronCambio = const [],
    this.retiraron = const [],
    required this.ventas,
    required this.anuladas,
    this.consumos = const [],
    required this.mixtos,
    required this.efectivo,
    required this.transferencia,
    required this.efectivoAnulado,
    required this.transferenciaAnulada,
    this.recargos = 0,
    this.porProducto = const [],
    this.porCategoria = const [],
    this.conTransferencia = 0,
    this.unidades = 0,
    this.sillas = 0,
    this.sillasSueltas = 0,
  });

  /// Las de [caja] entre [ventas]; las de otra caja no se cuentan. [categorias] es la
  /// categoría de cada producto del catálogo (id → "Tragos"): sin ella todo va a "Otros".
  /// [movimientos]: los retiros y el cambio de la encargada (v84); los de otra caja no
  /// cuentan. **Toda pantalla o papel de la app que diga el efectivo esperado los pasa**
  /// (`test/cierre_con_retiros_test.dart` lo lee).
  factory CierreDeBarra.de(
    CajaBarra caja,
    Iterable<VentaBarra> ventas,
    Iterable<AnulacionBarra> anulaciones, {
    Map<String, String> categorias = const {},
    Iterable<MovimientoDeCaja> movimientos = const [],
  }) =>
      CierreDeBarra._contar(
        cajaId: caja.id,
        cambioInicial: caja.cambioInicial,
        ventas: ventas,
        anulaciones: anulaciones,
        categorias: categorias,
        movimientos: movimientos,
      );

  /// **Todas las cajas de la fiesta juntas** (LO VENDIDO DE LA FIESTA): las mismas
  /// cuentas, sin mirar de qué caja es cada venta. [cambioInicial] es la suma del cambio
  /// con que abrieron.
  factory CierreDeBarra.deLaFiesta(
    Iterable<VentaBarra> ventas,
    Iterable<AnulacionBarra> anulaciones, {
    double cambioInicial = 0,
    Map<String, String> categorias = const {},
    Iterable<MovimientoDeCaja> movimientos = const [],
  }) =>
      CierreDeBarra._contar(
        cajaId: null,
        cambioInicial: cambioInicial,
        ventas: ventas,
        anulaciones: anulaciones,
        categorias: categorias,
        movimientos: movimientos,
      );

  /// [cajaId] null: las de todas las cajas.
  factory CierreDeBarra._contar({
    required String? cajaId,
    required double cambioInicial,
    required Iterable<VentaBarra> ventas,
    required Iterable<AnulacionBarra> anulaciones,
    required Map<String, String> categorias,
    Iterable<MovimientoDeCaja> movimientos = const [],
  }) {
    var cambioAgregado = 0, retirado = 0;
    final vistos = <String>{};
    final dieronCambio = <String>[], retiraron = <String>[];
    for (final m in movimientos) {
      if (cajaId != null && m.cajaBarraId != cajaId) continue;
      // Solo se agregan filas: la misma, llegada dos veces, cuenta una.
      if (!vistos.add(m.id)) continue;
      final efecto = m.efectoEnCentavos;
      final quien = (m.hechoPor ?? '').trim();
      if (m.tipo == TipoMovimientoDeCaja.retiro) {
        retirado += -efecto;
        if (quien.isNotEmpty && !retiraron.contains(quien)) retiraron.add(quien);
      } else {
        cambioAgregado += efecto;
        if (quien.isNotEmpty && !dieronCambio.contains(quien)) dieronCambio.add(quien);
      }
    }
    final anuladasIds = ventasAnuladas(anulaciones);
    // El consumo personal: quién, por venta.
    final consumoDe = {for (final a in anulaciones) if (a.esConsumo) a.ventaId: a.quienConsumio ?? ''};
    final consumoUnidades = <String, int>{}, consumoVale = <String, int>{};
    final consumoBebidas = <String, Map<String, ({String nombre, int cantidad})>>{};
    var cuentan = 0, anuladas = 0, mixtos = 0, conTransferencia = 0;
    var efectivo = 0, transferencia = 0, efectivoAnulado = 0, transferenciaAnulada = 0;
    var recargos = 0;
    var unidades = 0, sillas = 0, sueltas = 0;
    // Por producto, en el orden de las ventas: así el nombre que queda es el último.
    final nombres = <String, String>{};
    final cantidades = <String, int>{};
    final plata = <String, int>{};
    // Con todas las cajas juntas el número de ticket se repite: ahí manda la hora.
    final orden = [...ventas]..sort((a, b) {
        if (cajaId == null) {
          final n = a.createdAt.compareTo(b.createdAt);
          if (n != 0) return n;
        }
        return a.numero.compareTo(b.numero);
      });
    for (final v in orden) {
      if (cajaId != null && v.cajaBarraId != cajaId) continue;
      final quien = consumoDe[v.id];
      if (quien != null) {
        final bebidas = consumoBebidas.putIfAbsent(quien, () => {});
        for (final r in v.renglones) {
          consumoUnidades[quien] = (consumoUnidades[quien] ?? 0) + r.cantidad;
          consumoVale[quien] = (consumoVale[quien] ?? 0) + centavos(r.subtotal);
          final b = bebidas[r.productoId];
          bebidas[r.productoId] = (nombre: r.nombre, cantidad: (b?.cantidad ?? 0) + r.cantidad);
        }
        continue;
      }
      if (anuladasIds.contains(v.id)) {
        anuladas++;
        efectivoAnulado += centavos(v.efectivo);
        transferenciaAnulada += centavos(v.transferencia);
        continue;
      }
      cuentan++;
      if (v.medio == MedioBarra.mixto) mixtos++;
      if (centavos(v.transferencia) > 0) conTransferencia++;
      efectivo += centavos(v.efectivo);
      transferencia += centavos(v.transferencia);
      recargos += centavos(v.recargo);
      for (final r in v.renglones) {
        nombres[r.productoId] = r.nombre;
        cantidades[r.productoId] = (cantidades[r.productoId] ?? 0) + r.cantidad;
        plata[r.productoId] = (plata[r.productoId] ?? 0) + centavos(r.subtotal);
        unidades += r.cantidad;
        if (esSillaSuelta(r.nombre)) {
          sueltas += r.cantidad;
        } else if (esSillaDeLaPuerta(r.nombre)) {
          sillas += r.cantidad;
        }
      }
    }
    final porProducto = [
      for (final id in cantidades.keys)
        VendidoDeProducto(
          productoId: id,
          nombre: nombres[id]!,
          unidades: cantidades[id]!,
          plata: deCentavos(plata[id]!),
          categoria: (categorias[id] ?? '').trim(),
        ),
    ]..sort((a, b) {
        final n = b.unidades.compareTo(a.unidades);
        return n != 0 ? n : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    // Por categoría: "Tragos" y "tragos" son la misma, con el nombre de la primera.
    final grupos = <String, List<VendidoDeProducto>>{};
    final rotulos = <String, String>{};
    for (final p in porProducto) {
      final clave = p.categoria.toLowerCase();
      grupos.putIfAbsent(clave, () => []).add(p);
      rotulos.putIfAbsent(
        clave,
        () => p.categoria.isEmpty ? VendidoDeCategoria.sinCategoria : p.categoria,
      );
    }
    final porCategoria = [
      for (final e in grupos.entries)
        VendidoDeCategoria(
          nombre: rotulos[e.key]!,
          unidades: e.value.fold(0, (s, p) => s + p.unidades),
          plata: deCentavos(e.value.fold(0, (s, p) => s + centavos(p.plata))),
          productos: List.unmodifiable(e.value),
        ),
    ]..sort((a, b) {
        // Lo que no tiene categoría, al final.
        final sinA = a.nombre == VendidoDeCategoria.sinCategoria ? 1 : 0;
        final sinB = b.nombre == VendidoDeCategoria.sinCategoria ? 1 : 0;
        if (sinA != sinB) return sinA - sinB;
        final n = b.unidades.compareTo(a.unidades);
        return n != 0 ? n : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    return CierreDeBarra(
      cambioInicial: cambioInicial,
      cambioAgregado: deCentavos(cambioAgregado),
      retirado: deCentavos(retirado),
      dieronCambio: List.unmodifiable(dieronCambio),
      retiraron: List.unmodifiable(retiraron),
      ventas: cuentan,
      anuladas: anuladas,
      consumos: List.unmodifiable([
        for (final q in consumoUnidades.keys)
          ConsumoDeUnaPersona(
            quien: q,
            unidades: consumoUnidades[q]!,
            vale: deCentavos(consumoVale[q]!),
            bebidas: List.unmodifiable(consumoBebidas[q]!.values),
          ),
      ]..sort((a, b) {
          final n = b.unidades.compareTo(a.unidades);
          return n != 0 ? n : a.quien.toLowerCase().compareTo(b.quien.toLowerCase());
        })),
      mixtos: mixtos,
      efectivo: deCentavos(efectivo),
      transferencia: deCentavos(transferencia),
      efectivoAnulado: deCentavos(efectivoAnulado),
      transferenciaAnulada: deCentavos(transferenciaAnulada),
      recargos: deCentavos(recargos),
      porProducto: List.unmodifiable(porProducto),
      porCategoria: List.unmodifiable(porCategoria),
      conTransferencia: conTransferencia,
      unidades: unidades,
      sillas: sillas,
      sillasSueltas: sueltas,
    );
  }

  /// Lo cobrado que cuenta, en efectivo y por transferencia (con los recargos).
  double get total => deCentavos(centavos(efectivo) + centavos(transferencia));

  /// El cambio con que abrió, más el que le dio la encargada, más el efectivo de lo
  /// vendido, menos lo que se retiró.
  double get efectivoEsperado => deCentavos(
        centavos(cambioInicial) + centavos(cambioAgregado) + centavos(efectivo) - centavos(retirado),
      );

  /// Lo contado menos lo esperado: positivo sobra, negativo falta.
  double diferenciaCon(double contado) =>
      deCentavos(centavos(contado) - centavos(efectivoEsperado));

  /// **Por qué el efectivo esperado da negativo** (29-nov-2026, pedido del usuario: en la
  /// noche simulada Romi sacó $10.000 y después se anuló una venta en efectivo de $13.000,
  /// y "Efectivo esperado −$5.000" confundía). La cuenta está bien: la venta anulada deja
  /// de contar y su plata se devolvió de lo que ya se había sacado. Null si no da
  /// negativo. **Toda pantalla o papel que diga el efectivo esperado lo muestra debajo.**
  String? get porQueDaNegativo {
    if (centavos(efectivoEsperado) >= 0) return null;
    if (centavos(efectivoAnulado) > 0 && centavos(retirado) > 0) {
      return 'Da negativo porque se anuló una venta en efectivo después de sacar plata: '
          'lo que se devolvió salió de lo que se había sacado.';
    }
    return 'Da negativo porque se sacó más plata de la que entró a la caja.';
  }
}

/// La diferencia en palabras, para la pantalla y el papel.
/// Quiénes movieron la plata de una caja, para leer: "Romi", "el jefe" (se anota "Jefe"
/// cuando entra sin PIN de operador), "Romi y el jefe", "Romi, Juli y el jefe". Sin nadie
/// anotado (una fila vieja), "la encargada".
String quienesLoHicieron(List<String> quienes) {
  final nombres = [
    for (final q in quienes)
      if (q.trim().isNotEmpty) q.trim().toLowerCase() == 'jefe' ? 'el jefe' : q.trim(),
  ];
  if (nombres.isEmpty) return 'la encargada';
  if (nombres.length == 1) return nombres.single;
  return '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';
}

String diferenciaEnPalabras(double diferencia) {
  final c = centavos(diferencia);
  if (c == 0) return 'Justo, sin diferencia';
  return c > 0 ? 'Sobran ${pesos(diferencia)}' : 'Faltan ${pesos(-diferencia)}';
}

/// Una caja en el resumen del jefe: la caja como está guardada y sus cuentas.
///
/// **La diferencia es la que se anotó al cerrar**, no una cuenta de ahora: si el jefe
/// anula una venta después del cierre, el cierre no se corrige.
class ResumenDeCaja {
  final CajaBarra caja;
  final CierreDeBarra cuentas;

  const ResumenDeCaja(this.caja, this.cuentas);

  double? get contado => caja.efectivoContado;
  double? get diferencia => caja.diferencia;

  /// Con todo lo que se sabe hoy: lo contado menos lo que tiene que haber ahora. Null
  /// con la caja abierta.
  double? get diferenciaConTodo {
    final c = contado;
    if (caja.abierta || c == null) return null;
    return cuentas.diferenciaCon(c);
  }

  /// **Lo que tenía que haber cambió después del cierre** (27-nov-2026): un retiro de la
  /// encargada que le llegó a la tablet después de cerrar (cerró sin esperar, o sin
  /// red), o una venta anulada después. Lo anotado al cerrar no se toca; esto lo dice.
  /// Sin comparar la hora de dos equipos: lo contado menos la diferencia anotada es lo
  /// que la tablet esperaba (como `CierreDeEntradas.esperadoAlCerrar`).
  bool get cambioDespuesDelCierre {
    final conTodo = diferenciaConTodo;
    final anotada = diferencia;
    return conTodo != null && anotada != null && centavos(conTodo) != centavos(anotada);
  }
}

/// CAJAS del jefe: cada caja de la fiesta y los totales.
///
/// **Se arma con las cajas de una sola noche** ([CajasPorDia.delDia], 25-nov-2026): los
/// totales, la diferencia y LO VENDIDO DE LA FIESTA son de las cajas que recibe, y una
/// venta de una caja que no está en la lista no entra. Así las cajas de prueba de otro
/// día no se suman con las de la noche de la fiesta.
class ResumenDeCajas {
  final List<ResumenDeCaja> cajas;

  /// La noche de estas cajas. Null: no se dijo (las cuentas sueltas de los tests viejos).
  final DiaDeOperacion? dia;
  final int ventas;
  final int anuladas;
  final int mixtos;
  final double efectivo;
  final double transferencia;
  final double recargos;

  /// La suma de lo contado y de las diferencias, **de las cajas ya cerradas**.
  final double contado;
  final double diferencia;

  /// Las sillas de la noche vendidas en todas las cajas (sin las anuladas): las que la
  /// puerta tendría que haber anotado. Las de mesa y, aparte, las sueltas (6.5.0).
  final int sillas;
  final int sillasSueltas;

  /// El cambio con que abrieron todas las cajas.
  final double cambio;

  /// El cambio que dio la encargada después (con las correcciones) y lo que sacó, en
  /// todas las cajas (`barra_caja_movimientos`, v84).
  final double cambioAgregado;
  final double retirado;

  /// Las cuentas de **toda la fiesta**, con las cajas juntas: lo vendido por producto y
  /// por categoría (LO VENDIDO DE LA FIESTA, 11-nov-2026).
  final CierreDeBarra? deLaFiesta;

  const ResumenDeCajas({
    required this.cajas,
    this.dia,
    required this.ventas,
    required this.anuladas,
    required this.mixtos,
    required this.efectivo,
    required this.transferencia,
    this.recargos = 0,
    required this.contado,
    required this.diferencia,
    this.sillas = 0,
    this.sillasSueltas = 0,
    this.cambio = 0,
    this.cambioAgregado = 0,
    this.retirado = 0,
    this.deLaFiesta,
  });

  factory ResumenDeCajas.de({
    required Iterable<CajaBarra> cajas,
    required Iterable<VentaBarra> ventas,
    required Iterable<AnulacionBarra> anulaciones,
    Map<String, String> categorias = const {},
    DiaDeOperacion? dia,
    Iterable<MovimientoDeCaja> movimientos = const [],
  }) {
    final listaVentas = ventas.toList();
    final listaAnulaciones = anulaciones.toList();
    final listaMovimientos = movimientos.toList();
    final ordenadas = cajas.toList()
      ..sort((a, b) {
        final n = a.numeroCaja.compareTo(b.numeroCaja);
        return n != 0 ? n : a.abiertaAt.compareTo(b.abiertaAt);
      });
    final resumenes = [
      for (final c in ordenadas)
        ResumenDeCaja(
          c,
          CierreDeBarra.de(
            c,
            listaVentas,
            listaAnulaciones,
            categorias: categorias,
            movimientos: listaMovimientos,
          ),
        ),
    ];
    // Solo lo de las cajas de esta lista: una venta de otra fiesta no entra.
    final idsDeCajas = {for (final c in ordenadas) c.id};
    var v = 0, an = 0, mx = 0, si = 0, su = 0;
    var ef = 0, tr = 0, rec = 0, cont = 0, dif = 0, cam = 0, agr = 0, ret = 0;
    for (final r in resumenes) {
      v += r.cuentas.ventas;
      an += r.cuentas.anuladas;
      mx += r.cuentas.mixtos;
      si += r.cuentas.sillas;
      su += r.cuentas.sillasSueltas;
      cam += centavos(r.caja.cambioInicial);
      agr += centavos(r.cuentas.cambioAgregado);
      ret += centavos(r.cuentas.retirado);
      ef += centavos(r.cuentas.efectivo);
      tr += centavos(r.cuentas.transferencia);
      rec += centavos(r.cuentas.recargos);
      if (!r.caja.abierta) {
        cont += centavos(r.contado ?? 0);
        dif += centavos(r.diferencia ?? 0);
      }
    }
    return ResumenDeCajas(
      cajas: resumenes,
      dia: dia,
      ventas: v,
      anuladas: an,
      mixtos: mx,
      efectivo: deCentavos(ef),
      transferencia: deCentavos(tr),
      recargos: deCentavos(rec),
      contado: deCentavos(cont),
      diferencia: deCentavos(dif),
      sillas: si,
      sillasSueltas: su,
      cambio: deCentavos(cam),
      cambioAgregado: deCentavos(agr),
      retirado: deCentavos(ret),
      deLaFiesta: CierreDeBarra.deLaFiesta(
        [for (final x in listaVentas) if (idsDeCajas.contains(x.cajaBarraId)) x],
        listaAnulaciones,
        cambioInicial: deCentavos(cam),
        categorias: categorias,
        movimientos: [for (final m in listaMovimientos) if (idsDeCajas.contains(m.cajaBarraId)) m],
      ),
    );
  }

  double get total => deCentavos(centavos(efectivo) + centavos(transferencia));

  int get abiertas => cajas.where((c) => c.caja.abierta).length;
}
