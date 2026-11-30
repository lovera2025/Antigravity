// `lugares_vistos` (v86, 30-nov-2026): lo que una familia quedó teniendo cada vez
// que se le bajó una mesa adicional o una silla extra. Lo vuelto a poner después
// del sorteo va sin descuento. La tabla cruza entre equipos y baja para la
// tablet que vende sin internet; solo se agregan filas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/models/lugar_visto.dart';

void main() {
  sqfliteFfiInit();

  String leer(String ruta) => File(ruta).readAsStringSync().replaceAll('\r\n', '\n');

  final motor = leer('lib/core/services/sync_engine.dart');
  final cola = leer('lib/core/database/sync_queue.dart');
  final sql = leer('supabase/migrations/20261130120000_lugares_vistos.sql');
  final repositorio = leer('lib/features/eventos/repositories/lugares_vistos_repository.dart');

  String declaracion(String nombre, String cierre) {
    final i = motor.indexOf(RegExp('static const [^;]*\\b$nombre = '));
    expect(i, greaterThanOrEqualTo(0), reason: 'no encontré $nombre');
    final f = motor.indexOf('\n  $cierre;', i);
    expect(f, greaterThan(i), reason: 'no encontré el final de $nombre');
    return motor.substring(i, f);
  }

  Set<String> columnasDelMotor(String tabla) {
    final m = RegExp("'$tabla': \\[(.*?)\\]", dotAll: true).firstMatch(motor);
    expect(m, isNotNull, reason: '$tabla no está en las columnas del motor');
    return {for (final c in RegExp("'([a-z_]+)'").allMatches(m!.group(1)!)) c.group(1)!};
  }

  final fila = LugarVisto.nuevo(
    eventoId: 'e0000000-0000-4000-8000-000000000001',
    contratoAlumnoId: 'c0000000-0000-4000-8000-000000000001',
    mesas: 2,
    sillas: 3,
    ahora: DateTime.utc(2026, 11, 28, 13, 47),
  );

  group('lugares_vistos en la base y en las listas del motor', () {
    test('la v86 la crea, y sube y baja todas sus columnas', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV86(db);
      // Correrla dos veces no rompe nada.
      await LocalDatabase.crearTablasV86(db);
      final enLaBase = {
        for (final c in await db.rawQuery('PRAGMA table_info(lugares_vistos)')) c['name'] as String,
      };
      await db.insert('lugares_vistos', fila.toMap());
      final leida = LugarVisto.fromMap((await db.query('lugares_vistos')).single);
      await db.close();
      expect(leida.toMap(), fila.toMap());
      expect(columnasDelMotor('lugares_vistos'), enLaBase, reason: 'motor y base');
      expect(columnasDelMotor('lugares_vistos'), fila.toMap().keys.toSet(), reason: 'motor y modelo');
    });

    test('la v86 corre sobre una base de la v85, y una de la v85 sigue igual', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV85(db);
      final antes = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'")) t['name'],
      };
      await LocalDatabase.onUpgradeParaTest(db, 85, 86);
      final despues = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'")) t['name'],
      };
      await db.close();
      expect(despues.difference(antes), {'lugares_vistos'});
    });

    test('baja con lo del cobro (la red de 5 minutos) y en la bajada general', () {
      expect(declaracion('_incrementalColumns', '}'), contains("'lugares_vistos': 'updated_at'"));
      expect(declaracion('_tablasDelCobro', ']'), contains("'lugares_vistos'"));
      expect(motor, contains("_pullTable(db, 'lugares_vistos', 'updated_at')"));
    });

    test('baja para la tablet que vende sin internet', () {
      expect(SyncEngine.tablasDeLaPuerta, contains('lugares_vistos'));
    });

    test('es hija del alumno: sube después del contrato', () {
      expect(motor, contains("if (table == 'lugares_vistos') return 4;"));
    });

    test('solo se agregan filas: nada la borra', () {
      expect(cola, isNot(contains("'lugares_vistos'")));
      expect(declaracion('_tablasAReconciliar', ']'), isNot(contains("'lugares_vistos'")));
      expect(declaracion('_hijasEnCascada', '}'), isNot(contains("'lugares_vistos'")));
      expect(SyncEngine.tablasSinRevisarBorrados.keys, contains('lugares_vistos'));
      expect(repositorio, isNot(contains('.delete(')));
      expect(repositorio, isNot(contains('.update(')));
    });
  });

  group('quién la lee', () {
    test('VENDER relee cuando baja, y la planilla del sorteo la usa', () {
      final vender = leer('lib/features/entradas/widgets/vender_entradas_screen.dart');
      final miro = vender.substring(
        vender.indexOf('static const _tablasQueMiro = {'),
        vender.indexOf('};', vender.indexOf('static const _tablasQueMiro = {')),
      );
      expect(miro, contains("'lugares_vistos'"));
      final fiesta = leer('lib/features/eventos/detalle_evento_masivo_screen.dart');
      expect(fiesta, contains('LugaresAlSorteo.vigente(registros, vistos: await _lugaresVistos())'));
      expect(fiesta, isNot(contains('LugaresAlSorteo.vigente(registros)')));
    });
  });

  group('el SQL de la nube', () {
    test('tiene cada columna que manda la app', () {
      final crear =
          RegExp(r'create table if not exists public\.lugares_vistos \(([\s\S]*?)\n\);').firstMatch(sql);
      expect(crear, isNotNull);
      final columnas = {
        for (final l in crear!.group(1)!.split('\n'))
          if (l.trim().isNotEmpty && !l.trim().startsWith('--')) l.trim().split(' ').first,
      };
      expect(columnas, fila.toMap().keys.toSet());
    });

    test('sin CHECK, sin clave foránea y sin índice único; con su policy y sus dos disparadores; fuera de Realtime',
        () {
      final codigo = [
        for (final l in sql.split('\n'))
          if (!l.trimLeft().startsWith('--')) l,
      ].join('\n').toLowerCase();
      expect(codigo, isNot(matches(RegExp(r'(?<!with )\bcheck\s*\('))));
      expect(codigo, isNot(contains('references')));
      expect(codigo, isNot(contains('unique')));
      expect(codigo, contains("array['lugares_vistos']"));
      expect(codigo, contains('enable row level security'));
      expect(codigo, contains('set_updated_at_ins_'));
      expect(codigo, contains('set_updated_at_upd_'));
      expect(codigo, isNot(contains('supabase_realtime')));
      expect(codigo, isNot(contains('contratos_alumnos')), reason: 'no toca la ficha de la oficina');
      expect(codigo, isNot(contains('sorteos_mesas')), reason: 'no toca el registro del sorteo');
      // Lo único que escribe, además de crear la tabla, son filas nuevas en ella.
      expect(RegExp(r'\binsert into public\.(\w+)').allMatches(codigo).map((m) => m.group(1)).toSet(),
          {'lugares_vistos'});
      expect(codigo, isNot(contains('update public.')));
      expect(codigo, isNot(contains('delete from')));
      expect(codigo, contains('on conflict (id) do nothing'), reason: 'correrlo dos veces no duplica');
    });
  });
}
