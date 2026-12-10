import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../cuentas/dia_de_operacion.dart';
import '../cuentas/nombre_de_barra.dart';
import '../cuentas/recetas_de_la_barra.dart';
import '../cuentas/stock_de_la_barra.dart';
import '../cuentas/stock_general.dart';
import '../cuentas/stock_por_barra.dart';
import '../datos/barra_repositorio.dart';
import '../providers/barra_del_jefe_provider.dart';

/// Lo que dice ANOTAR LO QUE HAY con un producto que todavía se comparte (ver
/// [StockDeLaFiesta.porQueNoSeCuenta]).
const kNoSeCuentaLoCompartido = 'Este producto todavía se comparte con la otra fiesta del día: para anotar '
    'cuánto hay, primero el jefe tiene que dividirlo en STOCK GENERAL.';

/// El stock de una fiesta **en una noche** (la de la fiesta, o la que se eligió), con lo
/// que hace falta para mostrarlo: la cuenta ([StockPorBarra], la única, con el total de
/// cada producto), los nombres de los productos y los movimientos.
///
/// Lo usan STOCK del repositor, el reparto del jefe y el stock de LAS CAJAS: **ninguna
/// pantalla hace otra cuenta al lado**; lo que se puede reponer, pasar o descontar lo
/// dice [stock].
class StockDeLaFiesta {
  final String eventoId;

  /// La noche que se mira: las cajas y las ventas de esa noche descuentan.
  final DiaDeOperacion dia;

  /// Las noches con alguna caja, de la más vieja a la más nueva: para elegir otra.
  final List<DiaDeOperacion> noches;
  final StockPorBarra stock;

  /// El nombre de cada producto del catálogo.
  final Map<String, String> nombres;
  final List<PrecioBarra> precios;

  /// El reparto del jefe, también lo sacado.
  final List<StockEnLaBarra> repartos;

  /// Lo que anotó el repositor, **del más nuevo al más viejo**.
  final List<MovimientoDeStock> movimientos;

  /// Cuándo se leyó: "al día hasta las 23:40".
  final DateTime leidoEl;

  /// **Lo que comparte con las otras fiestas del mismo día** (8-dic-2026): los productos
  /// que el jefe no dividió. Su total ya es el de todas ([stock]).
  final Set<String> compartidos;

  /// Las otras fiestas del mismo día con barra.
  final List<String> hermanas;

  const StockDeLaFiesta({
    required this.eventoId,
    required this.dia,
    this.noches = const [],
    required this.stock,
    required this.nombres,
    required this.precios,
    required this.repartos,
    required this.movimientos,
    required this.leidoEl,
    this.compartidos = const {},
    this.hermanas = const [],
  });

  String nombreDe(String productoId) => nombres[productoId] ?? 'Producto';

  /// **En el depósito no se cuenta un producto que se comparte con otra fiesta del día** (revisión del
  /// 10-dic). El conteo se interpreta contra la cuenta de esta fiesta sola, y lo que se ve es el total de las
  /// dos: contar lo que se ve inventaba un faltante (lo vendido en la otra se restaba dos veces), bajaba lo
  /// que pasa a la fiesta siguiente y hacía pagarle de más al proveedor. Primero el jefe lo divide en STOCK
  /// GENERAL. Las barras no se comparten: ahí se cuenta siempre. Null: se puede contar.
  String? porQueNoSeCuenta(String lugar, String productoId) =>
      compartidos.contains(productoId) && esElDeposito(lugar.trim()) ? kNoSeCuentaLoCompartido : null;

  /// Las barras con reparto, por nombre.
  List<String> get barras => stock.nombresDeBarras;

  List<String> _porNombre(Iterable<String> ids) =>
      ids.toList()..sort((a, b) => nombreDe(a).toLowerCase().compareTo(nombreDe(b).toLowerCase()));

  /// Los productos con stock cargado (los que tienen depósito), por nombre: los que se
  /// pueden contar, descontar o recibir. **Desde el 5-dic-2026 no hace falta repartirlos.**
  List<String> get productos => _porNombre({
        for (final p in precios)
          if (p.eventoId == eventoId && stock.en(kDeposito, p.productoId) != null) p.productoId,
      });

  /// Los que el jefe repartió en alguna barra (los únicos que se reponen), por nombre.
  List<String> get productosRepartidos => _porNombre({
        for (final r in repartos)
          if (r.eventoId == eventoId && r.activo && stock.en(kDeposito, r.productoId) != null) r.productoId,
      });

  /// **El total de cada producto**, por nombre: con stock cargado, y lo vendido sin stock
  /// cargado (el Hielo). Lo que se ve arriba en STOCK, siempre.
  List<StockDeProducto> get totales => [
        for (final p in _porNombre(stock.totales.keys))
          if (stock.totales[p]!.controla || stock.totales[p]!.vendido > 0) stock.totales[p]!,
      ];

  /// Lo que hay de cada producto en [lugar] (una barra o el depósito), por nombre.
  List<StockDeUnLugar> en(String lugar) => [
        for (final p in productos)
          if (stock.en(lugar, p) case final s?) s,
      ];

  /// El stock general que cargó el jefe en PRECIOS para [productoId], o null.
  int? generalDe(String productoId) {
    for (final p in precios) {
      if (p.productoId == productoId) return p.stockInicial;
    }
    return null;
  }

  /// Lo que se vendió de más en las barras con el stock en cero (sin señal no se frena):
  /// se descuenta solo de lo que se reponga. Por lugar y producto.
  List<StockDeUnLugar> get vendidoDeMas => [
        for (final b in barras)
          for (final s in en(b))
            if (s.queda < 0) s,
      ];
}

/// La noche que se mira en STOCK de una fiesta, si alguien eligió otra. Null: la de la
/// fiesta ([CajasPorDia.inicial]).
final nocheDelStockProvider =
    NotifierProvider.family<NocheDelStock, DiaDeOperacion?, String>(NocheDelStock.new);

class NocheDelStock extends Notifier<DiaDeOperacion?> {
  NocheDelStock(this.eventoId);

  final String eventoId;

  @override
  DiaDeOperacion? build() => null;

  void elegir(DiaDeOperacion? noche) => state = noche;
}

/// Qué stock se pide: la fiesta y su fecha (para saber cuál es su noche).
typedef FiestaDelStock = ({String eventoId, DateTime fecha});

/// La clave del stock de [fiesta].
FiestaDelStock fiestaDelStock(Evento fiesta) => (eventoId: fiesta.id, fecha: fiesta.fechaEvento);

/// El stock de una fiesta **de su noche** (5-dic-2026: antes era la del reloj del aparato,
/// y al mediodía siguiente la Técnica aparecía vacía): esta noche si tiene cajas o es la
/// noche de la fiesta, si no la última con cajas ([CajasPorDia.inicial]); o la que se
/// eligió ([nocheDelStockProvider]). Se vuelve a leer cuando baja algo de la nube o llega
/// algo por la red del salón (`operationalSyncRevisionProvider`), y cuando este equipo
/// anota algo (quien guarda lo invalida).
final stockDeLaFiestaProvider = FutureProvider.family<StockDeLaFiesta, FiestaDelStock>((ref, fiesta) async {
  final eventoId = fiesta.eventoId;
  ref.watch(operationalSyncRevisionProvider);
  final elegida = ref.watch(nocheDelStockProvider(eventoId));
  final barra = ref.read(barraDelJefeProvider);
  final ahora = ref.read(relojDeLaBarraProvider)();
  final precios = await barra.precios(eventoId, conBajas: true);
  final repartos = await barra.repartos(eventoId);
  final movimientos = await barra.movimientosDeStock(eventoId);
  final ventas = await barra.ventas(eventoId);
  final anulaciones = await barra.anulaciones(eventoId);
  final cajas = CajasPorDia.de(await barra.cajas(eventoId));
  final recetas = RecetasDeLaBarra.de(await barra.recetas(eventoId), eventoId: eventoId);
  final productos = await barra.productos(conBajas: true);
  final dia = elegida ?? cajas.inicial(ahora: ahora, fechaDeLaFiesta: fiesta.fecha);
  final propio = StockPorBarra.deLaNoche(
    eventoId: eventoId,
    precios: precios,
    repartos: repartos,
    movimientos: movimientos,
    // Con lo que va entero adentro de los tragos (el Speed del vodka).
    ventas: recetas.paraElStock(ventas),
    anulaciones: anulaciones,
    cajas: cajas,
    dia: dia,
  );
  // Las fiestas del mismo día comparten el stock mientras el jefe no lo divida.
  final compartido = await compartirConLasHermanas(
    barra,
    eventoId: eventoId,
    fecha: fiesta.fecha,
    dia: dia,
    propio: propio,
    precios: precios,
  );
  return StockDeLaFiesta(
    eventoId: eventoId,
    dia: dia,
    noches: cajas.dias,
    stock: compartido.stock,
    compartidos: compartido.compartidos,
    hermanas: compartido.hermanas,
    nombres: {for (final p in productos) p.id: p.nombre},
    precios: precios,
    repartos: repartos,
    // Los de esta noche, como la cuenta (29-nov-2026, OK del usuario): lo de una práctica
    // de otro día no se lista.
    movimientos: StockPorBarra.movimientosDeLaNoche(movimientos, dia).reversed.toList(),
    leidoEl: ahora,
  );
});

/// Lo que hace falta para la cuenta del stock de una fiesta, leído una vez: con eso se arma
/// la de cualquier noche ([deLaNoche]) sin volver a leer.
class DatosDelStock {
  final String eventoId;
  final List<PrecioBarra> precios;
  final List<StockEnLaBarra> repartos;
  final List<MovimientoDeStock> movimientos;
  final List<VentaBarra> ventas;
  final List<AnulacionBarra> anulaciones;
  final CajasPorDia cajas;
  final RecetasDeLaBarra recetas;

  const DatosDelStock({
    required this.eventoId,
    required this.precios,
    required this.repartos,
    required this.movimientos,
    required this.ventas,
    required this.anulaciones,
    required this.cajas,
    required this.recetas,
  });

  static Future<DatosDelStock> leer(BarraDelJefe barra, String eventoId) async {
    return DatosDelStock(
      eventoId: eventoId,
      precios: await barra.precios(eventoId, conBajas: true),
      repartos: await barra.repartos(eventoId),
      movimientos: await barra.movimientosDeStock(eventoId),
      ventas: await barra.ventas(eventoId),
      anulaciones: await barra.anulaciones(eventoId),
      cajas: CajasPorDia.de(await barra.cajas(eventoId)),
      recetas: RecetasDeLaBarra.de(await barra.recetas(eventoId), eventoId: eventoId),
    );
  }

  /// La cuenta de esta fiesta **sola** en la noche [dia].
  StockPorBarra deLaNoche(DiaDeOperacion dia) => StockPorBarra.deLaNoche(
        eventoId: eventoId,
        precios: precios,
        repartos: repartos,
        movimientos: movimientos,
        // Con lo que va entero adentro de los tragos (el Speed del vodka).
        ventas: recetas.paraElStock(ventas),
        anulaciones: anulaciones,
        cajas: cajas,
        dia: dia,
      );
}

/// Las otras fiestas del mismo día y lo que comparten con [eventoId] (8-dic-2026), leídas
/// una vez: [compartir] le suma lo de ellas a la cuenta de cualquier noche.
class LasHermanasDelDia {
  final List<String> ids;
  final Set<String> compartidos;
  final List<DatosDelStock> datos;

  const LasHermanasDelDia({this.ids = const [], this.compartidos = const {}, this.datos = const []});

  static const ninguna = LasHermanasDelDia();

  /// Las de [eventoId] (de fecha [fecha]), con [precios] los suyos. Sin otras fiestas ese día,
  /// o si algo no se puede leer, [ninguna]: el stock nunca queda sin mostrarse por esto.
  static Future<LasHermanasDelDia> leer(
    BarraDelJefe barra, {
    required String eventoId,
    required DateTime? fecha,
    required List<PrecioBarra> precios,
  }) async {
    try {
      final fiestas = await barra.fiestasConBarra();
      final cuando = fecha ?? fiestas.where((f) => f.id == eventoId).firstOrNull?.fecha;
      if (cuando == null) return ninguna;
      final ids = hermanasDelDia(eventoId: eventoId, fecha: cuando, fiestas: fiestas);
      if (ids.isEmpty) return ninguna;
      final compartidos = productosCompartidos(
        propios: precios,
        deLasHermanas: [for (final h in ids) ...await barra.precios(h, conBajas: true)],
        delDia: await barra.stockDelDia(diaDeLasFiestas(cuando)),
      );
      if (compartidos.isEmpty) return LasHermanasDelDia(ids: ids);
      return LasHermanasDelDia(
        ids: ids,
        compartidos: compartidos,
        datos: [for (final h in ids) await DatosDelStock.leer(barra, h)],
      );
    } catch (_) {
      return ninguna;
    }
  }

  /// [propio] con lo de las hermanas de la misma noche [dia], en lo compartido.
  StockPorBarra compartir(StockPorBarra propio, DiaDeOperacion dia) => compartidos.isEmpty
      ? propio
      : propio.compartiendo([for (final d in datos) d.deLaNoche(dia)], compartidos);
}

/// **Las fiestas del mismo día comparten el stock mientras el jefe no lo divida**
/// (8-dic-2026): [propio] con lo que vendieron, entró y faltó en las otras fiestas de
/// [fecha] (de la misma noche [dia]) en los productos que comparten
/// (`StockPorBarra.compartiendo`). Sin otras fiestas ese día, [propio] tal cual.
Future<({StockPorBarra stock, Set<String> compartidos, List<String> hermanas})> compartirConLasHermanas(
  BarraDelJefe barra, {
  required String eventoId,
  required DateTime fecha,
  required DiaDeOperacion dia,
  required StockPorBarra propio,
  required List<PrecioBarra> precios,
}) async {
  final h = await LasHermanasDelDia.leer(barra, eventoId: eventoId, fecha: fecha, precios: precios);
  return (stock: h.compartir(propio, dia), compartidos: h.compartidos, hermanas: h.ids);
}
