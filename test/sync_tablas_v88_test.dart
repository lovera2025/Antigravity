// `entregas_por_excepcion` (v88, 2-dic-2026): la entrega por excepción, con el
// PIN del jefe. Va con su renglón de la entrega, cruza entre equipos, baja para
// la tablet que entrega sin internet y solo se agregan filas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/models/entrega_entradas.dart';
import 'package:arguello_events/models/excepcion_de_entrega.dart';

void main() {
  sqfliteFfiInit();

  String leer(String ruta) => File(ruta).readAsStringSync().replaceAll('\r\n', '\n');

  final motor = leer('lib/core/services/sync_engine.dart');
  final cola = leer('lib/core/database/sync_queue.dart');
  final sql = leer('supabase/migrations/20261202120000_entregas_por_excepcion.sql');
  final repositorio =
      leer('lib/features/eventos/repositories/entregas_por_excepcion_repository.dart');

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
    return {for (final c in RegExp("'([a-z_0-9]+)'").allMatches(m!.group(1)!)) c.group(1)!};
  }

  final fila = ExcepcionDeEntrega.autorizada(
    contratoAlumnoId: 'c0000000-0000-4000-8000-000000000001',
    eventoId: 'e0000000-0000-4000-8000-000000000001',
    entregaId: 'b0000000-0000-4000-8000-000000000001',
    parte: ParteEntrega.pulseras,
    deuda: 33333.33,
    autorizo: ExcepcionDeEntrega.kConElPin,
    observacion: 'paga el lunes',
    hechoPor: 'Carla',
    deviceId: 'tablet-1',
    ahora: DateTime.utc(2026, 12, 2, 21, 40),
  );

  group('entregas_por_excepcion en la base y en las listas del motor', () {
    test('la v88 la crea, y sube y baja todas sus columnas', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV88(db);
      // Correrla dos veces no rompe nada.
      await LocalDatabase.crearTablasV88(db);
      final enLaBase = {
        for (final c in await db.rawQuery('PRAGMA table_info(entregas_por_excepcion)'))
          c['name'] as String,
      };
      await db.insert('entregas_por_excepcion', fila.toMap());
      final leida =
          ExcepcionDeEntrega.fromMap((await db.query('entregas_por_excepcion')).single);
      await db.close();
      expect(leida.toMap(), fila.toMap());
      expect(columnasDelMotor('entregas_por_excepcion'), enLaBase, reason: 'motor y base');
      expect(columnasDelMotor('entregas_por_excepcion'), fila.toMap().keys.toSet(),
          reason: 'motor y modelo');
    });

    test('la v88 corre sobre una base de la v87, y lo de la v87 sigue igual', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV87(db);
      final antes = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await LocalDatabase.onUpgradeParaTest(db, 87, 88);
      final despues = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(despues.difference(antes), {'entregas_por_excepcion'});
    });

    test('pidiendo la 87, la tabla de la v88 no aparece', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.onUpgradeParaTest(db, 86, 87);
      final tablas = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(tablas, isNot(contains('entregas_por_excepcion')));
    });

    test('baja con lo del cobro (la red de 5 minutos) y en la bajada general', () {
      expect(declaracion('_incrementalColumns', '}'),
          contains("'entregas_por_excepcion': 'updated_at'"));
      expect(declaracion('_tablasDelCobro', ']'), contains("'entregas_por_excepcion'"));
      expect(motor, contains("_pullTable(db, 'entregas_por_excepcion', 'updated_at')"));
    });

    test('baja para la tablet que entrega sin internet', () {
      expect(SyncEngine.tablasDeLaPuerta, contains('entregas_por_excepcion'));
    });

    test('nombra su renglón de la entrega: sube después de él', () {
      expect(motor, contains("if (table == 'entradas_entregas') return 4;"));
      expect(motor, contains("if (table == 'entregas_por_excepcion') return 5;"));
    });

    test('solo se agregan filas: nada la borra ni la cambia', () {
      expect(cola, isNot(contains("'entregas_por_excepcion'")));
      expect(declaracion('_tablasAReconciliar', ']'),
          isNot(contains("'entregas_por_excepcion'")));
      expect(declaracion('_hijasEnCascada', '}'), isNot(contains("'entregas_por_excepcion'")));
      expect(SyncEngine.tablasSinRevisarBorrados.keys, contains('entregas_por_excepcion'));
      expect(repositorio, isNot(contains('.delete(')));
      expect(repositorio, isNot(contains('.update(')));
    });

    test('"Todo subido" de VENDER la cuenta, con la entrega de esa familia', () {
      expect(leer('lib/features/eventos/repositories/entradas_entregas_repository.dart'),
          contains("WHERE q.tabla = 'entregas_por_excepcion'"));
    });

    test('VENDER y la grilla releen cuando baja una fila', () {
      expect(leer('lib/features/entradas/widgets/vender_entradas_screen.dart'),
          contains("'entregas_por_excepcion',"));
      expect(leer('lib/features/eventos/detalle_evento_masivo_screen.dart'),
          contains("tablas.contains('entregas_por_excepcion')"));
    });
  });

  group('el SQL de la nube', () {
    test('tiene cada columna que manda la app', () {
      final crear = RegExp(
              r'create table if not exists public\.entregas_por_excepcion \(([\s\S]*?)\n\);')
          .firstMatch(sql);
      expect(crear, isNotNull);
      final columnas = {
        for (final l in crear!.group(1)!.split('\n'))
          if (l.trim().isNotEmpty && !l.trim().startsWith('--')) l.trim().split(' ').first,
      };
      expect(columnas, fila.toMap().keys.toSet());
    });

    test('sin CHECK, sin clave foránea y sin índice único; con su policy y sus dos '
        'disparadores; fuera de Realtime; no toca ninguna otra tabla', () {
      final codigo = [
        for (final l in sql.split('\n'))
          if (!l.trimLeft().startsWith('--')) l,
      ].join('\n').toLowerCase();
      expect(codigo, isNot(matches(RegExp(r'(?<!with )\bcheck\s*\('))));
      expect(codigo, isNot(contains('references')));
      expect(codigo, isNot(contains('unique')));
      expect(codigo, contains("array['entregas_por_excepcion']"));
      expect(codigo, contains('enable row level security'));
      expect(codigo, contains('set_updated_at_ins_'));
      expect(codigo, contains('set_updated_at_upd_'));
      expect(codigo, isNot(contains('supabase_realtime')));
      expect(codigo, isNot(contains('entradas_entregas')), reason: 'la entrega no se toca');
      expect(codigo, isNot(contains('contratos_alumnos')));
      expect(codigo, isNot(contains('insert into')));
      expect(codigo, isNot(contains('update public.')));
      expect(codigo, isNot(contains('delete from')));
    });
  });
}
