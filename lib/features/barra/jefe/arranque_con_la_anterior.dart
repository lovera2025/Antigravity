import 'dart:async';

import '../../../models/evento.dart';
import '../../common/utils/dia_de_la_fiesta.dart';
import '../../eventos/utils/evento_presentacion.dart';
import '../cuentas/dia_de_operacion.dart';
import '../cuentas/lo_que_quedo.dart';
import '../cuentas/stock_de_la_barra.dart';
import '../datos/barra_repositorio.dart';

/// Qué pasa con una fiesta sin nada cargado en la barra.
enum MotivoDelArranque {
  /// Arranca con lo que quedó de la anterior.
  arranca,

  /// Ya tiene algo cargado: no se toca.
  yaTiene,

  /// No hay ninguna fiesta anterior con la barra cargada.
  sinAnterior,

  /// La anterior todavía no se hizo: no hay "lo que quedó" todavía.
  anteriorNoPaso,

  /// La anterior tiene cajas con ventas sin cerrar (o sin subir).
  anteriorConCajasAbiertas,

  /// Otra fiesta del mismo día ya tiene la barra cargada.
  mismoDia,
}

/// Lo que decidió [ArranqueConLaAnterior.decidir], con lo que dice el aviso.
class ArranqueDeLaFiesta {
  final MotivoDelArranque motivo;

  /// La anterior (o la del mismo día).
  final Evento? desde;
  final int cajasAbiertas;

  const ArranqueDeLaFiesta(this.motivo, {this.desde, this.cajasAbiertas = 0});

  bool get arranca => motivo == MotivoDelArranque.arranca;

  /// "TÉCNICA (4/12)".
  String get deDonde {
    final e = desde;
    if (e == null) return '';
    return '${EventoPresentacion.tituloPrincipal(e)} (${e.fechaEvento.day}/${e.fechaEvento.month})';
  }

  /// Lo que dice el aviso cuando **no** arranca sola; null si no hay nada que decir.
  String? get porQueNo => switch (motivo) {
        MotivoDelArranque.arranca || MotivoDelArranque.yaTiene || MotivoDelArranque.sinAnterior => null,
        MotivoDelArranque.anteriorNoPaso =>
          'Esta fiesta va a arrancar con lo que quede de $deDonde, después de su noche.',
        MotivoDelArranque.anteriorConCajasAbiertas =>
          '$deDonde tiene ${cajasAbiertas == 1 ? '1 caja' : '$cajasAbiertas cajas'} con ventas sin cerrar. '
              'Cuando se cierren y suban, esta fiesta arranca con lo que quedó.',
        MotivoDelArranque.mismoDia =>
          'Esta fiesta no arranca sola: $deDonde es el mismo día y ya tiene la barra cargada. '
              'Cargala a mano o con COPIAR DE OTRA FIESTA, en PRECIOS.',
      };
}

/// Lo que dice el aviso de arriba de BARRA cuando la fiesta arrancó sola: de dónde, cuántos
/// productos y, si hay, **las botellas de los tragos para contar** (es un cálculo).
/// [nombres]: el nombre de cada producto.
String textoDeLoQueTrajo(ArranqueDeLaFiesta que, CargaDeLaFiesta carga, Map<String, String> nombres) {
  final n = carga.tildados;
  final productos = n == 1 ? '1 producto tildado' : '$n productos tildados';
  final contar = [
    for (final q in carga.paraContar) '${nombres[q.productoId] ?? 'un producto'} ~${q.stock}',
  ];
  return [
    'Esta fiesta arrancó con lo que quedó de ${que.deDonde}: $productos, con sus precios y el stock que quedó. '
        'Se cambia en PRECIOS.',
    if (contar.isNotEmpty) 'Contá las botellas de los tragos (es un cálculo): ${contar.join(', ')}.',
  ].join('\n');
}

/// Lo que se guarda en la fiesta nueva: el mismo armado para el arranque solo y para
/// COPIAR DE OTRA FIESTA.
class CargaDeLaFiesta {
  final List<PrecioBarra> precios;
  final List<CostoBarra> costos;
  final List<RecetaBarra> recetas;
  final RecargoBarra? recargo;

  /// Lo que quedó de cada producto (con las botellas "más o menos").
  final Map<String, QuedoDeUnProducto> quedo;

  const CargaDeLaFiesta({
    required this.precios,
    required this.costos,
    required this.recetas,
    required this.recargo,
    required this.quedo,
  });

  /// Los productos que van (tildados).
  int get tildados => precios.where((p) => p.activo).length;

  /// Las botellas de los tragos que hay que contar, con lo que se calculó.
  List<QuedoDeUnProducto> get paraContar => [
        for (final p in precios.where((p) => p.stockInicial != null))
          ...[quedo[p.productoId]].whereType<QuedoDeUnProducto>().where((q) => q.aproximado),
      ];
}

/// **Cada fiesta arranca con lo que quedó de la anterior** (6-dic-2026, el usuario: "vamos
/// de fiesta en fiesta sabiendo lo que quedó de la anterior; si estaba tildado, tiene que
/// quedar así para la próxima fiesta salvo que se haga lo contrario").
///
/// Cuando el jefe entra en BARRA a una fiesta **sin ninguna fila de precios**, la app trae
/// de la anterior lo tildado, los precios, el precio de lista, las recetas, el recargo y
/// **el stock que quedó** ([LoQueQuedo]), y lo guarda. No pasa solo (y el aviso dice por
/// qué) si la anterior todavía no se hizo, si tiene cajas con ventas sin cerrar, o si otra
/// fiesta del mismo día ya tiene la barra cargada (el usuario no decidió todavía cómo son
/// las dos fiestas del mismo día: así no se cuenta dos veces la misma mercadería).
abstract final class ArranqueConLaAnterior {
  static DateTime _dia(DateTime f) => DateTime(f.year, f.month, f.day);

  /// Las fiestas a mirar, en el orden en que se buscan: primero las del mismo día, después
  /// las anteriores de la más nueva a la más vieja.
  static List<Evento> candidatas(Evento fiesta, Iterable<Evento> todas) {
    final hoy = _dia(fiesta.fechaEvento);
    final mismoDia = [
      for (final e in todas)
        if (e.id != fiesta.id && e.estado != EstadoEvento.cancelado && _dia(e.fechaEvento) == hoy) e,
    ];
    final antes = [
      for (final e in todas)
        if (e.id != fiesta.id && e.estado != EstadoEvento.cancelado && _dia(e.fechaEvento).isBefore(hoy)) e,
    ]..sort((a, b) => b.fechaEvento.compareTo(a.fechaEvento));
    return [...mismoDia, ...antes];
  }

  /// Qué pasa con [fiesta]. [yaTiene]: si ya tiene alguna fila de precios. [conPrecios]: las
  /// fiestas que tienen alguna (alcanza con las de [candidatas] hasta la primera anterior
  /// que tenga). [cajasAbiertas]: las cajas con ventas sin cerrar de la noche de cada una.
  static ArranqueDeLaFiesta decidir({
    required Evento fiesta,
    required Iterable<Evento> todas,
    required bool yaTiene,
    required Set<String> conPrecios,
    required DateTime ahora,
    Map<String, int> cajasAbiertas = const {},
  }) {
    if (yaTiene) return const ArranqueDeLaFiesta(MotivoDelArranque.yaTiene);
    final hoy = _dia(fiesta.fechaEvento);
    Evento? anterior;
    for (final e in candidatas(fiesta, todas)) {
      if (!conPrecios.contains(e.id)) continue;
      if (_dia(e.fechaEvento) == hoy) return ArranqueDeLaFiesta(MotivoDelArranque.mismoDia, desde: e);
      anterior = e;
      break;
    }
    if (anterior == null) return const ArranqueDeLaFiesta(MotivoDelArranque.sinAnterior);
    if (!laFiestaYaPaso(anterior, ahora)) {
      return ArranqueDeLaFiesta(MotivoDelArranque.anteriorNoPaso, desde: anterior);
    }
    final abiertas = cajasAbiertas[anterior.id] ?? 0;
    if (abiertas > 0) {
      return ArranqueDeLaFiesta(MotivoDelArranque.anteriorConCajasAbiertas, desde: anterior, cajasAbiertas: abiertas);
    }
    return ArranqueDeLaFiesta(MotivoDelArranque.arranca, desde: anterior);
  }

  /// Las cajas con ventas que siguen abiertas en la noche de [fiesta] (la de su fecha).
  static int cajasAbiertasDeLaNoche(Evento fiesta, List<CajaBarra> cajas, List<VentaBarra> ventas) {
    final noche = DiaDeOperacion.delCalendario(fiesta.fechaEvento);
    final conVentas = {for (final v in ventas) v.cajaBarraId};
    return CajasPorDia.de(cajas).abiertasDelDia(noche).where((c) => conVentas.contains(c.id)).length;
  }

  /// Lo que se guarda en [destino], de la fiesta que terminó: sus precios (también las filas
  /// de solo stock, sin tildar), su precio de lista, sus recetas y su recargo, con el stock
  /// que quedó. Lo de un producto dado de baja en CATÁLOGO no pasa.
  static CargaDeLaFiesta armar({
    required String destino,
    required Iterable<PrecioBarra> precios,
    required Iterable<CostoBarra> costos,
    required Iterable<RecetaBarra> recetas,
    required RecargoBarra? recargo,
    required Set<String> productosActivos,
    required Map<String, StockDeProducto> totales,
    required DateTime ahora,
  }) {
    final quedo = LoQueQuedo.de(
      totales: totales,
      recetas: recetas,
      contenidos: {for (final c in costos) c.productoId: c.contenidoCc},
    );
    final nuevos = <PrecioBarra>[];
    for (final p in precios) {
      if (!productosActivos.contains(p.productoId)) continue;
      final q = quedo[p.productoId];
      // Lo que tenía stock pasa con lo que quedó (un trago, sin stock propio); lo que no,
      // sin control.
      final stock = p.stockInicial == null ? null : (q == null ? p.stockInicial : q.stock);
      // Sin tildar y sin stock no hay nada que pasar.
      if (!p.activo && stock == null) continue;
      nuevos.add(PrecioBarra.para(
        eventoId: destino,
        productoId: p.productoId,
        precio: p.precio,
        activo: p.activo,
        orden: p.orden,
        stockInicial: stock,
        avisoStock: stock == null ? null : p.avisoStock,
        ahora: ahora,
      ));
    }
    return CargaDeLaFiesta(
      precios: nuevos,
      costos: [
        for (final c in costos)
          if (productosActivos.contains(c.productoId) && (c.precioLista != null || c.contenidoCc != null))
            CostoBarra.para(
              eventoId: destino,
              productoId: c.productoId,
              precioLista: c.precioLista,
              contenidoCc: c.contenidoCc,
              ahora: ahora,
            ),
      ],
      recetas: [
        for (final r in recetas)
          if (r.activo && productosActivos.contains(r.productoId) && productosActivos.contains(r.ingredienteId))
            RecetaBarra.para(
              eventoId: destino,
              productoId: r.productoId,
              ingredienteId: r.ingredienteId,
              cantidad: r.cantidad,
              unidad: r.unidad,
              ahora: ahora,
            ),
      ],
      recargo: recargo == null ? null : RecargoBarra.para(eventoId: destino, pct: recargo.pct, ahora: ahora),
      quedo: quedo,
    );
  }

  /// **Arranca [fiesta] con lo que quedó de la anterior**, si se puede: decide, arma y
  /// guarda (y manda a subir cada fila). Devuelve lo que pasó y, si arrancó, lo guardado.
  ///
  /// [totalesDe] es el total de cada producto de una fiesta (`stockDeLaFiestaProvider`: el
  /// mismo número que STOCK y PRECIOS). Antes de guardar mira otra vez que la fiesta siga
  /// sin nada: si otro aparato del jefe se adelantó, no pisa nada.
  static Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> hacer({
    required Evento fiesta,
    required Iterable<Evento> todas,
    required BarraDelJefe barra,
    required Future<Map<String, StockDeProducto>> Function(Evento) totalesDe,
    required Future<void> Function(String tabla, String id) subir,
    required String quien,
    required DateTime ahora,
  }) async {
    Future<bool> tiene(String id) async => (await barra.precios(id, conBajas: true)).isNotEmpty;
    final yaTiene = await tiene(fiesta.id);
    final conPrecios = <String>{};
    final cajasAbiertas = <String, int>{};
    if (!yaTiene) {
      final hoy = _dia(fiesta.fechaEvento);
      for (final e in candidatas(fiesta, todas)) {
        if (!await tiene(e.id)) continue;
        conPrecios.add(e.id);
        if (_dia(e.fechaEvento) != hoy) {
          cajasAbiertas[e.id] = cajasAbiertasDeLaNoche(e, await barra.cajas(e.id), await barra.ventas(e.id));
        }
        break;
      }
    }
    final que = decidir(
      fiesta: fiesta,
      todas: todas,
      yaTiene: yaTiene,
      conPrecios: conPrecios,
      ahora: ahora,
      cajasAbiertas: cajasAbiertas,
    );
    if (!que.arranca) return (que: que, carga: null);
    final anterior = que.desde!;
    final carga = armar(
      destino: fiesta.id,
      precios: await barra.precios(anterior.id, conBajas: true),
      costos: await barra.costos(anterior.id),
      recetas: await barra.recetas(anterior.id),
      recargo: await barra.recargo(anterior.id),
      productosActivos: {for (final p in await barra.productos()) if (p.activo) p.id},
      totales: await totalesDe(anterior),
      ahora: ahora,
    );
    if (await tiene(fiesta.id)) return (que: const ArranqueDeLaFiesta(MotivoDelArranque.yaTiene), carga: null);
    for (final p in carga.precios) {
      final g = await barra.guardarPrecio(p, quien: quien);
      unawaited(subir('barra_precios', g.id));
    }
    for (final c in carga.costos) {
      final g = await barra.guardarCosto(c, quien: quien);
      unawaited(subir('barra_costos', g.id));
    }
    for (final r in carga.recetas) {
      final g = await barra.guardarReceta(r, quien: quien);
      unawaited(subir('barra_recetas', g.id));
    }
    if (carga.recargo case final r?) {
      final g = await barra.guardarRecargo(r, quien: quien);
      unawaited(subir('barra_recargos', g.id));
    }
    return (que: que, carga: carga);
  }
}
