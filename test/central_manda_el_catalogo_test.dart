import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/datos/costo_barra.dart';
import 'package:arguello_events/features/barra/datos/recargo_barra.dart';
import 'package:arguello_events/features/barra/datos/receta_barra.dart';

import 'helpers/barra_en_memoria.dart';

/// **La central les manda el catálogo a las cajas** (5-dic-2026): los productos, los
/// precios con el stock, las recetas y el recargo, al conectarse y cuando cambia. Así una
/// tablet que no bajó el último precio lo recibe por el wifi del salón, sin internet. La
/// tablet guarda **solo lo más nuevo**, y el precio de lista nunca viaja.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _otra = 'e0000000-0000-4000-8000-000000000002';

Future<void> hasta(bool Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 6));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late QuienEsQuienEnMemoria personas;
  late BarraEnMemoria notebook;
  late AvisoALaRed avisoDeLaNotebook;
  late BarraConLaRed jefeEnLaNotebook;
  late CentralBarra central;
  late DondeEstaLaCentral donde;
  late ProductoBarra speed;
  final aCerrar = <ClienteDeLaCentral>[];
  final ayer = DateTime.utc(2026, 12, 4, 20);

  setUp(() async {
    personas = QuienEsQuienEnMemoria();
    notebook = BarraEnMemoria()..equipo = 'notebook';
    notebook.reloj = () => ayer;
    speed = notebook.producto('Speed');
    notebook.precio(_fiesta, speed, 5000, stock: 120);
    notebook.precio(_otra, speed, 9999);
    notebook.recargosGuardados.add(RecargoBarra.para(eventoId: _fiesta, pct: 10, ahora: ayer));
    final vodka = notebook.producto('Vodka');
    notebook.recetasGuardadas.add(RecetaBarra.para(
      eventoId: _fiesta,
      productoId: vodka.id,
      ingredienteId: speed.id,
      cantidad: 1,
      unidad: UnidadDeReceta.values.last,
      ahora: ayer,
    ));
    notebook.costosGuardados.add(CostoBarra.para(eventoId: _fiesta, productoId: speed.id, precioLista: 1800, ahora: ayer));
    // Como lo arma la app (`CentralDeLaBarra.prender`).
    central = CentralBarra(
      eventoId: _fiesta,
      barra: notebook,
      quienEsQuien: personas,
      catalogoParaLasCajas: () => notebook.filasDelCatalogo(_fiesta),
    );
    avisoDeLaNotebook = AvisoALaRed()..alCambiarElCatalogo = central.difundirElCatalogo;
    jefeEnLaNotebook = BarraConLaRed(caja: notebook, jefe: notebook, red: notebook, aviso: avisoDeLaNotebook);
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    donde = DondeEstaLaCentral('127.0.0.1', puerto);
  });

  tearDown(() async {
    for (final c in aCerrar) {
      c.dispose();
    }
    aCerrar.clear();
    await central.cerrar();
  });

  Future<BarraEnMemoria> tablet(String equipo, {void Function(BarraEnMemoria)? antes}) async {
    final barra = BarraEnMemoria()..equipo = equipo;
    antes?.call(barra);
    var llegadas = 0;
    final cliente = ClienteDeLaCentral(
      credencial: () async => personas.persona('op-$equipo', 'Marta', rol: RolEnLaBarra.cajera),
      eventoId: _fiesta,
      equipo: equipo,
      nombreCaja: 'Caja 1 · Marta',
      barra: barra,
      aMano: donde,
      alGuardar: () => llegadas++,
      latido: const Duration(milliseconds: 100),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 50),
    );
    aCerrar.add(cliente);
    cliente.arrancar();
    await hasta(() => cliente.conectada, que: 'la tablet conectada');
    return barra;
  }

  test('al conectarse, la tablet recibe los productos, los precios, las recetas y el recargo de la fiesta', () async {
    final t = await tablet('tablet-a');
    await hasta(() => t.preciosGuardados.isNotEmpty && t.recargosGuardados.isNotEmpty && t.recetasGuardadas.isNotEmpty,
        que: 'el catálogo en la tablet');
    expect(t.productosGuardados.map((p) => p.nombre).toSet(), {'Speed', 'Vodka'});
    expect(t.preciosGuardados.single.precio, 5000, reason: 'solo el de esta fiesta');
    expect(t.preciosGuardados.single.stockInicial, 120);
    expect(t.recargosGuardados.single.pct, 10);
    expect(t.costosGuardados, isEmpty, reason: 'el precio de lista nunca viaja');
    expect(t.otrosSinSubir, isEmpty, reason: 'lo que llega de la central no se encola: ya está en la nube');
  });

  test('el jefe cambia un precio en la notebook: les llega a las cajas conectadas', () async {
    final t = await tablet('tablet-a');
    await hasta(() => t.preciosGuardados.isNotEmpty);
    notebook.reloj = () => ayer.add(const Duration(hours: 1));
    final viejo = notebook.preciosGuardados.firstWhere((p) => p.eventoId == _fiesta);
    await jefeEnLaNotebook.guardarPrecio(
      PrecioBarra.para(eventoId: _fiesta, productoId: speed.id, precio: 6000, stockInicial: 120, ahora: ayer)
          .sellado(createdAt: viejo.createdAt, ahora: ayer.add(const Duration(hours: 1))),
      quien: 'Jefe',
    );
    await hasta(() => t.preciosGuardados.single.precio == 6000, que: 'el precio nuevo en la tablet');
  });

  test('una central con un precio viejo no pisa el más nuevo que ya tiene la tablet', () async {
    final t = await tablet('tablet-a', antes: (b) {
      b.preciosGuardados.add(PrecioBarra.para(eventoId: _fiesta, productoId: speed.id, precio: 7000, ahora: ayer)
          .sellado(ahora: ayer.add(const Duration(hours: 2))));
    });
    await hasta(() => t.recargosGuardados.isNotEmpty, que: 'el resto del catálogo');
    expect(t.preciosGuardados.single.precio, 7000);
  });

  test('lo que la tablet cambió y no subió no lo pisa la central', () async {
    final t = await tablet('tablet-a', antes: (b) {
      final mio = PrecioBarra.para(eventoId: _fiesta, productoId: speed.id, precio: 4000, ahora: ayer);
      b.preciosGuardados.add(mio);
      b.otrosSinSubir.add(mio.id);
    });
    await hasta(() => t.recargosGuardados.isNotEmpty);
    notebook.reloj = () => ayer.add(const Duration(hours: 3));
    await central.difundirElCatalogo();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(t.preciosGuardados.single.precio, 4000);
  });

  test('una central de antes (sin catálogo) no manda nada y la tablet sigue igual', () async {
    await central.cerrar();
    central = CentralBarra(eventoId: _fiesta, barra: notebook, quienEsQuien: personas);
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    donde = DondeEstaLaCentral('127.0.0.1', puerto);
    final t = await tablet('tablet-a');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(t.preciosGuardados, isEmpty);
    expect(t.catalogoDeLaCentral, 0);
  });

  test('la app lo arma así: el catálogo en la central y el aviso del jefe', () {
    final provider = File('lib/features/barra/central/central_barra_provider.dart').readAsStringSync();
    expect(provider, contains('catalogoParaLasCajas: () => ref.read(barraDeLaRedProvider).filasDelCatalogo(eventoId)'));
    expect(provider, contains('_aviso.alCambiarElCatalogo = () => unawaited(central.difundirElCatalogo())'));
    final red = File('lib/features/barra/central/barra_con_la_red.dart').readAsStringSync();
    for (final g in ['guardarProducto', 'guardarPrecio', 'guardarReceta', 'guardarRecargo']) {
      expect(RegExp('_cambioElCatalogo\\(await _jefe\\.$g\\(').hasMatch(red), isTrue, reason: g);
    }
    expect(red, isNot(contains('_cambioElCatalogo(await _jefe.guardarCosto(')), reason: 'el precio de lista nunca viaja');
  });
}
