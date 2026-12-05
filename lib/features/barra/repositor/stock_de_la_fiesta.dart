import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../cuentas/dia_de_operacion.dart';
import '../cuentas/recetas_de_la_barra.dart';
import '../cuentas/stock_de_la_barra.dart';
import '../cuentas/stock_por_barra.dart';
import '../datos/barra_repositorio.dart';
import '../providers/barra_del_jefe_provider.dart';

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
  });

  String nombreDe(String productoId) => nombres[productoId] ?? 'Producto';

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
  return StockDeLaFiesta(
    eventoId: eventoId,
    dia: dia,
    noches: cajas.dias,
    stock: StockPorBarra.deLaNoche(
      eventoId: eventoId,
      precios: precios,
      repartos: repartos,
      movimientos: movimientos,
      // Con lo que va entero adentro de los tragos (el Speed del vodka).
      ventas: recetas.paraElStock(ventas),
      anulaciones: anulaciones,
      cajas: cajas,
      dia: dia,
    ),
    nombres: {for (final p in productos) p.id: p.nombre},
    precios: precios,
    repartos: repartos,
    // Los de esta noche, como la cuenta (29-nov-2026, OK del usuario): lo de una práctica
    // de otro día no se lista.
    movimientos: StockPorBarra.movimientosDeLaNoche(movimientos, dia).reversed.toList(),
    leidoEl: ahora,
  );
});
