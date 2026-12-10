import 'package:flutter/painting.dart' show ImageProvider;
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:arguello_events/core/utils/uuid_utils.dart';
import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/llave_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/datos/movimiento_de_stock.dart';
import 'package:arguello_events/features/barra/datos/stock_en_la_barra.dart';
import 'package:arguello_events/features/barra/estilos/disenio_barra.dart';
import 'package:arguello_events/features/barra/services/imagen_de_producto.dart';
import 'package:arguello_events/features/barra/impresion/impresora_bluetooth.dart';
import 'package:arguello_events/features/barra/impresion/ticket_esc_pos.dart';
import 'package:arguello_events/features/barra/providers/barra_providers.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';
import 'package:arguello_events/features/barra/services/papel_de_la_barra.dart';
import 'package:arguello_events/models/evento.dart';

/// La barra de un equipo, en memoria: lo que hace `BarraLocal` sin base. Para montar
/// las pantallas de la cajera de verdad, para que Recepción vea qué vales de silla
/// anuló la barra (`BarraDelJefe`), y para la central de la barra (`BarraDeLaRed`).
class BarraEnMemoria implements BarraDeLaCaja, BarraDelJefe, BarraDeLaRed {
  final productosGuardados = <ProductoBarra>[];
  final preciosGuardados = <PrecioBarra>[];
  final cajasGuardadas = <CajaBarra>[];
  final ventasGuardadas = <VentaBarra>[];
  final anulacionesGuardadas = <AnulacionBarra>[];
  final valesGuardados = <ValeBarra>[];
  final recargosGuardados = <RecargoBarra>[];

  /// Los pasos del cierre con el OK de la encargada (`barra_cierres`, v79).
  final pasosGuardados = <PasoDelCierre>[];

  /// El stock por barra (v83): el reparto del jefe y lo que anota el repositor.
  final repartosGuardados = <StockEnLaBarra>[];
  final movimientosGuardados = <MovimientoDeStock>[];

  /// Los retiros y el cambio de la encargada (`barra_caja_movimientos`, v84).
  final movimientosDeCajaGuardados = <MovimientoDeCaja>[];
  String equipo = 'tablet-1';
  DateTime Function() reloj = () => DateTime.utc(2026, 12, 5, 2);

  /// Si vender tira: la base no pudo guardar.
  bool venderFalla = false;

  /// Las ventas que todavía no subieron.
  final sinSubir = <String>{};

  /// Lo demás de la barra que todavía no subió: cajas, anulaciones y vales.
  final otrosSinSubir = <String>{};

  @override
  Future<List<ProductoBarra>> productos({bool conBajas = false}) async =>
      [for (final p in productosGuardados) if (conBajas || p.activo) p];

  @override
  Future<List<PrecioBarra>> precios(String eventoId, {bool conBajas = false}) async => [
        for (final p in preciosGuardados)
          if (p.eventoId == eventoId && (conBajas || p.activo)) p,
      ];

  /// Las recetas de los tragos (v84).
  final recetasGuardadas = <RecetaBarra>[];

  @override
  Future<List<RecetaBarra>> recetas(String eventoId) async => [
        for (final r in recetasGuardadas)
          if (r.eventoId == eventoId && r.activo) r,
      ];

  @override
  Future<Set<String>> tragosConReceta(String eventoId) async =>
      {for (final r in recetasGuardadas) if (r.eventoId == eventoId) r.productoId};

  /// Los ids que guardó la app sola (`soloSiNoEsta`, 8-dic-2026: el arranque, lo que le
  /// faltaba). Una edición de una persona la saca, como la marca de la cola.
  final armadasSolas = <String>{};

  void _marcarArmada(String id, bool sola) => sola ? armadasSolas.add(id) : armadasSolas.remove(id);

  @override
  Future<RecetaBarra> guardarReceta(RecetaBarra receta, {required String quien, bool soloSiNoEsta = false}) async {
    _marcarArmada(receta.id, soloSiNoEsta);
    final sellado = receta.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    recetasGuardadas
      ..removeWhere((r) => r.id == receta.id)
      ..add(sellado);
    return sellado;
  }

  /// El precio de lista de cada producto (v84).
  final costosGuardados = <CostoBarra>[];

  /// Cuántas veces se leyó el precio de lista: sin modo jefe, ninguna (27-nov).
  var lecturasDeCostos = 0;

  @override
  Future<List<CostoBarra>> costos(String eventoId) async {
    lecturasDeCostos++;
    return [for (final c in costosGuardados) if (c.eventoId == eventoId) c];
  }

  @override
  Future<CostoBarra> guardarCosto(CostoBarra costo, {required String quien, bool soloSiNoEsta = false}) async {
    _marcarArmada(costo.id, soloSiNoEsta);
    final sellado = costo.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    costosGuardados
      ..removeWhere((c) => c.id == costo.id)
      ..add(sellado);
    return sellado;
  }

  @override
  Future<Set<String>> fiestasConPrecio() async =>
      {for (final p in preciosGuardados) if (p.activo) p.eventoId};

  @override
  Future<RecargoBarra?> recargo(String eventoId) async =>
      recargosGuardados.where((r) => r.eventoId == eventoId).firstOrNull;

  @override
  Future<RecargoBarra> guardarRecargo(RecargoBarra recargo, {required String quien, bool soloSiNoEsta = false}) async {
    _marcarArmada(recargo.id, soloSiNoEsta);
    final sellado = recargo.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    recargosGuardados
      ..removeWhere((r) => r.id == recargo.id)
      ..add(sellado);
    return sellado;
  }

  @override
  Future<List<CajaBarra>> cajasAbiertas(String eventoId) async =>
      [for (final c in cajasGuardadas) if (c.eventoId == eventoId && c.abierta) c];

  @override
  Future<int> ventasSinSubir() async => sinSubir.length;

  @override
  Future<CajaBarra?> cajaAbierta({
    required String eventoId,
    required String operadorId,
    DiaDeOperacion? desdeLaNoche,
  }) async {
    for (final c in cajasGuardadas.reversed) {
      if (c.eventoId == eventoId &&
          c.operadorId == operadorId &&
          c.deviceId == equipo &&
          c.abierta &&
          (desdeLaNoche == null || !DiaDeOperacion.deLaCaja(c).isBefore(desdeLaNoche))) {
        return c;
      }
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
    final ahora = reloj();
    // Como la base: solo cuenta una de esta noche.
    final ya = await cajaAbierta(
      eventoId: eventoId,
      operadorId: operadorId,
      desdeLaNoche: DiaDeOperacion.de(ahora),
    );
    if (ya != null) return ya;
    final caja = CajaBarra.abrir(
      eventoId: eventoId,
      operadorId: operadorId,
      operadorNombre: operadorNombre,
      numeroCaja: numeroCaja,
      sede: sede,
      cambioInicial: cambioInicial,
      ahora: ahora,
    ).sellada(hechoPor: operadorNombre, deviceId: equipo, ahora: ahora);
    cajasGuardadas.add(caja);
    otrosSinSubir.add(caja.id);
    return caja;
  }

  CajaBarra _reemplazar(CajaBarra nueva) {
    final i = cajasGuardadas.indexWhere((c) => c.id == nueva.id);
    cajasGuardadas[i] = nueva;
    otrosSinSubir.add(nueva.id);
    return nueva;
  }

  @override
  Future<CajaBarra> ponerCambio(CajaBarra caja, double cambio, {required String quien}) async {
    final enLaBase = cajasGuardadas.firstWhere((c) => c.id == caja.id);
    if (!enLaBase.abierta) return enLaBase;
    return _reemplazar(enLaBase.conCambio(cambio).sellada(hechoPor: quien, deviceId: equipo, ahora: reloj()));
  }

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
    if (venderFalla) throw StateError('la base no guardó');
    final numero = ventasGuardadas.where((v) => v.cajaBarraId == caja.id).length + 1;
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
      ahora: reloj(),
    );
    ventasGuardadas.add(venta);
    sinSubir.add(venta.id);
    return venta;
  }

  @override
  Future<({VentaBarra venta, AnulacionBarra consumo})> anotarConsumo({
    required CajaBarra caja,
    required List<RenglonVenta> renglones,
    required String deQuien,
    String? nota,
    required String quien,
  }) async {
    if (venderFalla) throw StateError('la base no guardó');
    final numero = ventasGuardadas.where((v) => v.cajaBarraId == caja.id).length + 1;
    final ahora = reloj();
    final venta = VentaBarra.nueva(
      cajaBarraId: caja.id,
      eventoId: caja.eventoId,
      numero: numero,
      renglones: renglones,
      medio: MedioBarra.efectivo,
      efectivo: renglones.fold<double>(0, (s, r) => s + r.subtotal),
      hechoPor: quien,
      deviceId: equipo,
      ahora: ahora,
    );
    final consumo =
        AnulacionBarra.consumo(venta, deQuien: deQuien, nota: nota, hechoPor: quien, deviceId: equipo, ahora: ahora);
    ventasGuardadas.add(venta);
    anulacionesGuardadas.add(consumo);
    sinSubir.add(venta.id);
    otrosSinSubir.add(consumo.id);
    return (venta: venta, consumo: consumo);
  }

  @override
  Future<List<VentaBarra>> ventas(String eventoId) async =>
      [for (final v in ventasGuardadas) if (v.eventoId == eventoId) v];

  @override
  Future<List<AnulacionBarra>> anulaciones(String eventoId) async =>
      [for (final a in anulacionesGuardadas) if (a.eventoId == eventoId) a];

  @override
  Future<List<VentaBarra>> ventasDeLaCaja(String cajaId) async =>
      [for (final v in ventasGuardadas) if (v.cajaBarraId == cajaId) v];

  @override
  Future<List<AnulacionBarra>> anulacionesDeLaCaja(String cajaId) async =>
      [for (final a in anulacionesGuardadas) if (a.cajaBarraId == cajaId) a];

  @override
  Future<CajaBarra> cerrarCaja(
    CajaBarra caja, {
    required double efectivoContado,
    required double diferencia,
    String? nota,
    required String quien,
  }) async {
    final enLaBase = cajasGuardadas.firstWhere((c) => c.id == caja.id);
    if (!enLaBase.abierta) return enLaBase;
    return _reemplazar(enLaBase
        .cerrada(efectivoContado: efectivoContado, diferencia: diferencia, nota: nota, ahora: reloj())
        .sellada(hechoPor: quien, deviceId: equipo, ahora: reloj()));
  }

  @override
  Future<CajaBarra> anotarCierre(CajaBarra caja, {String? nota, required String quien}) async {
    final enLaBase = cajasGuardadas.firstWhere((c) => c.id == caja.id);
    if (enLaBase.abierta) return enLaBase;
    return _reemplazar(enLaBase.conNota(nota).sellada(hechoPor: quien, deviceId: equipo, ahora: reloj()));
  }

  // ── Lo del jefe (`BarraDelJefe`) ─────────────────────────────────────────

  @override
  Future<List<CajaBarra>> cajas(String eventoId) async =>
      [for (final c in cajasGuardadas) if (c.eventoId == eventoId) c];

  @override
  Future<ProductoBarra> guardarProducto(ProductoBarra producto, {required String quien}) async {
    productosGuardados
      ..removeWhere((p) => p.id == producto.id)
      ..add(producto);
    return producto;
  }

  @override
  Future<PrecioBarra> guardarPrecio(PrecioBarra precio, {required String quien, bool soloSiNoEsta = false}) async {
    _marcarArmada(precio.id, soloSiNoEsta);
    preciosGuardados
      ..removeWhere((p) => p.id == precio.id)
      ..add(precio);
    return precio;
  }

  @override
  Future<AnulacionBarra> anular(
    VentaBarra venta, {
    required String motivo,
    required String quien,
    bool valeVolvio = true,
  }) async {
    final ya = anulacionesGuardadas.where((a) => a.ventaId == venta.id).firstOrNull;
    if (ya != null) return ya;
    final anulacion =
        AnulacionBarra.de(venta,
        motivo: motivo, valeVolvio: valeVolvio, hechoPor: quien, deviceId: equipo, ahora: reloj());
    anulacionesGuardadas.add(anulacion);
    otrosSinSubir.add(anulacion.id);
    return anulacion;
  }

  @override
  Future<ValeBarra> anotarVale(ValeBarra vale) async {
    final conEquipo = ValeBarra.fromMap(vale.toMap()..['device_id'] = equipo);
    valesGuardados.add(conEquipo);
    otrosSinSubir.add(conEquipo.id);
    return conEquipo;
  }

  @override
  Future<PasoDelCierre> anotarPasoDelCierre(PasoDelCierre paso) async {
    final conEquipo = paso.conEquipo(equipo);
    pasosGuardados.add(conEquipo);
    otrosSinSubir.add(conEquipo.id);
    return conEquipo;
  }

  @override
  Future<List<PasoDelCierre>> pasosDelCierre(String eventoId) async =>
      [for (final p in pasosGuardados) if (p.eventoId == eventoId) p];

  @override
  Future<MovimientoDeCaja> anotarMovimientoDeCaja(MovimientoDeCaja movimiento, {required String quien}) async {
    final caja = cajasGuardadas.firstWhere((c) => c.id == movimiento.cajaBarraId);
    if (!caja.abierta) throw CajaYaCerrada(caja.numeroCaja);
    final ya = movimientosDeCajaGuardados.where((m) => m.id == movimiento.id).firstOrNull;
    if (ya != null) return ya;
    final sellado = movimiento.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    movimientosDeCajaGuardados.add(sellado);
    otrosSinSubir.add(sellado.id);
    return sellado;
  }

  @override
  Future<List<MovimientoDeCaja>> movimientosDeCaja(String eventoId) async =>
      [for (final m in movimientosDeCajaGuardados) if (m.eventoId == eventoId) m];

  @override
  Future<List<MovimientoDeCaja>> movimientosDeLaCaja(String cajaId) async =>
      [for (final m in movimientosDeCajaGuardados) if (m.cajaBarraId == cajaId) m];

  // ── El stock por barra (v83) ───────────────────────────────────────────────

  @override
  Future<List<StockEnLaBarra>> repartos(String eventoId) async =>
      [for (final r in repartosGuardados) if (r.eventoId == eventoId) r];

  @override
  Future<StockEnLaBarra> guardarReparto(StockEnLaBarra reparto, {required String quien}) async {
    final i = repartosGuardados.indexWhere((r) => r.id == reparto.id);
    final sellado = reparto.sellado(
      hechoPor: quien,
      deviceId: equipo,
      createdAt: i < 0 ? null : repartosGuardados[i].createdAt,
      ahora: reloj(),
    );
    if (i < 0) {
      repartosGuardados.add(sellado);
    } else {
      repartosGuardados[i] = sellado;
    }
    otrosSinSubir.add(sellado.id);
    return sellado;
  }

  @override
  Future<List<MovimientoDeStock>> movimientosDeStock(String eventoId) async =>
      [for (final m in movimientosGuardados) if (m.eventoId == eventoId) m];

  @override
  Future<MovimientoDeStock> anotarMovimientoDeStock(MovimientoDeStock movimiento, {required String quien}) async {
    final ya = movimientosGuardados.where((m) => m.id == movimiento.id).firstOrNull;
    if (ya != null) return ya;
    final sellado = movimiento.selladoPor(quien).conEquipo(equipo);
    movimientosGuardados.add(sellado);
    otrosSinSubir.add(sellado.id);
    return sellado;
  }

  @override
  Future<MovimientoDeStock> avisarQueVa({
    required String eventoId,
    required String productoId,
    required String barra,
    required String quien,
  }) =>
      anotarMovimientoDeStock(
        MovimientoDeStock.enCamino(
          eventoId: eventoId,
          productoId: productoId,
          barra: barra,
          avisosPrevios: StockPorBarra.llegadasDesde(movimientosGuardados, eventoId, barra, productoId, equipo),
          hechoPor: quien,
          ahora: reloj(),
        ),
        quien: quien,
      );

  // ── El stock del día y los proveedores (v90) ─────────────────────────────

  /// La fecha de cada fiesta (para saber cuáles son del mismo día). Sin fecha, ninguna.
  final fechasDeLasFiestas = <String, DateTime>{};
  final stockDelDiaGuardado = <StockDelDia>[];
  final proveedoresGuardados = <ProveedorBarra>[];
  final proveedoresDeProductosGuardados = <ProveedorDeProducto>[];
  final pagosGuardados = <PagoAProveedor>[];

  @override
  Future<List<({String id, DateTime fecha, bool cancelada})>> fiestasConBarra() async => [
        for (final e in fechasDeLasFiestas.entries)
          if (preciosGuardados.any((p) => p.eventoId == e.key)) (id: e.key, fecha: e.value, cancelada: false),
      ];

  @override
  Future<List<StockDelDia>> stockDelDia(String dia) async => [for (final d in stockDelDiaGuardado) if (d.dia == dia) d];

  @override
  Future<StockDelDia> guardarStockDelDia(StockDelDia fila, {required String quien}) async {
    final sellado = fila.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    stockDelDiaGuardado
      ..removeWhere((d) => d.id == fila.id)
      ..add(sellado);
    return sellado;
  }

  @override
  Future<List<ProveedorBarra>> proveedores() async => [...proveedoresGuardados];

  @override
  Future<ProveedorBarra> guardarProveedor(ProveedorBarra proveedor, {required String quien}) async {
    final sellado = proveedor.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    proveedoresGuardados
      ..removeWhere((p) => p.id == proveedor.id)
      ..add(sellado);
    return sellado;
  }

  @override
  Future<List<ProveedorDeProducto>> proveedoresDeProductos() async => [...proveedoresDeProductosGuardados];

  @override
  Future<ProveedorDeProducto> guardarProveedorDeProducto(ProveedorDeProducto fila, {required String quien}) async {
    final sellado = fila.sellado(hechoPor: quien, deviceId: equipo, ahora: reloj());
    proveedoresDeProductosGuardados
      ..removeWhere((p) => p.id == fila.id)
      ..add(sellado);
    return sellado;
  }

  @override
  Future<List<PagoAProveedor>> pagosAProveedores() async => [...pagosGuardados];

  // ── La red del salón (`BarraDeLaRed`) ─────────────────────────────────────

  /// Cuántas filas llegaron de otro equipo y se guardaron.
  var llegaronDeOtro = 0;

  Map<String, Object?>? _filaDe(String tabla, String id) {
    Map<String, Object?>? de<T>(List<T> lista, String Function(T) idDe, Map<String, Object?> Function(T) mapa) {
      for (final x in lista) {
        if (idDe(x) == id) return mapa(x);
      }
      return null;
    }

    return switch (tabla) {
      'barra_cajas' => de(cajasGuardadas, (c) => c.id, (c) => c.toMap()),
      'barra_ventas' => de(ventasGuardadas, (v) => v.id, (v) => v.toMap()),
      'barra_anulaciones' => de(anulacionesGuardadas, (a) => a.id, (a) => a.toMap()),
      'barra_vales' => de(valesGuardados, (v) => v.id, (v) => v.toMap()),
      'barra_cierres' => de(pasosGuardados, (p) => p.id, (p) => p.toMap()),
      'barra_caja_movimientos' => de(movimientosDeCajaGuardados, (m) => m.id, (m) => m.toMap()),
      'barra_stock_barras' => de(repartosGuardados, (r) => r.id, (r) => r.toMap()),
      'barra_stock_movimientos' => de(movimientosGuardados, (m) => m.id, (m) => m.toMap()),
      _ => null,
    };
  }

  void _ponerDeOtro<T>(List<T> lista, T nueva, String Function(T) idDe) {
    final i = lista.indexWhere((x) => idDe(x) == idDe(nueva));
    if (i < 0) {
      lista.add(nueva);
    } else {
      lista[i] = nueva;
    }
  }

  @override
  Future<bool> guardarDeOtroEquipo(String tabla, Map<String, Object?> fila) async {
    if (!tablasDeLaRed.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    final vieja = _filaDe(tabla, id);
    if (sinSubir.contains(id) || otrosSinSubir.contains(id)) {
      // Como `BarraLocal` (10-dic-2026): una caja cerrada gana a la abierta de este equipo,
      // y la abierta sale de la cola.
      final cierraLaAbierta = tabla == 'barra_cajas' &&
          fila['cerrada_at'] != null &&
          vieja != null &&
          vieja['cerrada_at'] == null &&
          cerradaContieneLaAbierta(abierta: vieja, cerrada: fila);
      if (!cierraLaAbierta) return false;
      sinSubir.remove(id);
      otrosSinSubir.remove(id);
    } else if (vieja != null && !cambiaLaFila(nueva: fila, vieja: vieja)) {
      return false;
    }
    final m = Map<String, dynamic>.from(fila);
    switch (tabla) {
      case 'barra_cajas':
        _ponerDeOtro(cajasGuardadas, CajaBarra.fromMap(m), (c) => c.id);
      case 'barra_ventas':
        _ponerDeOtro(ventasGuardadas, VentaBarra.fromMap(m), (v) => v.id);
      case 'barra_anulaciones':
        _ponerDeOtro(anulacionesGuardadas, AnulacionBarra.fromMap(m), (a) => a.id);
      case 'barra_vales':
        _ponerDeOtro(valesGuardados, ValeBarra.fromMap(m), (v) => v.id);
      case 'barra_cierres':
        _ponerDeOtro(pasosGuardados, PasoDelCierre.fromMap(m), (p) => p.id);
      case 'barra_caja_movimientos':
        _ponerDeOtro(movimientosDeCajaGuardados, MovimientoDeCaja.fromMap(m), (x) => x.id);
      case 'barra_stock_barras':
        _ponerDeOtro(repartosGuardados, StockEnLaBarra.fromMap(m), (r) => r.id);
      case 'barra_stock_movimientos':
        _ponerDeOtro(movimientosGuardados, MovimientoDeStock.fromMap(m), (x) => x.id);
    }
    llegaronDeOtro++;
    return true;
  }

  /// Lo que guardó la página del iPhone (con la cola: queda en [otrosSinSubir]).
  var deLaPagina = 0;

  @override
  Future<bool> guardarDeLaPagina(String tabla, Map<String, Object?> fila) async {
    if (!tablasDeLaPagina.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    if (_filaDe(tabla, id) != null) return false;
    final m = Map<String, dynamic>.from(fila);
    switch (tabla) {
      case 'barra_anulaciones':
        anulacionesGuardadas.add(AnulacionBarra.fromMap(m));
      case 'barra_cierres':
        pasosGuardados.add(PasoDelCierre.fromMap(m));
      case 'barra_caja_movimientos':
        movimientosDeCajaGuardados.add(MovimientoDeCaja.fromMap(m));
      case 'barra_stock_movimientos':
        movimientosGuardados.add(MovimientoDeStock.fromMap(m));
    }
    otrosSinSubir.add(id);
    deLaPagina++;
    return true;
  }

  /// Si leer la fiesta entera falla (una tabla que no se pudo leer): para probar que eso no
  /// se toma por "todo en la nube" (6-dic-2026).
  bool fallaAlLeerEntera = false;

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiestaEnteras(String eventoId) async {
    if (fallaAlLeerEntera) throw StateError('una tabla sin leer (prueba)');
    return filasDeLaFiesta(eventoId);
  }

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiesta(String eventoId) async => {
        'barra_cajas': [for (final c in cajasGuardadas) if (c.eventoId == eventoId) c.toMap()],
        'barra_caja_movimientos': [
          for (final m in movimientosDeCajaGuardados) if (m.eventoId == eventoId) m.toMap(),
        ],
        'barra_ventas': [for (final v in ventasGuardadas) if (v.eventoId == eventoId) v.toMap()],
        'barra_anulaciones': [
          for (final a in anulacionesGuardadas) if (a.eventoId == eventoId) a.toMap(),
        ],
        'barra_vales': [for (final v in valesGuardados) if (v.eventoId == eventoId) v.toMap()],
        'barra_cierres': [for (final p in pasosGuardados) if (p.eventoId == eventoId) p.toMap()],
        'barra_stock_barras': [for (final r in repartosGuardados) if (r.eventoId == eventoId) r.toMap()],
        'barra_stock_movimientos': [
          for (final x in movimientosGuardados) if (x.eventoId == eventoId) x.toMap(),
        ],
      };

  @override
  Future<Map<String, Object?>?> filaDeLaRed(String tabla, String id) async => _filaDe(tabla, id);

  @override
  Future<PendientesDeLaBarra> pendientesDeLaBarra() async =>
      PendientesDeLaBarra(ventas: sinSubir.length, otros: otrosSinSubir.length);

  @override
  Future<Set<String>> idsEnLaCola() async => {...sinSubir, ...otrosSinSubir};

  /// Si leer la cola falla: para probar que eso no se toma por "nada por entregar".
  bool fallaAlLeerLaCola = false;

  @override
  Future<List<EnLaNube>> loQueEsperaSubir(String eventoId) async {
    if (fallaAlLeerLaCola) throw StateError('la cola sin leer (prueba)');
    final filas = await filasDeLaFiesta(eventoId);
    return [
      for (final tabla in tablasDeLaRed)
        for (final f in filas[tabla] ?? const <Map<String, Object?>>[])
          if (sinSubir.contains(f['id']) || otrosSinSubir.contains(f['id']))
            EnLaNube(tabla: tabla, id: f['id'] as String, actualizada: f['updated_at']?.toString(), fila: f),
    ];
  }

  /// Cuántas entradas sacó de la cola lo que confirmó la central.
  var sacadasPorLaCentral = 0;

  @override
  Future<int> sacarDeLaCola(Iterable<EnLaNube> enLaNube) async {
    var n = 0;
    for (final e in enLaNube) {
      final fila = _filaDe(e.tabla, e.id);
      if (fila == null || fila['updated_at']?.toString() != e.actualizada) continue;
      if (sinSubir.remove(e.id) | otrosSinSubir.remove(e.id)) n++;
    }
    sacadasPorLaCentral += n;
    return n;
  }

  /// Cuántas entradas sacó de la cola lo que la central dijo que tiene (10-dic-2026).
  var entregadas = 0;

  @override
  Future<int> entregadasALaCentral(Iterable<EnLaNube> entregadas) async {
    var n = 0;
    for (final e in entregadas) {
      final fila = _filaDe(e.tabla, e.id);
      if (fila == null || fila['updated_at']?.toString() != e.actualizada) continue;
      if (sinSubir.remove(e.id) | otrosSinSubir.remove(e.id)) n++;
    }
    this.entregadas += n;
    return n;
  }

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDelCatalogo(String eventoId) async => {
        'barra_productos': [for (final p in productosGuardados) p.toMap()],
        'barra_precios': [for (final p in preciosGuardados) if (p.eventoId == eventoId) p.toMap()],
        'barra_recetas': [for (final r in recetasGuardadas) if (r.eventoId == eventoId) r.toMap()],
        'barra_recargos': [for (final r in recargosGuardados) if (r.eventoId == eventoId) r.toMap()],
      };

  /// Cuántas filas del catálogo guardó de la central.
  var catalogoDeLaCentral = 0;

  @override
  Future<bool> guardarDelCatalogo(String tabla, Map<String, Object?> fila) async {
    if (!tablasDelCatalogoDeLaPagina.contains(tabla)) return false;
    final id = fila['id'];
    if (id is! String || id.length != 36) return false;
    if (sinSubir.contains(id) || otrosSinSubir.contains(id)) return false;
    final m = Map<String, dynamic>.from(fila);
    bool poner<T>(List<T> lista, T nueva, String Function(T) idDe, Map<String, Object?> Function(T) mapa) {
      final i = lista.indexWhere((x) => idDe(x) == id);
      if (i >= 0 && !cambiaLaFila(nueva: fila, vieja: mapa(lista[i]))) return false;
      if (i >= 0) {
        lista[i] = nueva;
      } else {
        lista.add(nueva);
      }
      return true;
    }

    final cambio = switch (tabla) {
      'barra_productos' => poner(productosGuardados, ProductoBarra.fromMap(m), (p) => p.id, (p) => p.toMap()),
      'barra_precios' => poner(preciosGuardados, PrecioBarra.fromMap(m), (p) => p.id, (p) => p.toMap()),
      'barra_recetas' => poner(recetasGuardadas, RecetaBarra.fromMap(m), (r) => r.id, (r) => r.toMap()),
      'barra_recargos' => poner(recargosGuardados, RecargoBarra.fromMap(m), (r) => r.id, (r) => r.toMap()),
      _ => false,
    };
    if (cambio) catalogoDeLaCentral++;
    return cambio;
  }

  /// Como si todo hubiera subido a la nube.
  void subioTodo() {
    sinSubir.clear();
    otrosSinSubir.clear();
  }

  @override
  Future<List<ValeBarra>> valesDeLaCaja(String cajaId) async =>
      [for (final v in valesGuardados) if (v.cajaBarraId == cajaId) v];

  @override
  Future<List<ValeBarra>> vales(String eventoId) async =>
      [for (final v in valesGuardados) if (v.eventoId == eventoId) v];

  // ── Para armar los datos de la prueba ─────────────────────────────────────

  ProductoBarra producto(String nombre, {String categoria = '', int orden = 0}) {
    final p = ProductoBarra.nuevo(nombre: nombre, categoria: categoria, orden: orden, ahora: reloj());
    productosGuardados.add(p);
    return p;
  }

  PrecioBarra precio(String eventoId, ProductoBarra p, double precio, {int orden = 0, int? stock, int? aviso}) {
    final pr = PrecioBarra.para(
      eventoId: eventoId,
      productoId: p.id,
      precio: precio,
      orden: orden,
      stockInicial: stock,
      avisoStock: aviso,
      ahora: reloj(),
    );
    preciosGuardados.add(pr);
    return pr;
  }
}

/// La impresora, en memoria: anota cada papel como texto (las líneas grandes y chicas).
class PapelEnMemoria implements PapelDeLaBarra {
  final papeles = <List<String>>[];

  /// Los mismos papeles, con todas sus líneas (el logo, los precios, el QR).
  final enCrudo = <List<LineaTicket>>[];
  EstadoImpresora estado = EstadoImpresora.lista;
  bool anda = true;
  var preparadas = 0;

  /// La impresora dice que no tiene papel: no sale nada.
  bool sinRollo = false;

  @override
  bool sinPapel = false;

  /// Este equipo no tiene impresora elegida: no sale nada, y se dice eso.
  bool sinElegir = false;

  @override
  bool sinImpresora = false;

  @override
  Future<EstadoImpresora> preparar() async {
    preparadas++;
    return estado;
  }

  @override
  Future<bool> imprimir(List<LineaTicket> lineas) async {
    sinPapel = sinRollo;
    sinImpresora = sinElegir && !sinRollo;
    if (sinRollo || sinElegir || !anda) return false;
    enCrudo.add(lineas);
    papeles.add([
      for (final l in lineas)
        switch (l) {
          GrandeTicket() => l.texto,
          TextoTicket() => l.texto,
          TituloTicket() => l.texto,
          _ => '',
        },
    ]);
    return true;
  }
}

/// El recargo recordado, en memoria.
class RecargoEnMemoria extends RecargoRecordado {
  bool prendido;
  double pct;
  var guardados = 0;

  RecargoEnMemoria({this.prendido = true, this.pct = 5});

  @override
  Future<({bool prendido, double pct})> leer() async => (prendido: prendido, pct: pct);

  @override
  Future<void> guardar({required bool prendido, required double pct}) async {
    this.prendido = prendido;
    this.pct = pct;
    guardados++;
  }
}

/// El diseño recordado, en memoria.
class DisenioEnMemoria extends DisenioRecordado {
  DisenioBarra disenio;
  var guardados = 0;

  DisenioEnMemoria([this.disenio = DisenioBarra.nocheDorada]);

  @override
  Future<DisenioBarra> leer() async => disenio;

  @override
  Future<void> guardar(DisenioBarra d) async {
    disenio = d;
    guardados++;
  }
}

/// Una fiesta inventada.
Evento fiestaDePrueba(String id, String nombre, DateTime fecha, {String modalidad = 'masivo'}) => Evento(
      id: id,
      clienteId: 'c',
      tipo: 'Recepción',
      fechaEvento: fecha,
      estado: EstadoEvento.confirmado,
      modalidad: modalidad,
      encabezadoEvento: nombre,
    );

/// Todo junto, listo para un `ProviderScope`.
class BarraEnPrueba {
  final barra = BarraEnMemoria();
  final papel = PapelEnMemoria();
  final recargo = RecargoEnMemoria();
  final disenio = DisenioEnMemoria();

  /// La foto de cada producto. Por defecto ninguna (la inicial): así los tests no leen
  /// archivos. Un test la cambia para ver la foto.
  ImageProvider? Function(ProductoBarra) imagen = (_) => null;
  final eventos = <Evento>[];
  final subidas = <String>[];

  /// Lo que no es una venta y se mandó a subir ya: "tabla id".
  final subidasDeLaBarra = <String>[];

  /// Cuántas veces la tablet que espera el OK le preguntó a la nube.
  var preguntasPorElCierre = 0;

  /// Los PDF que se guardaron: el nombre del archivo y sus renglones.
  final pdfs = <({String nombre, String titulo, List<LineaTicket> lineas})>[];
  var bajadas = 0;
  bool bajaBien = true;
  DateTime? alDia;
  final aviso = AvisoALaRed();

  List<Override> get reemplazos => [
        // Las pantallas, sin la red del salón: no abren conexiones de verdad.
        redDeLaBarraHabilitadaProvider.overrideWithValue(false),
        barraDeLaRedProvider.overrideWithValue(barra),
        // Como en la app: lo que escribe la caja avisa (sin red del salón, no sale nada), así
        // la línea de VENDER vuelve a contar lo que espera subir.
        avisoALaRedProvider.overrideWithValue(aviso),
        barraDeLaCajaProvider.overrideWithValue(BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso)),
        papelDeLaBarraProvider.overrideWithValue(papel),
        recargoRecordadoProvider.overrideWithValue(recargo),
        disenioRecordadoProvider.overrideWithValue(disenio),
        imagenDelProductoProvider.overrideWithValue((p) => imagen(p)),
        eventosDeLaBarraProvider.overrideWith((ref) async => eventos),
        subirVentaProvider.overrideWithValue((v) async => subidas.add(v.id)),
        subirDeLaBarraProvider.overrideWithValue(
          (tabla, id) async => subidasDeLaBarra.add('$tabla $id'),
        ),
        bajarCierresDeLaBarraProvider.overrideWithValue(() async {
          preguntasPorElCierre++;
        }),
        guardarPdfDeLaBarraProvider.overrideWithValue(
          (lineas, {required titulo, required nombre, context}) async =>
              pdfs.add((nombre: nombre, titulo: titulo, lineas: lineas)),
        ),
        accesosBarraProvider.overrideWithValue(AccesosBarra(
          bajar: () async {
            bajadas++;
            return bajaBien;
          },
          contarFiestas: () async => (await barra.fiestasConPrecio()).length,
          contarSinSubir: barra.ventasSinSubir,
          contarPendientes: barra.pendientesDeLaBarra,
          leerAlDia: () async => alDia,
          anotarAlDia: (cuando) async => alDia = cuando,
          ahora: () => DateTime.utc(2026, 12, 5, 0, 40),
        )),
      ];

  /// Un id de evento válido.
  static String id(int n) => 'e0000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

  static String nuevoId() => UuidUtils.generate();
}

/// **Quién es quién en memoria**, para la central de las pruebas (26-nov-2026: la central
/// no deja entrar sin PIN). Cada aparato se suma con [persona] y se conecta con la
/// [credencial] de esa persona.
class QuienEsQuienEnMemoria implements QuienEsQuienEnLaBarra {
  QuienEsQuienEnMemoria({this.maestro = '2026'});

  final personas = <String, PersonaDeLaBarra>{};
  String? maestro;

  /// Suma una persona (o la reemplaza) y devuelve su credencial.
  CredencialDeLaBarra persona(String id, String nombre, {String pin = '1234', RolEnLaBarra? rol = RolEnLaBarra.cajera}) {
    personas[id] = PersonaDeLaBarra(id: id, nombre: nombre, pin: pin, rol: rol);
    return CredencialDeLaBarra.operador(id, pin);
  }

  CredencialDeLaBarra get credencialDelJefe => CredencialDeLaBarra.maestro(maestro ?? '');

  @override
  Future<PersonaDeLaBarra?> operador(String id) async => personas[id];

  @override
  Future<String?> pinMaestro() async => maestro;

  @override
  Future<bool> esEncargada(String nombre) async => personas.values
      .any((p) => p.rol == RolEnLaBarra.encargada && p.nombre.trim().toLowerCase() == nombre.trim().toLowerCase());

  @override
  Future<List<PersonaDeLaBarra>> paraLaPagina() async => [
        for (final p in personas.values)
          if (p.rol == RolEnLaBarra.encargada || p.rol == RolEnLaBarra.repositor) p,
      ];
}
