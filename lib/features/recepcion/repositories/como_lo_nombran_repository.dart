import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/utils/uuid_utils.dart';
import '../../../models/como_lo_nombran.dart';

/// **Cómo nombra el locutor** a cada egresado (`como_lo_nombran`, v85) — SQLite + cola →
/// Supabase. Anda sin internet: se escribe en la PC y sube cuando hay.
///
/// Una fila por alumno con id fijo. **Nunca se borra**: volver a la lista la deja vacía.
/// No hay `delete` acá ni en la cola. No toca `contratos_alumnos` ni `invitados`.
class ComoLoNombranRepository {
  final _cambios = StreamController<String>.broadcast();

  /// El evento de lo que escribió esta PC, al escribirlo.
  Stream<String> get cambios => _cambios.stream;

  /// Las del evento, por id de contrato. Una fila con un id que no es el fijo de su
  /// alumno no se toma (la escribió algo que no es esta app).
  Future<Map<String, ComoLoNombran>> delEvento(String eventoId) async {
    final db = await LocalDatabase.instance;
    final filas = await db.query('como_lo_nombran', where: 'evento_id = ?', whereArgs: [eventoId]);
    return {
      for (final f in filas)
        if (ComoLoNombran.fromMap(f) case final c when c.id == UuidUtils.comoLoNombranId(c.contratoAlumnoId))
          c.contratoAlumnoId: c,
    };
  }

  /// La de un alumno, leída en el momento.
  Future<ComoLoNombran?> deAlumno(String contratoAlumnoId) async {
    final db = await LocalDatabase.instance;
    final filas = await db.query(
      'como_lo_nombran',
      where: 'id = ?',
      whereArgs: [UuidUtils.comoLoNombranId(contratoAlumnoId)],
      limit: 1,
    );
    return filas.isEmpty ? null : ComoLoNombran.fromMap(filas.first);
  }

  /// Cuántas del evento esperan subir (para "Todo subido" de Recepción).
  Future<int> sinSubir(String eventoId) async {
    final db = await LocalDatabase.instance;
    final filas = await db.rawQuery(
      'SELECT COUNT(DISTINCT q.registro_id) AS n FROM _sync_queue q '
      'JOIN como_lo_nombran c ON c.id = q.registro_id '
      "WHERE q.tabla = 'como_lo_nombran' AND c.evento_id = ?",
      [eventoId],
    );
    return (filas.first['n'] as int?) ?? 0;
  }

  /// En la base y en la cola, juntas. Se encola como alta: en la nube es un upsert.
  Future<void> guardar(ComoLoNombran fila) async {
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      await txn.insert('como_lo_nombran', fila.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await SyncQueue.enqueue(
        executor: txn,
        tabla: 'como_lo_nombran',
        operacion: SyncOperation.insert,
        registroId: fila.id,
        payload: fila.toMap(),
      );
    });
    _cambios.add(fila.eventoId);
  }

  /// **Lo que manda la Tele 1, copiado en la base de la Tele 2, sin encolarlo**
  /// (28-nov-2026), como `InvitadosRepository.guardarDeOtraTele`: la Tele 1 es la
  /// que lo sube. Solo filas de [eventoId] con el id fijo de su alumno, y una que
  /// tiene algo en la cola de este equipo no se toca. Devuelve los ids que escribió.
  Future<Set<String>> guardarDeOtraTele(String eventoId, List<Map<String, dynamic>> filas) async {
    if (filas.isEmpty) return const {};
    final escritas = await copiarDeOtraTele(await LocalDatabase.instance, eventoId, filas);
    if (escritas.isNotEmpty) _cambios.add(eventoId);
    return escritas;
  }

  /// Lo de [guardarDeOtraTele] sobre [db] (las pruebas le pasan una base en memoria).
  @visibleForTesting
  static Future<Set<String>> copiarDeOtraTele(
    Database db,
    String eventoId,
    List<Map<String, dynamic>> filas,
  ) async {
    final escritas = <String>{};
    await db.transaction((txn) async {
      final enCola = await txn.query(
        '_sync_queue',
        columns: ['registro_id'],
        where: "tabla = 'como_lo_nombran'",
      );
      final trabadas = {for (final r in enCola) r['registro_id'] as String};
      for (final f in filas) {
        final ComoLoNombran c;
        try {
          c = ComoLoNombran.fromMap(f);
        } catch (_) {
          continue;
        }
        if (c.eventoId != eventoId || c.contratoAlumnoId.length != 36) continue;
        if (c.id != UuidUtils.comoLoNombranId(c.contratoAlumnoId) || trabadas.contains(c.id)) continue;
        await txn.insert('como_lo_nombran', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        escritas.add(c.id);
      }
    });
    return escritas;
  }

  /// La Tele 2 pasa a principal (la Tele 1 se apagó): lo que copió de la Tele 1
  /// ([ids]) se encola para subir, por si la Tele 1 no llegó. En la nube es un upsert.
  Future<void> subirLoDeOtraTele(String eventoId, Set<String> ids) async {
    if (ids.isEmpty) return;
    await encolarLoDeOtraTele(await LocalDatabase.instance, eventoId, ids);
  }

  /// Lo de [subirLoDeOtraTele] sobre [db].
  @visibleForTesting
  static Future<void> encolarLoDeOtraTele(Database db, String eventoId, Set<String> ids) async {
    await db.transaction((txn) async {
      for (final id in ids) {
        final filas = await txn.query(
          'como_lo_nombran',
          where: 'id = ? AND evento_id = ?',
          whereArgs: [id, eventoId],
          limit: 1,
        );
        if (filas.isEmpty) continue;
        await SyncQueue.enqueue(
          executor: txn,
          tabla: 'como_lo_nombran',
          operacion: SyncOperation.insert,
          registroId: id,
          payload: ComoLoNombran.fromMap(filas.first).toMap(),
        );
      }
    });
  }
}

final comoLoNombranRepositoryProvider = Provider<ComoLoNombranRepository>((ref) => ComoLoNombranRepository());
