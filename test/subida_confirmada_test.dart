// **Algo está subido solo cuando la nube lo devuelve, con esa fila** (6-dic-2026).
//
// El pedido del usuario: "que por un error de subida o fallido no invente que subió y
// no sea que no suba nada: que suba y confirme que realmente subió lo pendiente". Cada
// prueba es un camino que hasta el 6-dic daba algo por subido sin estarlo (la auditoría
// está en "La auditoría del 6-dic" de docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md).
//
// Corre contra una base SQLite temporal y una nube de mentira que guarda lo que se le
// escribe: no sale nada de la PC.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/respuesta_de_la_nube.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/recepcion/repositories/invitados_repository.dart';

import 'helpers/nube_de_prueba.dart';
import 'helpers/reloj_de_prueba.dart';

const _ev = 'eeeeeeee-0000-4000-8000-000000000001';
const _juan = 'aaaaaaaa-0000-4000-8000-000000000001';
const _ana = 'aaaaaaaa-0000-4000-8000-000000000002';

Map<String, Object?> _invitado(String id, {String estado = 'pendiente'}) => {
      'id': id,
      'evento_id': _ev,
      'nombre_completo': 'PEREZ, JUAN',
      'dni': '',
      'numero_mesa': '12',
      'estado_ingreso': estado,
      'intentos_fallidos': 0,
      'updated_at': '2026-12-04T23:00:00.000Z',
      'created_at': '2026-12-04T22:00:00.000Z',
    };

Future<void> _eventoEnLaBase() async {
  final db = await LocalDatabase.instance;
  await db.insert('eventos', {
    'id': _ev,
    'cliente_id': 'cccccccc-0000-4000-8000-000000000001',
    'tipo': 'Egresados',
    'fecha_evento': '2026-12-12',
    'modalidad': 'masivo',
  });
}

void main() {
  group('qué quiso decir la nube, por el código', () {
    test('la nube caída, el padre que falta, sin permiso y un rechazo', () {
      expect(queDijoLaNube(const SocketException('Failed host lookup')), QueDijoLaNube.noEsta);
      expect(queDijoLaNube(const PostgrestException(message: 'x', code: '503')), QueDijoLaNube.noEsta);
      expect(
        queDijoLaNube(const PostgrestException(message: 'violates foreign key constraint', code: '23503')),
        QueDijoLaNube.faltaElPadre,
      );
      expect(
        queDijoLaNube(const PostgrestException(message: 'new row violates row-level security policy', code: '42501')),
        QueDijoLaNube.sinPermiso,
      );
      expect(queDijoLaNube(const PostgrestException(message: 'JWT expired', code: 'PGRST301')), QueDijoLaNube.sinPermiso);
      expect(queDijoLaNube(const SinSesionParaSubir()), QueDijoLaNube.sinPermiso);
      // Un único repetido por otra columna: la nube **no** la tiene. Antes se sacaba
      // de la cola porque el texto decía "duplicate".
      expect(
        queDijoLaNube(const PostgrestException(message: 'duplicate key value violates unique constraint', code: '23505')),
        QueDijoLaNube.rechazo,
      );
      // "there is no unique or exclusion constraint…": antes, por decir "unique", se
      // daba por subida.
      expect(
        queDijoLaNube(const PostgrestException(message: 'there is no unique or exclusion constraint', code: '42P10')),
        QueDijoLaNube.rechazo,
      );
      expect(queDijoLaNube(const NoLaConfirmo('no devolvió')), QueDijoLaNube.rechazo);
    });
  });

  group('el motor, contra una nube que guarda', () {
    late Directory docs;
    late NubeDePrueba nube;
    late RelojDePrueba reloj;
    late RedDePrueba red;
    var sesion = true;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('subida_confirmada');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => docs.path,
      );
      nube = NubeDePrueba()..guardaLoEscrito = true;
      reloj = RelojDePrueba();
      red = RedDePrueba();
      sesion = true;
      await LocalDatabase.instance;
    });

    tearDown(() async {
      await LocalDatabase.close();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    SyncEngine motor() {
      final cliente = nube.clienteSupabase();
      addTearDown(cliente.dispose);
      final m = SyncEngine(
        connectivity: red,
        supabase: cliente,
        reloj: reloj,
        conCanalDelPulso: false,
        haySesion: () => sesion,
      );
      addTearDown(m.dispose);
      return m;
    }

    Future<List<SyncQueueEntry>> cola() => SyncQueue.getPending(limit: null);

    Future<void> enLaBase(Map<String, Object?> fila) async {
      final db = await LocalDatabase.instance;
      await db.insert('invitados', fila);
    }

    test('un alta que la nube devuelve sale de la cola, y la nube la tiene', () async {
      final m = motor();
      await enLaBase(_invitado(_juan));
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.insert,
        registroId: _juan,
        payload: _invitado(_juan),
      );
      final antes = SyncQueue.confirmadasDe('invitados');
      await m.flushPending();
      expect(await cola(), isEmpty);
      expect(nube.filas['invitados']!.single['id'], _juan);
      expect(SyncQueue.confirmadasDe('invitados'), antes + 1, reason: 'cuenta como subida confirmada');
    });

    test('si la nube contesta sin devolver la fila, no se da por subida', () async {
      final m = motor();
      nube.sinDevolver.add('POST invitados');
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.insert,
        registroId: _juan,
        payload: _invitado(_juan),
      );
      await m.flushPending();
      final quedan = await cola();
      expect(quedan, hasLength(1), reason: 'sin la fila de vuelta, sigue en la cola');
      expect(quedan.single.intentos, 1, reason: 'contada y a la vista');
      expect(quedan.single.ultimoError, contains('NO_CONFIRMADA'));
    });

    test('un cambio sobre una fila que la nube no tiene (la Tele 2) sube la fila entera', () async {
      final m = motor();
      // La Tele 1 le pasó la fila a esta tele sin subirla: está acá, no en la nube.
      await enLaBase(_invitado(_juan));
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.update,
        registroId: _juan,
        payload: {'id': _juan, 'estado_ingreso': 'ingresado', 'updated_at': '2026-12-04T23:30:00.000Z'},
      );
      final db = await LocalDatabase.instance;
      await db.update('invitados', {'estado_ingreso': 'ingresado'}, where: 'id = ?', whereArgs: [_juan]);

      await m.flushPending();

      expect(nube.pedidas, containsAllInOrder(['PATCH invitados', 'POST invitados']));
      final enLaNube = nube.filas['invitados']!.single;
      expect(enLaNube['estado_ingreso'], 'ingresado', reason: 'el ingreso no se perdió');
      expect(enLaNube['nombre_completo'], 'PEREZ, JUAN', reason: 'subió entera');
      expect(await cola(), isEmpty);
    });

    test('un pago que otra PC borró a mano no revive con un cambio pendiente de esta: gana el borrado',
        () async {
      // Lo encontró la revisión independiente de la 6.9.14: el operario cobra sin internet,
      // la cuenta del alumno le reescribe los pagos (un cambio por pago), y mientras tanto
      // el jefe borra uno en la oficina. Al volver internet, ese pago no puede volver.
      final m = motor();
      const pago = 'bbbbbbbb-0000-4000-8000-000000000009';
      final db = await LocalDatabase.instance;
      await db.insert('pagos_contrato_alumno', {
        'id': pago,
        'contrato_alumno_id': 'cccccccc-0000-4000-8000-000000000001',
        'monto': 60000,
        'concepto': 'Cuota 2',
        'fecha_pago': '2026-12-04',
        'created_at': '2026-12-04T20:00:00.000Z',
        'updated_at': '2026-12-04T20:00:00.000Z',
      });
      await SyncQueue.enqueue(
        tabla: 'pagos_contrato_alumno',
        operacion: SyncOperation.update,
        registroId: pago,
        payload: {'id': pago, 'concepto': 'Cuota 2 y 3', 'updated_at': '2026-12-04T23:30:00.000Z'},
      );
      // Otro pago de la familia, en los dos lados (con la nube vacía la revisión no
      // borra nada: lo toma por la sesión).
      final otro = {
        'id': 'bbbbbbbb-0000-4000-8000-000000000008',
        'contrato_alumno_id': 'cccccccc-0000-4000-8000-000000000001',
        'monto': 60000,
        'concepto': 'Cuota 1',
        'updated_at': '2026-11-04T20:00:00.000Z',
      };
      await db.insert('pagos_contrato_alumno', otro);
      // En la nube ya no está el de la cuota 2: lo borró el jefe.
      nube.filas['pagos_contrato_alumno'] = [Map<String, Object?>.from(otro)];

      await m.flushPending();

      expect(nube.filas['pagos_contrato_alumno']!.map((f) => f['id']), [otro['id']],
          reason: 'antes subía el pago entero y revivía');
      expect(nube.pedidas, isNot(contains('POST pagos_contrato_alumno')));
      expect(await cola(), isEmpty, reason: 'el cambio se descarta: ganó el borrado');
      expect(await db.query('pagos_contrato_alumno', where: 'id = ?', whereArgs: [pago]), isEmpty,
          reason: 'y la revisión de lo borrado lo saca de esta PC');
    });

    test('si la nube tiene la fila pero no dejó cambiarla, no se da por borrada: queda en la cola', () async {
      final m = motor();
      const pago = 'bbbbbbbb-0000-4000-8000-000000000010';
      final fila = {
        'id': pago,
        'contrato_alumno_id': 'cccccccc-0000-4000-8000-000000000001',
        'monto': 60000,
        'concepto': 'Cuota 2',
        'updated_at': '2026-12-04T20:00:00.000Z',
      };
      final db = await LocalDatabase.instance;
      await db.insert('pagos_contrato_alumno', fila);
      await SyncQueue.enqueue(
        tabla: 'pagos_contrato_alumno',
        operacion: SyncOperation.update,
        registroId: pago,
        payload: {'id': pago, 'concepto': 'Cuota 2 y 3'},
      );
      nube.filas['pagos_contrato_alumno'] = [Map<String, Object?>.from(fila)];
      nube.sinDevolver.add('PATCH pagos_contrato_alumno');

      await m.flushPending();

      expect(await cola(), hasLength(1), reason: 'no se inventa ni que subió ni que se borró');
      expect(await db.query('pagos_contrato_alumno', where: 'id = ?', whereArgs: [pago]), hasLength(1));
    });

    test('un cambio que no está ni acá ni en la nube queda en la cola, contado', () async {
      final m = motor();
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.update,
        registroId: _juan,
        payload: {'id': _juan, 'estado_ingreso': 'ingresado'},
      );
      await m.flushPending();
      final quedan = await cola();
      expect(quedan, hasLength(1));
      expect(quedan.single.ultimoError, contains('NO_CONFIRMADA'));
    });

    test('sin sesión, un borrado no se manda (la nube lo ignoraría): queda sin contarse', () async {
      final m = motor();
      sesion = false;
      nube.filas['invitados'] = [_invitado(_juan)];
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.delete,
        registroId: _juan,
        payload: {'id': _juan},
      );
      await m.flushPending();
      expect(nube.pedidas.where((p) => p.startsWith('DELETE')), isEmpty);
      final quedan = await cola();
      expect(quedan, hasLength(1));
      expect(quedan.single.intentos, 0, reason: 'no es culpa de la fila');
      expect(m.lastError, kSinPermisoParaSubir);
      expect(nube.filas['invitados'], hasLength(1));

      // Con la sesión de vuelta, sube.
      sesion = true;
      await m.flushPending();
      expect(await cola(), isEmpty);
      expect(nube.filas['invitados'], isEmpty);
    });

    test('sin permiso (42501): no se toca el padre y se corta la pasada', () async {
      final m = motor();
      nube.fallan['POST invitados'] = 42501;
      await _eventoEnLaBase();
      for (final id in [_juan, _ana]) {
        await SyncQueue.enqueue(
          tabla: 'invitados',
          operacion: SyncOperation.insert,
          registroId: id,
          payload: _invitado(id),
        );
      }
      await m.flushPending();
      expect(nube.pedidas.where((p) => p == 'POST invitados'), hasLength(1),
          reason: 'todas van a fallar igual: se corta');
      final quedan = await cola();
      expect(quedan.map((e) => e.tabla).toSet(), {'invitados'},
          reason: 'antes, por decir "violates", se volvía a subir el evento con la copia de esta PC');
      expect(quedan.every((e) => e.intentos == 0), isTrue);
      expect(m.lastError, kSinPermisoParaSubir);
    });

    test('un único repetido (23505) queda en la cola: nunca se saca por el texto', () async {
      final m = motor();
      nube.fallan['POST invitados'] = 23505;
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.insert,
        registroId: _juan,
        payload: _invitado(_juan),
      );
      await m.flushPending();
      var quedan = await cola();
      expect(quedan, hasLength(1), reason: 'antes se sacaba: "ya existía en la nube"');
      expect(quedan.single.intentos, 1);

      // (El 42P10 se prueba arriba, en "qué quiso decir la nube".)
      nube.fallan.remove('POST invitados');
      await m.flushPending();
      quedan = await cola();
      expect(quedan, isEmpty, reason: 'cuando la nube la toma, sale');
    });

    test('el padre que falta (23503) es el único caso en que se vuelve a subir el padre', () async {
      final m = motor();
      nube.fallan['POST invitados'] = 23503;
      await _eventoEnLaBase();
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.insert,
        registroId: _juan,
        payload: _invitado(_juan),
      );
      await m.flushPending();
      final quedan = await cola();
      expect(quedan.map((e) => e.tabla), contains('eventos'), reason: 'el padre vuelve a subir');
      expect(quedan.where((e) => e.tabla == 'invitados'), hasLength(1));
    });
  });

  group('la cola junta operaciones sin suponer nada de la nube', () {
    late Directory docs;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('cola_sin_suponer');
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

    Future<List<SyncQueueEntry>> cola() => SyncQueue.getPending(limit: null);

    test('alta y después borrado: queda el borrado (el alta pudo estar subiendo)', () async {
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.insert, registroId: _juan, payload: _invitado(_juan));
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.delete, registroId: _juan, payload: {'id': _juan});
      final quedan = await cola();
      expect(quedan.single.operacion, SyncOperation.delete);
    });

    test('borrado y después un cambio de una pantalla vieja: sigue el borrado', () async {
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.delete, registroId: _juan, payload: {'id': _juan});
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.update,
        registroId: _juan,
        payload: {'id': _juan, 'estado_ingreso': 'ingresado'},
      );
      expect((await cola()).single.operacion, SyncOperation.delete);
    });

    test('borrado y la fila vuelta a cargar (un cambio con la fila acá): sube entera', () async {
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.delete, registroId: _juan, payload: {'id': _juan});
      final db = await LocalDatabase.instance;
      await db.insert('invitados', _invitado(_juan, estado: 'ingresado'));
      await SyncQueue.enqueue(
        tabla: 'invitados',
        operacion: SyncOperation.update,
        registroId: _juan,
        payload: {'id': _juan, 'estado_ingreso': 'ingresado'},
      );
      final e = (await cola()).single;
      expect(e.operacion, SyncOperation.insert);
      expect(e.payload['nombre_completo'], 'PEREZ, JUAN');
    });

    test('borrado y después alta del mismo id: alta', () async {
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.delete, registroId: _juan, payload: {'id': _juan});
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.insert, registroId: _juan, payload: _invitado(_juan));
      expect((await cola()).single.operacion, SyncOperation.insert);
    });

    test('sacar una entrada que ya no está dice que no la sacó', () async {
      await SyncQueue.enqueue(
          tabla: 'invitados', operacion: SyncOperation.insert, registroId: _juan, payload: _invitado(_juan));
      final e = (await cola()).single;
      expect(await SyncQueue.markCompleted(e.id!, leidaCon: e.createdAt), isTrue);
      expect(await SyncQueue.markCompleted(e.id!, leidaCon: e.createdAt), isFalse);
    });
  });

  group('la puerta: lo que cuenta la línea', () {
    late Directory docs;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('borrados_puerta');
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

    test('un borrado sin subir cuenta para la línea (antes decía "Todo subido")', () async {
      final nube = NubeDePrueba();
      final cliente = nube.clienteSupabase();
      addTearDown(cliente.dispose);
      final repo = InvitadosRepository(cliente, RedDePrueba(AppConnectivity.offline), haySesion: () => true);
      final db = await LocalDatabase.instance;
      await db.insert('invitados', _invitado(_juan));
      await repo.eliminar(_juan);
      expect(await repo.idsSinSubir(_ev), {_juan});
    });
  });

  group('la puerta: el ingreso marcado en la Tele 2', () {
    late Directory docs;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      docs = Directory.systemTemp.createTempSync('ingreso_tele2');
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

    test('la fila que le pasó la Tele 1 sin subir: el ingreso no se da por subido '
        'hasta que la nube lo tiene', () async {
      final nube = NubeDePrueba()..guardaLoEscrito = true;
      final cliente = nube.clienteSupabase();
      addTearDown(cliente.dispose);
      final red = RedDePrueba();
      final repo = InvitadosRepository(cliente, red, haySesion: () => true);
      await repo.guardarDeOtraTele(_ev, [
        {..._invitado(_juan)},
      ]);
      await repo.marcarIngreso(_juan, saludar: false);
      // La subida inmediata de la puerta: la nube no tiene la fila.
      for (var i = 0; i < 20 && !nube.pedidas.contains('PATCH invitados'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final quedan = await SyncQueue.getPending(limit: null);
      expect(quedan, hasLength(1), reason: 'antes: "listo" sin tocar nada, y el ingreso se perdía');

      // El motor la sube entera.
      final m = SyncEngine(
        connectivity: red,
        supabase: cliente,
        reloj: RelojDePrueba(),
        conCanalDelPulso: false,
        haySesion: () => true,
      );
      addTearDown(m.dispose);
      await m.flushPending();
      expect(await SyncQueue.getPending(limit: null), isEmpty);
      expect(nube.filas['invitados']!.single['estado_ingreso'], 'ingresado');
      expect(jsonEncode(nube.filas['invitados']!.single), contains('PEREZ, JUAN'));
    });
  });
}
