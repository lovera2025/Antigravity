// La Tele 2 saluda con lo nombrado (28-nov-2026, encontrado al armar la noche
// simulada): la Tele 1 le mandaba solo las filas de la puerta y la Tele 2
// saludaba a su escuela con el nombre cargado. Ahora le manda también cómo lo
// nombran; la Tele 2 lo copia sin encolarlo, no pisa lo que tiene en su cola y,
// si pasa a principal, lo encola.
//
// Las dos teles desde el programa: la Tele 1 es `CentralDeLaPuerta` como tele
// (escucha de verdad, solo en esta PC) y la Tele 2 es `TeleSegunda`, cada una
// con su base en memoria.
import 'dart:io';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/core/utils/uuid_utils.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/eventos/repositories/contratos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/sillas_reparto_repository.dart';
import 'package:arguello_events/features/plano/repositories/planos_evento_repository.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/providers/recepcion_provider.dart';
import 'package:arguello_events/features/recepcion/repositories/como_lo_nombran_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/invitados_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/sillas_puerta_repository.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:arguello_events/features/tele/tele_segunda_provider.dart';
import 'package:arguello_events/models/como_lo_nombran.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/puerta_en_memoria.dart';

const _juan = 'c1000000-0000-4000-8000-000000000001';
const _ana = 'c1000000-0000-4000-8000-000000000002';

Future<void> _hasta(bool Function() listo, [String que = '']) async {
  final limite = DateTime.now().add(const Duration(seconds: 5));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) throw StateError('no pasó: $que');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

ComoLoNombran _nombre(String contrato, String alumno, String cargado, {int minuto = 0}) =>
    ComoLoNombran.para(
      eventoId: eventoMasivo,
      contratoAlumnoId: contrato,
      alumno: alumno,
      alumnoCargado: cargado,
      cambiadoPor: 'Juli',
      ahora: DateTime.utc(2026, 12, 4, 23, minuto),
    );

PuertaEnMemoria _puerta() => PuertaEnMemoria(
      SupabaseClient('http://localhost:1', 'anon-de-test'),
      alumnos: [
        alumnoDePrueba(_juan, 'CEIBO, JUAN', mesas: const [3]),
        alumnoDePrueba(_ana, 'ULMO, ANA', mesas: const [4]),
      ],
    );

List<Override> _de(PuertaEnMemoria p, List<Evento> eventos) => [
      eventosActivosProvider.overrideWith((ref) async => eventos),
      invitadosRepositoryProvider.overrideWithValue(p.invitados),
      contratosRepositoryProvider.overrideWithValue(p.contratos),
      sillasRepartoRepositoryProvider.overrideWithValue(p.sillas),
      sillasPuertaRepositoryProvider.overrideWithValue(p.sillasPuerta),
      comoLoNombranRepositoryProvider.overrideWithValue(p.comoLoNombran),
      barraDelJefeProvider.overrideWithValue(p.barra),
      planosEventoRepositoryProvider.overrideWithValue(p.planos),
      syncEngineProvider.overrideWithValue(p.motor),
      connectivityServiceProvider.overrideWithValue(p.conexion),
    ];

void main() {
  late PuertaEnMemoria tele1;
  late PuertaEnMemoria tele2;
  late ProviderContainer uno;
  late ProviderContainer dos;
  final eventos = [eventoDePrueba(eventoMasivo, 'masivo')];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ModoTeleGuardado.cargar();
    tele1 = _puerta();
    tele2 = _puerta();
    uno = ProviderContainer(overrides: [
      ..._de(tele1, eventos),
      escuchaCentralProvider.overrideWithValue(InternetAddress.loopbackIPv4),
      puertoCentralProvider.overrideWithValue(0),
      esperaParaVerLaOtraTele1Provider.overrideWithValue(Duration.zero),
      direccionesDeEstaPcProvider.overrideWithValue(() async => ['127.0.0.1']),
      codigoCentralProvider.overrideWithValue((id) async => '4821'),
      codigoLocutorProvider.overrideWithValue((_, _) async => '7391'),
      paginaDelCelularProvider.overrideWithValue(null),
      relojDeLaCentralProvider.overrideWithValue(() => DateTime(2026, 12, 4, 22)),
    ]);
    dos = ProviderContainer(overrides: _de(tele2, eventos));
    await dos.read(eventosActivosProvider.future);
    await uno.read(centralDeLaPuertaProvider.notifier).prender(eventoMasivo, comoTele: true);
  });

  tearDown(() async {
    dos.read(teleSegundaProvider.notifier).soltar();
    dos.dispose();
    await uno.read(centralDeLaPuertaProvider.notifier).apagar();
    uno.dispose();
  });

  Future<void> conectarLaTele2() async {
    final puerto = uno.read(centralDeLaPuertaProvider).puerto!;
    dos.read(teleSegundaProvider.notifier).conectar(eventoMasivo, direccionAMano: '127.0.0.1:$puerto');
    await _hasta(() => dos.read(teleSegundaProvider)?.estado.name == 'conectada', 'la Tele 2 conectada');
  }

  String? nombradoEnLaTele2(String nombre) {
    final puerta = dos.read(puertaDelEventoProvider(eventoMasivo)).value;
    if (puerta == null) return null;
    for (final p in puerta.personas) {
      if (p.nombre == nombre) return p.nombrado;
    }
    return null;
  }

  test('lo nombrado antes de que se conecte la Tele 2 le llega al conectarse, sin encolar, '
      'y su lista de la puerta saluda con el apodo', () async {
    await tele1.comoLoNombran.guardar(_nombre(_juan, 'JUANCHO CEIBO', 'CEIBO, JUAN'));
    final sub = dos.listen(puertaDelEventoProvider(eventoMasivo), (_, _) {});
    await conectarLaTele2();
    await _hasta(() => tele2.comoLoNombran.filas[_juan]?.alumno == 'JUANCHO CEIBO', 'el nombre en la Tele 2');
    expect(tele2.comoLoNombran.guardados, 0, reason: 'lo de la Tele 1 no se encola en la Tele 2');
    await _hasta(() => nombradoEnLaTele2('CEIBO, JUAN') == 'JUANCHO CEIBO', 'la puerta de la Tele 2');
    sub.close();
  });

  test('lo nombrado con la Tele 2 ya conectada le llega solo, y lo que cambia otra vez también',
      () async {
    await conectarLaTele2();
    await tele1.comoLoNombran.guardar(_nombre(_ana, 'ANITA', 'ULMO, ANA'));
    await _hasta(() => tele2.comoLoNombran.filas[_ana]?.alumno == 'ANITA', 'el primer nombre');
    await tele1.comoLoNombran.guardar(_nombre(_ana, 'LA ANI', 'ULMO, ANA', minuto: 5));
    await _hasta(() => tele2.comoLoNombran.filas[_ana]?.alumno == 'LA ANI', 'el nombre cambiado');
  });

  test('lo que la Tele 2 tiene en su cola no lo pisa lo que llega de la Tele 1', () async {
    final propio = _nombre(_juan, 'JUAN DE LA TELE 2', 'CEIBO, JUAN', minuto: 10);
    tele2.comoLoNombran.filas[_juan] = propio;
    tele2.comoLoNombran.enCola.add(UuidUtils.comoLoNombranId(_juan));
    await tele1.comoLoNombran.guardar(_nombre(_juan, 'JUANCHO', 'CEIBO, JUAN'));
    await tele1.comoLoNombran.guardar(_nombre(_ana, 'ANITA', 'ULMO, ANA'));
    await conectarLaTele2();
    await _hasta(() => tele2.comoLoNombran.filas[_ana]?.alumno == 'ANITA', 'el de Ana llega');
    expect(tele2.comoLoNombran.filas[_juan]?.alumno, 'JUAN DE LA TELE 2');
  });

  test('al pasar a principal, lo nombrado que copió se encola para subir', () async {
    await tele1.comoLoNombran.guardar(_nombre(_juan, 'JUANCHO', 'CEIBO, JUAN'));
    await conectarLaTele2();
    await _hasta(() => tele2.comoLoNombran.filas[_juan] != null, 'el nombre en la Tele 2');
    await _hasta(
      () => dos.read(teleSegundaProvider)!.nombresCopiadosDe[eventoMasivo]?.isNotEmpty ?? false,
      'anotado como copiado',
    );
    await dos.read(teleSegundaProvider.notifier).soltarParaSerPrincipal();
    expect(tele2.comoLoNombran.subidosDeOtraTele[eventoMasivo], {UuidUtils.comoLoNombranId(_juan)});
  });

  test('una fila de otra escuela o con un id que no es el fijo del alumno no se copia', () async {
    final repo = tele2.comoLoNombran;
    final buena = _nombre(_juan, 'JUANCHO', 'CEIBO, JUAN').toMap();
    final otraEscuela = {...buena, 'evento_id': eventoParticular};
    final idRaro = {...buena, 'id': 'f0000000-0000-4000-8000-000000000099'};
    expect(await repo.guardarDeOtraTele(eventoMasivo, [otraEscuela, idRaro]), isEmpty);
    expect(repo.filas, isEmpty);
    expect(await repo.guardarDeOtraTele(eventoMasivo, [buena]), {UuidUtils.comoLoNombranId(_juan)});
  });

  group('en la base de verdad de la Tele 2 (SQLite, el esquema entero)', () {
    late Database db;

    setUpAll(sqfliteFfiInit);

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 85, onCreate: LocalDatabase.onCreateParaTest),
      );
    });

    tearDown(() => db.close());

    Future<String?> alumno(String contrato) async {
      final f = await db.query('como_lo_nombran',
          where: 'id = ?', whereArgs: [UuidUtils.comoLoNombranId(contrato)]);
      return f.isEmpty ? null : f.first['alumno'] as String?;
    }

    Future<int> enLaCola() async =>
        (await db.query('_sync_queue', where: "tabla = 'como_lo_nombran'")).length;

    test('copia sin encolar y reemplaza lo copiado antes', () async {
      final escritas = await ComoLoNombranRepository.copiarDeOtraTele(
          db, eventoMasivo, [_nombre(_juan, 'JUANCHO', 'CEIBO, JUAN').toMap()]);
      expect(escritas, {UuidUtils.comoLoNombranId(_juan)});
      expect(await alumno(_juan), 'JUANCHO');
      expect(await enLaCola(), 0);
      await ComoLoNombranRepository.copiarDeOtraTele(
          db, eventoMasivo, [_nombre(_juan, 'EL JUANCHO', 'CEIBO, JUAN', minuto: 3).toMap()]);
      expect(await alumno(_juan), 'EL JUANCHO');
    });

    test('no pisa lo que esta tele tiene en su cola, ni copia otra escuela', () async {
      final propio = _nombre(_juan, 'JUAN DE LA TELE 2', 'CEIBO, JUAN', minuto: 9);
      await db.insert('como_lo_nombran', propio.toMap());
      await db.insert('_sync_queue', {
        'tabla': 'como_lo_nombran',
        'operacion': 'insert',
        'registro_id': propio.id,
        'payload': '{}',
        'created_at': DateTime.utc(2026, 12, 4, 23, 9).toIso8601String(),
      });
      final escritas = await ComoLoNombranRepository.copiarDeOtraTele(db, eventoMasivo, [
        _nombre(_juan, 'JUANCHO', 'CEIBO, JUAN').toMap(),
        {..._nombre(_ana, 'ANITA', 'ULMO, ANA').toMap(), 'evento_id': eventoParticular},
      ]);
      expect(escritas, isEmpty);
      expect(await alumno(_juan), 'JUAN DE LA TELE 2');
      expect(await alumno(_ana), isNull);
    });

    test('al pasar a principal, lo copiado se encola una vez por fila', () async {
      await ComoLoNombranRepository.copiarDeOtraTele(
          db, eventoMasivo, [_nombre(_juan, 'JUANCHO', 'CEIBO, JUAN').toMap()]);
      await ComoLoNombranRepository.encolarLoDeOtraTele(
          db, eventoMasivo, {UuidUtils.comoLoNombranId(_juan), UuidUtils.comoLoNombranId(_ana)});
      final cola = await db.query('_sync_queue', where: "tabla = 'como_lo_nombran'");
      expect(cola.map((f) => f['registro_id']), [UuidUtils.comoLoNombranId(_juan)]);
    });
  });
}
