import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/cuentas/cierre_de_barra.dart';
import 'package:arguello_events/features/barra/cuentas/cobro_barra.dart';
import 'package:arguello_events/features/barra/cuentas/cuenta_barra.dart';
import 'package:arguello_events/features/barra/cuentas/cuenta_del_proveedor.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/reimpresion_de_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_de_la_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/cuentas/vales_de_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/impresion/modelo_ticket.dart';
import 'package:arguello_events/features/barra/impresion/ticket_esc_pos.dart';
import 'package:arguello_events/features/barra/jefe/cajas_de_la_fiesta.dart';
import 'package:arguello_events/features/barra/jefe/ganancia_del_jefe.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/widgets/cobrar_hoja.dart';
import 'package:arguello_events/features/barra/widgets/vender_screen.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/operadores_en_memoria.dart';

/// **El consumo personal en la barra** (6-dic-2026, el audio del jefe del 4-dic): lo que
/// toma el equipo se anota en la caja, **con quién**, **sin cobrar**, y **baja del stock**.
/// Lo anota la cajera sola, sin tope. Por debajo es la venta (en efectivo) y su anulación
/// "sin el vale de vuelta" con el motivo `Consumo personal · <quién>`: la plata no cuenta
/// (tampoco en "Deberías tener"), el stock baja y al proveedor se le paga igual.
const _evento = 'e0000000-0000-4000-8000-000000000001';
const _coca = 'p0000000-0000-4000-8000-000000000001';
const _fernet = 'p0000000-0000-4000-8000-000000000002';
const _b1 = 'Barra 1';
const _marta = 'a0000000-0000-4000-8000-000000000001';

void main() {
  final ahora = DateTime.utc(2026, 12, 7, 2); // domingo 6, 23 hs de Argentina

  final numeros = <String, int>{};
  VentaBarra vender(CajaBarra c, List<(String, String, int)> lleva,
      {double precio = 2500, String? equipo, MedioBarra medio = MedioBarra.efectivo}) {
    final r = [
      for (final (id, nombre, n) in lleva) RenglonVenta(productoId: id, nombre: nombre, precio: precio, cantidad: n),
    ];
    final n = (numeros[c.id] ?? 0) + 1;
    numeros[c.id] = n;
    final total = CuentaBarra(r).total;
    return VentaBarra.nueva(
      cajaBarraId: c.id,
      eventoId: c.eventoId,
      numero: n,
      renglones: r,
      medio: medio,
      efectivo: medio == MedioBarra.efectivo ? total : 0,
      transferencia: medio == MedioBarra.transferencia ? total : 0,
      deviceId: equipo ?? 'tablet-${c.numeroCaja}',
      ahora: ahora,
    );
  }

  CajaBarra caja({double cambio = 0}) =>
      CajaBarra.abrir(eventoId: _evento, numeroCaja: 1, sede: _b1, cambioInicial: cambio, ahora: ahora);

  AnulacionBarra consumo(VentaBarra v, String quien, {String? nota}) =>
      AnulacionBarra.consumo(v, deQuien: quien, nota: nota, hechoPor: 'Marta', deviceId: v.deviceId, ahora: ahora);

  AnulacionBarra anularSinVale(VentaBarra v) =>
      AnulacionBarra.de(v, motivo: 'Se equivocó', valeVolvio: false, hechoPor: 'Romi', ahora: ahora);

  group('el modelo', () {
    test('es una anulación sin el vale, con el principio de consumo y quién', () {
      final v = vender(caja(), [(_coca, 'Coca-Cola 600', 1)]);
      final a = consumo(v, 'Maxi');
      expect(a.esConsumo, isTrue);
      expect(a.valeVolvio, isFalse, reason: 'la bebida se entregó: el stock baja');
      expect(a.quienConsumio, 'Maxi');
      expect(a.notaDelConsumo, isNull);
      expect(a.motivoParaMostrar, 'Consumo personal · Maxi');
      expect(a.ventaId, v.id);
    });

    test('con nota, la nota va detrás y quién queda limpio', () {
      final a = consumo(vender(caja(), [(_coca, 'Coca-Cola 600', 1)]), '  Maxi  ', nota: 'para el   DJ ');
      expect(a.quienConsumio, 'Maxi');
      expect(a.notaDelConsumo, 'para el DJ');
    });

    test('un "·" en el nombre no se confunde con la nota', () {
      final a = consumo(vender(caja(), [(_coca, 'Coca-Cola 600', 1)]), 'Maxi · DJ', nota: 'la segunda');
      expect(a.quienConsumio, 'Maxi DJ');
      expect(a.notaDelConsumo, 'la segunda');
    });

    test('sin quién no se anota', () {
      final v = vender(caja(), [(_coca, 'Coca-Cola 600', 1)]);
      expect(() => consumo(v, '   '), throwsArgumentError);
      expect(() => consumo(v, ' · '), throwsArgumentError);
    });

    test('viaja entero por la red y por la nube (toMap / fromMap)', () {
      final a = consumo(vender(caja(), [(_coca, 'Coca-Cola 600', 1)]), 'Romi', nota: 'en la barra 2');
      final b = AnulacionBarra.fromMap(a.toMap());
      expect(b.esConsumo, isTrue);
      expect(b.valeVolvio, isFalse);
      expect(b.quienConsumio, 'Romi');
      expect(b.notaDelConsumo, 'en la barra 2');
    });

    test('una anulación de siempre no es un consumo', () {
      final v = vender(caja(), [(_coca, 'Coca-Cola 600', 1)]);
      for (final a in [
        anularSinVale(v),
        AnulacionBarra.de(v, motivo: 'era consumo personal de Maxi', valeVolvio: true, ahora: ahora),
      ]) {
        expect(a.esConsumo, isFalse);
        expect(a.quienConsumio, isNull);
        expect(a.notaDelConsumo, isNull);
      }
    });

    test('en VENTAS no es una anulada: no se anula y no tiene ticket', () {
      final c = caja();
      final v = vender(c, [(_coca, 'Coca-Cola 600', 1)]);
      final x = VentaDeLaCaja.armar(ventas: [v], anulaciones: [consumo(v, 'Maxi')], vales: const []).single;
      expect(x.anulada, isFalse);
      expect(x.esConsumo, isTrue);
      expect(x.consumoDe, 'Maxi');
      expect(x.porQueNoSeAnula, 'Es un consumo personal: no se anula');
      expect(x.porQueNoHayTicket, 'Consumo personal: no se cobró');
      final comun = VentaDeLaCaja.armar(ventas: [v], anulaciones: [anularSinVale(v)], vales: const []).single;
      expect(comun.anulada, isTrue, reason: 'una anulada sin el vale sigue siendo anulada');
      expect(comun.esConsumo, isFalse);
    });
  });

  group('quién lo anota', () {
    test('la cajera y la encargada (quien vende); ni el repositor, ni el jefe, ni nadie', () {
      expect(ReglasDeLaBarra.anotaConsumo(RolEnLaBarra.cajera), isTrue);
      expect(ReglasDeLaBarra.anotaConsumo(RolEnLaBarra.encargada), isTrue);
      expect(ReglasDeLaBarra.anotaConsumo(RolEnLaBarra.repositor), isFalse);
      expect(ReglasDeLaBarra.anotaConsumo(RolEnLaBarra.jefe), isFalse);
      expect(ReglasDeLaBarra.anotaConsumo(null), isFalse);
      expect(ReglasDeLaBarra.anula(RolEnLaBarra.cajera), isFalse, reason: 'la cajera sigue sin anular');
    });

    test('la segunda llave: el repositor no anota un consumo, la cajera sí', () async {
      final b = BarraEnMemoria()..equipo = 'tablet-1';
      final c = await b.abrirCaja(eventoId: _evento, operadorId: _marta, operadorNombre: 'Marta', numeroCaja: 1);
      const r = [RenglonVenta(productoId: _coca, nombre: 'Coca-Cola 600', precio: 2500, cantidad: 1)];
      BarraConLaRed con(RolEnLaBarra rol) =>
          BarraConLaRed(caja: b, jefe: b, red: b, aviso: AvisoALaRed(), rolDeQuienUsa: () => rol);
      await expectLater(
        con(RolEnLaBarra.repositor).anotarConsumo(caja: c, renglones: r, deQuien: 'Maxi', quien: 'Nico'),
        throwsA(isA<NoLeTocaEnLaBarra>()),
      );
      expect(b.ventasGuardadas, isEmpty);
      final hecho = await con(RolEnLaBarra.cajera).anotarConsumo(caja: c, renglones: r, deQuien: 'Maxi', quien: 'Marta');
      expect(b.ventasGuardadas.single.id, hecho.venta.id);
      expect(b.anulacionesGuardadas.single.id, hecho.consumo.id);
      expect(hecho.consumo.ventaId, hecho.venta.id);
      expect(hecho.venta.medio, MedioBarra.efectivo);
      expect(hecho.venta.recargo, 0);
      await expectLater(
        con(RolEnLaBarra.cajera).anular(hecho.venta, motivo: 'error', quien: 'Marta'),
        throwsA(isA<NoLeTocaEnLaBarra>()),
        reason: 'anular, la cajera sigue sin poder',
      );
    });

    group('lo que acepta la central', () {
      final suya = CajaBarra.abrir(
        eventoId: _evento,
        operadorId: _marta,
        operadorNombre: 'Marta',
        numeroCaja: 1,
        ahora: ahora,
      ).sellada(hechoPor: 'Marta', deviceId: 'tablet-de-marta', ahora: ahora);
      final v = vender(suya, [(_coca, 'Coca-Cola 600', 1)], equipo: 'tablet-de-marta');

      String? porQueNo(AnulacionBarra a, {RolEnLaBarra rol = RolEnLaBarra.cajera, Map<String, Object?>? yaEsta}) =>
          ReglasDeLaBarra.porQueNoSeGuarda(
            tabla: 'barra_anulaciones',
            fila: a.toMap(),
            rol: rol,
            equipo: 'tablet-de-marta',
            operadorId: _marta,
            yaEsta: yaEsta,
            caja: suya,
          );

      test('el consumo nuevo de su caja, sí; una anulación de siempre, no', () {
        expect(porQueNo(consumo(v, 'Maxi')), isNull);
        expect(
          porQueNo(AnulacionBarra.de(v,
              motivo: 'Se equivocó', valeVolvio: false, deviceId: 'tablet-de-marta', ahora: ahora)),
          'Anula solo la encargada',
        );
      });

      test('no cambiar uno que ya está, ni anotarlo en la caja de otro aparato', () {
        final a = consumo(v, 'Maxi');
        expect(porQueNo(a, yaEsta: a.toMap()), 'Anula solo la encargada');
        final deOtra = CajaBarra.abrir(
          eventoId: _evento,
          operadorId: 'otra',
          operadorNombre: 'Sofía',
          numeroCaja: 2,
          ahora: ahora,
        ).sellada(hechoPor: 'Sofía', deviceId: 'tablet-de-sofia', ahora: ahora);
        expect(
          ReglasDeLaBarra.porQueNoSeGuarda(
            tabla: 'barra_anulaciones',
            fila: a.toMap(),
            rol: RolEnLaBarra.cajera,
            equipo: 'tablet-de-marta',
            caja: deOtra,
          ),
          'Anula solo la encargada',
        );
      });

      test('el repositor no', () {
        expect(porQueNo(consumo(v, 'Maxi'), rol: RolEnLaBarra.repositor), isNotNull);
      });
    });
  });

  group('la central de verdad (por la red de esta PC)', () {
    late QuienEsQuienEnMemoria personas;
    late BarraEnMemoria notebook;
    late CentralBarra central;
    late DondeEstaLaCentral donde;
    final aCerrar = <void Function()>[];

    setUp(() async {
      personas = QuienEsQuienEnMemoria(maestro: '8642');
      notebook = BarraEnMemoria()..equipo = 'notebook';
      notebook.reloj = () => DateTime.now().toUtc();
      central = CentralBarra(
        eventoId: _evento,
        barra: notebook,
        quienEsQuien: personas,
        esperaDelPin: const Duration(milliseconds: 600),
      );
      final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
      donde = DondeEstaLaCentral('127.0.0.1', puerto);
    });

    tearDown(() async {
      for (final c in aCerrar.reversed) {
        c();
      }
      aCerrar.clear();
      await central.cerrar();
    });

    Future<void> hasta(bool Function() listo, {String? que}) async {
      final limite = DateTime.now().add(const Duration(seconds: 6));
      while (!listo()) {
        if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    ({BarraEnMemoria barra, ClienteDeLaCentral cliente, BarraConLaRed caja}) tablet(String equipo, String persona) {
      final cred = personas.persona('op-$equipo', persona, pin: '1234', rol: RolEnLaBarra.cajera);
      final barra = BarraEnMemoria()..equipo = equipo;
      barra.reloj = () => DateTime.now().toUtc();
      final cliente = ClienteDeLaCentral(
        credencial: () async => cred,
        eventoId: _evento,
        equipo: equipo,
        nombreCaja: 'Caja · $persona',
        barra: barra,
        aMano: donde,
        latido: const Duration(milliseconds: 100),
        silencioMaximo: const Duration(seconds: 2),
        pausa: const Duration(milliseconds: 100),
      );
      final aviso = AvisoALaRed()..salida = cliente.mandar;
      final caja = BarraConLaRed(
        caja: barra,
        jefe: barra,
        red: barra,
        aviso: aviso,
        rolDeQuienUsa: () => RolEnLaBarra.cajera,
      );
      cliente.arrancar();
      aCerrar.add(cliente.dispose);
      return (barra: barra, cliente: cliente, caja: caja);
    }

    test('acepta el consumo de la cajera y lo reparte; una anulación de la cajera, no', () async {
      final a = tablet('tablet-a', 'Marta');
      final b = tablet('tablet-b', 'Sofía');
      await hasta(() => a.cliente.conectada && b.cliente.conectada);
      final c = await a.caja.abrirCaja(eventoId: _evento, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
      final hecho = await a.caja.anotarConsumo(
        caja: c,
        renglones: const [RenglonVenta(productoId: _coca, nombre: 'Coca-Cola 600', precio: 2500, cantidad: 2)],
        deQuien: 'Maxi',
        nota: 'para el DJ',
        quien: 'Marta',
      );
      await hasta(() => notebook.anulacionesGuardadas.any((x) => x.id == hecho.consumo.id), que: 'llega a la central');
      await hasta(() => b.barra.anulacionesGuardadas.any((x) => x.id == hecho.consumo.id), que: 'llega a la otra tablet');
      expect(notebook.ventasGuardadas.map((v) => v.id), contains(hecho.venta.id));
      expect(notebook.anulacionesGuardadas.single.quienConsumio, 'Maxi');
      expect(central.rechazos, isEmpty);

      // Una venta común que la cajera quiere anular por su cuenta: no.
      final v = await a.caja.vender(
        caja: c,
        renglones: const [RenglonVenta(productoId: _fernet, nombre: 'Fernet', precio: 6000, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 6000,
        quien: 'Marta',
      );
      await hasta(() => notebook.ventasGuardadas.any((x) => x.id == v.id));
      await a.barra.anular(v, motivo: 'error', quien: 'Marta', valeVolvio: false);
      await a.cliente.mandar('barra_anulaciones', a.barra.anulacionesGuardadas.last.id);
      await hasta(() => a.cliente.rechazadas.any((r) => r.motivo == 'Anula solo la encargada'), que: 'se lo dice');
      expect(notebook.anulacionesGuardadas.map((x) => x.ventaId), isNot(contains(v.id)));
    });
  });

  group('las cuentas', () {
    test('"Deberías tener" no lo cuenta, ni como anulada', () {
      final c = caja(cambio: 10000);
      final vendida = vender(c, [(_fernet, 'Fernet', 1)], precio: 6000);
      final delEquipo = vender(c, [(_coca, 'Coca-Cola 600', 2)]);
      final deRomi = vender(c, [(_coca, 'Coca-Cola 600', 1), (_fernet, 'Fernet', 1)]);
      final cierre = CierreDeBarra.de(
        c,
        [vendida, delEquipo, deRomi],
        [consumo(delEquipo, 'Maxi'), consumo(deRomi, 'Romi')],
      );
      expect(cierre.efectivo, 6000);
      expect(cierre.efectivoEsperado, 16000, reason: r'$10.000 de cambio + $6.000 vendidos');
      expect(cierre.ventas, 1);
      expect(cierre.anuladas, 0, reason: 'un consumo no es una anulada');
      expect(cierre.efectivoAnulado, 0);
      expect(cierre.porProducto.single.unidades, 1, reason: 'lo vendido es solo el fernet');
      expect(cierre.unidadesDeConsumo, 4);
      expect(cierre.valeElConsumo, 10000, reason: r'4 x $2.500');
      expect([for (final x in cierre.consumos) x.quien], ['Maxi', 'Romi'], reason: 'el que más tomó, primero');
      expect(cierre.consumos.first.detalle, '2 Coca-Cola 600');
      expect(cierre.consumos.last.detalle, '1 Coca-Cola 600 · 1 Fernet');
    });

    test('una anulada sin el vale sigue igual: anulada, y su plata aparte', () {
      final c = caja();
      final v = vender(c, [(_coca, 'Coca-Cola 600', 2)]);
      final cierre = CierreDeBarra.de(c, [v], [anularSinVale(v)]);
      expect(cierre.anuladas, 1);
      expect(cierre.efectivoAnulado, 5000);
      expect(cierre.consumos, isEmpty);
    });

    test('el stock baja: el general y el de la barra', () {
      final c = caja();
      final delEquipo = vender(c, [(_coca, 'Coca-Cola 600', 3)]);
      final vendida = vender(c, [(_coca, 'Coca-Cola 600', 1)]);
      final precio = PrecioBarra.para(eventoId: _evento, productoId: _coca, precio: 2500, stockInicial: 24, ahora: ahora);
      final s = StockDeLaBarra.de(
        eventoId: _evento,
        precios: [precio],
        ventas: [delEquipo, vendida],
        anulaciones: [consumo(delEquipo, 'Maxi')],
      );
      expect(s[_coca]!.vendido, 4);
      expect(s[_coca]!.queda, 20);
      final porBarra = StockPorBarra.de(
        eventoId: _evento,
        precios: [precio],
        repartos: [StockEnLaBarra.para(eventoId: _evento, productoId: _coca, barra: _b1, arranque: 12, ahora: ahora)],
        movimientos: const [],
        ventas: [delEquipo, vendida],
        cajas: [c],
        anulaciones: [consumo(delEquipo, 'Maxi')],
      );
      expect(porBarra.en(_b1, _coca)!.queda, 8);
      expect(porBarra.totales[_coca]!.queda, 20);
    });

    test('GANANCIA: el mismo "le debo" que una anulada sin el vale, pero del equipo y no perdida', () {
      final c = caja();
      final vendida = vender(c, [(_coca, 'Coca-Cola 600', 2)]);
      final otra = vender(c, [(_coca, 'Coca-Cola 600', 3)]);
      CuentaDelProveedor cuenta(AnulacionBarra a) => CuentaDelProveedor.de([
            FiestaParaLaGanancia(
              eventoId: _evento,
              nombre: 'ROTONDA',
              fecha: DateTime(2026, 12, 6),
              cajas: [c],
              ventas: [vendida, otra],
              anulaciones: [a],
              precios: [
                PrecioBarra.para(eventoId: _evento, productoId: _coca, precio: 2500, stockInicial: 24, ahora: ahora),
              ],
              listas: {_coca: 900},
            ),
          ]);
      final conConsumo = cuenta(consumo(otra, 'Maxi'));
      final conAnulada = cuenta(anularSinVale(otra));
      final p = conConsumo.productos.single;
      expect(p.vendidas, 2);
      expect(p.consumidas, 3);
      expect(p.perdidas, 0);
      expect(p.seVendio, 500000, reason: r'2 x $2.500');
      expect(p.leDebo, 450000, reason: r'(2 + 3) x $900');
      expect(p.quedaron, 19);
      expect(conConsumo.leDebo, conAnulada.leDebo, reason: 'al proveedor se le paga igual');
      expect(conConsumo.ganancia, conAnulada.ganancia);
      expect(conAnulada.productos.single.perdidas, 3);
      expect(conConsumo.consumidas, 3);
      final uso = conConsumo.paraElProveedor.single;
      expect(uso.consumidas, 3);
      expect(uso.unidades, 5, reason: 'las vendidas y las del equipo');
      expect(porqueDe(uso), '2 vendidas + 3 del equipo');
      expect(conConsumo.leDebo, conConsumo.paraElProveedor.fold<int>(0, (s, u) => s + u.leDebo));
    });

    test('lo que salió sin cobrar se separa: perdidas por un lado, del equipo por el otro', () {
      final c = caja();
      final a = vender(c, [(_coca, 'Coca-Cola 600', 2)]);
      final b = vender(c, [(_coca, 'Coca-Cola 600', 5)]);
      final anulaciones = [anularSinVale(a), consumo(b, 'Maxi')];
      expect(entregadasSinCobrar([a, b], anulaciones), {_coca: 2});
      expect(consumidasSinCobrar([a, b], anulaciones), {_coca: 5});
    });
  });

  group('el papel', () {
    test('el vale dice CONSUMO y quién, en grande, y sin precio', () {
      final c = caja();
      final v = vender(c, [(_coca, 'Coca-Cola 600', 1)]);
      final lineas = ModeloTicket.deVale(Vale.todoJunto(v), venta: v, caja: c, fiesta: 'ROTONDA', consumoDe: 'Maxi');
      final grandes = [for (final l in lineas) if (l is GrandeTicket) l.texto];
      expect(grandes, containsAllInOrder(['CONSUMO', 'MAXI']));
      final texto = [
        for (final l in lineas)
          if (l is TextoTicket) l.texto else if (l is GrandeTicket) l.texto else if (l is RenglonTicket) l.izquierda,
      ].join(' ');
      expect(texto, isNot(contains(r'$')), reason: 'el vale no lleva precio');
      final sinConsumo = ModeloTicket.deVale(Vale.todoJunto(v), venta: v, caja: c, fiesta: 'ROTONDA');
      expect([for (final l in sinConsumo) if (l is GrandeTicket) l.texto], isNot(contains('CONSUMO')));
    });

    test('el cierre dice cuántas tomó el equipo, y el historial CONSUMO, no ANULADA', () {
      final c = caja();
      final vendida = vender(c, [(_fernet, 'Fernet', 1)], precio: 6000);
      final delEquipo = vender(c, [(_coca, 'Coca-Cola 600', 2)]);
      final anulaciones = [consumo(delEquipo, 'Maxi')];
      final cierre = CierreDeBarra.de(c, [vendida, delEquipo], anulaciones);
      for (final corto in [true, false]) {
        final papel = ModeloTicket.deCierre(
          c,
          cierre,
          fiesta: 'ROTONDA',
          historial: [vendida, delEquipo],
          anulaciones: anulaciones,
          corto: corto,
        );
        final renglones = [for (final l in papel) if (l is RenglonTicket) l];
        final consumoR = renglones.where((r) => r.izquierda == 'Consumo personal');
        expect(consumoR.single.derecha, '2', reason: corto ? 'el corto' : 'el largo');
        expect(renglones.any((r) => r.izquierda.startsWith('Anuladas')), isFalse);
        if (!corto) {
          expect(renglones.any((r) => r.izquierda.contains('CONSUMO')), isTrue, reason: 'el historial');
          expect(renglones.any((r) => r.izquierda.contains('ANULADA')), isFalse);
        }
      }
    });
  });

  group('la hoja del cobro', () {
    Future<Object?> abrirHoja(
      WidgetTester tester, {
      required OpcionDeConsumo? consumo,
      Size tamano = const Size(1280, 800),
      Future<void> Function()? hacer,
    }) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Object? respuesta = 'sin cerrar';
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                respuesta = await pedirCobroOConsumo(
                  context,
                  total: 5000,
                  medio: MedioBarra.efectivo,
                  recargoPrendido: false,
                  recargoPct: 0,
                  consumo: consumo,
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await hacer?.call();
      await tester.pumpAndSettle();
      return respuesta;
    }

    Future<void> tocar(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    const opcion = OpcionDeConsumo(nombres: ['Maxi', 'Romi', 'Tino'], resumen: '2 Coca-Cola 600');

    testWidgets('viene destildado; tildado no se cobra y pide quién', (tester) async {
      final r = await abrirHoja(tester, consumo: opcion, hacer: () async {
        final tilde = tester.widget<CheckboxListTile>(find.byKey(const Key('cobro_consumo_tilde')));
        expect(tilde.value, isFalse, reason: 'siempre destildado');
        expect(find.byKey(const Key('cobro_confirmar')), findsOneWidget);
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        expect(find.byKey(const Key('consumo_no_se_cobra')), findsOneWidget);
        expect(find.byKey(const Key('cobro_confirmar')), findsNothing, reason: 'ni recibe ni vuelto');
        final anotar = tester.widget<FilledButton>(find.byKey(const Key('cobro_anotar_consumo')));
        expect(anotar.onPressed, isNull, reason: 'sin quién no deja anotar');
        await tocar(tester, find.byKey(const Key('consumo_quien_Romi')));
        await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
        expect(find.text('¿Seguro que es consumo personal?'), findsOneWidget);
        expect(find.text('ROMI · 2 Coca-Cola 600'), findsOneWidget);
        await tocar(tester, find.byKey(const Key('consumo_si')));
      });
      expect(r, isA<ConsumoPedido>());
      expect((r as ConsumoPedido).deQuien, 'Romi');
      expect(r.nota, isNull);
    });

    testWidgets('+ OTRO: se escribe el nombre, y la nota viaja', (tester) async {
      final r = await abrirHoja(tester, consumo: opcion, hacer: () async {
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        await tocar(tester, find.byKey(const Key('consumo_otro')));
        await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Lucho');
        await tester.enterText(find.byKey(const Key('consumo_nota')), 'para el DJ');
        await tester.pumpAndSettle();
        await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
        await tocar(tester, find.byKey(const Key('consumo_si')));
      });
      expect((r as ConsumoPedido).deQuien, 'Lucho');
      expect(r.nota, 'para el DJ');
    });

    testWidgets('sin nombres anotados todavía, el nombre se escribe de entrada', (tester) async {
      final r = await abrirHoja(tester, consumo: const OpcionDeConsumo(resumen: '1 Fernet'), hacer: () async {
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        expect(find.byKey(const Key('consumo_nombre')), findsOneWidget);
        await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Maxi');
        await tester.pumpAndSettle();
        await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
        await tocar(tester, find.byKey(const Key('consumo_si')));
      });
      expect((r as ConsumoPedido).deQuien, 'Maxi');
    });

    testWidgets('sin el SÍ no se anota: VOLVER deja el cobro abierto, y destildar cobra normal', (tester) async {
      final r = await abrirHoja(tester, consumo: opcion, hacer: () async {
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        await tocar(tester, find.byKey(const Key('consumo_quien_Maxi')));
        await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
        await tocar(tester, find.byKey(const Key('consumo_volver')));
        expect(find.text('¿Seguro que es consumo personal?'), findsNothing);
        expect(find.byKey(const Key('cobro_anotar_consumo')), findsOneWidget, reason: 'el cobro sigue abierto');
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        await tocar(tester, find.byKey(const Key('cobro_confirmar')));
      });
      expect(r, isA<CobroBarra>(), reason: 'se cobró normal');
    });

    testWidgets('VOLVER de la hoja no anota nada', (tester) async {
      final r = await abrirHoja(tester, consumo: opcion, hacer: () async {
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        await tocar(tester, find.byKey(const Key('consumo_quien_Maxi')));
        await tocar(tester, find.byKey(const Key('cobro_volver')));
      });
      expect(r, isNull);
    });

    testWidgets('con una silla de la noche, el tilde está apagado y dice por qué', (tester) async {
      await abrirHoja(
        tester,
        consumo: const OpcionDeConsumo(resumen: '1 Silla extra', porQueNo: 'Las sillas de la noche se cobran siempre'),
        hacer: () async {
          final tilde = tester.widget<CheckboxListTile>(find.byKey(const Key('cobro_consumo_tilde')));
          expect(tilde.onChanged, isNull);
          expect(find.text('Las sillas de la noche se cobran siempre'), findsOneWidget);
          await tester.tap(find.byKey(const Key('cobro_consumo_tilde')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('cobro_anotar_consumo')), findsNothing);
          await tocar(tester, find.byKey(const Key('cobro_volver')));
        },
      );
    });

    testWidgets('sin la opción (la venta de entradas) no hay tilde', (tester) async {
      await abrirHoja(tester, consumo: null, hacer: () async {
        expect(find.byKey(const Key('cobro_consumo_tilde')), findsNothing);
        await tocar(tester, find.byKey(const Key('cobro_volver')));
      });
    });

    testWidgets('a 360 de ancho entra todo, con muchos nombres largos y el teclado', (tester) async {
      const muchos = OpcionDeConsumo(
        nombres: ['Maximiliano', 'Romina Belén', 'Tino', 'Lucho del sonido', 'Nicolás', 'Facundo'],
        resumen: '3 Coca-Cola 600 · 2 Fernet con coca · 1 Agua sin gas',
      );
      final r = await abrirHoja(tester, consumo: muchos, tamano: const Size(360, 740), hacer: () async {
        expect(tester.takeException(), isNull);
        await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
        expect(tester.takeException(), isNull, reason: 'nada se desborda');
        await tocar(tester, find.byKey(const Key('consumo_quien_Lucho del sonido')));
        await tocar(tester, find.byKey(const Key('consumo_otro')));
        await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Un nombre bastante largo de verdad');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
        expect(tester.takeException(), isNull, reason: 'la pregunta tampoco');
        await tocar(tester, find.byKey(const Key('consumo_si')));
      });
      expect((r as ConsumoPedido).deQuien, 'Un nombre bastante largo de verdad');
    });
  });

  group('VENDER de verdad', () {
    late OperadoresEnPrueba operadores;
    late BarraEnPrueba prueba;
    late Evento fiesta;
    late CajaBarra cajaDeMarta;
    late ProductoBarra coca, silla;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      operadores = OperadoresEnPrueba();
      operadores.operadores.lista.add(operadorDePrueba(_marta, 'Marta', '5555'));
      prueba = BarraEnPrueba();
      fiesta = fiestaDePrueba(BarraEnPrueba.id(1), 'ROTONDA', DateTime.now().add(const Duration(days: 5)));
      prueba.eventos.add(fiesta);
      final b = prueba.barra;
      b.reloj = () => DateTime.now().toUtc();
      coca = b.producto('Coca-Cola 600', categoria: 'Sin alcohol');
      silla = b.producto('Silla extra', categoria: 'Sillas');
      b.precio(fiesta.id, coca, 2500, orden: 0, stock: 10);
      b.precio(fiesta.id, silla, 8000, orden: 1);
      cajaDeMarta =
          await b.abrirCaja(eventoId: fiesta.id, operadorId: _marta, operadorNombre: 'Marta', numeroCaja: 1);
    });

    Future<void> abrir(WidgetTester tester, {Size tamano = const Size(1280, 800)}) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [...operadores.reemplazos, ...prueba.reemplazos],
        child: MaterialApp(home: VenderScreen(fiesta: fiesta, caja: cajaDeMarta)),
      ));
      final c = ProviderScope.containerOf(tester.element(find.byType(VenderScreen)));
      await c.read(appRoleProvider.notifier).entrarComoBarra(
            operadores.operadores.lista.single,
            const PermisosEfectivos(barra: true),
          );
      await tester.pumpAndSettle();
    }

    Future<void> tocar(WidgetTester tester, Finder f, {int veces = 1}) async {
      for (var i = 0; i < veces; i++) {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }
    }

    Finder producto(ProductoBarra p) => find.byKey(Key('producto_${p.id}'));

    testWidgets('se anota con quién, sube, el vale sale con CONSUMO y la próxima vez su nombre es un botón',
        (tester) async {
      await abrir(tester);
      await tocar(tester, producto(coca), veces: 2);
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
      await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Maxi');
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
      expect(find.text('MAXI · 2 Coca-Cola 600'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('consumo_si')));

      final v = prueba.barra.ventasGuardadas.single;
      final a = prueba.barra.anulacionesGuardadas.single;
      expect(a.ventaId, v.id);
      expect(a.quienConsumio, 'Maxi');
      expect(v.hechoPor, 'Marta');
      expect(prueba.subidas, [v.id], reason: 'la venta sube enseguida');
      expect(prueba.subidasDeLaBarra, ['barra_anulaciones ${a.id}'], reason: 'y la marca de consumo');

      // Los vales: sin plata ni ticket con precios.
      expect(find.byKey(const Key('vales_consumo_anotado')), findsOneWidget);
      expect(find.byKey(const Key('vales_venta_guardada')), findsNothing);
      expect(find.byKey(const Key('vales_ticket')), findsNothing);
      expect(find.byKey(const Key('vales_cobrado')), findsNothing, reason: 'no se cobró: sin plata');
      expect(tester.widget<Text>(find.byKey(const Key('vales_consumo_de'))).data, 'Consumo de MAXI · No se cobra');
      await tocar(tester, find.byKey(const Key('forma-todo-junto')));
      await tocar(tester, find.byKey(const Key('imprimir-todo-junto')));
      expect(prueba.papel.papeles.single.join('\n'), allOf(contains('CONSUMO'), contains('MAXI')));
      await tocar(tester, find.byKey(const Key('vales_listo')));

      // La próxima, "Maxi" ya es un botón.
      await tocar(tester, producto(coca));
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
      expect(find.byKey(const Key('consumo_quien_Maxi')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cobro_volver')));
    });

    testWidgets('sin el SÍ no se guarda nada, y la cuenta queda', (tester) async {
      await abrir(tester);
      await tocar(tester, producto(coca));
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
      await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Maxi');
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
      await tocar(tester, find.byKey(const Key('consumo_volver')));
      await tocar(tester, find.byKey(const Key('cobro_volver')));
      expect(prueba.barra.ventasGuardadas, isEmpty);
      expect(prueba.barra.anulacionesGuardadas, isEmpty);
      expect(tester.widget<Text>(find.byKey(const Key('vender_total'))).data, r'$ 2.500');
    });

    testWidgets('con una silla de la noche en la cuenta, el tilde está apagado', (tester) async {
      await abrir(tester);
      await tocar(tester, producto(coca));
      await tocar(tester, producto(silla));
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      final tilde = tester.widget<CheckboxListTile>(find.byKey(const Key('cobro_consumo_tilde')));
      expect(tilde.onChanged, isNull);
      expect(find.text('Las sillas de la noche se cobran siempre'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('cobro_volver')));
      expect(prueba.barra.ventasGuardadas, isEmpty);
    });

    testWidgets('el "Quedan" baja con el consumo', (tester) async {
      await abrir(tester);
      await tocar(tester, producto(coca), veces: 3);
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
      await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Tino');
      await tester.pumpAndSettle();
      await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
      await tocar(tester, find.byKey(const Key('consumo_si')));
      await tocar(tester, find.byKey(const Key('vales_listo')));
      if (find.byKey(const Key('vales_salir_igual')).evaluate().isNotEmpty) {
        await tocar(tester, find.byKey(const Key('vales_salir_igual')));
      }
      expect(find.text('Quedan 7'), findsOneWidget);
    });

    // Pedido del usuario (6-dic-2026): "acordate de los responsives para tablet, PC, tele".
    group('en cada tamaño', () {
      const tamanos = [
        ('un celular', Size(360, 740)),
        ('un celular acostado', Size(740, 360)),
        ('una tablet parada', Size(800, 1280)),
        ('una tablet acostada', Size(1280, 800)),
        ('una PC', Size(1366, 768)),
        ('la tele', Size(960, 540)),
      ];

      for (final (nombre, tamano) in tamanos) {
        testWidgets('en $nombre: el cobro con el tilde, la pregunta, los vales y VENTAS, sin desbordes',
            (tester) async {
          await abrir(tester, tamano: tamano);
          await tocar(tester, producto(coca), veces: 2);
          await tocar(tester, find.byKey(const Key('pagar_efectivo')));
          expect(tester.takeException(), isNull, reason: 'el cobro');
          await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
          expect(tester.takeException(), isNull, reason: 'el cobro con el tilde');
          await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Maxi');
          await tester.enterText(find.byKey(const Key('consumo_nota')), 'para el DJ, que no tenía agua');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'con el nombre y la nota');
          // En un celular acostado se desliza hasta el botón, como en el cobro de siempre.
          await tester.ensureVisible(find.byKey(const Key('cobro_anotar_consumo')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('cobro_anotar_consumo')).hitTestable(), findsOneWidget,
              reason: 'ANOTAR CONSUMO se toca');
          await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
          expect(tester.takeException(), isNull, reason: 'la pregunta');
          expect(find.byKey(const Key('consumo_si')).hitTestable(), findsOneWidget);
          await tocar(tester, find.byKey(const Key('consumo_si')));
          expect(tester.takeException(), isNull, reason: 'los vales');
          expect(find.byKey(const Key('vales_consumo_anotado')), findsOneWidget);
          await tocar(tester, find.byKey(const Key('forma-todo-junto')));
          await tocar(tester, find.byKey(const Key('imprimir-todo-junto')));
          await tocar(tester, find.byKey(const Key('vales_listo')));
          expect(find.byType(VenderScreen), findsOneWidget);

          await tocar(tester, find.byKey(const Key('vender_ventas')));
          expect(tester.takeException(), isNull, reason: 'VENTAS');
          final id = prueba.barra.ventasGuardadas.single.id;
          expect(tester.widget<Text>(find.byKey(Key('cobro_$id'))).data, 'CONSUMO · Maxi');
          expect(find.byKey(Key('anulada_$id')), findsNothing, reason: 'nunca "anulada"');
          expect(find.byKey(Key('ticket_$id')), findsNothing, reason: 'sin ticket con precios');
        });

        testWidgets('en $nombre: LAS CAJAS con el consumo, por persona, y el filtro', (tester) async {
          final b = prueba.barra;
          const r = RenglonVenta(productoId: 'x', nombre: 'Coca-Cola 600', precio: 2500, cantidad: 2);
          await b.vender(
            caja: cajaDeMarta,
            renglones: [RenglonVenta(productoId: coca.id, nombre: coca.nombre, precio: 2500, cantidad: 1)],
            medio: MedioBarra.efectivo,
            efectivo: 2500,
            quien: 'Marta',
          );
          final hecho = await b.anotarConsumo(
            caja: cajaDeMarta,
            renglones: [RenglonVenta(productoId: coca.id, nombre: r.nombre, precio: 2500, cantidad: 2)],
            deQuien: 'Maximiliano del sonido',
            nota: 'para el DJ, que no tenía agua',
            quien: 'Marta',
          );
          tester.view.physicalSize = tamano;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(ProviderScope(
            overrides: [
              ...operadores.reemplazos,
              ...prueba.reemplazos,
              barraDelJefeProvider.overrideWithValue(b),
              esRolJefeProvider.overrideWithValue(true),
            ],
            child: MaterialApp(home: Scaffold(body: CajasDeLaFiestaVista(fiesta: fiesta))),
          ));
          await tester.pumpAndSettle();
          // La lista arma solo lo que está a la vista: se desliza hasta lo que se busca.
          Future<void> verHasta(Finder f) async {
            await tester.scrollUntilVisible(
              f,
              150,
              scrollable: find.byWidgetPredicate(
                (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
              ).first,
            );
            await tester.pumpAndSettle();
          }

          expect(tester.takeException(), isNull, reason: 'la lista de cajas');
          await verHasta(find.byKey(Key('jefe_caja_consumo_${cajaDeMarta.id}')));
          expect(find.byKey(Key('jefe_caja_consumo_${cajaDeMarta.id}')), findsOneWidget);
          await tocar(tester, find.byKey(Key('jefe_caja_${cajaDeMarta.id}')));
          expect(tester.takeException(), isNull, reason: 'la caja abierta');
          await verHasta(find.byKey(Key('jefe_caja_consumos_${cajaDeMarta.id}')));
          expect(find.byKey(Key('jefe_caja_consumos_${cajaDeMarta.id}')), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'el consumo por persona');
          final id = hecho.venta.id;
          await verHasta(find.byKey(const Key('jefe_filtro_consumo')));
          await tocar(tester, find.byKey(const Key('jefe_filtro_consumo')));
          await verHasta(find.byKey(Key('jefe_consumo_$id')));
          expect(tester.takeException(), isNull, reason: 'el filtro Consumo');
          expect(find.byKey(Key('jefe_consumo_$id')), findsOneWidget);
          final anular = tester.widget<TextButton>(find.byKey(Key('jefe_anular_$id')));
          expect(anular.onPressed, isNull, reason: 'un consumo no se anula');
          expect(find.byKey(Key('jefe_consumo_porque_$id')), findsOneWidget);
          // En el celular acostado la caja va dentro de otra lista: el filtro se elige directo.
          Future<void> filtro(String cual) async {
            tester.widget<ChoiceChip>(find.byKey(Key('jefe_filtro_$cual'))).onSelected!(true);
            await tester.pumpAndSettle();
          }

          await filtro('anuladas');
          expect(find.byKey(Key('jefe_consumo_$id')), findsNothing, reason: 'no está entre las anuladas');
          await filtro('efectivo');
          expect(find.byKey(Key('jefe_consumo_$id')), findsNothing, reason: 'ni entre las de efectivo');
        });
      }
    });
  });
}
