import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../main.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/utils/ar_time.dart';
import '../../../core/utils/uuid_utils.dart';
import '../services/egreso_concepto_sugerencias.dart';

class EgresosRepository {
  final SupabaseClient _supabase;
  final ConnectivityService _connectivity;

  EgresosRepository(this._supabase, this._connectivity);

  /// Obtiene todos los egresos con información de eventos y clientes desde SQLite.
  Future<List<Map<String, dynamic>>> getEgresosConEvento() async {
    final db = await LocalDatabase.instance;

    // JOIN SQL para traer datos complementarios offline
    final List<Map<String, dynamic>> maps = await db.rawQuery('''
      SELECT 
        e.*, 
        ev.tipo as evento_tipo, 
        c.nombre_completo as cliente_nombre 
      FROM egresos e
      LEFT JOIN eventos ev ON e.evento_id = ev.id
      LEFT JOIN clientes c ON ev.cliente_id = c.id
      ORDER BY e.fecha DESC
    ''');

    return maps.map(_conEventoAnidado).toList();
  }

  /// Historial crudo para el buscador de Proveedor / Concepto (offline).
  Future<List<EgresoConceptoFila>> getFilasSugerenciasConcepto() async {
    final db = await LocalDatabase.instance;
    final maps = await db.rawQuery('''
      SELECT e.proveedor, e.categoria, e.monto, e.fecha, ev.tipo as evento_tipo
      FROM egresos e
      LEFT JOIN eventos ev ON e.evento_id = ev.id
      ORDER BY e.fecha DESC
    ''');
    return [
      for (final r in maps)
        EgresoConceptoFila(
          proveedor: (r['proveedor'] ?? '').toString().trim(),
          categoria: (r['categoria'] ?? '').toString().trim(),
          monto: double.tryParse(r['monto']?.toString() ?? '') ?? 0,
          fecha: DateTime.tryParse(r['fecha']?.toString() ?? ''),
          eventoTipo: r['evento_tipo'] as String?,
        ),
    ];
  }

  /// Egresos de una o varias sesiones de caja, filtrando **en el SQL**.
  ///
  /// [getEgresosConEvento] trae todos los egresos de la historia; para el cierre
  /// de una sesión eso es leer todo para usar dos filas.
  Future<List<Map<String, dynamic>>> getEgresosDeSesiones(
    Set<String> sesionIds,
  ) async {
    if (sesionIds.isEmpty) return [];
    final db = await LocalDatabase.instance;
    final ph = List.filled(sesionIds.length, '?').join(',');
    final maps = await db.rawQuery('''
      SELECT
        e.*,
        ev.tipo as evento_tipo,
        c.nombre_completo as cliente_nombre
      FROM egresos e
      LEFT JOIN eventos ev ON e.evento_id = ev.id
      LEFT JOIN clientes c ON ev.cliente_id = c.id
      WHERE e.sesion_caja_id IN ($ph)
      ORDER BY e.fecha DESC
    ''', sesionIds.toList());
    return maps.map(_conEventoAnidado).toList();
  }

  /// Formato que espera la UI: Supabase devuelve el join anidado y acá se emula,
  /// para no romper el resto del código.
  Map<String, dynamic> _conEventoAnidado(Map<String, dynamic> row) {
    return {
      ...row,
      'eventos': {
        'id': row['evento_id'],
        'tipo': row['evento_tipo'],
        'clientes': {'nombre_completo': row['cliente_nombre']},
      },
    };
  }

  /// Registra un nuevo gasto vinculado a un evento (Offline-first).
  Future<void> registrarEgreso({
    required String eventoId,
    required double monto,
    required String proveedor,
    required String categoria,
    DateTime? fecha,
    String? medioPago,
  }) async {
    final db = await LocalDatabase.instance;
    final id = UuidUtils.generate();
    // Instante preciso del egreso en UTC. La UI/PDF lo muestran en huso AR.
    final now = (fecha?.toUtc() ?? ArTime.nowUtc()).toIso8601String();

    final data = {
      'id': id,
      'evento_id': eventoId,
      'monto': monto,
      'proveedor': proveedor.trim(),
      'categoria': categoria,
      'fecha': now,
      'created_by': _supabase.auth.currentUser?.id,
      'medio_pago': medioPago,
    };

    // 1. Guardar localmente
    await db.insert('egresos', data);

    // 2. Encolar para sincronización
    await SyncQueue.enqueue(
      tabla: 'egresos',
      operacion: SyncOperation.insert,
      registroId: id,
      payload: data,
    );
  }

  /// Registra un egreso sin `evento_id` (SQLite + sync), p. ej. gasto empresa, retiro dueño o gasto personal desde bolsillo.
  ///
  /// Devuelve el id del egreso creado.
  Future<String> registrarEgresoSinEvento({
    required double monto,
    required String proveedor,
    required String categoria,
    DateTime? fecha,
    String? medioPago,
    String? sesionCajaId,
    /// Cuenta pendiente a la que se aplica, si va contra una.
    String? compromisoId,
    /// De qué bolsa sale: `'negocio'` o `'bolsillo'`. Se omite en el registro
    /// normal, y ahí queda NULL, que se comporta como negocio.
    String? origenFondos,
  }) async {
    final db = await LocalDatabase.instance;
    final id = UuidUtils.generate();
    // Instante preciso del egreso sin evento (UTC).
    final now = (fecha?.toUtc() ?? ArTime.nowUtc()).toIso8601String();

    final data = <String, dynamic>{
      'id': id,
      'monto': monto,
      'proveedor': proveedor.trim(),
      'categoria': categoria,
      'fecha': now,
      'created_by': _supabase.auth.currentUser?.id,
      'medio_pago': medioPago,
      'sesion_caja_id': sesionCajaId,
      if (compromisoId != null && compromisoId.trim().isNotEmpty)
        'compromiso_id': compromisoId.trim(),
      if (origenFondos != null && origenFondos.trim().isNotEmpty)
        'origen_fondos': origenFondos.trim(),
      'updated_at': now,
    };

    // 1. Guardar localmente (sin evento_id)
    await db.insert('egresos', data);

    // 2. Encolar para sincronización
    await SyncQueue.enqueue(
      tabla: 'egresos',
      operacion: SyncOperation.insert,
      registroId: id,
      payload: data,
    );

    return id;
  }

  /// Actualiza campos de un egreso existente (offline-first).
  Future<void> actualizarEgreso({
    required String id,
    String? categoria,
    String? proveedor,
    String? medioPago,
    double? monto,
    DateTime? fecha,
  }) async {
    if (id.isEmpty || id.length != 36) {
      debugPrint('🚫 actualizarEgreso: id inválido');
      return;
    }
    final db = await LocalDatabase.instance;
    final updates = <String, dynamic>{};
    if (categoria != null) updates['categoria'] = categoria;
    if (proveedor != null) updates['proveedor'] = proveedor.trim();
    if (medioPago != null) updates['medio_pago'] = medioPago;
    if (monto != null) updates['monto'] = monto;
    // Misma política que `registrarEgreso`: instante en UTC. Quien llama arma el
    // instante desde el reloj AR con `ArTime.arToUtc`, no manda un DateTime local.
    if (fecha != null) updates['fecha'] = fecha.toUtc().toIso8601String();
    if (updates.isEmpty) return;
    updates['updated_at'] = ArTime.nowUtcIso();

    await db.update('egresos', updates, where: 'id = ?', whereArgs: [id]);

    final fullRow = await db.query('egresos', where: 'id = ?', whereArgs: [id]);
    final payload = fullRow.isNotEmpty
        ? Map<String, dynamic>.from(fullRow.first)
        : {'id': id, ...updates};

    await SyncQueue.enqueue(
      tabla: 'egresos',
      operacion: SyncOperation.update,
      registroId: id,
      payload: payload,
    );
  }

  // ── Con la transacción de quien llama (8-dic-2026) ─────────────────────────
  //
  // El pago a un proveedor de la barra guarda **el pago y su egreso juntos**, en una sola
  // transacción (`PagosAProveedoresDeLaApp`): si uno no se guarda, no se guarda ninguno.

  /// La fila de un egreso sin evento, como la arma [registrarEgresoSinEvento].
  static Map<String, dynamic> filaSinEvento({
    required String id,
    required double monto,
    required String proveedor,
    required String categoria,
    required DateTime fecha,
    String? medioPago,
    String? createdBy,
  }) {
    final cuando = fecha.toUtc().toIso8601String();
    return {
      'id': id,
      'monto': monto,
      'proveedor': proveedor.trim(),
      'categoria': categoria,
      'fecha': cuando,
      'created_by': createdBy,
      'medio_pago': medioPago,
      'sesion_caja_id': null,
      'updated_at': cuando,
    };
  }

  /// Guarda [fila] y la encola, con [executor] (la transacción de quien llama).
  static Future<void> guardarEgresoEn(DatabaseExecutor executor, Map<String, dynamic> fila) async {
    await executor.insert('egresos', fila);
    await SyncQueue.enqueue(
      executor: executor,
      tabla: 'egresos',
      operacion: SyncOperation.insert,
      registroId: '${fila['id']}',
      payload: fila,
    );
  }

  /// Borra el egreso [id] y encola el borrado (cruza a las otras PCs), con [executor].
  static Future<void> eliminarEgresoEn(DatabaseExecutor executor, String id) async {
    if (id.length != 36) return;
    await executor.delete('egresos', where: 'id = ?', whereArgs: [id]);
    await SyncQueue.enqueue(
      executor: executor,
      tabla: 'egresos',
      operacion: SyncOperation.delete,
      registroId: id,
      payload: {'id': id},
    );
  }

  /// Elimina un egreso en SQLite y encola sync.
  Future<void> eliminarEgreso(String id) async {
    if (id.isEmpty || id.length != 36) {
      debugPrint('🚫 eliminarEgreso: id inválido');
      return;
    }
    final db = await LocalDatabase.instance;
    await db.delete('egresos', where: 'id = ?', whereArgs: [id]);
    await SyncQueue.enqueue(
      tabla: 'egresos',
      operacion: SyncOperation.delete,
      registroId: id,
      payload: {'id': id},
    );
  }

  // `subscribeToChanges` se retiró el 2026-09-02: `egresos` ya baja cada 10
  // segundos en el pull incremental, así que el canal era redundante y solo
  // servía para mantener viva la conexión de Realtime.
}

final egresosRepositoryProvider = Provider<EgresosRepository>((ref) {
  final supabase = ref.watch(supabaseProvider);
  final connectivity = ref.watch(connectivityServiceProvider);
  return EgresosRepository(supabase, connectivity);
});
