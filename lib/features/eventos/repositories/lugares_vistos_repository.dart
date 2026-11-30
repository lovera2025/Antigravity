import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../models/lugar_visto.dart';

/// Lo que cada familia tuvo cargado cuando se le bajó una mesa adicional o una
/// silla extra (`lugares_vistos`, v86) — SQLite + cola → Supabase. **Solo se
/// agregan filas.** Lo escribe solo `guardarEdicionDeAlumno`; lo lee
/// `fotoDeLosLugaresProvider` (y la planilla del sorteo).
class LugaresVistosRepository {
  /// Anota [visto] en la base del equipo y lo deja en la cola para subir.
  Future<void> anotar(LugarVisto visto) async {
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      await txn.insert('lugares_vistos', visto.toMap());
      await SyncQueue.enqueue(
        executor: txn,
        tabla: 'lugares_vistos',
        operacion: SyncOperation.insert,
        registroId: visto.id,
        payload: visto.toMap(),
      );
    });
  }

  /// Lo de la fiesta, del más viejo al más nuevo. En la web no hay base.
  Future<List<LugarVisto>> delEvento(String eventoId) async {
    if (kIsWeb) return const [];
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      'lugares_vistos',
      where: 'evento_id = ?',
      whereArgs: [eventoId],
      orderBy: 'visto_at ASC, id ASC',
    );
    return rows.map(LugarVisto.fromMap).toList();
  }
}

final lugaresVistosRepositoryProvider = Provider<LugaresVistosRepository>(
  (ref) => LugaresVistosRepository(),
);
