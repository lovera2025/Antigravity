import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../../eventos/utils/evento_presentacion.dart';
import '../central/central_barra_provider.dart';
import '../central/linea_de_la_caja.dart';
import '../cuentas/cobro_barra.dart';
import '../cuentas/cuenta_barra.dart';
import '../cuentas/dia_de_operacion.dart';
import '../cuentas/pesos.dart';
import '../cuentas/recetas_de_la_barra.dart';
import '../cuentas/reglas_de_la_barra.dart';
import '../cuentas/silla_de_la_puerta.dart' show esSillaDeLaPuerta;
import '../cuentas/stock_para_vender.dart';
import '../cuentas/stock_por_barra.dart';
import '../repositor/stock_de_la_fiesta.dart' show LasHermanasDelDia;
import '../datos/barra_repositorio.dart';
import '../estilos/disenio_barra.dart';
import '../impresion/impresora_bluetooth.dart';
import '../providers/barra_del_jefe_provider.dart';
import '../providers/barra_providers.dart';
import '../repositor/texto_del_stock.dart';
import '../services/barras_del_salon.dart';
import '../services/imagen_de_producto.dart';
import '../services/pantalla_despierta.dart';
import '../services/productos_para_vender.dart';
import 'aviso_de_la_noche.dart';
import 'cerrar_caja_barra_screen.dart';
import 'cobrar_hoja.dart';
import 'elegir_disenio.dart';
import 'elegir_impresora_screen.dart';
import 'ok_del_cierre.dart';
import 'pesos_enteros_formatter.dart';
import 'tarjeta_producto.dart';
import 'vales_de_la_venta_screen.dart';
import 'ventas_de_la_caja_screen.dart';

/// VENDER: se tocan los productos y se arma la cuenta; debajo del total, **EFECTIVO,
/// TRANSFERENCIA y MIXTO** abren su cobro (pedido del 3-nov: sin un COBRAR que después
/// pregunte el medio). Al confirmar se guarda la venta (antes de imprimir: sin
/// impresora, igual queda), sube si hay internet y siguen los vales.
///
/// **Se adapta al ancho** (`CortesPantalla`): en el celular los productos arriba y la
/// cuenta abajo, con el total y los tres botones siempre a la vista; en la tablet y la
/// PC, lado a lado.
///
/// **Con el diseño de este equipo** (Noche dorada o Mostrador, `disenio_barra.dart`):
/// el tema va acá arriba, así la pantalla de adentro abre la hoja de cobro y los
/// avisos con sus colores.
class VenderScreen extends ConsumerWidget {
  final Evento fiesta;
  final CajaBarra caja;

  const VenderScreen({super.key, required this.fiesta, required this.caja});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disenio = ref.watch(disenioDeLaBarraProvider);
    return Theme(
      data: temaDeVender(disenio, base: Theme.of(context)),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: TemaBarra.de(disenio).fondo),
        child: _Vender(fiesta: fiesta, caja: caja),
      ),
    );
  }
}

class _Vender extends ConsumerStatefulWidget {
  final Evento fiesta;
  final CajaBarra caja;

  const _Vender({required this.fiesta, required this.caja});

  @override
  ConsumerState<_Vender> createState() => _VenderState();
}

class _VenderState extends ConsumerState<_Vender> with WidgetsBindingObserver {
  List<ProductoEnVenta> _productos = const [];

  /// El stock como lo mira esta caja: lo repartido en su barra, y si no, el general.
  /// Lleva las recetas (v84): el Speed de cada vodka baja del stock.
  StockParaVender _stock = StockParaVender.nada;

  /// Lo que llegó a esta barra (reposiciones y traspasos) y la cajera todavía no vio:
  /// "Se repusieron…", con su OK. Lo que ya estaba al abrir VENDER no se avisa.
  List<MovimientoDeStock> _repuesto = const [];
  Set<String>? _llegadasVistas;
  bool _cargando = true;

  /// Si esta caja ya vendió algo: con eso la cajera ya no pone el cambio.
  bool _vendioAlgo = false;
  CuentaBarra _cuenta = CuentaBarra.vacia;
  late CajaBarra _caja = widget.caja;
  final _buscador = TextEditingController();
  String _busqueda = '';
  String? _categoria;
  EstadoImpresora? _impresora;
  bool _cobrando = false;

  /// En el celular, si la cuenta está desplegada.
  bool _cuentaAbierta = false;

  /// Los productos sin stock que la cajera dijo que se venden igual, en esta cuenta.
  final _sinStockIgual = <String>{};

  String get _fiesta => EventoPresentacion.tituloPrincipal(widget.fiesta);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // En la tablet, la pantalla no se apaga mientras se vende.
    unawaited(PantallaDespierta.mantener(true));
    unawaited(_cargar());
    unawaited(_prepararImpresora());
    // Cuando bajan ventas de las otras cajas (de la nube o de la central de la barra),
    // "Quedan" se pone al día solo.
    ref.listenManual(operationalSyncRevisionProvider, (_, _) => unawaited(_cargar()));
    // La central de la barra: esta caja la busca por el wifi del salón.
    final caja = widget.caja;
    unawaited(ref.read(clienteDeLaBarraProvider.notifier).arrancar(
          eventoId: widget.fiesta.id,
          nombreCaja: 'Caja ${caja.numeroCaja}${caja.operadorNombre == null ? '' : ' · ${caja.operadorNombre}'}',
          // La central de su barra (25-nov-2026): cada barra tiene su notebook.
          barra: caja.sede,
        ));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(PantallaDespierta.mantener(false));
    _buscador.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_prepararImpresora());
  }

  Future<void> _cargar() async {
    final barra = ref.read(barraDeLaCajaProvider);
    final productos = await barra.productos();
    final precios = await barra.precios(widget.fiesta.id);
    // Para el stock, también lo sin tildar (5-dic-2026): el Speed que va solo adentro del
    // vodka lleva stock aunque no se venda suelto.
    final preciosDelStock = await barra.precios(widget.fiesta.id, conBajas: true);
    // El stock es general: lo descuentan todas las cajas de la fiesta, no solo esta, pero
    // **solo las de esta noche** (25-nov-2026): lo vendido en una caja de prueba de otro
    // día no descuenta.
    final ventas = await barra.ventas(widget.fiesta.id);
    final anulaciones = await barra.anulaciones(widget.fiesta.id);
    final cajas = await barra.cajas(widget.fiesta.id);
    final recetas = RecetasDeLaBarra.de(await barra.recetas(widget.fiesta.id), eventoId: widget.fiesta.id);
    // El stock repartido por barra (v83): con cuánto arrancó la de esta caja y lo que
    // movió el repositor.
    final repartos = await barra.repartos(widget.fiesta.id);
    final movimientos = await barra.movimientosDeStock(widget.fiesta.id);
    // Las fiestas del mismo día comparten el stock mientras el jefe no lo divida
    // (8-dic-2026): el "Quedan" de lo compartido resta lo vendido en todas. Lo que frena
    // la venta no cambia (lo repartido en esta barra).
    final hermanas = barra is BarraDelJefe
        ? await LasHermanasDelDia.leer(
            barra as BarraDelJefe,
            eventoId: widget.fiesta.id,
            fecha: widget.fiesta.fechaEvento,
            precios: preciosDelStock,
          )
        : LasHermanasDelDia.ninguna;
    if (!mounted) return;
    // La caja de esta pantalla también, por si todavía no está entre las leídas.
    final deLaNoche = CajasPorDia.de([widget.caja, ...cajas.where((c) => c.id != widget.caja.id)]);
    final dia = DiaDeOperacion.deLaCaja(widget.caja);
    final miBarra = barraDe(widget.caja.sede);
    // "Se repusieron…", solo lo de esta noche: lo de una práctica de otro día no se avisa.
    final llegadas = StockParaVender.llegadasA(miBarra, StockPorBarra.movimientosDeLaNoche(movimientos, dia));
    final vistas = _llegadasVistas ??= {for (final m in llegadas) m.id};
    setState(() {
      _productos = productosParaVender(productos, precios, eventoId: widget.fiesta.id);
      _vendioAlgo = ventas.any((v) => v.cajaBarraId == widget.caja.id);
      _repuesto = [
        for (final m in llegadas)
          if (!vistas.contains(m.id)) m,
      ];
      final porBarra = hermanas.compartir(
        StockPorBarra.deLaNoche(
          eventoId: widget.fiesta.id,
          precios: preciosDelStock,
          repartos: repartos,
          movimientos: movimientos,
          // Con lo que va entero adentro de los tragos (el Speed del vodka).
          ventas: recetas.paraElStock(ventas),
          anulaciones: anulaciones,
          cajas: deLaNoche,
          dia: dia,
        ),
        dia,
      );
      _stock = StockParaVender(
        // Lo no repartido en esta barra se cuenta con **el total** (5-dic-2026): lo cargado
        // más lo que entró menos todo lo vendido y lo que faltó. El mismo número que STOCK.
        general: porBarra.totales,
        porBarra: porBarra,
        barra: miBarra,
        recetas: recetas,
      );
      _cargando = false;
    });
  }

  /// Si esta caja sabe lo que pasa en las demás: está conectada a la central de su
  /// barra, o es la notebook que la tiene prendida. Sin eso no sabe si repusieron.
  bool get _conSenial => ref.read(hayCentralALaVistaProvider)(widget.fiesta.id);

  Future<void> _prepararImpresora() async {
    final estado = await ref.read(papelDeLaBarraProvider).preparar();
    if (mounted) setState(() => _impresora = estado);
  }

  /// Lo que queda de un producto para seguir sumándolo a esta cuenta: en la barra de
  /// esta caja si el jefe lo repartió ahí, y si no lo cargado menos lo vendido por todas
  /// las cajas. Un trago con algo entero (el vodka con su Speed) alcanza para lo menor
  /// entre su stock y lo que dé eso. Null: no se controla. La cuenta es [StockParaVender].
  int? _quedan(String productoId) => _stock.quedan(productoId, _cuenta);

  /// Suma uno. Sin stock: lo repartido en esta barra **no se vende con señal** y **sin
  /// señal avisa en rojo y deja** (la caja no sabe si repusieron); el stock general de
  /// siempre pregunta (una vez por producto y por cuenta).
  Future<void> _sumar(ProductoEnVenta p) async {
    final freno = _stock.alSumar(p.id, _cuenta, conSenial: _conSenial);
    if (freno == FrenoDeStock.noSeVende) {
      await _avisarQueNoQueda(p);
      return;
    }
    if (freno == FrenoDeStock.sinSenial && !_sinStockIgual.contains(p.id)) {
      final igual = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('sin_stock_sin_senial'),
          icon: Icon(Icons.wifi_off, color: Theme.of(ctx).colorScheme.error),
          title: Text('No queda ${p.nombre.toLowerCase()} · sin señal'),
          content: Text(
            'Esta caja no está conectada a la central: no sé si repusieron.\n\n'
            'Si hay en la barra, vendé. Lo que se venda de más se descuenta de lo que se reponga.',
            key: const Key('sin_stock_sin_senial_texto'),
            style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontWeight: FontWeight.w600),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('NO HAY')),
            FilledButton(
              key: const Key('sin_stock_sin_senial_vender'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('HAY, VENDER'),
            ),
          ],
        ),
      );
      if (igual != true || !mounted) return;
      _sinStockIgual.add(p.id);
    }
    if (freno == FrenoDeStock.pregunta && !_sinStockIgual.contains(p.id)) {
      final igual = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('sin_stock'),
          title: Text('No queda ${p.nombre.toLowerCase()}'),
          content: const Text(
            'Según lo que cargó el jefe ya se vendieron todos. Si hay, se puede vender igual.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('NO')),
            FilledButton(
              key: const Key('sin_stock_vender_igual'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('VENDER IGUAL'),
            ),
          ],
        ),
      );
      if (igual != true || !mounted) return;
      _sinStockIgual.add(p.id);
    }
    setState(() {
      _cuenta = _cuenta.sumar(productoId: p.id, nombre: p.nombre, precio: p.precio.precio);
    });
  }

  void _vaciar() => setState(() {
        _cuenta = CuentaBarra.vacia;
        _cuentaAbierta = false;
        _sinStockIgual.clear();
      });

  Future<void> _cobrar(MedioBarra medio) async {
    if (_cuenta.estaVacia || _cobrando) return;
    setState(() => _cobrando = true);
    try {
      // Con señal, lo repartido en esta barra se mira otra vez antes de cobrar: otra caja
      // pudo vender las últimas mientras se armaba la cuenta.
      await _cargar();
      if (!mounted) return;
      if (_conSenial) {
        final falta = _stock.noAlcanzaPara(_cuenta);
        if (falta.isNotEmpty) {
          await _avisarQueNoAlcanza(falta);
          return;
        }
      }
      final recordado = await ref.read(recargoRecordadoProvider).leer();
      final deLaFiesta = await ref.read(barraDeLaCajaProvider).recargo(_caja.eventoId);
      if (!mounted) return;
      final arranque = recargoDeArranque(deLaFiesta, recordado);
      // El consumo personal (6-dic-2026): lo ofrece a quien vende, con los nombres que ya
      // se anotaron en esta caja.
      final consumo = ReglasDeLaBarra.anotaConsumo(ref.read(rolEnLaBarraProvider))
          ? await _opcionDeConsumo()
          : null;
      if (!mounted) return;
      final r = await pedirCobroOConsumo(
        context,
        total: _cuenta.total,
        medio: medio,
        recargoPrendido: arranque.prendido,
        recargoPct: arranque.pct,
        consumo: consumo,
      );
      if (r == null || !mounted) return;
      if (r is ConsumoPedido) {
        await _anotarConsumo(r);
        return;
      }
      final cobro = r as CobroBarra;
      if (medio != MedioBarra.efectivo) {
        await ref
            .read(recargoRecordadoProvider)
            .guardar(prendido: cobro.recargoPrendido, pct: cobro.recargoPct);
      }
      await _guardar(cobro);
    } finally {
      if (mounted) setState(() => _cobrando = false);
    }
  }

  /// Lo que ofrece el cobro para el consumo personal: los nombres ya anotados en esta caja
  /// (el último primero) y, con una silla de la noche, por qué no.
  Future<OpcionDeConsumo> _opcionDeConsumo() async {
    final nombres = <String>[];
    try {
      final anulaciones = await ref.read(barraDeLaCajaProvider).anulacionesDeLaCaja(_caja.id);
      final consumos = [for (final a in anulaciones) if (a.esConsumo) a]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final a in consumos) {
        final q = a.quienConsumio;
        if (q != null && q.isNotEmpty && !nombres.any((n) => n.toLowerCase() == q.toLowerCase())) nombres.add(q);
      }
    } catch (_) {
      // Sin los nombres, se escribe.
    }
    final hayUnaSilla = _cuenta.renglones.any((r) => esSillaDeLaPuerta(r.nombre));
    return OpcionDeConsumo(
      nombres: nombres,
      porQueNo: hayUnaSilla ? 'Las sillas de la noche se cobran siempre' : null,
      resumen: [for (final r in _cuenta.renglones) '${r.cantidad} ${r.nombre}'].join(' · '),
    );
  }

  /// **Anota el consumo personal** (6-dic-2026): la venta y su marca, juntas; los vales
  /// salen con CONSUMO y el nombre.
  Future<void> _anotarConsumo(ConsumoPedido c) async {
    final ({VentaBarra venta, AnulacionBarra consumo}) hecho;
    try {
      hecho = await ref.read(barraDeLaCajaProvider).anotarConsumo(
            caja: _caja,
            renglones: _cuenta.renglones,
            deQuien: c.deQuien,
            nota: c.nota,
            quien: ref.read(appRoleProvider).operador?.nombre ?? _caja.operadorNombre ?? 'Barra',
          );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se anotó el consumo. Probá de nuevo.')),
        );
      }
      return;
    }
    unawaited(ref.read(subirVentaProvider)(hecho.venta));
    unawaited(ref.read(subirDeLaBarraProvider)('barra_anulaciones', hecho.consumo.id));
    if (!mounted) return;
    _vendioAlgo = true;
    _vaciar();
    final tema = Theme.of(context);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Theme(
        data: tema,
        child: ValesDeLaVentaScreen(
          venta: hecho.venta,
          caja: _caja,
          fiesta: _fiesta,
          consumoDe: hecho.consumo.quienConsumio,
        ),
      ),
    ));
    if (mounted) unawaited(_cargar());
  }

  Future<void> _guardar(CobroBarra cobro) async {
    final VentaBarra venta;
    try {
      venta = await ref.read(barraDeLaCajaProvider).vender(
            caja: _caja,
            renglones: _cuenta.renglones,
            medio: cobro.medio,
            efectivo: cobro.efectivo,
            transferencia: cobro.transfiere,
            recibe: cobro.recibeQueCuenta,
            recargo: cobro.recargo,
            recargoPct: cobro.recargoPctQueQueda,
            quien: ref.read(appRoleProvider).operador?.nombre ?? _caja.operadorNombre ?? 'Barra',
          );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se guardó la venta. Probá de nuevo.')),
        );
      }
      return;
    }
    unawaited(ref.read(subirVentaProvider)(venta));
    if (!mounted) return;
    _vendioAlgo = true;
    _vaciar();
    // La pantalla de los vales es otra ruta: lleva el tema de VENDER a mano.
    final tema = Theme.of(context);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Theme(
        data: tema,
        child: ValesDeLaVentaScreen(venta: venta, caja: _caja, fiesta: _fiesta),
      ),
    ));
    if (mounted) unawaited(_cargar());
  }

  /// Cerrar la caja: contar a ciegas y ver el cierre. Si quedó cerrada, VENDER se va y
  /// vuelve al inicio de la barra: con la caja cerrada no se vende.
  Future<void> _cerrarCaja() async {
    final tema = Theme.of(context);
    final cerrada = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => Theme(
        data: tema,
        child: CerrarCajaBarraScreen(caja: _caja, fiesta: _fiesta),
      ),
    ));
    if (cerrada == true && mounted) Navigator.of(context).pop();
  }

  /// VENTAS: las ventas de esta caja, para reimprimir, imprimir lo que faltó, sacar el
  /// ticket o anular. Al volver, "Quedan" se pone al día (una anulada devuelve stock).
  Future<void> _verVentas() async {
    final tema = Theme.of(context);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Theme(
        data: tema,
        child: VentasDeLaCajaScreen(caja: _caja, fiesta: _fiesta),
      ),
    ));
    if (mounted) unawaited(_cargar());
  }

  /// **El cambio: una sola vez** (26-nov-2026), si abrió sin cambio y todavía no vendió.
  /// Después, la encargada lo cambia desde LAS CAJAS **con el motivo, también el de su
  /// propia caja** (27-nov-2026); acá, sin motivo, solo el jefe.
  bool get _poneElCambio {
    final rol = ref.watch(rolEnLaBarraProvider);
    if (ReglasDeLaBarra.pisaElCambioInicial(rol)) return true;
    return ReglasDeLaBarra.cajeraPoneElCambio(_caja, yaVendio: _vendioAlgo);
  }

  Future<void> _ponerCambio() async {
    final monto = await showDialog<int>(
      context: context,
      builder: (_) => _CambioDialog(cambio: _caja.cambioInicial),
    );
    if (monto == null || !mounted) return;
    try {
      final caja = await ref.read(barraDeLaCajaProvider).ponerCambio(
            _caja,
            monto.toDouble(),
            quien: ref.read(appRoleProvider).operador?.nombre ?? 'Barra',
          );
      if (mounted) setState(() => _caja = caja);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se guardó el cambio. Probá de nuevo.')),
        );
      }
    }
  }

  Future<void> _elegirImpresora() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ElegirImpresoraScreen(
        impresora: ref.read(impresoraDeLaBarraProvider),
        papel: ref.read(papelDeLaBarraProvider),
      ),
    ));
    if (mounted) unawaited(_prepararImpresora());
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final celular = CortesPantalla.esCelular(ancho);
    final pc = CortesPantalla.esPc(ancho);
    final nombre = _caja.operadorNombre;
    final impresoraLista = _impresora == EstadoImpresora.lista;

    return Scaffold(
      // El degradé del diseño lo pinta VenderScreen, detrás.
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Caja ${_caja.numeroCaja}${nombre == null ? '' : ' · $nombre'}',
              key: const Key('vender_titulo'),
              overflow: TextOverflow.ellipsis,
            ),
            Text(_fiesta, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('vender_ventas'),
            tooltip: 'Ventas de esta caja: reimprimir, ticket, anular',
            onPressed: _verVentas,
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          IconButton(
            key: const Key('vender_disenio'),
            tooltip: 'Cómo se ve',
            onPressed: () => elegirDisenio(context, ref, muestra: _productos.firstOrNull),
            icon: const Icon(Icons.palette_outlined),
          ),
          IconButton(
            key: const Key('vender_cambio'),
            tooltip: _poneElCambio
                ? (_caja.cambioInicial > 0 ? 'Cambio inicial: ${pesos(_caja.cambioInicial)}' : 'Poner el cambio inicial')
                : ReglasDeLaBarra.porQueNoPoneElCambio(ref.watch(rolEnLaBarraProvider)),
            onPressed: _poneElCambio ? _ponerCambio : null,
            icon: Badge(
              isLabelVisible: _caja.cambioInicial > 0,
              smallSize: 8,
              child: const Icon(Icons.savings_outlined),
            ),
          ),
          IconButton(
            key: const Key('vender_impresora'),
            tooltip: impresoraLista ? 'Impresora conectada' : 'Elegir o conectar la impresora',
            onPressed: _elegirImpresora,
            icon: Icon(
              impresoraLista ? Icons.print : Icons.print_disabled_outlined,
              color: impresoraLista ? TemaBarra.of(context).bien : TemaBarra.of(context).textoSuave,
            ),
          ),
          IconButton(
            key: const Key('vender_cerrar'),
            tooltip: 'Cerrar la caja',
            onPressed: _cerrarCaja,
            icon: const Icon(Icons.lock_outline),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : celular
              ? Column(
                  children: [
                    const LineaDeLaCaja(),
                    // Una caja de otra noche, o el reloj de la tablet corrido (26-nov-2026).
                    AvisoDeLaNoche(caja: _caja),
                    // A la encargada: "la Caja 2 pide cerrar" (a una cajera común, nada).
                    AvisoDePedidosDeCierre(eventoId: _caja.eventoId, exceptoCajaId: _caja.id),
                    ..._avisosDelStock(),
                    _filtros(),
                    Expanded(child: _grilla(2)),
                    _cuentaCelular(),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          // Lo que espera subir ("Todo subido") y la central de la barra.
                          const LineaDeLaCaja(),
                          AvisoDeLaNoche(caja: _caja),
                          AvisoDePedidosDeCierre(eventoId: _caja.eventoId, exceptoCajaId: _caja.id),
                          ..._avisosDelStock(),
                          _filtros(),
                          Expanded(child: _grilla(pc ? 4 : 3)),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    SizedBox(
                      width: pc ? 420 : ancho * 0.4,
                      child: ColoredBox(color: TemaBarra.of(context).panel, child: _cuentaCompleta()),
                    ),
                  ],
                ),
    );
  }

  String _nombreDe(String productoId) {
    for (final p in _productos) {
      if (p.id == productoId) return p.nombre;
    }
    return 'Producto';
  }

  /// Con señal y sin stock en esta barra: no se vende. Un solo botón.
  Future<void> _avisarQueNoQueda(ProductoEnVenta p) async {
    final barra = _stock.barra ?? 'la barra';
    // Lo que falta puede ser lo que lleva entero (el Speed del vodka).
    final viene = [
      for (final e in _stock.enCamino)
        if (e.productoId == p.id || _stock.recetas.enteros(p.id).containsKey(e.productoId)) e,
    ].firstOrNull;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('sin_stock_no_se_vende'),
        title: Text('No queda ${p.nombre.toLowerCase()} en $barra'),
        content: Text(
          viene == null
              ? 'Sin stock no se vende. Pedile al repositor que reponga.'
              : 'Sin stock no se vende. ${viene.quien ?? 'El repositor'} ya está en camino.',
          key: const Key('sin_stock_no_se_vende_texto'),
        ),
        actions: [
          FilledButton(
            key: const Key('sin_stock_entendido'),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  /// Al cobrar, con señal: otra caja vendió las últimas y la cuenta ya no entra.
  Future<void> _avisarQueNoAlcanza(Map<String, int> falta) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('no_alcanza_el_stock'),
        title: const Text('Ya no alcanza'),
        content: Text(
          [
            for (final e in falta.entries)
              '${_nombreDe(e.key)}: ${e.value == 0 ? 'no queda' : (e.value == 1 ? 'queda 1' : 'quedan ${e.value}')}.',
            'Sacalo de la cuenta o pedile al repositor que reponga.',
          ].join('\n'),
          key: const Key('no_alcanza_el_stock_texto'),
        ),
        actions: [
          FilledButton(
            key: const Key('no_alcanza_entendido'),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  /// Lo del repositor para esta barra: "está en camino" (se va solo cuando repone o
  /// avisa que no va) y "Se repusieron…", que queda hasta que la cajera toca OK.
  List<Widget> _avisosDelStock() {
    final tema = Theme.of(context).colorScheme;
    Widget franja({required Key clave, required IconData icono, required String texto, Widget? boton}) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tema.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              child: Row(
                children: [
                  Icon(icono, size: 20, color: tema.onSecondaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      texto,
                      key: clave,
                      style: TextStyle(color: tema.onSecondaryContainer, fontWeight: FontWeight.w600),
                    ),
                  ),
                  ?boton,
                ],
              ),
            ),
          ),
        );
    return [
      for (final e in _stock.enCamino)
        franja(
          clave: Key('vender_en_camino_${e.productoId}'),
          icono: Icons.directions_walk,
          texto: '${e.quien ?? 'El repositor'} está en camino con ${_nombreDe(e.productoId).toLowerCase()}',
        ),
      for (final m in _repuesto)
        franja(
          clave: Key('vender_repuesto_${m.id}'),
          icono: Icons.inventory_2_outlined,
          texto: seRepusieron(
            m,
            _nombreDe(m.productoId).toLowerCase(),
            quedan: _stock.enLaBarra(m.productoId) ? _stock.quedaSolo(m.productoId) : null,
          ),
          boton: TextButton(
            key: Key('vender_repuesto_ok_${m.id}'),
            onPressed: () => setState(() {
              _llegadasVistas?.add(m.id);
              _repuesto = [
                for (final r in _repuesto)
                  if (r.id != m.id) r,
              ];
            }),
            child: const Text('OK'),
          ),
        ),
    ];
  }

  Widget _filtros() {
    final categorias = categoriasDe(_productos);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          TextField(
            key: const Key('vender_buscar'),
            controller: _buscador,
            decoration: InputDecoration(
              hintText: 'Buscar un producto',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busqueda.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar la búsqueda',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _buscador.clear();
                        _busqueda = '';
                      }),
                    ),
              isDense: true,
            ),
            onChanged: (t) => setState(() => _busqueda = t),
          ),
          if (categorias.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in [null, ...categorias])
                    Padding(
                      padding: const EdgeInsets.only(right: 6, top: 6),
                      child: ChoiceChip(
                        key: Key('vender_categoria_${c ?? 'todo'}'),
                        label: Text(c ?? 'Todo'),
                        selected: _categoria == c,
                        onSelected: (_) => setState(() => _categoria = c),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _grilla(int columnas) {
    final lista = filtrarProductos(_productos, busqueda: _busqueda, categoria: _categoria);
    if (_productos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Esta fiesta no tiene productos con precio.', textAlign: TextAlign.center),
        ),
      );
    }
    if (lista.isEmpty) {
      return Center(
        key: const Key('vender_sin_resultados'),
        child: Text(_busqueda.trim().isEmpty
            ? 'No hay productos en esta categoría.'
            : 'Ningún producto con "${_busqueda.trim()}".'),
      );
    }
    final disenio = TemaBarra.of(context).disenio;
    const espacio = 10.0;
    const margen = 12.0;
    return LayoutBuilder(
      builder: (context, lugar) {
        // El alto sale del ancho de cada tarjeta: la foto va en 4:3 y debajo el
        // precio (y en Mostrador el nombre y el − n +). Así no se desborda en
        // ningún tamaño ni con el equipo acostado.
        // Una tarjeta nunca más angosta que [TarjetaProducto.anchoMinimo] (28-nov-2026: en
        // una tablet de 600 parada, tres columnas dejaban el − n + afuera): con menos
        // lugar van menos columnas, nunca menos de dos.
        var cols = columnas;
        double anchoDe(int n) => (lugar.maxWidth - margen * 2 - espacio * (n - 1)) / n;
        while (cols > 2 && anchoDe(cols) < TarjetaProducto.anchoMinimo) {
          cols--;
        }
        final anchoTarjeta = anchoDe(cols);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(margen, 4, margen, margen),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: espacio,
            crossAxisSpacing: espacio,
            mainAxisExtent: TarjetaProducto.alto(disenio, anchoTarjeta),
          ),
          itemCount: lista.length,
          itemBuilder: (_, i) => _tarjeta(lista[i]),
        );
      },
    );
  }

  Widget _tarjeta(ProductoEnVenta p) {
    final aviso = _stock.avisoDe(p.id);
    final quedan = _quedan(p.id);
    final sinStock = quedan != null && quedan <= 0;
    return TarjetaProducto(
      producto: p,
      cantidad: _cuenta.cantidadDe(p.id),
      quedan: quedan,
      enAviso: quedan != null && (sinStock || (aviso != null && quedan <= aviso)),
      imagen: _imagen(p.producto),
      alSumar: () => _sumar(p),
      alRestar: () => setState(() => _cuenta = _cuenta.restar(p.id)),
    );
  }

  ImageProvider? _imagen(ProductoBarra p) => ref.read(imagenDelProductoProvider)(p);

  Widget _renglon(RenglonVenta r) {
    final producto = _productos.where((x) => x.id == r.productoId).firstOrNull;
    final imagen = producto == null ? null : _imagen(producto.producto);
    return ListTile(
        key: Key('renglon_${r.productoId}'),
        dense: true,
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: imagen == null
            ? null
            : ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image(
                  image: imagen,
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(width: 34, height: 34),
                ),
              ),
        title: Text('${r.cantidad} x ${r.nombre}', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(pesos(r.subtotal)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: Key('restar_${r.productoId}'),
              tooltip: 'Uno menos',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => setState(() => _cuenta = _cuenta.restar(r.productoId)),
            ),
            IconButton(
              key: Key('sumar_${r.productoId}'),
              tooltip: 'Uno más',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () {
                // Por el mismo camino que la tarjeta: sin stock, pregunta.
                final p = _productos.where((x) => x.id == r.productoId).firstOrNull;
                if (p != null) {
                  unawaited(_sumar(p));
                } else {
                  setState(() {
                    _cuenta = _cuenta.sumar(productoId: r.productoId, nombre: r.nombre, precio: r.precio);
                  });
                }
              },
            ),
            IconButton(
              key: Key('quitar_${r.productoId}'),
              tooltip: 'Sacarlo de la cuenta',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _cuenta = _cuenta.quitar(r.productoId)),
            ),
          ],
        ),
      );
  }

  Widget _total() {
    final t = TemaBarra.of(context);
    return Row(
      children: [
        const Text('Total', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                pesos(_cuenta.total),
                key: const Key('vender_total'),
                style: TextStyle(
                  fontSize: t.disenio == DisenioBarra.blanco ? 34 : 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: t.total,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Lo que necesita un pago apilado para decir el nombre y el detalle ("TRANSFERENCIA ·
  /// Mercado Pago · QR"): con menos, solo el nombre.
  static const _anchoConDetalle = 240.0;

  /// Los tres pagos con los colores del diseño. En Mostrador, en la tablet y la PC con
  /// lugar de alto, van como barras anchas una debajo de otra, con su letra chica.
  Widget _botonesPago({bool enFila = false}) {
    final t = TemaBarra.of(context);
    final puede = !_cuenta.estaVacia && !_cobrando;
    final apilados = t.pagosApilados && !enFila && MediaQuery.sizeOf(context).height >= 600;

    Widget boton(MedioBarra medio, String texto, String detalle, IconData icono, Color fondo, Color letra,
        {bool conBorde = false}) {
      final contenido = apilados
          // Con la cuenta angosta (una tablet de 600 parada, 28-nov-2026) el nombre y el
          // detalle no entraban: va solo el nombre, achicado si hace falta.
          ? LayoutBuilder(
              builder: (context, lugar) => Row(
                children: [
                  Icon(icono, size: 20),
                  const SizedBox(width: 10),
                  if (lugar.maxWidth >= _anchoConDetalle) ...[
                    Text(texto, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(width: 12),
                    // Todo el resto del ancho es del detalle, contra el borde derecho.
                    Expanded(
                      child: Text(
                        detalle,
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(texto, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                    ),
                ],
              ),
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icono, size: 18),
                  const SizedBox(width: 6),
                  Text(texto, style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            );
      final estilo = ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? fondo.withValues(alpha: fondo.a * 0.35) : fondo,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? letra.withValues(alpha: 0.45) : letra,
        ),
        side: conBorde
            ? WidgetStateProperty.resolveWith((s) => BorderSide(
                  color: TemaBarra.of(context).acento.withValues(alpha: s.contains(WidgetState.disabled) ? 0.35 : 1),
                  width: 1.5,
                ))
            : null,
        shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        padding: WidgetStateProperty.all(
          EdgeInsets.symmetric(horizontal: apilados ? 18 : 6, vertical: apilados ? 16 : 15),
        ),
      );
      final b = conBorde
          ? OutlinedButton(
              key: Key('pagar_${medio.name}'),
              style: estilo,
              onPressed: puede ? () => _cobrar(medio) : null,
              child: contenido,
            )
          : FilledButton(
              key: Key('pagar_${medio.name}'),
              style: estilo,
              onPressed: puede ? () => _cobrar(medio) : null,
              child: contenido,
            );
      return apilados ? b : Expanded(child: b);
    }

    final botones = [
      boton(MedioBarra.efectivo, 'EFECTIVO', 'con vuelto', Icons.payments_outlined, t.efectivo, Colors.white),
      boton(MedioBarra.transferencia, 'TRANSFERENCIA', 'Mercado Pago · QR', Icons.qr_code_2, t.transferencia,
          Colors.white),
      boton(MedioBarra.mixto, 'MIXTO', 'parte y parte', Icons.call_split, t.mixto, t.mixtoTexto,
          conBorde: t.mixtoConBorde),
    ];
    if (apilados) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [botones[0], const SizedBox(height: 8), botones[1], const SizedBox(height: 8), botones[2]],
      );
    }
    return Row(
      children: [botones[0], const SizedBox(width: 8), botones[1], const SizedBox(width: 8), botones[2]],
    );
  }

  /// Tablet y PC: la cuenta entera, al costado.
  Widget _cuentaCompleta() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text('La cuenta', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  key: const Key('vender_vaciar'),
                  onPressed: _cuenta.estaVacia ? null : _vaciar,
                  child: const Text('VACIAR'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _cuenta.estaVacia
                ? const Center(child: Text('Tocá un producto para sumarlo.'))
                : ListView(children: [for (final r in _cuenta.renglones) _renglon(r)]),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [_total(), const SizedBox(height: 10), _botonesPago()]),
          ),
        ],
      );

  /// Celular: el total y los tres botones siempre a la vista; los renglones se
  /// despliegan tocando el total.
  Widget _cuentaCelular() {
    final alto = MediaQuery.sizeOf(context).height;
    return Material(
      elevation: 8,
      color: TemaBarra.of(context).panel,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_cuentaAbierta && !_cuenta.estaVacia) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: alto * 0.35),
                  child: ListView(
                    shrinkWrap: true,
                    children: [for (final r in _cuenta.renglones) _renglon(r)],
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('vender_vaciar'),
                    onPressed: _vaciar,
                    child: const Text('VACIAR'),
                  ),
                ),
              ],
              InkWell(
                key: const Key('vender_ver_cuenta'),
                onTap: _cuenta.estaVacia ? null : () => setState(() => _cuentaAbierta = !_cuentaAbierta),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(_cuentaAbierta ? Icons.expand_more : Icons.expand_less),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _cuenta.estaVacia
                              ? 'La cuenta está vacía'
                              : '${_cuenta.unidades} ${_cuenta.unidades == 1 ? 'producto' : 'productos'}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            pesos(_cuenta.total),
                            key: const Key('vender_total'),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: TemaBarra.of(context).total,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _botonesPago(enFila: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// El cambio con que arrancó la caja. El diálogo es dueño de su casilla: si la
/// cerrara quien lo abre, se cerraría antes de que el diálogo termine de irse.
class _CambioDialog extends StatefulWidget {
  final double cambio;

  const _CambioDialog({required this.cambio});

  @override
  State<_CambioDialog> createState() => _CambioDialogState();
}

class _CambioDialogState extends State<_CambioDialog> {
  late final _ctrl = TextEditingController(
    text: widget.cambio > 0 ? PesosEnterosFormatter.escribir(widget.cambio) : '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Cambio inicial'),
        content: TextField(
          key: const Key('cambio_monto'),
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: const [PesosEnterosFormatter()],
          decoration: const InputDecoration(
            prefixText: r'$ ',
            helperText: 'Con cuánto arrancó la caja, si arrancó con algo',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          FilledButton(
            key: const Key('cambio_guardar'),
            onPressed: () => Navigator.pop(context, PesosEnterosFormatter.leer(_ctrl.text) ?? 0),
            child: const Text('GUARDAR'),
          ),
        ],
      );
}
