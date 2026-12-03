import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../models/devolucion.dart';

/// Las devoluciones (`devoluciones`, v89, 3-dic-2026, 6.9.13) — SQLite + cola →
/// Supabase.
///
/// **Solo agrega filas: nunca edita ni borra una.** Las agrega
/// `ContratosRepository.sacarDelContrato`, en la misma transacción que sus
/// renglones en negativo de los pagos ([agregarEn]); acá también se leen: para
/// saber cuánto se devolvió ya de cada cobro, para el comprobante y para la
/// caja de aquel momento.
class DevolucionesRepository {
  DevolucionesRepository({Future<Database> Function()? abrir})
      : _abrir = abrir ?? (() => LocalDatabase.instance);

  final Future<Database> Function() _abrir;

  static const tabla = 'devoluciones';

  /// Agrega [filas] y las encola, dentro de una transacción que ya está
  /// abierta. Una fila que ya está (el mismo id) no se vuelve a escribir.
  static Future<void> agregarEn(
    DatabaseExecutor txn,
    List<Devolucion> filas,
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

  Future<List<Devolucion>> _donde(String columna, List<String> valores) async {
    if (valores.isEmpty) return const [];
    final db = await _abrir();
    final unicos = valores.toSet().toList();
    final out = <Devolucion>[];
    try {
      // De a 400: SQLite admite un máximo de variables por consulta.
      for (var i = 0; i < unicos.length; i += 400) {
        final parte = unicos.sublist(i, min(i + 400, unicos.length));
        final marcas = List.filled(parte.length, '?').join(',');
        final leidas = await db.rawQuery(
          'SELECT * FROM $tabla WHERE $columna IN ($marcas) '
          'ORDER BY created_at, id',
          parte,
        );
        out.addAll(leidas.map(Devolucion.fromMap));
      }
    } on DatabaseException catch (e) {
      // Una base que todavía no tiene la tabla (no migró): no hay ninguna.
      if (!e.toString().contains('no such table')) rethrow;
    }
    return out;
  }

  /// Las devoluciones de un alumno, de la más vieja a la más nueva.
  Future<List<Devolucion>> delContrato(String contratoId) =>
      _donde('contrato_alumno_id', [contratoId]);

  /// Las de estas cajas (las del cierre de caja).
  Future<List<Devolucion>> deSesiones(Iterable<String> sesionIds) =>
      _donde('sesion_caja_id', sesionIds.toList());

  /// Las filas de un SACAR Y DEVOLVER.
  Future<List<Devolucion>> delActo(String acto) => _donde('acto', [acto]);

  /// Lo ya devuelto de cada cobro de un alumno (id del cobro → bruto): un
  /// cobro no se devuelve dos veces.
  static Map<String, double> yaDevueltoPorCobro(Iterable<Devolucion> filas) {
    final out = <String, double>{};
    for (final d in filas) {
      final id = d.pagoId;
      if (id == null) continue;
      out[id] = (out[id] ?? 0) + d.montoGross;
    }
    return out;
  }
}

final devolucionesRepositoryProvider = Provider<DevolucionesRepository>(
  (ref) => DevolucionesRepository(),
);
