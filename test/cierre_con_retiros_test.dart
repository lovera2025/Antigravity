import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/cierre_de_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/impresion/modelo_ticket.dart';
import 'package:arguello_events/features/barra/impresion/ticket_esc_pos.dart';

/// Los retiros y el cambio de la encargada (v84, plan del 4-dic): entran en el efectivo
/// que tiene que haber al cerrar. Retirar resta; dar cambio suma; el ajuste del cambio
/// (se anotó mal al abrir) suma o resta. Solo se agregan filas.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';

void main() {
  final noche = DateTime.utc(2026, 12, 5, 2);
  final caja = CajaBarra.abrir(eventoId: _fiesta, numeroCaja: 1, sede: 'Barra 1', cambioInicial: 15000, ahora: noche);
  final otra = CajaBarra.abrir(eventoId: _fiesta, numeroCaja: 2, sede: 'Barra 1', ahora: noche);

  VentaBarra vender(int n, {double efectivo = 0, double transferencia = 0}) => VentaBarra.nueva(
        cajaBarraId: caja.id,
        eventoId: _fiesta,
        numero: n,
        renglones: [
          RenglonVenta(productoId: 'p1', nombre: 'Cerveza', precio: efectivo + transferencia, cantidad: 1),
        ],
        medio: transferencia > 0 ? MedioBarra.transferencia : MedioBarra.efectivo,
        efectivo: efectivo,
        transferencia: transferencia,
        ahora: noche,
      );

  MovimientoDeCaja mov(TipoMovimientoDeCaja tipo, double monto, {CajaBarra? de}) => MovimientoDeCaja.nuevo(
        eventoId: _fiesta,
        cajaBarraId: (de ?? caja).id,
        tipo: tipo,
        monto: monto,
        motivo: 'porque sí',
        hechoPor: 'Romi',
        ahora: noche,
      );

  final ventas = [vender(1, efectivo: 12000), vender(2, transferencia: 8000)];

  test('sin movimientos, lo de siempre: el cambio más el efectivo vendido', () {
    final c = CierreDeBarra.de(caja, ventas, const []);
    expect(c.efectivoEsperado, 27000);
    expect((c.cambioAgregado, c.retirado), (0, 0));
  });

  test('el retiro resta, el cambio suma y el ajuste corrige: \$27.000 − 20.000 + 5.000 − 3.000 = \$9.000', () {
    final c = CierreDeBarra.de(caja, ventas, const [], movimientos: [
      mov(TipoMovimientoDeCaja.retiro, 20000),
      mov(TipoMovimientoDeCaja.cambio, 5000),
      mov(TipoMovimientoDeCaja.ajusteCambio, -3000),
    ]);
    expect(c.retirado, 20000);
    expect(c.cambioAgregado, 2000);
    expect(c.efectivoEsperado, 9000);
    expect(c.diferenciaCon(9500), 500, reason: 'la diferencia sale del esperado con los movimientos');
    expect(c.total, 20000, reason: 'lo vendido no cambia');
  });

  test('lo de otra caja no cuenta, y el mismo movimiento llegado dos veces cuenta una', () {
    final retiro = mov(TipoMovimientoDeCaja.retiro, 10000);
    final c = CierreDeBarra.de(caja, ventas, const [], movimientos: [
      retiro,
      retiro,
      mov(TipoMovimientoDeCaja.retiro, 99999, de: otra),
    ]);
    expect(c.efectivoEsperado, 17000);
  });

  test('toda la fiesta junta suma los movimientos de todas las cajas que recibe', () {
    final f = CierreDeBarra.deLaFiesta(ventas, const [], cambioInicial: 15000, movimientos: [
      mov(TipoMovimientoDeCaja.retiro, 10000),
      mov(TipoMovimientoDeCaja.cambio, 2000, de: otra),
    ]);
    expect(f.efectivoEsperado, 15000 + 12000 - 10000 + 2000);
  });

  test('un movimiento de un tipo que esta versión no conoce no cuenta', () {
    final raro = MovimientoDeCaja.fromMap({...mov(TipoMovimientoDeCaja.retiro, 5000).toMap(), 'tipo': 'algo_nuevo'});
    expect(raro.tipo, isNull);
    expect(CierreDeBarra.de(caja, ventas, const [], movimientos: [raro]).efectivoEsperado, 27000);
  });

  test('sin monto o sin el porqué no se arma; el retiro y el cambio van en positivo', () {
    MovimientoDeCaja armar(TipoMovimientoDeCaja t, double monto, String motivo) => MovimientoDeCaja.nuevo(
          eventoId: _fiesta,
          cajaBarraId: caja.id,
          tipo: t,
          monto: monto,
          motivo: motivo,
          ahora: noche,
        );
    expect(() => armar(TipoMovimientoDeCaja.retiro, 0, 'x'), throwsArgumentError);
    expect(() => armar(TipoMovimientoDeCaja.retiro, -100, 'x'), throwsArgumentError);
    expect(() => armar(TipoMovimientoDeCaja.cambio, -100, 'x'), throwsArgumentError);
    expect(() => armar(TipoMovimientoDeCaja.retiro, 100, '   '), throwsArgumentError);
    expect(armar(TipoMovimientoDeCaja.ajusteCambio, -100, 'se anotó mal').efectoEnCentavos, -10000);
  });

  test('va y vuelve de la base igual', () {
    final m = mov(TipoMovimientoDeCaja.ajusteCambio, -3000);
    expect(MovimientoDeCaja.fromMap(m.toMap()).toMap(), m.toMap());
  });

  // 29-nov-2026, pedido del usuario: en la noche simulada Romi sacó $10.000 y después se
  // anuló una venta en efectivo de $13.000, y "Efectivo esperado −$5.000" confundía.
  group('por qué el efectivo esperado da negativo', () {
    final sinCambio = CajaBarra.abrir(eventoId: _fiesta, numeroCaja: 3, sede: 'Barra 1', ahora: noche);
    VentaBarra deSinCambio(int n, double efectivo) => VentaBarra.nueva(
          cajaBarraId: sinCambio.id,
          eventoId: _fiesta,
          numero: n,
          renglones: [RenglonVenta(productoId: 'p1', nombre: 'Speed', precio: efectivo, cantidad: 1)],
          medio: MedioBarra.efectivo,
          efectivo: efectivo,
          ahora: noche,
        );
    MovimientoDeCaja sacar(double monto) => mov(TipoMovimientoDeCaja.retiro, monto, de: sinCambio);

    test('se anuló una venta en efectivo después de sacar plata: lo explica', () {
      final grande = deSinCambio(1, 13000);
      final c = CierreDeBarra.de(
        sinCambio,
        [grande, deSinCambio(2, 2000)],
        [AnulacionBarra.de(grande, motivo: 'se cobró mal', ahora: noche)],
        movimientos: [sacar(10000)],
      );
      expect(c.efectivoEsperado, -8000, reason: 'la cuenta no cambia: la anulada deja de contar');
      expect(c.porQueDaNegativo, contains('se anuló una venta en efectivo después de sacar plata'));
    });

    test('se sacó más de lo que entró, sin anular nada: lo dice distinto', () {
      final c = CierreDeBarra.de(sinCambio, [deSinCambio(1, 2000)], const [], movimientos: [sacar(5000)]);
      expect(c.efectivoEsperado, -3000);
      expect(c.porQueDaNegativo, 'Da negativo porque se sacó más plata de la que entró a la caja.');
    });

    test('en cero o positivo no dice nada', () {
      expect(CierreDeBarra.de(caja, ventas, const []).porQueDaNegativo, isNull);
      final justo = CierreDeBarra.de(sinCambio, [deSinCambio(1, 2000)], const [], movimientos: [sacar(2000)]);
      expect(justo.efectivoEsperado, 0);
      expect(justo.porQueDaNegativo, isNull);
    });

    test('el papel del cierre lo dice debajo del efectivo esperado', () {
      final grande = deSinCambio(1, 13000);
      final cuentas = CierreDeBarra.de(
        sinCambio,
        [grande],
        [AnulacionBarra.de(grande, motivo: 'se cobró mal', ahora: noche)],
        movimientos: [sacar(10000)],
      );
      final papel = [
        for (final l in ModeloTicket.deCierre(sinCambio, cuentas, fiesta: 'Puerto Viejo'))
          if (l is TextoTicket) l.texto else if (l is RenglonTicket) l.izquierda,
      ];
      final i = papel.indexOf('Efectivo esperado');
      expect(i, greaterThanOrEqualTo(0));
      expect(papel[i + 1], startsWith('Da negativo porque se anuló'));
    });
  });

  test('toda pantalla o papel de la barra que dice el efectivo esperado dice por qué da negativo', () {
    final sinLaLinea = <String>[];
    for (final f in Directory('lib/features/barra').listSync(recursive: true).whereType<File>()) {
      final ruta = f.path.replaceAll('\\', '/');
      if (!ruta.endsWith('.dart') || ruta.endsWith('cuentas/cierre_de_barra.dart')) continue;
      // Compara lo que dijo la cajera con lo esperado: no lo muestra (la pantalla que lo
      // muestra, el cierre, dice por qué da negativo).
      if (ruta.endsWith('cuentas/lo_que_dijo_la_cajera.dart')) continue;
      // Sin los comentarios: nombrarlo en uno no es mostrarlo.
      final codigo = [
        for (final l in f.readAsLinesSync())
          if (!l.trimLeft().startsWith('//')) l,
      ].join('\n');
      if (codigo.contains('.efectivoEsperado') && !codigo.contains('.porQueDaNegativo')) sinLaLinea.add(ruta);
    }
    expect(sinLaLinea, isEmpty);
  });

  test(
    'toda pantalla o papel que dice el efectivo esperado pasa los movimientos',
    () {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.replaceAll('\\', '/').endsWith('cuentas/cierre_de_barra.dart')) {
          continue;
        }
        final fuente = f.readAsStringSync().replaceAll('\r\n', '\n');
        for (final m in RegExp(r'CierreDeBarra\.de\(|ResumenDeCajas\.de\(').allMatches(fuente)) {
          final cuerpo = fuente.substring(m.end, (m.end + 400).clamp(0, fuente.length));
          expect(cuerpo, contains('movimientos:'), reason: f.path);
        }
      }
    },
  );
}
