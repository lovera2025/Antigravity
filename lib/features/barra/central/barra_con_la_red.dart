import 'dart:async';

import 'package:flutter/foundation.dart';

import '../cuentas/reglas_de_la_barra.dart';
import '../datos/barra_repositorio.dart';
import 'filas_de_la_red.dart';

/// Por dónde sale a la red del salón lo que escribe este equipo. Lo pone la central de la
/// barra cuando se prende (en la notebook) o el cliente cuando arranca (en la tablet); sin
/// ninguno, no sale nada y todo sigue igual que antes.
class AvisoALaRed {
  Future<void> Function(String tabla, String id)? salida;

  /// Sube con cada cosa que este equipo escribe en la barra (también el catálogo y los
  /// precios, que no salen a la red): con eso VENDER y la notebook vuelven a contar lo que
  /// espera subir sin estar contando todo el tiempo.
  final escrituras = ValueNotifier<int>(0);

  void escribio() => escrituras.value++;

  /// **Cambió el catálogo en este equipo** (5-dic-2026: un producto, un precio, una receta
  /// o el recargo): lo pone la central prendida, que se lo manda a las cajas
  /// ([CentralBarra.difundirElCatalogo]). Sin central, nada.
  void Function()? alCambiarElCatalogo;

  void cambioElCatalogo() {
    escribio();
    alCambiarElCatalogo?.call();
  }

  void avisar(String tabla, String id) {
    escribio();
    final s = salida;
    if (s == null) return;
    unawaited(s(tabla, id).catchError((Object _) {}));
  }
}

/// La barra de este equipo, **más la red del salón**: hace lo mismo que la que envuelve
/// (la base y la cola de subida) y, después de cada cosa que escribe la caja (abrir,
/// poner el cambio, vender, anular, un vale, cerrar, la nota del cierre), se la pasa a la
/// central por [AvisoALaRed]. Vender nunca espera a la red: el aviso va después.
///
/// `test/barra_con_la_red_test.dart` lee las escrituras de `BarraDeLaCaja` y falla si
/// aparece una que no avisa.
class BarraConLaRed implements BarraDeLaCaja, BarraDelJefe, BarraDeLaRed {
  BarraConLaRed({
    required BarraDeLaCaja caja,
    required BarraDelJefe jefe,
    required BarraDeLaRed red,
    required this.aviso,
    this.rolDeQuienUsa,
  })  : _caja = caja,
        _jefe = jefe,
        _red = red;

  final BarraDeLaCaja _caja;
  final BarraDelJefe _jefe;
  final BarraDeLaRed _red;
  final AvisoALaRed aviso;

  /// **La segunda llave** (26-nov-2026): quién está usando este aparato en la barra. Con
  /// ella, lo que no le toca no se guarda aunque una pantalla lo deje ([ReglasDeLaBarra]).
  /// La app la pone siempre (`barraDeEsteEquipoProvider`); null solo en las pruebas que
  /// no miran permisos.
  final RolEnLaBarra? Function()? rolDeQuienUsa;

  void _tieneQue(bool Function(RolEnLaBarra? rol) puede, String siNo) {
    final quien = rolDeQuienUsa;
    if (quien == null) return;
    if (!puede(quien())) throw NoLeTocaEnLaBarra(siNo);
  }

  T _avisar<T>(String tabla, String id, T hecho) {
    aviso.avisar(tabla, id);
    return hecho;
  }

  // ── Lo que escribe la caja: sale a la red ─────────────────────────────────

  @override
  Future<CajaBarra> abrirCaja({
    required String eventoId,
    required String operadorId,
    required String operadorNombre,
    required int numeroCaja,
    String? sede,
    double cambioInicial = 0,
  }) async {
    _tieneQue(ReglasDeLaBarra.abreCajaYVende, 'Abren caja la cajera y la encargada');
    final caja = await _caja.abrirCaja(
      eventoId: eventoId,
      operadorId: operadorId,
      operadorNombre: operadorNombre,
      numeroCaja: numeroCaja,
      sede: sede,
      cambioInicial: cambioInicial,
    );
    return _avisar('barra_cajas', caja.id, caja);
  }

  @override
  Future<CajaBarra> ponerCambio(CajaBarra caja, double cambio, {required String quien}) async {
    final rol = rolDeQuienUsa;
    // Sin dar el porqué, solo el jefe. La cajera **y la encargada** lo ponen una vez, antes
    // de vender; después la encargada lo cambia con motivo (`anotarMovimientoDeCaja`).
    if (rol != null && !ReglasDeLaBarra.pisaElCambioInicial(rol())) {
      final yaVendio = (await _caja.ventasDeLaCaja(caja.id)).isNotEmpty;
      if (!ReglasDeLaBarra.abreCajaYVende(rol()) || !ReglasDeLaBarra.cajeraPoneElCambio(caja, yaVendio: yaVendio)) {
        throw NoLeTocaEnLaBarra(ReglasDeLaBarra.porQueNoPoneElCambio(rol()));
      }
    }
    final hecho = await _caja.ponerCambio(caja, cambio, quien: quien);
    return _avisar('barra_cajas', hecho.id, hecho);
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
    _tieneQue(ReglasDeLaBarra.abreCajaYVende, 'Venden la cajera y la encargada');
    final venta = await _caja.vender(
      caja: caja,
      renglones: renglones,
      medio: medio,
      efectivo: efectivo,
      transferencia: transferencia,
      recibe: recibe,
      recargo: recargo,
      recargoPct: recargoPct,
      quien: quien,
    );
    return _avisar('barra_ventas', venta.id, venta);
  }

  @override
  Future<AnulacionBarra> anular(
    VentaBarra venta, {
    required String motivo,
    required String quien,
    bool valeVolvio = true,
  }) async {
    _tieneQue(ReglasDeLaBarra.anula, 'Anula solo la encargada');
    final hecho = await _caja.anular(venta, motivo: motivo, quien: quien, valeVolvio: valeVolvio);
    return _avisar('barra_anulaciones', hecho.id, hecho);
  }

  /// **La encargada anula en la tablet de la cajera, con su PIN** (26-nov-2026). La
  /// pantalla ya comprobó el PIN (`laEncargadaAutoriza`); queda a nombre de [encargada].
  /// La central lo acepta de la tablet de esa caja solo si la firma es de una encargada.
  Future<AnulacionBarra> anularConLaEncargada(
    VentaBarra venta, {
    required String motivo,
    required String encargada,
    bool valeVolvio = true,
  }) async {
    final hecho = await _caja.anular(venta, motivo: motivo, quien: encargada, valeVolvio: valeVolvio);
    return _avisar('barra_anulaciones', hecho.id, hecho);
  }

  /// **El consumo personal** (6-dic-2026): lo anota quien vende (la cajera sola). Salen a
  /// la red la venta y su marca de consumo.
  @override
  Future<({VentaBarra venta, AnulacionBarra consumo})> anotarConsumo({
    required CajaBarra caja,
    required List<RenglonVenta> renglones,
    required String deQuien,
    String? nota,
    required String quien,
  }) async {
    _tieneQue(ReglasDeLaBarra.anotaConsumo, 'El consumo lo anotan la cajera y la encargada');
    final hecho = await _caja.anotarConsumo(
      caja: caja,
      renglones: renglones,
      deQuien: deQuien,
      nota: nota,
      quien: quien,
    );
    aviso.avisar('barra_ventas', hecho.venta.id);
    aviso.avisar('barra_anulaciones', hecho.consumo.id);
    return hecho;
  }

  @override
  Future<ValeBarra> anotarVale(ValeBarra vale) async {
    final hecho = await _caja.anotarVale(vale);
    return _avisar('barra_vales', hecho.id, hecho);
  }

  @override
  Future<CajaBarra> anotarCierre(CajaBarra caja, {String? nota, required String quien}) async {
    final hecho = await _caja.anotarCierre(caja, nota: nota, quien: quien);
    return _avisar('barra_cajas', hecho.id, hecho);
  }

  /// El pedido de cierre de la cajera y el OK de la encargada (v79): por la red del
  /// salón llegan al otro equipo en el momento, haya internet o no.
  ///
  /// **El OK no se lo da una cajera** (28-nov-2026, el hallazgo 5 de la revisión de los
  /// roles): aceptar un cierre o pedir que cuente de nuevo es de la encargada o del jefe.
  /// Hasta acá lo cuidaba solo la pantalla, y con un OK anotado en su propia tablet la
  /// cajera cerraba ([cerrarCaja] mira los pasos de este equipo). Pedir, cancelar y cerrar
  /// sin esperar (con su motivo) siguen siendo de quien tiene la caja.
  @override
  Future<PasoDelCierre> anotarPasoDelCierre(PasoDelCierre paso) async {
    if (paso.tipo == TipoPasoDelCierre.ok || paso.tipo == TipoPasoDelCierre.recontar) {
      _tieneQue(ReglasDeLaBarra.daElOk, 'El OK lo da la encargada');
    }
    final hecho = await _caja.anotarPasoDelCierre(paso);
    return _avisar('barra_cierres', hecho.id, hecho);
  }

  /// **LA ENCARGADA ESTÁ ACÁ**: la encargada da el OK (o pide contar de nuevo) en la
  /// tablet de la cajera, con su PIN. La pantalla ya comprobó el PIN
  /// (`laEncargadaAutoriza`) y el paso va a su nombre. La central lo acepta de la tablet
  /// de esa caja solo si la firma es de una encargada. Como [anularConLaEncargada].
  Future<PasoDelCierre> responderConLaEncargada(PasoDelCierre paso) async {
    final hecho = await _caja.anotarPasoDelCierre(paso);
    return _avisar('barra_cierres', hecho.id, hecho);
  }

  @override
  Future<CajaBarra> cerrarCaja(
    CajaBarra caja, {
    required double efectivoContado,
    required double diferencia,
    String? nota,
    required String quien,
  }) async {
    final rol = rolDeQuienUsa;
    if (rol != null) {
      // Cerrar exige el OK de la encargada (o haber cerrado sin esperar, con motivo).
      final pasos = await _caja.pasosDelCierre(caja.eventoId);
      if (!ReglasDeLaBarra.puedeCerrar(rol(), caja.id, pasos)) {
        throw const NoLeTocaEnLaBarra('Falta el OK de la encargada');
      }
    }
    final hecho = await _caja.cerrarCaja(
      caja,
      efectivoContado: efectivoContado,
      diferencia: diferencia,
      nota: nota,
      quien: quien,
    );
    return _avisar('barra_cajas', hecho.id, hecho);
  }

  /// **Sacar efectivo, dar cambio o corregir** (27-nov-2026): la encargada desde su
  /// sesión, también en su propia caja, y el jefe. Nunca la cajera ni el repositor, ni
  /// con el PIN de la encargada en la tablet de la cajera. Sale a la red del salón: la
  /// tablet de esa caja lo tiene antes de cerrar.
  @override
  Future<MovimientoDeCaja> anotarMovimientoDeCaja(MovimientoDeCaja movimiento, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.manejaLaPlataDeLasCajas, 'La plata de las cajas la maneja la encargada');
    final hecho = await _jefe.anotarMovimientoDeCaja(movimiento, quien: quien);
    return _avisar('barra_caja_movimientos', hecho.id, hecho);
  }

  // ── El stock por barra (v83): sale a la red del salón ─────────────────────

  /// **El reparto lo hace el jefe.** Va por la red del salón: las tablets de esa barra
  /// saben con cuánto arrancan aunque no haya internet.
  @override
  Future<StockEnLaBarra> guardarReparto(StockEnLaBarra reparto, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.reparteElStock, 'El reparto lo hace el jefe');
    final hecho = await _jefe.guardarReparto(reparto, quien: quien);
    return _avisar('barra_stock_barras', hecho.id, hecho);
  }

  /// **El stock lo mueve el repositor** (y el jefe): reponer, pasar de una barra a otra,
  /// faltantes, contar, entró mercadería. Sale a la red: VENDER, LAS CAJAS y la encargada
  /// lo ven al toque, sin internet.
  @override
  Future<MovimientoDeStock> anotarMovimientoDeStock(MovimientoDeStock movimiento, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.mueveElStock, 'El stock lo mueve el repositor');
    final hecho = await _jefe.anotarMovimientoDeStock(movimiento, quien: quien);
    return _avisar('barra_stock_movimientos', hecho.id, hecho);
  }

  @override
  Future<MovimientoDeStock> avisarQueVa({
    required String eventoId,
    required String productoId,
    required String barra,
    required String quien,
  }) async {
    _tieneQue(ReglasDeLaBarra.mueveElStock, 'El stock lo mueve el repositor');
    final hecho = await _jefe.avisarQueVa(eventoId: eventoId, productoId: productoId, barra: barra, quien: quien);
    return _avisar('barra_stock_movimientos', hecho.id, hecho);
  }

  @override
  Future<List<StockEnLaBarra>> repartos(String eventoId) => _jefe.repartos(eventoId);

  // ── El stock del día y los proveedores (v90) ─────────────────────────────

  @override
  Future<List<({String id, DateTime fecha, bool cancelada})>> fiestasConBarra() => _jefe.fiestasConBarra();

  @override
  Future<List<StockDelDia>> stockDelDia(String dia) => _jefe.stockDelDia(dia);

  /// Dividir el stock entre las fiestas del día: como los precios, **solo el jefe**.
  @override
  Future<StockDelDia> guardarStockDelDia(StockDelDia fila, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.cambiaCatalogoYPrecios, 'El stock lo divide el jefe');
    return _escribio(await _jefe.guardarStockDelDia(fila, quien: quien));
  }

  /// Los proveedores y lo que se les pagó (v90): **solo del jefe**, como el precio de lista.
  /// A cualquier otro, ninguno (no tira: Riverpod reintentaría y la pantalla quedaría
  /// cargando).
  bool get _veLosProveedores {
    final quien = rolDeQuienUsa;
    return quien == null || ReglasDeLaBarra.veElCostoYLaGanancia(quien());
  }

  @override
  Future<List<ProveedorBarra>> proveedores() async => _veLosProveedores ? _jefe.proveedores() : const [];

  @override
  Future<ProveedorBarra> guardarProveedor(ProveedorBarra proveedor, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.veElCostoYLaGanancia, 'Los proveedores los pone el jefe');
    return _escribio(await _jefe.guardarProveedor(proveedor, quien: quien));
  }

  @override
  Future<List<ProveedorDeProducto>> proveedoresDeProductos() async =>
      _veLosProveedores ? _jefe.proveedoresDeProductos() : const [];

  @override
  Future<ProveedorDeProducto> guardarProveedorDeProducto(ProveedorDeProducto fila, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.veElCostoYLaGanancia, 'Los proveedores los pone el jefe');
    return _escribio(await _jefe.guardarProveedorDeProducto(fila, quien: quien));
  }

  @override
  Future<List<PagoAProveedor>> pagosAProveedores() async => _veLosProveedores ? _jefe.pagosAProveedores() : const [];

  @override
  Future<List<MovimientoDeStock>> movimientosDeStock(String eventoId) => _jefe.movimientosDeStock(eventoId);

  // ── Lo del jefe: el catálogo, los precios y el recargo van por la nube ───────

  T _escribio<T>(T hecho) {
    aviso.escribio();
    return hecho;
  }

  /// Un guardado del catálogo: cuenta como escritura y, con la central prendida en este
  /// equipo, les llega a las cajas.
  T _cambioElCatalogo<T>(T hecho) {
    aviso.cambioElCatalogo();
    return hecho;
  }

  @override
  Future<ProductoBarra> guardarProducto(ProductoBarra producto, {required String quien}) async {
    _tieneQue(ReglasDeLaBarra.cambiaCatalogoYPrecios, 'El catálogo lo cambia el jefe');
    return _cambioElCatalogo(await _jefe.guardarProducto(producto, quien: quien));
  }

  @override
  Future<PrecioBarra> guardarPrecio(PrecioBarra precio, {required String quien, bool soloSiNoEsta = false}) async {
    _tieneQue(ReglasDeLaBarra.cambiaCatalogoYPrecios, 'Los precios los cambia el jefe');
    return _cambioElCatalogo(await _jefe.guardarPrecio(precio, quien: quien, soloSiNoEsta: soloSiNoEsta));
  }

  /// La receta de un trago y el precio de lista: **solo el jefe** (audio 77). Van por la
  /// nube; la receta, además, la central se la manda a las cajas con el catálogo
  /// (5-dic-2026). El precio de lista nunca.
  @override
  Future<RecetaBarra> guardarReceta(RecetaBarra receta, {required String quien, bool soloSiNoEsta = false}) async {
    _tieneQue(ReglasDeLaBarra.veElCostoYLaGanancia, 'Las recetas las pone el jefe');
    return _cambioElCatalogo(await _jefe.guardarReceta(receta, quien: quien, soloSiNoEsta: soloSiNoEsta));
  }

  @override
  Future<CostoBarra> guardarCosto(CostoBarra costo, {required String quien, bool soloSiNoEsta = false}) async {
    _tieneQue(ReglasDeLaBarra.veElCostoYLaGanancia, 'El precio de lista lo pone el jefe');
    return _escribio(await _jefe.guardarCosto(costo, quien: quien, soloSiNoEsta: soloSiNoEsta));
  }

  @override
  Future<List<CostoBarra>> costos(String eventoId) async {
    // Leer el precio de lista también es solo del jefe (27-nov-2026): la pantalla ya no
    // lo muestra, y esto hace que una pantalla nueva que se equivoque no lo pueda leer.
    // No pregunta nada: mira quién entró en este aparato.
    final quien = rolDeQuienUsa;
    if (quien != null && !ReglasDeLaBarra.veElCostoYLaGanancia(quien())) return const [];
    return _jefe.costos(eventoId);
  }

  @override
  Future<RecargoBarra> guardarRecargo(RecargoBarra recargo, {required String quien, bool soloSiNoEsta = false}) async {
    _tieneQue(ReglasDeLaBarra.cambiaCatalogoYPrecios, 'El recargo lo cambia el jefe');
    return _cambioElCatalogo(await _jefe.guardarRecargo(recargo, quien: quien, soloSiNoEsta: soloSiNoEsta));
  }

  @override
  Future<List<CajaBarra>> cajas(String eventoId) => _jefe.cajas(eventoId);

  @override
  Future<List<ValeBarra>> vales(String eventoId) => _jefe.vales(eventoId);

  // ── Lo que solo lee ────────────────────────────────────────────────────────

  @override
  Future<List<ProductoBarra>> productos({bool conBajas = false}) => _caja.productos(conBajas: conBajas);

  @override
  Future<List<PrecioBarra>> precios(String eventoId, {bool conBajas = false}) =>
      _caja.precios(eventoId, conBajas: conBajas);

  @override
  Future<Set<String>> fiestasConPrecio() => _caja.fiestasConPrecio();

  @override
  Future<List<RecetaBarra>> recetas(String eventoId) => _caja.recetas(eventoId);

  @override
  Future<Set<String>> tragosConReceta(String eventoId) => _jefe.tragosConReceta(eventoId);

  @override
  Future<RecargoBarra?> recargo(String eventoId) => _caja.recargo(eventoId);

  @override
  Future<List<CajaBarra>> cajasAbiertas(String eventoId) => _caja.cajasAbiertas(eventoId);

  @override
  Future<int> ventasSinSubir() => _caja.ventasSinSubir();

  @override
  Future<CajaBarra?> cajaAbierta({
    required String eventoId,
    required String operadorId,
    DiaDeOperacion? desdeLaNoche,
  }) =>
      _caja.cajaAbierta(eventoId: eventoId, operadorId: operadorId, desdeLaNoche: desdeLaNoche);

  @override
  Future<List<VentaBarra>> ventas(String eventoId) => _caja.ventas(eventoId);

  @override
  Future<List<AnulacionBarra>> anulaciones(String eventoId) => _caja.anulaciones(eventoId);

  @override
  Future<List<VentaBarra>> ventasDeLaCaja(String cajaId) => _caja.ventasDeLaCaja(cajaId);

  @override
  Future<List<AnulacionBarra>> anulacionesDeLaCaja(String cajaId) => _caja.anulacionesDeLaCaja(cajaId);

  @override
  Future<List<ValeBarra>> valesDeLaCaja(String cajaId) => _caja.valesDeLaCaja(cajaId);

  @override
  Future<List<PasoDelCierre>> pasosDelCierre(String eventoId) => _caja.pasosDelCierre(eventoId);

  @override
  Future<List<MovimientoDeCaja>> movimientosDeCaja(String eventoId) => _jefe.movimientosDeCaja(eventoId);

  @override
  Future<List<MovimientoDeCaja>> movimientosDeLaCaja(String cajaId) => _caja.movimientosDeLaCaja(cajaId);

  // ── La red ─────────────────────────────────────────────────────────────────

  @override
  Future<bool> guardarDeOtroEquipo(String tabla, Map<String, Object?> fila) =>
      _red.guardarDeOtroEquipo(tabla, fila);

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiesta(String eventoId) =>
      _red.filasDeLaFiesta(eventoId);

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiestaEnteras(String eventoId) =>
      _red.filasDeLaFiestaEnteras(eventoId);

  @override
  Future<bool> guardarDeLaPagina(String tabla, Map<String, Object?> fila) => _red.guardarDeLaPagina(tabla, fila);

  @override
  Future<Set<String>> idsEnLaCola() => _red.idsEnLaCola();

  @override
  Future<List<EnLaNube>> loQueEsperaSubir(String eventoId) => _red.loQueEsperaSubir(eventoId);

  @override
  Future<int> sacarDeLaCola(Iterable<EnLaNube> enLaNube) => _red.sacarDeLaCola(enLaNube);

  @override
  Future<int> entregadasALaCentral(Iterable<EnLaNube> entregadas) => _red.entregadasALaCentral(entregadas);

  @override
  Future<Map<String, List<Map<String, Object?>>>> filasDelCatalogo(String eventoId) => _red.filasDelCatalogo(eventoId);

  @override
  Future<bool> guardarDelCatalogo(String tabla, Map<String, Object?> fila) => _red.guardarDelCatalogo(tabla, fila);

  @override
  Future<Map<String, Object?>?> filaDeLaRed(String tabla, String id) => _red.filaDeLaRed(tabla, id);

  @override
  Future<PendientesDeLaBarra> pendientesDeLaBarra() => _red.pendientesDeLaBarra();
}
