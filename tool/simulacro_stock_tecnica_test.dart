// Simulacro del stock con las ventas reales de la Técnica (4-dic-2026), después del arreglo
// del 5-dic: "lo cargado se descuenta siempre, sin depender del repositor".
//
// Los datos se bajaron de la nube (solo lectura) a
// `build/simulacro_tecnica/ventas_tecnica_2026-12-04.json`: las 807 ventas de las 4 cajas,
// las 3 anuladas, las recetas y lo cargado en PRECIOS. Solo números y nombres de productos;
// `build/` no va a git. Sin el archivo, el simulacro se saltea.
//
// Pasa todo por la cuenta de la app (`StockPorBarra`, con `RecetasDeLaBarra.paraElStock`,
// como STOCK, PRECIOS, CAJAS y GANANCIA) y compara producto por producto con la cuenta
// hecha en SQL sobre la nube el 5-dic.
//
//   flutter test tool/simulacro_stock_tecnica_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/lo_que_quedo.dart';
import 'package:arguello_events/features/barra/cuentas/recetas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/repositor/texto_del_stock.dart';

const _evento = 'e0000000-0000-4000-8000-00000000c4c4';

String _producto(int i) => 'p0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';

void main() {
  final archivo = File('build/simulacro_tecnica/ventas_tecnica_2026-12-04.json');

  test('la Técnica: lo cargado menos todo lo vendido, producto por producto', () {
    final d = jsonDecode(archivo.readAsStringSync()) as Map<String, dynamic>;
    final ahora = DateTime.utc(2026, 12, 4, 22);

    final nombres = <String, String>{};
    final precios = <PrecioBarra>[];
    for (final p in d['productos'] as List) {
      final id = _producto(p[0] as int);
      nombres[id] = p[1] as String;
      precios.add(PrecioBarra.para(
        eventoId: _evento,
        productoId: id,
        precio: 1000,
        stockInicial: p[2] as int?,
        activo: p[3] == 1,
        ahora: ahora,
      ));
    }

    final cajas = <int, CajaBarra>{
      for (final c in d['cajas'] as List)
        c[0] as int: CajaBarra.abrir(
          eventoId: _evento,
          numeroCaja: (c[0] as int) + 1,
          sede: c[1] as String,
          ahora: DateTime.parse(c[2] as String),
        ),
    };

    final ventas = <String, VentaBarra>{};
    for (final v in d['ventas'] as List) {
      final caja = cajas[v[0] as int]!;
      final renglones = [
        for (final r in v[2] as List)
          RenglonVenta(productoId: _producto(r[0] as int), nombre: nombres[_producto(r[0] as int)]!, precio: 1000, cantidad: r[1] as int),
      ];
      final total = renglones.fold<double>(0, (s, r) => s + r.subtotal);
      ventas['${v[0]}|${v[1]}'] = VentaBarra.nueva(
        cajaBarraId: caja.id,
        eventoId: _evento,
        numero: v[1] as int,
        renglones: renglones,
        medio: MedioBarra.efectivo,
        efectivo: total,
        ahora: DateTime.parse(caja.abiertaAt).add(Duration(minutes: v[1] as int)),
      );
    }

    final anulaciones = [
      for (final a in d['anuladas'] as List)
        AnulacionBarra.de(ventas['${a[0]}|${a[1]}']!, motivo: 'Simulacro', valeVolvio: a[2] as bool, ahora: ahora),
    ];

    final recetas = RecetasDeLaBarra.de([
      for (final r in d['recetas'] as List)
        RecetaBarra.para(
          eventoId: _evento,
          productoId: _producto(r[0] as int),
          ingredienteId: _producto(r[1] as int),
          cantidad: r[2] as int,
          unidad: r[3] == 'cc' ? UnidadDeReceta.cc : UnidadDeReceta.unidad,
          ahora: ahora,
        ),
    ], eventoId: _evento);

    final stock = StockPorBarra.deLaNoche(
      eventoId: _evento,
      precios: precios,
      repartos: const [],
      movimientos: const [],
      ventas: recetas.paraElStock(ventas.values),
      anulaciones: anulaciones,
      cajas: CajasPorDia.de(cajas.values),
      dia: const DiaDeOperacion(2026, 12, 4),
    );

    StockDeProducto de(String nombre) {
      final ids = [for (final e in nombres.entries) if (e.value == nombre) e.key];
      expect(ids, hasLength(1), reason: nombre);
      return stock.totales[ids.single]!;
    }

    // La tabla, para mirarla.
    final filas = [...stock.totales.values]..sort((a, b) => nombres[a.productoId]!.compareTo(nombres[b.productoId]!));
    for (final t in filas) {
      final porBarra = vendidoPorBarra(t);
      // ignore: avoid_print
      print('${nombres[t.productoId]!.padRight(26)} ${cuantoQuedaDelTotal(t).padRight(42)} '
          '${detalleDelTotal(t)}${porBarra == null ? '' : ' · $porBarra'}');
    }

    // Lo que dio la cuenta en SQL sobre la nube el 5-dic (cargado − vendido − lo que va
    // entero adentro de los combos y tragos). La CORONA y la COCA ZERO 1,5 L van con una
    // más que esa tabla: una venta se anuló con "el vale no volvió" (la bebida se entregó,
    // y para el stock sigue vendida); la tabla del 5-dic sacaba todas las anuladas.
    final esperado = <String, int>{
      'AGUA 600': 678,
      'BUDWEISER 330': 229,
      'CHANDON + 2 SPEED': 52,
      'CHANDON EXTRA BRUT 750': 52,
      'COCA-COLA 1,5 L': 508,
      'COCA-COLA 600': 580,
      'COCA-COLA ZERO 1,5 L': 22,
      'COCA-COLA ZERO 600': 27,
      'CORONA 710': -5,
      'FANTA 500': 118,
      'HEINEKEN 330': 134,
      'IMPERIAL GOLDEN LATA 473': 326,
      'MILLER 330': 464,
      'MUMM + 2 SPEED': 116,
      'MUMM EXTRA BRUT 750': 116,
      'PLACER MANZANA': 266,
      'PLACER NARANJA': 271,
      'PLACER PERA': 267,
      'Silla extra': 964,
      'SKY+ 4 SPEED': 129,
      'SKYY VODKA 700': 129,
      'SPEED UNLIMITED 250': 329,
      'SPRITE 1,5 L': 57,
      'SPRITE 500': 164,
      'TRAGO FERNET': -41,
      'VODKA TRAGO': 419,
      // Sin ventas: quedan como se cargaron.
      'CEPITA NARANJA 3 L': 30,
      'COCA-COLA 1,5 L VIDRIO': 160,
      'FERNET BRANCA 750': 60,
      'FERNET TRAGO': 50,
      'SIDRA REAL 750': 60,
      'SKYY VODKA COSMIC 700': 132,
      'CERVEZA LATA': 50,
    };
    for (final e in esperado.entries) {
      expect(de(e.key).queda, e.value, reason: e.key);
    }
    final speed = de('SPEED UNLIMITED 250');
    expect(speed.vendidoSolo, 72);
    expect(speed.vendidoAdentro, 271);
    expect(cuantoQuedaDelTotal(de('CORONA 710')), 'Se vendieron 5 más de las que cargaste');
    // Sin stock cargado: no se controla, pero lo vendido se ve.
    final hielos = [for (final e in nombres.entries) if (e.value == 'Hielo') stock.totales[e.key]!];
    expect([for (final h in hielos) h.vendido]..sort(), [8, 37]);
    expect(hielos.every((h) => !h.controla), isTrue);
    // Lo vendido por barra suma lo vendido.
    for (final t in stock.totales.values) {
      expect(t.vendidoPorBarra.values.fold<int>(0, (s, n) => s + n), t.vendido, reason: nombres[t.productoId]);
    }

    // **Con lo que arranca la fiesta que sigue** (6-dic-2026, el usuario: "lo que queda de
    // Técnica pasa a Rotonda"): la tabla que se le pasó el 6-dic. Los cc que trae cada
    // botella, como están en la nube (`barra_costos` de la Técnica).
    const trae = {
      'COCA-COLA 1,5 L': 1500,
      'COCA-COLA 1,5 L VIDRIO': 1500,
      'COCA-COLA ZERO 1,5 L': 1500,
      'FERNET BRANCA 750': 750,
      'SKYY VODKA 700': 700,
      'SKYY VODKA COSMIC 700': 700,
      'SPRITE 1,5 L': 1500,
    };
    final quedo = LoQueQuedo.de(
      totales: stock.totales,
      recetas: [
        for (final r in d['recetas'] as List)
          RecetaBarra.para(
            eventoId: _evento,
            productoId: _producto(r[0] as int),
            ingredienteId: _producto(r[1] as int),
            cantidad: r[2] as int,
            unidad: r[3] == 'cc' ? UnidadDeReceta.cc : UnidadDeReceta.unidad,
            ahora: ahora,
          ),
      ],
      contenidos: {for (final e in nombres.entries) e.key: trae[e.value]},
    );
    QuedoDeUnProducto arranca(String nombre) =>
        quedo[[for (final e in nombres.entries) if (e.value == nombre) e.key].single]!;
    final tabla = <String, int?>{
      'AGUA 600': 678,
      'BUDWEISER 330': 229,
      'CORONA 710': 0,
      'COCA-COLA 1,5 L': 508,
      'COCA-COLA 1,5 L VIDRIO': 113,
      'FERNET BRANCA 750': 31,
      'SKYY VODKA COSMIC 700': 119,
      'SKYY VODKA 700': 129,
      'SPEED UNLIMITED 250': 329,
      'CHANDON EXTRA BRUT 750': 52,
      'MUMM EXTRA BRUT 750': 116,
      // Los combos y tragos, sin stock propio: los limitan sus botellas.
      'TRAGO FERNET': null,
      'VODKA TRAGO': null,
      'CHANDON + 2 SPEED': null,
      'MUMM + 2 SPEED': null,
      'SKY+ 4 SPEED': null,
    };
    for (final e in tabla.entries) {
      expect(arranca(e.key).stock, e.value, reason: e.key);
    }
    expect([for (final q in quedo.values) if (q.aproximado) nombres[q.productoId]]..sort(),
        ['COCA-COLA 1,5 L VIDRIO', 'FERNET BRANCA 750', 'SKYY VODKA COSMIC 700'],
        reason: 'las botellas que se sirven por cc: para contar');
    for (final q in quedo.values) {
      // ignore: avoid_print
      print('ARRANCA ${nombres[q.productoId]!.padRight(26)} ${q.stock ?? 'sin stock propio'}'
          '${q.aproximado ? ' (más o menos: contalas)' : ''}');
    }
  }, skip: archivo.existsSync() ? false : 'Falta build/simulacro_tecnica/ventas_tecnica_2026-12-04.json');
}
