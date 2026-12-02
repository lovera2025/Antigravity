import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../models/excepcion_de_entrega.dart';

/// La entrega por excepción (`entregas_por_excepcion`, v88, 2-dic-2026) —
/// SQLite + cola → Supabase.
///
/// **Solo agrega filas: nunca edita ni borra una.** Cada fila va con su entrada
/// en la cola, en la misma transacción. Una fila que ya está (el mismo id) no se
/// vuelve a escribir.
///
/// Quién decide qué se agrega: `EntregarParte` (la autorización, en la misma
/// transacción que la entrega) y `entrega_por_excepcion_de_la_app.dart` (la
/// fila "saldada", después de un cobro). Este repositorio solo guarda y lee.
class EntregasPorExcepcionRepository {
  EntregasPorExcepcionRepository({Future<Database> Function()? abrir})
      : _abrir = abrir ?? (() => LocalDatabase.instance);

  final Future<Database> Function() _abrir;

  static const tabla = 'entregas_por_excepcion';

  /// Agrega [filas] y las encola, todo en una transacción.
  Future<void> agregar(List<ExcepcionDeEntrega> filas) async {
    if (filas.isEmpty) return;
    final db = await _abrir();
    await db.transaction((txn) => agregarEn(txn, filas));
  }

  /// Lo mismo, dentro de una transacción que ya está abierta: así la entrega
  /// guarda su renglón y esta fila juntos.
  Future<void> agregarEn(
    DatabaseExecutor txn,
    List<ExcepcionDeEntrega> filas,
  ) async {
    for (final f in filas) {
      final ya = await txn.query(
        tabla,
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [f.id],
        limit: 1,
      );
      if (ya.isNotEmpty) continue;
      final fila = f.toMap();
      await txn.insert(tabla, fila);
      await SyncQueue.enqueue(
        executor: txn,
        tabla: tabla,
        operacion: SyncOperation.insert,
        registroId: f.id,
        payload: fila,
      );
    }
  }

  /// Las filas de estos alumnos, cada uno con las suyas de la más vieja a la
  /// más nueva. Si la tabla todavía no existe en este equipo, vacío.
  Future<Map<String, List<ExcepcionDeEntrega>>> deContratos(List<String> ids) async {
    if (ids.isEmpty) return {};
    final db = await _abrir();
    final unicos = ids.toSet().toList();
    final filas = <ExcepcionDeEntrega>[];
    // De a 400: SQLite admite un máximo de variables por consulta.
    for (var i = 0; i < unicos.length; i += 400) {
      final parte = unicos.sublist(i, min(i + 400, unicos.length));
      final marcas = List.filled(parte.length, '?').join(',');
      final leidas = await db.rawQuery(
        'SELECT * FROM $tabla WHERE contrato_alumno_id IN ($marcas)',
        parte,
      );
      filas.addAll(leidas.map(ExcepcionDeEntrega.fromMap));
    }
    return ExcepcionDeEntrega.porAlumno(filas);
  }
}

final entregasPorExcepcionRepositoryProvider =
    Provider<EntregasPorExcepcionRepository>(
  (ref) => EntregasPorExcepcionRepository(),
);
