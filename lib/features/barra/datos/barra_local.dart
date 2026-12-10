import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/services/respuesta_de_la_nube.dart';
import '../../../core/services/subir_sin_pisar.dart';
import '../../../core/services/instalacion_id.dart';
import '../../../core/utils/uuid_utils.dart';
import '../central/comprobacion_con_la_nube.dart';
import '../central/filas_de_la_red.dart';
import '../cuentas/stock_por_barra.dart';
import 'barra_repositorio.dart';

/// La barra en este equipo — la base de la PC o de la tablet, y la cola de subida.
///
/// Todo lo que escribe va con su entrada en la cola, en la misma transacción: sube
/// solo cuando hay internet. **Nada se borra:** un producto se da de baja, una caja
/// se cierra y una venta se anula con otra fila.
///
/// **Lo que llega de otra caja por la red del salón** ([guardarDeOtroEquipo]) se guarda
/// sin la cola: lo sube el equipo que lo hizo.
///
/// Leer sin las tablas (una base que todavía no migró) no tira: da la lista vacía.
class BarraLocal implements BarraDelJefe, BarraDeLaCaja, BarraDeLaRed, LoDeMisCajas {
  BarraLocal({
    Future<Database> Function()? abrir,
    Future<String?> Function()? equipo,
    DateTime Function()? reloj,
  })  : _abrir = abrir ?? (() => LocalDatabase.instance),
        _equipo = equipo ?? InstalacionId.inicializar,
        _reloj = reloj ?? DateTime.now;

  final Future<Database> Function() _abrir;
  final Future<String?> Function() _equipo;
  final DateTime Function() _reloj;

  Future<List<Map<String, Object?>>> _leer(
    String tabla, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
  }) async {
    try {
      final db = await _abrir();
      return await db.query(tabla, where: where, whereArgs: whereArgs, orderBy: orderBy);
    } catch (e) {
      debugPrint('⚠️ Barra: $tabla sin leer: $e');
      return const [];
    }
  }

  /// Guarda la fila y la encola. En las tablas que suben comparando con la nube
  /// ([tablasSinPisar], 8-dic-2026) la entrada lleva siempre la marca [kSoloSiNoEsta]:
  /// `true` si la armó la app sola (el arranque de una fiesta, lo que le faltaba), que sube
  /// solo si la nube no la tiene; `false` si la guardó una persona. Va siempre porque la cola
  /// mezcla el payload nuevo con el que ya estaba: una edición tiene que borrar la marca.
  Future<void> _guardar(
    DatabaseExecutor db,
    String tabla,
    String id,
    Map<String, dynamic> fila, {
    bool soloSiNoEsta = false,
  }) async {
    await db.insert(tabla, fila, conflictAlgorithm: ConflictAlgorithm.replace);
    await SyncQueue.enqueue(
      executor: db,
      tabla: tabla,
      operacion: SyncOperation.insert,
      registroId: id,
      payload: tablasSinPisar.contains(tabla) ? {...fila, kSoloSiNoEsta: soloSiNoEsta} : fila,
    );
  }

  /// Cuándo nació la fila que ya había: guardar de nuevo no le cambia la fecha.
  Future<String?> _nacio(DatabaseExecutor db, String tabla, String id) async {
    final filas = await db.query(
      tabla,
      columns: ['created_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return filas.isEmpty ? null : filas.first['created_at'] as String?;
  }

  // ── El catálogo y los precios ──────────────────────────────────────────────

  @override
  Future<List<ProductoBarra>> productos({bool conBajas = false}) async => [
        for (final f in await _leer(
          'barra_productos',
          where: conBajas ? null : 'activo = 1',
          orderBy: 'orden, nombre COLLATE NOCASE',
        ))
          ProductoBarra.fromMap(f),
      ];

  @override
  Future<ProductoBarra> guardarProducto(
    ProductoBarra producto, {
    required String quien,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = producto.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_productos', producto.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_productos', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<PrecioBarra>> precios(String eventoId, {bool conBajas = false}) async => [
        for (final f in await _leer(
          'barra_precios',
          where: conBajas ? 'evento_id = ?' : 'evento_id = ? AND activo = 1',
          whereArgs: [eventoId],
          orderBy: 'orden',
        ))
          PrecioBarra.fromMap(f),
      ];

  @override
  Future<List<RecetaBarra>> recetas(String eventoId) async => [
        for (final f in await _leer(
          'barra_recetas',
          where: 'evento_id = ? AND activo = 1',
          whereArgs: [eventoId],
          orderBy: 'producto_id, ingrediente_id',
        ))
          RecetaBarra.fromMap(f),
      ];

  @override
  Future<Set<String>> tragosConReceta(String eventoId) async => {
        for (final f in await _leer('barra_recetas', where: 'evento_id = ?', whereArgs: [eventoId]))
          '${f['producto_id']}',
      };

  @override
  Future<RecetaBarra> guardarReceta(RecetaBarra receta, {required String quien, bool soloSiNoEsta = false}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = receta.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_recetas', receta.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_recetas', sellado.id, sellado.toMap(), soloSiNoEsta: soloSiNoEsta);
      return sellado;
    });
  }

  @override
  Future<List<CostoBarra>> costos(String eventoId) async => [
        for (final f in await _leer(
          'barra_costos',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'producto_id',
        ))
          CostoBarra.fromMap(f),
      ];

  @override
  Future<CostoBarra> guardarCosto(CostoBarra costo, {required String quien, bool soloSiNoEsta = false}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = costo.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_costos', costo.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_costos', sellado.id, sellado.toMap(), soloSiNoEsta: soloSiNoEsta);
      return sellado;
    });
  }

  @override
  Future<Set<String>> fiestasConPrecio() async => {
        for (final f in await _leer(
          'barra_precios',
          where: 'activo = 1',
        ))
          f['evento_id'] as String,
      };

  @override
  Future<int> ventasSinSubir() async {
    try {
      final db = await _abrir();
      final filas = await db.rawQuery(
        "SELECT COUNT(DISTINCT registro_id) AS n FROM _sync_queue WHERE tabla = 'barra_ventas'",
      );
      return (filas.first['n'] as num?)?.toInt() ?? 0;
    } catch (e) {
      // Sin la cuenta no se dice 0 (6-dic-2026): eso era "Todo subido".
      debugPrint('⚠️ Barra: no se pudieron contar las ventas sin subir: $e');
      rethrow;
    }
  }

  @override
  Future<PrecioBarra> guardarPrecio(PrecioBarra precio, {required String quien, bool soloSiNoEsta = false}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = precio.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_precios', precio.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_precios', sellado.id, sellado.toMap(), soloSiNoEsta: soloSiNoEsta);
      return sellado;
    });
  }

  @override
  Future<RecargoBarra?> recargo(String eventoId) async {
    final filas = await _leer(
      'barra_recargos',
      where: 'id = ?',
      whereArgs: [UuidUtils.barraRecargoId(eventoId)],
    );
    return filas.isEmpty ? null : RecargoBarra.fromMap(filas.first);
  }

  @override
  Future<RecargoBarra> guardarRecargo(RecargoBarra recargo, {required String quien, bool soloSiNoEsta = false}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = recargo.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_recargos', recargo.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_recargos', sellado.id, sellado.toMap(), soloSiNoEsta: soloSiNoEsta);
      return sellado;
    });
  }

  // ── El stock del día y los proveedores (v90) ─────────────────────────────

  @override
  Future<List<({String id, DateTime fecha, bool cancelada})>> fiestasConBarra() async {
    try {
      final db = await _abrir();
      final filas = await db.rawQuery(
        'SELECT e.id AS id, e.fecha_evento AS fecha, e.estado AS estado FROM eventos e '
        'WHERE e.id IN (SELECT DISTINCT evento_id FROM barra_precios)',
      );
      return [
        for (final f in filas)
          if (DateTime.tryParse('${f['fecha'] ?? ''}') case final fecha?)
            (
              id: '${f['id']}',
              fecha: fecha,
              cancelada: '${f['estado'] ?? ''}'.toLowerCase().startsWith('cancel'),
            ),
      ];
    } catch (e) {
      debugPrint('⚠️ Barra: fiestas sin leer: $e');
      return const [];
    }
  }

  @override
  Future<List<StockDelDia>> stockDelDia(String dia) async => [
        for (final f in await _leer('barra_stock_del_dia', where: 'dia = ?', whereArgs: [dia]))
          StockDelDia.fromMap(f),
      ];

  @override
  Future<StockDelDia> guardarStockDelDia(StockDelDia fila, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = fila.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_stock_del_dia', fila.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_stock_del_dia', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<ProveedorBarra>> proveedores() async => [
        for (final f in await _leer('barra_proveedores', orderBy: 'nombre COLLATE NOCASE'))
          ProveedorBarra.fromMap(f),
      ];

  @override
  Future<ProveedorBarra> guardarProveedor(ProveedorBarra proveedor, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = proveedor.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_proveedores', proveedor.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_proveedores', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<ProveedorDeProducto>> proveedoresDeProductos() async => [
        for (final f in await _leer('barra_proveedor_de_producto')) ProveedorDeProducto.fromMap(f),
      ];

  @override
  Future<ProveedorDeProducto> guardarProveedorDeProducto(ProveedorDeProducto fila, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = fila.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_proveedor_de_producto', fila.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_proveedor_de_producto', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<PagoAProveedor>> pagosAProveedores() async => [
        for (final f in await _leer('barra_pagos_proveedor', orderBy: 'created_at')) PagoAProveedor.fromMap(f),
      ];

  // ── Las cajas ──────────────────────────────────────────────────────────────

  @override
  Future<List<CajaBarra>> cajas(String eventoId) async => [
        for (final f in await _leer(
          'barra_cajas',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'numero_caja, abierta_at',
        ))
          CajaBarra.fromMap(f),
      ];

  @override
  Future<List<CajaBarra>> cajasAbiertas(String eventoId) async => [
        for (final f in await _leer(
          'barra_cajas',
          where: 'evento_id = ? AND cerrada_at IS NULL',
          whereArgs: [eventoId],
          orderBy: 'numero_caja, abierta_at',
        ))
          CajaBarra.fromMap(f),
      ];

  @override
  Future<CajaBarra?> cajaAbierta({
    required String eventoId,
    required String operadorId,
    DiaDeOperacion? desdeLaNoche,
  }) async {
    final equipo = await _equipo();
    final filas = await _leer(
      'barra_cajas',
      where: 'evento_id = ? AND operador_id = ? AND device_id = ? AND cerrada_at IS NULL',
      whereArgs: [eventoId, operadorId, equipo],
      orderBy: 'abierta_at DESC',
    );
    for (final f in filas) {
      final caja = CajaBarra.fromMap(f);
      if (desdeLaNoche == null || !DiaDeOperacion.deLaCaja(caja).isBefore(desdeLaNoche)) return caja;
    }
    return null;
  }

  @override
  Future<CajaBarra> abrirCaja({
    required String eventoId,
    required String operadorId,
    required String operadorNombre,
    required int numeroCaja,
    String? sede,
    double cambioInicial = 0,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final ahora = _reloj();
      // Adentro de la transacción: dos toques seguidos no abren dos cajas. Solo cuenta
      // una de esta noche: la de prueba de otro día que quedó abierta sigue aparte.
      final noche = DiaDeOperacion.de(ahora);
      final ya = await txn.query(
        'barra_cajas',
        where: 'evento_id = ? AND operador_id = ? AND device_id = ? AND cerrada_at IS NULL',
        whereArgs: [eventoId, operadorId, equipo],
        orderBy: 'abierta_at DESC',
      );
      for (final f in ya) {
        final caja = CajaBarra.fromMap(f);
        if (!DiaDeOperacion.deLaCaja(caja).isBefore(noche)) return caja;
      }
      final caja = CajaBarra.abrir(
        eventoId: eventoId,
        operadorId: operadorId,
        operadorNombre: operadorNombre,
        numeroCaja: numeroCaja,
        sede: sede,
        cambioInicial: cambioInicial,
        ahora: ahora,
      ).sellada(hechoPor: operadorNombre, deviceId: equipo, ahora: ahora);
      await _guardar(txn, 'barra_cajas', caja.id, caja.toMap());
      return caja;
    });
  }

  @override
  Future<CajaBarra> ponerCambio(CajaBarra caja, double cambio, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        where: 'id = ?',
        whereArgs: [caja.id],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja ${caja.numeroCaja} no está en este equipo');
      }
      final enLaBase = CajaBarra.fromMap(filas.first);
      if (!enLaBase.abierta) return enLaBase;
      final ahora = _reloj();
      final conCambio =
          enLaBase.conCambio(cambio).sellada(hechoPor: quien, deviceId: equipo, ahora: ahora);
      await _guardar(txn, 'barra_cajas', conCambio.id, conCambio.toMap());
      return conCambio;
    });
  }

  @override
  Future<CajaBarra> cerrarCaja(
    CajaBarra caja, {
    required double efectivoContado,
    required double diferencia,
    String? nota,
    required String quien,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        where: 'id = ?',
        whereArgs: [caja.id],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja ${caja.numeroCaja} no está en este equipo');
      }
      final enLaBase = CajaBarra.fromMap(filas.first);
      if (!enLaBase.abierta) return enLaBase;
      final ahora = _reloj();
      final cerrada = enLaBase
          .cerrada(
            efectivoContado: efectivoContado,
            diferencia: diferencia,
            nota: nota,
            ahora: ahora,
          )
          .sellada(hechoPor: quien, deviceId: equipo, ahora: ahora);
      await _guardar(txn, 'barra_cajas', cerrada.id, cerrada.toMap());
      return cerrada;
    });
  }

  @override
  Future<CajaBarra> anotarCierre(CajaBarra caja, {String? nota, required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        where: 'id = ?',
        whereArgs: [caja.id],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja ${caja.numeroCaja} no está en este equipo');
      }
      final enLaBase = CajaBarra.fromMap(filas.first);
      if (enLaBase.abierta) return enLaBase;
      final conNota =
          enLaBase.conNota(nota).sellada(hechoPor: quien, deviceId: equipo, ahora: _reloj());
      await _guardar(txn, 'barra_cajas', conNota.id, conNota.toMap());
      return conNota;
    });
  }

  // ── Las ventas ─────────────────────────────────────────────────────────────

  @override
  Future<VentaBarra> vender({
    required CajaBarra caja,
    required List<RenglonVenta> renglones,
    required MedioBarra medio,
    double efectivo = 0,
    double transferencia = 0,
    double? recibe,
    double recargo = 0,
    double? recargoPct,
    required String quien,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        columns: ['cerrada_at'],
        where: 'id = ?',
        whereArgs: [caja.id],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja ${caja.numeroCaja} no está en este equipo');
      }
      if (filas.first['cerrada_at'] != null) {
        throw StateError('la caja ${caja.numeroCaja} está cerrada');
      }
      // El número, dentro de la misma transacción: dos ventas seguidas no pueden
      // llevar el mismo.
      final ultimo = await txn.rawQuery(
        'SELECT MAX(numero) AS n FROM barra_ventas WHERE caja_barra_id = ?',
        [caja.id],
      );
      final numero = ((ultimo.first['n'] as num?)?.toInt() ?? 0) + 1;
      final venta = VentaBarra.nueva(
        cajaBarraId: caja.id,
        eventoId: caja.eventoId,
        numero: numero,
        renglones: renglones,
        medio: medio,
        efectivo: efectivo,
        transferencia: transferencia,
        recibe: recibe,
        recargo: recargo,
        recargoPct: recargoPct,
        hechoPor: quien,
        deviceId: equipo,
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_ventas', venta.id, venta.toMap());
      return venta;
    });
  }

  @override
  Future<List<VentaBarra>> ventas(String eventoId) async => [
        for (final f in await _leer(
          'barra_ventas',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at, numero',
        ))
          VentaBarra.fromMap(f),
      ];

  @override
  Future<List<VentaBarra>> ventasDeLaCaja(String cajaId) async => [
        for (final f in await _leer(
          'barra_ventas',
          where: 'caja_barra_id = ?',
          whereArgs: [cajaId],
          orderBy: 'numero',
        ))
          VentaBarra.fromMap(f),
      ];

  // ── Las anulaciones ────────────────────────────────────────────────────────

  @override
  Future<List<AnulacionBarra>> anulaciones(String eventoId) async => [
        for (final f in await _leer(
          'barra_anulaciones',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at',
        ))
          AnulacionBarra.fromMap(f),
      ];

  @override
  Future<List<AnulacionBarra>> anulacionesDeLaCaja(String cajaId) async => [
        for (final f in await _leer(
          'barra_anulaciones',
          where: 'caja_barra_id = ?',
          whereArgs: [cajaId],
          orderBy: 'created_at',
        ))
          AnulacionBarra.fromMap(f),
      ];

  @override
  Future<AnulacionBarra> anular(
    VentaBarra venta, {
    required String motivo,
    required String quien,
    bool valeVolvio = true,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    final nueva = AnulacionBarra.de(
      venta,
      motivo: motivo,
      valeVolvio: valeVolvio,
      hechoPor: quien,
      deviceId: equipo,
      ahora: _reloj(),
    );
    return db.transaction((txn) async {
      final ya = await txn.query(
        'barra_anulaciones',
        where: 'id = ?',
        whereArgs: [nueva.id],
        limit: 1,
      );
      if (ya.isNotEmpty) return AnulacionBarra.fromMap(ya.first);
      await _guardar(txn, 'barra_anulaciones', nueva.id, nueva.toMap());
      return nueva;
    });
  }

  @override
  Future<({VentaBarra venta, AnulacionBarra consumo})> anotarConsumo({
    required CajaBarra caja,
    required List<RenglonVenta> renglones,
    required String deQuien,
    String? nota,
    required String quien,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        columns: ['cerrada_at'],
        where: 'id = ?',
        whereArgs: [caja.id],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja ${caja.numeroCaja} no está en este equipo');
      }
      if (filas.first['cerrada_at'] != null) {
        throw StateError('la caja ${caja.numeroCaja} está cerrada');
      }
      final ultimo = await txn.rawQuery(
        'SELECT MAX(numero) AS n FROM barra_ventas WHERE caja_barra_id = ?',
        [caja.id],
      );
      final numero = ((ultimo.first['n'] as num?)?.toInt() ?? 0) + 1;
      final ahora = _reloj();
      final total = renglones.fold<double>(0, (s, r) => s + r.subtotal);
      final venta = VentaBarra.nueva(
        cajaBarraId: caja.id,
        eventoId: caja.eventoId,
        numero: numero,
        renglones: renglones,
        medio: MedioBarra.efectivo,
        efectivo: total,
        hechoPor: quien,
        deviceId: equipo,
        ahora: ahora,
      );
      final consumo = AnulacionBarra.consumo(
        venta,
        deQuien: deQuien,
        nota: nota,
        hechoPor: quien,
        deviceId: equipo,
        ahora: ahora,
      );
      await _guardar(txn, 'barra_ventas', venta.id, venta.toMap());
      await _guardar(txn, 'barra_anulaciones', consumo.id, consumo.toMap());
      return (venta: venta, consumo: consumo);
    });
  }

  // ── Los vales que salieron ─────────────────────────────────────────────────

  @override
  Future<ValeBarra> anotarVale(ValeBarra vale) async {
    final db = await _abrir();
    final fila = vale.toMap()..['device_id'] = await _equipo();
    await db.transaction((txn) => _guardar(txn, 'barra_vales', vale.id, fila));
    return ValeBarra.fromMap(fila);
  }

  @override
  Future<List<ValeBarra>> valesDeLaCaja(String cajaId) async => [
        for (final f in await _leer(
          'barra_vales',
          where: 'caja_barra_id = ?',
          whereArgs: [cajaId],
          orderBy: 'created_at',
        ))
          ValeBarra.fromMap(f),
      ];

  @override
  Future<List<ValeBarra>> vales(String eventoId) async => [
        for (final f in await _leer(
          'barra_vales',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at',
        ))
          ValeBarra.fromMap(f),
      ];

  // ── El cierre con el OK de la encargada (v79) ──────────────────────────────

  @override
  Future<PasoDelCierre> anotarPasoDelCierre(PasoDelCierre paso) async {
    final db = await _abrir();
    final conEquipo = paso.conEquipo(await _equipo());
    await db.transaction(
      (txn) => _guardar(txn, 'barra_cierres', conEquipo.id, conEquipo.toMap()),
    );
    return conEquipo;
  }

  @override
  Future<List<PasoDelCierre>> pasosDelCierre(String eventoId) async => [
        for (final f in await _leer(
          'barra_cierres',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at, id',
        ))
          PasoDelCierre.fromMap(f),
      ];

  // ── Los retiros y el cambio de la encargada (v84) ──────────────────────────

  @override
  Future<MovimientoDeCaja> anotarMovimientoDeCaja(MovimientoDeCaja movimiento, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final filas = await txn.query(
        'barra_cajas',
        where: 'id = ?',
        whereArgs: [movimiento.cajaBarraId],
        limit: 1,
      );
      if (filas.isEmpty) {
        throw StateError('la caja del movimiento no está en este equipo');
      }
      final caja = CajaBarra.fromMap(filas.first);
      if (!caja.abierta) throw CajaYaCerrada(caja.numeroCaja);
      // Solo se agregan filas: el mismo, anotado dos veces, queda como estaba.
      final ya = await txn.query(
        'barra_caja_movimientos',
        where: 'id = ?',
        whereArgs: [movimiento.id],
        limit: 1,
      );
      if (ya.isNotEmpty) return MovimientoDeCaja.fromMap(ya.first);
      final sellado = movimiento.sellado(hechoPor: quien, deviceId: equipo, ahora: _reloj());
      await _guardar(txn, 'barra_caja_movimientos', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<MovimientoDeCaja>> movimientosDeCaja(String eventoId) async => [
        for (final f in await _leer(
          'barra_caja_movimientos',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at, id',
        ))
          MovimientoDeCaja.fromMap(f),
      ];

  @override
  Future<List<MovimientoDeCaja>> movimientosDeLaCaja(String cajaId) async => [
        for (final f in await _leer(
          'barra_caja_movimientos',
          where: 'caja_barra_id = ?',
          whereArgs: [cajaId],
          orderBy: 'created_at, id',
        ))
          MovimientoDeCaja.fromMap(f),
      ];

  // ── El stock por barra (v83) ───────────────────────────────────────────────

  @override
  Future<List<StockEnLaBarra>> repartos(String eventoId) async => [
        for (final f in await _leer(
          'barra_stock_barras',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'barra, producto_id',
        ))
          StockEnLaBarra.fromMap(f),
      ];

  @override
  Future<StockEnLaBarra> guardarReparto(StockEnLaBarra reparto, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      final sellado = reparto.sellado(
        hechoPor: quien,
        deviceId: equipo,
        createdAt: await _nacio(txn, 'barra_stock_barras', reparto.id),
        ahora: _reloj(),
      );
      await _guardar(txn, 'barra_stock_barras', sellado.id, sellado.toMap());
      return sellado;
    });
  }

  @override
  Future<List<MovimientoDeStock>> movimientosDeStock(String eventoId) async => [
        for (final f in await _leer(
          'barra_stock_movimientos',
          where: 'evento_id = ?',
          whereArgs: [eventoId],
          orderBy: 'created_at, id',
        ))
          MovimientoDeStock.fromMap(f),
      ];

  @override
  Future<MovimientoDeStock> anotarMovimientoDeStock(MovimientoDeStock movimiento, {required String quien}) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) => _anotarStock(txn, movimiento, quien: quien, equipo: equipo));
  }

  /// Solo se agregan filas: el mismo, anotado dos veces, queda como estaba.
  Future<MovimientoDeStock> _anotarStock(
    Transaction txn,
    MovimientoDeStock movimiento, {
    required String quien,
    required String? equipo,
  }) async {
    final ya = await txn.query('barra_stock_movimientos', where: 'id = ?', whereArgs: [movimiento.id], limit: 1);
    if (ya.isNotEmpty) return MovimientoDeStock.fromMap(ya.first);
    final sellado = movimiento.selladoPor(quien).conEquipo(equipo);
    await _guardar(txn, 'barra_stock_movimientos', sellado.id, sellado.toMap());
    return sellado;
  }

  @override
  Future<MovimientoDeStock> avisarQueVa({
    required String eventoId,
    required String productoId,
    required String barra,
    required String quien,
  }) async {
    final db = await _abrir();
    final equipo = await _equipo();
    return db.transaction((txn) async {
      // Lo que este equipo ya llevó ahí, contado en la misma transacción que guarda el
      // aviso: una reposición no puede meterse en el medio.
      final suyos = [
        for (final f in await txn.query(
          'barra_stock_movimientos',
          where: 'evento_id = ? AND producto_id = ?',
          whereArgs: [eventoId, productoId],
        ))
          MovimientoDeStock.fromMap(f),
      ];
      final aviso = MovimientoDeStock.enCamino(
        eventoId: eventoId,
        productoId: productoId,
        barra: barra,
        avisosPrevios: StockPorBarra.llegadasDesde(suyos, eventoId, barra, productoId, equipo),
        hechoPor: quien,
        ahora: _reloj(),
      );
      return _anotarStock(txn, aviso, quien: quien, equipo: equipo);
    });
  }

  // ── La red del salón (la central de la barra) ─────────────────────────────

  /// Las columnas de cada tabla en esta base: una fila de un equipo con otra versión
  /// puede traer una de más, y se le saca antes de guardarla.
  final _columnas = <String, Set<String>>{};

  Future<Set<String>> _columnasDe(DatabaseExecutor db, String tabla) async {
    final ya = _columnas[tabla];
    if (ya != null) return ya;
    final filas = await db.rawQuery('PRAGMA table_info($tabla)');
    return _columnas[tabla] = {for (final f in filas) f['name'] as String};
  }

  @override
  Future<bool> guardarDeOtroEquipo(String tabla, Map<String, Object?> fila) async {
    if (!tablasDeLaRed.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    final db = await _abrir();
    return db.transaction((txn) async {
      final columnas = await _columnasDe(txn, tabla);
      final limpia = {
        for (final e in fila.entries)
          if (columnas.contains(e.key)) e.key: e.value,
      };
      final ya = await txn.query(tabla, where: 'id = ?', whereArgs: [id], limit: 1);
      // Lo de este equipo que todavía no subió manda: es lo último que se hizo acá.
      final enLaCola = await txn.query(
        '_sync_queue',
        columns: ['id'],
        where: 'tabla = ? AND registro_id = ?',
        whereArgs: [tabla, id],
      );
      if (enLaCola.isNotEmpty) {
        // **Salvo una caja cerrada contra la abierta de este equipo** (10-dic-2026, el caso
        // de Güemes): la cerró otro (el jefe, la encargada) y esta tablet seguía con la
        // abierta en su cola; al encontrar internet la subía y reabría la caja en la nube.
        // Una caja cerrada no vuelve a abrirse: se guarda la cerrada y la abierta sale de
        // la cola.
        final cierraLaAbierta = tabla == 'barra_cajas' &&
            limpia['cerrada_at'] != null &&
            ya.isNotEmpty &&
            ya.first['cerrada_at'] == null &&
            cerradaContieneLaAbierta(abierta: ya.first, cerrada: limpia);
        if (!cierraLaAbierta) return false;
        for (final e in enLaCola) {
          await SyncQueue.markCompleted(e['id'] as int, executor: txn);
        }
        await txn.insert(tabla, limpia, conflictAlgorithm: ConflictAlgorithm.replace);
        return true;
      }
      if (ya.isNotEmpty && !cambiaLaFila(nueva: limpia, vieja: ya.first)) return false;
      await txn.insert(tabla, limpia, conflictAlgorithm: ConflictAlgorithm.replace);
      return true;
    });
  }

  @override
  Future<bool> guardarDeLaPagina(String tabla, Map<String, Object?> fila) async {
    if (!tablasDeLaPagina.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    final db = await _abrir();
    return db.transaction((txn) async {
      final ya = await txn.query(tabla, columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
      // En estas tablas solo se agregan filas: la que ya está queda como está.
      if (ya.isNotEmpty) return false;
      final columnas = await _columnasDe(txn, tabla);
      final limpia = <String, dynamic>{
        for (final e in fila.entries)
          if (columnas.contains(e.key)) e.key: e.value,
      };
      // Con la cola: el iPhone no tiene cola, la sube esta notebook.
      await _guardar(txn, tabla, id, limpia);
      return true;
    });
  }

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiesta(String eventoId) async => {
        for (final tabla in tablasDeLaRed)
          tabla: [
            for (final f in await _leer(tabla, where: 'evento_id = ?', whereArgs: [eventoId]))
              Map<String, Object?>.from(f),
          ],
      };

  // ── La comprobación final con la nube (6-dic-2026) ──────────────────────────

  @override
  Future<Map<String, List<Map<String, Object?>>>> loDeMisCajas({required DateTime desde}) async {
    final equipo = await _equipo();
    if (equipo == null) return const {};
    final db = await _abrir();
    final cajas = [
      for (final c in await db.query(
        'barra_cajas',
        where: 'device_id = ? AND abierta_at >= ?',
        whereArgs: [equipo, desde.toUtc().toIso8601String()],
      ))
        Map<String, Object?>.from(c),
    ];
    final ids = [for (final c in cajas) c['id'] as String];
    final r = <String, List<Map<String, Object?>>>{'barra_cajas': cajas};
    if (ids.isEmpty) return r;
    final marcas = List.filled(ids.length, '?').join(',');
    for (final tabla in ComprobacionConLaNube.tablasPorCaja) {
      r[tabla] = [
        for (final f in await db.query(tabla, where: 'caja_barra_id IN ($marcas)', whereArgs: ids))
          Map<String, Object?>.from(f),
      ];
    }
    return r;
  }

  @override
  Future<Map<String, List<Map<String, Object?>>>> loQueHizoFueraDeSusCajas({required DateTime desde}) async {
    final equipo = await _equipo();
    if (equipo == null) return const {};
    final db = await _abrir();
    return {
      for (final tabla in ComprobacionConLaNube.tablasFueraDeSusCajas)
        tabla: [
          for (final f in await db.query(
            tabla,
            where: 'device_id = ? AND created_at >= ?',
            whereArgs: [equipo, desde.toUtc().toIso8601String()],
          ))
            Map<String, Object?>.from(f),
        ],
    };
  }

  @override
  Future<bool> volverASubir(String tabla, Map<String, Object?> fila) async {
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    final db = await _abrir();
    final ya = await db.query(
      '_sync_queue',
      columns: ['id'],
      where: 'tabla = ? AND registro_id = ?',
      whereArgs: [tabla, id],
      limit: 1,
    );
    if (ya.isNotEmpty) return false;
    await SyncQueue.enqueue(
      tabla: tabla,
      operacion: SyncOperation.insert,
      registroId: id,
      payload: Map<String, dynamic>.from(fila),
      executor: db,
    );
    return true;
  }

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiestaEnteras(String eventoId) async {
    final db = await _abrir();
    return {
      for (final tabla in tablasDeLaRed)
        tabla: [
          for (final f in await db.query(tabla, where: 'evento_id = ?', whereArgs: [eventoId]))
            Map<String, Object?>.from(f),
        ],
    };
  }

  @override
  Future<Map<String, Object?>?> filaDeLaRed(String tabla, String id) async {
    if (!tablasDeLaRed.contains(tabla)) return null;
    final filas = await _leer(tabla, where: 'id = ?', whereArgs: [id]);
    return filas.isEmpty ? null : Map<String, Object?>.from(filas.first);
  }

  // ── Lo que sube la central por las tablets (5-dic-2026) ───────────────────

  @override
  Future<Set<String>> idsEnLaCola() async {
    try {
      final db = await _abrir();
      final filas = await db.rawQuery(
        "SELECT DISTINCT registro_id FROM _sync_queue WHERE tabla LIKE 'barra_%'",
      );
      return {for (final f in filas) f['registro_id'] as String};
    } catch (e) {
      debugPrint('⚠️ Barra: no se pudo leer la cola: $e');
      return const {};
    }
  }

  @override
  Future<List<EnLaNube>> loQueEsperaSubir(String eventoId) async {
    final db = await _abrir();
    final filas = await db.query(
      '_sync_queue',
      columns: ['tabla', 'registro_id', 'payload'],
      where: "tabla IN (${List.filled(tablasDeLaRed.length, '?').join(',')})",
      whereArgs: tablasDeLaRed,
      orderBy: 'id',
    );
    final lista = <EnLaNube>[];
    for (final f in filas) {
      final Object? payload;
      try {
        payload = jsonDecode(f['payload'] as String);
      } catch (_) {
        continue;
      }
      if (payload is! Map || payload['evento_id'] != eventoId) continue;
      lista.add(EnLaNube(
        tabla: f['tabla'] as String,
        id: f['registro_id'] as String,
        actualizada: payload['updated_at']?.toString(),
        // La fila entera (6-dic-2026): la central la compara con la nube antes de
        // decir que ya está.
        fila: Map<String, Object?>.from(payload),
      ));
    }
    return lista;
  }

  @override
  Future<int> sacarDeLaCola(Iterable<EnLaNube> enLaNube) => _sacarDeLaCola(enLaNube, deLaNube: true);

  @override
  Future<int> entregadasALaCentral(Iterable<EnLaNube> entregadas) => _sacarDeLaCola(entregadas, deLaNube: false);

  /// [deLaNube]: la nube la confirmó (cuenta como subida en "Subiendo 12 de 40"). Si no, la
  /// tiene la central, que se hace cargo de subirla (10-dic-2026): no cuenta como subida.
  Future<int> _sacarDeLaCola(Iterable<EnLaNube> enLaNube, {required bool deLaNube}) async {
    var sacadas = 0;
    try {
      final db = await _abrir();
      for (final e in enLaNube) {
        if (!tablasDeLaRed.contains(e.tabla)) continue;
        final filas = await db.query(
          '_sync_queue',
          columns: ['id', 'payload', 'created_at'],
          where: 'tabla = ? AND registro_id = ?',
          whereArgs: [e.tabla, e.id],
        );
        for (final f in filas) {
          final Object? payload;
          try {
            payload = jsonDecode(f['payload'] as String);
          } catch (_) {
            continue;
          }
          // Solo si la entrada dice lo mismo que lo que la central confirmó: si la tablet
          // la cambió después (cerró la caja), queda para subir. Sin la hora, nunca
          // (6-dic-2026: dos vacías "coincidían").
          if (payload is! Map || e.actualizada == null) continue;
          if (payload['updated_at']?.toString() != e.actualizada) continue;
          final leida = DateTime.tryParse(f['created_at'] as String? ?? '');
          if (leida == null) continue;
          if (await SyncQueue.markCompleted(
            f['id'] as int,
            leidaCon: leida,
            executor: db,
            confirmadaEn: deLaNube ? e.tabla : null,
          )) {
            sacadas++;
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Barra: no se pudo sacar de la cola lo que subió la central: $e');
    }
    return sacadas;
  }

  // ── El catálogo que la central les manda a las cajas (5-dic-2026) ─────────

  List<Map<String, Object?>> _copias(List<Map<String, Object?>> filas) =>
      [for (final f in filas) Map<String, Object?>.from(f)];

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDelCatalogo(String eventoId) async => {
        'barra_productos': _copias(await _leer('barra_productos', orderBy: 'id')),
        'barra_precios': _copias(await _leer('barra_precios', where: 'evento_id = ?', whereArgs: [eventoId], orderBy: 'id')),
        'barra_recetas': _copias(await _leer('barra_recetas', where: 'evento_id = ?', whereArgs: [eventoId], orderBy: 'id')),
        'barra_recargos': _copias(await _leer('barra_recargos', where: 'evento_id = ?', whereArgs: [eventoId], orderBy: 'id')),
      };

  @override
  Future<bool> guardarDelCatalogo(String tabla, Map<String, Object?> fila) async {
    if (!tablasDelCatalogoDeLaPagina.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    final db = await _abrir();
    return db.transaction((txn) async {
      // Lo que este equipo cambió y todavía no subió manda.
      final enLaCola = await txn.query(
        '_sync_queue',
        columns: ['id'],
        where: 'tabla = ? AND registro_id = ?',
        whereArgs: [tabla, id],
        limit: 1,
      );
      final loCambioEsteEquipo = enLaCola.isNotEmpty;
      if (loCambioEsteEquipo) return false;
      final columnas = await _columnasDe(txn, tabla);
      final limpia = {
        for (final e in fila.entries)
          if (columnas.contains(e.key)) e.key: e.value,
      };
      final ya = await txn.query(tabla, where: 'id = ?', whereArgs: [id], limit: 1);
      // Solo lo más nuevo: una central con un precio viejo no pisa el que bajó acá.
      final esMasNueva = ya.isEmpty || cambiaLaFila(nueva: limpia, vieja: ya.first);
      if (!esMasNueva) return false;
      await txn.insert(tabla, limpia, conflictAlgorithm: ConflictAlgorithm.replace);
      return true;
    });
  }

  @override
  Future<PendientesDeLaBarra> pendientesDeLaBarra() async {
    try {
      final db = await _abrir();
      final filas = await db.rawQuery(
        "SELECT tabla, COUNT(DISTINCT registro_id) AS n FROM _sync_queue WHERE tabla LIKE 'barra_%' GROUP BY tabla",
      );
      var ventas = 0, otros = 0;
      for (final f in filas) {
        final n = (f['n'] as num?)?.toInt() ?? 0;
        if (f['tabla'] == 'barra_ventas') {
          ventas += n;
        } else {
          otros += n;
        }
      }
      // Las que la nube no aceptó (6-dic-2026): con un error que no es de la red.
      final rechazos = await db.rawQuery(
        "SELECT tabla, ultimo_error FROM _sync_queue WHERE tabla LIKE 'barra_%' "
        "AND ultimo_error IS NOT NULL AND (intentos > 0 OR ultimo_error LIKE 'SIN_PERMISO%') "
        'ORDER BY created_at DESC',
      );
      final rechazadasVentas = rechazos.where((f) => f['tabla'] == 'barra_ventas').length;
      return PendientesDeLaBarra(
        ventas: ventas,
        otros: otros,
        rechazadasVentas: rechazadasVentas,
        rechazadasOtros: rechazos.length - rechazadasVentas,
        motivo: rechazos.isEmpty ? null : motivoEnPalabras(rechazos.first['ultimo_error'] as String?),
      );
    } catch (e) {
      // Sin la cuenta no se dice "nada" (6-dic-2026): eso era "Todo subido".
      debugPrint('⚠️ Barra: no se pudo contar lo que espera subir: $e');
      rethrow;
    }
  }
}
