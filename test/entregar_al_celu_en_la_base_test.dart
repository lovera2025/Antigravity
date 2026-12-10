import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_local.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/barra_en_memoria.dart' show QuienEsQuienEnMemoria;
import 'helpers/nube_de_la_subida_en_memoria.dart';

/// **"Lo tengo" sobre SQLite de verdad, en las dos puntas** (10-dic-2026): la tablet y el
/// celu con su base (en memoria, nada de la PC), por la red de esta PC. Lo que la central
/// compara para decir "lo tengo" pasa por la base y por el JSON (3500 contra 3500.0, los
/// vales en texto): si no coincidiera, la tablet nunca soltaría nada.
const _fiesta = 'e0000000-0000-4000-8000-000000000211';

Future<void> hasta(Future<bool> Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 10));
  while (!await listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<Database> base() async {
  // Una base aparte por equipo (sin `singleInstance`, las dos serían la misma).
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await db.execute('''
    CREATE TABLE _sync_queue (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tabla TEXT NOT NULL,
      operacion TEXT NOT NULL,
      registro_id TEXT NOT NULL,
      payload TEXT NOT NULL,
      created_at TEXT NOT NULL,
      intentos INTEGER DEFAULT 0,
      ultimo_error TEXT
    )
  ''');
  await LocalDatabase.crearTablasV77(db);
  await LocalDatabase.crearTablasV78(db);
  await LocalDatabase.crearTablasV79(db);
  await LocalDatabase.crearTablasV83(db);
  await LocalDatabase.crearTablasV84(db);
  return db;
}

void main() {
  sqfliteFfiInit();

  test('la tablet vende y anota los vales; el celu le dice "lo tengo" y en su cola queda solo la caja', () async {
    final dbCelu = await base();
    final dbTablet = await base();
    final celu = BarraLocal(abrir: () async => dbCelu, equipo: () async => 'celu', reloj: () => DateTime.now().toUtc());
    final tablet =
        BarraLocal(abrir: () async => dbTablet, equipo: () async => 'tablet-1', reloj: () => DateTime.now().toUtc());
    final subidor = SubidorDeLoDeOtros(
      barra: celu,
      nube: NubeDeLaSubidaEnMemoria(),
      marca: MarcaDeLoDeOtrosEnMemoria(),
      hayInternet: () => false,
      demora: const Duration(milliseconds: 20),
    );
    final personas = QuienEsQuienEnMemoria();
    final central = CentralBarra(
      eventoId: _fiesta,
      barra: celu,
      quienEsQuien: personas,
      alGuardar: () => subidor.pedir(_fiesta),
      seHaceCargo: () => subidor.hacerseCargo(_fiesta),
    );
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    final cred = personas.persona('op-1', 'Marta', rol: RolEnLaBarra.cajera);
    final cliente = ClienteDeLaCentral(
      credencial: () async => cred,
      eventoId: _fiesta,
      equipo: 'tablet-1',
      nombreCaja: 'Caja 1 · Marta',
      barra: tablet,
      aMano: DondeEstaLaCentral('127.0.0.1', puerto),
      latido: const Duration(milliseconds: 100),
      pausa: const Duration(milliseconds: 50),
    );
    addTearDown(() async {
      cliente.dispose();
      subidor.cerrar();
      await central.cerrar();
      await dbCelu.close();
      await dbTablet.close();
    });
    final caja = BarraConLaRed(
      caja: tablet,
      jefe: tablet,
      red: tablet,
      aviso: AvisoALaRed()..salida = cliente.mandar,
      rolDeQuienUsa: () => RolEnLaBarra.cajera,
    );
    cliente.arrancar();
    await hasta(() async => cliente.conectada, que: 'la tablet conectada');
    final confirmadasAntes = SyncQueue.confirmadasDe('barra_');

    final c = await caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-1', operadorNombre: 'Marta', numeroCaja: 1);
    for (var i = 0; i < 3; i++) {
      final v = await caja.vender(
        caja: c,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 2)],
        medio: MedioBarra.efectivo,
        efectivo: 7000,
        quien: 'Marta',
      );
      await caja.anotarVale(ValeBarra.salio(
        venta: v,
        bebidas: const [BebidaDelVale(2, 'Cerveza lata')],
        porSeparado: false,
        hechoPor: 'Marta',
        ahora: DateTime.now(),
      ));
    }

    Future<List<String>> cola() async => [for (final f in await dbTablet.query('_sync_queue')) '${f['tabla']}'];
    await hasta(() async => (await cola()).length == 1, que: 'solo queda la caja en la cola de la tablet');
    expect(await cola(), ['barra_cajas'], reason: 'la caja queda, marcada como entregada');
    await hasta(() async => cliente.porEntregar == 0, que: 'nada por entregar');
    expect(SyncQueue.confirmadasDe('barra_'), confirmadasAntes, reason: 'entregar no cuenta como subido');
    expect(await dbCelu.query('barra_ventas'), hasLength(3));
    expect(await dbCelu.query('barra_vales'), hasLength(3));
    expect(await dbCelu.query('barra_cajas'), hasLength(1));
    expect(await tablet.ventas(_fiesta), hasLength(3), reason: 'la tablet conserva todo: solo sale de la cola');
  });

  group('la base de la tablet', () {
    late Database db;
    late BarraLocal barra;

    setUp(() async {
      db = await base();
      barra = BarraLocal(abrir: () async => db, equipo: () async => 'tablet-1', reloj: () => DateTime.now().toUtc());
    });
    tearDown(() => db.close());

    test('una caja cerrada que llega de la central gana a la abierta de la cola, y la abierta sale', () async {
      final abierta = await barra.abrirCaja(eventoId: _fiesta, operadorId: 'op-1', operadorNombre: 'Tino', numeroCaja: 6);
      expect(await db.query('_sync_queue'), hasLength(1));
      final cerrada = abierta
          .cerrada(efectivoContado: 0, diferencia: 0, ahora: DateTime.now().toUtc())
          .sellada(hechoPor: 'Jefe', deviceId: 'celu', ahora: DateTime.now().toUtc());
      expect(await barra.guardarDeOtroEquipo('barra_cajas', cerrada.toMap()), isTrue);
      expect(await db.query('_sync_queue'), isEmpty, reason: 'la abierta ya no puede reabrir la caja en la nube');
      expect((await db.query('barra_cajas')).single['cerrada_at'], isNotNull);
    });

    test('la cerrada no le gana a la abierta si perdería algo (acá se corrigió el cambio)', () async {
      final abierta = await barra.abrirCaja(eventoId: _fiesta, operadorId: 'op-1', operadorNombre: 'Tino', numeroCaja: 6);
      await barra.ponerCambio(abierta, 5000, quien: 'Jefe');
      final cerradaSinElCambio = abierta
          .cerrada(efectivoContado: 0, diferencia: 0, ahora: DateTime.now().toUtc())
          .sellada(hechoPor: 'Tino', deviceId: 'tablet', ahora: DateTime.now().toUtc());
      expect(await barra.guardarDeOtroEquipo('barra_cajas', cerradaSinElCambio.toMap()), isFalse);
      expect(await db.query('_sync_queue'), hasLength(1), reason: 'la corrección del cambio sigue para subir');
      expect((await db.query('barra_cajas')).single['cambio_inicial'], 5000);
    });

    test('lo de este equipo en la cola sigue mandando para todo lo demás', () async {
      final abierta = await barra.abrirCaja(eventoId: _fiesta, operadorId: 'op-1', operadorNombre: 'Tino', numeroCaja: 6);
      final otra = abierta.sellada(hechoPor: 'Otro', deviceId: 'otro', ahora: DateTime.now().toUtc().add(const Duration(hours: 1)));
      expect(await barra.guardarDeOtroEquipo('barra_cajas', otra.toMap()), isFalse, reason: 'abierta contra abierta: manda la de acá');
      expect(await db.query('_sync_queue'), hasLength(1));
    });

    test('si no puede leer la cola, lo que espera subir tira (no es "nada")', () async {
      await db.execute('DROP TABLE _sync_queue');
      expect(() => barra.loQueEsperaSubir(_fiesta), throwsA(anything));
    });

    test('lo entregado a la central sale de la cola solo si dice lo mismo', () async {
      final caja = await barra.abrirCaja(eventoId: _fiesta, operadorId: 'op-1', operadorNombre: 'Tino', numeroCaja: 6);
      final venta = await barra.vender(
        caja: caja,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 3500,
        quien: 'Tino',
      );
      final mal = EnLaNube(tabla: 'barra_ventas', id: venta.id, actualizada: '2020-01-01T00:00:00.000Z');
      expect(await barra.entregadasALaCentral([mal]), 0);
      final bien = EnLaNube(tabla: 'barra_ventas', id: venta.id, actualizada: venta.toMap()['updated_at'] as String);
      expect(await barra.entregadasALaCentral([bien]), 1);
      expect([for (final f in await db.query('_sync_queue')) f['tabla']], ['barra_cajas']);
    });
  });
}
