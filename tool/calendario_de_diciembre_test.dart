// Simulacro (6-dic-2026): **diciembre entero, de fiesta en fiesta**, con el calendario que dio
// el usuario: Técnica (4) → Rotonda (dom 6) → Güemes (lun 7) → Gregoria Morales + Buena Vista
// (12) → Nacional (18) → Sagrado Corazón + Puerto Viejo (19) → Normal (26).
//
// Cada noche vende de verdad (cajas, ventas, el trago con su receta por cc) y lo que quedó
// sale de la misma cuenta que STOCK (`StockPorBarra.deLaNoche`). El jefe entra en BARRA a
// cada fiesta (`ArranqueConLaAnterior.hacer`, lo mismo que hace la pantalla), baja a mano lo
// que no lleva a la primera de un día de dos, y carga mercadería a mano cuando falta. Sin
// base ni nube: todo en memoria.
//
//   flutter test tool/calendario_de_diciembre_test.dart

// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/recetas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/arranque_con_la_anterior.dart';
import 'package:arguello_events/models/evento.dart';

import '../test/arranque_con_la_anterior_test.dart' show guardarLoPreparado;
import '../test/helpers/barra_en_memoria.dart';

void main() {
  test('diciembre de fiesta en fiesta: lo que queda de una arranca la que sigue', () async {
    final b = BarraEnMemoria();
    final agua = b.producto('AGUA 600');
    final corona = b.producto('CORONA 710');
    final fernet = b.producto('FERNET BRANCA 750', categoria: 'Para los tragos');
    final trago = b.producto('TRAGO FERNET', categoria: 'Tragos');
    final hielo = b.producto('Hielo');
    final nombres = {for (final p in b.productosGuardados) p.id: p.nombre};

    Evento fiesta(int n, String nombre, int dia, int hora) =>
        fiestaDePrueba(BarraEnPrueba.id(n), nombre, DateTime(2026, 12, dia, hora));
    final tecnica = fiesta(4, 'TÉCNICA', 4, 21);
    final rotonda = fiesta(6, 'ROTONDA', 6, 21);
    final guemes = fiesta(7, 'GÜEMES', 7, 21);
    final gregoria = fiesta(121, 'GREGORIA MORALES', 12, 21);
    final buenaVista = fiesta(122, 'BUENA VISTA', 12, 22);
    final nacional = fiesta(18, 'NACIONAL', 18, 21);
    final sagrado = fiesta(191, 'SAGRADO CORAZÓN', 19, 21);
    final puertoViejo = fiesta(192, 'PUERTO VIEJO', 19, 22);
    final normal = fiesta(26, 'NORMAL', 26, 21);
    final todas = [tecnica, rotonda, guemes, gregoria, buenaVista, nacional, sagrado, puertoViejo, normal];

    // La Técnica: lo que se compró, el trago con su receta (150 cc de fernet de 750).
    final r0 = DateTime(2026, 12, 4, 12);
    b.precio(tecnica.id, agua, 2000, orden: 1, stock: 720);
    b.precio(tecnica.id, corona, 6000, orden: 2, stock: 120);
    b.preciosGuardados.add(PrecioBarra.para(
        eventoId: tecnica.id, productoId: fernet.id, precio: 0, activo: false, stockInicial: 60, ahora: r0));
    b.precio(tecnica.id, trago, 5000, orden: 3);
    b.precio(tecnica.id, hielo, 1000, orden: 4);
    b.costosGuardados.add(
        CostoBarra.para(eventoId: tecnica.id, productoId: fernet.id, precioLista: 17916, contenidoCc: 750, ahora: r0));
    b.recetasGuardadas.add(RecetaBarra.para(
        eventoId: tecnica.id, productoId: trago.id, ingredienteId: fernet.id, cantidad: 150, unidad: UnidadDeReceta.cc,
        ahora: r0));

    var numeroDeCaja = 0;

    /// Una noche de [e]: una caja que vende [cuanto] de cada producto y se cierra.
    void vender(Evento e, Map<ProductoBarra, int> cuanto) {
      final noche = e.fechaEvento.add(const Duration(minutes: 30));
      final caja = CajaBarra.abrir(eventoId: e.id, numeroCaja: ++numeroDeCaja, sede: 'Barra 1', ahora: noche);
      var n = 0;
      final ventas = <VentaBarra>[];
      for (final (p, cantidad) in cuanto.entries.map((x) => (x.key, x.value))) {
        if (cantidad == 0) continue;
        ventas.add(VentaBarra.nueva(
          cajaBarraId: caja.id,
          eventoId: e.id,
          numero: ++n,
          renglones: [RenglonVenta(productoId: p.id, nombre: p.nombre, precio: 1000, cantidad: cantidad)],
          medio: MedioBarra.efectivo,
          efectivo: 1000.0 * cantidad,
          ahora: noche.add(Duration(minutes: n)),
        ));
      }
      b.ventasGuardadas.addAll(ventas);
      b.cajasGuardadas.add(caja.cerrada(efectivoContado: 0, diferencia: 0, ahora: noche.add(const Duration(hours: 5))));
    }

    /// Lo que quedó de [e]: la misma cuenta que STOCK (`stockDeLaFiestaProvider`).
    Future<Map<String, StockDeProducto>> totalesDe(Evento e) async {
      final cajas = CajasPorDia.de(await b.cajas(e.id));
      final recetas = RecetasDeLaBarra.de(await b.recetas(e.id), eventoId: e.id);
      return StockPorBarra.deLaNoche(
        eventoId: e.id,
        precios: await b.precios(e.id, conBajas: true),
        repartos: await b.repartos(e.id),
        movimientos: await b.movimientosDeStock(e.id),
        ventas: recetas.paraElStock(await b.ventas(e.id)),
        anulaciones: await b.anulaciones(e.id),
        cajas: cajas,
        dia: cajas.inicial(ahora: DateTime(2026, 12, 31), fechaDeLaFiesta: e.fechaEvento),
      ).totales;
    }

    /// El jefe entra en BARRA a [e] a la hora [ahora].
    Future<({ArranqueDeLaFiesta que, CargaDeLaFiesta? carga})> entrar(Evento e, DateTime ahora) async {
      final r = await guardarLoPreparado(
        b,
        ArranqueConLaAnterior.preparar(fiesta: e, todas: todas, barra: b, totalesDe: totalesDe, ahora: ahora),
        [],
      );
      final aviso = r.carga == null ? r.que.porQueNo : textoDeLoQueTrajo(r.que, r.carga!, nombres);
      print('── ${EventoPresentacionCorta.de(e)} (${ahora.day}/12 ${ahora.hour} hs): ${aviso ?? '(nada)'}');
      return r;
    }

    int? stock(Evento e, ProductoBarra p) =>
        b.preciosGuardados.where((x) => x.eventoId == e.id && x.productoId == p.id).firstOrNull?.stockInicial;

    /// Lo que el jefe escribe en PRECIOS: el stock de [p] en [e].
    void cargarAMano(Evento e, ProductoBarra p, int cuanto) {
      final i = b.preciosGuardados.indexWhere((x) => x.eventoId == e.id && x.productoId == p.id);
      final a = b.preciosGuardados[i];
      b.preciosGuardados[i] = PrecioBarra.para(
          eventoId: a.eventoId, productoId: a.productoId, precio: a.precio, activo: a.activo, orden: a.orden,
          stockInicial: cuanto, ahora: DateTime(2026, 12, 31));
    }

    void mirar(Evento e, {required int agua_, required int corona_, required int fernet_}) {
      expect((stock(e, agua), stock(e, corona), stock(e, fernet)), (agua_, corona_, fernet_),
          reason: EventoPresentacionCorta.de(e));
      expect(stock(e, trago), isNull, reason: 'el trago, sin stock propio');
      expect(stock(e, hielo), isNull, reason: 'el hielo, sin control');
      print('   arranca: agua $agua_ · corona $corona_ · fernet $fernet_');
    }

    // 4: TÉCNICA. Vende 42 aguas, 125 coronas (5 más de las cargadas) y 141 tragos de fernet.
    vender(tecnica, {agua: 42, corona: 125, trago: 141, hielo: 37});

    // 6: ROTONDA. Fernet: 60 − ⌈141 × 150 ÷ 750⌉ = 60 − 29 = 31.
    expect((await entrar(rotonda, DateTime(2026, 12, 6, 10))).que.arranca, isTrue);
    mirar(rotonda, agua_: 678, corona_: 0, fernet_: 31);
    // Se quedó sin coronas: carga 48 a mano.
    cargarAMano(rotonda, corona, 48);
    vender(rotonda, {agua: 100, corona: 30, trago: 40});

    // 7: GÜEMES. A la mañana Rotonda sigue siendo "la de anoche": no arranca todavía.
    expect((await entrar(guemes, DateTime(2026, 12, 7, 10))).que.motivo, MotivoDelArranque.anteriorNoPaso);
    expect(stock(guemes, agua), isNull);
    // Al mediodía, sí. Fernet: 31 − ⌈40 × 150 ÷ 750⌉ = 23.
    expect((await entrar(guemes, DateTime(2026, 12, 7, 13))).que.arranca, isTrue);
    mirar(guemes, agua_: 578, corona_: 18, fernet_: 23);
    vender(guemes, {agua: 78, corona: 18});

    // 12: GREGORIA MORALES (la primera que abre) arranca con todo, y avisa de BUENA VISTA.
    final g = await entrar(gregoria, DateTime(2026, 12, 12, 10));
    expect(g.que.otrasDelDia.single.id, buenaVista.id);
    mirar(gregoria, agua_: 500, corona_: 0, fernet_: 23);
    // El jefe deja lo que lleva: 300 aguas y 13 fernet; y compra 24 coronas para esa fiesta.
    cargarAMano(gregoria, agua, 300);
    cargarAMano(gregoria, fernet, 13);
    cargarAMano(gregoria, corona, 24);
    // BUENA VISTA arranca con el resto.
    final bv = await entrar(buenaVista, DateTime(2026, 12, 12, 10, 5));
    expect(bv.que.hermanas.single.id, gregoria.id);
    mirar(buenaVista, agua_: 200, corona_: 0, fernet_: 10);
    vender(gregoria, {agua: 120, corona: 20, trago: 20});
    vender(buenaVista, {agua: 150, trago: 30});

    // 18: NACIONAL junta lo que quedó en las dos del 12. Agua: (300 − 120) + (200 − 150) = 230.
    // Fernet: (13 − ⌈20 × 150 ÷ 750⌉) + (10 − ⌈30 × 150 ÷ 750⌉) = 9 + 4 = 13. Corona: 24 − 20 = 4.
    final n = await entrar(nacional, DateTime(2026, 12, 18, 10));
    expect([for (final e in n.que.anteriores) e.id], [gregoria.id, buenaVista.id]);
    mirar(nacional, agua_: 230, corona_: 4, fernet_: 13);
    vender(nacional, {agua: 30});

    // 19: a la mañana Nacional sigue siendo "la de anoche"; al mediodía, SAGRADO CORAZÓN
    // arranca con todo, el jefe deja lo que lleva, y PUERTO VIEJO arranca con el resto.
    expect((await entrar(sagrado, DateTime(2026, 12, 19, 10))).que.motivo, MotivoDelArranque.anteriorNoPaso);
    await entrar(sagrado, DateTime(2026, 12, 19, 13));
    mirar(sagrado, agua_: 200, corona_: 4, fernet_: 13);
    cargarAMano(sagrado, agua, 120);
    cargarAMano(sagrado, fernet, 8);
    await entrar(puertoViejo, DateTime(2026, 12, 19, 13, 5));
    mirar(puertoViejo, agua_: 80, corona_: 0, fernet_: 5);
    vender(sagrado, {agua: 100, trago: 10});
    vender(puertoViejo, {agua: 80, trago: 5});

    // 26: NORMAL junta lo de las dos del 19. Agua: 20 + 0. Corona: 4 + 0.
    // Fernet: (8 − ⌈10 × 150 ÷ 750⌉) + (5 − ⌈5 × 150 ÷ 750⌉) = 6 + 4 = 10.
    final r = await entrar(normal, DateTime(2026, 12, 26, 10));
    expect([for (final e in r.que.anteriores) e.id], [sagrado.id, puertoViejo.id]);
    mirar(normal, agua_: 20, corona_: 4, fernet_: 10);
    // Lo tildado y los precios llegan hasta el final.
    final aguaNormal = b.preciosGuardados.firstWhere((x) => x.eventoId == normal.id && x.productoId == agua.id);
    expect((aguaNormal.activo, aguaNormal.precio), (true, 2000));
    final fernetNormal = b.preciosGuardados.firstWhere((x) => x.eventoId == normal.id && x.productoId == fernet.id);
    expect(fernetNormal.activo, isFalse, reason: 'la botella sigue sin tildar');
    expect((await b.recetas(normal.id)).single.cantidad, 150, reason: 'la receta llega hasta el final');
  });
}

/// El nombre de la fiesta, para lo que imprime el simulacro.
abstract final class EventoPresentacionCorta {
  static String de(Evento e) => e.encabezadoEvento ?? e.id;
}
