// **La comprobación final con la nube** (6-dic-2026): cuando la cola de la barra queda
// vacía después de subir, se mira en la nube que esté todo lo de las cajas de este equipo;
// lo que no está vuelve a subir. Y una bajada no vuelve a abrir una caja cerrada.
//
// Base SQLite temporal y nubes de mentira: no sale nada de la PC.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/central/comprobacion_con_la_nube.dart';
import 'package:arguello_events/features/barra/datos/barra_local.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';

import 'helpers/nube_de_prueba.dart';
import 'helpers/reloj_de_prueba.dart';

const _fiesta = 'eeeeeeee-0000-4000-8000-000000000001';
const _caja = 'cccccccc-0000-4000-8000-000000000001';
const _cajaDeOtra = 'cccccccc-0000-4000-8000-000000000002';
String _id(int n) => 'aaaaaaaa-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, Object?> _cajaFila(String id, {String equipo = 'tablet-a', String? cerrada, num cambio = 0}) => {
      'id': id,
      'evento_id': _fiesta,
      'operador_id': 'op',
      'operador_nombre': 'Marta',
      'numero_caja': 1,
      'sede': 'Barra 1',
      'cambio_inicial': cambio,
      'abierta_at': '2026-12-12T23:00:00.000Z',
      'cerrada_at': cerrada,
      'efectivo_contado': cerrada == null ? null : 1000,
      'diferencia': cerrada == null ? null : 0,
      'nota_cierre': null,
      'hecho_por': 'Marta',
      'device_id': equipo,
      'created_at': '2026-12-12T23:00:00.000Z',
      'updated_at': cerrada ?? '2026-12-12T23:00:00.000Z',
    };

class _Aca implements LoDeMisCajas {
  final Map<String, List<Map<String, Object?>>> lo;
  final encoladas = <String>[];
  _Aca(this.lo);

  @override
  Future<Map<String, List<Map<String, Object?>>>> loDeMisCajas({required DateTime desde}) async => lo;

  @override
  Future<Map<String, List<Map<String, Object?>>>> loQueHizoFueraDeSusCajas({required DateTime desde}) async => {};

  @override
  Future<bool> volverASubir(String tabla, Map<String, Object?> fila) async {
    encoladas.add('$tabla/${fila['id']}');
    return true;
  }
}

class _Nube implements NubeParaComprobar {
  final cajasEnLaNube = <String, Map<String, Object?>>{};
  final ids = <String, Set<String>>{};
  var falla = false;

  @override
  Future<Map<String, Map<String, Object?>>> cajas(Iterable<String> pedidas) async {
    if (falla) throw StateError('la nube no contesta (prueba)');
    return {for (final id in pedidas) if (cajasEnLaNube[id] case final c?) id: c};
  }

  @override
  Future<Set<String>> idsDeLasCajas(String tabla, Iterable<String> cajas) async {
    if (falla) throw StateError('la nube no contesta (prueba)');
    return ids[tabla] ?? {};
  }

  @override
  Future<Set<String>> idsQueTiene(String tabla, Iterable<String> pedidos) async {
    if (falla) throw StateError('la nube no contesta (prueba)');
    return {for (final id in pedidos) if (ids[tabla]?.contains(id) ?? false) id};
  }
}

void main() {
  group('la cuenta', () {
    test('lo que la nube no tiene vuelve a subir; lo que tiene, no', () async {
      final aca = _Aca({
        'barra_cajas': [_cajaFila(_caja, cerrada: '2026-12-13T05:00:00.000Z')],
        'barra_ventas': [
          {'id': _id(1)},
          {'id': _id(2)},
          {'id': _id(3)},
        ],
        'barra_vales': [
          {'id': _id(10)},
        ],
      });
      final nube = _Nube()
        // La nube la tiene abierta: la cerrada de acá vuelve a subir.
        ..cajasEnLaNube[_caja] = _cajaFila(_caja)
        ..ids['barra_ventas'] = {_id(1), _id(2)};
      final r = await ComprobacionConLaNube(aca: aca, nube: nube).comprobar();
      expect(r.volvieronASubir, 3);
      expect(aca.encoladas, ['barra_cajas/$_caja', 'barra_ventas/${_id(3)}', 'barra_vales/${_id(10)}']);
    });

    test('una caja que la nube tiene distinta (el jefe corrigió el cambio) no se pisa', () async {
      final aca = _Aca({
        'barra_cajas': [_cajaFila(_caja, cerrada: '2026-12-13T05:00:00.000Z')],
      });
      final nube = _Nube()
        ..cajasEnLaNube[_caja] = {..._cajaFila(_caja, cerrada: '2026-12-13T05:00:00+00:00'), 'cambio_inicial': 5000};
      final r = await ComprobacionConLaNube(aca: aca, nube: nube).comprobar();
      expect(r.volvieronASubir, 0);
    });

    test('si la nube no contesta, tira: no se dice "comprobado"', () async {
      final aca = _Aca({
        'barra_cajas': [_cajaFila(_caja)],
      });
      final nube = _Nube()..falla = true;
      await expectLater(ComprobacionConLaNube(aca: aca, nube: nube).comprobar(), throwsA(anything));
    });
  });

  group('en la base del equipo', () {
    late Directory docs;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('comprobacion_nube');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => docs.path,
      );
      await LocalDatabase.instance;
    });

    tearDown(() async {
      await LocalDatabase.close();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    test('lo de mis cajas: solo las de este equipo y recientes; volver a subir, una sola vez', () async {
      final db = await LocalDatabase.instance;
      await db.insert('barra_cajas', _cajaFila(_caja));
      await db.insert('barra_cajas', _cajaFila(_cajaDeOtra, equipo: 'tablet-b'));
      await db.insert('barra_cajas', {..._cajaFila(_id(99)), 'abierta_at': '2026-11-01T23:00:00.000Z'});
      final barra = BarraLocal(equipo: () async => 'tablet-a', reloj: () => DateTime.utc(2026, 12, 13, 6));
      final lo = await barra.loDeMisCajas(desde: DateTime.utc(2026, 12, 10));
      expect([for (final c in lo['barra_cajas']!) c['id']], [_caja]);
      expect(await barra.volverASubir('barra_cajas', lo['barra_cajas']!.single), isTrue);
      expect(await barra.volverASubir('barra_cajas', lo['barra_cajas']!.single), isFalse,
          reason: 'ya está en la cola');
      final cola = await SyncQueue.getPending(limit: null);
      expect(cola.single.operacion, SyncOperation.insert);
      expect(cola.single.payload['device_id'], 'tablet-a', reason: 'sube entera');
    });

    test('una bajada no vuelve a abrir una caja que este equipo tiene cerrada', () async {
      final db = await LocalDatabase.instance;
      await db.insert('barra_cajas', _cajaFila(_caja, cerrada: '2026-12-13T05:00:00.000Z'));
      final nube = NubeDePrueba()..filas['barra_cajas'] = [_cajaFila(_caja)];
      final cliente = nube.clienteSupabase();
      addTearDown(cliente.dispose);
      final motor = SyncEngine(
        connectivity: RedDePrueba(),
        supabase: cliente,
        reloj: RelojDePrueba(),
        conCanalDelPulso: false,
        haySesion: () => true,
      );
      addTearDown(motor.dispose);
      // Las cajas bajan con lo del cobro (el jefe las mira en vivo).
      expect(await motor.pullOperationalUpdates(incluirTablasDeCarga: false), isTrue);
      expect(nube.pedidas, contains('GET barra_cajas'));
      final aca = await db.query('barra_cajas', where: 'id = ?', whereArgs: [_caja]);
      expect(aca.single['cerrada_at'], isNotNull, reason: 'antes la reabría');
      expect(cajaQueNoSeReabre({_caja}, _caja, {'cerrada_at': null}), isTrue);
      expect(cajaQueNoSeReabre({_caja}, _caja, {'cerrada_at': '2026-12-13T05:00:00+00:00'}), isFalse);
    });
  });

  group('la línea, al terminar de subir', () {
    final ahora = DateTime(2026, 12, 12, 23, 41);

    test('termina de subir con internet: se comprueba y dice "comprobado con la nube"; en reposo, no', () async {
      var quedan = 2;
      var comprobaciones = 0;
      final puesta = PuestaAlDiaBarra(
        accesos: AccesosBarra(
          bajar: () async => true,
          contarFiestas: () async => 1,
          contarSinSubir: () async => quedan,
          leerAlDia: () async => ahora,
          anotarAlDia: (_) async {},
          ahora: () => ahora,
          confirmadas: () => 2 - quedan,
          comprobar: () async {
            comprobaciones++;
            return ResultadoDeLaComprobacion(a: ahora, volvieronASubir: 0);
          },
        ),
        hayInternet: true,
      );
      addTearDown(puesta.dispose);
      await puesta.recontar();
      expect(comprobaciones, 0, reason: 'había algo: no se comprueba');
      quedan = 0;
      await puesta.recontar();
      while (puesta.comprobando) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(comprobaciones, 1);
      expect(puesta.datos.palabras(ahora: ahora).texto, 'Todo subido · comprobado con la nube a las 23:41');
      await puesta.recontar();
      expect(comprobaciones, 1, reason: 'en reposo no se vuelve a comprobar');
    });

    test('si algo no estaba, vuelve a la cola y se cuenta de nuevo', () async {
      var quedan = 1;
      final puesta = PuestaAlDiaBarra(
        accesos: AccesosBarra(
          bajar: () async => true,
          contarFiestas: () async => 1,
          contarSinSubir: () async => quedan,
          leerAlDia: () async => ahora,
          anotarAlDia: (_) async {},
          ahora: () => ahora,
          comprobar: () async {
            quedan = 1; // Volvió a la cola.
            return ResultadoDeLaComprobacion(a: ahora, volvieronASubir: 1);
          },
        ),
        hayInternet: true,
      );
      addTearDown(puesta.dispose);
      await puesta.recontar();
      quedan = 0;
      await puesta.recontar();
      while (puesta.comprobando) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(puesta.datos.porSubir.total, 1);
      expect(puesta.datos.comprobadoA, isNull);
      expect(puesta.datos.palabras(ahora: ahora).texto, isNot(startsWith('Todo subido')));
    });
  });
}
