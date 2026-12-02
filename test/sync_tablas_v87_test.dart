// `entradas_correcciones` (v87, 1-dic-2026): las correcciones de los números de
// una venta de entradas. La venta no se toca; la corrección cruza entre equipos
// y baja para la tablet que vende sin internet; solo se agregan filas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';

void main() {
  sqfliteFfiInit();

  String leer(String ruta) => File(ruta).readAsStringSync().replaceAll('\r\n', '\n');

  final motor = leer('lib/core/services/sync_engine.dart');
  final cola = leer('lib/core/database/sync_queue.dart');
  final sql = leer('supabase/migrations/20261201120000_entradas_correcciones.sql');
  final repositorio = leer('lib/features/entradas/datos/entradas_local.dart');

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

  final venta = VentaEntradas.nueva(
    cajaEntradasId: 'a0000000-0000-4000-8000-000000000001',
    eventoId: 'e0000000-0000-4000-8000-000000000001',
    numero: 1,
    contratoAlumnoId: 'c0000000-0000-4000-8000-000000000001',
    compradorNombre: 'CEIBO, MARCOS',
    renglones: [
      RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 9)
          .conNumeros('13-21'),
    ],
    medio: MedioBarra.efectivo,
    efectivo: 90000,
    numeros: '13-21',
    ahora: DateTime.utc(2026, 11, 30, 22, 40),
  );
  final fila = CorreccionEntradas.de(
    venta,
    renglones: const [
      NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-122'),
    ],
    motivo: 'El papel salió del talonario de bonificados',
    hechoPor: 'Jefe',
    deviceId: 'pc-1',
    ahora: DateTime.utc(2026, 12, 2, 12),
  );

  group('entradas_correcciones en la base y en las listas del motor', () {
    test('la v87 la crea, y sube y baja todas sus columnas', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV87(db);
      // Correrla dos veces no rompe nada.
      await LocalDatabase.crearTablasV87(db);
      final enLaBase = {
        for (final c in await db.rawQuery('PRAGMA table_info(entradas_correcciones)'))
          c['name'] as String,
      };
      await db.insert('entradas_correcciones', fila.toMap());
      final leida =
          CorreccionEntradas.fromMap((await db.query('entradas_correcciones')).single);
      await db.close();
      expect(leida.toMap(), fila.toMap());
      expect(columnasDelMotor('entradas_correcciones'), enLaBase, reason: 'motor y base');
      expect(columnasDelMotor('entradas_correcciones'), fila.toMap().keys.toSet(),
          reason: 'motor y modelo');
    });

    test('la v87 corre sobre una base de la v86, y lo de la v86 sigue igual', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.crearTablasV86(db);
      final antes = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await LocalDatabase.onUpgradeParaTest(db, 86, 87);
      final despues = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(despues.difference(antes), {'entradas_correcciones'});
    });

    test('pidiendo la 86, la tabla de la v87 no aparece', () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.onUpgradeParaTest(db, 85, 86);
      final tablas = {
        for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          t['name'],
      };
      await db.close();
      expect(tablas, isNot(contains('entradas_correcciones')));
    });

    test('baja con lo del cobro (la red de 5 minutos) y en la bajada general', () {
      expect(declaracion('_incrementalColumns', '}'),
          contains("'entradas_correcciones': 'updated_at'"));
      expect(declaracion('_tablasDelCobro', ']'), contains("'entradas_correcciones'"));
      expect(motor, contains("_pullTable(db, 'entradas_correcciones', 'updated_at')"));
    });

    test('baja para la tablet que vende sin internet', () {
      expect(SyncEngine.tablasDeLaPuerta, contains('entradas_correcciones'));
    });

    test('cuelga de la venta: sube después, como la anulación', () {
      expect(motor, contains("if (table == 'entradas_correcciones') return 5;"));
    });

    test('solo se agregan filas: nada la borra ni la cambia', () {
      expect(cola, isNot(contains("'entradas_correcciones'")));
      expect(declaracion('_tablasAReconciliar', ']'),
          isNot(contains("'entradas_correcciones'")));
      expect(declaracion('_hijasEnCascada', '}'), isNot(contains("'entradas_correcciones'")));
      expect(SyncEngine.tablasSinRevisarBorrados.keys, contains('entradas_correcciones'));
      // El repositorio de la venta nunca borra ni actualiza (lo exige también
      // `venta_entradas_no_toca_test`).
      expect(repositorio, isNot(contains('.delete(')));
      expect(repositorio, isNot(contains('.update(')));
    });
  });

  group('quién la lee', () {
    test('VENDER, VENTAS y el historial releen cuando baja una corrección', () {
      for (final ruta in [
        'lib/features/entradas/widgets/vender_entradas_screen.dart',
        'lib/features/entradas/widgets/ventas_de_entradas_screen.dart',
        'lib/features/entradas/widgets/historial_de_las_familias_screen.dart',
      ]) {
        expect(leer(ruta), contains("'entradas_correcciones'"), reason: ruta);
      }
    });

    test('la cuenta de "Todo subido" la mira', () {
      expect(repositorio, contains('tablaCorrecciones,\n        ],'));
    });
  });

  group('el SQL de la nube', () {
    test('tiene cada columna que manda la app', () {
      final crear = RegExp(
              r'create table if not exists public\.entradas_correcciones \(([\s\S]*?)\n\);')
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
      expect(codigo, contains("array['entradas_correcciones']"));
      expect(codigo, contains('enable row level security'));
      expect(codigo, contains('set_updated_at_ins_'));
      expect(codigo, contains('set_updated_at_upd_'));
      expect(codigo, isNot(contains('supabase_realtime')));
      expect(codigo, isNot(contains('entradas_ventas')), reason: 'la venta no se toca');
      expect(codigo, isNot(contains('contratos_alumnos')));
      expect(codigo, isNot(contains('insert into')));
      expect(codigo, isNot(contains('update public.')));
      expect(codigo, isNot(contains('delete from')));
      expect(codigo, isNot(contains('alter table public.entradas_ventas')));
    });
  });
}
