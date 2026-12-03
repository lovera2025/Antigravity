// `ContratosRepository.sacarDelContrato` (6.9.13) contra un SQLite de verdad:
// una base nueva en un temporal (el path_provider apunta ahí), nunca la de la
// PC. Todo o nada: el N° de mesa, la ficha, los renglones en negativo en la caja
// de cada cobro y las devoluciones. Los nombres son inventados.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/features/eventos/repositories/contratos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/devoluciones_repository.dart';
import 'package:arguello_events/features/eventos/services/edicion_de_alumno.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas.dart';
import 'package:arguello_events/models/movimiento_mesas.dart';

const _id = 'c0000000-0000-4000-8000-00000000000a';
const _evento = 'e0000000-0000-4000-8000-000000000001';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late ContratosRepository repo;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('sacar_del_contrato');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docs.path,
    );
    repo = ContratosRepository(
      SupabaseClient('http://localhost:1', 'anon-de-test'),
      ConnectivityService(),
    );
  });

  tearDown(() async {
    await LocalDatabase.close();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Future<void> sembrar() async {
    final db = await LocalDatabase.instance;
    await db.insert('contratos_alumnos', {
      'id': _id,
      'evento_id': _evento,
      'nombre_alumno': 'LAPACHO, SOFÍA',
      'monto_total_pactado': 544000.0,
      'saldo_deudor': 440000.0,
      'total_cuotas': 9,
      'cuotas_pagadas': 1,
      'mesa_extra_precio': 70000.0,
      'mesa_extra_cantidad': 1,
      'mesa_extra_cuotas': 2,
      'sillas_extra_cantidad': 2,
      'sillas_extra_precio_total': 24000.0,
      'sillas_extra_cuotas': 2,
      'numero_mesa': '10, 12',
      'created_at': DateTime.utc(2026, 3, 1).toIso8601String(),
    });
    Future<void> pago(String id, String concepto, double monto, String cuando,
        String caja) =>
        db.insert('pagos_contrato_alumno', {
          'id': id,
          'contrato_alumno_id': _id,
          'monto': monto,
          'monto_gross': monto,
          'concepto': concepto,
          'fecha_pago': cuando,
          'created_at': cuando,
          'medio_pago': 'Efectivo',
          'sesion_caja_id': caja,
          'anulado': 0,
        });
    await pago('p0000000-0000-4000-8000-0000000000c4', 'Cuota Base (1/9)',
        50000, '2026-10-10T15:00:00.000Z', 'caja-A');
    await pago('p0000000-0000-4000-8000-0000000000m1', 'Mesa Extra (1/2)',
        35000, '2026-10-10T15:00:01.000Z', 'caja-A');
    await pago('p0000000-0000-4000-8000-0000000000s1', 'Sillas extra (1/2)',
        12000, '2026-10-20T14:00:00.000Z', 'caja-C');
    await pago('p0000000-0000-4000-8000-0000000000m2', 'Mesa Extra (2/2)',
        35000, '2026-11-10T17:30:00.000Z', 'caja-B');
    await pago('p0000000-0000-4000-8000-0000000000s2', 'Sillas extra (2/2)',
        12000, '2026-11-15T12:00:00.000Z', 'caja-D');
  }

  Future<ContextoDelContrato> contexto() async {
    final db = await LocalDatabase.instance;
    final ficha = (await repo.getContratoById(_id))!;
    final pagos = [
      for (final p in await db.query('pagos_contrato_alumno',
          where: 'contrato_alumno_id = ?', whereArgs: [_id]))
        Map<String, dynamic>.from(p),
    ];
    final ya = DevolucionesRepository.yaDevueltoPorCobro(
      await DevolucionesRepository(abrir: () async => db).delContrato(_id),
    );
    return ContextoDelContrato(ficha: ficha, pagos: pagos, yaDevuelto: ya);
  }

  Future<String?> sacar(SacarDelContrato cambio, {MovimientoMesas? mov}) =>
      repo.sacarDelContrato(
        cambio: cambio,
        eventoId: _evento,
        datosDeLaFicha: cambio.que == QueSeSaca.numeroDeMas
            ? null
            : datosEdicionAlumno(
                antes: cambio.antes!,
                editado: cambio.editado!,
                numeroMesaEscrito: cambio.antes!.numeroMesa ?? '',
              ),
        medio: 'Efectivo',
        motivo: 'La familia viene con menos gente',
        hechoPor: 'Jefe',
        deviceId: 'pc-casa',
        movimiento: mov,
        ahora: DateTime.utc(2026, 12, 3, 21, 40),
      );

  test('sacar la mesa 12 pagada: dos renglones en negativo, cada uno en la caja '
      'de su cobro; los cobros quedan como estaban; la ficha y el N° de mesa al '
      'día', () async {
    await sembrar();
    final cambio = SacarMesas.sacarAdicional(await contexto(), 1);
    expect(cambio.sePuede, isTrue, reason: cambio.problema);
    final mov = MovimientoMesas(
      id: 'f0000000-0000-4000-8000-000000000001',
      eventoId: _evento,
      tipo: TipoMovimientoMesas.mover,
      antes: const {_id: '10, 12'},
      despues: const {_id: '10'},
      motivo: 'Mesa adicional sacada del contrato',
      hechoPor: 'Jefe',
      createdAt: DateTime.utc(2026, 12, 3, 21, 40),
    );
    final acto = await sacar(cambio, mov: mov);
    expect(acto, isNotNull);
    await repo.recalcularProgresoContrato(_id, revisarNube: false);
    await repo.reconciliarMesasEstadoContrato(_id);

    final db = await LocalDatabase.instance;
    final pagos = await db.query('pagos_contrato_alumno',
        where: 'contrato_alumno_id = ?', whereArgs: [_id], orderBy: 'fecha_pago');
    final negativos = [
      for (final p in pagos)
        if ((p['monto'] as num) < 0) p,
    ];
    expect([
      for (final p in negativos)
        (p['concepto'], p['monto'], p['sesion_caja_id'], p['fecha_pago'])
    ], [
      ('Devolución Mesa Extra', -35000.0, 'caja-A', '2026-10-10T15:00:01.000Z'),
      ('Devolución Mesa Extra', -35000.0, 'caja-B', '2026-11-10T17:30:00.000Z'),
    ]);
    expect(negativos.every((p) => p['created_at'] == '2026-12-03T21:40:00.000Z'),
        isTrue);
    // Los cobros no se tocan.
    final cobros = [
      for (final p in pagos)
        if ((p['monto'] as num) > 0) p,
    ];
    expect(cobros, hasLength(5));
    expect({for (final p in cobros) p['anulado']}, {0});
    expect(
      [for (final p in cobros) p['monto']],
      [50000.0, 35000.0, 12000.0, 35000.0, 12000.0],
    );

    final devoluciones =
        await DevolucionesRepository(abrir: () async => db).delActo(acto!);
    expect(devoluciones, hasLength(2));
    expect({for (final d in devoluciones) d.sesionCajaId}, {'caja-A', 'caja-B'});
    expect({for (final d in devoluciones) d.renglonId},
        {for (final p in negativos) p['id']});
    expect(devoluciones.every((d) => d.motivo == 'La familia viene con menos gente'),
        isTrue);
    expect(devoluciones.every((d) => d.mesa == 12 && d.que == 'mesa'), isTrue);

    final ficha = (await repo.getContratoById(_id))!;
    expect(ficha.numeroMesa, '10');
    expect(ficha.mesaExtraCantidad, 0);
    expect(ficha.mesaExtraPrecio, 0);
    expect(ficha.montoTotalPactado, 474000);
    // 474.000 menos la cuota (50.000) y las sillas (24.000).
    expect(ficha.saldoDeudor, 400000);
    expect((await db.query('mesas_movimientos')).single['id'], mov.id);

    final cola = await db.query('_sync_queue');
    int encolados(String tabla) => cola.where((c) => c['tabla'] == tabla).length;
    expect(encolados('pagos_contrato_alumno'), 2);
    expect(encolados('devoluciones'), 2);
    expect(encolados('mesas_movimientos'), 1);
    expect(encolados('contratos_alumnos'), greaterThanOrEqualTo(1));
    // Lo que sube de un renglón negativo lleva su caja y su fecha.
    final subida = cola.firstWhere((c) => c['tabla'] == 'pagos_contrato_alumno');
    final payload = jsonDecode(subida['payload'] as String) as Map;
    expect(payload['monto'], lessThan(0));
    expect(payload.containsKey('sesion_caja_id'), isTrue);
  });

  test('una silla: un renglón de la caja del cobro más nuevo; la segunda vez '
      'sale de la otra caja', () async {
    await sembrar();
    await sacar(SacarMesas.sacarSillas(await contexto(), 1));
    await repo.recalcularProgresoContrato(_id, revisarNube: false);
    final segunda = SacarMesas.sacarSillas(await contexto(), 1);
    expect([for (final p in segunda.pedazos) p.sesionCajaId], ['caja-C']);
    await sacar(segunda);
    final db = await LocalDatabase.instance;
    final negativos = await db.query('pagos_contrato_alumno',
        where: 'monto < 0', orderBy: 'fecha_pago');
    expect([for (final p in negativos) p['sesion_caja_id']], ['caja-C', 'caja-D']);
    final ficha = (await repo.getContratoById(_id))!;
    expect(ficha.sillasExtraCantidad, 0);
    expect(ficha.sillasExtraPrecioTotal, 0);
  });

  test('si algo falla a mitad, no queda nada: ni renglones, ni ficha, ni N° de '
      'mesa', () async {
    await sembrar();
    final cambio = SacarMesas.sacarAdicional(await contexto(), 1);
    final db = await LocalDatabase.instance;
    await db.execute('DROP TABLE devoluciones');
    await expectLater(sacar(cambio), throwsA(anything));
    final ficha = (await repo.getContratoById(_id))!;
    expect(ficha.numeroMesa, '10, 12');
    expect(ficha.mesaExtraCantidad, 1);
    expect(await db.query('pagos_contrato_alumno', where: 'monto < 0'), isEmpty);
    expect(await db.query('_sync_queue'), isEmpty);
  });

  test('sin motivo no se devuelve', () async {
    await sembrar();
    final cambio = SacarMesas.sacarAdicional(await contexto(), 1);
    await expectLater(
      repo.sacarDelContrato(
        cambio: cambio,
        eventoId: _evento,
        datosDeLaFicha: null,
        medio: 'Efectivo',
        motivo: 'corto',
        hechoPor: 'Jefe',
      ),
      throwsArgumentError,
    );
  });

  test('"Generar Recibo" (el último lote) no junta la devolución con el cobro, y '
      'la hora de una caja cerrada va después de su cierre', () async {
    await sembrar();
    // La silla del cobro más nuevo (el 15/11, caja-D): su devolución lleva la
    // misma fecha que ese cobro, que es el último de la familia.
    final cambio = SacarMesas.sacarSillas(await contexto(), 1);
    expect([for (final p in cambio.pedazos) p.sesionCajaId], ['caja-D']);
    await repo.sacarDelContrato(
      cambio: cambio,
      eventoId: _evento,
      datosDeLaFicha: null,
      medio: 'Efectivo',
      motivo: 'La familia viene con menos gente',
      hechoPor: 'Jefe',
      ahora: DateTime.utc(2026, 12, 3, 21, 40),
      horaPorCaja: {'caja-D': DateTime.utc(2026, 12, 3, 22, 0, 1)},
    );
    final lote = await repo.getUltimosPagosLote(_id);
    expect(lote, isNotEmpty);
    expect(lote.every((p) => (p['monto'] as num) > 0), isTrue);
    final db = await LocalDatabase.instance;
    final neg = (await db.query('pagos_contrato_alumno',
            where: "monto < 0 AND sesion_caja_id = 'caja-D'"))
        .single;
    expect(neg['created_at'], '2026-12-03T22:00:01.000Z');
  });
}

