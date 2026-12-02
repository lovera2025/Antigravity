// Prueba la migración a la v88 (la v87: `entradas_correcciones`, las correcciones de los números de una
// venta; la v88: `entregas_por_excepcion`, la entrega con el PIN del jefe; solo tablas e índices nuevos)
// sobre una COPIA de la base real y compara, tabla por tabla, que no cambió ni un dato de lo que ya
// existía. Mismo modelo que `verificar_migracion_v86_test.dart`.
//
// Las PCs están en la v86 (la 6.9.8 en adelante): la copia salta de 86 a 88 (con --dart-define=desde=85,
// de 85 a 88), como va a pasar al instalar la versión del 2-dic-2026.
//
// Además comprueba:
//   • que la base real quedó idéntica (tamaño, fecha y SHA-256): correrlo con la app cerrada;
//   • que no cambió el esquema de nada de lo que ya existía y que las tablas nuevas nacen vacías;
//   • que se puede volver a la versión de antes y de nuevo a la 88;
//   • que de a un paso da lo mismo que de una.
//
//   flutter test tool/verificar_migracion_v88_test.dart --dart-define=base=<copia>
//
// Se corre sobre una copia sacada antes con `python -I tool/copiar_base_solo_lectura.py` (con el
// programa cerrado): así esta prueba ni abre la base de la PC.

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/core/database/local_database.dart';

String _baseReal() {
  const elegida = String.fromEnvironment('base');
  if (elegida.isNotEmpty) return elegida;
  final perfil = Platform.environment['USERPROFILE'] ?? '';
  return '$perfil\\Documents\\Junior Eventos\\data.db';
}

/// De qué versión salta la base: 86 (las PCs con la 6.9.8 en adelante) u 85.
const _desde = int.fromEnvironment('desde', defaultValue: 86);

/// La versión nueva.
const _hasta = 88;

const _porVersion = {
  81: {'entradas_entregas'},
  82: {'entradas_para_rendir'},
  83: {'barra_stock_barras', 'barra_stock_movimientos'},
  84: {'barra_costos', 'barra_recetas', 'barra_caja_movimientos'},
  85: {'como_lo_nombran'},
  86: {'lugares_vistos'},
  87: {'entradas_correcciones'},
  88: {'entregas_por_excepcion'},
};

Set<String> _nuevasDesde(int desde) => {
      for (final e in _porVersion.entries)
        if (e.key > desde) ...e.value,
    };

class _Foto {
  final Map<String, int> filas;
  final Map<String, String> huellas;
  final List<String> esquema;
  _Foto(this.filas, this.huellas, this.esquema);
}

Future<_Foto> _foto(Database db, Set<String> nuevas) async {
  final objetos = await db.rawQuery(
    "SELECT type, name, tbl_name, sql FROM sqlite_master "
    "WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name",
  );
  final filas = <String, int>{};
  final huellas = <String, String>{};
  for (final t in objetos.where((o) => o['type'] == 'table')) {
    final nombre = t['name'] as String;
    final rows = await db.rawQuery('SELECT * FROM "$nombre" ORDER BY rowid');
    filas[nombre] = rows.length;
    huellas[nombre] = sha256.convert(utf8.encode(jsonEncode(rows))).toString();
  }
  return _Foto(filas, huellas, [
    for (final o in objetos)
      if (!nuevas.contains(o['tbl_name'])) '${o['type']}|${o['name']}|${o['sql']}',
  ]);
}

({int bytes, DateTime modificado, String sha}) _huellaDelArchivo(String ruta) {
  final f = File(ruta);
  return (
    bytes: f.lengthSync(),
    modificado: f.lastModifiedSync(),
    sha: sha256.convert(f.readAsBytesSync()).toString(),
  );
}

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  test('la migración v88 no cambia ni un dato de la base real (sobre copia)', () async {
    final real = _baseReal();
    if (!File(real).existsSync()) fail('No encuentro la base en $real');

    final realAntes = _huellaDelArchivo(real);
    final tmp = await Directory.systemTemp.createTemp('verificar_v88_');
    final copia = '${tmp.path}${Platform.pathSeparator}copia.db';
    final enPasos = '${tmp.path}${Platform.pathSeparator}copia_en_pasos.db';
    Database? abierta;
    try {
      abierta = await factory.openDatabase(real, options: OpenDatabaseOptions(readOnly: true));
      final versionReal = await abierta.getVersion();
      await abierta.execute("VACUUM INTO '${copia.replaceAll("'", "''")}'");
      await abierta.close();
      abierta = null;
      print('Base real: $real (v$versionReal), copiada a la carpeta temporal.');
      expect(versionReal, _desde, reason: 'la base de la que se prueba el salto');
      final nuevas = _nuevasDesde(_desde);

      abierta = await factory.openDatabase(copia);
      final antes = await _foto(abierta, nuevas);
      await abierta.close();
      abierta = null;
      File(copia).copySync(enPasos);

      abierta = await factory.openDatabase(
        copia,
        options: OpenDatabaseOptions(version: _hasta, onUpgrade: LocalDatabase.onUpgradeParaTest),
      );
      final versionFinal = await abierta.getVersion();
      final despues = await _foto(abierta, nuevas);
      await abierta.close();
      abierta = null;

      final distintas = <String>[];
      print('');
      print('  TABLA                          FILAS ANTES  FILAS DESPUÉS  ESTADO');
      for (final t in antes.filas.keys) {
        final igual = antes.huellas[t] == despues.huellas[t] && antes.filas[t] == despues.filas[t];
        print('  ${t.padRight(30)} ${'${antes.filas[t]}'.padLeft(11)}  '
            '${'${despues.filas[t] ?? '-'}'.padLeft(13)}  ${igual ? 'igual' : 'DISTINTA'}');
        if (!igual) distintas.add(t);
      }
      final faltan = antes.filas.keys.where((t) => !despues.filas.containsKey(t));
      final aparecieron = despues.filas.keys.where((t) => !antes.filas.containsKey(t)).toSet();
      for (final t in aparecieron) {
        print('  ${t.padRight(30)} ${'-'.padLeft(11)}  ${'${despues.filas[t]}'.padLeft(13)}  nueva');
      }
      print('');
      print('Versión después: v$versionFinal');

      expect(versionFinal, _hasta);
      expect(faltan, isEmpty, reason: 'desapareció una tabla');
      expect(distintas, isEmpty, reason: 'cambiaron datos existentes');
      expect(aparecieron, nuevas, reason: 'tienen que aparecer solo las tablas nuevas');
      for (final t in nuevas) {
        expect(despues.filas[t], 0, reason: '$t nace vacía');
      }
      expect(despues.esquema, antes.esquema, reason: 'cambió el esquema de algo que ya existía');
      print('Esquema de lo que ya existía: igual (${antes.esquema.length} tablas, índices y triggers).');

      // La vuelta atrás: la versión de antes pide la suya y no tiene onDowngrade.
      abierta = await factory.openDatabase(copia, options: OpenDatabaseOptions(version: _desde));
      expect(await abierta.getVersion(), _desde);
      final conLaVieja = await _foto(abierta, nuevas);
      await abierta.close();
      abierta = null;
      expect(conLaVieja.huellas, despues.huellas, reason: 'al volver a la versión de antes cambió algún dato');

      abierta = await factory.openDatabase(
        copia,
        options: OpenDatabaseOptions(version: _hasta, onUpgrade: LocalDatabase.onUpgradeParaTest),
      );
      expect(await abierta.getVersion(), _hasta);
      final otraVez = await _foto(abierta, nuevas);
      await abierta.close();
      abierta = null;
      expect(otraVez.huellas, despues.huellas, reason: 'al reinstalar la versión nueva cambió algún dato');
      print('Vuelta a la versión de antes (base v$_desde) y de nuevo a la $_hasta: los datos igual.');

      // De a un paso: una PC que fue instalando de a una versión tiene que quedar igual.
      for (var v = _desde + 1; v <= _hasta; v++) {
        abierta = await factory.openDatabase(
          enPasos,
          options: OpenDatabaseOptions(version: v, onUpgrade: LocalDatabase.onUpgradeParaTest),
        );
        expect(await abierta.getVersion(), v);
        await abierta.close();
        abierta = null;
      }
      abierta = await factory.openDatabase(enPasos);
      final enUno = await _foto(abierta, nuevas);
      await abierta.close();
      abierta = null;
      expect(enUno.huellas, despues.huellas, reason: 'de a un paso no da lo mismo que de una');
      expect(enUno.esquema, despues.esquema);
      print('De a un paso (${_desde + 1} a $_hasta): los mismos datos y el mismo esquema que de una.');
    } finally {
      try {
        await abierta?.close();
      } catch (_) {}
      try {
        await tmp.delete(recursive: true);
      } catch (e) {
        print('⚠️ No pude borrar la copia en ${tmp.path}: $e. Borrala a mano.');
      }
    }
    expect(tmp.existsSync(), isFalse, reason: 'la copia quedó en ${tmp.path}');

    final realDespues = _huellaDelArchivo(real);
    print('Base real antes:   ${realAntes.bytes} bytes · ${realAntes.modificado.toIso8601String()} · ${realAntes.sha}');
    print('Base real después: ${realDespues.bytes} bytes · ${realDespues.modificado.toIso8601String()} · ${realDespues.sha}');
    const siCambio = 'la base real cambió mientras corría la prueba. Esta prueba no la escribe: '
        'si la app estaba abierta, cerrala y corré de nuevo';
    expect(realDespues.bytes, realAntes.bytes, reason: siCambio);
    expect(realDespues.modificado, realAntes.modificado, reason: siCambio);
    expect(realDespues.sha, realAntes.sha, reason: siCambio);
  });
}
