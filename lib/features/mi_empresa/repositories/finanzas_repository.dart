import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common/sqlite_api.dart'
    show DatabaseException, DatabaseExecutor;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../main.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/sync_engine.dart';
import '../../../core/utils/ar_time.dart';
import '../../../core/utils/pago_interes_mora.dart';
import '../../../models/contrato_alumno.dart';
import '../../../models/transaccion.dart';
import '../../eventos/services/mora_tracked_recovery.dart';
import '../../cierre_caja/services/cobro_agrupado.dart';
import '../../cierre_caja/services/devoluciones_en_la_caja.dart';
import '../../cierre_caja/services/fecha_y_caja.dart';
import '../models/ingreso_detallado.dart';

class FinanzasRepository {
  final SupabaseClient _supabase;
  final ConnectivityService _connectivity;
  final SyncEngine _syncEngine;

  FinanzasRepository(this._supabase, this._connectivity, this._syncEngine);

  /// ISO desde SQLite/Supabase → instante UTC canónico (sin conversión AR aquí:
  /// [ArTime.toAr] se aplica en UI y en [ArTime.mismoMes]/[ArTime.mismoDia]).
  static DateTime _parseFechaPagoUtc(dynamic raw) {
    if (raw == null) return ArTime.nowUtc();
    final p = DateTime.tryParse(raw.toString());
    if (p == null) return ArTime.nowUtc();
    return p.isUtc ? p : p.toUtc();
  }

  /// Obtiene un historial cronológico de ingresos fusionando datos de SQLite:
  /// - transacciones (Eventos Particulares)
  /// - pagos_contrato_alumno (Eventos Masivos)
  Future<List<IngresoDetallado>> obtenerIngresosDetallados({
    DateTime? mes,
    String? eventoId,
  }) async {
    final db = await LocalDatabase.instance;

    // 1. Consulta Ingresos Particulares (transacciones + join eventos/clientes)
    String sqlTrans = '''
      SELECT 
        t.id, t.monto, t.concepto, t.fecha_pago, t.evento_id, t.medio_pago,
        ev.tipo as evento_tipo, ev.cliente_id,
        c.nombre_completo as cliente_nombre
      FROM transacciones t
      JOIN eventos ev ON t.evento_id = ev.id
      JOIN clientes c ON ev.cliente_id = c.id
      WHERE COALESCE(t.anulado, 0) = 0
    ''';

    List<dynamic> paramsTrans = [];
    if (eventoId != null) {
      sqlTrans += ' AND t.evento_id = ?';
      paramsTrans.add(eventoId);
    }

    // 2. Consulta Ingresos Masivos (pagos_contrato_alumno + join contratos/eventos)
    String sqlMasivos = '''
      SELECT
        p.id, p.monto, p.concepto, p.fecha_pago as created_at, p.medio_pago,
        p.sesion_caja_id, p.contrato_alumno_id, p.line_kind,
        ca.nombre_alumno, ca.evento_id, ca.institucion,
        ev.tipo as evento_tipo
      FROM pagos_contrato_alumno p
      JOIN contratos_alumnos ca ON p.contrato_alumno_id = ca.id
      JOIN eventos ev ON ca.evento_id = ev.id
      WHERE COALESCE(p.anulado, 0) = 0
    ''';

    List<dynamic> paramsMasivos = [];
    if (eventoId != null) {
      sqlMasivos += ' AND ca.evento_id = ?';
      paramsMasivos.add(eventoId);
    }

    // 3. Pagos por préstamo / alquiler de ítems (sin evento)
    const sqlAlquiler = '''
      SELECT 
        pay.id, pay.monto, pay.concepto, pay.fecha_pago, pay.medio_pago,
        pr.id as prestamo_id, pr.cliente_id,
        c.nombre_completo as cliente_nombre
      FROM pagos_prestamo_alquiler pay
      JOIN prestamos_alquiler pr ON pay.prestamo_id = pr.id
      JOIN clientes c ON pr.cliente_id = c.id
      WHERE COALESCE(pay.anulado, 0) = 0
    ''';

    // Ejecutar consultas en paralelo
    final results = await Future.wait([
      db.rawQuery(sqlTrans, paramsTrans),
      db.rawQuery(sqlMasivos, paramsMasivos),
      db.rawQuery(sqlAlquiler, []),
    ]);

    final List<Map<String, dynamic>> transData = results[0]
        .cast<Map<String, dynamic>>();
    final List<Map<String, dynamic>> masivoData = results[1]
        .cast<Map<String, dynamic>>();
    final List<Map<String, dynamic>> alquilerData = results[2]
        .cast<Map<String, dynamic>>();

    List<IngresoDetallado> todos = [];

    // Mapeo Transacciones Particulares
    for (var r in transData) {
      // Las bonificaciones no son plata: son crédito imputado al evento para
      // que su cuenta cierre en cero. Contarlas como cobrado inflaba el total
      // y —como se guardan sin medio de pago— caían en el bucket de efectivo,
      // que es justo el número contra el que se compara la caja física. Eran
      // $869.500 de efectivo que el sistema decía tener y la caja no.
      //
      // La pantalla del evento ya hacía esta distinción ("Total imputado" vs
      // "Efectivo recibido" vs "Bonificaciones"); Mi Empresa era el único lugar
      // que las mezclaba.
      if (conceptoEsBonificacion(r['concepto']?.toString())) continue;

      final fechaRaw = r['fecha_pago'];
      final DateTime fecha = fechaRaw != null
          ? _parseFechaPagoUtc(fechaRaw)
          : ArTime.nowUtc();

      if (mes != null && !ArTime.mismoMes(fecha, mes)) continue;

      todos.add(
        IngresoDetallado(
          id: r['id'].toString(),
          fuente: 'Particular',
          fecha: fecha,
          monto: double.tryParse(r['monto'].toString()) ?? 0,
          concepto: r['concepto']?.toString() ?? 'Pago Registrado',
          alumnoOCliente: r['cliente_nombre'] ?? 'Cliente Particular',
          nombreEvento: r['evento_tipo'] ?? 'Evento Particular',
          eventoId: r['evento_id']?.toString(),
          clienteId: r['cliente_id']?.toString(),
          medioPago: r['medio_pago']?.toString(),
        ),
      );
    }

    // Mapeo Pagos Masivos
    for (var r in masivoData) {
      final fechaRaw = r['created_at'];
      final DateTime fecha = fechaRaw != null
          ? _parseFechaPagoUtc(fechaRaw)
          : ArTime.nowUtc();

      if (mes != null && !ArTime.mismoMes(fecha, mes)) continue;

      todos.add(
        IngresoDetallado(
          id: r['id'].toString(),
          fuente: 'Masivo',
          fecha: fecha,
          monto: double.tryParse(r['monto'].toString()) ?? 0,
          concepto: r['concepto']?.toString() ?? 'Abono de Cuota / Contrato',
          alumnoOCliente: r['nombre_alumno'] ?? 'Alumno Desconocido',
          nombreEvento: r['evento_tipo'] ?? 'Evento Masivo',
          eventoId: r['evento_id']?.toString(),
          medioPago: r['medio_pago']?.toString(),
          sesionCajaId: r['sesion_caja_id']?.toString(),
          contratoAlumnoId: r['contrato_alumno_id']?.toString(),
          institucion: r['institucion']?.toString(),
          lineKind: r['line_kind']?.toString(),
        ),
      );
    }

    for (var r in alquilerData) {
      final fechaRaw = r['fecha_pago'];
      final DateTime fecha = fechaRaw != null
          ? _parseFechaPagoUtc(fechaRaw)
          : ArTime.nowUtc();

      if (mes != null && !ArTime.mismoMes(fecha, mes)) continue;

      todos.add(
        IngresoDetallado(
          id: r['id'].toString(),
          fuente: 'Alquiler',
          fecha: fecha,
          monto: double.tryParse(r['monto'].toString()) ?? 0,
          concepto: r['concepto']?.toString() ?? 'Pago alquiler ítems',
          alumnoOCliente: r['cliente_nombre'] ?? 'Cliente',
          nombreEvento: 'Alquiler ítems',
          clienteId: r['cliente_id']?.toString(),
          prestamoId: r['prestamo_id']?.toString(),
          medioPago: r['medio_pago']?.toString(),
        ),
      );
    }

    todos.sort((a, b) => a.compareTo(b));
    return todos;
  }

  /// Ingresos de una o varias sesiones de caja, filtrando **en el SQL**.
  ///
  /// [obtenerIngresosDetallados] trae toda la historia de la base y deja que el
  /// consumidor descarte lo que no le sirve. Para el cierre de una sesión eso es
  /// leer decenas de miles de filas para mostrar diez, y el costo crece con los
  /// años del negocio en vez de con el tamaño de la sesión.
  ///
  /// Solo consulta `pagos_contrato_alumno`: `transacciones` y
  /// `pagos_prestamo_alquiler` no tienen columna `sesion_caja_id`, así que no
  /// pueden pertenecer a una sesión de caja.
  Future<List<IngresoDetallado>> obtenerIngresosDeSesiones(
    Set<String> sesionIds,
  ) async {
    if (sesionIds.isEmpty) return [];
    final db = await LocalDatabase.instance;
    final ph = List.filled(sesionIds.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT
        p.id, p.monto, p.concepto, p.fecha_pago as created_at, p.medio_pago,
        p.sesion_caja_id, p.contrato_alumno_id, p.line_kind,
        ca.nombre_alumno, ca.evento_id, ca.institucion,
        ev.tipo as evento_tipo
      FROM pagos_contrato_alumno p
      JOIN contratos_alumnos ca ON p.contrato_alumno_id = ca.id
      JOIN eventos ev ON ca.evento_id = ev.id
      WHERE COALESCE(p.anulado, 0) = 0
        AND p.sesion_caja_id IN ($ph)
    ''', sesionIds.toList());

    final out = rows.map((r) {
      final fechaRaw = r['created_at'];
      return IngresoDetallado(
        id: r['id'].toString(),
        fuente: 'Masivo',
        fecha: fechaRaw != null
            ? _parseFechaPagoUtc(fechaRaw)
            : ArTime.nowUtc(),
        monto: double.tryParse(r['monto'].toString()) ?? 0,
        concepto: r['concepto']?.toString() ?? 'Abono de Cuota / Contrato',
        alumnoOCliente: r['nombre_alumno']?.toString() ?? 'Alumno Desconocido',
        nombreEvento: r['evento_tipo']?.toString() ?? 'Evento Masivo',
        eventoId: r['evento_id']?.toString(),
        medioPago: r['medio_pago']?.toString(),
        sesionCajaId: r['sesion_caja_id']?.toString(),
        contratoAlumnoId: r['contrato_alumno_id']?.toString(),
        institucion: r['institucion']?.toString(),
        lineKind: r['line_kind']?.toString(),
      );
    }).toList();
    out.sort((a, b) => a.compareTo(b));
    return out;
  }

  /// De estos ids de `pagos_contrato_alumno`, los que hoy están anulados.
  ///
  /// Distingue un cobro que el jefe anuló de uno que salió de la vista por otro
  /// motivo, antes de decirle al operario "el jefe anuló".
  Future<Set<String>> idsDePagosAnulados(Iterable<String> ids) async {
    final lista = ids.toSet().toList();
    if (lista.isEmpty) return {};
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      'pagos_contrato_alumno',
      columns: ['id'],
      where:
          'COALESCE(anulado, 0) <> 0 '
          'AND id IN (${List.filled(lista.length, '?').join(',')})',
      whereArgs: lista,
    );
    return {for (final r in rows) r['id'].toString()};
  }

  /// Cobros anulados de estas sesiones de caja, con lo necesario para
  /// `anuladoDespuesDelCierre`.
  Future<List<Map<String, dynamic>>> pagosAnuladosDeSesiones(
    Set<String> sesionIds,
  ) async {
    if (sesionIds.isEmpty) return [];
    final db = await LocalDatabase.instance;
    return db.query(
      'pagos_contrato_alumno',
      columns: [
        'monto',
        'medio_pago',
        'sesion_caja_id',
        'anulado',
        'fecha_anulacion',
      ],
      where:
          'COALESCE(anulado, 0) <> 0 '
          'AND sesion_caja_id IN (${List.filled(sesionIds.length, '?').join(',')})',
      whereArgs: sesionIds.toList(),
    );
  }

  /// Lo devuelto desde estas cajas (6.9.13): los renglones en negativo que
  /// dejó SACAR Y DEVOLVER, con cuándo se hizo cada uno y cuándo cerró su caja
  /// (`DevolucionEnLaCaja`). Una devolución nunca cuenta como cobro.
  Future<List<DevolucionEnLaCaja>> devolucionesDeSesiones(
    Set<String> sesionIds,
  ) async {
    if (sesionIds.isEmpty) return [];
    final db = await LocalDatabase.instance;
    final ph = List.filled(sesionIds.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT p.id, p.monto, p.concepto, p.medio_pago, p.created_at,
        p.sesion_caja_id, ca.nombre_alumno, s.cerrada_at
      FROM pagos_contrato_alumno p
      LEFT JOIN contratos_alumnos ca ON p.contrato_alumno_id = ca.id
      LEFT JOIN sesiones_caja s ON s.id = p.sesion_caja_id
      WHERE COALESCE(p.anulado, 0) = 0
        AND p.sesion_caja_id IN ($ph)
        AND p.concepto LIKE 'Devoluci%'
    ''', sesionIds.toList());
    return [
      for (final r in rows)
        if (DevolucionEnLaCaja.esDevolucion(r['concepto']?.toString()))
          DevolucionEnLaCaja(
            renglonId: r['id'].toString(),
            sesionCajaId: r['sesion_caja_id']?.toString(),
            monto: ((r['monto'] as num?)?.toDouble() ?? 0).abs(),
            medioPago: r['medio_pago']?.toString(),
            concepto: r['concepto']?.toString() ?? '',
            alumno: r['nombre_alumno']?.toString() ?? '',
            creada: DateTime.tryParse(r['created_at']?.toString() ?? '')
                    ?.toUtc() ??
                ArTime.nowUtc(),
            cerradaAt:
                DateTime.tryParse(r['cerrada_at']?.toString() ?? '')?.toUtc(),
          ),
    ];
  }

  /// Caché de RPC compartida por todas las instancias (proyección cloud).
  static Map<String, dynamic>? _cacheProyeccion;
  static DateTime? _lastCacheTime;

  /// Invalidar tras sync Pull u otros eventos que cambian datos base de la proyección.
  ///
  /// Desde la 6.3.3 la sincronización la llama solo cuando bajó algo nuevo
  /// (`SyncEngine._avisarCambiosBajados`), no después de cada bajada: con la
  /// cuenta de cada 10 s, la proyección se volvía a pedir a la nube casi
  /// siempre que Finanzas estaba abierta.
  static void invalidateProyeccionCache() {
    vecesInvalidada++;
    _cacheProyeccion = null;
    _lastCacheTime = null;
  }

  /// Para las pruebas: cuántas veces se invalidó.
  @visibleForTesting
  static int vecesInvalidada = 0;

  /// Obtiene la proyección financiera (Cloud RPC) con caché corta (2 min).
  Future<Map<String, dynamic>?> obtenerProyeccionFinanciera() async {
    if (_cacheProyeccion != null && _lastCacheTime != null) {
      if (DateTime.now().difference(_lastCacheTime!) <
          const Duration(minutes: 2)) {
        return _cacheProyeccion;
      }
    }

    try {
      final res = await _supabase.rpc('obtener_proyeccion_financiera');
      if (res is List && res.isNotEmpty) {
        _cacheProyeccion = res.first as Map<String, dynamic>;
        _lastCacheTime = DateTime.now();
        return _cacheProyeccion;
      }
    } catch (e) {
      debugPrint('⚠️ RPC Proyección fallido: $e');
      if (_cacheProyeccion != null) return _cacheProyeccion;
    }
    return null;
  }

  // `subscribeToChanges` se retiró el 2026-09-02.
  //
  // Escuchaba siete tablas sin filtro, y la consumían DOS lugares a la vez
  // (finanzas_provider y cierre_caja_provider), o sea que la app se suscribía
  // dos veces a lo mismo. Realtime consulta el slot de replicación cada 100 ms
  // mientras haya un cliente conectado, y el costo de cada consulta escala con
  // la cantidad de suscripciones vivas: entre todos los canales, eso se comía
  // el 89,5% del CPU de la base y el 99,7% de los bloques leídos, agotando el
  // Disk IO Budget del proyecto.
  //
  // Era redundante: esas mismas tablas ya bajan por el aviso entre PCs y la
  // red de seguridad (hasta la 6.3.2, cada 10 segundos). El refresco llega
  // por OperationalSyncCoordinator cuando bajó algo nuevo.

  /// Busca registros vinculados a un nombre en Clientes y Contratos Alumnos (Purga Inteligente).
  Future<Map<String, List<Map<String, dynamic>>>> buscarVinculadosPorNombre(
    String nombre,
  ) async {
    final db = await LocalDatabase.instance;
    final Map<String, List<Map<String, dynamic>>> resultados = {
      'clientes': [],
      'eventos': [],
      'transacciones': [],
      'contratos': [],
      'pagos': [],
      'egresos': [],
      'invitados': [],
      'accesos': [],
      'presupuestos': [],
      'solicitudes': [],
      'prestamos_alquiler': [],
      'pagos_alquiler': [],
    };

    // 1. Buscar Clientes
    final clientes = await db.query(
      'clientes',
      where: 'nombre_completo LIKE ?',
      whereArgs: ['%$nombre%'],
    );
    resultados['clientes'] = clientes;

    if (clientes.isNotEmpty) {
      final clienteIds = clientes.map((c) => c['id']).toList();
      final placeholders = clienteIds.map((_) => '?').join(',');

      // Eventos de estos clientes
      final eventos = await db.query(
        'eventos',
        where: "cliente_id IN ($placeholders)",
        whereArgs: clienteIds,
      );
      resultados['eventos'] = eventos;

      if (eventos.isNotEmpty) {
        final eventoIds = eventos.map((e) => e['id']).toList();
        final evPlaceholders = eventoIds.map((_) => '?').join(',');

        resultados['transacciones'] = await db.query(
          'transacciones',
          where: "evento_id IN ($evPlaceholders)",
          whereArgs: eventoIds,
        );
        resultados['egresos'] = await db.query(
          'egresos',
          where: "evento_id IN ($evPlaceholders)",
          whereArgs: eventoIds,
        );

        final contratos = await db.query(
          'contratos_alumnos',
          where: "evento_id IN ($evPlaceholders)",
          whereArgs: eventoIds,
        );
        resultados['contratos']!.addAll(contratos);

        final invitados = await db.query(
          'invitados',
          where: "evento_id IN ($evPlaceholders)",
          whereArgs: eventoIds,
        );
        resultados['invitados']!.addAll(invitados);

        if (invitados.isNotEmpty) {
          final invitadoIds = invitados.map((i) => i['id']).toList();
          final invPlaceholders = invitadoIds.map((_) => '?').join(',');
          resultados['accesos'] = await db.query(
            'accesos',
            where: "invitado_id IN ($invPlaceholders)",
            whereArgs: invitadoIds,
          );
        }

        if (contratos.isNotEmpty) {
          final contratoIds = contratos.map((c) => c['id']).toList();
          final cPlaceholders = contratoIds.map((_) => '?').join(',');
          resultados['pagos']!.addAll(
            await db.query(
              'pagos_contrato_alumno',
              where: "contrato_alumno_id IN ($cPlaceholders)",
              whereArgs: contratoIds,
            ),
          );
        }
      }

      // Presupuestos del cliente
      resultados['presupuestos'] = await db.query(
        'presupuestos',
        where: "cliente_id IN ($placeholders)",
        whereArgs: clienteIds,
      );

      final prestamos = await db.query(
        'prestamos_alquiler',
        where: "cliente_id IN ($placeholders)",
        whereArgs: clienteIds,
      );
      resultados['prestamos_alquiler'] = prestamos;
      if (prestamos.isNotEmpty) {
        final pids = prestamos.map((e) => e['id']).toList();
        final ph = pids.map((_) => '?').join(',');
        resultados['pagos_alquiler'] = await db.query(
          'pagos_prestamo_alquiler',
          where: 'prestamo_id IN ($ph)',
          whereArgs: pids,
        );
      }
    }

    // 2. Buscar Solicitudes de Cotización por nombre
    resultados['solicitudes'] = await db.query(
      'solicitudes_cotizacion',
      where: 'cliente_nombre LIKE ?',
      whereArgs: ['%$nombre%'],
    );

    // 3. Buscar Alumnos directos (por si no es el cliente)
    final alumnosDirectos = await db.query(
      'contratos_alumnos',
      where: 'nombre_alumno LIKE ?',
      whereArgs: ['%$nombre%'],
    );
    for (var a in alumnosDirectos) {
      if (!resultados['contratos']!.any((c) => c['id'] == a['id'])) {
        resultados['contratos']!.add(a);
        final pagos = await db.query(
          'pagos_contrato_alumno',
          where: 'contrato_alumno_id = ?',
          whereArgs: [a['id']],
        );
        resultados['pagos']!.addAll(pagos);
      }
    }

    return resultados;
  }

  /// Elimina registros específicos tanto en Cloud como en Local (SyncQueue).
  /// Devuelve IDs de contratos cuyos pagos se borraron y que siguen existiendo
  /// (para recalcular saldos/mesas tras la purga).
  Future<Set<String>> eliminarRegistrosVinculados(
    Map<String, List<String>> idsParaBorrar,
  ) async {
    final db = await LocalDatabase.instance;

    final pagoAlquilerIds = List<String>.from(
      idsParaBorrar['pagos_alquiler'] ?? [],
    );
    final prestamoAlquilerIds = List<String>.from(
      idsParaBorrar['prestamos_alquiler'] ?? [],
    );

    final pagosIds = List<String>.from(idsParaBorrar['pagos'] ?? []);
    final contratosBorrados = (idsParaBorrar['contratos'] ?? []).toSet();
    final contratosARecalcular = <String>{};

    if (pagosIds.isNotEmpty) {
      final placeholders = List.filled(pagosIds.length, '?').join(',');
      final filasPagos = await db.rawQuery(
        'SELECT contrato_alumno_id FROM pagos_contrato_alumno WHERE id IN ($placeholders)',
        pagosIds,
      );
      for (final row in filasPagos) {
        final cid = row['contrato_alumno_id'] as String?;
        if (cid != null && cid.isNotEmpty && !contratosBorrados.contains(cid)) {
          contratosARecalcular.add(cid);
        }
      }
    }

    for (final id in pagoAlquilerIds) {
      await _eliminarFilaSync('pagos_prestamo_alquiler', id);
    }

    for (final pid in prestamoAlquilerIds) {
      await _eliminarPrestamoAlquilerCascade(pid);
    }

    // Orden de eliminación para respetar FK: accesos -> invitados -> pagos -> contratos -> transacciones -> egresos -> presupuesto_servicios -> presupuestos -> solicitudes -> eventos_servicios -> eventos -> clientes
    final orden = [
      'accesos',
      'invitados',
      'pagos',
      'contratos',
      'transacciones',
      'egresos',
      'presupuesto_servicios',
      'presupuestos',
      'solicitudes',
      'eventos_servicios',
      'eventos',
      'clientes',
    ];
    final mapeoTablas = {
      'accesos': 'accesos',
      'invitados': 'invitados',
      'pagos': 'pagos_contrato_alumno',
      'contratos': 'contratos_alumnos',
      'transacciones': 'transacciones',
      'egresos': 'egresos',
      'presupuesto_servicios': 'presupuesto_servicios',
      'presupuestos': 'presupuestos',
      'solicitudes': 'solicitudes_cotizacion',
      'eventos_servicios': 'eventos_servicios',
      'eventos': 'eventos',
      'clientes': 'clientes',
    };

    for (var key in orden) {
      final ids = idsParaBorrar[key];
      if (ids == null || ids.isEmpty) continue;
      final tabla = mapeoTablas[key]!;

      for (var id in ids) {
        // 1. Borrar local
        await db.delete(tabla, where: 'id = ?', whereArgs: [id]);

        // Manejo especial para tablas que requieren borrado por FK antes de borrar al padre en la misma purga
        if (key == 'presupuestos') {
          await db.delete(
            'presupuesto_servicios',
            where: 'presupuesto_id = ?',
            whereArgs: [id],
          );
        }
        if (key == 'eventos') {
          await db.delete(
            'eventos_servicios',
            where: 'evento_id = ?',
            whereArgs: [id],
          );
        }

        // 2. Encolar eliminación para sincronizar con la nube
        await SyncQueue.enqueue(
          tabla: tabla,
          operacion: SyncOperation.delete,
          registroId: id,
          payload: {},
        );
      }
    }

    return contratosARecalcular;
  }

  Future<void> _eliminarFilaSync(String tabla, String id) async {
    final db = await LocalDatabase.instance;
    await db.delete(tabla, where: 'id = ?', whereArgs: [id]);
    await SyncQueue.enqueue(
      tabla: tabla,
      operacion: SyncOperation.delete,
      registroId: id,
      payload: {},
    );
  }

  /// Borra líneas, pagos y cabecera del préstamo (local, remoto y cola).
  Future<void> _eliminarPrestamoAlquilerCascade(String prestamoId) async {
    final db = await LocalDatabase.instance;

    final pagos = await db.query(
      'pagos_prestamo_alquiler',
      where: 'prestamo_id = ?',
      whereArgs: [prestamoId],
    );
    for (final row in pagos) {
      final pid = row['id'].toString();
      await _eliminarFilaSync('pagos_prestamo_alquiler', pid);
    }

    final lineas = await db.query(
      'prestamo_alquiler_lineas',
      where: 'prestamo_id = ?',
      whereArgs: [prestamoId],
    );
    for (final row in lineas) {
      final lid = row['id'].toString();
      await _eliminarFilaSync('prestamo_alquiler_lineas', lid);
    }

    await _eliminarFilaSync('prestamos_alquiler', prestamoId);
  }

  static const Set<String> _tablasMedioPagoCorregible = {
    'pagos_contrato_alumno',
    'transacciones',
    'pagos_prestamo_alquiler',
  };

  /// Búsqueda local de cobros por nombre de alumno/cliente o concepto (mínimo 2 caracteres).
  /// Cada mapa incluye: `tabla`, `id`, `monto`, `medio_pago`, `fecha_pago`, `concepto`, `titulo`, `subtitulo`.
  Future<List<Map<String, dynamic>>> buscarPagosParaCorregirMedio(
    String consulta,
  ) async {
    final q = consulta.trim();
    if (q.length < 2) return [];
    final like = '%$q%';
    final db = await LocalDatabase.instance;

    final masivo = await db.rawQuery(
      '''
SELECT 'pagos_contrato_alumno' AS tabla, p.id AS id,
  p.monto AS monto, p.medio_pago AS medio_pago, p.fecha_pago AS fecha_pago, p.concepto AS concepto,
  ca.nombre_alumno AS titulo, ev.tipo AS subtitulo
FROM pagos_contrato_alumno p
INNER JOIN contratos_alumnos ca ON ca.id = p.contrato_alumno_id
INNER JOIN eventos ev ON ev.id = ca.evento_id
WHERE (ca.nombre_alumno LIKE ? OR IFNULL(p.concepto,'') LIKE ?)
AND COALESCE(p.anulado, 0) = 0
ORDER BY p.fecha_pago DESC LIMIT 80
''',
      [like, like],
    );

    final particular = await db.rawQuery(
      '''
SELECT 'transacciones' AS tabla, t.id AS id,
  t.monto AS monto, t.medio_pago AS medio_pago, t.fecha_pago AS fecha_pago, t.concepto AS concepto,
  c.nombre_completo AS titulo, ev.tipo AS subtitulo
FROM transacciones t
INNER JOIN eventos ev ON ev.id = t.evento_id
INNER JOIN clientes c ON c.id = ev.cliente_id
WHERE (c.nombre_completo LIKE ? OR IFNULL(t.concepto,'') LIKE ?)
AND COALESCE(t.anulado, 0) = 0
ORDER BY t.fecha_pago DESC LIMIT 80
''',
      [like, like],
    );

    final alquiler = await db.rawQuery(
      '''
SELECT 'pagos_prestamo_alquiler' AS tabla, pay.id AS id,
  pay.monto AS monto, pay.medio_pago AS medio_pago, pay.fecha_pago AS fecha_pago, pay.concepto AS concepto,
  c.nombre_completo AS titulo, 'Alquiler ítems' AS subtitulo
FROM pagos_prestamo_alquiler pay
INNER JOIN prestamos_alquiler pr ON pr.id = pay.prestamo_id
INNER JOIN clientes c ON c.id = pr.cliente_id
WHERE (c.nombre_completo LIKE ? OR IFNULL(pay.concepto,'') LIKE ?)
AND COALESCE(pay.anulado, 0) = 0
ORDER BY pay.fecha_pago DESC LIMIT 80
''',
      [like, like],
    );

    final seen = <String>{};
    final merged = <Map<String, dynamic>>[];
    for (final row in [...masivo, ...particular, ...alquiler]) {
      final tabla = row['tabla']?.toString() ?? '';
      final id = row['id']?.toString() ?? '';
      final key = '$tabla|$id';
      if (id.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      merged.add(Map<String, dynamic>.from(row));
    }
    merged.sort((a, b) {
      final fa =
          DateTime.tryParse(a['fecha_pago']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final fb =
          DateTime.tryParse(b['fecha_pago']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return fb.compareTo(fa);
    });
    return merged;
  }

  /// Cambia el medio de pago de varios cobros: todos o ninguno.
  ///
  /// Cada fila hace lo mismo que la corrección de a uno —solo `medio_pago`, sin
  /// tocar montos ni fechas— pero en una transacción: si uno está anulado o no
  /// existe, no se cambia ninguno.
  Future<void> corregirMedioPagoVarios(
    List<({String tabla, String id})> cobros,
    String medioPago,
  ) async {
    final medio = medioPago.toLowerCase().trim();
    if (medio != 'efectivo' && medio != 'transferencia') {
      throw ArgumentError('medio_pago debe ser efectivo o transferencia');
    }
    final unicos = _cobrosUnicos(cobros);
    if (unicos.isEmpty) return;
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      for (final c in unicos) {
        final rows = await txn.query(
          c.tabla,
          where: 'id = ?',
          whereArgs: [c.id],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('No existe el registro en la base local');
        }
        if (((rows.first['anulado'] as num?)?.toInt() ?? 0) != 0) {
          throw StateError(
            unicos.length == 1
                ? 'El cobro está anulado; no se puede cambiar el medio de pago.'
                : 'Uno de los cobros está anulado '
                      '(${rows.first['concepto'] ?? c.id}). No se cambió ninguno.',
          );
        }
        await frenarSiEsDeUnaDevolucion(txn, c.tabla, rows.first,
            que: 'cambiar el medio');
        await txn.update(
          c.tabla,
          {'medio_pago': medio},
          where: 'id = ?',
          whereArgs: [c.id],
        );
        await SyncQueue.enqueue(
          executor: txn,
          tabla: c.tabla,
          operacion: SyncOperation.update,
          registroId: c.id,
          payload: {'id': c.id, 'medio_pago': medio},
        );
      }
    });
  }

  /// Una devolución (6.9.13) y un cobro ya devuelto no se anulan ni se les
  /// cambia la fecha o el medio: la devolución está atada a ese cobro y a su
  /// caja, y la cuenta de la familia quedaría mal. Tira con el porqué.
  static Future<void> frenarSiEsDeUnaDevolucion(
    DatabaseExecutor db,
    String tabla,
    Map<String, Object?> filaVista, {
    required String que,
  }) async {
    if (tabla != 'pagos_contrato_alumno') return;
    // Una fila que vino de otra consulta puede no traer todo (las líneas del
    // mismo cobro no traen el alumno): se relee entera.
    var fila = filaVista;
    if (fila['contrato_alumno_id'] == null ||
        fila['fecha_pago'] == null ||
        fila['concepto'] == null) {
      final entera = await db.query(
        tabla,
        where: 'id = ?',
        whereArgs: [fila['id']],
        limit: 1,
      );
      if (entera.isNotEmpty) fila = entera.first;
    }
    if (DevolucionEnLaCaja.esDevolucion(fila['concepto']?.toString())) {
      throw StateError(
        'Es una devolución: no se le puede $que. Queda en el Estado de cuenta '
        'con su comprobante.',
      );
    }
    // Aunque la fila de `devoluciones` todavía no haya bajado de la otra PC, el
    // renglón en negativo ya dice qué cobro devolvió: lleva su fecha, su caja
    // y su clase (mesa o sillas). Una línea de la base nunca se devuelve.
    final concepto = (fila['concepto']?.toString() ?? '').toLowerCase();
    final clase = concepto.contains('mesa')
        ? 'Devolución Mesa%'
        : concepto.contains('silla')
            ? 'Devolución Silla%'
            : null;
    final enNegativo = clase == null
        ? const <Map<String, Object?>>[]
        : await db.rawQuery(
            'SELECT 1 FROM pagos_contrato_alumno '
            'WHERE contrato_alumno_id = ? AND COALESCE(anulado, 0) = 0 '
            'AND concepto LIKE ? AND fecha_pago = ? '
            "AND COALESCE(sesion_caja_id, '') = ? LIMIT 1",
            [
              fila['contrato_alumno_id'],
              clase,
              fila['fecha_pago'],
              fila['sesion_caja_id']?.toString() ?? '',
            ],
          );
    if (enNegativo.isNotEmpty) {
      throw StateError(
        'De este cobro ya se devolvió plata (${fila['concepto'] ?? 'cobro'}): '
        'no se le puede $que.',
      );
    }
    try {
      final devuelto = await db.query(
        'devoluciones',
        columns: ['id'],
        where: 'pago_id = ?',
        whereArgs: [fila['id']],
        limit: 1,
      );
      if (devuelto.isNotEmpty) {
        throw StateError(
          'De este cobro ya se devolvió plata (${fila['concepto'] ?? 'cobro'}): '
          'no se le puede $que.',
        );
      }
    } on DatabaseException catch (e) {
      // Una base sin la tabla (no migró): no hay devoluciones.
      if (!e.toString().contains('no such table')) rethrow;
    }
  }

  /// Sin repetidos y solo de las tablas que se pueden corregir.
  List<({String tabla, String id})> _cobrosUnicos(
    List<({String tabla, String id})> cobros,
  ) {
    for (final c in cobros) {
      if (!_tablasMedioPagoCorregible.contains(c.tabla)) {
        throw ArgumentError('Tabla no permitida: ${c.tabla}');
      }
    }
    return {for (final c in cobros) '${c.tabla}|${c.id}': c}.values.toList();
  }

  /// Cambia la fecha de un cobro y encola sync. Dos reglas (7-nov-2026):
  /// - **Todo el cobro junto:** en un masivo, las otras líneas del mismo cobro
  ///   ([lineasDelMismoCobro]: la cuota, la mesa, el interés de mora) cambian con
  ///   [id]. Antes cambiaba solo la tildada y el cobro quedaba partido en dos días.
  /// - **Si el día nuevo no es el de su caja y la caja sigue abierta, el cobro sale
  ///   de ella** (`sesion_caja_id` en null): esa plata no entró ese día
  ///   ([cajaTrasCambioDeFecha]). Una caja cerrada no se toca.
  ///
  /// Devuelve qué pasó con la caja, cuántas líneas cambiaron y el alumno (para
  /// revisarle la mora en el momento: se calcula con la fecha de los pagos).
  Future<({CajaTrasCambioDeFecha caja, int lineas, String? contratoId})>
      actualizarFechaPagoRegistro({
    required String tabla,
    required String id,
    required DateTime nuevaFecha,
    DateTime Function()? reloj,
  }) async {
    if (!_tablasMedioPagoCorregible.contains(tabla)) {
      throw ArgumentError('Tabla no permitida: $tabla');
    }
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      tabla,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('No existe el registro en la base local');
    }
    if (((rows.first['anulado'] as num?)?.toInt() ?? 0) != 0) {
      throw StateError('El cobro está anulado; no se puede cambiar la fecha.');
    }
    await frenarSiEsDeUnaDevolucion(db, tabla, rows.first,
        que: 'cambiar la fecha');
    final esMasivo = tabla == 'pagos_contrato_alumno';
    // Antes de cambiar nada: después la tildada ya no está a la misma hora.
    final hermanas = esMasivo ? await lineasDelMismoCobro(id) : const <Map<String, dynamic>>[];
    // Las otras líneas del mismo cobro cambian con esta: si alguna ya se
    // devolvió (6.9.13), tampoco.
    for (final h in hermanas) {
      await frenarSiEsDeUnaDevolucion(db, tabla, h, que: 'cambiar la fecha');
    }
    final ahora = (reloj ?? DateTime.now)();

    // Las líneas de un mismo cobro comparten la caja (`esDelMismoCobro`): lo que
    // le pasa a la tildada les pasa a todas.
    var resultado = CajaTrasCambioDeFecha.igual;
    var lineas = 0;
    await db.transaction((txn) async {
      resultado = await _cambiarFechaDeUnaLinea(txn, tabla, rows.first, nuevaFecha, ahora);
      lineas = 1;
      for (final h in hermanas) {
        final fila = await txn.query(tabla, where: 'id = ?', whereArgs: [h['id']], limit: 1);
        // Anulada mientras tanto (bajó de la otra PC): no se toca ni se cuenta.
        if (fila.isEmpty || ((fila.first['anulado'] as num?)?.toInt() ?? 0) != 0) continue;
        await _cambiarFechaDeUnaLinea(txn, tabla, fila.first, nuevaFecha, ahora);
        lineas++;
      }
    });
    return (
      caja: resultado,
      lineas: lineas,
      contratoId: esMasivo ? rows.first['contrato_alumno_id']?.toString() : null,
    );
  }

  /// Una línea: la fecha nueva y, si va a otro día con su caja abierta, sin caja.
  Future<CajaTrasCambioDeFecha> _cambiarFechaDeUnaLinea(
    DatabaseExecutor db,
    String tabla,
    Map<String, Object?> fila,
    DateTime nuevaFecha,
    DateTime ahora,
  ) async {
    final id = fila['id'].toString();
    final isoDate = nuevaFecha.toUtc().toIso8601String();

    // La caja de la línea (si tiene), para saber si el día nuevo es el suyo.
    final sesionId = fila['sesion_caja_id']?.toString().trim() ?? '';
    ({DateTime abiertaAt, DateTime? cerradaAt})? caja;
    if (sesionId.isNotEmpty) {
      final sesiones = await db.query(
        'sesiones_caja',
        columns: ['abierta_at', 'cerrada_at'],
        where: 'id = ?',
        whereArgs: [sesionId],
        limit: 1,
      );
      final abierta = sesiones.isEmpty
          ? null
          : DateTime.tryParse(sesiones.first['abierta_at']?.toString() ?? '');
      if (abierta != null) {
        caja = (
          abiertaAt: abierta,
          cerradaAt: DateTime.tryParse(sesiones.first['cerrada_at']?.toString() ?? ''),
        );
      }
    }
    final resultado = cajaTrasCambioDeFecha(nuevaFecha: nuevaFecha, caja: caja, ahora: ahora);
    final sale = resultado == CajaTrasCambioDeFecha.salioDeLaCaja;

    await db.update(
      tabla,
      {'fecha_pago': isoDate, if (sale) 'sesion_caja_id': null},
      where: 'id = ?',
      whereArgs: [id],
    );
    await SyncQueue.enqueue(
      executor: db,
      tabla: tabla,
      operacion: SyncOperation.update,
      registroId: id,
      payload: {'id': id, 'fecha_pago': isoDate, if (sale) 'sesion_caja_id': null},
    );
    return resultado;
  }

  /// Marca el cobro como anulado (no borra la fila). Excluye el monto de saldos y reportes.
  /// Devuelve el `contrato_alumno_id` si [tabla] es masivos, para llamar a [ContratosRepository.recalcularProgresoContrato].
  Future<String?> anularPagoConMotivo({
    required String tabla,
    required String id,
    required String motivo,
  }) async {
    final contratos =
        await anularPagosConMotivo([(tabla: tabla, id: id)], motivo);
    return contratos.isEmpty ? null : contratos.first;
  }

  /// Anula varios cobros de una vez: todos o ninguno.
  ///
  /// Cada fila hace exactamente lo que hacía la anulación de a uno —`anulado`,
  /// motivo y fecha, más su encolado; nada se borra— y el `tracked` de mora se
  /// recalcula una vez por contrato, cuando entre lo anulado hay interés de mora.
  /// Si un cobro ya estaba anulado o no existe, no se anula ninguno.
  ///
  /// Devuelve los contratos de alumnos tocados, para que el llamador los
  /// recalcule con `ContratosRepository.recalcularProgresoContrato` una sola vez
  /// cada uno.
  Future<Set<String>> anularPagosConMotivo(
    List<({String tabla, String id})> cobros,
    String motivo,
  ) async {
    final m = motivo.trim();
    if (m.length < 8) {
      throw ArgumentError('Describí el motivo con al menos 8 caracteres.');
    }
    final unicos = _cobrosUnicos(cobros);
    if (unicos.isEmpty) return {};
    final db = await LocalDatabase.instance;
    final contratos = <String>{};
    final contratosConMora = <String>{};

    await db.transaction((txn) async {
      final now = ArTime.nowUtcIso();
      for (final c in unicos) {
        final rows = await txn.query(
          c.tabla,
          where: 'id = ?',
          whereArgs: [c.id],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('No existe el registro en la base local');
        }
        final row = rows.first;
        if (((row['anulado'] as num?)?.toInt() ?? 0) != 0) {
          throw StateError(
            unicos.length == 1
                ? 'Este cobro ya fue anulado.'
                : 'Uno de los cobros ya estaba anulado '
                      '(${row['concepto'] ?? c.id}). No se anuló ninguno.',
          );
        }
        await frenarSiEsDeUnaDevolucion(txn, c.tabla, row, que: 'anular');
        final updates = <String, dynamic>{
          'anulado': 1,
          'motivo_anulacion': m,
          'fecha_anulacion': now,
        };
        await txn.update(c.tabla, updates, where: 'id = ?', whereArgs: [c.id]);
        await SyncQueue.enqueue(
          executor: txn,
          tabla: c.tabla,
          operacion: SyncOperation.update,
          registroId: c.id,
          payload: {'id': c.id, ...updates},
        );
        if (c.tabla != 'pagos_contrato_alumno') continue;
        final cid = row['contrato_alumno_id']?.toString();
        if (cid == null || cid.isEmpty) continue;
        contratos.add(cid);
        final lk = (row['line_kind'] as String?)?.trim();
        final concepto = row['concepto'] as String? ?? '';
        if (lk == kLineKindInteresMora ||
            esPagoInteresMoraPorConcepto(concepto)) {
          contratosConMora.add(cid);
        }
      }

      // Con todo lo de este lote ya anulado: el tracked sale del historial que
      // queda, igual que en la anulación de a uno.
      for (final cid in contratosConMora) {
        final cRows = await txn.query(
          'contratos_alumnos',
          where: 'id = ?',
          whereArgs: [cid],
          limit: 1,
        );
        if (cRows.isEmpty) continue;
        final contrato = ContratoAlumno.fromJson(cRows.first);
        final pagos = await txn.query(
          'pagos_contrato_alumno',
          where: 'contrato_alumno_id = ?',
          whereArgs: [cid],
        );
        final objetivo = MoraTrackedRecovery.objetivoDesdeHistorial(
          contrato: contrato,
          pagos: pagos,
        );
        // Si el cobro anulado era el que había dado la eximición, se va con él
        // (un perdón no se toca). Antes quedaba: ACEBO, CESAR
        // siguió eximido hasta el 30/09 con su único cobro de mora anulado.
        final exencion = MoraTrackedRecovery.exencionDeCobroAnulado(
          contrato: contrato,
          pagos: pagos,
        );
        final exencionCambios = exencion == null
            ? const <String, Object?>{}
            : {
                'mora_exenta_hasta': exencion.hasta == null
                    ? null
                    : '${exencion.hasta!.year.toString().padLeft(4, '0')}-'
                          '${exencion.hasta!.month.toString().padLeft(2, '0')}-'
                          '${exencion.hasta!.day.toString().padLeft(2, '0')}',
                'mora_exencion_reinicia': exencion.reinicia ? 1 : 0,
              };
        await txn.update(
          'contratos_alumnos',
          {
            'mora_pendiente_tracked': objetivo.tracked,
            'mora_cobrada_offset': objetivo.offset,
            ...exencionCambios,
            'updated_at': ArTime.nowUtcIso(),
          },
          where: 'id = ?',
          whereArgs: [cid],
        );
        await SyncQueue.enqueue(
          executor: txn,
          tabla: 'contratos_alumnos',
          operacion: SyncOperation.update,
          registroId: cid,
          payload: {
            'id': cid,
            'mora_pendiente_tracked': objetivo.tracked,
            'mora_cobrada_offset': objetivo.offset,
            ...exencionCambios,
          },
        );
      }
    });
    return contratos;
  }

  /// Las otras líneas del mismo cobro que [pagoId]: un cobro de plan con mora
  /// guarda 4 o 5 filas, y anular solo una deja el cobro a medias.
  ///
  /// Mismo contrato, misma sesión de caja y dentro de `kVentanaCobro` (ver
  /// [esDelMismoCobro]): la misma idea de "un cobro" que usan la caja y la
  /// reimpresión de recibos. Devuelve filas con la forma de
  /// [buscarPagosParaCorregirMedio], sin [pagoId] ni lo ya anulado.
  Future<List<Map<String, dynamic>>> lineasDelMismoCobro(String pagoId) async {
    final db = await LocalDatabase.instance;
    final base = await db.query(
      'pagos_contrato_alumno',
      columns: ['id', 'contrato_alumno_id', 'sesion_caja_id', 'fecha_pago'],
      where: 'id = ?',
      whereArgs: [pagoId],
      limit: 1,
    );
    if (base.isEmpty) return [];
    final cid = base.first['contrato_alumno_id']?.toString();
    if (cid == null || cid.isEmpty) return [];
    final candidatas = await db.rawQuery(
      '''
SELECT 'pagos_contrato_alumno' AS tabla, p.id AS id,
  p.monto AS monto, p.medio_pago AS medio_pago, p.fecha_pago AS fecha_pago, p.concepto AS concepto,
  p.sesion_caja_id AS sesion_caja_id,
  ca.nombre_alumno AS titulo, ev.tipo AS subtitulo
FROM pagos_contrato_alumno p
INNER JOIN contratos_alumnos ca ON ca.id = p.contrato_alumno_id
INNER JOIN eventos ev ON ev.id = ca.evento_id
WHERE p.contrato_alumno_id = ? AND p.id <> ? AND COALESCE(p.anulado, 0) = 0
''',
      [cid, pagoId],
    );
    return [
      for (final r in candidatas)
        if (esDelMismoCobro(base.first, r)) Map<String, dynamic>.from(r),
    ];
  }
}

final finanzasRepositoryProvider = Provider<FinanzasRepository>((ref) {
  return FinanzasRepository(
    ref.watch(supabaseProvider),
    ref.watch(connectivityServiceProvider),
    ref.watch(syncEngineProvider),
  );
});
