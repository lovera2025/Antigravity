import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../main.dart';
import '../../../models/contrato_alumno.dart';
import '../../../models/sorteo_mesas_registro.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/sync_engine.dart';
import '../../../core/utils/ar_time.dart';
import '../../../core/utils/pago_interes_mora.dart';
import '../../../core/utils/uuid_utils.dart';
import '../services/mesas_extra_utils.dart';
import '../services/cobro_abono_acumulado.dart';
import '../services/mora_cuota_calculator.dart';
import '../services/mora_tracked_recovery.dart';
import '../../../models/mesa_extra_item.dart';
import '../../../models/movimiento_mesas.dart';
import '../../../models/devolucion.dart';
import '../../../models/plano_evento.dart';
import '../../plano/repositories/mesas_movimientos_repository.dart';
import '../services/sacar_mesas.dart';
import 'devoluciones_repository.dart';
import '../../plano/repositories/planos_evento_repository.dart';
import 'sorteos_mesas_repository.dart';

/// Repositorio de Contratos de Alumnos (Eventos Masivos) ÔÇö Offline-First.
/// Una línea de un cobro, tal como la arma el modal de cobro masivo.
///
/// Existe para que [ContratosRepository.registrarPagosLote] reciba el cobro
/// entero de una vez y pueda escribirlo en una sola transacción.
class PagoLoteLinea {
  final double monto;
  final String concepto;
  final double? montoADescontarDeSaldo;
  final double descuentoPorcentaje;
  final int cuotasLiquidadas;
  final String? medioPago;
  final String? lineKind;

  /// Marca que el tracked de mora lo maneja quien arma el lote. Ver
  /// [ContratosRepository.registrarPago].
  final double? moraPendienteAntesDeLote;

  const PagoLoteLinea({
    required this.monto,
    required this.concepto,
    this.montoADescontarDeSaldo,
    this.descuentoPorcentaje = 0,
    this.cuotasLiquidadas = 1,
    this.medioPago,
    this.lineKind,
    this.moraPendienteAntesDeLote,
  });
}

/// Saca de la PC los pagos de un alumno que en la nube ya no están, y dice
/// cuántos sacó. En la app es `SyncEngine.revisarPagosDelAlumno`.
typedef RevisarPagosEnLaNube = Future<int> Function(
  String contratoId,
  bool rehacerCuenta,
);

class ContratosRepository {
  final SupabaseClient _supabase;
  final ConnectivityService _connectivity;

  /// Sin esto (el motor de sincronización lo arma sin él), no se consulta la
  /// nube antes de leer o rehacer la cuenta de un alumno.
  final RevisarPagosEnLaNube? _revisarPagosEnLaNube;

  ContratosRepository(
    this._supabase,
    this._connectivity, {
    RevisarPagosEnLaNube? revisarPagosEnLaNube,
  }) : _revisarPagosEnLaNube = revisarPagosEnLaNube;

  /// Saca de esta PC los pagos del alumno que se borraron en otra PC, y rehace
  /// su cuenta si sacó alguno. Devuelve cuántos sacó.
  ///
  /// Lo llaman las pantallas que muestran los pagos de un alumno **antes** de
  /// leer su ficha, así el saldo que muestran ya es el bueno. Sin internet no
  /// hace nada y no demora nada. Nunca tira.
  Future<int> revisarPagosEnLaNube(String contratoId) async {
    final revisar = _revisarPagosEnLaNube;
    if (revisar == null) return 0;
    try {
      return await revisar(contratoId, true);
    } catch (e) {
      debugPrint('⚠️ Revisando los pagos de $contratoId en la nube: $e');
      return 0;
    }
  }

  /// Suma mora cobrada (no anulada) dentro de una transacci├│n, **antes** de insertar un nuevo pago.
  Future<double> _sumMoraCobradaHistorialTxn(
    dynamic txn,
    String contratoId,
  ) async {
    final rows = await txn.query(
      'pagos_contrato_alumno',
      columns: ['monto', 'line_kind', 'concepto', 'anulado'],
      where: 'contrato_alumno_id = ?',
      whereArgs: [contratoId],
    );
    double s = 0;
    for (final p in rows) {
      if (((p['anulado'] as num?)?.toInt() ?? 0) != 0) continue;
      final lk = (p['line_kind'] as String?)?.trim();
      final concepto = p['concepto'] as String? ?? '';
      if (lk == kLineKindInteresMora ||
          esPagoInteresMoraPorConcepto(concepto)) {
        s += (p['monto'] as num).toDouble();
      }
    }
    return double.parse(s.toStringAsFixed(2));
  }

  // ÔöÇÔöÇ LECTURA ÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇ

  /// Obtiene todos los contratos de un evento.
  Future<List<ContratoAlumno>> getByEvento(String eventoId) async {
    final db = await LocalDatabase.instance;
    final rows = await db.query('contratos_alumnos',
      where: 'evento_id = ?',
      whereArgs: [eventoId],
      orderBy: 'nombre_alumno COLLATE NOCASE ASC',
    );

    return rows.map(_fromLocalRow).toList();
  }

  /// Contrato por id — lectura fresca desde SQLite (local-first).
  Future<ContratoAlumno?> getContratoById(String id) async {
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      'contratos_alumnos',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromLocalRow(rows.first);
  }

  // ÔöÇÔöÇ ESCRITURA

  /// Registra un nuevo contrato de alumno.
  Future<String> registrarContrato(ContratoAlumno contrato) async {
    final db = await LocalDatabase.instance;
    final data = _toLocalRow(contrato);
    
    // Validaci├│n de seguridad (NotNull en Supabase)
    if (contrato.eventoId.isEmpty || contrato.eventoId == 'null') {
      throw Exception('INTENTO_REGISTRO_CORRUPTO: El evento_id est├í vac├¡o o es inv├ílido.');
    }

    await db.insert('contratos_alumnos', data, conflictAlgorithm: ConflictAlgorithm.replace);
    await SyncQueue.enqueue(
      tabla: 'contratos_alumnos',
      operacion: SyncOperation.insert,
      registroId: contrato.id,
      payload: contrato.toRemotePayload(),
    );

    return contrato.id;
  }

  /// Actualiza un contrato (ej: dar de baja o editar datos).
  Future<void> actualizarContrato(String id, Map<String, dynamic> updates) async {
    final db = await LocalDatabase.instance;
    await _actualizarContratoEn(db, id, updates);
  }

  /// Núcleo de [actualizarContrato] que acepta el ejecutor.
  ///
  /// Con una transacción como [exec], el update del contrato y su encolado de
  /// sync se confirman —o se caen— junto con el resto del lote. Lo usa
  /// [registrarPagosLote]; el resto de la app sigue entrando por
  /// [actualizarContrato], que es esto mismo sobre la base suelta.
  Future<void> _actualizarContratoEn(
    DatabaseExecutor exec,
    String id,
    Map<String, dynamic> updates,
  ) async {

    // Serializar arr├®glos para DB Local
    final localUpdates = Map<String, dynamic>.from(updates);
    if (localUpdates.containsKey('nombres_acompanantes') && localUpdates['nombres_acompanantes'] is List) {
      localUpdates['nombres_acompanantes'] = jsonEncode(localUpdates['nombres_acompanantes']);
    }
    if (localUpdates.containsKey('nombres_acompa├▒antes') && localUpdates['nombres_acompa├▒antes'] is List) {
      localUpdates['nombres_acompanantes'] = jsonEncode(localUpdates['nombres_acompa├▒antes']);
      localUpdates.remove('nombres_acompa├▒antes');
    }
    // SQLite FFI no acepta bool en bindings; la columna es INTEGER.
    if (localUpdates.containsKey('contrato_firmado')) {
      final v = localUpdates['contrato_firmado'];
      if (v is bool) {
        localUpdates['contrato_firmado'] = v ? 1 : 0;
      }
    }
    if (localUpdates.containsKey('mesas_extra_estado')) {
      localUpdates['mesas_extra_estado'] =
          _encodeMesasEstadoLocal(localUpdates['mesas_extra_estado']);
    }

    await exec.update('contratos_alumnos', localUpdates, where: 'id = ?', whereArgs: [id]);

    final remotePayload = Map<String, dynamic>.from(updates);
    if (remotePayload.containsKey('mesas_extra_estado')) {
      final raw = remotePayload['mesas_extra_estado'];
      if (raw is String) {
        try {
          remotePayload['mesas_extra_estado'] = jsonDecode(raw);
        } catch (_) {}
      }
    }
    await SyncQueue.enqueue(
      executor: exec,
      tabla: 'contratos_alumnos',
      operacion: SyncOperation.update,
      registroId: id,
      payload: ContratoAlumno.payloadForRemote({'id': id, ...remotePayload}),
    );
  }

  /// Actualiza solo `contrato_firmado` para muchos contratos en una transacci├│n local
  /// y encola sync por registro (misma sem├íntica que [actualizarContrato]).
  Future<void> actualizarContratoFirmadoBulk(Map<String, bool> cambiosPorId) async {
    if (cambiosPorId.isEmpty) return;
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      for (final e in cambiosPorId.entries) {
        await txn.update(
          'contratos_alumnos',
          {'contrato_firmado': e.value ? 1 : 0},
          where: 'id = ?',
          whereArgs: [e.key],
        );
        await SyncQueue.enqueue(
          executor: txn,
          tabla: 'contratos_alumnos',
          operacion: SyncOperation.update,
          registroId: e.key,
          payload: {'id': e.key, 'contrato_firmado': e.value},
        );
      }
    });
  }

  /// Escribe el número de mesa de muchos alumnos en **una sola transacción**:
  /// o queda el salón entero, o nada. Solo toca `numero_mesa` (null = sin
  /// mesa), con el mismo encolado de sync que [actualizarContrato]. Lo usan el
  /// sorteo, el deshacer y restaurar.
  ///
  /// [registro] es el renglón de `sorteos_mesas` que deja constancia de quién
  /// y cuándo: va en la misma transacción, así que no pueden quedar números sin
  /// su registro ni un registro sin sus números.
  ///
  /// Con el plano (v73) hay dos más, también en la misma transacción:
  /// [movimiento] es el renglón de `mesas_movimientos` de un cambio de familias
  /// (con su motivo), y [plano] es la fila del plano de la fiesta cuando el
  /// sorteo guarda sus bloques.
  ///
  /// **La principal de cada familia queda primera** (6.9.4): si conserva la
  /// mesa que tenía anotada primero, se escribe adelante aunque el número que
  /// llega venga ordenado de menor a mayor (`MesasExtraUtils.conLaPrincipalDeAntes`).
  /// Es el único lugar por donde pasan el sorteo, mover, intercambiar,
  /// deshacer, restaurar y la mesa que se da sola.
  Future<void> asignarNumerosMesa(
    Map<String, String?> numeroPorContrato, {
    SorteoMesasRegistro? registro,
    MovimientoMesas? movimiento,
    PlanoEvento? plano,
  }) async {
    if (numeroPorContrato.isEmpty) return;
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      for (final e in numeroPorContrato.entries) {
        final filas = await txn.query(
          'contratos_alumnos',
          columns: ['numero_mesa'],
          where: 'id = ?',
          whereArgs: [e.key],
        );
        final antes =
            filas.isEmpty ? null : filas.first['numero_mesa'] as String?;
        await _actualizarContratoEn(txn, e.key, {
          'numero_mesa': MesasExtraUtils.conLaPrincipalDeAntes(antes, e.value),
        });
      }
      if (registro != null) {
        await SorteosMesasRepository.registrarEn(txn, registro);
      }
      if (movimiento != null) {
        await MesasMovimientosRepository.registrarEn(txn, movimiento);
      }
      if (plano != null) {
        await PlanosEventoRepository.guardarEn(txn, plano);
      }
    });
  }

  /// SACAR de "Mesas y sillas del contrato" (6.9.13), en **una sola
  /// transacción**: o queda todo, o nada. Lo llama solo
  /// `sacar_mesas_de_la_app.dart`, después de mirar el modo jefe, bajar lo
  /// último de la otra PC y volver a hacer la cuenta.
  ///
  /// - el N° de mesa sin el número que sale ([SacarDelContrato.mesaQueSale]),
  ///   con la principal primera, y su renglón [movimiento] en
  ///   `mesas_movimientos` para el HISTORIAL;
  /// - la ficha como queda ([datosDeLaFicha], lo que arma
  ///   `datosEdicionAlumno`: sin el N° de mesa, que va aparte);
  /// - **un renglón en negativo de `pagos_contrato_alumno` por cada pedazo**,
  ///   en la caja de su cobro y con su fecha (Finanzas lo resta de aquel día y
  ///   la caja de hoy no cambia); `created_at` es ahora, así se sabe que vino
  ///   después del cierre. **Los cobros no se tocan**;
  /// - una fila de `devoluciones` por pedazo, todas con el mismo acto.
  ///
  /// Devuelve el acto (el id del SACAR Y DEVOLVER), o null si no hubo nada
  /// que devolver. La cuenta del alumno se rehace después
  /// ([recalcularProgresoContrato] y [reconciliarMesasEstadoContrato]).
  Future<String?> sacarDelContrato({
    required SacarDelContrato cambio,
    required String? eventoId,
    required Map<String, dynamic>? datosDeLaFicha,
    required String medio,
    required String motivo,
    required String? hechoPor,
    String? deviceId,
    MovimientoMesas? movimiento,
    DateTime? ahora,

    /// La hora del renglón en negativo de cada caja (id → hora). Para una caja
    /// ya cerrada va un segundo después de su cierre si el reloj de esta PC
    /// estuviera atrasado: así la caja la cuenta siempre "después del cierre"
    /// y queda como cerró.
    Map<String, DateTime> horaPorCaja = const {},
  }) async {
    final antes = cambio.antes;
    if (!cambio.sePuede || antes == null) {
      throw StateError('No se saca: ${cambio.problema}');
    }
    final m = motivo.trim();
    if (cambio.hayQueDevolver && m.length < 8) {
      throw ArgumentError('Describí el motivo con al menos 8 letras.');
    }
    final id = antes.id;
    final cuando = (ahora ?? DateTime.now()).toUtc();
    final now = cuando.toIso8601String();
    final acto = cambio.hayQueDevolver ? UuidUtils.generate() : null;
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      final nuevo = cambio.numeroMesaNuevo;
      if (cambio.mesaQueSale != null && nuevo != null) {
        final filas = await txn.query(
          'contratos_alumnos',
          columns: ['numero_mesa'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        final escrito = filas.isEmpty ? null : filas.first['numero_mesa'] as String?;
        final queda = nuevo.trim().isEmpty
            ? null
            : MesasExtraUtils.conLaPrincipalDeAntes(escrito, nuevo);
        await _actualizarContratoEn(txn, id, {'numero_mesa': queda});
        if (movimiento != null) {
          await MesasMovimientosRepository.registrarEn(txn, movimiento);
        }
      }
      final datos = datosDeLaFicha;
      if (datos != null && datos.isNotEmpty) {
        await _actualizarContratoEn(
          txn,
          id,
          Map<String, dynamic>.from(datos)..remove('numero_mesa'),
        );
      }
      if (acto == null) return;
      final filas = <Devolucion>[];
      for (final p in cambio.pedazos) {
        final renglonId = UuidUtils.generate();
        final renglon = <String, dynamic>{
          'id': renglonId,
          'contrato_alumno_id': id,
          'monto': -p.monto,
          'monto_gross': -p.gross,
          'descuento_porcentaje': 0.0,
          'concepto': p.concepto,
          'fecha_pago': p.fechaCobro.isEmpty ? now : p.fechaCobro,
          'created_at':
              horaPorCaja[p.sesionCajaId]?.toUtc().toIso8601String() ?? now,
          'updated_at': now,
          'medio_pago': medio,
          if (p.sesionCajaId != null) 'sesion_caja_id': p.sesionCajaId,
        };
        await txn.insert('pagos_contrato_alumno', renglon);
        await SyncQueue.enqueue(
          executor: txn,
          tabla: 'pagos_contrato_alumno',
          operacion: SyncOperation.insert,
          registroId: renglonId,
          payload: renglon,
        );
        filas.add(Devolucion(
          id: UuidUtils.generate(),
          acto: acto,
          eventoId: eventoId,
          contratoAlumnoId: id,
          que: cambio.que == QueSeSaca.sillas
              ? Devolucion.queSillas
              : Devolucion.queMesa,
          mesa: cambio.mesaQueSale,
          cantidad: cambio.cantidad,
          monto: p.monto,
          montoGross: p.gross,
          medioPago: medio,
          sesionCajaId: p.sesionCajaId,
          pagoId: p.pagoId,
          renglonId: renglonId,
          fechaCobro: p.fechaCobro,
          motivo: m,
          hechoPor: hechoPor,
          deviceId: deviceId,
          createdAt: cuando,
          updatedAt: cuando,
        ));
      }
      await DevolucionesRepository.agregarEn(txn, filas);
    });
    return acto;
  }

  /// Carga los acompañantes y la música que vinieron en el Excel del delegado
  /// (`planilla_delegado.dart`), en **una sola transacción**: o entran todos
  /// los alumnos, o ninguno.
  ///
  /// [datosPorContrato] trae, por alumno, **solo lo que cambia** de
  /// `nombres_acompanantes`, `cantidad_acompanantes` y `musica_elegida`. No se
  /// escribe nada más de su ficha, y por eso no se manda la fila entera: lo que
  /// sube es eso, combinado con lo que ya esperaba en la cola (un pago
  /// pendiente no se pisa). Cualquier otra clave se rechaza.
  Future<void> cargarAcompanantesYMusica(
    Map<String, Map<String, dynamic>> datosPorContrato,
  ) async {
    const permitidas = {
      'nombres_acompanantes',
      'cantidad_acompanantes',
      'musica_elegida',
    };
    for (final datos in datosPorContrato.values) {
      final demas = datos.keys.toSet().difference(permitidas);
      if (demas.isNotEmpty) {
        throw ArgumentError(
          'Del Excel del delegado solo se cargan acompañantes y música, y '
          'vino también: ${demas.join(', ')}',
        );
      }
    }
    if (datosPorContrato.isEmpty) return;
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      for (final e in datosPorContrato.entries) {
        if (e.value.isEmpty) continue;
        await _actualizarContratoEn(txn, e.key, e.value);
      }
    });
  }

  /// Cuántos alumnos del evento tienen en la nube un número de mesa distinto
  /// del de esta PC, sin que acá haya un cambio propio esperando subir. Si da
  /// más de cero, otra PC sorteó (o cambió mesas) y todavía no llegó: sortear
  /// acá encima sería repartir dos veces los mismos números.
  ///
  /// `null` si no se pudo consultar (sin conexión). Solo lectura.
  Future<int?> mesasDeOtraPcSinBajar(String eventoId) async {
    if (eventoId.length != 36) return null;
    if (_connectivity.currentStatus == AppConnectivity.offline) return null;
    try {
      final rows = await _supabase
          .from('contratos_alumnos')
          .select('id, numero_mesa')
          .eq('evento_id', eventoId)
          .timeout(const Duration(seconds: 8));
      final db = await LocalDatabase.instance;
      final locales = {
        for (final r in await db.query(
          'contratos_alumnos',
          columns: ['id', 'numero_mesa'],
          where: 'evento_id = ?',
          whereArgs: [eventoId],
        ))
          r['id'] as String: ((r['numero_mesa'] as String?) ?? '').trim(),
      };
      final pendientes = {
        for (final r in await db.query(
          '_sync_queue',
          columns: ['registro_id'],
          where: 'tabla = ?',
          whereArgs: ['contratos_alumnos'],
        ))
          r['registro_id'] as String,
      };
      var distintos = 0;
      for (final r in rows as List) {
        final id = r['id'] as String;
        if (pendientes.contains(id) || !locales.containsKey(id)) continue;
        final nube = ((r['numero_mesa'] as String?) ?? '').trim();
        if (nube != locales[id]) distintos++;
      }
      return distintos;
    } catch (e) {
      debugPrint('⚠️ No se pudo comparar las mesas con la nube: $e');
      return null;
    }
  }

  /// Elimina un contrato definitivamente de la DB local y encola su eliminación en la nube.
  Future<void> eliminarContratoPermanente(String id) async {
    final db = await LocalDatabase.instance;
    await db.delete('contratos_alumnos', where: 'id = ?', whereArgs: [id]);
    await SyncQueue.enqueue(
      tabla: 'contratos_alumnos',
      operacion: SyncOperation.delete,
      registroId: id,
      payload: {'id': id},
    );
  }

  /// Registra un pago de contrato de alumno.
  /// Retorna el [ContratoAlumno] con saldo actualizado post-transacci├│n.
  Future<ContratoAlumno> registrarPago({
    required String contratoId,
    required double monto,
    required String concepto,
    double? montoADescontarDeSaldo,
    double descuentoPorcentaje = 0,
    int cuotasLiquidadas = 1,
    String? medioPago,
    /// Solo SQLite local; no se env├¡a a Supabase hasta tener columna en nube.
    String? lineKind,
    /// Mora pendiente calculada ANTES de que este mismo recibo avance
    /// cuotas_pagadas. Si se provee, se usa directamente en vez de
    /// recalcular desde el contrato (que ya fue mutado por la l├¡nea base).
    double? moraPendienteAntesDeLote,
    String? sesionCajaId,
  }) async {
    final db = await LocalDatabase.instance;
    await db.transaction((txn) async {
      await _aplicarLineaPagoEn(
        txn,
        contratoId: contratoId,
        monto: monto,
        concepto: concepto,
        montoADescontarDeSaldo: montoADescontarDeSaldo,
        descuentoPorcentaje: descuentoPorcentaje,
        cuotasLiquidadas: cuotasLiquidadas,
        medioPago: medioPago,
        lineKind: lineKind,
        moraPendienteAntesDeLote: moraPendienteAntesDeLote,
        sesionCajaId: sesionCajaId,
      );
    });

    // Retornar contrato actualizado post-transacci├│n
    await recalcularProgresoContrato(contratoId);

    final finalRows = await db.query('contratos_alumnos',
        where: 'id = ?', whereArgs: [contratoId], limit: 1);
    return _fromLocalRow(finalRows.first);
  }

  /// Registra **todas** las líneas de un cobro y el patch del contrato en una
  /// sola transacción.
  ///
  /// Antes el modal hacía un [registrarPago] por línea —cada uno con su propia
  /// transacción— y después dos `actualizarContrato` para la mora y las mesas.
  /// Si algo fallaba en el medio quedaban líneas persistidas, el modal decía
  /// "Reintentá", y como no hay deduplicación en ninguna parte, el reintento las
  /// volvía a insertar: `recalcularProgresoContrato` recalcula el saldo desde
  /// los pagos, así que el alumno terminaba figurando como que pagó el doble.
  ///
  /// Acá o entra todo o no entra nada, encolado de sync incluido: `enqueue`
  /// acepta el ejecutor de la transacción, así que la cola tampoco puede quedar
  /// con la mitad de un cobro.
  ///
  /// [contratoPatch] son las columnas que el modal calcula por afuera (tracked,
  /// offset, exención, estado de mesas). Se aplica **después** de las líneas,
  /// igual que antes, para que gane sobre lo que hayan tocado.
  ///
  /// Devuelve el contrato ya recalculado, o `null` si no existe.
  Future<ContratoAlumno?> registrarPagosLote({
    required String contratoId,
    required List<PagoLoteLinea> lineas,
    Map<String, dynamic> contratoPatch = const {},
    String? sesionCajaId,
  }) async {
    final db = await LocalDatabase.instance;

    await db.transaction((txn) async {
      for (final l in lineas) {
        await _aplicarLineaPagoEn(
          txn,
          contratoId: contratoId,
          monto: l.monto,
          concepto: l.concepto,
          montoADescontarDeSaldo: l.montoADescontarDeSaldo,
          descuentoPorcentaje: l.descuentoPorcentaje,
          cuotasLiquidadas: l.cuotasLiquidadas,
          medioPago: l.medioPago,
          lineKind: l.lineKind,
          moraPendienteAntesDeLote: l.moraPendienteAntesDeLote,
          sesionCajaId: sesionCajaId,
        );
      }
      if (contratoPatch.isNotEmpty) {
        await _actualizarContratoEn(txn, contratoId, contratoPatch);
      }
    });

    // Fuera de la transacción y una sola vez para todo el lote: antes corría
    // una vez por línea (adentro de cada `registrarPago`) más otra al final.
    await recalcularProgresoContrato(contratoId);

    final rows = await db.query(
      'contratos_alumnos',
      where: 'id = ?',
      whereArgs: [contratoId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromLocalRow(rows.first);
  }

  /// Aplica UNA línea de pago dentro de [txn]: inserta el pago, mueve el
  /// contrato según el concepto y encola las dos cosas.
  ///
  /// La comparten [registrarPago] y [registrarPagosLote] para que no puedan
  /// divergir: es exactamente la misma escritura, y lo único que cambia es
  /// cuántas líneas entran en la misma transacción.
  Future<String> _aplicarLineaPagoEn(
    DatabaseExecutor txn, {
    required String contratoId,
    required double monto,
    required String concepto,
    double? montoADescontarDeSaldo,
    double descuentoPorcentaje = 0,
    int cuotasLiquidadas = 1,
    String? medioPago,
    String? lineKind,
    double? moraPendienteAntesDeLote,
    String? sesionCajaId,
  }) async {
    final id = UuidUtils.generate();
    // Sello temporal ESTRICTO del pago (instante UTC preciso). Se muestra en
    // huso America/Argentina/Buenos_Aires v├¡a ArTime.
    final now = ArTime.nowUtcIso();

    final lk = lineKind?.trim();
    final sid = sesionCajaId?.trim();
    final pagoData = <String, dynamic>{
      'id': id,
      'contrato_alumno_id': contratoId,
      'monto': monto,
      'monto_gross': montoADescontarDeSaldo ?? monto,
      'descuento_porcentaje': descuentoPorcentaje,
      'concepto': concepto,
      'fecha_pago': now,
      'created_at': now,
      'updated_at': now,
      'medio_pago': medioPago,
      if (lk != null && lk.isNotEmpty) 'line_kind': lk,
      if (sid != null && sid.isNotEmpty) 'sesion_caja_id': sid,
    };

    {
      final conceptoLower = concepto.toLowerCase();

      final bool esInteres =
          lk == kLineKindInteresMora || esPagoInteresMoraPorConcepto(concepto);

      if (esInteres && moraPendienteAntesDeLote == null) {
        // Solo recibos legacy sin snapshot del modal masivo.
        double pendienteAntes;
        final cRows = await txn.query(
          'contratos_alumnos',
          where: 'id = ?',
          whereArgs: [contratoId],
          limit: 1,
        );
        if (cRows.isNotEmpty) {
          final ca = ContratoAlumno.fromJson(cRows.first);
          final cobradoAntes =
              await _sumMoraCobradaHistorialTxn(txn, contratoId);
          final mora = MoraCuotaCalculator.calcular(ca);
          final formula = (mora.interesAcumulado - cobradoAntes).clamp(
            0.0,
            double.infinity,
          );
          final tracked = double.parse(
            (cRows.first['mora_pendiente_tracked'] ?? 0.0).toString(),
          );
          pendienteAntes = math.max(formula, tracked);
        } else {
          pendienteAntes = 0;
        }
        final nuevoTracked =
            (pendienteAntes - monto).clamp(0.0, double.infinity);
        await txn.update(
          'contratos_alumnos',
          {'mora_pendiente_tracked': nuevoTracked},
          where: 'id = ?',
          whereArgs: [contratoId],
        );
      }

      await txn.insert('pagos_contrato_alumno', pagoData);

      // Cargo canal (operador transferencia): solo ingreso contable,
      // no afecta saldo ni cuotas del alumno.
      final bool esCargoCanal = lk == kLineKindCargoCanal;

      if (esCargoCanal) {
        // Nada que actualizar en el contrato; solo se registra el pago.
      } else if (esInteres) {
        // Ya actualizamos mora_pendiente_tracked; saldo / cuotas no cambian.
      } else if (conceptoLower.contains('base')) {
        // tracked y offset se gestionan desde el modal de cobro
        // (detalle_evento_masivo_screen.dart) que persiste los valores
        // correctos después de confirmar el pago.
        await txn.rawUpdate('''
          UPDATE contratos_alumnos 
          SET saldo_deudor = saldo_deudor - ?, 
              cuotas_pagadas = cuotas_pagadas + ?
          WHERE id = ?
        ''', [montoADescontarDeSaldo ?? monto, cuotasLiquidadas, contratoId]);
      } else if (conceptoLower.contains('mesa')) {
        await txn.rawUpdate('''
          UPDATE contratos_alumnos 
          SET saldo_deudor = saldo_deudor - ?,
              mesa_extra_pagado = mesa_extra_pagado + ?,
              mesa_extra_cuotas_pagadas = mesa_extra_cuotas_pagadas + ?
          WHERE id = ?
        ''', [montoADescontarDeSaldo ?? monto, monto, cuotasLiquidadas, contratoId]);
      } else if (conceptoLower.contains('silla')) {
        await txn.rawUpdate('''
          UPDATE contratos_alumnos 
          SET saldo_deudor = saldo_deudor - ?,
              sillas_extra_pagado = sillas_extra_pagado + ?,
              sillas_extra_cuotas_pagadas = sillas_extra_cuotas_pagadas + ?
          WHERE id = ?
        ''', [montoADescontarDeSaldo ?? monto, monto, cuotasLiquidadas, contratoId]);

      } else {
        await txn.rawUpdate('''
          UPDATE contratos_alumnos 
          SET saldo_deudor = saldo_deudor - ?
          WHERE id = ?
        ''', [monto, contratoId]);
      }
    }

    // Leer los valores actualizados del contrato para sincronizar al cloud.
    // Va con el mismo ejecutor: la transacción ve sus propias escrituras, y así
    // el encolado se confirma o se cae junto con el pago.
    final updatedRows = await txn.query('contratos_alumnos',
        where: 'id = ?', whereArgs: [contratoId], limit: 1);
    if (updatedRows.isNotEmpty) {
      final contratoActualizado = updatedRows.first;
      final contratoUpdates = {
        'saldo_deudor': contratoActualizado['saldo_deudor'],
        'cuotas_pagadas': contratoActualizado['cuotas_pagadas'],
        'mesa_extra_cuotas_pagadas': contratoActualizado['mesa_extra_cuotas_pagadas'],
        'sillas_extra_cuotas_pagadas': contratoActualizado['sillas_extra_cuotas_pagadas'],
        'mesa_extra_pagado': contratoActualizado['mesa_extra_pagado'],
        'sillas_extra_pagado': contratoActualizado['sillas_extra_pagado'],
        'mora_pendiente_tracked': contratoActualizado['mora_pendiente_tracked'] ?? 0.0,
        'mora_cobrada_offset': contratoActualizado['mora_cobrada_offset'] ?? 0.0,
      };

      // Encolar sync del contrato actualizado
      await SyncQueue.enqueue(
        executor: txn,
        tabla: 'contratos_alumnos',
        operacion: SyncOperation.update,
        registroId: contratoId,
        payload: {'id': contratoId, ...contratoUpdates},
      );
    }

    // Encolar sync del pago (sin columnas solo-locales).
    final syncPayload = Map<String, dynamic>.from(pagoData)..remove('line_kind');
    await SyncQueue.enqueue(
      executor: txn,
      tabla: 'pagos_contrato_alumno',
      operacion: SyncOperation.insert,
      registroId: id,
      payload: syncPayload,
    );

    return id;
  }

  /// Recalcula los contadores de cuotas de un contrato basándose en el historial de pagos.
  ///
  /// Con [revisarNube] (lo normal), antes de la cuenta saca los pagos del
  /// alumno que se borraron en otra PC: la cuenta sube a la nube, y con un pago
  /// borrado adentro le pisaba el saldo (ARAUCARIA, VALERIA, 19-oct-2026:
  /// $176.100 en vez de $236.100). Sin internet se hace igual, con lo de la PC.
  /// En false lo usan quien recorre muchos alumnos, para no consultar la nube
  /// por cada uno, y el motor, que ya la consultó.
  Future<void> recalcularProgresoContrato(
    String contratoId, {
    bool revisarNube = true,
  }) async {
    final revisar = _revisarPagosEnLaNube;
    if (revisarNube && revisar != null) {
      try {
        await revisar(contratoId, false);
      } catch (e) {
        debugPrint('⚠️ Revisando los pagos de $contratoId en la nube: $e');
      }
    }

    final db = await LocalDatabase.instance;

    final cRows = await db.query('contratos_alumnos', where: 'id = ?', whereArgs: [contratoId]);
    if (cRows.isEmpty) return;
    final row = cRows.first;
    final contrato = _fromLocalRow(row);

    final pagos = await db.query('pagos_contrato_alumno',
        where: 'contrato_alumno_id = ?', whereArgs: [contratoId]);

    final recalculo = recalcularSaldoDesdePagos(
      montoTotalPactado: contrato.montoTotalPactado,
      totalCuotas: contrato.totalCuotas,
      mesaExtraPrecio: contrato.mesaExtraPrecio,
      sillasExtraPrecioTotal: contrato.sillasExtraPrecioTotal,
      precioUnitarioMesaExtra: contrato.precioUnitarioMesaExtra,
      mesaExtraCuotas: contrato.mesaExtraCuotas,
      mesaExtraCantidad: contrato.mesaExtraCantidad,
      sillasExtraCuotas: contrato.sillasExtraCuotas,
      pagos: pagos,
    );

    final pagadoMesa = recalculo.grossMesa;
    final pagadoSilla = recalculo.grossSillas;
    final saldoReal = recalculo.saldoDeudor;
    final cuotasBaseCount = recalculo.cuotasBase;
    final cuotasMesaCount = recalculo.cuotasMesa;
    final cuotasSillaCount = recalculo.cuotasSillas;

    bool hasChanges = false;
    final currentData = row;

    final finalUpdates = {
      'cuotas_pagadas': cuotasBaseCount,
      'mesa_extra_cuotas_pagadas': cuotasMesaCount,
      'sillas_extra_cuotas_pagadas': cuotasSillaCount,
      'mesa_extra_pagado': pagadoMesa,
      'sillas_extra_pagado': pagadoSilla,
      'saldo_deudor': saldoReal.clamp(0, double.infinity),
    };

    for (final key in finalUpdates.keys) {
      final newVal = finalUpdates[key];
      final oldVal = currentData[key];
      
      if (newVal is num && oldVal is num) {
        if ((newVal.toDouble() - oldVal.toDouble()).abs() > 0.01) {
          hasChanges = true;
          break;
        }
      } else if (newVal != oldVal) {
        hasChanges = true;
        break;
      }
    }

    if (hasChanges) {
      await db.update('contratos_alumnos', finalUpdates, where: 'id = ?', whereArgs: [contratoId]);
      await SyncQueue.enqueue(
        tabla: 'contratos_alumnos',
        operacion: SyncOperation.update,
        registroId: contratoId,
        payload: {'id': contratoId, ...finalUpdates},
      );
    }

    await reconciliarMesasEstadoContrato(contratoId);
  }

  /// Normaliza metadata legacy (cantidad 0 o JSON vacío) sin tocar pagos.
  /// Devuelve cuántos contratos se actualizaron.
  Future<int> reconciliarMesasLegacyPendientesEvento(String eventoId) async {
    final db = await LocalDatabase.instance;
    final rows = await db.query(
      'contratos_alumnos',
      columns: [
        'id',
        'mesa_extra_precio',
        'mesa_extra_cantidad',
        'mesas_extra_estado',
      ],
      where: 'evento_id = ? AND mesa_extra_precio > 0.01',
      whereArgs: [eventoId],
    );
    var actualizados = 0;
    for (final row in rows) {
      final cant = (row['mesa_extra_cantidad'] as num?)?.toInt() ?? 0;
      final estado = row['mesas_extra_estado'] as String?;
      final pendiente =
          cant <= 0 || estado == null || estado.trim().isEmpty;
      if (!pendiente) continue;

      final id = row['id'] as String;
      final antes = await db.query(
        'contratos_alumnos',
        columns: ['mesas_extra_estado', 'mesa_extra_cantidad'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      await reconciliarMesasEstadoContrato(id);
      if (antes.isEmpty) {
        actualizados++;
        continue;
      }
      final despues = await db.query(
        'contratos_alumnos',
        columns: ['mesas_extra_estado', 'mesa_extra_cantidad'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (despues.isEmpty) continue;
      final jsonAntes = antes.first['mesas_extra_estado'] as String? ?? '';
      final jsonDespues = despues.first['mesas_extra_estado'] as String? ?? '';
      final cantAntes = (antes.first['mesa_extra_cantidad'] as num?)?.toInt() ?? 0;
      final cantDespues =
          (despues.first['mesa_extra_cantidad'] as num?)?.toInt() ?? 0;
      if (jsonAntes != jsonDespues || cantAntes != cantDespues) {
        actualizados++;
      }
    }
    return actualizados;
  }

  /// Reconstruye JSON de mesas desde pagos + agregados; repara rótulos legacy si aplica.
  Future<void> reconciliarMesasEstadoContrato(String contratoId) async {
    final db = await LocalDatabase.instance;
    final cRows = await db.query(
      'contratos_alumnos',
      where: 'id = ?',
      whereArgs: [contratoId],
      limit: 1,
    );
    if (cRows.isEmpty) return;
    final row = cRows.first;
    final contrato = _fromLocalRow(row);
    if (contrato.mesaExtraPrecio <= 0.01) return;

    final pagos = await db.query(
      'pagos_contrato_alumno',
      where: 'contrato_alumno_id = ?',
      whereArgs: [contratoId],
    );

    final inferenciaEntregas = MesasExtraUtils.inferirEntregasMesasColapsadas(
      c: contrato,
      pagos: pagos,
    );
    if (inferenciaEntregas != null) {
      for (final r in inferenciaEntregas.renombres) {
        final pagoRows = await db.query(
          'pagos_contrato_alumno',
          where: 'id = ?',
          whereArgs: [r.pagoId],
          limit: 1,
        );
        if (pagoRows.isEmpty) continue;
        final oldConcepto = pagoRows.first['concepto'] as String? ?? '';
        if (oldConcepto == r.conceptoNuevo) continue;
        await db.update(
          'pagos_contrato_alumno',
          {'concepto': r.conceptoNuevo},
          where: 'id = ?',
          whereArgs: [r.pagoId],
        );
        final payload = Map<String, dynamic>.from(pagoRows.first);
        payload['concepto'] = r.conceptoNuevo;
        await SyncQueue.enqueue(
          tabla: 'pagos_contrato_alumno',
          operacion: SyncOperation.update,
          registroId: r.pagoId,
          payload: payload,
        );
      }
    }

    final pagosFrescos = inferenciaEntregas != null
        ? await db.query(
            'pagos_contrato_alumno',
            where: 'contrato_alumno_id = ?',
            whereArgs: [contratoId],
          )
        : pagos;

    final estado = MesasExtraUtils.estadoMesasReconciliado(
      contrato: contrato,
      pagos: pagosFrescos,
    );
    if (estado == null) return;
    final cant = estado.cantidad;
    final mesas = estado.mesas;

    final pagadoTotal = MesasExtraUtils.totalPagado(mesas);
    final cuotasMax = MesasExtraUtils.maxCuotasPagadas(mesas);
    final jsonStr = MesaExtraItem.encodeList(mesas);

    final updates = <String, dynamic>{
      'mesa_extra_cantidad': cant,
      'mesas_extra_estado': jsonStr,
      'mesa_extra_pagado': double.parse(pagadoTotal.toStringAsFixed(2)),
      'mesa_extra_cuotas_pagadas': cuotasMax,
    };

    final oldJson = row['mesas_extra_estado'] as String? ?? '';
    final oldPagado = (row['mesa_extra_pagado'] as num?)?.toDouble() ?? 0.0;
    final oldCuotas = (row['mesa_extra_cuotas_pagadas'] as num?)?.toInt() ?? 0;
    final oldCant = (row['mesa_extra_cantidad'] as num?)?.toInt() ?? 0;

    if (oldJson != jsonStr ||
        (oldPagado - pagadoTotal).abs() > 0.01 ||
        oldCuotas != cuotasMax ||
        oldCant != cant) {
      await db.update(
        'contratos_alumnos',
        updates,
        where: 'id = ?',
        whereArgs: [contratoId],
      );
      await SyncQueue.enqueue(
        tabla: 'contratos_alumnos',
        operacion: SyncOperation.update,
        registroId: contratoId,
        payload: ContratoAlumno.payloadForRemote({
          'id': contratoId,
          ...updates,
          'mesas_extra_estado': mesas.map((e) => e.toJson()).toList(),
        }),
      );
    }
  }

  /// Obtiene todos los pagos del ├║ltimo lote.
  Future<List<Map<String, dynamic>>> getUltimosPagosLote(String contratoId) async {
    final db = await LocalDatabase.instance;
    // Una devolución (6.9.13) no es un cobro: lleva la fecha del que devuelve y,
    // si no, el recibo saldría con los dos.
    const sinDevoluciones = "AND COALESCE(concepto, '') NOT LIKE 'Devoluci%'";
    final ultimo = await db.query(
      'pagos_contrato_alumno',
      where: 'contrato_alumno_id = ? AND (anulado IS NULL OR anulado = 0) '
          '$sinDevoluciones',
      whereArgs: [contratoId],
      orderBy: 'fecha_pago DESC',
      limit: 1,
    );
    if (ultimo.isEmpty) return [];

    final ultimaFechaStr = ultimo.first['fecha_pago'] as String?;
    if (ultimaFechaStr == null) return [ultimo.first];

    final ultimaFecha = DateTime.parse(ultimaFechaStr);
    final umbralInferior = ultimaFecha.subtract(const Duration(seconds: 10)).toIso8601String();

    final lote = await db.query('pagos_contrato_alumno',
        where: 'contrato_alumno_id = ? AND fecha_pago >= ? $sinDevoluciones',
        whereArgs: [contratoId, umbralInferior],
        orderBy: 'fecha_pago ASC');
    return lote;
  }

  /// Obtiene historial de pagos.
  ///
  /// Antes de leerlo saca los pagos que se borraron en otra PC (ver
  /// [revisarPagosEnLaNube]): lo usan la ventana de cobro, el historial, el
  /// estado de cuenta, el recibo y perdonar la mora, y ahí lo que se ve tiene
  /// que ser lo de la nube.
  Future<List<Map<String, dynamic>>> getHistorialPagosAlumno(String contratoId) async {
    await revisarPagosEnLaNube(contratoId);
    final db = await LocalDatabase.instance;
    return await db.query('pagos_contrato_alumno',
        where: 'contrato_alumno_id = ?',
        whereArgs: [contratoId],
        orderBy: 'fecha_pago DESC');
  }

  /// Suma de ingresos registrados como inter├®s por mora (no afectan saldo del plan).
  Future<double> sumMoraCobradaHistorial(String contratoId) async {
    final m = await sumMoraCobradaHistorialPorContratos([contratoId]);
    return m[contratoId] ?? 0.0;
  }

  /// Misma regla que [esPagoInteresMoraPorConcepto] + [kLineKindInteresMora] en SQLite.
  Future<Map<String, double>> sumMoraCobradaHistorialPorContratos(
      List<String> contratoIds) async {
    final out = <String, double>{for (final id in contratoIds) id: 0.0};
    if (contratoIds.isEmpty) return out;
    final db = await LocalDatabase.instance;
    const chunk = 120;
    for (var i = 0; i < contratoIds.length; i += chunk) {
      final end =
          (i + chunk < contratoIds.length) ? i + chunk : contratoIds.length;
      final part = contratoIds.sublist(i, end);
      final ph = part.map((_) => '?').join(',');
      final rows = await db.rawQuery(
        'SELECT * FROM pagos_contrato_alumno WHERE contrato_alumno_id IN ($ph)',
        part,
      );
      for (final p in rows) {
        if (((p['anulado'] as num?)?.toInt() ?? 0) != 0) continue;
        final cid = p['contrato_alumno_id'] as String?;
        if (cid == null) continue;
        final lk = (p['line_kind'] as String?)?.trim();
        final concepto = p['concepto'] as String? ?? '';
        if (lk == kLineKindInteresMora ||
            esPagoInteresMoraPorConcepto(concepto)) {
          out[cid] = (out[cid] ?? 0) + (p['monto'] as num).toDouble();
        }
      }
    }
    return out;
  }

  /// Todos los pagos locales para un conjunto de contratos (p. ej. tab Cobro en Mi Empresa).
  /// Orden: [fecha_pago] ascendente. Trocea la consulta para respetar l├¡mites de variables SQLite.
  Future<List<Map<String, dynamic>>> getPagosForContratoIds(List<String> contratoIds) async {
    if (contratoIds.isEmpty) return [];
    final db = await LocalDatabase.instance;
    const chunk = 200;
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < contratoIds.length; i += chunk) {
      final end = (i + chunk < contratoIds.length) ? i + chunk : contratoIds.length;
      final part = contratoIds.sublist(i, end);
      final ph = part.map((_) => '?').join(',');
      final rows = await db.rawQuery(
        'SELECT * FROM pagos_contrato_alumno WHERE contrato_alumno_id IN ($ph) ORDER BY fecha_pago ASC',
        part,
      );
      out.addAll(rows);
    }
    return out;
  }

  // ÔöÇÔöÇ SYNC & REALTIME ÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇ
  
  // `subscribeToChanges` se retiró el 2026-09-02. Escuchaba `contratos_alumnos`
  // filtrado por evento y `pagos_contrato_alumno` SIN filtro, o sea que un
  // cobro de cualquier evento despertaba a todos los demás. Las dos tablas ya
  // bajan por el aviso entre PCs y la red de seguridad (hasta la 6.3.2, cada
  // 10 segundos), así que era redundante.

  Future<void> _pullByEvento(Database db, String eventoId, {bool prune = false}) async {
    try {
      final response = await _supabase.from('contratos_alumnos')
          .select()
          .eq('evento_id', eventoId);

      final List<dynamic> list = response as List;
      final cloudIds = list.map((r) => r['id'] as String).toSet();

      final pendingRows = await db.query('_sync_queue', 
        columns: ['registro_id'], 
        where: "tabla = 'contratos_alumnos'");
      final pendingIds = pendingRows.map((r) => r['registro_id'] as String).toSet();

      if (prune) {
        final localRows = await db.query('contratos_alumnos', columns: ['id'], where: 'evento_id = ?', whereArgs: [eventoId]);
        final localIds = localRows.map((r) => r['id'] as String).toList();
        final orphans = localIds.where((id) => !cloudIds.contains(id)).toList();

        if (orphans.isNotEmpty) {
          final List<String> toDelete = [];
          for (final id in orphans) {
            final inQueue = await db.query('_sync_queue', where: "tabla = 'contratos_alumnos' AND registro_id = ?", whereArgs: [id]);
            if (inQueue.isEmpty) toDelete.add(id);
          }
          if (toDelete.isNotEmpty) {
            await db.delete('contratos_alumnos', where: "id IN (${toDelete.map((_) => '?').join(',')})", whereArgs: toDelete);
          }
        }
      }

      // Exención local que todavía no subió: `toJson` omite la clave cuando la
      // nube la trae vacía, y el INSERT OR REPLACE la dejaría en el default,
      // borrando el perdón de la única máquina que lo tiene. Mismo criterio
      // que SyncEngine._pullTable: la nube manda, salvo que no traiga nada.
      final localMoraRows = await db.query(
        'contratos_alumnos',
        columns: ['id', 'mora_exenta_hasta', 'mora_exencion_reinicia'],
        where: 'evento_id = ?',
        whereArgs: [eventoId],
      );
      final localExencion = {
        for (final r in localMoraRows)
          r['id'] as String: (
            hasta: (r['mora_exenta_hasta'] as String?)?.trim(),
            reinicia: r['mora_exencion_reinicia'],
          ),
      };

      final batch = db.batch();
      for (final row in list) {
        final id = row['id'] as String;
        if (pendingIds.contains(id)) continue;

        final localRow = _toLocalRow(ContratoAlumno.fromJson(row));
        final cloudExenta = (row['mora_exenta_hasta'] as String?)?.trim();
        if (cloudExenta == null || cloudExenta.isEmpty) {
          final local = localExencion[id];
          final hasta = local?.hasta;
          if (hasta != null && hasta.isNotEmpty) {
            localRow['mora_exenta_hasta'] = hasta;
            localRow['mora_exencion_reinicia'] = local?.reinicia ?? 1;
          }
        }
        batch.insert('contratos_alumnos', localRow,
          conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
      await reconciliarMesasLegacyPendientesEvento(eventoId);
    } catch (e) {
      debugPrint('ÔÜá´©Å Error pull contratos: $e');
    }
  }

  Future<void> _pullPagosByEvento(Database db, String eventoId, {bool prune = false}) async {
    try {
      final contratosRows = await db.query('contratos_alumnos', columns: ['id'], where: 'evento_id = ?', whereArgs: [eventoId]);
      final contratoIds = contratosRows.map((r) => r['id'] as String).toList();

      if (contratoIds.isEmpty) return;

      final response = await _supabase.from('pagos_contrato_alumno')
          .select()
          .inFilter('contrato_alumno_id', contratoIds);

      final List<dynamic> list = response as List;
      final cloudIds = list.map((r) => r['id'] as String).toSet();

      final pendingRows = await db.query('_sync_queue', 
        columns: ['registro_id'], 
        where: "tabla = 'pagos_contrato_alumno'");
      final pendingIds = pendingRows.map((r) => r['registro_id'] as String).toSet();

      if (prune) {
        final localRows = await db.query('pagos_contrato_alumno', 
          columns: ['id'], 
          where: "contrato_alumno_id IN (${contratoIds.map((_) => '?').join(',')})", 
          whereArgs: contratoIds
        );
        final localIds = localRows.map((r) => r['id'] as String).toList();
        final orphans = localIds.where((id) => !cloudIds.contains(id)).toList();

        if (orphans.isNotEmpty) {
          final List<String> toDelete = [];
          for (final id in orphans) {
            final inQueue = await db.query('_sync_queue', where: "tabla = 'pagos_contrato_alumno' AND registro_id = ?", whereArgs: [id]);
            if (inQueue.isEmpty) toDelete.add(id);
          }
          if (toDelete.isNotEmpty) {
            await db.delete('pagos_contrato_alumno', where: "id IN (${toDelete.map((_) => '?').join(',')})", whereArgs: toDelete);
          }
        }
      }

      final batch = db.batch();
      for (final row in list) {
        final id = row['id'] as String;
        if (pendingIds.contains(id)) continue;

        batch.insert('pagos_contrato_alumno', {
          'id': row['id'],
          'contrato_alumno_id': row['contrato_alumno_id'],
          'monto': row['monto'],
          'monto_gross': row['monto_gross'],
          'descuento_porcentaje': row['descuento_porcentaje'],
          'concepto': row['concepto'],
          'fecha_pago': row['fecha_pago'],
          'created_at': row['created_at'],
          'updated_at': row['updated_at'],
          'medio_pago': row['medio_pago'],
          'anulado': row['anulado'] ?? 0,
          'motivo_anulacion': row['motivo_anulacion'],
          'fecha_anulacion': row['fecha_anulacion'],
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    } catch (e) {
      debugPrint('ÔÜá´©Å Error pull pagos: $e');
    }
  }

  // ÔöÇÔöÇ HELPERS ÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇÔöÇ

  ContratoAlumno _fromLocalRow(Map<String, dynamic> row) {
    return ContratoAlumno.fromJson(row);
  }

  Map<String, dynamic> _toLocalRow(ContratoAlumno contrato) {
    final data = contrato.toJson();
    if (data.containsKey('nombres_acompanantes')) {
      data['nombres_acompanantes'] = jsonEncode(data['nombres_acompanantes']);
    }
    if (data.containsKey('contrato_firmado')) {
      data['contrato_firmado'] = (data['contrato_firmado'] == true) ? 1 : 0;
    }
    if (data.containsKey('mesas_extra_estado')) {
      data['mesas_extra_estado'] = _encodeMesasEstadoLocal(data['mesas_extra_estado']);
    }
    return data;
  }

  String? _encodeMesasEstadoLocal(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) return raw;
    if (raw is List) {
      final items = raw.map((e) {
        if (e is MesaExtraItem) return e.toJson();
        if (e is Map) return Map<String, dynamic>.from(e);
        return e;
      }).toList();
      return jsonEncode(items);
    }
    return jsonEncode(raw);
  }

  /// Instituciones de eventos masivos activos (para filtro de perdón).
  Future<List<String>> listarInstitucionesMasivosActivos() async {
    final db = await LocalDatabase.instance;
    final rows = await db.rawQuery('''
      SELECT DISTINCT TRIM(IFNULL(ca.institucion, '')) AS inst
      FROM contratos_alumnos ca
      INNER JOIN eventos ev ON ca.evento_id = ev.id
      WHERE ev.modalidad = 'masivo'
        AND ev.estado IN ('Confirmado', 'Planificacion')
        AND ca.nombre_alumno NOT LIKE '[BAJA]%'
        AND TRIM(IFNULL(ca.institucion, '')) != ''
      ORDER BY inst COLLATE NOCASE ASC
    ''');
    return rows
        .map((r) => (r['inst'] as String?)?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Listado para perdón masivo: misma mora operativa / calendario que la grilla.
  /// [cuotasPagadasExactas] null = todas; si no, filtra `cuotas_pagadas == N`.
  Future<List<MoraPerdonListadoItem>> listarParaPerdonMora({
    required String institucion,
    int? cuotasPagadasExactas,
  }) async {
    final inst = institucion.trim();
    if (inst.isEmpty) return [];

    final db = await LocalDatabase.instance;
    final args = <Object>[inst];
    var sql = '''
      SELECT ca.* FROM contratos_alumnos ca
      INNER JOIN eventos ev ON ca.evento_id = ev.id
      WHERE ev.modalidad = 'masivo'
        AND ev.estado IN ('Confirmado', 'Planificacion')
        AND ca.nombre_alumno NOT LIKE '[BAJA]%'
        AND TRIM(IFNULL(ca.institucion, '')) = ?
    ''';
    if (cuotasPagadasExactas != null) {
      sql += ' AND ca.cuotas_pagadas = ?';
      args.add(cuotasPagadasExactas);
    }
    sql += ' ORDER BY ca.nombre_alumno COLLATE NOCASE ASC';

    final rows = await db.rawQuery(sql, args);
    final contratos = rows.map(_fromLocalRow).toList();
    if (contratos.isEmpty) return [];

    final moraMap = await sumMoraCobradaHistorialPorContratos(
      contratos.map((c) => c.id).toList(),
    );
    final hoy = ArTime.nowAr();
    final out = <MoraPerdonListadoItem>[];

    for (final c in contratos) {
      final hist = moraMap[c.id] ?? 0.0;
      final resumen = MoraCuotaCalculator.calcular(c, hoy);
      final operativa = MoraCuotaCalculator.moraPendienteOperativa(
        contrato: c,
        moraCobradaHistorial: hist,
        ahoraAr: hoy,
      );

      MoraPerdonSimulacion? sim;
      MoraPerdonSimulacion? simSoloTracked;
      if (operativa > 0.01) {
        final fifo = MoraCuotaCalculator.moraCobradaParaFifo(
          moraCobradaHistorial: hist,
          moraCobradaOffset: c.moraCobradaOffset,
        );
        final neto = MoraCuotaCalculator.desglosePendiente(
          MoraCuotaCalculator.calcularDesglose(c, hoy),
          fifo,
        );
        final nums = neto.map((d) => d.numeroCuota).toSet();
        sim = MoraCuotaCalculator.simularPerdonMora(
          contrato: c,
          numerosCuotaSeleccionados: nums,
          moraCobradaHistorial: hist,
          ahoraAr: hoy,
        );
      }
      if (c.moraPendienteTracked > 0.01) {
        simSoloTracked = MoraCuotaCalculator.simularPerdonMora(
          contrato: c,
          numerosCuotaSeleccionados: const {},
          moraCobradaHistorial: hist,
          ahoraAr: hoy,
        );
      }

      out.add(MoraPerdonListadoItem(
        contrato: c,
        moraCobradaHistorial: hist,
        moraOperativa: operativa,
        enMoraCalendario: resumen.enMora,
        simPerdonCompleto: sim,
        simPerdonSoloTracked: simSoloTracked,
      ));
    }
    return out;
  }

  /// Perdón admin (exención ± ficha) con [mora_tracked_ajuste] para que el
  /// recovery post-sync no resucite el remanente. No toca Reg.
  Future<void> aplicarPerdonMora({
    required String contratoId,
    required MoraPerdonSimulacion sim,
  }) async {
    if (sim.montoPerdonado <= 0.01) return;
    await aplicarTrackedDeseado(
      contratoId,
      trackedDeseado: sim.trackedPost,
      extraUpdates: MoraCuotaCalculator.payloadPerdonMora(sim),
    );
  }

  /// Escribe tracked deseado + ajuste = deseado − objetivo_historial.
  /// [contratoParaObjetivo] si el Reg ya cambió en memoria (replay post-Reg).
  Future<void> aplicarTrackedDeseado(
    String contratoId, {
    required double trackedDeseado,
    Map<String, dynamic> extraUpdates = const {},
    ContratoAlumno? contratoParaObjetivo,
  }) async {
    final db = await LocalDatabase.instance;
    final actual = await getContratoById(contratoId);
    if (actual == null) {
      throw StateError('Contrato $contratoId no encontrado');
    }
    final contrato = contratoParaObjetivo ?? actual;
    final ajuste = await _ajusteTrackedDeseadoOn(
      db: db,
      contrato: contrato,
      trackedDeseado: trackedDeseado,
    );
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final updates = <String, dynamic>{
      ...extraUpdates,
      'mora_pendiente_tracked': trackedDeseado,
      'mora_tracked_ajuste': ajuste,
      'updated_at': nowUtc,
    };
    await actualizarContrato(contratoId, updates);
  }

  Future<double> _ajusteTrackedDeseadoOn({
    required DatabaseExecutor db,
    required ContratoAlumno contrato,
    required double trackedDeseado,
  }) async {
    final pagos = await db.query(
      'pagos_contrato_alumno',
      where: 'contrato_alumno_id = ?',
      whereArgs: [contrato.id],
    );
    final objetivo = MoraTrackedRecovery.objetivoDesdeHistorial(
      contrato: contrato,
      pagos: pagos,
    );
    return MoraTrackedRecovery.ajusteParaDeseado(
      objetivo: objetivo.tracked,
      deseado: trackedDeseado,
    );
  }

  /// Aplica perdón de mora en lote (exención; no toca Reg) y encola sync.
  Future<int> perdonarMoraBulk(
    Map<String, MoraPerdonSimulacion> porContratoId,
  ) async {
    if (porContratoId.isEmpty) return 0;

    final db = await LocalDatabase.instance;
    var count = 0;
    final nowUtc = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      for (final e in porContratoId.entries) {
        final sim = e.value;
        if (sim.montoPerdonado <= 0.01) continue;
        final rows = await txn.query(
          'contratos_alumnos',
          where: 'id = ?',
          whereArgs: [e.key],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        final contrato = _fromLocalRow(rows.first);
        final ajuste = await _ajusteTrackedDeseadoOn(
          db: txn,
          contrato: contrato,
          trackedDeseado: sim.trackedPost,
        );
        final payload = {
          ...MoraCuotaCalculator.payloadPerdonMora(sim),
          'mora_tracked_ajuste': ajuste,
        };
        final local = {
          ...payload,
          'updated_at': nowUtc,
        };
        await txn.update(
          'contratos_alumnos',
          local,
          where: 'id = ?',
          whereArgs: [e.key],
        );
        await SyncQueue.enqueue(
          executor: txn,
          tabla: 'contratos_alumnos',
          operacion: SyncOperation.update,
          registroId: e.key,
          payload: ContratoAlumno.payloadForRemote({
            'id': e.key,
            ...payload,
          }),
        );
        count++;
      }
    });

    return count;
  }

  Future<void> forceRefresh(String eventoId) async {
    final db = await LocalDatabase.instance;
    await _pullByEvento(db, eventoId, prune: true);
    await _pullPagosByEvento(db, eventoId, prune: true);
  }

  Future<Map<String, double>> sumMoraCobradaPeriodoPorContratos(
      List<ContratoAlumno> alumnos) async {
    final contratoIds = alumnos.map((e) => e.id).toList();
    final out = <String, double>{for (final id in contratoIds) id: 0.0};
    if (contratoIds.isEmpty) return out;

    final alumnoMap = {for (final a in alumnos) a.id: a};

    final db = await LocalDatabase.instance;
    const chunk = 120;
    for (var i = 0; i < contratoIds.length; i += chunk) {
      final end =
          (i + chunk < contratoIds.length) ? i + chunk : contratoIds.length;
      final part = contratoIds.sublist(i, end);
      final ph = part.map((_) => '?').join(',');
      final rows = await db.rawQuery(
        'SELECT * FROM pagos_contrato_alumno WHERE contrato_alumno_id IN ($ph)',
        part,
      );
      for (final p in rows) {
        if (((p['anulado'] as num?)?.toInt() ?? 0) != 0) continue;
        final cid = p['contrato_alumno_id'] as String?;
        if (cid == null) continue;
        final lk = (p['line_kind'] as String?)?.trim();
        final concepto = p['concepto'] as String? ?? '';

        if (lk == kLineKindInteresMora || esPagoInteresMoraPorConcepto(concepto)) {
          final alumno = alumnoMap[cid];
          if (alumno == null) continue;

          final fp = p['fecha_pago']?.toString();
          if (fp == null) continue;
          final d = DateTime.tryParse(fp);
          if (d == null) continue;

          final res = MoraCuotaCalculator.calcular(alumno);
          final inicioMora = inicioMoraPeriodoVigente(res.fechaVencimientoProximaCuota);

          if (d.isAfter(inicioMora) || d.isAtSameMomentAs(inicioMora)) {
            out[cid] = (out[cid] ?? 0.0) + (p['monto'] as num).toDouble();
          }
        }
      }
    }

    out.forEach((key, val) {
      out[key] = double.parse(val.toStringAsFixed(2));
    });
    return out;
  }

  // `ejecutarAuditoriaInteligente` se retiró el 2026-09-02.
  //
  // Recorría todos los contratos de un evento llamando a
  // `recalcularProgresoContrato`, que recalcula saldo y cuotas desde las filas
  // de `pagos_contrato_alumno` **de la base local** y encola el resultado para
  // subirlo. La premisa era correcta —los pagos son la verdad, los totales un
  // caché— pero la fuente no: si un pago todavía no había bajado de la otra PC,
  // el recálculo concluía que el alumno debía más, pisaba un saldo que estaba
  // bien y publicaba el error a la nube, de donde volvía a la otra máquina.
  //
  // Ya había corrompido saldos antes (ver CONTEXTO_COBRO_PARCIALES_SALDO.md) y
  // el 1-sep-2026 revivió una mora que el jefe había perdonado. Además era el
  // mayor generador de escritura de la base: 66.627 updates de recálculo contra
  // 3.368 pagos realmente registrados.
  //
  // `recalcularProgresoContrato` NO se toca: ahí el mismo cálculo corre sobre
  // un contrato puntual, justo después de una operación que ya persistió sus
  // pagos, y lo usan `registrarPago`, la anulación de cobro y la purga.
  // `MoraTrackedRecovery.reconciliarTodos` muestra cómo debe hacerse un
  // recálculo automático: solo escribe si mejora, y nunca degrada lo que
  // decidió un admin.
}

final contratosRepositoryProvider = Provider<ContratosRepository>((ref) {
  final supabase = ref.watch(supabaseProvider);
  final connectivity = ref.watch(connectivityServiceProvider);
  return ContratosRepository(
    supabase,
    connectivity,
    revisarPagosEnLaNube: (contratoId, rehacerCuenta) => ref
        .read(syncEngineProvider)
        .revisarPagosDelAlumno(contratoId, rehacerCuenta: rehacerCuenta),
  );
});
