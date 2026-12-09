// **Subir sin pisar: lo viejo de una PC no le gana a lo nuevo de la nube** (8-dic-2026,
// `docs/SPEC_subir_sin_pisar_2026-12-08.md`).
//
// El 8-dic la PC B subió 49 filas de su cola que eran del 6-dic, y CORONA 710 de ROTONDA
// volvió de $12.000 a $10.000 y a stock 0. Cada prueba es una de la sección 6 de la spec.
//
// Corre contra una base SQLite temporal y una nube de mentira que guarda lo que se le
// escribe y le pone la hora como el disparador de la nube: no sale nada de la PC.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/core/services/cambios_que_gano_la_nube.dart';
import 'package:arguello_events/core/services/instalacion_id.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:arguello_events/core/services/subir_sin_pisar.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/core/utils/uuid_utils.dart';
import 'package:arguello_events/features/barra/datos/barra_local.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/nube_de_prueba.dart';
import 'helpers/reloj_de_prueba.dart';

const _rotonda = 'eeeeeeee-0000-4000-8000-000000000006';
const _corona = 'bbbbbbbb-0000-4000-8000-000000000710';
final _idCorona = UuidUtils.barraPrecioId(_rotonda, _corona);

String _iso(DateTime t) => t.toUtc().toIso8601String();

/// Una fila de precio como la tiene la nube.
Map<String, Object?> _precioEnLaNube({
  required double precio,
  required int? stock,
  required DateTime cuando,
  String quien = 'pc-a',
}) =>
    {
      'id': _idCorona,
      'evento_id': _rotonda,
      'producto_id': _corona,
      'precio': precio,
      'activo': true,
      'orden': 0,
      'stock_inicial': stock,
      'aviso_stock': null,
      'hecho_por': 'Jefe',
      'device_id': quien,
      'created_at': '2026-12-06T12:54:00.000Z',
      'updated_at': _iso(cuando),
    };

void main() {
  group('la regla, sin red', () {
    final aca = {'id': 'x', 'precio': 10000, 'activo': 1, 'updated_at': '2026-12-06T12:54:00Z', 'hecho_por': 'Jefe'};
    final igual = {'id': 'x', 'precio': 10000.0, 'activo': true, 'updated_at': '2026-12-08T10:00:00Z', 'hecho_por': 'Otro'};
    final distinta = {...igual, 'precio': 12000};

    test('sin fila en la nube, alta; igual, nada', () {
      expect(queHacerAlSubir(aca: aca, enLaNube: null, editadoAca: DateTime.utc(2026, 12, 6), soloSiNoEsta: false),
          QueHacerAlSubir.alta);
      expect(queHacerAlSubir(aca: aca, enLaNube: igual, editadoAca: DateTime.utc(2026, 12, 6), soloSiNoEsta: false),
          QueHacerAlSubir.igual);
    });

    test('distinta: gana la más nueva; lo armado por la app nunca gana', () {
      expect(queHacerAlSubir(aca: aca, enLaNube: distinta, editadoAca: DateTime.utc(2026, 12, 6), soloSiNoEsta: false),
          QueHacerAlSubir.ganaLaNube);
      expect(queHacerAlSubir(aca: aca, enLaNube: distinta, editadoAca: DateTime.utc(2026, 12, 9), soloSiNoEsta: false),
          QueHacerAlSubir.escribir);
      expect(queHacerAlSubir(aca: aca, enLaNube: distinta, editadoAca: DateTime.utc(2026, 12, 9), soloSiNoEsta: true),
          QueHacerAlSubir.ganaLaNube);
    });

    test('cuándo se editó acá: el updated_at del payload; sin él, cuándo se encoló', () {
      expect(cuandoSeEditoAca({'updated_at': '2026-12-06T12:54:00Z'}, DateTime.utc(2026, 12, 8)),
          DateTime.utc(2026, 12, 6, 12, 54));
      expect(cuandoSeEditoAca({}, DateTime.utc(2026, 12, 8)), DateTime.utc(2026, 12, 8));
    });

    test('el renglón de la constancia dice qué tenía este equipo y qué quedó', () {
      final c = CambioQueGanoLaNube(
        tabla: 'barra_precios',
        aca: {'id': 'x', 'precio': 10000, 'stock_inicial': 0, 'updated_at': 'a'},
        quedo: {'id': 'x', 'precio': 12000, 'stock_inicial': 120, 'updated_at': 'b'},
        cuando: DateTime.utc(2026, 12, 8, 19, 39),
        fiesta: 'ROTONDA',
        producto: 'CORONA 710',
      );
      expect(c.renglon, contains('Precio · CORONA 710 · ROTONDA'));
      expect(c.renglon, contains('precio: 10000 → 12000'));
      expect(c.renglon, contains('stock: 0 → 120'));
      expect(CambiosQueGanoLaNube.aviso(3), contains('3 cambios de esta PC no subieron porque otro equipo los cambió después'));
    });
  });

  group('el motor, contra una nube que guarda y sella', () {
    late Directory docs;
    late NubeDePrueba nube;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('subir_sin_pisar');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => docs.path,
      );
      nube = NubeDePrueba()
        ..guardaLoEscrito = true
        ..sellaComoLaNube = true;
      CambiosQueGanoLaNube.vistos();
      await LocalDatabase.instance;
    });

    tearDown(() async {
      CambiosQueGanoLaNube.vistos();
      await LocalDatabase.close();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    SyncEngine motor() {
      final cliente = nube.clienteSupabase();
      addTearDown(cliente.dispose);
      final m = SyncEngine(
        connectivity: RedDePrueba(),
        supabase: cliente,
        reloj: RelojDePrueba(),
        conCanalDelPulso: false,
        haySesion: () => true,
      );
      addTearDown(m.dispose);
      return m;
    }

    /// La barra de esta PC, con su reloj.
    BarraLocal barraDeLaPc(DateTime Function() reloj) =>
        BarraLocal(equipo: () async => 'pc-b', reloj: reloj);

    Future<Map<String, Object?>> filaLocal() async {
      final db = await LocalDatabase.instance;
      return (await db.query('barra_precios', where: 'id = ?', whereArgs: [_idCorona])).single;
    }

    List<String> escrituras() => [for (final p in nube.pedidas) if (p.startsWith('POST') || p.startsWith('PATCH')) p];

    test('1 · la del 8-dic: la cola vieja no pisa lo que se cambió después', () async {
      final ahora = DateTime.now().toUtc();
      // El 6-dic esta PC armó la fiesta con lo de la Técnica: CORONA a $10.000 sin stock.
      final barra = barraDeLaPc(() => ahora.subtract(const Duration(days: 2)));
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 10000, stockInicial: 0, ahora: ahora),
        quien: 'Jefe',
      );
      // Ayer, otra PC la corrigió a mano: $12.000 y 120 de stock.
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.subtract(const Duration(days: 1))),
      ];

      await motor().flushPending();

      expect(escrituras(), isEmpty, reason: 'no se escribe nada en la nube');
      expect(nube.filas['barra_precios']!.single['precio'], 12000);
      final local = await filaLocal();
      expect(local['precio'], 12000, reason: 'la PC se queda con lo de la nube');
      expect(local['stock_inicial'], 120);
      expect(await SyncQueue.getPending(limit: null), isEmpty, reason: 'la entrada sale de la cola');
      expect(CambiosQueGanoLaNube.sinMirar.value, hasLength(1), reason: 'se avisa en BARRA');
      final archivo = File('${File(await LocalDatabase.dbPath).parent.path}/${CambiosQueGanoLaNube.archivo}');
      expect(archivo.readAsStringSync(), contains('precio: 10000 → 12000'), reason: 'queda anotado');
    });

    test('2 · igual en la nube: cero escrituras, y sale de la cola', () async {
      final ahora = DateTime.now().toUtc();
      final barra = barraDeLaPc(() => ahora.subtract(const Duration(days: 2)));
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 12000, stockInicial: 120, ahora: ahora),
        quien: 'Jefe',
      );
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.subtract(const Duration(days: 1))),
      ];

      await motor().flushPending();

      expect(escrituras(), isEmpty);
      expect(await SyncQueue.getPending(limit: null), isEmpty);
      expect(CambiosQueGanoLaNube.sinMirar.value, isEmpty, reason: 'no es algo que avisar');
    });

    test('3 · la nube no la tiene: sube; si otro la sube en el medio, no la pisa', () async {
      final ahora = DateTime.now().toUtc();
      final barra = barraDeLaPc(() => ahora);
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 11000, stockInicial: 50, ahora: ahora),
        quien: 'Jefe',
      );
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 11000);
      expect(await SyncQueue.getPending(limit: null), isEmpty);

      // Otra vez, pero la otra PC la sube justo antes del alta (y más nueva).
      nube.filas['barra_precios'] = [];
      nube.pedidas.clear();
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 9000, stockInicial: 10, ahora: ahora),
        quien: 'Jefe',
      );
      var primera = true;
      nube.alPedir['barra_precios'] = () async {
        if (!primera || !nube.pedidas.last.startsWith('POST')) return;
        primera = false;
        nube.filas['barra_precios']!.add(
          _precioEnLaNube(precio: 13000, stock: 200, cuando: DateTime.now().toUtc().add(const Duration(minutes: 1))),
        );
      };
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 13000, reason: 'no pisó lo de la otra PC');
      expect((await filaLocal())['precio'], 13000);
      expect(await SyncQueue.getPending(limit: null), isEmpty);
    });

    test('4 · lo de acá es más nuevo: sube con candado; si la nube cambia en el medio, no pisa y vuelve a mirar', () async {
      final ahora = DateTime.now().toUtc();
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.subtract(const Duration(hours: 2))),
      ];
      final barra = barraDeLaPc(() => ahora);
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 12500, stockInicial: 120, ahora: ahora),
        quien: 'Jefe',
      );
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 12500, reason: 'la edición más nueva sube');
      expect(escrituras(), ['PATCH barra_precios']);

      // Otra vez: entre la lectura y la escritura, otra PC cambia la fila (más nueva).
      nube.pedidas.clear();
      final despues = ahora.add(const Duration(minutes: 5));
      await barraDeLaPc(() => despues).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 14000, stockInicial: 120, ahora: despues),
        quien: 'Jefe',
      );
      var cambio = false;
      nube.alPedir['barra_precios'] = () async {
        if (cambio || !nube.pedidas.last.startsWith('PATCH')) return;
        cambio = true;
        final f = nube.filas['barra_precios']!.single;
        f['stock_inicial'] = 90;
        f['updated_at'] = _iso(despues.add(const Duration(minutes: 1)));
      };
      await motor().flushPending();
      final enLaNube = nube.filas['barra_precios']!.single;
      expect(enLaNube['stock_inicial'], 90, reason: 'el candado no dejó pisar lo de la otra PC');
      expect(enLaNube['precio'], 12500, reason: 'y al volver a mirar ganó lo más nuevo');
      expect(await SyncQueue.getPending(limit: null), isEmpty);
    });

    test('5 · lo que arma la app sola no pisa lo cargado a mano, aunque sea de ahora', () async {
      final ahora = DateTime.now().toUtc();
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.subtract(const Duration(days: 1))),
      ];
      await barraDeLaPc(() => ahora).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 10000, stockInicial: 0, ahora: ahora),
        quien: 'Jefe',
        soloSiNoEsta: true,
      );
      await motor().flushPending();
      expect(escrituras(), isEmpty);
      expect((await filaLocal())['precio'], 12000);
      expect(await SyncQueue.getPending(limit: null), isEmpty);
    });

    test('6 · el reloj de la PC atrasado 3 horas, con una edición de verdad más nueva: sube', () async {
      final ahora = DateTime.now().toUtc();
      nube.horaDelServidor = () => DateTime.now().toUtc().add(const Duration(hours: 3));
      // La otra PC la guardó hace una hora, en hora de la nube.
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.add(const Duration(hours: 2))),
      ];
      // Esta PC, con el reloj 3 horas atrás, la edita ahora (en su hora).
      await barraDeLaPc(() => ahora).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 15000, stockInicial: 120, ahora: ahora),
        quien: 'Jefe',
      );
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 15000, reason: 'corregida por los relojes, es más nueva');
      expect(nube.pedidas, contains('HEAD barra_precios'), reason: 'midió la hora de la nube');
    });

    test('7 · lo que solo agrega y barra_cajas: el camino de siempre, sin leer antes', () async {
      final ahora = DateTime.now().toUtc();
      final caja = CajaBarra.abrir(
        eventoId: _rotonda,
        operadorId: null,
        operadorNombre: 'MARTA',
        numeroCaja: 1,
        cambioInicial: 0,
        ahora: ahora,
      );
      final db = await LocalDatabase.instance;
      await db.insert('barra_cajas', caja.toMap());
      await SyncQueue.enqueue(
        tabla: 'barra_cajas',
        operacion: SyncOperation.insert,
        registroId: caja.id,
        payload: caja.toMap(),
      );
      await motor().flushPending();
      expect(nube.pedidas, ['POST barra_cajas'], reason: 'sin leer antes ni medir la hora');
      expect(tablasSinPisar, isNot(contains('barra_cajas')));
      for (final t in ['barra_ventas', 'barra_vales', 'barra_anulaciones', 'barra_cierres', 'barra_stock_movimientos', 'barra_caja_movimientos']) {
        expect(tablasSinPisar, isNot(contains(t)), reason: '$t solo agrega');
      }
    });

    test('8 · después de subir, la fila de acá queda con el updated_at de la nube', () async {
      final ahora = DateTime.now().toUtc();
      final server = ahora.add(const Duration(seconds: 7, microseconds: 123456));
      nube.horaDelServidor = () => server;
      await barraDeLaPc(() => ahora).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 11000, stockInicial: 50, ahora: ahora),
        quien: 'Jefe',
      );
      await motor().flushPending();
      final enLaNube = nube.filas['barra_precios']!.single['updated_at'];
      expect((await filaLocal())['updated_at'], enLaNube);
    });

    test('9 · una persona edita una fila armada antes de que suba: sube como edición', () async {
      final ahora = DateTime.now().toUtc();
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.subtract(const Duration(days: 1))),
      ];
      final barra = barraDeLaPc(() => ahora);
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 10000, stockInicial: 0, ahora: ahora),
        quien: 'Jefe',
        soloSiNoEsta: true,
      );
      // Antes de subir, el jefe le pone el precio a mano.
      await barra.guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 13000, stockInicial: 150, ahora: ahora),
        quien: 'Jefe',
      );
      final cola = await SyncQueue.getPending(limit: null);
      expect(cola.single.payload[kSoloSiNoEsta], isFalse, reason: 'la edición borra la marca');
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 13000);
    });

    // Revisión independiente del 9-dic: el `updated_at` de la nube es la hora del servidor al
    // guardar, así que la versión anterior de este mismo equipo parecía "más nueva".
    test('10 · una corrección rápida en la misma PC no se pierde', () async {
      SharedPreferences.setMockInitialValues({'caja_device_id': 'pc-b'});
      expect(await InstalacionId.inicializar(), 'pc-b');
      final ahora = DateTime.now().toUtc();
      // Lo que esta misma PC subió recién (la nube le puso su hora, un poco después).
      nube.filas['barra_precios'] = [
        _precioEnLaNube(precio: 12000, stock: 120, cuando: ahora.add(const Duration(seconds: 5)), quien: 'pc-b'),
      ];
      await barraDeLaPc(() => ahora).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 12500, stockInicial: 120, ahora: ahora),
        quien: 'Jefe',
      );
      await motor().flushPending();
      expect(nube.filas['barra_precios']!.single['precio'], 12500, reason: 'era su propia versión anterior');
      expect(CambiosQueGanoLaNube.sinMirar.value, isEmpty);
    });

    test('11 · si otra PC ya armó la fiesta, lo que esta armó sola de más no se sube y se saca', () async {
      SharedPreferences.setMockInitialValues({'caja_device_id': 'pc-b'});
      await InstalacionId.inicializar();
      final ahora = DateTime.now().toUtc();
      const otroProducto = 'bbbbbbbb-0000-4000-8000-000000000999';
      final suyo = {..._precioEnLaNube(precio: 6000, stock: 480, cuando: ahora), 'producto_id': otroProducto};
      suyo['id'] = UuidUtils.barraPrecioId(_rotonda, otroProducto);
      nube.filas['barra_precios'] = [suyo];
      await barraDeLaPc(() => ahora).guardarPrecio(
        PrecioBarra.para(eventoId: _rotonda, productoId: _corona, precio: 10000, stockInicial: 0, ahora: ahora),
        quien: 'Jefe',
        soloSiNoEsta: true,
      );
      await motor().flushPending();
      expect(escrituras(), isEmpty, reason: 'no se mezcla con lo que armó la otra');
      final db = await LocalDatabase.instance;
      expect(await db.query('barra_precios', where: 'id = ?', whereArgs: [_idCorona]), isEmpty);
      expect(await SyncQueue.getPending(limit: null), isEmpty);
      expect(CambiosQueGanoLaNube.sinMirar.value.single.renglon, contains('otra PC ya armó esa fiesta'));
    });
  });
}
