import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/cierre_de_barra.dart';
import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/nube_de_la_subida_en_memoria.dart';

/// **La noche completa de la barra** (6-dic-2026, etapa 5 de la 6.9.14): la central en el
/// celular del jefe, "las dos" barras, dos tablets por barra **sin internet** y la tablet de
/// la encargada, todas por la red de esta PC (loopback) con el código de verdad. La central
/// tiene internet, se le corta a mitad de la noche y vuelve. Al final, **la nube tiene
/// exactamente lo que se hizo en cada tablet, fila por fila**, ninguna tablet tiene nada en
/// su cola, y el stock leído de la nube es el mismo que el del celular.
///
/// Lo que pasa esa noche: ventas en las dos barras (efectivo y transferencia), una
/// anulación de la encargada con el vale que no volvió, un retiro suyo, dos cierres con lo
/// que la cajera "debería tener" (uno justo y otro con plata de menos) y el OK, y dos cajas
/// que cierran después de que volvió el internet (la nube ya las tenía abiertas).
const _fiesta = 'e0000000-0000-4000-8000-000000000014';
const _cerveza = 'd0000000-0000-4000-8000-000000000001';
const _fernet = 'd0000000-0000-4000-8000-000000000002';

Future<void> hasta(bool Function() listo, {String? que, int segundos = 10}) async {
  final limite = DateTime.now().add(Duration(seconds: segundos));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<void> hastaQue(Future<bool> Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 10));
  while (!await listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

class _Tablet {
  _Tablet(this.nombre, this.barra, this.caja, this.cliente);
  final String nombre;
  final BarraEnMemoria barra;
  final BarraConLaRed caja;
  final ClienteDeLaCentral cliente;
  late CajaBarra cajaAbierta;
}

void main() {
  late QuienEsQuienEnMemoria personas;
  late BarraEnMemoria celular;
  late NubeDeLaSubidaEnMemoria nube;
  late bool internetEnElCelular;
  late SubidorDeLoDeOtros subidor;
  late CentralBarra central;
  late StreamSubscription<String> avisa;
  late DondeEstaLaCentral donde;
  final aCerrar = <ClienteDeLaCentral>[];

  setUp(() async {
    personas = QuienEsQuienEnMemoria();
    celular = BarraEnMemoria()..equipo = 'celular-del-jefe';
    celular.reloj = () => DateTime.now().toUtc();
    nube = NubeDeLaSubidaEnMemoria();
    internetEnElCelular = true;
    subidor = SubidorDeLoDeOtros(
      barra: celular,
      nube: nube,
      marca: MarcaDeLoDeOtrosEnMemoria(),
      hayInternet: () => internetEnElCelular,
      demora: const Duration(milliseconds: 20),
      esperas: const [Duration(milliseconds: 50)],
    );
    // Como la arma la app (`CentralDeLaBarra.prender`), de las dos barras.
    central = CentralBarra(
      eventoId: _fiesta,
      barra: celular,
      quienEsQuien: personas,
      alGuardar: () => subidor.pedir(_fiesta),
      confirmadasEnLaNube: subidor.confirmadasDe,
      alPreguntarPorLaNube: () => subidor.pedirSiHayInternet(_fiesta),
    );
    avisa = subidor.subio.listen((e) {
      if (e == _fiesta) central.avisarQueSubio();
    });
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    donde = DondeEstaLaCentral('127.0.0.1', puerto);
  });

  tearDown(() async {
    for (final c in aCerrar) {
      c.dispose();
    }
    aCerrar.clear();
    await avisa.cancel();
    subidor.cerrar();
    await central.cerrar();
  });

  /// Una tablet sin internet, conectada a la central del celular con el PIN de [persona].
  Future<_Tablet> tablet(String equipo, String persona, RolEnLaBarra rol) async {
    final barra = BarraEnMemoria()..equipo = equipo;
    barra.reloj = () => DateTime.now().toUtc();
    final cred = personas.persona('op-$equipo', persona, rol: rol);
    final cliente = ClienteDeLaCentral(
      credencial: () async => cred,
      eventoId: _fiesta,
      equipo: equipo,
      nombreCaja: persona,
      barra: barra,
      aMano: donde,
      latido: const Duration(milliseconds: 100),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 50),
      preguntaCada: const Duration(milliseconds: 300),
    );
    aCerrar.add(cliente);
    final aviso = AvisoALaRed()..salida = cliente.mandar;
    cliente.arrancar();
    await hasta(() => cliente.conectada, que: '$persona conectada a la central');
    final caja = BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso, rolDeQuienUsa: () => rol);
    return _Tablet(persona, barra, caja, cliente);
  }

  Future<VentaBarra> vender(_Tablet t, String producto, {int cantidad = 1, bool transferencia = false}) {
    final precio = producto == _cerveza ? 3500.0 : 6000.0;
    final total = precio * cantidad;
    return t.caja.vender(
      caja: t.cajaAbierta,
      renglones: [
        RenglonVenta(
          productoId: producto,
          nombre: producto == _cerveza ? 'Cerveza lata' : 'Fernet con coca',
          precio: precio,
          cantidad: cantidad,
        ),
      ],
      medio: transferencia ? MedioBarra.transferencia : MedioBarra.efectivo,
      efectivo: transferencia ? 0 : total,
      transferencia: transferencia ? total : 0,
      quien: t.nombre,
    );
  }

  /// Lo que "debería tener" la cajera, con las cuentas de la app, de lo que tiene su tablet.
  Future<double> deberiaTener(_Tablet t) async {
    final c = t.cajaAbierta;
    return CierreDeBarra.de(
      c,
      await t.barra.ventasDeLaCaja(c.id),
      await t.barra.anulacionesDeLaCaja(c.id),
      movimientos: await t.barra.movimientosDeLaCaja(c.id),
    ).efectivoEsperado;
  }

  /// Pide el cierre con [contado], la encargada da el OK desde su tablet y la cajera cierra.
  Future<void> cerrarConElOk(_Tablet t, _Tablet romi, double contado) async {
    final esperado = await deberiaTener(t);
    final pedido = await t.caja.anotarPasoDelCierre(
      PasoDelCierre.pedir(caja: t.cajaAbierta, efectivoContado: contado, hechoPor: t.nombre, ahora: DateTime.now()),
    );
    await hastaQue(() async => (await romi.barra.pasosDelCierre(_fiesta)).any((p) => p.id == pedido.id),
        que: 'el pedido de ${t.nombre} le llega a la encargada');
    final ok = await romi.caja.anotarPasoDelCierre(
      PasoDelCierre.responder(pedido: pedido, tipo: TipoPasoDelCierre.ok, hechoPor: 'Romi', ahora: DateTime.now()),
    );
    await hastaQue(() async => (await t.barra.pasosDelCierre(_fiesta)).any((p) => p.id == ok.id),
        que: 'el OK le llega a ${t.nombre}');
    t.cajaAbierta = await t.caja.cerrarCaja(
      t.cajaAbierta,
      efectivoContado: contado,
      diferencia: contado - esperado,
      quien: t.nombre,
    );
  }

  test('la noche completa: todo lo de cada tablet llega a la nube, fila por fila', () async {
    // ── Las tablets: dos por barra y la encargada. Ninguna tiene internet. ──────────────
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    final sofia = await tablet('tablet-1b', 'Sofía', RolEnLaBarra.cajera);
    final lucia = await tablet('tablet-2a', 'Lucía', RolEnLaBarra.cajera);
    final tino = await tablet('tablet-2b', 'Tino', RolEnLaBarra.cajera);
    final romi = await tablet('tablet-romi', 'Romi', RolEnLaBarra.encargada);
    final cajeras = [marta, sofia, lucia, tino];
    final todas = [...cajeras, romi];

    var numero = 0;
    for (final t in cajeras) {
      numero++;
      final barra = t == marta || t == sofia ? 'Barra 1' : 'Barra 2';
      t.cajaAbierta = await t.caja.abrirCaja(
        eventoId: _fiesta,
        operadorId: 'op-${t.barra.equipo}',
        operadorNombre: t.nombre,
        numeroCaja: barra == 'Barra 1' ? numero : numero + 4,
        sede: barra,
      );
    }

    // ── Con internet en el celular: la primera tanda de ventas. ─────────────────────
    for (final t in cajeras) {
      await vender(t, _cerveza, cantidad: 2);
      await vender(t, _fernet, transferencia: true);
    }
    await hasta(() => nube.de('barra_ventas').length == 8, que: 'la primera tanda en la nube');

    // ── Se corta el internet del celular: la noche sigue por el wifi. ─────────────
    internetEnElCelular = false;
    final paraAnular = await vender(marta, _fernet);
    for (final t in cajeras) {
      await vender(t, _cerveza);
    }
    await vender(tino, _fernet, cantidad: 2);
    // Tino anota lo que tomó Maxi, sin cobrar (el consumo personal, 6-dic-2026).
    final consumo = await tino.caja.anotarConsumo(
      caja: tino.cajaAbierta,
      renglones: const [RenglonVenta(productoId: _cerveza, nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
      deQuien: 'Maxi',
      quien: 'Tino',
    );
    await hasta(() => celular.ventasGuardadas.length == 15, que: 'todo en el celular aunque no haya internet');
    await hasta(() => celular.anulacionesGuardadas.any((a) => a.id == consumo.consumo.id), que: 'el consumo, también');
    await hasta(() => romi.barra.anulacionesGuardadas.any((a) => a.quienConsumio == 'Maxi'),
        que: 'la encargada ve el consumo de Maxi');
    expect(nube.de('barra_ventas'), hasLength(8), reason: 'sin internet no sube nada');
    await hasta(() => subidor.estadoDe(_fiesta)?.sinNube == true, que: 'el celular dice que está sin internet');

    // La encargada anula el fernet de Marta: el vale ya se entregó.
    await hasta(() => romi.barra.ventasGuardadas.any((v) => v.id == paraAnular.id), que: 'la venta en la tablet de Romi');
    final deRomi = romi.barra.ventasGuardadas.firstWhere((v) => v.id == paraAnular.id);
    await romi.caja.anular(deRomi, motivo: 'Se equivocó de trago', quien: 'Romi', valeVolvio: false);

    // Y se lleva efectivo de la caja de Marta.
    await romi.caja.anotarMovimientoDeCaja(
      MovimientoDeCaja.nuevo(
        eventoId: _fiesta,
        cajaBarraId: marta.cajaAbierta.id,
        tipo: TipoMovimientoDeCaja.retiro,
        monto: 5000,
        motivo: 'Para la caja fuerte',
        hechoPor: 'Romi',
        ahora: DateTime.now(),
      ),
      quien: 'Romi',
    );
    await hastaQue(() async => (await marta.barra.movimientosDeLaCaja(marta.cajaAbierta.id)).isNotEmpty,
        que: 'el retiro le llega a Marta');
    await hastaQue(() async => (await marta.barra.anulacionesDeLaCaja(marta.cajaAbierta.id)).isNotEmpty,
        que: 'la anulación le llega a Marta');

    // ── Los cierres, todavía sin internet: Marta justo, Tino con $2.000 de menos. ──
    final martaDebe = await deberiaTener(marta);
    expect(martaDebe, 3500 * 3 - 5000, reason: 'las cervezas, sin el fernet anulado y sin lo retirado');
    await cerrarConElOk(marta, romi, martaDebe);
    final tinoDebe = await deberiaTener(tino);
    expect(tinoDebe, 3500 * 3 + 6000 * 2, reason: 'el consumo de Maxi no se cobró: no lo tiene que tener');
    await cerrarConElOk(tino, romi, tinoDebe - 2000);
    expect(marta.cajaAbierta.abierta, isFalse);
    expect(tino.cajaAbierta.diferencia, -2000);

    // ── Vuelve el internet del celular: sube todo sin que nadie toque nada. ────────
    internetEnElCelular = true;
    await subidor.alVolverInternet();
    Future<bool> todoArriba() async {
      for (final t in todas) {
        if (t.barra.sinSubir.isNotEmpty || t.barra.otrosSinSubir.isNotEmpty) return false;
      }
      return true;
    }

    await hastaQue(todoArriba, que: 'ninguna tablet con algo en su cola');

    // Sofía y Lucía cierran después, con internet: la nube ya tenía sus cajas abiertas.
    await cerrarConElOk(sofia, romi, await deberiaTener(sofia));
    await cerrarConElOk(lucia, romi, await deberiaTener(lucia));
    await hastaQue(todoArriba, que: 'los últimos cierres, arriba');
    for (final t in todas) {
      expect(t.cliente.subioPorLaCentral, isTrue, reason: '${t.nombre}: "Todo subido · por la central"');
    }

    // ── La nube tiene exactamente lo de cada tablet, fila por fila. ───────────────
    final hecho = <String, Map<String, Map<String, Object?>>>{};
    for (final t in todas) {
      final filas = await t.barra.filasDeLaFiesta(_fiesta);
      for (final tabla in tablasDeLaRed) {
        for (final f in filas[tabla] ?? const <Map<String, Object?>>[]) {
          // Lo propio de cada tablet: lo que hizo ese equipo.
          if (f['device_id'] == t.barra.equipo) (hecho[tabla] ??= {})[f['id'] as String] = f;
        }
      }
    }
    expect(hecho['barra_ventas'], hasLength(15));
    expect(hecho['barra_anulaciones'], hasLength(2), reason: 'la anulada y el consumo');
    expect(hecho['barra_caja_movimientos'], hasLength(1));
    expect(hecho['barra_cierres'], hasLength(8), reason: '4 pedidos y 4 OK');
    for (final tabla in tablasDeLaRed) {
      final enLaNube = nube.de(tabla);
      final deLasTablets = hecho[tabla] ?? const {};
      expect(enLaNube.keys.toSet(), deLasTablets.keys.toSet(), reason: '$tabla: ni una fila de más ni de menos');
      for (final e in deLasTablets.entries) {
        expect(jsonEncode(enLaNube[e.key]), jsonEncode(e.value), reason: '$tabla ${e.key}: igual a la de la tablet');
      }
    }
    for (final c in nube.de('barra_cajas').values) {
      expect(c['cerrada_at'], isNotNull, reason: 'las cuatro cajas, cerradas también en la nube');
    }

    // ── El stock leído de la nube es el del celular. ──────────────────────────────
    final ahora = DateTime.now();
    final precios = [
      for (final p in [_cerveza, _fernet])
        PrecioBarra(
          id: 'f0000000-0000-4000-8000-00000000000${p == _cerveza ? 1 : 2}',
          eventoId: _fiesta,
          productoId: p,
          precio: p == _cerveza ? 3500 : 6000,
          stockInicial: 100,
          createdAt: ahora.toIso8601String(),
          updatedAt: ahora.toIso8601String(),
        ),
    ];
    StockPorBarra stockDe(List<CajaBarra> cajas, List<VentaBarra> ventas, List<AnulacionBarra> anulaciones) {
      final porDia = CajasPorDia.de(cajas);
      return StockPorBarra.deLaNoche(
        eventoId: _fiesta,
        precios: precios,
        repartos: const [],
        movimientos: const [],
        ventas: ventas,
        anulaciones: anulaciones,
        cajas: porDia,
        dia: porDia.inicial(ahora: ahora),
      );
    }

    final delCelular = stockDe(
      await celular.cajas(_fiesta),
      await celular.ventas(_fiesta),
      await celular.anulaciones(_fiesta),
    );
    final deLaNube = stockDe(
      [for (final f in nube.de('barra_cajas').values) CajaBarra.fromMap(f)],
      [for (final f in nube.de('barra_ventas').values) VentaBarra.fromMap(f)],
      [for (final f in nube.de('barra_anulaciones').values) AnulacionBarra.fromMap(f)],
    );
    for (final p in [_cerveza, _fernet]) {
      expect(deLaNube.totales[p]!.vendido, delCelular.totales[p]!.vendido);
      expect(deLaNube.totales[p]!.queda, delCelular.totales[p]!.queda);
      expect(deLaNube.totales[p]!.vendidoPorBarra, delCelular.totales[p]!.vendidoPorBarra);
    }
    // 8 cervezas de la primera tanda, 4 más y la de Maxi; el fernet anulado con el vale
    // entregado se cuenta como salido.
    expect(deLaNube.totales[_cerveza]!.vendido, 13);
    expect(deLaNube.totales[_fernet]!.vendido, 4 + 1 + 2);
    expect(deLaNube.totales[_cerveza]!.vendidoPorBarra, {'Barra 1': 6, 'Barra 2': 7});
    expect([for (final f in nube.de('barra_anulaciones').values) AnulacionBarra.fromMap(f).quienConsumio],
        contains('Maxi'), reason: 'en la nube sigue siendo el consumo de Maxi');
  });
}
