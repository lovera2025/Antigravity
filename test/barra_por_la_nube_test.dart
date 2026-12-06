// **La barra por la nube, de punta a punta** (6-dic-2026, etapa 4d): con internet cada
// equipo sube lo suyo y la encargada mira desde la web del iPhone. Acá corren el código
// de verdad de las dos puntas contra una nube de mentira que guarda lo que se le escribe:
// la tablet sube con el motor (`SyncEngine`, base SQLite temporal) y la encargada lee y
// escribe con `BarraNube`. No sale nada de la PC.
//
// - La cajera pide el cierre → la encargada lo ve en LAS CAJAS por la nube y da el OK → la
//   tablet baja el OK.
// - El stock total con las ventas de las dos barras, leído de la nube.
// - Lo que la tablet sube, la nube lo tiene: nada sale de la cola sin estar allá.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/pedido_de_cierre.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_local.dart';
import 'package:arguello_events/features/barra/datos/barra_nube.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/nube_de_prueba.dart';
import 'helpers/reloj_de_prueba.dart';

const _fiesta = 'eeeeeeee-0000-4000-8000-000000000001';
const _coca = 'dddddddd-0000-4000-8000-000000000001';

void main() {
  late Directory docs;
  late NubeDePrueba nube;
  late SyncEngine motor;
  late BarraLocal tablet;
  late BarraNube encargada;
  final ahora = DateTime.utc(2026, 12, 13, 2); // La noche del 12, en Argentina.

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    docs = Directory.systemTemp.createTempSync('barra_por_la_nube');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docs.path,
    );
    await LocalDatabase.instance;
    nube = NubeDePrueba()..guardaLoEscrito = true;
    final cliente = nube.clienteSupabase();
    addTearDown(cliente.dispose);
    motor = SyncEngine(
      connectivity: RedDePrueba(),
      supabase: cliente,
      reloj: RelojDePrueba(),
      conCanalDelPulso: false,
      haySesion: () => true,
    );
    addTearDown(motor.dispose);
    tablet = BarraLocal(equipo: () async => 'tablet-a', reloj: () => ahora);
    encargada = BarraNube(cliente, equipo: () async => 'web', reloj: () => ahora);
  });

  tearDown(() async {
    await LocalDatabase.close();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Future<CajaBarra> abrirYVender(int cuantas) async {
    final caja = await tablet.abrirCaja(
      eventoId: _fiesta,
      operadorId: 'op-tino',
      operadorNombre: 'Tino',
      numeroCaja: 1,
      sede: 'Barra 1',
    );
    for (var i = 0; i < cuantas; i++) {
      await tablet.vender(
        caja: caja,
        renglones: [RenglonVenta(productoId: _coca, nombre: 'Coca 1,5 L', precio: 5000, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 5000,
        quien: 'Tino',
      );
    }
    return caja;
  }

  test('lo que la tablet sube, la nube lo tiene; y la encargada lo ve en LAS CAJAS', () async {
    final caja = await abrirYVender(3);
    await motor.flushPending();
    expect(await SyncQueue.getPending(limit: null), isEmpty, reason: 'todo confirmado por la nube');
    expect(nube.filas['barra_ventas'], hasLength(3), reason: 'nada salió de la cola sin estar allá');
    final cajas = await encargada.cajas(_fiesta);
    expect(cajas.single.id, caja.id);
    expect(await encargada.ventas(_fiesta), hasLength(3));
  });

  test('el cierre: la cajera pide, la encargada da el OK por la web, la tablet lo baja', () async {
    final caja = await abrirYVender(2);
    final pedido = await tablet.anotarPasoDelCierre(
      PasoDelCierre.pedir(caja: caja, efectivoContado: 10000, hechoPor: 'Tino', ahora: ahora),
    );
    await motor.flushPending();

    // La encargada, en su iPhone: ve el pedido en la nube.
    final pasos = await encargada.pasosDelCierre(_fiesta);
    expect(PedidoDeCierre.de(caja.id, pasos).pedido?.id, pedido.id);
    await encargada.anotarPasoDelCierre(
      PasoDelCierre.responder(pedido: pedido, tipo: TipoPasoDelCierre.ok, hechoPor: 'Romi', ahora: ahora),
    );

    // La tablet baja el OK.
    expect(await motor.bajarCierresDeLaBarra(), isTrue);
    final enLaTablet = await tablet.pasosDelCierre(_fiesta);
    final estado = PedidoDeCierre.de(caja.id, enLaTablet);
    expect(estado.respuesta?.tipo, TipoPasoDelCierre.ok, reason: 'la cajera puede cerrar');
  });

  test('el stock total con las ventas de las dos barras, leído de la nube', () async {
    // El jefe cargó 120 cocas para la fiesta.
    await encargada.guardarPrecio(
      PrecioBarra(
        id: 'ffffffff-0000-4000-8000-000000000001',
        eventoId: _fiesta,
        productoId: _coca,
        precio: 5000,
        stockInicial: 120,
        createdAt: ahora.toIso8601String(),
        updatedAt: ahora.toIso8601String(),
      ),
      quien: 'Jefe',
    );
    // La Barra 1 vende 3 desde esta tablet y lo sube.
    await abrirYVender(3);
    await motor.flushPending();
    // La Barra 2 vendió 2 desde otra tablet (ya en la nube).
    const caja2 = 'cccccccc-0000-4000-8000-000000000002';
    nube.filas['barra_cajas']!.add({
      'id': caja2,
      'evento_id': _fiesta,
      'operador_id': 'op-pamela',
      'operador_nombre': 'Pamela',
      'numero_caja': 7,
      'sede': 'Barra 2',
      'cambio_inicial': 0,
      'abierta_at': ahora.toIso8601String(),
      'device_id': 'tablet-b',
      'created_at': ahora.toIso8601String(),
      'updated_at': ahora.toIso8601String(),
    });
    final unaVenta = Map<String, Object?>.from(nube.filas['barra_ventas']!.first);
    for (var i = 0; i < 2; i++) {
      nube.filas['barra_ventas']!.add({
        ...unaVenta,
        'id': 'bbbbbbbb-0000-4000-8000-00000000000$i',
        'caja_barra_id': caja2,
        'numero': i + 1,
        'device_id': 'tablet-b',
      });
    }

    // Lo que ve la encargada, de la nube.
    final cajas = CajasPorDia.de(await encargada.cajas(_fiesta));
    final stock = StockPorBarra.deLaNoche(
      eventoId: _fiesta,
      precios: await encargada.precios(_fiesta, conBajas: true),
      repartos: const [],
      movimientos: const [],
      ventas: await encargada.ventas(_fiesta),
      anulaciones: await encargada.anulaciones(_fiesta),
      cajas: cajas,
      dia: cajas.inicial(ahora: ahora),
    );
    final coca = stock.totales[_coca]!;
    expect(coca.vendido, 5, reason: 'las dos barras');
    expect(coca.queda, 115);
    expect(coca.vendidoPorBarra, {'Barra 1': 3, 'Barra 2': 2});
  });
}
