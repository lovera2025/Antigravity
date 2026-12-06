// De un solo uso (6-dic-2026): **Rotonda, con lo que quedó de la Técnica**.
//
// Rotonda (6-dic) se cargó a mano a las 9:54 desde una PC que todavía no tenía la 6.9.15:
// no arrancó sola desde la Técnica (4-dic) y quedó sin el precio de lista, sin las
// recetas y sin los productos que no se tildaron. Lo pidió el jefe: "copia lo que quedó de
// técnica incluyendo los precios de lista".
//
// Hace la cuenta **con el código de la app** (`StockPorBarra`, `RecetasDeLaBarra`,
// `ArranqueConLaAnterior.armar`: lo mismo que el arranque solo) sobre los datos de la nube
// guardados en `build/rotonda_desde_la_tecnica/nube.json` (solo números, ids y nombres de
// productos; `build/` no va a git), y deja en esa carpeta:
//   • resumen.txt: qué se agrega y qué ya estaba (y si lo que ya estaba coincide);
//   • agregar.sql: los INSERT, con los ids fijos de la app y `on conflict do nothing`.
//
// **No toca nada de lo que Rotonda ya tiene** (sus 19 productos, sus precios y su stock):
// solo agrega lo que falta. Los productos nuevos van **sin tildar** (solo stock: no se
// venden en VENDER hasta que el jefe los tilde).
//
//   flutter test tool/rotonda_desde_la_tecnica_test.dart

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/recetas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/arranque_con_la_anterior.dart';

void main() {
  final carpeta = Directory('build/rotonda_desde_la_tecnica');
  final archivo = File('${carpeta.path}/nube.json');

  test('Rotonda: lo que falta, con lo que quedó de la Técnica', () {
    final d = jsonDecode(archivo.readAsStringSync()) as Map<String, dynamic>;
    final tecnica = d['tecnica'] as String, rotonda = d['rotonda'] as String;
    final ahora = DateTime.utc(2026, 12, 6, 15);
    final nombres = {for (final p in d['productos'] as List) p[0] as String: p[1] as String};
    final activos = {for (final p in d['productos'] as List) if (p[2] == 1) p[0] as String};

    PrecioBarra precio(String evento, List p) => PrecioBarra.para(
          eventoId: evento,
          productoId: p[0] as String,
          precio: (p[1] as num).toDouble(),
          activo: p[2] == 1,
          orden: p[3] as int,
          stockInicial: p[4] as int?,
          avisoStock: p[5] as int?,
          ahora: ahora,
        );

    final preciosTecnica = [for (final p in d['precios_tecnica'] as List) precio(tecnica, p)];
    final preciosRotonda = [for (final p in d['precios_rotonda'] as List) precio(rotonda, p)];
    final recetas = [
      for (final r in d['recetas_tecnica'] as List)
        RecetaBarra.para(
          eventoId: tecnica,
          productoId: r[0] as String,
          ingredienteId: r[1] as String,
          cantidad: r[2] as int,
          unidad: UnidadDeReceta.deClave(r[3] as String),
          activo: r[4] as bool,
          ahora: ahora,
        ),
    ];
    final costos = [
      for (final c in d['costos_tecnica'] as List)
        CostoBarra.para(
          eventoId: tecnica,
          productoId: c[0] as String,
          precioLista: (c[1] as num?)?.toDouble(),
          contenidoCc: c[2] as int?,
          ahora: ahora,
        ),
    ];
    final cajas = [
      for (final c in d['cajas'] as List)
        CajaBarra.fromMap({
          'id': c[0],
          'evento_id': tecnica,
          'numero_caja': c[1],
          'sede': c[2],
          'cambio_inicial': 0,
          'abierta_at': c[3],
          'cerrada_at': '2026-12-05T09:00:00+00:00',
          'created_at': c[3],
          'updated_at': c[3],
        }),
    ];
    final repartos = [
      for (final r in d['repartos'] as List)
        StockEnLaBarra.para(
          eventoId: tecnica,
          productoId: r[0] as String,
          barra: r[1] as String,
          arranque: r[2] as int,
          aviso: r[3] as int?,
          ahora: ahora,
        ),
    ];
    // Lo vendido de la noche, por caja y producto (sin las anuladas con el vale de
    // vuelta; la anulada sin el vale cuenta, como en la app).
    var n = 0;
    final ventas = [
      for (final v in d['ventas'] as List)
        VentaBarra.nueva(
          cajaBarraId: v[0] as String,
          eventoId: tecnica,
          numero: ++n,
          renglones: [
            RenglonVenta(productoId: v[1] as String, nombre: nombres[v[1]]!, precio: 1, cantidad: v[2] as int),
          ],
          medio: MedioBarra.efectivo,
          efectivo: (v[2] as int).toDouble(),
          ahora: DateTime.parse(cajas.firstWhere((c) => c.id == v[0]).abiertaAt).add(const Duration(minutes: 5)),
        ),
    ];

    // Como `stockDeLaFiestaProvider`: la noche de la fiesta, con lo de adentro de los tragos.
    final porDia = CajasPorDia.de(cajas);
    final dia = porDia.inicial(ahora: ahora, fechaDeLaFiesta: DateTime(2026, 12, 4));
    final stock = StockPorBarra.deLaNoche(
      eventoId: tecnica,
      precios: preciosTecnica,
      repartos: repartos,
      movimientos: const [],
      ventas: RecetasDeLaBarra.de(recetas, eventoId: tecnica).paraElStock(ventas),
      anulaciones: const [],
      cajas: porDia,
      dia: dia,
    );

    final carga = ArranqueConLaAnterior.armar(
      destino: rotonda,
      origenes: [
        OrigenDeLaCarga(
          fecha: DateTime(2026, 12, 4),
          precios: preciosTecnica,
          costos: costos,
          recetas: recetas,
          recargo: null,
          totales: stock.totales,
        ),
      ],
      productosActivos: activos,
      ahora: ahora,
    );

    final yaEnRotonda = {for (final p in preciosRotonda) p.productoId: p};
    final resumen = StringBuffer('ROTONDA, con lo que quedó de la TÉCNICA (cuenta de la app)\n\n');
    final sql = StringBuffer('-- Rotonda con lo que quedó de la Técnica (6-dic-2026). Solo agrega.\n'
        '-- ROLLBACK: delete from public.barra_precios where id in (...) / barra_costos / barra_recetas\n'
        '--           (los ids de abajo).\n');
    String q(Object? v) => v == null ? 'null' : (v is num ? '$v' : "'${'$v'.replaceAll("'", "''")}'");

    resumen.writeln('Los productos que Rotonda ya tiene (no se tocan):');
    var distintos = 0;
    for (final p in carga.precios.where((p) => yaEnRotonda.containsKey(p.productoId))) {
      final ya = yaEnRotonda[p.productoId]!;
      final igual = ya.stockInicial == p.stockInicial;
      if (!igual) distintos++;
      resumen.writeln('  ${nombres[p.productoId]}: cargaste ${ya.stockInicial ?? 'sin control'}, '
          'quedó ${p.stockInicial ?? 'sin control'}${igual ? '' : '  <- DISTINTO'}');
    }
    resumen.writeln('\nLos que se agregan, SIN TILDAR (solo stock, con lo que quedó):');
    final agregados = <PrecioBarra>[];
    for (final p in carga.precios.where((p) => !yaEnRotonda.containsKey(p.productoId))) {
      final fila = PrecioBarra.para(
        eventoId: rotonda,
        productoId: p.productoId,
        precio: p.precio,
        activo: false,
        orden: p.orden,
        stockInicial: p.stockInicial,
        avisoStock: p.avisoStock,
        ahora: ahora,
      );
      agregados.add(fila);
      final q2 = carga.quedo[p.productoId];
      resumen.writeln('  ${nombres[p.productoId]}: ${fila.stockInicial ?? 'sin control'}'
          '${(q2?.aproximado ?? false) ? ' (más o menos: contalas)' : ''}');
      sql.writeln('insert into public.barra_precios (id, evento_id, producto_id, precio, activo, orden, '
          'stock_inicial, aviso_stock, hecho_por, device_id, created_at, updated_at) values ('
          '${q(fila.id)}, ${q(rotonda)}, ${q(fila.productoId)}, ${fila.precio}, 0, ${fila.orden}, '
          '${q(fila.stockInicial)}, ${q(fila.avisoStock)}, \'Jefe\', null, now(), now()) on conflict (id) do nothing;');
    }
    resumen.writeln('\nLos precios de lista (${carga.costos.length}):');
    for (final c in carga.costos) {
      resumen.writeln('  ${nombres[c.productoId]}: \$${c.precioLista}${c.contenidoCc == null ? '' : ' · trae ${c.contenidoCc} cc'}');
      sql.writeln('insert into public.barra_costos (id, evento_id, producto_id, precio_lista, contenido_cc, '
          'hecho_por, device_id, created_at, updated_at) values (${q(c.id)}, ${q(rotonda)}, ${q(c.productoId)}, '
          '${q(c.precioLista)}, ${q(c.contenidoCc)}, \'Jefe\', null, now(), now()) on conflict (id) do nothing;');
    }
    resumen.writeln('\nLas recetas (${carga.recetas.length}):');
    for (final r in carga.recetas) {
      resumen.writeln('  ${nombres[r.productoId]}: ${r.cantidad} ${r.unidad.clave} de ${nombres[r.ingredienteId]}');
      sql.writeln('insert into public.barra_recetas (id, evento_id, producto_id, ingrediente_id, cantidad, unidad, '
          'activo, hecho_por, device_id, created_at, updated_at) values (${q(r.id)}, ${q(rotonda)}, '
          '${q(r.productoId)}, ${q(r.ingredienteId)}, ${r.cantidad}, ${q(r.unidad.clave)}, true, \'Jefe\', null, '
          'now(), now()) on conflict (id) do nothing;');
    }
    resumen.writeln('\nTotal: ${agregados.length} productos sin tildar, ${carga.costos.length} precios de lista, '
        '${carga.recetas.length} recetas. Lo que Rotonda ya tenía y no coincide: $distintos.');
    File('${carpeta.path}/resumen.txt').writeAsStringSync(resumen.toString());
    File('${carpeta.path}/agregar.sql').writeAsStringSync(sql.toString());
    print(resumen);

    // Lo que no puede pasar: tocar algo que Rotonda ya tiene, o tildar algo nuevo.
    expect(agregados.every((p) => !p.activo), isTrue);
    expect(agregados.any((p) => yaEnRotonda.containsKey(p.productoId)), isFalse);
    expect(carga.costos.every((c) => c.eventoId == rotonda), isTrue);
    expect(carga.recetas.every((r) => r.eventoId == rotonda), isTrue);
  }, skip: !File('build/rotonda_desde_la_tecnica/nube.json').existsSync());
}
