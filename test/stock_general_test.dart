import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/cuenta_barra.dart';
import 'package:arguello_events/features/barra/cuentas/stock_general.dart';
import 'package:arguello_events/features/barra/cuentas/stock_por_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/datos/movimiento_de_stock.dart';
import 'package:arguello_events/features/barra/jefe/arranque_con_la_anterior.dart';

/// **El stock general: las fiestas del mismo día comparten el stock mientras el jefe no lo
/// divida** (8-dic-2026, el usuario: "si el jefe no dividió, muestra el total en ambas
/// fiestas; total va a decir cuánto gastaron y la idea es que se reste bien lo que se
/// consumió"). El 12 hay dos fiestas: GREGORIA y BUENA VISTA (nombres de prueba).
const _gregoria = 'e0000000-0000-4000-8000-000000000012';
const _buenaVista = 'e0000000-0000-4000-8000-000000000013';
const _guemes = 'e0000000-0000-4000-8000-000000000007';
const _heineken = 'p0000000-0000-4000-8000-000000000001';
const _corona = 'p0000000-0000-4000-8000-000000000002';

void main() {
  final ahora = DateTime.utc(2026, 12, 12, 23);

  PrecioBarra precio(String evento, String producto, int? stock) => PrecioBarra.para(
        eventoId: evento,
        productoId: producto,
        precio: 6000,
        stockInicial: stock,
        ahora: ahora,
      );

  final numeros = <String, int>{};
  VentaBarra vender(CajaBarra c, String producto, int cantidad) {
    final r = [RenglonVenta(productoId: producto, nombre: 'x', precio: 6000, cantidad: cantidad)];
    final n = (numeros[c.id] ?? 0) + 1;
    numeros[c.id] = n;
    return VentaBarra.nueva(
      cajaBarraId: c.id,
      eventoId: c.eventoId,
      numero: n,
      renglones: r,
      medio: MedioBarra.efectivo,
      efectivo: CuentaBarra(r).total,
      deviceId: 'tablet',
      ahora: ahora,
    );
  }

  StockPorBarra cuenta(
    String evento,
    List<PrecioBarra> precios, {
    List<VentaBarra> ventas = const [],
    List<CajaBarra> cajas = const [],
    List<StockEnLaBarra> repartos = const [],
    List<MovimientoDeStock> movimientos = const [],
  }) =>
      StockPorBarra.de(
        eventoId: evento,
        precios: precios,
        repartos: repartos,
        movimientos: movimientos,
        ventas: ventas,
        cajas: cajas,
        anulaciones: const [],
      );

  group('qué fiestas son del mismo día y qué comparten', () {
    test('las del mismo día, sin las canceladas', () {
      final fiestas = <FiestaDelDia>[
        (id: _gregoria, fecha: DateTime(2026, 12, 12, 21), cancelada: false),
        (id: _buenaVista, fecha: DateTime(2026, 12, 12, 22), cancelada: false),
        (id: _guemes, fecha: DateTime(2026, 12, 7, 21), cancelada: false),
        (id: 'cancelada', fecha: DateTime(2026, 12, 12, 20), cancelada: true),
      ];
      expect(hermanasDelDia(eventoId: _gregoria, fecha: DateTime(2026, 12, 12, 21), fiestas: fiestas), [_buenaVista]);
      expect(hermanasDelDia(eventoId: _guemes, fecha: DateTime(2026, 12, 7, 21), fiestas: fiestas), isEmpty);
    });

    test('se comparte lo que llevan stock las dos, salvo lo que el jefe dividió', () {
      final propios = [precio(_gregoria, _heineken, 480), precio(_gregoria, _corona, 240)];
      final suyos = [precio(_buenaVista, _heineken, 480), precio(_buenaVista, _corona, 240)];
      expect(productosCompartidos(propios: propios, deLasHermanas: suyos, delDia: const []), {_heineken, _corona});
      final dividido = StockDelDia.para(dia: '2026-12-12', productoId: _corona, dividido: true, total: 240, ahora: ahora);
      expect(productosCompartidos(propios: propios, deLasHermanas: suyos, delDia: [dividido]), {_heineken});
      // Sin la otra, nada que compartir.
      expect(productosCompartidos(propios: propios, deLasHermanas: const [], delDia: const []), isEmpty);
    });
  });

  group('sin dividir, las dos muestran el mismo total y se resta lo de las dos', () {
    final cajaG = CajaBarra.abrir(eventoId: _gregoria, numeroCaja: 1, ahora: ahora);
    final cajaB = CajaBarra.abrir(eventoId: _buenaVista, numeroCaja: 1, ahora: ahora);
    final ventasG = [vender(cajaG, _heineken, 120)];
    final ventasB = [vender(cajaB, _heineken, 95)];
    final g = cuenta(_gregoria, [precio(_gregoria, _heineken, 480)], ventas: ventasG, cajas: [cajaG]);
    final b = cuenta(_buenaVista, [precio(_buenaVista, _heineken, 480)], ventas: ventasB, cajas: [cajaB]);

    test('Cargaste 480 · Se vendieron 120 y 95 · Quedan 265, en las dos', () {
      final enG = g.compartiendo([b], {_heineken});
      final enB = b.compartiendo([g], {_heineken});
      for (final s in [enG, enB]) {
        final t = s.totales[_heineken]!;
        expect(t.inicial, 480);
        expect(t.vendido, 215);
        expect(t.queda, 265);
      }
      // El depósito es uno solo: lo vendido en la otra fiesta también salió de ahí.
      expect(enG.en(kDeposito, _heineken)!.queda, 265);
    });

    test('lo que una reparte en sus barras sale del depósito de las dos', () {
      final reparto = StockEnLaBarra.para(
        eventoId: _buenaVista,
        productoId: _heineken,
        barra: 'Barra 1',
        arranque: 100,
        ahora: ahora,
      );
      final conReparto = cuenta(_buenaVista, [precio(_buenaVista, _heineken, 480)], repartos: [reparto]);
      final enG = cuenta(_gregoria, [precio(_gregoria, _heineken, 480)]).compartiendo([conReparto], {_heineken});
      expect(enG.en(kDeposito, _heineken)!.queda, 380, reason: 'no se reparte dos veces lo mismo');
      expect(enG.totales[_heineken]!.queda, 480, reason: 'el total no cambia: sigue en la barra de la otra');
    });

    test('si quedaron con totales distintos (una PC vieja), las dos usan el mismo: el más alto', () {
      final b400 = cuenta(_buenaVista, [precio(_buenaVista, _heineken, 400)], ventas: ventasB, cajas: [cajaB]);
      for (final s in [g.compartiendo([b400], {_heineken}), b400.compartiendo([g], {_heineken})]) {
        expect(s.totales[_heineken]!.inicial, 480);
        expect(s.totales[_heineken]!.queda, 265);
      }
    });

    test('lo no compartido (dividido) queda como estaba', () {
      expect(g.compartiendo([b], const {}).totales[_heineken]!.queda, 360);
    });
  });

  group('STOCK GENERAL de un día', () {
    final cajaG = CajaBarra.abrir(eventoId: _gregoria, numeroCaja: 1, ahora: ahora);
    final cajaB = CajaBarra.abrir(eventoId: _buenaVista, numeroCaja: 1, ahora: ahora);
    final nombres = {_heineken: 'HEINEKEN 330', _corona: 'CORONA 710'};

    test('compartido: lo que hay, lo vendido en cada una y lo que queda', () {
      final precios = {
        _gregoria: [precio(_gregoria, _heineken, 480)],
        _buenaVista: [precio(_buenaVista, _heineken, 480)],
      };
      final filas = stockGeneralDelDia(
        fiestas: [_gregoria, _buenaVista],
        precios: precios,
        stocks: {
          _gregoria: cuenta(_gregoria, precios[_gregoria]!, ventas: [vender(cajaG, _heineken, 120)], cajas: [cajaG]),
          _buenaVista: cuenta(_buenaVista, precios[_buenaVista]!, ventas: [vender(cajaB, _heineken, 95)], cajas: [cajaB]),
        },
        delDia: const [],
        nombres: nombres,
      );
      final f = filas.single;
      expect(f.dividido, isFalse);
      expect(f.hay, 480);
      expect(f.vendido, {_gregoria: 120, _buenaVista: 95});
      expect(f.quedan, 265);
      expect(f.minimo, {_gregoria: 120, _buenaVista: 95});
      expect(vendidoEnCadaUna(f.vendido, {_gregoria: 'GREGORIA', _buenaVista: 'BUENA VISTA'}),
          '120 en GREGORIA y 95 en BUENA VISTA');
    });

    test('dividido: lo que lleva cada una y lo sin repartir, que no se pierde', () {
      final precios = {
        _gregoria: [precio(_gregoria, _corona, 120)],
        _buenaVista: [precio(_buenaVista, _corona, 80)],
      };
      final filas = stockGeneralDelDia(
        fiestas: [_gregoria, _buenaVista],
        precios: precios,
        stocks: {
          _gregoria: cuenta(_gregoria, precios[_gregoria]!, ventas: [vender(cajaG, _corona, 43)], cajas: [cajaG]),
          _buenaVista: cuenta(_buenaVista, precios[_buenaVista]!, ventas: [vender(cajaB, _corona, 30)], cajas: [cajaB]),
        },
        delDia: [StockDelDia.para(dia: '2026-12-12', productoId: _corona, dividido: true, total: 240, ahora: ahora)],
        nombres: nombres,
      );
      final f = filas.single;
      expect(f.dividido, isTrue);
      expect(f.hay, 240);
      expect(f.lleva, {_gregoria: 120, _buenaVista: 80});
      expect(f.sinRepartir, 40);
      expect(f.quedan, 77 + 50 + 40);
      // No se puede dividir por debajo de lo que ya se usó.
      expect(errorAlDividir(f, {_gregoria: 30, _buenaVista: 80}, {_gregoria: 'GREGORIA'}),
          contains('GREGORIA ya usó 43'));
      expect(errorAlDividir(f, {_gregoria: 100, _buenaVista: 80}, const {}), isNull);
      expect(
        sinRepartirDelDia(
          delDia: [StockDelDia.para(dia: '2026-12-12', productoId: _corona, dividido: true, total: 240, ahora: ahora)],
          precios: [...precios[_gregoria]!, ...precios[_buenaVista]!],
        ),
        {_corona: 40},
      );
    });
  });

  group('el recordatorio para dividir', () {
    test('solo mientras haya algo compartido con otra fiesta', () {
      expect(AvisoDeDividir.texto(compartidos: {_heineken}, conQuien: ['BUENA VISTA']),
          startsWith('Ese día también está BUENA VISTA. El stock está compartido entre las dos'));
      expect(AvisoDeDividir.texto(compartidos: const {}, conQuien: ['BUENA VISTA']), isNull);
      expect(AvisoDeDividir.pregunta(['BUENA VISTA']), '¿Dividís el stock con BUENA VISTA antes de la fiesta?');
      expect(AvisoDeDividir.linea(['A', 'B']), 'Stock compartido con A y B');
    });
  });

  group('de fiesta en fiesta, con lo compartido', () {
    OrigenDeLaCarga origen(String evento, DateTime fecha, int stock, int vendido) {
      final caja = CajaBarra.abrir(eventoId: evento, numeroCaja: 1, ahora: ahora);
      final p = [precio(evento, _heineken, stock)];
      return OrigenDeLaCarga(
        fecha: fecha,
        precios: p,
        costos: const [],
        recetas: const [],
        recargo: null,
        totales: cuenta(evento, p, ventas: [vender(caja, _heineken, vendido)], cajas: [caja]).totales,
      );
    }

    test('la segunda fiesta del mismo día arranca con el mismo total, compartido (antes, con el resto)', () {
      final carga = ArranqueConLaAnterior.armar(
        destino: _buenaVista,
        origenes: [origen(_guemes, DateTime(2026, 12, 7), 600, 120)],
        productosActivos: {_heineken},
        compartidoConLasHermanas: {_heineken: 480},
        ahora: ahora,
      );
      expect(carga.precios.single.stockInicial, 480);
    });

    test('al día siguiente lo compartido se cuenta una vez, más lo que quedó sin repartir', () {
      // Las dos del 12 ya muestran el total compartido (265 cada una).
      final g = origen(_gregoria, DateTime(2026, 12, 12), 480, 215);
      final b = origen(_buenaVista, DateTime(2026, 12, 12), 480, 215);
      final carga = ArranqueConLaAnterior.armar(
        destino: 'e0000000-0000-4000-8000-000000000018',
        origenes: [g, b],
        productosActivos: {_heineken},
        compartidosEntreLasAnteriores: {_heineken},
        ahora: ahora,
      );
      expect(carga.precios.single.stockInicial, 265, reason: 'no 530');
      // Si una no pudo leer a la otra (dice más de lo que queda), lo menor; va primera en el
      // orden (la más nueva) para que no alcance con tomar la primera.
      final mal = origen(_buenaVista, DateTime(2026, 12, 12, 23), 480, 95);
      final conUnaMal = ArranqueConLaAnterior.armar(
        destino: 'e0000000-0000-4000-8000-000000000018',
        origenes: [g, mal],
        productosActivos: {_heineken},
        compartidosEntreLasAnteriores: {_heineken},
        ahora: ahora,
      );
      expect(conUnaMal.precios.single.stockInicial, 265);
      final dividido = ArranqueConLaAnterior.armar(
        destino: 'e0000000-0000-4000-8000-000000000018',
        origenes: [origen(_gregoria, DateTime(2026, 12, 12), 120, 43), origen(_buenaVista, DateTime(2026, 12, 12), 80, 30)],
        productosActivos: {_heineken},
        sinRepartir: {_heineken: 40},
        ahora: ahora,
      );
      expect(dividido.precios.single.stockInicial, 77 + 50 + 40);
    });
  });
}
