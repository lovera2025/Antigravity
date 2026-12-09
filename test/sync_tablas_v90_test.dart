import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/subir_sin_pisar.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/datos/proveedores_barra.dart';
import 'package:arguello_events/features/barra/datos/stock_del_dia.dart';

/// Las cuatro tablas de la v90 (el stock dividido entre las fiestas del día y los
/// proveedores) en el motor de sincronización y en el SQL de la nube. Mismo modelo que
/// `sync_tablas_v84_test.dart`. **Los proveedores y lo pagado no los baja una tablet.**
void main() {
  sqfliteFfiInit();

  String leer(String ruta) => File(ruta).readAsStringSync().replaceAll('\r\n', '\n');

  final motor = leer('lib/core/services/sync_engine.dart');
  final cola = leer('lib/core/database/sync_queue.dart');
  final sql = leer('supabase/migrations/20261209120000_barra_stock_del_dia_y_proveedores.sql');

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

  Set<String> columnasDelSql(String tabla) {
    final crear = RegExp('create table if not exists public\\.$tabla \\(([\\s\\S]*?)\\n\\);').firstMatch(sql);
    expect(crear, isNotNull, reason: '$tabla no está en el SQL');
    return {
      for (final l in crear!.group(1)!.split('\n'))
        if (l.trim().isNotEmpty) l.trim().split(' ').first,
    };
  }

  Future<Set<String>> columnasDeLaBase(String tabla) async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await LocalDatabase.crearTablasV90(db);
    final cols = {for (final c in await db.rawQuery('PRAGMA table_info($tabla)')) c['name'] as String};
    await db.close();
    return cols;
  }

  final ahora = DateTime.utc(2026, 12, 9, 12);
  final proveedor = ProveedorBarra.nuevo(nombre: 'DISTRIBUIDORA DE PRUEBA', marcas: ['coca', 'sprite'], ahora: ahora);
  final delDia = StockDelDia.para(
    dia: '2026-12-12',
    productoId: 'f0000000-0000-4000-8000-000000000001',
    dividido: true,
    total: 480,
    ahora: ahora,
  );
  final deProducto = ProveedorDeProducto.para(
    productoId: 'f0000000-0000-4000-8000-000000000001',
    proveedorId: proveedor.id,
    ahora: ahora,
  );
  final pago = PagoAProveedor.pago(
    numero: 1,
    proveedor: proveedor,
    medio: 'Efectivo',
    renglones: const [
      RenglonDelPago(
        eventoId: 'e0000000-0000-4000-8000-000000000001',
        fiesta: 'ROTONDA',
        productoId: 'f0000000-0000-4000-8000-000000000001',
        producto: 'COCA-COLA 600',
        cantidad: 10,
        precioLista: 2100,
        centavos: 2100000,
      ),
    ],
    egresoId: 'a0000000-0000-4000-8000-000000000001',
    ahora: ahora,
  );

  for (final (tabla, modelo, delCobro) in [
    ('barra_stock_del_dia', delDia.toMap(), true),
    ('barra_proveedores', proveedor.toMap(), false),
    ('barra_proveedor_de_producto', deProducto.toMap(), false),
    ('barra_pagos_proveedor', pago.toMap(), true),
  ]) {
    group('$tabla en las listas del motor', () {
      test('sube y baja todas sus columnas: las del modelo, las de la base y las del SQL', () async {
        expect(columnasDelMotor(tabla), await columnasDeLaBase(tabla), reason: 'motor y base');
        expect(columnasDelMotor(tabla), modelo.keys.toSet(), reason: 'motor y modelo');
        expect(columnasDelSql(tabla), modelo.keys.toSet(), reason: 'SQL y modelo');
      });

      test('baja con su grupo y en la bajada general', () {
        expect(declaracion('_incrementalColumns', '}'), contains("'$tabla': 'updated_at'"));
        expect(declaracion('_tablasDelCobro', ']').contains("'$tabla'"), delCobro);
        expect(declaracion('_tablasDeCarga', ']').contains("'$tabla'"), !delCobro);
        expect(motor, contains("_pullTable(db, '$tabla', 'updated_at')"));
      });

      test('tiene su lugar en el orden de subida', () {
        expect(motor, contains("table == '$tabla'"));
      });

      test('no se descarta de la cola ni está en ninguna lista que borre filas locales', () {
        expect(cola, isNot(contains("'$tabla'")));
        expect(declaracion('_tablasAReconciliar', ']'), isNot(contains("'$tabla'")));
        expect(declaracion('_hijasEnCascada', '}'), isNot(contains("'$tabla'")));
        expect(SyncEngine.tablasSinRevisarBorrados.keys, contains(tabla));
      });
    });
  }

  test('lo que se edita en el lugar sube sin pisar; lo pagado solo agrega', () {
    expect(tablasSinPisar, containsAll(['barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto']));
    expect(tablasSinPisar, isNot(contains('barra_pagos_proveedor')));
  });

  group('los proveedores son solo del jefe', () {
    tearDown(() => SyncEngine.enAndroidParaLaPrueba = null);

    test('una tablet no los baja; el stock del día sí (lo necesita para el "Quedan")', () {
      expect(SyncEngine.tablasSoloDelJefe,
          {'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor'});
      expect(SyncEngine.tablasDeLaBarra, contains('barra_stock_del_dia'));
      for (final t in SyncEngine.tablasSoloDelJefe) {
        expect(SyncEngine.tablasDeLaBarra, isNot(contains(t)));
      }
      final i = motor.indexOf('Future<bool> _pullTable(');
      final cuerpo = motor.substring(i, motor.indexOf("final String claveMeta = 'last_pull_\$table';", i));
      expect(cuerpo, contains('if (tablasSoloDelJefe.contains(table) && !bajaLoDelJefe) return true;'));
    });
  });

  group('el SQL de la nube', () {
    final codigo = [
      for (final l in sql.split('\n'))
        if (!l.trimLeft().startsWith('--')) l,
    ].join('\n').toLowerCase();

    test('sin CHECK, sin clave foránea y sin índice único', () {
      expect(codigo, isNot(matches(RegExp(r'(?<!with )\bcheck\s*\('))));
      expect(codigo, isNot(contains('references')));
      expect(codigo, isNot(contains('unique')));
    });

    test('solo crea: no toca ninguna tabla que ya exista', () {
      expect(codigo, isNot(matches(RegExp(r'\b(drop table|delete from|update public\.|insert into)\b'))));
      expect(RegExp(r'alter table public\.(?!%i)').hasMatch(codigo), isFalse);
      expect(RegExp(r'create table (?!if not exists)').hasMatch(codigo), isFalse);
      expect(RegExp(r'create index (?!if not exists)').hasMatch(codigo), isFalse);
    });

    test('con la policy de los usuarios logueados y los dos disparadores', () {
      expect(sql, contains(
          "array['barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor']"));
      expect(sql, contains("t || '_all_authenticated'"));
      expect(sql, contains('set_updated_at_ins_'));
      expect(sql, contains('set_updated_at_upd_'));
      expect(sql, contains('update_updated_at_column()'));
    });

    test('no entra a Realtime', () {
      expect(codigo, isNot(contains('supabase_realtime')));
    });
  });

  test('los modelos se leen como se escriben', () {
    expect(StockDelDia.fromMap(delDia.toMap()).toMap(), delDia.toMap());
    expect(ProveedorBarra.fromMap(proveedor.toMap()).toMap(), proveedor.toMap());
    expect(ProveedorDeProducto.fromMap(deProducto.toMap()).toMap(), deProducto.toMap());
    expect(PagoAProveedor.fromMap(pago.toMap()).toMap(), pago.toMap());
    expect(marcasDe('Coca, Sprite;  fanta\ncoca'), ['coca', 'sprite', 'fanta']);
  });
}
