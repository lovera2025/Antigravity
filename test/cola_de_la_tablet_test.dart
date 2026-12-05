import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/datos/barra_local.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

/// **La cola de la tablet y lo que subió la central** (5-dic-2026): la tablet le pregunta a
/// la central qué de lo suyo ya está en la nube y lo saca de su cola, **solo si la entrada
/// dice lo mismo** que lo confirmado. Sobre SQLite de verdad, en memoria: no sale nada de
/// la PC.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _otra = 'e0000000-0000-4000-8000-000000000002';

void main() {
  sqfliteFfiInit();
  late Database db;
  late DateTime reloj;
  late BarraLocal barra;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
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
    reloj = DateTime.utc(2026, 12, 5, 1);
    barra = BarraLocal(abrir: () async => db, equipo: () async => 'tablet-1', reloj: () => reloj);
  });

  tearDown(() => db.close());

  Future<CajaBarra> abrir({String evento = _fiesta, int numero = 1}) => barra.abrirCaja(
        eventoId: evento,
        operadorId: 'a0000000-0000-4000-8000-000000000001',
        operadorNombre: 'Marta',
        numeroCaja: numero,
      );

  Future<VentaBarra> vender(CajaBarra caja) => barra.vender(
        caja: caja,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 3500,
        quien: 'Marta',
      );

  Future<int> enLaCola() async => (await db.query('_sync_queue')).length;

  test('lo que espera subir: las tablas de la red de esa fiesta, con su hora', () async {
    final caja = await abrir();
    final venta = await vender(caja);
    await abrir(evento: _otra, numero: 2);
    final lista = await barra.loQueEsperaSubir(_fiesta);
    expect(lista.map((e) => e.clave).toSet(), {'barra_cajas/${caja.id}', 'barra_ventas/${venta.id}'});
    expect(lista.firstWhere((e) => e.tabla == 'barra_ventas').actualizada, venta.toMap()['updated_at']);
    expect(await barra.idsEnLaCola(), containsAll([caja.id, venta.id]));
  });

  test('lo confirmado por la central sale de la cola; la cuenta de "por subir" baja a cero', () async {
    final caja = await abrir();
    await vender(caja);
    final lista = await barra.loQueEsperaSubir(_fiesta);
    expect((await barra.pendientesDeLaBarra()).total, 2);
    expect(await barra.sacarDeLaCola(lista), 2);
    expect(await enLaCola(), 0);
    expect((await barra.pendientesDeLaBarra()).vacio, isTrue);
    expect(await barra.ventas(_fiesta), hasLength(1), reason: 'la venta sigue en la tablet: solo sale de la cola');
  });

  test('si la tablet la cambió después (cerró la caja), la entrada nueva queda para subir', () async {
    final caja = await abrir();
    final abierta = await barra.loQueEsperaSubir(_fiesta);
    reloj = reloj.add(const Duration(hours: 5));
    await barra.cerrarCaja(caja, efectivoContado: 0, diferencia: 0, quien: 'Marta');
    expect(await barra.sacarDeLaCola(abierta), 0, reason: 'la central confirmó la abierta; en la cola está la cerrada');
    expect(await enLaCola(), 1);
    final cerrada = await barra.loQueEsperaSubir(_fiesta);
    expect(cerrada.single.actualizada, isNot(abierta.single.actualizada));
    expect(await barra.sacarDeLaCola(cerrada), 1);
  });

  test('lo que no es de la red o no está en la cola no rompe nada', () async {
    final caja = await abrir();
    expect(
      await barra.sacarDeLaCola([
        EnLaNube(tabla: 'barra_precios', id: caja.id, actualizada: caja.toMap()['updated_at']?.toString()),
        const EnLaNube(tabla: 'barra_ventas', id: 'a0000000-0000-4000-8000-00000000ffff', actualizada: 'x'),
      ]),
      0,
    );
    expect(await enLaCola(), 1);
  });

  group('el catálogo que manda la central', () {
    Map<String, Object?> precio(double valor, String hora) => PrecioBarra.para(
          eventoId: _fiesta,
          productoId: 'a0000000-0000-4000-8000-0000000000aa',
          precio: valor,
          ahora: DateTime.parse(hora),
        ).toMap();

    Future<List<Map<String, Object?>>> precios() => db.query('barra_precios');

    test('se guarda sin encolar, y solo si es más nuevo', () async {
      expect(await barra.guardarDelCatalogo('barra_precios', precio(5000, '2026-12-04T20:00:00Z')), isTrue);
      expect(await enLaCola(), 0, reason: 'vino de la nube o del jefe: no se vuelve a subir');
      expect(await barra.guardarDelCatalogo('barra_precios', precio(4000, '2026-12-04T19:00:00Z')), isFalse,
          reason: 'uno más viejo no pisa');
      expect((await precios()).single['precio'], 5000);
      expect(await barra.guardarDelCatalogo('barra_precios', precio(6000, '2026-12-04T21:00:00Z')), isTrue);
      expect((await precios()).single['precio'], 6000);
    });

    test('lo que este equipo cambió y no subió manda', () async {
      final mio = PrecioBarra.fromMap(precio(4500, '2026-12-04T20:00:00Z'));
      await barra.guardarPrecio(mio, quien: 'Jefe');
      expect(await barra.guardarDelCatalogo('barra_precios', precio(7000, '2026-12-05T20:00:00Z')), isFalse);
      expect((await precios()).single['precio'], 4500);
    });

    test('el precio de lista y lo que no es del catálogo no se guardan', () async {
      expect(await barra.guardarDelCatalogo('barra_costos', {...precio(1, '2026-12-05T20:00:00Z')}), isFalse);
      expect(await barra.guardarDelCatalogo('barra_ventas', {...precio(1, '2026-12-05T20:00:00Z')}), isFalse);
    });

    test('lo que manda la central: el catálogo de la fiesta, sin el precio de lista', () async {
      await barra.guardarDelCatalogo('barra_precios', precio(5000, '2026-12-04T20:00:00Z'));
      final otra = PrecioBarra.para(eventoId: _otra, productoId: 'a0000000-0000-4000-8000-0000000000aa', precio: 1, ahora: reloj);
      await barra.guardarDelCatalogo('barra_precios', otra.toMap());
      final catalogo = await barra.filasDelCatalogo(_fiesta);
      expect(catalogo.keys.toSet(), {'barra_productos', 'barra_precios', 'barra_recetas', 'barra_recargos'});
      expect(catalogo['barra_precios']!.single['precio'], 5000);
    });
  });
}
