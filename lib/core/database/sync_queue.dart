import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'local_database.dart';
import 'package:sqflite_common/sqlite_api.dart'; // Para DatabaseExecutor

/// Operaciones soportadas por la cola de sincronización.
enum SyncOperation { insert, update, delete }

/// Registro pendiente de sincronización con la nube.
class SyncQueueEntry {
  final int? id;
  final String tabla;
  final SyncOperation operacion;
  final String registroId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int intentos;
  final String? ultimoError;

  SyncQueueEntry({
    this.id,
    required this.tabla,
    required this.operacion,
    required this.registroId,
    required this.payload,
    DateTime? createdAt,
    this.intentos = 0,
    this.ultimoError,
  }) : createdAt = createdAt ?? DateTime.now().toUtc();

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id,
    'tabla': tabla,
    'operacion': operacion.name,
    'registro_id': registroId,
    'payload': jsonEncode(payload),
    'created_at': createdAt.toIso8601String(),
    'intentos': intentos,
    'ultimo_error': ultimoError,
  };

  factory SyncQueueEntry.fromMap(Map<String, dynamic> map) => SyncQueueEntry(
    id: map['id'] as int?,
    tabla: map['tabla'] as String,
    operacion: SyncOperation.values.byName(map['operacion'] as String),
    registroId: map['registro_id'] as String,
    payload: jsonDecode(map['payload'] as String) as Map<String, dynamic>,
    createdAt: DateTime.parse(map['created_at'] as String),
    intentos: (map['intentos'] as int?) ?? 0,
    ultimoError: map['ultimo_error'] as String?,
  );
}

/// Cola de sincronización FIFO con deduplicación.
///
/// Las operaciones offline se encolan aquí y se procesan
/// cuando el usuario elige subir a la nube.
class SyncQueue {
  /// Notifica al [SyncEngine] que el contador de pendientes cambió.
  static void Function()? onChanged;
  /// Verifica si un registroId es válido:
  /// - UUID estándar de 36 caracteres (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx)
  /// - Clave compuesta de dos UUIDs de 36 chars separados por '_' (para eventos_servicios)
  static bool _isValidId(String id) {
    // UUID estándar
    if (id.length == 36) return true;
    // Clave compuesta: uuid_uuid (73 chars con separador _)
    if (id.length == 73) {
      final parts = id.split('_');
      if (parts.length == 2 && parts[0].length == 36 && parts[1].length == 36) return true;
    }
    return false;
  }

  /// Encola una operación para sincronización futura.
  /// Si ya existe una operación pendiente para el mismo registro+tabla,
  /// la reemplaza (deduplicación).
  static Future<void> enqueue({
    required String tabla,
    required SyncOperation operacion,
    required String registroId,
    required Map<String, dynamic> payload,
    DatabaseExecutor? executor,
  }) async {
    // Blindaje contra IDs malformados
    if (!_isValidId(registroId)) {
      debugPrint('🚫 Sync: Ignorando encolado para ID malformado ($registroId) en $tabla');
      return;
    }

    // Si se provee un ejecutor (transacción), lo usamos para evitar deadlocks
    final db = executor ?? await LocalDatabase.instance;

    // Si es un borrado de un registro principal, limpiamos de la cola a sus hijos huérfanos
    if (operacion == SyncOperation.delete) {
      await _cleanOrphanQueueEntries(db, tabla, registroId);
    }

    // Deduplicación: si ya hay una entrada pendiente para este registro,
    // la actualizamos en vez de crear duplicados.
    final existing = await db.query(
      '_sync_queue',
      where: 'tabla = ? AND registro_id = ?',
      whereArgs: [tabla, registroId],
    );

    if (existing.isNotEmpty) {
      // Cómo se juntan dos operaciones sobre la misma fila (6-dic-2026: **sin suponer
      // nada de lo que ya llegó a la nube**):
      // - Borrado después de lo que sea → borrado. Antes alta + borrado se anulaban
      //   ("nunca existió en la nube"), pero el alta pudo estar subiendo en ese momento
      //   (o haber subido y no haber llegado la respuesta): la fila quedaba en la nube y
      //   volvía en la próxima bajada. Un borrado de una fila que no está no hace nada.
      // - Cambio después de un borrado → si la fila ya no está en este equipo, sigue el
      //   borrado (el cambio venía de una pantalla vieja; antes quedaba el cambio y la
      //   fila resucitaba). Si está, la volvieron a cargar: sube entera, como alta.
      // - Alta después de un borrado → alta (la misma fila vuelta a cargar, con su id
      //   fijo).
      // - Cambio después de un alta → alta con los datos nuevos.
      final oldOp = SyncOperation.values.byName(existing.first['operacion'] as String);
      final SyncOperation finalOp;
      Map<String, dynamic>? filaEntera;

      if (operacion == SyncOperation.delete) {
        finalOp = SyncOperation.delete;
      } else if (oldOp == SyncOperation.delete && operacion == SyncOperation.update) {
        filaEntera = await _filaDeEsteEquipo(db, tabla, registroId);
        finalOp = filaEntera == null ? SyncOperation.delete : SyncOperation.insert;
      } else if (oldOp == SyncOperation.insert) {
        // INSERT + UPDATE = INSERT con datos actualizados
        finalOp = SyncOperation.insert;
      } else {
        finalOp = operacion;
      }

      final existingPayloadString = existing.first['payload'] as String;
      final Map<String, dynamic> existingPayload = jsonDecode(existingPayloadString);
      
      // Combinamos: prevalece lo nuevo pero conservamos lo viejo que no se cambió
      final Map<String, dynamic> mergedPayload =
          filaEntera ?? {...existingPayload, ...payload};

      await db.update(
        '_sync_queue',
        {
          'operacion': finalOp.name,
          'payload': jsonEncode(mergedPayload),
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'intentos': 0,
          'ultimo_error': null,
        },
        where: 'tabla = ? AND registro_id = ?',
        whereArgs: [tabla, registroId],
      );
      onChanged?.call();
      // Log silenciado por pedido del usuario (evitar ruido en terminal)
      // debugPrint('🔄 Sync: Actualizado $finalOp para $tabla/$registroId');
    } else {
      final entry = SyncQueueEntry(
        tabla: tabla,
        operacion: operacion,
        registroId: registroId,
        payload: payload,
      );
      await db.insert('_sync_queue', entry.toMap());
      // Log silenciado por pedido del usuario (evitar ruido en terminal)
      // debugPrint('📝 Sync: Encolado ${operacion.name} para $tabla/$registroId');
    }
    onChanged?.call();
  }

  /// La fila de [tabla] con [id] tal como está en este equipo, o null si no está (o la
  /// tabla no existe acá). La usa [enqueue] para saber si un cambio después de un
  /// borrado es una fila vuelta a cargar.
  static Future<Map<String, dynamic>?> _filaDeEsteEquipo(
    DatabaseExecutor db,
    String tabla,
    String id,
  ) async {
    try {
      final filas = await db.query(tabla, where: 'id = ?', whereArgs: [id], limit: 1);
      return filas.isEmpty ? null : Map<String, dynamic>.from(filas.first);
    } catch (e) {
      debugPrint('Sync: no se pudo leer $tabla/$id para juntar la cola: $e');
      return null;
    }
  }

  /// Obtiene operaciones pendientes, ordenadas FIFO.
  /// [limit] null = sin límite (drenado manual completo).
  static Future<List<SyncQueueEntry>> getPending({int? limit = 50}) async {
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      '_sync_queue',
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(SyncQueueEntry.fromMap).toList();
  }

  /// Cantidad de operaciones que TODAVÍA NO subieron a la nube.
  ///
  /// Cuenta todo lo que está en la cola, sin excepciones. Antes descontaba los
  /// que tenían error permanente o 10 intentos fallidos: justo esos. El
  /// indicador marcaba "0 pendientes / todo sincronizado" mientras un cobro
  /// estaba trabado, y nadie se enteraba hasta que la familia aparecía con el
  /// recibo en la mano. Si algo no subió, tiene que verse.
  static Future<int> get pendingCount async {
    final db = await LocalDatabase.instance;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM _sync_queue',
    );
    return (result.first['count'] as int?) ?? 0;
  }

  /// Pendientes que vale la pena intentar YA (menos de 10 intentos fallidos).
  ///
  /// Es lo que mira el disparador automático. [pendingCount] cuenta todo
  /// porque es el número honesto para el usuario, pero si se usara para
  /// disparar, una PC con un registro imposible de subir llamaría a la nube
  /// a cada rato para siempre y el indicador viviría parpadeando. Los
  /// trabados se reintentan aparte, cada 5 minutos, desde el motor.
  static Future<int> get readyCount async {
    final db = await LocalDatabase.instance;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM _sync_queue WHERE intentos < 10',
    );
    return (result.first['count'] as int?) ?? 0;
  }

  /// Cuántos de los pendientes están trabados (fallaron 10 veces o más).
  /// Se reintentan igual, pero conviene poder mirarlos.
  static Future<int> get stuckCount async {
    final db = await LocalDatabase.instance;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM _sync_queue WHERE intentos >= 10',
    );
    return (result.first['count'] as int?) ?? 0;
  }

  /// Detalle de los trabados, para diagnosticar sin abrir la base a mano.
  static Future<List<SyncQueueEntry>> getStuck() async {
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      '_sync_queue',
      where: 'intentos >= ?',
      whereArgs: [10],
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncQueueEntry.fromMap).toList();
  }

  /// Saca de la cola una entrada que ya subió. Devuelve `false` si la dejó
  /// porque cambió mientras subía.
  ///
  /// [leidaCon] es el `created_at` con el que se leyó la entrada para subirla.
  /// [enqueue] no agrega una segunda entrada para un registro que ya está en la
  /// cola: reescribe la que hay (con los datos nuevos) y le cambia el
  /// `created_at`. Si eso pasa **mientras la versión anterior está subiendo**,
  /// la entrada ya lleva un cambio que todavía no subió, y borrarla acá sería
  /// perderlo: la nube quedaría con el dato viejo, esta PC con el nuevo, y
  /// nada en la cola para emparejarlas. Pasaba con dos cambios seguidos sobre
  /// el mismo registro (cambiar una mesa y deshacer enseguida).
  ///
  /// Por eso se saca solo si sigue siendo la que se leyó. Si cambió, queda: la
  /// subida siguiente (a los 2 s del cambio) sube lo nuevo.
  ///
  /// [confirmadaEn]: la tabla, si la nube confirmó esa fila (6-dic-2026). Suma en
  /// [confirmadasDe], lo único que cuenta como "subido" en las líneas que dicen cuánto va.
  static Future<bool> markCompleted(
    int entryId, {
    DateTime? leidaCon,
    DatabaseExecutor? executor,
    String? confirmadaEn,
  }) async {
    final db = executor ?? await LocalDatabase.instance;
    if (leidaCon == null) {
      final borradas = await db.delete('_sync_queue', where: 'id = ?', whereArgs: [entryId]);
      if (borradas == 0) return false;
      _contarConfirmada(confirmadaEn);
      onChanged?.call();
      return true;
    }
    final rows = await db.query(
      '_sync_queue',
      columns: ['created_at'],
      where: 'id = ?',
      whereArgs: [entryId],
      limit: 1,
    );
    // Ya no estaba: no la sacó esta llamada (6-dic-2026; antes decía que sí, y la tablet
    // lo contaba como "sacado por la central").
    if (rows.isEmpty) return false;
    final guardado = rows.first['created_at'] as String?;
    // Se compara el momento y no el texto: una entrada vieja puede tener la
    // fecha escrita en otro formato, y no por eso cambió.
    final actual = DateTime.tryParse(guardado ?? '');
    if (actual != null && !actual.isAtSameMomentAs(leidaCon)) return false;
    // Con el texto recién leído en el WHERE, si justo se reescribió entre la
    // lectura y este borrado, no borra nada.
    final borradas = await db.delete(
      '_sync_queue',
      where: 'id = ? AND created_at IS ?',
      whereArgs: [entryId, guardado],
    );
    if (borradas == 0) return false;
    _contarConfirmada(confirmadaEn);
    onChanged?.call();
    return true;
  }

  static final _confirmadas = <String, int>{};

  static void _contarConfirmada(String? tabla) {
    if (tabla == null) return;
    _confirmadas[tabla] = (_confirmadas[tabla] ?? 0) + 1;
  }

  /// **Cuántas filas confirmó la nube en esta sesión**, de las tablas que empiezan con
  /// [prefijo] ("barra_"): sacadas de la cola después de que la nube las devolvió. Solo
  /// crece. Lo que salió de la cola por otro motivo no está acá (`AvanceDeLaSubida`).
  static int confirmadasDe(String prefijo) {
    var n = 0;
    for (final e in _confirmadas.entries) {
      if (e.key.startsWith(prefijo)) n += e.value;
    }
    return n;
  }

  /// Marca un intento fallido con su error.
  static Future<void> markFailed(int entryId, String error) async {
    final db = await LocalDatabase.instance;
    await db.rawUpdate(
      'UPDATE _sync_queue SET intentos = intentos + 1, ultimo_error = ? WHERE id = ?',
      [error, entryId],
    );
  }

  /// Marca un registro como pausado (esperando dependencia) SIN incrementar intentos.
  static Future<void> markPaused(int entryId, String error) async {
    final db = await LocalDatabase.instance;
    await db.update(
      '_sync_queue',
      {'ultimo_error': error},
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }

  /// Saneamiento total: Limpia toda la cola de sincronización.
  static Future<void> clearQueue() async {
    final db = await LocalDatabase.instance;
    await db.delete('_sync_queue');
  }

  // NO agregar acá ninguna función que borre de la cola por cantidad de
  // intentos o por "error permanente". Existieron dos (purgeDeadLetters y
  // purgePermanentErrors) y se sacaron a propósito: borrar un registro que
  // nunca subió es perder un cobro. Los trabados se reintentan espaciados
  // desde el motor y se cuentan en stuckCount. Si alguno hay que descartarlo,
  // que sea una decisión explícita de una persona mirando getStuck().

  /// Limpia de la cola de sincronización cualquier entrada de tablas secundarias
  /// que dependan del registro principal (padre) que se está eliminando.
  static Future<void> _cleanOrphanQueueEntries(
    DatabaseExecutor db,
    String padreTabla,
    String padreId,
  ) async {
    // Definimos el mapa de dependencias: TablaPadre -> { TablaHija: CampoFK }
    final Map<String, Map<String, String>> relaciones = {
      'clientes': {
        'eventos': 'cliente_id',
        'presupuestos': 'cliente_id',
        'prestamos_alquiler': 'cliente_id',
      },
      'eventos': {
        'transacciones': 'evento_id',
        'egresos': 'evento_id',
        'contratos_alumnos': 'evento_id',
        'invitados': 'evento_id',
        'eventos_servicios': 'evento_id',
        'calculos_rentabilidad': 'evento_id',
        'sorteos_mesas': 'evento_id',
        'planos_evento': 'evento_id',
        'mesas_movimientos': 'evento_id',
      },
      'presupuestos': {
        'presupuesto_servicios': 'presupuesto_id',
        'calculos_rentabilidad': 'presupuesto_id',
      },
      'contratos_alumnos': {
        'pagos_contrato_alumno': 'contrato_alumno_id',
        'notas_operativas_contrato': 'contrato_alumno_id',
        'sillas_reparto': 'contrato_alumno_id',
        'entradas_retiro': 'contrato_alumno_id',
        'mora_congelada': 'contrato_alumno_id',
      },
      'prestamos_alquiler': {
        'prestamo_alquiler_lineas': 'prestamo_id',
        'pagos_prestamo_alquiler': 'prestamo_id',
      },
      'operadores_caja': {
        'permisos_operador': 'operador_id',
        'permisos_operador_cambios': 'operador_id',
      },
    };

    final hijas = relaciones[padreTabla];
    if (hijas == null || hijas.isEmpty) return;

    for (final entrada in hijas.entries) {
      final tablaHija = entrada.key;
      final campoFk = entrada.value;

      // Obtener todas las entradas de la cola de sync para la tabla hija
      final rows = await db.query(
        '_sync_queue',
        columns: ['id', 'payload'],
        where: 'tabla = ?',
        whereArgs: [tablaHija],
      );

      final toDeleteIds = <int>[];

      for (final r in rows) {
        final id = r['id'] as int;
        final payloadString = r['payload'] as String?;
        if (payloadString == null || payloadString.isEmpty) continue;

        try {
          final payload = jsonDecode(payloadString) as Map<String, dynamic>;
          if (payload[campoFk]?.toString() == padreId) {
            toDeleteIds.add(id);
          }
        } catch (e) {
          debugPrint('⚠️ Error decodificando payload para limpiar huérfanos: $e');
        }
      }

      if (toDeleteIds.isNotEmpty) {
        debugPrint('🧹 Sync: Limpiando ${toDeleteIds.length} registros huérfanos de $tablaHija asociados al $padreTabla/$padreId en la cola');
        // Eliminar registros huérfanos de la cola
        for (final id in toDeleteIds) {
          await db.delete('_sync_queue', where: 'id = ?', whereArgs: [id]);
        }
      }
    }
  }
}
