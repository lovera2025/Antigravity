// `devoluciones` (v89, 3-dic-2026, 6.9.13): lo devuelto al sacar una mesa
// adicional o sillas extra pagadas. Va con sus renglones en negativo de los
// pagos, cruza entre PCs con lo del cobro y solo se agregan filas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/models/devolucion.dart';

void main() {
  sqfliteFfiInit();

  String leer(String ruta) => File(ruta).readAsStringSync().replaceAll('\r\n', '\n');

  final motor = leer('lib/core/services/sync_engine.dart');
  final cola = leer('lib/core/database/sync_queue.dart');
  final sql = leer('supabase/migrations/20261203120000_devoluciones.sql');
  final repositorio =
      leer('lib/features/eventos/repositories/devoluciones_repository.dart');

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

  final fila = Devolucion(
    id: 'd0000000-0000-4000-8000-000000000001',
    acto: 'a0000000-0000-4000-8000-000000000001',
    eventoId: 'e0000000-0000-4000-8000-000000000001',
    contratoAlumnoId: 'c0000000-0000-4000-8000-000000000001',
    que: Devolucion.queMesa,
    mesa: 12,
    cantidad: 1,
    monto: 35000,
    montoGross: 35000,
    medioPago: 'Efectivo',
    sesionCajaId: 'caja-del-10-10',
    pagoId: 'b0000000-0000-4000-8000-000000000001',
    renglonId: 'f0000000-0000-4000-8000-000000000001',
    fechaCobro: '2026-10-10T15:00:00.000Z',
    motivo: 'La familia viene con menos gente',
    hechoPor: 'Jefe',
    deviceId: 'pc-casa',
    createdAt: DateTime.utc(2026, 12, 3, 21, 40),
    updatedAt: DateTime.utc(2026, 12, 3, 21, 40),
  );

  group('devoluciones en la base y en las listas del motor', () {
    test('la v89 la crea, y sube y baja todas sus columnas', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV89(db);
      // Correrla dos veces no rompe nada.
      await LocalDatabase.crearTablasV89(db);
      final enLaBase = {
        for (final c in await db.rawQuery('PRAGMA table_info(devoluciones)'))
          c['name'] as String,
      };
      await db.insert('devoluciones', fila.toMap());
      final leida = Devolucion.fromMap((await db.query('devoluciones')).single);
      await db.close();
      expect(leida.toMap(), fila.toMap());
      expect(columnasDelMotor('devoluciones'), enLaBase, reason: 'motor y base');
      expect(columnasDelMotor('devoluciones'), fila.toMap().keys.toSet(),
          reason: 'motor y modelo');
    });

    test('la v89 corre sobre una base de la v88, y lo de la v88 sigue igual', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV88(db);
      final antes = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await LocalDatabase.onUpgradeParaTest(db, 88, 89);
      final despues = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(despues.difference(antes), {'devoluciones'});
    });

    test('pidiendo la 88, la tabla de la v89 no aparece', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.onUpgradeParaTest(db, 87, 88);
      final tablas = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(tablas, isNot(contains('devoluciones')));
    });

    test('baja con lo del cobro (la red de 5 minutos) y en la bajada general', () {
      expect(declaracion('_incrementalColumns', '}'),
          contains("'devoluciones': 'updated_at'"));
      expect(declaracion('_tablasDelCobro', ']'), contains("'devoluciones'"));
      expect(motor, contains("_pullTable(db, 'devoluciones', 'updated_at')"));
    });

    test('nombra su renglón en negativo de los pagos: sube después de él', () {
      expect(motor, contains("table == 'pagos_contrato_alumno' ||"));
      expect(motor, contains("if (table == 'devoluciones') return 5;"));
    });

    test('solo se agregan filas: nada la borra ni la cambia', () {
      expect(cola, isNot(contains("'devoluciones'")));
      expect(declaracion('_tablasAReconciliar', ']'), isNot(contains("'devoluciones'")));
      expect(declaracion('_hijasEnCascada', '}'), isNot(contains("'devoluciones'")));
      expect(SyncEngine.tablasSinRevisarBorrados.keys, contains('devoluciones'));
      expect(repositorio, isNot(contains('.delete(')));
      expect(repositorio, isNot(contains('.update(')));
    });
  });

  group('el SQL de la nube', () {
    test('tiene cada columna que manda la app', () {
      final crear = RegExp(
              r'create table if not exists public\.devoluciones \(([\s\S]*?)\n\);')
          .firstMatch(sql);
      expect(crear, isNotNull);
      final columnas = {
        for (final l in crear!.group(1)!.split('\n'))
          if (l.trim().isNotEmpty && !l.trim().startsWith('--')) l.trim().split(' ').first,
      };
      expect(columnas, fila.toMap().keys.toSet());
    });

    test('la caja va como texto, igual que en los pagos', () {
      expect(sql, contains('  sesion_caja_id text,'));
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
      expect(codigo, contains("array['devoluciones']"));
      expect(codigo, contains('enable row level security'));
      expect(codigo, contains('set_updated_at_ins_'));
      expect(codigo, contains('set_updated_at_upd_'));
      expect(codigo, isNot(contains('supabase_realtime')));
      expect(codigo, isNot(contains('pagos_contrato_alumno')),
          reason: 'la tabla de los pagos no se toca');
      expect(codigo, isNot(contains('contratos_alumnos')));
      expect(codigo, isNot(contains('insert into')));
      expect(codigo, isNot(contains('update public.')));
      expect(codigo, isNot(contains('delete from')));
    });
  });
}
