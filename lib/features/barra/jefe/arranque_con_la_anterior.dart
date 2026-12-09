import 'dart:math' as math;

import '../../../models/evento.dart';
import '../../common/utils/dia_de_la_fiesta.dart';
import '../../eventos/utils/evento_presentacion.dart';
import '../cuentas/dia_de_operacion.dart';
import '../cuentas/lo_que_quedo.dart';
import '../cuentas/stock_general.dart';
import '../cuentas/stock_de_la_barra.dart';
import '../datos/barra_repositorio.dart';

/// Qué pasa con una fiesta sin nada cargado en la barra.
enum MotivoDelArranque {
  /// Arranca con lo que quedó de la anterior (o de las del día anterior).
  arranca,

  /// Ya tiene algo cargado: no se toca.
  yaTiene,

  /// No hay ninguna fiesta anterior con la barra cargada.
  sinAnterior,

  /// La anterior todavía no se hizo: no hay "lo que quedó" todavía.
  anteriorNoPaso,

  /// La anterior tiene cajas con ventas sin cerrar (o sin subir).
  anteriorConCajasAbiertas,
}

String _nombreYDia(Iterable<Evento> fiestas) {
  final l = fiestas.toList();
  if (l.isEmpty) return '';
  final nombres = [for (final e in l) EventoPresentacion.tituloPrincipal(e)];
  final f = l.first.fechaEvento;
  final juntos = nombres.length == 1
      ? nombres.single
      : '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}';
  return '$juntos (${f.day}/${f.month})';
}

/// Lo que decidió [ArranqueConLaAnterior.decidir], con lo que dice el aviso.
class ArranqueDeLaFiesta {
  final MotivoDelArranque motivo;

  /// Las fiestas del día anterior con la barra cargada (una, o dos el 12 y el 19), de la
  /// más temprana a la más tarde. Lo que quedó en todas pasa sumado.
  final List<Evento> anteriores;

  /// Las otras fiestas de este mismo día que ya tienen la barra cargada: lo que se llevaron
  /// se resta (6-dic-2026, el usuario: "llevaré tanto en esta fiesta y tanto en la otra").
  final List<Evento> hermanas;

  /// Las otras fiestas de este mismo día que todavía no la tienen: el aviso dice que acá se
  /// deja solo lo que se lleva, y que la otra arranca con el resto.
  final List<Evento> otrasDelDia;

  /// La que frena (todavía no se hizo, o tiene cajas sin cerrar).
  final Evento? frena;
  final int cajasAbiertas;

  const ArranqueDeLaFiesta(
    this.motivo, {
    this.anteriores = const [],
    this.hermanas = const [],
    this.otrasDelDia = const [],
    this.frena,
    this.cajasAbiertas = 0,
  });

  bool get arranca => motivo == MotivoDelArranque.arranca;

  /// "TÉCNICA (4/12)", o "GREGORIA MORALES y BUENA VISTA (12/12)".
  String get deDonde => _nombreYDia(anteriores);

  /// Lo que dice el aviso cuando **no** arranca sola; null si no hay nada que decir.
  String? get porQueNo => switch (motivo) {
        MotivoDelArranque.arranca || MotivoDelArranque.yaTiene || MotivoDelArranque.sinAnterior => null,
        MotivoDelArranque.anteriorNoPaso =>
          'Esta fiesta va a arrancar con lo que quede de ${_nombreYDia([frena!])}, después de su noche.',
        MotivoDelArranque.anteriorConCajasAbiertas =>
          '${_nombreYDia([frena!])} tiene ${cajasAbiertas == 1 ? '1 caja' : '$cajasAbiertas cajas'} con ventas sin '
              'cerrar. Cuando se cierren y suban, esta fiesta arranca con lo que quedó.',
      };
}

/// Lo que dice el aviso de arriba de BARRA cuando la fiesta arrancó sola: de dónde (menos lo
/// que se llevó otra fiesta del mismo día), cuántos productos, si hay otra fiesta ese día
/// que todavía no arrancó, y **las botellas de los tragos para contar** (es un cálculo).
/// [nombres]: el nombre de cada producto.
String textoDeLoQueTrajo(ArranqueDeLaFiesta que, CargaDeLaFiesta carga, Map<String, String> nombres) {
  final n = carga.tildados;
  final productos = n == 1 ? '1 producto tildado' : '$n productos tildados';
  final hermanas = [for (final e in que.hermanas) EventoPresentacion.tituloPrincipal(e)];
  final contar = [
    for (final q in carga.paraContar) '${nombres[q.productoId] ?? 'un producto'} ~${q.stock}',
  ];
  final otras = [for (final e in que.otrasDelDia) EventoPresentacion.tituloPrincipal(e)];
  return [
    'Esta fiesta arrancó con lo que quedó de ${que.deDonde}: $productos, con sus precios y el stock que '
        'quedó. Se cambia en PRECIOS.',
    // Las fiestas del mismo día comparten el stock mientras el jefe no lo divida (8-dic-2026).
    if (hermanas.isNotEmpty)
      'Comparte el stock con ${hermanas.join(' y ')}: las dos muestran el mismo total. Si llevás distinto a '
          'cada una, dividilo en STOCK GENERAL.',
    if (otras.isNotEmpty)
      'Ese día también está ${otras.join(' y ')}: el stock queda compartido entre las dos hasta que lo '
          'dividas en STOCK GENERAL.',
    if (contar.isNotEmpty) 'Contá las botellas de los tragos (es un cálculo): ${contar.join(', ')}.',
  ].join('\n');
}

/// Una fiesta de la que sale lo que se carga: lo suyo y lo que quedó.
class OrigenDeLaCarga {
  final DateTime fecha;
  final List<PrecioBarra> precios;
  final List<CostoBarra> costos;
  final List<RecetaBarra> recetas;
  final RecargoBarra? recargo;
  final Map<String, StockDeProducto> totales;

  const OrigenDeLaCarga({
    required this.fecha,
    required this.precios,
    required this.costos,
    required this.recetas,
    required this.recargo,
    required this.totales,
  });
}

/// Lo que se guarda en la fiesta nueva: el mismo armado para el arranque solo y para
/// COPIAR DE OTRA FIESTA.
class CargaDeLaFiesta {
  final List<PrecioBarra> precios;
  final List<CostoBarra> costos;
  final List<RecetaBarra> recetas;
  final RecargoBarra? recargo;

  /// Con cuánto arranca cada producto (con las botellas "más o menos").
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

/// El precio de lista y las recetas de una fiesta anterior (6-dic-2026): de dónde se busca lo
/// que no tiene la del día anterior. Rotonda se cargó a mano, sin precio de lista, y la
/// fiesta siguiente iba a arrancar sin él.
class ListaDeUnaFiesta {
  final Evento fiesta;
  final List<CostoBarra> costos;
  final List<RecetaBarra> recetas;

  const ListaDeUnaFiesta({required this.fiesta, required this.costos, required this.recetas});
}

/// **Lo que le falta a una fiesta ya cargada** (6-dic-2026): el precio de lista de los
/// productos que no lo tienen y las recetas de los tragos que no tienen ninguna, de la fiesta
/// más nueva que los tenga. Nunca pisa nada: lo que la fiesta ya tiene, queda.
class LoQueFalta {
  final List<CostoBarra> costos;
  final List<RecetaBarra> recetas;

  /// De qué fiestas salió, de la más nueva a la más vieja.
  final List<Evento> deDonde;

  const LoQueFalta({required this.costos, required this.recetas, required this.deDonde});

  bool get vacio => costos.isEmpty && recetas.isEmpty;

  /// Cuántos tragos se completaron.
  int get tragos => {for (final r in recetas) r.productoId}.length;
}

/// Lo que dice el aviso de arriba de BARRA cuando se completó una fiesta ya cargada.
String textoDeLoQueFalta(LoQueFalta f) {
  final partes = [
    if (f.costos.isNotEmpty)
      'el precio de lista de ${f.costos.length == 1 ? '1 producto' : '${f.costos.length} productos'}',
    if (f.tragos > 0) 'las recetas de ${f.tragos == 1 ? '1 trago' : '${f.tragos} tragos'}',
  ];
  final de = [for (final e in f.deDonde) _nombreYDia([e])];
  final desde = de.length == 1 ? de.single : '${de.sublist(0, de.length - 1).join(', ')} y ${de.last}';
  return 'A esta fiesta le faltaba ${partes.join(' y ')}: se completó con lo de $desde. Lo que ya tenía no se tocó. '
      'Se cambia en PRECIOS.';
}

/// **Cada fiesta arranca con lo que quedó de la anterior** (6-dic-2026, el usuario: "vamos
/// de fiesta en fiesta sabiendo lo que quedó de la anterior; si estaba tildado, tiene que
/// quedar así para la próxima fiesta salvo que se haga lo contrario").
///
/// **El precio de lista y las recetas no dependen solo de la anterior** (6-dic-2026): lo que
/// la del día anterior no tiene se busca en la más nueva que lo tenga ([armar] con
/// `masViejas`), y a una fiesta ya cargada se le completa lo que le falta ([completar]).
///
/// Cuando el jefe entra en BARRA a una fiesta **sin ninguna fila de precios**, la app trae
/// de la anterior lo tildado, los precios, el precio de lista, las recetas, el recargo y
/// **el stock que quedó** ([LoQueQuedo]), y lo guarda.
///
/// **Dos fiestas el mismo día** (el 12 y el 19; el usuario: "llevaré tanto en esta fiesta y
/// tanto en la otra"): la primera que se abre arranca con todo y ahí se deja lo que se lleva;
/// la otra arranca con **el resto** (lo que quedó menos lo que se llevó la primera). La
/// fiesta que sigue a ese día **junta lo que quedó en las dos** (vuelve al depósito).
///
/// No pasa solo (y el aviso dice por qué) si la anterior todavía no se hizo o tiene cajas
/// con ventas sin cerrar.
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
  /// fiestas que tienen alguna (alcanza con las de [candidatas] hasta el primer día anterior
  /// que tenga alguna). [cajasAbiertas]: las cajas con ventas sin cerrar de la noche de cada una.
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
    final hermanas = <Evento>[], otrasDelDia = <Evento>[], anteriores = <Evento>[];
    DateTime? diaAnterior;
    for (final e in candidatas(fiesta, todas)) {
      final dia = _dia(e.fechaEvento);
      if (dia == hoy) {
        (conPrecios.contains(e.id) ? hermanas : otrasDelDia).add(e);
        continue;
      }
      if (diaAnterior != null && dia != diaAnterior) break;
      if (!conPrecios.contains(e.id)) continue;
      diaAnterior = dia;
      anteriores.add(e);
    }
    if (anteriores.isEmpty) return const ArranqueDeLaFiesta(MotivoDelArranque.sinAnterior);
    anteriores.sort((a, b) => a.fechaEvento.compareTo(b.fechaEvento));
    for (final a in anteriores) {
      if (!laFiestaYaPaso(a, ahora)) {
        return ArranqueDeLaFiesta(MotivoDelArranque.anteriorNoPaso, anteriores: anteriores, frena: a);
      }
    }
    for (final a in anteriores) {
      final abiertas = cajasAbiertas[a.id] ?? 0;
      if (abiertas > 0) {
        return ArranqueDeLaFiesta(
          MotivoDelArranque.anteriorConCajasAbiertas,
          anteriores: anteriores,
          frena: a,
          cajasAbiertas: abiertas,
        );
      }
    }
    return ArranqueDeLaFiesta(
      MotivoDelArranque.arranca,
      anteriores: anteriores,
      hermanas: hermanas,
      otrasDelDia: otrasDelDia,
    );
  }

  /// Las cajas con ventas que siguen abiertas en la noche de [fiesta] (la de su fecha).
  static int cajasAbiertasDeLaNoche(Evento fiesta, List<CajaBarra> cajas, List<VentaBarra> ventas) {
    final noche = DiaDeOperacion.delCalendario(fiesta.fechaEvento);
    final conVentas = {for (final v in ventas) v.cajaBarraId};
    return CajasPorDia.de(cajas).abiertasDelDia(noche).where((c) => conVentas.contains(c.id)).length;
  }

  /// Lo que se carga en las [hermanas] de un mismo día: el stock de cada producto, sumado.
  static Map<String, int> loQueSeLlevaron(Iterable<PrecioBarra> preciosDeLasHermanas) {
    final r = <String, int>{};
    for (final p in preciosDeLasHermanas) {
      final s = p.stockInicial;
      if (s != null) r[p.productoId] = (r[p.productoId] ?? 0) + s;
    }
    return r;
  }

  /// Lo que se guarda en [destino], de las fiestas que terminaron ([origenes]: la anterior,
  /// o las dos del día anterior): los precios (también las filas de solo stock, sin tildar),
  /// el precio de lista, las recetas y el recargo, **con el stock que quedó en todas,
  /// sumado**, menos [yaSeLlevaron] (lo que se cargó otra fiesta de este mismo día), nunca
  /// menos de 0.
  ///
  /// Lo tildado, los precios, el precio de lista, las recetas y el recargo son los de la más
  /// nueva; lo que tiene solo otra, con lo suyo. Lo de un producto dado de baja en
  /// CATÁLOGO no pasa.
  ///
  /// **Las fiestas del mismo día comparten el stock mientras el jefe no lo divida**
  /// (8-dic-2026): [compartidoConLasHermanas] es el total que ya cargó otra fiesta de este
  /// mismo día en cada producto compartido, y esta arranca con ese mismo total (antes, con el
  /// resto); en uno dividido con lo que había anotado, lo que quedó sin repartir.
  /// [yaSeLlevaron] queda para lo dividido sin esa cuenta. De las [origenes] del día anterior, lo que
  /// compartían ([compartidosEntreLasAnteriores]) se cuenta **una sola vez**, y se suma lo que
  /// ese día quedó [sinRepartir].
  static CargaDeLaFiesta armar({
    required String destino,
    required List<OrigenDeLaCarga> origenes,
    required Set<String> productosActivos,
    Map<String, int> yaSeLlevaron = const {},
    Map<String, int> compartidoConLasHermanas = const {},
    Set<String> compartidosEntreLasAnteriores = const {},
    Map<String, int> sinRepartir = const {},
    List<ListaDeUnaFiesta> masViejas = const [],
    required DateTime ahora,
  }) {
    // De la más nueva a la más vieja: la primera que tiene algo, manda.
    final orden = [...origenes]..sort((a, b) => b.fecha.compareTo(a.fecha));
    final quedos = [
      for (final o in orden)
        LoQueQuedo.de(
          totales: o.totales,
          recetas: o.recetas,
          contenidos: {for (final c in o.costos) c.productoId: c.contenidoCc},
        ),
    ];
    final filas = <String, PrecioBarra>{};
    for (final o in orden) {
      for (final p in o.precios) {
        filas.putIfAbsent(p.productoId, () => p);
      }
    }
    final nuevos = <PrecioBarra>[];
    final quedo = <String, QuedoDeUnProducto>{};
    for (final p in filas.values) {
      if (!productosActivos.contains(p.productoId)) continue;
      // Lo que quedó en cada una: con stock, lo que dice [LoQueQuedo] (un trago, sin stock
      // propio); sin stock, nada que sumar.
      int? suma;
      var aproximado = false;
      // Compartido entre las del día anterior: cada una ya cuenta lo de todas, así que va
      // una sola vez; si no dan igual (una no pudo leer a la otra), lo menor: lo que queda
      // de verdad no puede ser más que lo que dice la que sabe más ventas.
      final unaVez = compartidosEntreLasAnteriores.contains(p.productoId);
      for (final (i, o) in orden.indexed) {
        final fila = o.precios.where((x) => x.productoId == p.productoId).firstOrNull;
        if (fila == null || fila.stockInicial == null) continue;
        final q = quedos[i][p.productoId];
        final parte = q == null ? fila.stockInicial : q.stock;
        if (q?.aproximado ?? false) aproximado = true;
        if (parte == null) continue;
        suma = unaVez ? math.min(suma ?? parte, parte) : (suma ?? 0) + parte;
      }
      final r = sinRepartir[p.productoId];
      if (suma != null && r != null) suma += r;
      final compartido = compartidoConLasHermanas[p.productoId];
      final stock = compartido ??
          (suma == null ? null : math.max(0, suma - (yaSeLlevaron[p.productoId] ?? 0)));
      // Sin tildar y sin stock no hay nada que pasar.
      if (!p.activo && stock == null) continue;
      quedo[p.productoId] = QuedoDeUnProducto(productoId: p.productoId, stock: stock, aproximado: aproximado);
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
    // El precio de lista de cada producto, de la más nueva que lo tiene: primero las del día
    // anterior y después las más viejas (una fiesta cargada a mano no corta la cadena).
    final costos = <String, CostoBarra>{};
    for (final lista in [for (final o in orden) o.costos, for (final l in masViejas) l.costos]) {
      for (final c in lista) {
        if (c.precioLista != null || c.contenidoCc != null) costos.putIfAbsent(c.productoId, () => c);
      }
    }
    // Las recetas de cada trago, de la más nueva que lo tiene.
    final recetas = <RecetaBarra>[];
    final tragos = <String>{};
    for (final lista in [for (final o in orden) o.recetas, for (final l in masViejas) l.recetas]) {
      final deEsta = {for (final r in lista) if (r.activo) r.productoId};
      for (final r in lista) {
        if (r.activo && !tragos.contains(r.productoId)) recetas.add(r);
      }
      tragos.addAll(deEsta);
    }
    final recargo = orden.map((o) => o.recargo).whereType<RecargoBarra>().firstOrNull;
    return CargaDeLaFiesta(
      precios: nuevos,
      costos: [
        for (final c in costos.values)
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
          if (productosActivos.contains(r.productoId) && productosActivos.contains(r.ingredienteId))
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

  /// **Lo que le falta a [destino], que ya tiene precios** (6-dic-2026): el precio de lista
  /// de cada producto suyo (y de las botellas de sus recetas) que no tiene **ninguna** fila de
  /// precio de lista, y las recetas de cada trago suyo que no tiene **ninguna** fila de receta
  /// (una sacada a propósito queda como fila apagada: no se completa). De [anteriores], de la
  /// más nueva a la más vieja: la primera que lo tiene, manda. Lo de un producto dado de baja
  /// no pasa. **Nunca pisa nada.**
  static LoQueFalta completar({
    required String destino,
    required List<PrecioBarra> precios,
    required List<CostoBarra> costos,
    required List<RecetaBarra> recetas,
    Set<String> tragosConReceta = const {},
    required List<ListaDeUnaFiesta> anteriores,
    required Set<String> productosActivos,
    required DateTime ahora,
  }) {
    final suyos = {for (final p in precios) if (productosActivos.contains(p.productoId)) p.productoId};
    final deDonde = <Evento>[];
    void anotar(Evento e) {
      if (!deDonde.any((x) => x.id == e.id)) deDonde.add(e);
    }

    // Las recetas: cada trago suyo sin ninguna fila, de la más nueva que lo tiene.
    final conReceta = {for (final r in recetas) r.productoId, ...tragosConReceta};
    final nuevasRecetas = <RecetaBarra>[];
    for (final trago in suyos.difference(conReceta)) {
      for (final l in anteriores) {
        final de = [
          for (final r in l.recetas)
            if (r.productoId == trago && r.activo && productosActivos.contains(r.ingredienteId)) r,
        ];
        if (de.isEmpty) continue;
        anotar(l.fiesta);
        for (final r in de) {
          nuevasRecetas.add(RecetaBarra.para(
            eventoId: destino,
            productoId: r.productoId,
            ingredienteId: r.ingredienteId,
            cantidad: r.cantidad,
            unidad: r.unidad,
            ahora: ahora,
          ));
        }
        break;
      }
    }
    // El precio de lista: lo suyo y las botellas de sus recetas (las que tenía y las nuevas).
    final conLista = {for (final c in costos) c.productoId};
    final necesitan = {
      ...suyos,
      for (final r in [...recetas, ...nuevasRecetas])
        if (r.activo && productosActivos.contains(r.ingredienteId)) r.ingredienteId,
    }.difference(conLista);
    final nuevosCostos = <CostoBarra>[];
    for (final id in necesitan) {
      for (final l in anteriores) {
        final c = l.costos.where((c) => c.productoId == id).firstOrNull;
        if (c == null || (c.precioLista == null && c.contenidoCc == null)) continue;
        anotar(l.fiesta);
        nuevosCostos.add(CostoBarra.para(
          eventoId: destino,
          productoId: id,
          precioLista: c.precioLista,
          contenidoCc: c.contenidoCc,
          ahora: ahora,
        ));
        break;
      }
    }
    deDonde.sort((a, b) => b.fechaEvento.compareTo(a.fechaEvento));
    return LoQueFalta(costos: nuevosCostos, recetas: nuevasRecetas, deDonde: deDonde);
  }

  /// El precio de lista y las recetas de las fiestas antes de [fiesta] (y las de su mismo
  /// día), de la más nueva a la más vieja, salvo [sin]; hasta [hasta] fiestas. Las que no
  /// tienen nada no se devuelven.
  static Future<List<ListaDeUnaFiesta>> leerListas(
    Evento fiesta,
    Iterable<Evento> todas,
    BarraDelJefe barra, {
    Set<String> sin = const {},
    int hasta = 8,
  }) async {
    final r = <ListaDeUnaFiesta>[];
    for (final e in candidatas(fiesta, todas).where((e) => !sin.contains(e.id)).take(hasta)) {
      final costos = await barra.costos(e.id);
      final recetas = await barra.recetas(e.id);
      if (costos.isEmpty && recetas.isEmpty) continue;
      r.add(ListaDeUnaFiesta(fiesta: e, costos: costos, recetas: recetas));
    }
    return r;
  }

  /// **Prepara lo que le falta a [fiesta], si ya tiene precios** (6-dic-2026): el precio de
  /// lista y las recetas ([completar]; un trago con la receta sacada a propósito, fila
  /// apagada, no se completa: [BarraDelJefe.tragosConReceta]). Null si no tiene precios o no
  /// le falta nada. **No
  /// guarda nada:** lo guarda BARRA (`_guardarLoQueFalta`, con la llave del modo jefe). Al
  /// final lee otra vez la fiesta: lo que otro aparato del jefe completó mientras tanto no
  /// se vuelve a escribir.
  static Future<LoQueFalta?> prepararLoQueFalta({
    required Evento fiesta,
    required Iterable<Evento> todas,
    required BarraDelJefe barra,
    required DateTime ahora,
  }) async {
    final precios = await barra.precios(fiesta.id, conBajas: true);
    if (precios.isEmpty) return null;
    final productosActivos = {for (final p in await barra.productos()) if (p.activo) p.id};
    Future<LoQueFalta> calcular(List<ListaDeUnaFiesta> listas) async => completar(
          destino: fiesta.id,
          precios: precios,
          costos: await barra.costos(fiesta.id),
          recetas: await barra.recetas(fiesta.id),
          tragosConReceta: await barra.tragosConReceta(fiesta.id),
          anteriores: listas,
          productosActivos: productosActivos,
          ahora: ahora,
        );
    final listas = await leerListas(fiesta, todas, barra);
    if (listas.isEmpty) return null;
    final primera = await calcular(listas);
    if (primera.vacio) return null;
    final otraVez = await calcular(listas);
    return otraVez.vacio ? null : otraVez;
  }

  /// Lo de [e] para [armar], leído de [barra].
  static Future<OrigenDeLaCarga> leerOrigen(
    Evento e,
    BarraDelJefe barra,
    Future<Map<String, StockDeProducto>> Function(Evento) totalesDe,
  ) async =>
      OrigenDeLaCarga(
        fecha: e.fechaEvento,
        precios: await barra.precios(e.id, conBajas: true),
        costos: await barra.costos(e.id),
        recetas: await barra.recetas(e.id),
        recargo: await barra.recargo(e.id),
        totales: await totalesDe(e),
      );

  /// **Prepara el arranque de [fiesta] con lo que quedó de la anterior**, si se puede:
  /// decide y arma. Devuelve lo que pasó y, si arranca, lo que hay que guardar. **No guarda
  /// nada:** lo guarda BARRA (`_guardarElArranque`, con la llave del modo jefe, como todo
  /// guardado de `jefe/`; `test/solo_modo_jefe_test.dart`).
  ///
  /// [totalesDe] es el total de cada producto de una fiesta (`stockDeLaFiestaProvider`: el
  /// mismo número que STOCK y PRECIOS). Al final mira otra vez que la fiesta siga sin nada:
  /// si otro aparato del jefe se adelantó, no arma nada.
  static Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> preparar({
    required Evento fiesta,
    required Iterable<Evento> todas,
    required BarraDelJefe barra,
    required Future<Map<String, StockDeProducto>> Function(Evento) totalesDe,
    required DateTime ahora,
  }) async {
    Future<bool> tiene(String id) async => (await barra.precios(id, conBajas: true)).isNotEmpty;
    final yaTiene = await tiene(fiesta.id);
    final conPrecios = <String>{};
    final cajasAbiertas = <String, int>{};
    if (!yaTiene) {
      final hoy = _dia(fiesta.fechaEvento);
      DateTime? diaAnterior;
      for (final e in candidatas(fiesta, todas)) {
        final dia = _dia(e.fechaEvento);
        if (dia != hoy && diaAnterior != null && dia != diaAnterior) break;
        if (!await tiene(e.id)) continue;
        conPrecios.add(e.id);
        if (dia != hoy) {
          diaAnterior = dia;
          cajasAbiertas[e.id] = cajasAbiertasDeLaNoche(e, await barra.cajas(e.id), await barra.ventas(e.id));
        }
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
    // Las fiestas del mismo día comparten el stock mientras el jefe no lo divida (8-dic-2026).
    final delDiaHoy = await barra.stockDelDia(diaDeLasFiestas(fiesta.fechaEvento));
    final divididosHoy = {for (final d in delDiaHoy) if (d.dividido) d.productoId};
    final deLasHermanas = [for (final h in que.hermanas) ...await barra.precios(h.id, conBajas: true)];
    final compartido = <String, int>{};
    for (final p in deLasHermanas) {
      final s = p.stockInicial;
      if (s == null || divididosHoy.contains(p.productoId)) continue;
      compartido[p.productoId] = math.max(compartido[p.productoId] ?? 0, s);
    }
    // Lo dividido con lo que había anotado: esta se lleva lo que quedó sin repartir.
    if (que.hermanas.isNotEmpty) {
      final llevan = loQueSeLlevaron([for (final p in deLasHermanas) if (divididosHoy.contains(p.productoId)) p]);
      for (final d in delDiaHoy) {
        if (!d.dividido || d.total == null) continue;
        compartido[d.productoId] = math.max(0, d.total! - (llevan[d.productoId] ?? 0));
      }
    }
    // Del día anterior: lo compartido se cuenta una vez, y se suma lo que quedó sin repartir.
    final origenes = [for (final a in que.anteriores) await leerOrigen(a, barra, totalesDe)];
    final delDiaAnterior = que.anteriores.isEmpty
        ? const <StockDelDia>[]
        : await barra.stockDelDia(diaDeLasFiestas(que.anteriores.first.fechaEvento));
    final divididosAntes = {for (final d in delDiaAnterior) if (d.dividido) d.productoId};
    final conStock = <String, int>{};
    for (final o in origenes) {
      for (final p in o.precios) {
        if (p.stockInicial != null) conStock[p.productoId] = (conStock[p.productoId] ?? 0) + 1;
      }
    }
    final carga = armar(
      destino: fiesta.id,
      origenes: origenes,
      productosActivos: {for (final p in await barra.productos()) if (p.activo) p.id},
      yaSeLlevaron: loQueSeLlevaron([
        for (final p in deLasHermanas)
          if (divididosHoy.contains(p.productoId)) p,
      ]),
      compartidoConLasHermanas: compartido,
      compartidosEntreLasAnteriores: {
        for (final e in conStock.entries)
          if (e.value > 1 && !divididosAntes.contains(e.key)) e.key,
      },
      sinRepartir: sinRepartirDelDia(delDia: delDiaAnterior, precios: [for (final o in origenes) ...o.precios]),
      // El precio de lista y las recetas que la anterior no tiene, de las más viejas.
      masViejas: await leerListas(fiesta, todas, barra, sin: {for (final a in que.anteriores) a.id}),
      ahora: ahora,
    );
    if (await tiene(fiesta.id)) return (que: const ArranqueDeLaFiesta(MotivoDelArranque.yaTiene), carga: null);
    return (que: que, carga: carga);
  }
}
