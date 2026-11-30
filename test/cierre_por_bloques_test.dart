// El cierre de caja de entradas en bloques (6.9.10): bonificadas, precio entero,
// de afuera y lo sin cargo, por caja y por día. Puro: sin pantalla ni base. El
// caso de la Técnica, en chico y con nombres inventados: una caja abierta el
// 26-nov que siguió vendiendo el 27, el 28 y el 30.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/entradas/cuentas/cierre_por_bloques.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/eventos/services/caja_de_entregas.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;
import 'package:arguello_events/models/entrega_entradas.dart' show ParteEntrega;

const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _ceibo = 'c0000000-0000-4000-8000-000000000001';
const _ulmo = 'c0000000-0000-4000-8000-000000000002';

/// Una hora de Argentina (UTC−3) de noviembre de 2026.
DateTime _ar(int dia, int hora, [int minuto = 0]) =>
    DateTime.utc(2026, 11, dia, hora + 3, minuto);

CajaEntradas _caja({double cambio = 0, DateTime? abre}) => CajaEntradas.abrir(
      eventoId: _fiesta,
      operadorNombre: 'Carla',
      cambioInicial: cambio,
      ahora: abre ?? _ar(26, 17),
    );

var _numero = 0;

VentaEntradas _venta(
  CajaEntradas caja, {
  required DateTime cuando,
  String? familia,
  int bonificadas = 0,
  int sueltas = 0,
  MedioBarra medio = MedioBarra.efectivo,
  double efectivoMixto = 0,
  String? numerosBon,
  String? numerosAnt,
}) {
  final renglones = [
    if (bonificadas > 0)
      RenglonEntradas.lugar(
        nombre: 'Entrada de lugar adicional (50 %)',
        precioLista: 10000,
        descuentoPct: 50,
        cantidad: bonificadas,
      ).conNumeros(numerosBon),
    if (sueltas > 0)
      RenglonEntradas.suelta(
        nombre: 'Entrada',
        precioLista: 10000,
        descuentoPct: 0,
        cantidad: sueltas,
      ).conNumeros(numerosAnt),
  ];
  final total = renglones.fold<double>(0, (s, r) => s + r.subtotal);
  final enMano = switch (medio) {
    MedioBarra.efectivo => total,
    MedioBarra.mixto => efectivoMixto,
    _ => 0.0,
  };
  return VentaEntradas.nueva(
    cajaEntradasId: caja.id,
    eventoId: _fiesta,
    numero: ++_numero,
    contratoAlumnoId: familia,
    compradorNombre: familia == null ? 'PÉREZ, LUIS' : 'FAMILIA',
    renglones: renglones,
    medio: medio,
    efectivo: enMano,
    transferencia: total - enMano,
    ahora: cuando,
  );
}

EntregaDeLaCaja _entrega({
  required String alumno,
  required DateTime cuando,
  required ParteEntrega parte,
  required int cuantas,
  List<TramoTalonario> tramos = const [],
  bool anulada = false,
}) =>
    EntregaDeLaCaja(
      alumnoId: alumno,
      familia: alumno == _ceibo ? 'CEIBO, ANA' : 'ULMO, CELIA',
      quien: 'Carla',
      cuando: cuando,
      parte: parte,
      pulseras: parte == ParteEntrega.pulseras ? cuantas : 0,
      generales: parte == ParteEntrega.generales ? cuantas : 0,
      tramos: tramos,
      lasPulseras: parte == ParteEntrega.pulseras
          ? (anulada
              ? ComoQuedoLaParte.anulada(at: cuando, por: 'Jefe', motivo: 'error')
              : const ComoQuedoLaParte.vigente())
          : null,
      lasGenerales: parte == ParteEntrega.generales
          ? (anulada
              ? ComoQuedoLaParte.anulada(at: cuando, por: 'Jefe', motivo: 'error')
              : const ComoQuedoLaParte.vigente())
          : null,
    );

void main() {
  test('los cuatro bloques: bonificadas, precio entero, de afuera y lo sin cargo', () {
    final caja = _caja(cambio: 10000, abre: _ar(30, 9));
    final ventas = [
      _venta(caja, cuando: _ar(30, 10), familia: _ceibo, bonificadas: 8, numerosBon: '13-20'),
      _venta(caja, cuando: _ar(30, 11), familia: _ulmo, sueltas: 2, numerosAnt: '7-8'),
      _venta(caja, cuando: _ar(30, 12), sueltas: 4, numerosAnt: '3-6'),
    ];
    final c = CierrePorBloques.deLaCaja(caja, ventas, const [], entregas: [
      _entrega(alumno: _ceibo, cuando: _ar(30, 9, 30), parte: ParteEntrega.pulseras, cuantas: 3),
      _entrega(
        alumno: _ceibo,
        cuando: _ar(30, 9, 31),
        parte: ParteEntrega.generales,
        cuantas: 5,
        tramos: const [TramoTalonario(101, 105)],
      ),
    ]);
    final bon = c.bloque(BloqueDeEntradas.bonificadas);
    expect(bon.cantidad, 8);
    expect(bon.total, 40000);
    expect(bon.numeros, const [TramoTalonario(13, 20)]);
    expect(bon.familias, 1);
    final entero = c.bloque(BloqueDeEntradas.precioEntero);
    expect(entero.cantidad, 2);
    expect(entero.total, 20000);
    expect(entero.numeros, const [TramoTalonario(7, 8)]);
    final afuera = c.bloque(BloqueDeEntradas.deAfuera);
    expect(afuera.cantidad, 4);
    expect(afuera.total, 40000);
    expect(afuera.familias, 0);
    expect(c.entradasVendidas, 14);
    expect(c.vendido, 100000);
    expect(c.tieneQueHaber, 110000, reason: 'el cambio más el efectivo');
    expect(c.sinCargo.pulseras, 3);
    expect(c.sinCargo.generales, 5);
    expect(c.sinCargo.familias, 1);
    expect(c.sinCargo.numerosDeGenerales, const [TramoTalonario(101, 105)]);
    expect(c.enOrden.map((b) => b.bloque), [
      BloqueDeEntradas.bonificadas,
      BloqueDeEntradas.precioEntero,
      BloqueDeEntradas.deAfuera,
    ], reason: '"Otras" no aparece vacía');
  });

  test('una venta con bonificadas y precio entero se parte, y la plata suma justo', () {
    final caja = _caja(abre: _ar(30, 9));
    // 2 bonificadas ($10.000) y 1 entera ($10.000): $20.000, mixto con $7.777 en
    // mano.
    final v = _venta(
      caja,
      cuando: _ar(30, 10),
      familia: _ceibo,
      bonificadas: 2,
      sueltas: 1,
      medio: MedioBarra.mixto,
      efectivoMixto: 7777,
      numerosBon: '1-2',
      numerosAnt: '9-9',
    );
    final lineas = CierrePorBloques.lineasDeLaVenta(v);
    expect(lineas.map((l) => l.bloque),
        [BloqueDeEntradas.bonificadas, BloqueDeEntradas.precioEntero]);
    expect(lineas[0].cantidad, 2);
    expect(lineas[1].cantidad, 1);
    expect(lineas[0].numeros, const [TramoTalonario(1, 2)]);
    expect(lineas[1].numeros, const [TramoTalonario(9, 9)]);
    // La mitad para cada uno, en centavos, y lo que sobra al último.
    expect(lineas[0].efectivo, 3888.5);
    expect(lineas[1].efectivo, 3888.5);
    expect(lineas[0].efectivo + lineas[1].efectivo, 7777);
    expect(lineas[0].total + lineas[1].total, 20000);
  });

  test('la anulada no cuenta, ni en lo que tiene que haber: va aparte con su motivo', () {
    final caja = _caja(cambio: 5000, abre: _ar(30, 9));
    final buena = _venta(caja, cuando: _ar(30, 10), sueltas: 1);
    final mala = _venta(caja, cuando: _ar(30, 11), sueltas: 3);
    final c = CierrePorBloques.deLaCaja(caja, [buena, mala], [
      AnulacionEntradas.de(mala, motivo: 'se equivocó', devueltas: true, ahora: _ar(30, 12)),
    ]);
    expect(c.entradasVendidas, 1);
    expect(c.tieneQueHaber, 15000);
    expect(c.anuladas, hasLength(1));
    expect(c.anuladas.single.anulacion.motivo, 'se equivocó');
  });

  test('la caja del 26-nov que vendió el 27, el 28 y el 30: un cierre por día', () {
    final caja = _caja(cambio: 0, abre: _ar(26, 17, 20));
    final ventas = [
      _venta(caja, cuando: _ar(27, 19), sueltas: 4, numerosAnt: '301-304'),
      _venta(caja, cuando: _ar(28, 18), sueltas: 1, numerosAnt: '1-1'),
      _venta(caja, cuando: _ar(30, 10), familia: _ceibo, bonificadas: 8, numerosBon: '13-20'),
      _venta(caja, cuando: _ar(30, 11, 47), sueltas: 4, numerosAnt: '3-6'),
    ];
    expect(CierrePorBloques.diasDeLaCaja(caja, ventas), [
      DateTime.utc(2026, 11, 26),
      DateTime.utc(2026, 11, 27),
      DateTime.utc(2026, 11, 28),
      DateTime.utc(2026, 11, 30),
    ]);
    final d27 = CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 27));
    expect(d27.bloque(BloqueDeEntradas.deAfuera).total, 40000);
    expect(d27.vendido, 40000);
    final d30 = CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 30));
    expect(d30.bloque(BloqueDeEntradas.bonificadas).total, 40000);
    expect(d30.bloque(BloqueDeEntradas.deAfuera).total, 40000);
    expect(d30.vendido, 80000);
    final entera = CierrePorBloques.deLaCaja(caja, ventas, const []);
    expect(entera.vendido, 130000);
  });

  test('el día es el de Argentina: las 23:30 del 27 son del 27, la 0:30 del 28 es del 28', () {
    final caja = _caja(abre: _ar(27, 20));
    final ventas = [
      _venta(caja, cuando: _ar(27, 23, 30), sueltas: 1),
      _venta(caja, cuando: _ar(28, 0, 30), sueltas: 2),
    ];
    expect(CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 27)).entradasVendidas, 1);
    expect(CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 28)).entradasVendidas, 2);
    expect(CierrePorBloques.diaAr(DateTime.utc(2026, 11, 28, 2, 59)), DateTime.utc(2026, 11, 27));
    expect(CierrePorBloques.diaAr(DateTime.utc(2026, 11, 28, 3)), DateTime.utc(2026, 11, 28));
    final (desde, hasta) = CierrePorBloques.ventanaDelDia(DateTime.utc(2026, 11, 28));
    expect(desde, DateTime.utc(2026, 11, 28, 3));
    expect(hasta, DateTime.utc(2026, 11, 29, 3));
  });

  test('el cambio va solo en el día en que se abrió la caja', () {
    final caja = _caja(cambio: 5000, abre: _ar(26, 17));
    final ventas = [_venta(caja, cuando: _ar(27, 10), sueltas: 1)];
    expect(CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 26)).cambio, 5000);
    expect(CierrePorBloques.deLaCaja(caja, ventas, const [], dia: DateTime.utc(2026, 11, 27)).cambio, 0);
    expect(CierrePorBloques.deLaCaja(caja, ventas, const []).cambio, 5000);
  });

  test('lo sin cargo: las anuladas no cuentan en los totales, pero se ven', () {
    final caja = _caja(abre: _ar(30, 9));
    final c = CierrePorBloques.deLaCaja(caja, const [], const [], entregas: [
      _entrega(alumno: _ceibo, cuando: _ar(30, 10), parte: ParteEntrega.generales, cuantas: 5),
      _entrega(alumno: _ulmo, cuando: _ar(30, 11), parte: ParteEntrega.generales, cuantas: 6, anulada: true),
      // De otro día: con [dia], no entra.
      _entrega(alumno: _ulmo, cuando: _ar(29, 11), parte: ParteEntrega.pulseras, cuantas: 2),
    ], dia: DateTime.utc(2026, 11, 30));
    expect(c.sinCargo.entregas, hasLength(2));
    expect(c.sinCargo.generales, 5);
    expect(c.sinCargo.pulseras, 0);
    expect(c.sinCargo.familias, 1);
    expect(c.vendido, 0, reason: 'lo sin cargo no es plata');
  });

  test('una venta cuyos renglones no dan su total va entera a "Otras": la plata no se pierde', () {
    final caja = _caja(abre: _ar(30, 9));
    final v = _venta(caja, cuando: _ar(30, 10), sueltas: 2);
    final rara = VentaEntradas.fromMap({...v.toMap(), 'total': 25000.0, 'efectivo': 25000.0});
    final c = CierrePorBloques.deLaCaja(caja, [rara], const []);
    expect(c.bloque(BloqueDeEntradas.otras).total, 25000);
    expect(c.enOrden.map((b) => b.bloque), contains(BloqueDeEntradas.otras));
    expect(c.vendido, 25000);
  });

  test('el día del jefe: todas las cajas de ese día, con el cambio de las que abrieron ese día', () {
    final carla = _caja(cambio: 10000, abre: _ar(30, 9));
    final jefe = CajaEntradas.abrir(
      eventoId: 'e0000000-0000-4000-8000-000000000002',
      operadorNombre: 'Jefe',
      cambioInicial: 0,
      ahora: _ar(30, 15),
    );
    final ventas = [
      _venta(carla, cuando: _ar(30, 10), familia: _ceibo, bonificadas: 8),
      _venta(jefe, cuando: _ar(30, 16), sueltas: 1),
      // Del 29: no entra.
      _venta(carla, cuando: _ar(29, 16), sueltas: 3),
    ];
    final d = CierrePorBloques.delDia(DateTime.utc(2026, 11, 30), [carla, jefe], ventas, const []);
    expect(d.caja, isNull);
    expect(d.cambio, 10000);
    expect(d.bloque(BloqueDeEntradas.bonificadas).total, 40000);
    expect(d.bloque(BloqueDeEntradas.deAfuera).total, 10000);
    expect(d.vendido, 50000);
  });
}
