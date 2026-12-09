// Cada fiesta arranca con lo que quedó de la anterior (6-dic-2026, el usuario: "vamos de
// fiesta en fiesta sabiendo lo que quedó de la anterior; si estaba tildado, tiene que
// quedar así para la próxima fiesta salvo que se haga lo contrario").
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/stock_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/arranque_con_la_anterior.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/barra_en_memoria.dart';

final _tecnica = fiestaDePrueba(BarraEnPrueba.id(4), 'TÉCNICA', DateTime(2026, 12, 4, 21));
final _rotonda = fiestaDePrueba(BarraEnPrueba.id(6), 'ROTONDA', DateTime(2026, 12, 6, 21));
final _siete = fiestaDePrueba(BarraEnPrueba.id(7), 'LA DEL 7', DateTime(2026, 12, 7, 21));

/// El 6-dic a la mañana: la Técnica ya pasó, Rotonda es hoy.
final _ahora = DateTime(2026, 12, 6, 10);

StockDeProducto _t(String id, int? inicial, int vendido) =>
    StockDeProducto(productoId: id, inicial: inicial, aviso: null, vendido: vendido);

/// Una Técnica como la de verdad, en chico: agua y corona sueltas, el fernet que no se vende
/// solo (stock, sin tildar), el TRAGO FERNET con su receta por cc, el hielo sin stock, un
/// producto que después se dio de baja y una lata sin tildar y sin stock (nada que pasar).
class _Mundo {
  final barra = BarraEnMemoria();
  late final agua = barra.producto('AGUA 600');
  late final corona = barra.producto('CORONA 710');
  late final fernet = barra.producto('FERNET BRANCA 750');
  late final trago = barra.producto('TRAGO FERNET', categoria: 'Tragos');
  late final hielo = barra.producto('Hielo');
  late final vieja = barra.producto('PRODUCTO VIEJO');
  late final lata = barra.producto('LATA SIN NADA');
  final subidas = <String>[];

  _Mundo() {
    final r = barra.reloj();
    barra.precio(_tecnica.id, agua, 2000, orden: 1, stock: 720, aviso: 50);
    barra.precio(_tecnica.id, corona, 6000, orden: 2, stock: 120);
    barra.preciosGuardados.add(PrecioBarra.para(
      eventoId: _tecnica.id, productoId: fernet.id, precio: 0, activo: false, stockInicial: 60, ahora: r));
    barra.precio(_tecnica.id, trago, 5000, orden: 3, stock: 100);
    barra.precio(_tecnica.id, hielo, 1000, orden: 4);
    barra.precio(_tecnica.id, vieja, 500, orden: 5, stock: 10);
    barra.preciosGuardados.add(PrecioBarra.para(
      eventoId: _tecnica.id, productoId: lata.id, precio: 0, activo: false, ahora: r));
    barra.costosGuardados.addAll([
      CostoBarra.para(eventoId: _tecnica.id, productoId: agua.id, precioLista: 700, ahora: r),
      CostoBarra.para(eventoId: _tecnica.id, productoId: fernet.id, precioLista: 15000, contenidoCc: 750, ahora: r),
      CostoBarra.para(eventoId: _tecnica.id, productoId: vieja.id, precioLista: 100, ahora: r),
    ]);
    barra.recetasGuardadas.add(RecetaBarra.para(
      eventoId: _tecnica.id,
      productoId: trago.id,
      ingredienteId: fernet.id,
      cantidad: 150,
      unidad: UnidadDeReceta.cc,
      ahora: r,
    ));
    barra.recargosGuardados.add(RecargoBarra.para(eventoId: _tecnica.id, pct: 5, ahora: r));
    // El producto viejo se dio de baja en CATÁLOGO.
    final i = barra.productosGuardados.indexWhere((p) => p.id == vieja.id);
    barra.productosGuardados[i] = ProductoBarra(
      id: vieja.id,
      nombre: vieja.nombre,
      activo: false,
      createdAt: vieja.createdAt,
      updatedAt: vieja.updatedAt,
    );
  }

  /// Lo que quedó de la Técnica (lo que daría STOCK).
  Map<String, StockDeProducto> get totalesTecnica => {
        agua.id: _t(agua.id, 720, 42),
        corona.id: _t(corona.id, 120, 125),
        fernet.id: _t(fernet.id, 60, 0),
        trago.id: _t(trago.id, 100, 141),
        hielo.id: _t(hielo.id, null, 37),
        vieja.id: _t(vieja.id, 10, 0),
      };

  Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> arrancar(
    Evento fiesta, {
    List<Evento>? todas,
    DateTime? ahora,
    Map<String, Map<String, StockDeProducto>>? totales,
  }) =>
      guardarLoPreparado(
        barra,
        ArranqueConLaAnterior.preparar(
          fiesta: fiesta,
          todas: todas ?? [_tecnica, _rotonda, _siete],
          barra: barra,
          totalesDe: (e) async => (totales ?? {_tecnica.id: totalesTecnica})[e.id] ?? const {},
          ahora: ahora ?? _ahora,
        ),
        subidas,
      );

  PrecioBarra? precioDe(String evento, ProductoBarra p) =>
      barra.preciosGuardados.where((x) => x.eventoId == evento && x.productoId == p.id).firstOrNull;
}

/// Lo que hace BARRA con lo preparado (`_guardarElArranque`): guarda cada fila y la manda a
/// subir. Acá, en la barra en memoria.
Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> guardarLoPreparado(
  BarraEnMemoria barra,
  Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> preparado,
  List<String> subidas,
) async {
  final r = await preparado;
  final carga = r.carga;
  if (carga == null) return r;
  for (final p in carga.precios) {
    subidas.add('barra_precios ${(await barra.guardarPrecio(p, quien: 'Jefe')).id}');
  }
  for (final c in carga.costos) {
    subidas.add('barra_costos ${(await barra.guardarCosto(c, quien: 'Jefe')).id}');
  }
  for (final x in carga.recetas) {
    subidas.add('barra_recetas ${(await barra.guardarReceta(x, quien: 'Jefe')).id}');
  }
  if (carga.recargo case final x?) {
    subidas.add('barra_recargos ${(await barra.guardarRecargo(x, quien: 'Jefe')).id}');
  }
  return r;
}

void main() {
  test('Rotonda vacía arranca sola con lo que quedó de la Técnica: tildes, precios, stock, lista, recetas y recargo',
      () async {
    final m = _Mundo();
    final r = await m.arrancar(_rotonda);
    expect(r.que.motivo, MotivoDelArranque.arranca);
    expect(r.que.anteriores.single.id, _tecnica.id);

    final agua = m.precioDe(_rotonda.id, m.agua)!;
    expect(agua.activo, isTrue);
    expect(agua.precio, 2000);
    expect(agua.stockInicial, 678, reason: '720 − 42');
    expect(agua.avisoStock, 50);
    expect(agua.orden, 1);
    expect(m.precioDe(_rotonda.id, m.corona)!.stockInicial, 0, reason: 'lo vendido de más pasa como 0');
    // El fernet: sin tildar, con lo que quedó menos lo que se fue en los tragos.
    final fernet = m.precioDe(_rotonda.id, m.fernet)!;
    expect(fernet.activo, isFalse);
    expect(fernet.stockInicial, 31, reason: '141 × 150 cc ÷ 750 = 28,2 → 29');
    expect(r.carga!.paraContar.map((q) => q.productoId), [m.fernet.id]);
    // El trago: tildado, sin stock propio (lo limita el fernet).
    final trago = m.precioDe(_rotonda.id, m.trago)!;
    expect(trago.activo, isTrue);
    expect(trago.stockInicial, isNull);
    expect(m.precioDe(_rotonda.id, m.hielo)!.stockInicial, isNull, reason: 'sin control sigue sin control');
    expect(m.precioDe(_rotonda.id, m.vieja), isNull, reason: 'lo dado de baja en CATÁLOGO no pasa');
    expect(m.precioDe(_rotonda.id, m.lata), isNull, reason: 'sin tildar y sin stock: nada que pasar');

    final costos = {for (final c in m.barra.costosGuardados) if (c.eventoId == _rotonda.id) c.productoId: c};
    expect(costos.keys.toSet(), {m.agua.id, m.fernet.id});
    expect(costos[m.fernet.id]!.contenidoCc, 750);
    expect(costos[m.agua.id]!.precioLista, 700);
    final recetas = [for (final x in m.barra.recetasGuardadas) if (x.eventoId == _rotonda.id) x];
    expect(recetas.single.ingredienteId, m.fernet.id);
    expect(recetas.single.cantidad, 150);
    expect((await m.barra.recargo(_rotonda.id))!.pct, 5);
    // Cada fila, mandada a subir.
    expect(m.subidas.where((s) => s.startsWith('barra_precios ')), hasLength(5));
    expect(m.subidas, contains(startsWith('barra_recargos ')));
  });

  test('con algo cargado no se toca', () async {
    final m = _Mundo();
    m.barra.precio(_rotonda.id, m.agua, 2500, stock: 5);
    final antes = m.barra.preciosGuardados.length;
    final r = await m.arrancar(_rotonda);
    expect(r.que.motivo, MotivoDelArranque.yaTiene);
    expect(r.que.porQueNo, isNull);
    expect(m.barra.preciosGuardados, hasLength(antes));
  });

  test('sin ninguna fiesta anterior con la barra cargada no pasa nada', () async {
    final m = _Mundo();
    final r = await m.arrancar(_rotonda, todas: [_rotonda, _siete]);
    expect(r.que.motivo, MotivoDelArranque.sinAnterior);
    expect(r.que.porQueNo, isNull);
  });

  test('la anterior todavía no se hizo: no arranca, y dice cuándo', () async {
    final m = _Mundo();
    // El 3-dic: la Técnica es mañana.
    final r = await m.arrancar(_rotonda, ahora: DateTime(2026, 12, 3, 10));
    expect(r.que.motivo, MotivoDelArranque.anteriorNoPaso);
    expect(r.que.porQueNo, contains('después de su noche'));
    expect(m.precioDe(_rotonda.id, m.agua), isNull);
  });

  test('la noche siguiente pasa recién al mediodía (el corte de la barra)', () async {
    final m = _Mundo();
    // Rotonda con su barra cargada y la del 7 vacía: el 7 a la mañana Rotonda sigue siendo
    // "la de anoche"; al mediodía ya pasó.
    m.barra.precio(_rotonda.id, m.agua, 2000, stock: 678);
    final manana = await m.arrancar(_siete, ahora: DateTime(2026, 12, 7, 10));
    expect(manana.que.motivo, MotivoDelArranque.anteriorNoPaso);
    final mediodia = await m.arrancar(
      _siete,
      ahora: DateTime(2026, 12, 7, 12, 30),
      totales: {_rotonda.id: {m.agua.id: _t(m.agua.id, 678, 100)}},
    );
    expect(mediodia.que.motivo, MotivoDelArranque.arranca);
    expect(mediodia.que.anteriores.single.id, _rotonda.id);
  });

  test('la anterior con cajas con ventas sin cerrar: no arranca, y lo dice', () async {
    final m = _Mundo();
    final caja = CajaBarra.abrir(eventoId: _tecnica.id, numeroCaja: 1, sede: 'Barra 1', ahora: DateTime(2026, 12, 4, 22));
    final vacia = CajaBarra.abrir(eventoId: _tecnica.id, numeroCaja: 2, sede: 'Barra 1', ahora: DateTime(2026, 12, 4, 22));
    m.barra.cajasGuardadas.addAll([caja, vacia]);
    m.barra.ventasGuardadas.add(VentaBarra.nueva(
      cajaBarraId: caja.id,
      eventoId: _tecnica.id,
      numero: 1,
      renglones: [RenglonVenta(productoId: m.agua.id, nombre: 'AGUA 600', precio: 2000, cantidad: 1)],
      medio: MedioBarra.efectivo,
      efectivo: 2000,
      ahora: DateTime(2026, 12, 4, 23),
    ));
    final r = await m.arrancar(_rotonda);
    expect(r.que.motivo, MotivoDelArranque.anteriorConCajasAbiertas);
    expect(r.que.cajasAbiertas, 1, reason: 'la caja sin ventas no frena');
    expect(r.que.porQueNo, contains('1 caja con ventas sin cerrar'));
    expect(m.precioDe(_rotonda.id, m.agua), isNull);
  });

  // Dos fiestas el mismo día (el 12 y el 19; el usuario: "llevaré tanto en esta fiesta y tanto
  // en la otra"). Hasta este cambio la segunda no arrancaba sola.
  group('dos fiestas el mismo día', () {
    final otra = fiestaDePrueba(BarraEnPrueba.id(66), 'OTRA DEL 6', DateTime(2026, 12, 6, 23));
    final todas = [_tecnica, _rotonda, otra, _siete];
    Map<String, String> nombres(_Mundo m) => {for (final p in m.barra.productosGuardados) p.id: p.nombre};

    /// Lo que el jefe dejó en Rotonda: [agua] aguas (bajó el resto).
    void dejarEnRotonda(_Mundo m, int agua) {
      final i = m.barra.preciosGuardados.indexWhere((p) => p.eventoId == _rotonda.id && p.productoId == m.agua.id);
      final a = m.barra.preciosGuardados[i];
      m.barra.preciosGuardados[i] = PrecioBarra.para(
          eventoId: a.eventoId, productoId: a.productoId, precio: a.precio, orden: a.orden, stockInicial: agua,
          avisoStock: a.avisoStock, ahora: m.barra.reloj());
    }

    // 8-dic-2026, el usuario: "si el jefe no dividió, muestra el total en ambas fiestas". Las
    // fiestas del mismo día **comparten el stock mientras el jefe no lo divida** (antes, la
    // otra arrancaba con el resto).
    void dividir(_Mundo m, String productoId, int total) => m.barra.stockDelDiaGuardado.add(
          StockDelDia.para(dia: '2026-12-06', productoId: productoId, dividido: true, total: total, ahora: m.barra.reloj()),
        );

    test('la primera que se abre arranca con todo y el aviso dice que el stock queda compartido', () async {
      final m = _Mundo();
      final r = await m.arrancar(_rotonda, todas: todas);
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect(r.que.otrasDelDia.single.id, otra.id);
      expect(m.precioDe(_rotonda.id, m.agua)!.stockInicial, 678);
      expect(textoDeLoQueTrajo(r.que, r.carga!, nombres(m)),
          contains('Ese día también está OTRA DEL 6: el stock queda compartido entre las dos hasta que lo '
              'dividas en STOCK GENERAL.'));
    });

    test('sin dividir, la otra arranca con el mismo total que la primera (compartido)', () async {
      final m = _Mundo();
      await m.arrancar(_rotonda, todas: todas);
      dejarEnRotonda(m, 400);
      final r = await m.arrancar(otra, todas: todas);
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect(r.que.hermanas.single.id, _rotonda.id);
      expect(r.que.anteriores.single.id, _tecnica.id);
      expect(m.precioDe(otra.id, m.agua)!.stockInicial, 400, reason: 'el mismo total que Rotonda');
      expect(m.precioDe(otra.id, m.fernet)!.stockInicial, m.precioDe(_rotonda.id, m.fernet)!.stockInicial);
      expect(m.precioDe(otra.id, m.corona)!.stockInicial, m.precioDe(_rotonda.id, m.corona)!.stockInicial);
      // Lo tildado y los precios, de la anterior.
      expect(m.precioDe(otra.id, m.agua)!.precio, 2000);
      expect(m.precioDe(otra.id, m.trago)!.activo, isTrue);
      final texto = textoDeLoQueTrajo(r.que, r.carga!, nombres(m));
      expect(texto, contains('Esta fiesta arrancó con lo que quedó de TÉCNICA (4/12):'));
      expect(texto, contains('Comparte el stock con ROTONDA: las dos muestran el mismo total.'));
      expect(texto, isNot(contains('Ese día también está')), reason: 'las dos ya arrancaron');
    });

    test('dividido, la otra arranca con el resto: lo que quedó menos lo que se llevó la primera', () async {
      final m = _Mundo();
      await m.arrancar(_rotonda, todas: todas);
      dejarEnRotonda(m, 400);
      dividir(m, m.agua.id, 678);
      final r = await m.arrancar(otra, todas: todas);
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect(m.precioDe(otra.id, m.agua)!.stockInicial, 278, reason: '678 − 400');
    });

    test('la fiesta que sigue: lo compartido se cuenta una vez; lo dividido se suma, con lo sin repartir', () async {
      final m = _Mundo();
      await m.arrancar(_rotonda, todas: todas);
      dejarEnRotonda(m, 400);
      dividir(m, m.agua.id, 700);
      await m.arrancar(otra, todas: todas);
      final r = await m.arrancar(
        _siete,
        todas: todas,
        ahora: DateTime(2026, 12, 7, 13),
        totales: {
          // Rotonda vendió 100 aguas y le entraron 50 (ENTRÓ MERCADERÍA); la otra vendió 78.
          // Corona compartida: las dos dicen lo mismo (el total de las dos).
          _rotonda.id: {
            m.agua.id: StockDeProducto(productoId: m.agua.id, inicial: 400, aviso: null, vendido: 100, entro: 50),
            m.corona.id: _t(m.corona.id, 31, 11),
          },
          otra.id: {
            m.agua.id: _t(m.agua.id, 300, 78),
            m.corona.id: _t(m.corona.id, 31, 11),
          },
        },
      );
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect([for (final e in r.que.anteriores) e.id], [_rotonda.id, otra.id]);
      expect(m.precioDe(otra.id, m.agua)!.stockInicial, 300, reason: '700 − 400');
      expect(m.precioDe(_siete.id, m.agua)!.stockInicial, (400 + 50 - 100) + (300 - 78),
          reason: 'dividido: lo de cada una (no quedó nada sin repartir: 700 − 400 − 300)');
      expect(m.precioDe(_siete.id, m.corona)!.stockInicial, 20, reason: 'compartido: una sola vez, no 40');
      expect(textoDeLoQueTrajo(r.que, r.carga!, nombres(m)),
          contains('Esta fiesta arrancó con lo que quedó de ROTONDA y OTRA DEL 6 (6/12)'));
    });

    test('lo que quedó sin repartir no se pierde: pasa a la que sigue', () async {
      final m = _Mundo();
      await m.arrancar(_rotonda, todas: todas);
      dejarEnRotonda(m, 400);
      dividir(m, m.agua.id, 678);
      await m.arrancar(otra, todas: todas);
      // La otra se lleva 200 de las 278: quedan 78 sin repartir.
      final i = m.barra.preciosGuardados.indexWhere((p) => p.eventoId == otra.id && p.productoId == m.agua.id);
      m.barra.preciosGuardados[i] = m.barra.preciosGuardados[i].conCambios(stockInicial: 200);
      final r = await m.arrancar(
        _siete,
        todas: todas,
        ahora: DateTime(2026, 12, 7, 13),
        totales: {
          _rotonda.id: {m.agua.id: _t(m.agua.id, 400, 100)},
          otra.id: {m.agua.id: _t(m.agua.id, 200, 50)},
        },
      );
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect(m.precioDe(_siete.id, m.agua)!.stockInicial, 300 + 150 + 78);
    });

    test('si una de las dos del día anterior tiene cajas con ventas sin cerrar, no arranca y dice cuál', () async {
      final m = _Mundo();
      await m.arrancar(_rotonda, todas: todas);
      await m.arrancar(otra, todas: todas);
      final caja = CajaBarra.abrir(eventoId: otra.id, numeroCaja: 1, sede: 'Barra 1', ahora: DateTime(2026, 12, 6, 23, 30));
      m.barra.cajasGuardadas.add(caja);
      m.barra.ventasGuardadas.add(VentaBarra.nueva(
        cajaBarraId: caja.id,
        eventoId: otra.id,
        numero: 1,
        renglones: [RenglonVenta(productoId: m.agua.id, nombre: 'AGUA 600', precio: 2000, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 2000,
        ahora: DateTime(2026, 12, 6, 23, 40),
      ));
      final r = await m.arrancar(_siete, todas: todas, ahora: DateTime(2026, 12, 7, 13), totales: const {});
      expect(r.que.motivo, MotivoDelArranque.anteriorConCajasAbiertas);
      expect(r.que.porQueNo, startsWith('OTRA DEL 6 (6/12) tiene 1 caja con ventas sin cerrar'));
      expect(m.precioDe(_siete.id, m.agua), isNull);
    });
  });

  test('una fiesta cancelada no cuenta como la anterior', () async {
    final m = _Mundo();
    final cancelada = Evento(
      id: BarraEnPrueba.id(5),
      clienteId: 'c',
      tipo: 'Recepción',
      fechaEvento: DateTime(2026, 12, 5, 21),
      estado: EstadoEvento.cancelado,
      modalidad: 'masivo',
      encabezadoEvento: 'CANCELADA',
    );
    m.barra.precio(cancelada.id, m.agua, 9999, stock: 1);
    final r = await m.arrancar(_rotonda, todas: [_tecnica, cancelada, _rotonda]);
    expect(r.que.anteriores.single.id, _tecnica.id);
  });

  test('la cadena: lo que queda de Rotonda arranca la del 7 (con lo que se cambió en Rotonda)', () async {
    final m = _Mundo();
    await m.arrancar(_rotonda);
    // En Rotonda el jefe destildó la corona y le subió el precio al agua.
    final i = m.barra.preciosGuardados.indexWhere((p) => p.eventoId == _rotonda.id && p.productoId == m.corona.id);
    final c = m.barra.preciosGuardados[i];
    m.barra.preciosGuardados[i] = PrecioBarra.para(
      eventoId: c.eventoId, productoId: c.productoId, precio: c.precio, activo: false, ahora: m.barra.reloj());
    final j = m.barra.preciosGuardados.indexWhere((p) => p.eventoId == _rotonda.id && p.productoId == m.agua.id);
    final a = m.barra.preciosGuardados[j];
    m.barra.preciosGuardados[j] = PrecioBarra.para(
      eventoId: a.eventoId, productoId: a.productoId, precio: 2500, orden: a.orden, stockInicial: a.stockInicial,
      ahora: m.barra.reloj());
    final r = await m.arrancar(
      _siete,
      ahora: DateTime(2026, 12, 7, 13),
      totales: {_rotonda.id: {m.agua.id: _t(m.agua.id, 678, 100), m.fernet.id: _t(m.fernet.id, 31, 0)}},
    );
    expect(r.que.anteriores.single.id, _rotonda.id);
    final agua = m.precioDe(_siete.id, m.agua)!;
    expect(agua.precio, 2500);
    expect(agua.stockInicial, 578, reason: '678 − 100');
    expect(m.precioDe(_siete.id, m.corona), isNull, reason: 'destildada y sin stock en Rotonda: no pasa');
  });

  test('si otro aparato se adelantó mientras se armaba, no pisa nada', () async {
    final m = _Mundo();
    final r = await ArranqueConLaAnterior.preparar(
      fiesta: _rotonda,
      todas: [_tecnica, _rotonda],
      barra: m.barra,
      totalesDe: (e) async {
        // Mientras se lee lo de la Técnica, otro aparato del jefe carga Rotonda.
        m.barra.precio(_rotonda.id, m.agua, 3000, stock: 1);
        return m.totalesTecnica;
      },
      ahora: _ahora,
    );
    expect(r.carga, isNull);
    expect(r.que.motivo, MotivoDelArranque.yaTiene);
    expect([for (final p in m.barra.preciosGuardados) if (p.eventoId == _rotonda.id) p], hasLength(1));
  });

  // 6-dic-2026: Rotonda se cargó a mano (antes de la 6.9.15) y quedó sin precio de lista ni
  // recetas; la fiesta siguiente iba a arrancar desde Rotonda, también sin ellos.
  group('el precio de lista y las recetas, de la fiesta más nueva que los tenga', () {
    final dos = fiestaDePrueba(BarraEnPrueba.id(2), 'LA DEL 2', DateTime(2026, 12, 2, 21));

    /// Una fiesta del 2 con el precio de lista de la corona (la Técnica no lo tiene) y otro
    /// del agua (la Técnica sí: manda la Técnica), y una receta del hielo con corona.
    _Mundo conLaDelDos() {
      final m = _Mundo();
      final r = m.barra.reloj();
      m.barra.precio(dos.id, m.corona, 6000, stock: 10);
      m.barra.costosGuardados.addAll([
        CostoBarra.para(eventoId: dos.id, productoId: m.corona.id, precioLista: 4500, ahora: r),
        CostoBarra.para(eventoId: dos.id, productoId: m.agua.id, precioLista: 600, ahora: r),
      ]);
      return m;
    }

    Map<String, CostoBarra> costosDe(_Mundo m, Evento e) =>
        {for (final c in m.barra.costosGuardados) if (c.eventoId == e.id) c.productoId: c};

    test('al arrancar, lo que la anterior no tiene sale de una más vieja; lo que tiene, de la anterior', () async {
      final m = conLaDelDos();
      final r = await m.arrancar(_rotonda, todas: [dos, _tecnica, _rotonda, _siete]);
      expect(r.que.motivo, MotivoDelArranque.arranca);
      expect(r.que.anteriores.single.id, _tecnica.id, reason: 'lo que quedó sale solo de la Técnica');
      final costos = costosDe(m, _rotonda);
      expect(costos[m.corona.id]!.precioLista, 4500, reason: 'la Técnica no lo tenía: de la del 2');
      expect(costos[m.agua.id]!.precioLista, 700, reason: 'la Técnica lo tenía: manda la Técnica');
      expect(costos[m.fernet.id]!.contenidoCc, 750);
    });

    test('una fiesta cargada a mano sin precio de lista: se le completa, sin pisar nada', () async {
      final m = conLaDelDos();
      final r0 = m.barra.reloj();
      // Rotonda a mano: agua (con su propio precio de lista), corona y el trago; sin recetas.
      m.barra.precio(_rotonda.id, m.agua, 2500, stock: 600);
      m.barra.precio(_rotonda.id, m.corona, 6000, stock: 0);
      m.barra.precio(_rotonda.id, m.trago, 5000);
      m.barra.costosGuardados.add(CostoBarra.para(eventoId: _rotonda.id, productoId: m.agua.id, precioLista: 800, ahora: r0));
      final preciosAntes = [for (final p in m.barra.preciosGuardados) if (p.eventoId == _rotonda.id) p.toMap()];

      final falta = await ArranqueConLaAnterior.prepararLoQueFalta(
        fiesta: _rotonda,
        todas: [dos, _tecnica, _rotonda, _siete],
        barra: m.barra,
        ahora: _ahora,
      );
      expect(falta, isNotNull);
      expect({for (final c in falta!.costos) c.productoId: c.precioLista}, {
        m.corona.id: 4500, // de la del 2: la Técnica no lo tiene
        m.fernet.id: 15000, // la botella de la receta del trago
      });
      expect(falta.costos.every((c) => c.eventoId == _rotonda.id), isTrue);
      expect(falta.recetas.single.ingredienteId, m.fernet.id);
      expect(falta.recetas.single.eventoId, _rotonda.id);
      expect(falta.tragos, 1);
      expect([for (final e in falta.deDonde) e.id], [_tecnica.id, dos.id]);
      final texto = textoDeLoQueFalta(falta);
      expect(texto, contains('el precio de lista de 2 productos y las recetas de 1 trago'));
      expect(texto, contains('TÉCNICA (4/12) y LA DEL 2 (2/12)'));
      expect(texto, contains('Lo que ya tenía no se tocó'));
      expect(falta.costos.any((c) => c.productoId == m.agua.id), isFalse, reason: 'el agua ya tenía el suyo');
      // Preparar no guarda nada.
      expect([for (final p in m.barra.preciosGuardados) if (p.eventoId == _rotonda.id) p.toMap()], preciosAntes);
      expect(costosDe(m, _rotonda).keys, [m.agua.id]);
    });

    test('un trago con la receta sacada a propósito (fila apagada) no se completa', () async {
      final m = conLaDelDos();
      m.barra.precio(_rotonda.id, m.trago, 5000);
      m.barra.recetasGuardadas.add(RecetaBarra.para(
        eventoId: _rotonda.id,
        productoId: m.trago.id,
        ingredienteId: m.fernet.id,
        cantidad: 150,
        unidad: UnidadDeReceta.cc,
        activo: false,
        ahora: m.barra.reloj(),
      ));
      m.barra.costosGuardados.add(
          CostoBarra.para(eventoId: _rotonda.id, productoId: m.trago.id, precioLista: 1, ahora: m.barra.reloj()));
      final falta = await ArranqueConLaAnterior.prepararLoQueFalta(
        fiesta: _rotonda,
        todas: [dos, _tecnica, _rotonda],
        barra: m.barra,
        ahora: _ahora,
      );
      expect(falta, isNull, reason: 'no le falta nada: la receta apagada es una decisión');
    });

    test('sin precios cargados, o sin nada que le falte, no hay nada que completar', () async {
      final m = conLaDelDos();
      expect(
        await ArranqueConLaAnterior.prepararLoQueFalta(
            fiesta: _rotonda, todas: [dos, _tecnica, _rotonda], barra: m.barra, ahora: _ahora),
        isNull,
        reason: 'sin precios: eso lo hace el arranque',
      );
      await m.arrancar(_rotonda, todas: [dos, _tecnica, _rotonda]);
      expect(
        await ArranqueConLaAnterior.prepararLoQueFalta(
            fiesta: _rotonda, todas: [dos, _tecnica, _rotonda], barra: m.barra, ahora: _ahora),
        isNull,
        reason: 'arrancó con todo',
      );
    });

    test('lo de un producto dado de baja no se completa', () {
      final m = conLaDelDos();
      final r = m.barra.reloj();
      final falta = ArranqueConLaAnterior.completar(
        destino: _rotonda.id,
        precios: [PrecioBarra.para(eventoId: _rotonda.id, productoId: m.vieja.id, precio: 500, ahora: r)],
        costos: const [],
        recetas: const [],
        anteriores: [
          ListaDeUnaFiesta(
            fiesta: _tecnica,
            costos: [for (final c in m.barra.costosGuardados) if (c.eventoId == _tecnica.id) c],
            recetas: const [],
          ),
        ],
        productosActivos: {m.agua.id},
        ahora: r,
      );
      expect(falta.vacio, isTrue);
    });
  });
}
