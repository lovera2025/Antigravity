// La explicación de la mora en el Estado de cuenta (9-dic-2026): cómo se calcula y por qué la hubo, con los
// números de cada cuenta. El caso es inventado, pero con las mismas fechas y montos que el reclamo que lo
// originó: inscripción el 30/03, 9 cuotas de $35.000, las cuotas 4 a 7 terminadas de pagar tarde y
// $72.100 de mora cobrada.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/eventos/services/concepto_pago_display.dart';
import 'package:arguello_events/features/eventos/services/explicacion_de_la_mora.dart';
import 'package:arguello_events/features/eventos/services/mora_congelada.dart';
import 'package:arguello_events/features/eventos/services/mora_cuota_calculator.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/leer_pdf.dart';

const _id = 'c0000000-0000-4000-8000-0000000000a1';

ContratoAlumno _ceibo({
  double saldo = 0,
  int pagadas = 9,
  double mesa = 0,
  double sillas = 0,
}) =>
    ContratoAlumno(
      id: _id,
      eventoId: 'e0000000-0000-4000-8000-000000000001',
      nombreAlumno: 'CEIBO, ANA',
      cantidadAcompanantes: 0,
      montoTotalPactado: 315000 + mesa + sillas,
      saldoDeudor: saldo,
      cuotasPagadas: pagadas,
      totalCuotas: 9,
      mesaExtraPrecio: mesa,
      sillasExtraPrecioTotal: sillas,
      createdAt: DateTime.utc(2026, 3, 30, 3),
    );

var _n = 0;
Map<String, dynamic> _pago(String fecha, double monto, String concepto) => {
      'id': 'p${_n++}',
      'contrato_alumno_id': _id,
      'fecha_pago': fecha,
      'created_at': fecha,
      'monto': monto,
      'concepto': concepto,
      'anulado': 0,
      'medio_pago': 'Efectivo',
    };

/// Los pagos del caso, en el orden en que se hicieron (con la hora de Argentina más 3).
List<Map<String, dynamic>> _pagosDelCaso() => [
      _pago('2026-04-21T13:33:26Z', 35000, 'Cuota Base (1/9)'),
      _pago('2026-05-28T21:03:20Z', 35000, 'Cuota Base (2/9)'),
      _pago('2026-06-26T19:15:00Z', 35000, 'Cuota Base (3/9)'),
      _pago('2026-08-31T14:37:47Z', 24150, 'Entrega parcial — Cuota Base (4/9)'),
      _pago('2026-08-31T14:37:48Z', 10850, 'Interés mora cuota 4 (vto Jul 2026)'),
      _pago('2026-09-29T23:26:20Z', 10850, 'Cuota Base (4/9) — Completada'),
      _pago('2026-09-29T23:26:21Z', 24000, 'Entrega parcial — Cuota Base (5/9)'),
      _pago('2026-09-29T23:26:22Z', 10150, 'Interés mora cuota 5 (vto Ago 2026)'),
      _pago('2026-11-28T12:35:33Z', 11000, 'Cuota Base (5/9) — Completada'),
      _pago('2026-11-28T12:35:34Z', 35000, 'Cuota Base (6/9)'),
      _pago('2026-11-28T12:35:35Z', 35000, 'Cuota Base (7/9)'),
      _pago('2026-11-28T12:35:36Z', 18900, 'Entrega parcial — Cuota Base (8/9)'),
      _pago('2026-11-28T12:35:37Z', 51100, 'Interés mora cuotas 5, 6, 7 (vto Ago, Sep, Oct)'),
      _pago('2026-11-30T20:37:50Z', 16100, 'Cuota Base (8/9) — Completada'),
      _pago('2026-11-30T20:37:51Z', 35000, 'Cuota Base (9/9)'),
    ];

final _hoy = DateTime(2026, 12, 9, 13, 5);

ExplicacionDeLaMora _delCaso({
  ContratoAlumno? alumno,
  List<Map<String, dynamic>>? pagos,
  double cobrada = 72100,
  double pendiente = 0,
  DateTime? hoy,
}) =>
    ExplicacionDeLaMora.de(
      alumno: alumno ?? _ceibo(),
      pagos: pagos ?? _pagosDelCaso(),
      moraCobrada: cobrada,
      moraPendiente: pendiente,
      hoyAr: hoy ?? _hoy,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(MoraCongelada.vaciar);

  test('cuándo vencía y cuándo se terminó de pagar cada cuota', () {
    final e = _delCaso();
    final filas = [
      for (final c in e.cuotas)
        '${c.numero} · ${ExplicacionDeLaMora.fechaCorta(c.vence)} · '
            '${c.completa == null ? '-' : ExplicacionDeLaMora.fechaCorta(c.completa!)} · ${c.estado(e.hoy)}',
    ];
    expect(filas, [
      '1 · 30/04/2026 · 21/04/2026 · A tiempo',
      '2 · 31/05/2026 · 28/05/2026 · A tiempo',
      '3 · 30/06/2026 · 26/06/2026 · A tiempo',
      '4 · 31/07/2026 · 29/09/2026 · Con atraso',
      '5 · 31/08/2026 · 28/11/2026 · Con atraso',
      '6 · 30/09/2026 · 28/11/2026 · Con atraso',
      '7 · 31/10/2026 · 28/11/2026 · Con atraso',
      '8 · 30/11/2026 · 30/11/2026 · A tiempo',
      '9 · 31/12/2026 · 30/11/2026 · A tiempo',
    ]);
    expect(e.cuota, 35000);
    expect(e.porDia, 350);
    expect(e.hayQueExplicar, isTrue);
  });

  test('una entrega parcial no completa la cuota: se completa el día en que se termina de pagar', () {
    final e = _delCaso();
    // La cuota 4 tuvo una entrega el 31/08, pero se completó el 29/09.
    expect(ExplicacionDeLaMora.fechaCorta(e.cuotas[3].completa!), '29/09/2026');
  });

  test('el día en que se completa es el de Argentina: pagar a las 22 del día del vencimiento es a tiempo', () {
    // 01:00 del 1/8 en UTC son las 22:00 del 31/7 en Argentina, el día en que vence la cuota 4.
    final pagos = [
      for (final p in _pagosDelCaso().take(3)) p,
      _pago('2026-08-01T01:00:00Z', 35000, 'Cuota Base (4/9)'),
    ];
    final e = _delCaso(alumno: _ceibo(saldo: 175000, pagadas: 4), pagos: pagos, cobrada: 0, pendiente: 1);
    expect(ExplicacionDeLaMora.fechaCorta(e.cuotas[3].completa!), '31/07/2026');
    expect(e.cuotas[3].estado(e.hoy), 'A tiempo');
  });

  test('cómo se calcula, con los números de la cuenta y en palabras simples', () {
    final p = _delCaso().comoSeCalcula;
    expect(p, [
      'Cada cuota del plan vence el último día del mes que le corresponde. En el caso de esta cuenta, la primera '
          'venció el 30 de abril de 2026 y la última vence el 31 de diciembre de 2026.',
      'Una mensualidad se considera cancelada únicamente cuando se abona en su totalidad. Si se entrega solo una '
          'parte, ese importe se descuenta del saldo, pero la cuota continúa vencida y sigue generando interés '
          'hasta que se completa, salvo en el caso que se explica más adelante.',
      'El interés por mora es del uno por ciento (1 %) del valor de la cuota por cada día de atraso. Como en este '
          'plan la cuota es de treinta y cinco mil pesos (\$35.000), corresponden trescientos cincuenta pesos '
          '(\$350) por cada día, contados desde el día siguiente al vencimiento hasta la fecha en que se completa '
          'el pago.',
      'Cuando se abona la totalidad de la mora acumulada hasta ese momento, el resto de ese mes ya no genera '
          'interés. Si en ese mismo pago se completa una mensualidad, el interés de las que siguen pendientes '
          'vuelve a correr desde el primer día del mes siguiente. Si no se completa ninguna, las que ya estaban '
          'vencidas dejan de generar interés.',
      'La mora se cobra por separado, por lo que no forma parte del total abonado del plan.',
    ]);
    // Sin repetir "cuota" en cada frase (pedido del usuario, 10-dic): una vez por párrafo, como mucho.
    for (final parrafo in p) {
      expect(RegExp(r'\bcuotas?\b').allMatches(parrafo).length, lessThanOrEqualTo(2), reason: parrafo);
    }
  });

  test('si solo le tocó dejar de sumar, la frase dice de qué se habla', () {
    final e = _delCaso(
      pagos: [
        _pago('2026-04-21T13:33:26Z', 35000, 'Cuota Base (1/9)'),
        _pago('2026-05-28T21:03:20Z', 35000, 'Cuota Base (2/9)'),
        _pago('2026-06-26T19:15:00Z', 35000, 'Cuota Base (3/9)'),
        _pago('2026-08-31T14:37:47Z', 24150, 'Entrega parcial — Cuota Base (4/9)'),
        _pago('2026-08-31T14:37:48Z', 10850, 'Interés mora cuota 4 (vto Jul 2026)'),
      ],
      cobrada: 10850,
      hoy: DateTime(2026, 9, 10),
    );
    expect(e.leTocoVolverAContar, isFalse);
    expect(e.comoSeCalcula.join(' '),
        contains('Si en ese pago no se completa ninguna cuota, las que ya estaban vencidas dejan de generar '
            'interés.'));
  });

  // Revisión del 10-dic: el 31/08 se pagó toda la mora de la cuota 4 con una entrega parcial, sin completarla.
  // Para la cuenta ([MoraCuotaCalculator], la eximición "permanente") la cuota 4 dejó de sumar: en septiembre
  // no generó mora, y los $10.150 del 29/09 son los 29 días de la cuota 5. Con "vuelve a contar" quien lo leía
  // sumaba 235 días ($82.250) y no le cerraba con los $72.100 cobrados.
  test('las reglas del papel dan exactamente la mora cobrada, día por día', () {
    final e = _delCaso();
    expect(e.leTocoDejarDeContar, isTrue, reason: 'el 31/08 se pagó la mora sin completar ninguna cuota');
    expect(e.leTocoVolverAContar, isTrue, reason: 'el 29/09 se completó la cuota 4 y se pagó la mora');
    // Las reglas, aplicadas a mano: la 4, agosto (31); la 5, septiembre hasta el 29 (29), y desde el 1/10 hasta
    // el 28/11 (59); la 6, del 1/10 al 28/11 (59); la 7, noviembre hasta el 28 (28).
    const dias = 31 + 29 + 59 + 59 + 28;
    expect(dias * e.porDia, 72100);
  });

  test('a quien pagó la mora completando una cuota no se le habla de dejar de sumar', () {
    final e = _delCaso(
      pagos: [
        _pago('2026-04-21T13:33:26Z', 35000, 'Cuota Base (1/9)'),
        _pago('2026-05-28T21:03:20Z', 35000, 'Cuota Base (2/9)'),
        _pago('2026-06-26T19:15:00Z', 35000, 'Cuota Base (3/9)'),
        _pago('2026-08-31T14:37:47Z', 35000, 'Cuota Base (4/9)'),
        _pago('2026-08-31T14:37:48Z', 10850, 'Interés mora cuota 4 (vto Jul 2026)'),
      ],
      cobrada: 10850,
    );
    expect(e.leTocoDejarDeContar, isFalse);
    expect(e.comoSeCalcula.join(' '), isNot(contains('dejan de generar')));
    expect(e.comoSeCalcula.join(' '), isNot(contains('salvo en el caso')));
  });

  test('una mora cobrada con dos medios se explica una vez, con lo que suman', () {
    final e = _delCaso();
    Map<String, dynamic> conMedio(Map<String, dynamic> p, String medio) => {...p, 'medio_pago': medio};
    final pagos = [
      _pago('2026-08-31T14:37:47Z', 35000, 'Cuota Base (4/9)'),
      conMedio(_pago('2026-08-31T14:37:48Z', 7000, 'Interés mora cuota 4 (vto Jul 2026)'), 'Efectivo'),
      conMedio(_pago('2026-08-31T14:37:48Z', 3850, 'Interés mora cuota 4 (vto Jul 2026)'), 'Transferencia'),
    ];
    expect(e.lineasDeLasMoras(pagos), [
      null,
      null,
      'Entre los dos pagos, corresponde a 31 días de atraso, a \$350 por día.',
    ]);
  });

  test('una mora cobrada en parte no dice días, aunque el monto dé justo', () {
    final e = _delCaso();
    expect(e.lineaDeUnaMora(7000, concepto: 'Interés mora cuota 4 (vto Jul 2026) (parcial)'), isNull);
    expect(
      e.lineasDeLasMoras([_pago('2026-08-31T14:37:48Z', 7000, 'Interés mora cuota 4 (vto Jul 2026) (parcial)')]),
      [null],
    );
    // El rótulo que se muestra puede no decir "(parcial)": manda el concepto guardado.
    expect(
      e.lineasDeLasMoras([
        {
          ..._pago('2026-08-31T14:37:48Z', 7000, 'Interés mora cuota 4 (vto Jul 2026) (parcial)'),
          'concepto_detallado': 'Interés mora cuota 4 (vto Jul 2026)',
        },
      ]),
      [null],
    );
  });

  test('las dos mitades de un cobro mixto se marcan: no se les saca la línea del medio', () {
    final pagos = [
      _pago('2026-08-31T14:37:47Z', 35000, 'Cuota Base (4/9)'),
      {..._pago('2026-08-31T14:37:48Z', 7000, 'Interés mora cuota 4 (vto Jul 2026)'), 'medio_pago': 'Efectivo'},
      {..._pago('2026-08-31T14:37:48Z', 3850, 'Interés mora cuota 4 (vto Jul 2026)'), 'medio_pago': 'Transferencia'},
    ];
    expect(PdfService.renglonesQueSeRepiten(pagos), {1, 2});
  });

  test('el Estado de cuenta achica la letra con su piso: nunca menos de 7 puntos', () {
    // `aj.fs` tiene el piso; `X * aj.texto` no. Al pasar a dos hojas la letra llegaba a 5,7 puntos.
    final codigo = File('lib/features/common/services/pdf_service.dart').readAsStringSync();
    final desde = codigo.indexOf('static Future<Uint8List> construirEstadoCuentaAlumnoPdf(');
    final hasta = codigo.indexOf('static Future<Uint8List> construirPlanillaSorteoPdf(');
    expect(desde, greaterThan(0));
    expect(hasta, greaterThan(desde));
    expect(codigo.substring(desde, hasta), isNot(contains('aj.texto')));
  });

  test('por qué hubo mora: cuota por cuota, con sus entregas', () {
    final e = _delCaso();
    expect(e.porQue, [
      'Las cuotas 1, 2, 3, 8 y 9 se abonaron en término.',
      'La cuarta vencía el 31 de julio. El 31 de agosto se entregó una parte y se completó el 29 de septiembre.',
      'La quinta vencía el 31 de agosto. El 29 de septiembre se entregó una parte y se completó el 28 de '
          'noviembre.',
      'La sexta y la séptima vencían el 30 de septiembre y el 31 de octubre, y se abonaron el 28 de noviembre.',
      'Por esos días de atraso se cobraron setenta y dos mil cien pesos (\$72.100) en concepto de mora.',
    ]);
    // La cuota 8 recibió una parte el 28/11, pero se completó a tiempo: no se cuenta como historia.
    expect(e.cuotas[7].entregas, hasLength(1));
    expect(e.leTocoLaEntregaParcial, isTrue);
    expect(e.leTocoElMesSaldado, isTrue);
  });

  test('a quien pagó tarde pero entero, solo le tocan las reglas de siempre', () {
    // Pagó las cuotas 4 y 5 enteras y tarde, el mismo día, junto con la mora: nunca quedó una cuota abierta.
    final pagos = [
      ..._pagosDelCaso().take(3),
      _pago('2026-09-10T15:00:00Z', 35000, 'Cuota Base (4/9)'),
      _pago('2026-09-10T15:00:01Z', 35000, 'Cuota Base (5/9)'),
      _pago('2026-09-10T15:00:02Z', 17150, 'Interés mora cuotas 4, 5 (vto Jul, Ago)'),
    ];
    final e = _delCaso(
      alumno: _ceibo(saldo: 140000, pagadas: 5),
      pagos: pagos,
      cobrada: 17150,
      hoy: DateTime(2026, 9, 20),
    );
    expect(e.leTocoLaEntregaParcial, isFalse);
    expect(e.leTocoElMesSaldado, isFalse);
    final reglas = e.comoSeCalcula.join(' ');
    expect(reglas, isNot(contains('Si se entrega solo una parte')));
    expect(reglas, isNot(contains('el resto de ese mes ya no genera')));
    expect(reglas, contains('trescientos cincuenta pesos (\$350) por cada día'));
    expect(e.porQue, [
      'Las cuotas 1, 2 y 3 se abonaron en término.',
      'La cuarta y la quinta vencían el 31 de julio y el 31 de agosto, y se abonaron el 10 de septiembre.',
      'Las 6, 7, 8 y 9 todavía no vencieron.',
      'Por esos días de atraso se cobraron diecisiete mil ciento cincuenta pesos (\$17.150) en concepto de mora.',
    ]);
  });

  test('lo pagado en dos veces el mismo día no es una entrega parcial', () {
    final pagos = [
      ..._pagosDelCaso().take(3),
      _pago('2026-08-15T15:00:00Z', 20000, 'Entrega parcial — Cuota Base (4/9)'),
      _pago('2026-08-15T15:00:01Z', 15000, 'Cuota Base (4/9) — Completada'),
    ];
    final e = _delCaso(
      alumno: _ceibo(saldo: 175000, pagadas: 4),
      pagos: pagos,
      cobrada: 0,
      pendiente: 5250,
      hoy: DateTime(2026, 8, 20),
    );
    expect(e.cuotas[3].entregas, isEmpty);
    expect(e.leTocoLaEntregaParcial, isFalse);
    expect(e.porQue[1], 'La cuarta vencía el 31 de julio y se abonó el 15 de agosto.');
  });

  test('una cuota pagada entera pero tarde, sola, y otra con dos entregas', () {
    final pagos = [
      ..._pagosDelCaso().take(3),
      _pago('2026-08-15T15:00:00Z', 35000, 'Cuota Base (4/9)'),
      _pago('2026-09-05T15:00:00Z', 10000, 'Entrega parcial — Cuota Base (5/9)'),
      _pago('2026-09-20T15:00:00Z', 10000, 'Entrega parcial — Cuota Base (5/9)'),
      _pago('2026-10-02T15:00:00Z', 15000, 'Cuota Base (5/9) — Completada'),
    ];
    final e = _delCaso(
      alumno: _ceibo(saldo: 140000, pagadas: 5),
      pagos: pagos,
      cobrada: 0,
      pendiente: 5250,
      hoy: DateTime(2026, 10, 3),
    );
    expect(e.porQue.sublist(1, 3), [
      'La cuarta vencía el 31 de julio y se abonó el 15 de agosto.',
      'La quinta vencía el 31 de agosto. El 5 de septiembre y el 20 de septiembre se entregaron partes y se '
          'completó el 2 de octubre.',
    ]);
    expect(e.porQue.last,
        'Por esos días de atraso quedan pendientes cinco mil doscientos cincuenta pesos (\$5.250) en concepto de mora.');
    expect(e.leTocoLaEntregaParcial, isTrue);
    expect(e.leTocoElMesSaldado, isFalse, reason: 'nunca pagó mora');
  });

  test('si la cuenta cruza de año, las fechas llevan el año', () {
    final alumno = ContratoAlumno(
      id: _id,
      eventoId: 'e0000000-0000-4000-8000-000000000001',
      nombreAlumno: 'CEIBO, ANA',
      cantidadAcompanantes: 0,
      montoTotalPactado: 90000,
      saldoDeudor: 30000,
      cuotasPagadas: 2,
      totalCuotas: 3,
      createdAt: DateTime.utc(2026, 9, 15, 3),
    );
    // Vencen el 31/10, el 30/11 y el 31/12; la 2 se pagó tarde, en enero.
    final e = ExplicacionDeLaMora.de(
      alumno: alumno,
      pagos: [
        _pago('2026-10-20T15:00:00Z', 30000, 'Cuota Base (1/3)'),
        _pago('2027-01-05T15:00:00Z', 30000, 'Cuota Base (2/3)'),
      ],
      moraCobrada: 0,
      moraPendiente: 100,
      hoyAr: DateTime(2027, 1, 10),
    );
    expect(e.porQue, contains('La segunda vencía el 30 de noviembre de 2026 y se abonó el 5 de enero de 2027.'));
    expect(e.porQue, contains('La tercera vencía el 31 de diciembre de 2026 y todavía no se abonó.'));
  });

  test('con cuotas vencidas sin completar y mora por pagar', () {
    // Al 20/10 la cuota 4 ya estaba completa, la 5 y la 6 vencidas y de la 7 en adelante por vencer.
    final hasta = [
      for (final p in _pagosDelCaso())
        if ((p['fecha_pago'] as String).compareTo('2026-10-01') < 0) p,
    ];
    final e = _delCaso(
      alumno: _ceibo(saldo: 315000 - 140000 - 24000, pagadas: 4),
      pagos: hasta,
      cobrada: 21000,
      pendiente: 14350,
      hoy: DateTime(2026, 10, 20),
    );
    expect(e.porQue, [
      'Las cuotas 1, 2 y 3 se abonaron en término.',
      'La cuarta vencía el 31 de julio. El 31 de agosto se entregó una parte y se completó el 29 de septiembre.',
      'La quinta vencía el 31 de agosto. El 29 de septiembre se entregó una parte, y todavía no está completa.',
      'La sexta vencía el 30 de septiembre y todavía no se abonó.',
      'La séptima, la octava y la novena todavía no vencieron.',
      'Por esos días de atraso se cobraron veintiún mil pesos (\$21.000) en concepto de mora, y quedan pendientes '
          'catorce mil trescientos cincuenta pesos (\$14.350).',
    ]);
    expect(e.cuotas[4].estado(e.hoy), 'Vencida');
    expect(e.cuotas[6].estado(e.hoy), 'Pendiente');
    expect(e.comoSeCalcula.first, contains('la última vence el 31 de diciembre de 2026'));
  });

  test('la línea de cada mora: los días de atraso, solo si el monto da justo', () {
    final e = _delCaso();
    expect(e.lineaDeUnaMora(10850, concepto: 'Interés mora cuota 4 (vto Jul 2026)'),
        'Corresponde a 31 días de atraso, a \$350 por día.');
    expect(e.lineaDeUnaMora(10150), 'Corresponde a 29 días de atraso, a \$350 por día.');
    expect(e.lineaDeUnaMora(51100, concepto: 'Interés mora cuotas 5, 6, 7 (vto Ago, Sep, Oct)'),
        'Corresponde a 146 días de atraso sumando las tres cuotas, a \$350 por día.');
    expect(e.lineaDeUnaMora(350), 'Corresponde a 1 día de atraso, a \$350 por día.');
    // Un pago parcial de la mora no da justo: no se explica con días.
    expect(e.lineaDeUnaMora(5000), isNull);
    expect(e.lineaDeUnaMora(0), isNull);
  });

  test('el 1 % por día es el mismo que usa la cuenta de la mora', () {
    // Con la cuota 4 sin completar, al 31/08 la calculadora da 31 días de mora: tiene que ser 31 × lo de un día.
    final alumno = _ceibo(saldo: 315000 - 105000, pagadas: 3);
    final desglose = MoraCuotaCalculator.calcularDesglose(alumno, DateTime(2026, 8, 31));
    final e = _delCaso(alumno: alumno);
    expect(desglose.first.diasMora, 31);
    expect(desglose.first.interesBruto, closeTo(31 * e.porDia, 0.001));
    expect(e.diasDeUnaMora(desglose.first.interesBruto), 31);
  });

  test('después de la primera frase, las cuotas se nombran con el ordinal', () {
    expect(ExplicacionDeLaMora.ordinal(1), 'la primera');
    expect(ExplicacionDeLaMora.ordinal(4), 'la cuarta');
    expect(ExplicacionDeLaMora.ordinal(10), 'la décima');
    expect(ExplicacionDeLaMora.ordinal(11), 'la 11', reason: 'de la 11 en adelante, el número');
    expect(ExplicacionDeLaMora.laQueSigue([5]), 'La quinta');
    expect(ExplicacionDeLaMora.laQueSigue([6, 7]), 'La sexta y la séptima');
    expect(ExplicacionDeLaMora.laQueSigue([7, 8, 9]), 'La séptima, la octava y la novena');
    expect(ExplicacionDeLaMora.laQueSigue([6, 7, 8, 9]), 'Las 6, 7, 8 y 9', reason: 'cuatro o más, con números');
    expect(ExplicacionDeLaMora.laQueSigue([10, 11]), 'La décima y la 11');
  });

  test('los montos van con todas las letras y en números, como en un contrato', () {
    expect(ExplicacionDeLaMora.conLetras(35000), 'treinta y cinco mil pesos (\$35.000)');
    expect(ExplicacionDeLaMora.conLetras(350), 'trescientos cincuenta pesos (\$350)');
    expect(ExplicacionDeLaMora.conLetras(72100), 'setenta y dos mil cien pesos (\$72.100)');
    expect(ExplicacionDeLaMora.conLetras(333.33), 'trescientos treinta y tres pesos con 33/100 (\$333,33)');
  });

  test('las mesas y sillas extra y la mora congelada se aclaran solo si corresponden', () {
    expect(_delCaso().comoSeCalcula.join(), isNot(contains('mesas y sillas')));
    expect(_delCaso().comoSeCalcula.join(), isNot(contains('congelada')));

    final conExtras = _delCaso(alumno: _ceibo(mesa: 90000));
    expect(conExtras.cuota, 35000, reason: 'la mora corre sobre la cuota del plan, sin la mesa');
    expect(conExtras.comoSeCalcula[2], endsWith('Las mesas y sillas adicionales no generan interés.'));

    MoraCongelada.poner(
      _id,
      MoraCongelada([PausaMora(cuota: null, desde: DateTime(2026, 9, 1), hasta: DateTime(2026, 9, 10))]),
    );
    expect(_delCaso().comoSeCalcula[2], endsWith('Los días en que la mora estuvo congelada no se computan.'));
  });

  test('sin mora no hay nada que explicar', () {
    expect(_delCaso(cobrada: 0, pendiente: 0).hayQueExplicar, isFalse);
    expect(ExplicacionDeLaMora.cuotasNombradas('Interés mora cuotas 5, 6, 7 (vto Ago, Sep, Oct)'), 3);
    expect(ExplicacionDeLaMora.cuotasNombradas('Interés mora cuota 4 (vto Jul 2026)'), 1);
    expect(ExplicacionDeLaMora.pesos(72100), '\$72.100');
    expect(ExplicacionDeLaMora.pesos(333.33), '\$333,33');
  });

  group('el papel', () {
    final evento = Evento(
      id: 'e0000000-0000-4000-8000-000000000001',
      clienteId: 'c',
      tipo: 'Recepción',
      fechaEvento: DateTime(2026, 12, 12, 21),
      estado: EstadoEvento.confirmado,
      modalidad: 'masivo',
      encabezadoEvento: 'ESCUELA TÉCNICA',
    );

    Future<Uint8List> armarBytes({
      double cobrada = 72100,
      List<Map<String, dynamic>>? pagos,
      ContratoAlumno? alumno,
    }) async {
      final a = alumno ?? _ceibo();
      final enriquecidos = ConceptoPagoDisplay.enriquecerPagosHistorial(a, pagos ?? _pagosDelCaso());
      var plan = 0.0;
      for (final p in enriquecidos) {
        if (!ConceptoPagoDisplay.esMora(p)) plan += (p['monto'] as num).toDouble();
      }
      return PdfService.construirEstadoCuentaAlumnoPdf(
        alumno: a,
        evento: evento,
        pagos: cobrada > 0 ? enriquecidos : [for (final p in enriquecidos) if (!ConceptoPagoDisplay.esMora(p)) p],
        totalPlanAbonado: plan,
        totalMoraCobrada: cobrada,
        moraPendiente: 0,
        ahoraUtc: DateTime.utc(2026, 12, 9, 16, 5),
        conLetrasDeLaApp: false,
      );
    }

    Future<List<PalabraDelPdf>> armar({double cobrada = 72100}) async =>
        palabrasDelPdf(await armarBytes(cobrada: cobrada));

    void nadaAfuera(List<PalabraDelPdf> palabras) {
      for (final p in palabras) {
        expect(p.x, greaterThanOrEqualTo(0), reason: p.texto);
        expect(p.x + p.ancho, lessThanOrEqualTo(595.3), reason: p.texto);
      }
    }

    test('dice cómo se calcula y por qué, en una sola hoja, y nada se sale', () async {
      final bytes = await armarBytes();
      expect(paginasDelPdf(bytes), 1, reason: 'si entra en una hoja, va en una');
      final palabras = palabrasDelPdf(bytes);
      final texto = [for (final p in palabras) p.texto];
      for (final w in [
        'CALCULA',
        'MORA?',
        '¿POR',
        '¿CÓMO',
        'QUÉ',
        'HUBO',
        'pago.',
        'atraso.',
        'vencía',
        'entregó',
        'abonaron',
        'Corresponde',
        '146',
        'Vencía',
        'terminó',
        'Con',
        'atraso',
        'tiempo',
        r'($72.100)',
        'Documento',
      ]) {
        expect(texto, contains(w), reason: w);
      }
      nadaAfuera(palabras);
    });

    test('sin mora y con pocos pagos sale como siempre: una hoja, sin compactar', () async {
      final bytes = await armarBytes(cobrada: 0);
      expect(paginasDelPdf(bytes), 1);
      final palabras = palabrasDelPdf(bytes);
      final texto = [for (final p in palabras) p.texto];
      expect(texto, isNot(contains('CALCULA')));
      expect(texto, isNot(contains('Corresponde')));
      // La letra del total y la línea chica de cada pago, como siempre.
      expect(palabras.firstWhere((p) => p.texto == 'ABONADO').cuerpo, 10);
      expect(texto, contains('Efectivo'));
    });

    test('con muchísimos pagos y mora: dos hojas como mucho, con toda la explicación', () async {
      // 45 pagos chicos de $7.000 (cada cuota en cinco partes) y su mora: sin compactar, pasaría de dos hojas.
      final pagos = <Map<String, dynamic>>[];
      var dia = DateTime.utc(2026, 4, 2, 15);
      for (var i = 0; i < 45; i++) {
        pagos.add(_pago(dia.toIso8601String(), 7000, 'Entrega parcial — Cuota Base'));
        dia = dia.add(const Duration(days: 5));
      }
      for (var i = 0; i < 4; i++) {
        pagos.add(_pago(dia.toIso8601String(), 3500, 'Interés mora cuota ${i + 4} (vto)'));
        dia = dia.add(const Duration(days: 1));
      }
      // Una mora cobrada con dos medios (las dos mitades de un cobro mixto) y una devolución (revisión del
      // 10-dic): al compactar, a esos renglones no se les saca la línea chica.
      final mixto = dia.toIso8601String();
      pagos.add({..._pago(mixto, 3500, 'Interés mora cuota 8 (vto)'), 'medio_pago': 'Transferencia'});
      pagos.add(_pago(mixto, 3500, 'Interés mora cuota 8 (vto)')); // la mitad en efectivo
      pagos.add({
        ..._pago('2026-05-02T15:00:00Z', -7000, 'Devolución Mesa Extra 1'),
        'created_at': '2026-12-05T15:00:00Z',
        'medio_pago': 'Transferencia',
      });
      final bytes = await armarBytes(cobrada: 21000, pagos: pagos);
      expect(paginasDelPdf(bytes), lessThanOrEqualTo(2));
      final palabras = palabrasDelPdf(bytes);
      final texto = [for (final p in palabras) p.texto];
      for (final w in ['¿CÓMO', '¿POR', 'Vencía', 'Corresponde', 'Documento', 'Transferencia', 'devuelto', 'Entre']) {
        expect(texto, contains(w), reason: w);
      }
      // Compactado: la línea chica de los pagos comunes ya no está, la de la mitad en efectivo sí.
      expect(texto.where((w) => w == 'Efectivo'), hasLength(1));
      // Ninguna letra por debajo del piso legible.
      for (final p in palabras) {
        expect(p.cuerpo, greaterThanOrEqualTo(6.99), reason: p.texto);
      }
      nadaAfuera(palabras);
    });
  });
}
