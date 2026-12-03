// Sacar mesas y sillas del contrato y devolver lo pagado de más (6.9.13):
// la cuenta pura, `SacarMesas`. Los nombres son inventados.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/services/cobro_abono_acumulado.dart';
import 'package:arguello_events/features/eventos/services/concepto_pago_display.dart';
import 'package:arguello_events/features/eventos/services/pago_para_sorteo.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas.dart';
import 'package:arguello_events/models/contrato_alumno.dart';

const _base = 450000.0;
const _mesa = 70000.0;
const _silla = 12000.0;

ContratoAlumno _ficha(
  String id, {
  int extras = 0,
  int sillas = 0,
  String? numero,
  int acompanantes = 3,
}) {
  final total = _base + _mesa * extras + _silla * sillas;
  return ContratoAlumno(
    id: id,
    eventoId: 'e',
    nombreAlumno: '${id.toUpperCase()}, ALUMNO',
    cantidadAcompanantes: acompanantes,
    montoTotalPactado: total,
    saldoDeudor: total,
    mesaExtraPrecio: _mesa * extras,
    mesaExtraCantidad: extras,
    mesaExtraCuotas: 2,
    sillasExtraCantidad: sillas,
    sillasExtraPrecioTotal: _silla * sillas,
    numeroMesa: numero,
  );
}

Map<String, dynamic> _pago(
  String id,
  String concepto,
  double monto, {
  required String cuando,
  String? caja,
  double? gross,
  String medio = 'Efectivo',
}) =>
    {
      'id': id,
      'concepto': concepto,
      'monto': monto,
      'monto_gross': gross ?? monto,
      'fecha_pago': cuando,
      'created_at': cuando,
      'sesion_caja_id': caja,
      'medio_pago': medio,
      'anulado': 0,
    };

/// Una familia con su mesa adicional (la 12) pagada en dos cobros, de dos
/// cajas, y dos sillas extra pagadas en otros dos.
ContextoDelContrato _lapacho({
  Set<int> fijadas = const {},
  int compradas = 0,
  Map<String, double> yaDevuelto = const {},
  List<Map<String, dynamic>> masPagos = const [],
}) =>
    ContextoDelContrato(
      ficha: _ficha('lapacho', extras: 1, sillas: 2, numero: '10, 12'),
      pagos: [
        _pago('c4', 'Cuota 4', 80000, cuando: '2026-10-10T15:00:00Z', caja: 'A'),
        _pago('m1', 'Mesa Extra (1/2)', 35000,
            cuando: '2026-10-10T15:00:01Z', caja: 'A'),
        _pago('s1', 'Sillas extra (1/2)', 12000,
            cuando: '2026-10-20T14:00:00Z', caja: 'C'),
        _pago('m2', 'Mesa Extra (2/2)', 35000,
            cuando: '2026-11-10T17:30:00Z', caja: 'B'),
        _pago('s2', 'Sillas extra (2/2)', 12000,
            cuando: '2026-11-15T12:00:00Z', caja: 'D'),
        ...masPagos,
      ],
      fijadas: fijadas,
      entradasCompradasAparte: compradas,
      yaDevuelto: yaDevuelto,
    );

void main() {
  group('las filas de la sección', () {
    test('la principal, la adicional pagada y las sillas', () {
      final filas = SacarMesas.filas(_lapacho())!;
      expect([for (final f in filas) f.rotulo], [
        'Principal · mesa 10',
        r'Adicional 1 · mesa 12 · pagada $ 70.000',
        r'Sillas extra: 2 · pagadas $ 24.000',
      ]);
      expect(filas[0].seSaca, isFalse);
      expect(filas[1].seSaca, isTrue);
      expect(filas[1].devolveria, 70000);
      expect(filas[1].detalle, r'Si se saca, se devuelven $ 70.000.');
      expect(filas[2].seSaca, isTrue);
      expect(filas[2].cantidad, 2);
    });

    test('sin los pagos no hay filas: no se sabe cuánto devolver', () {
      final c = ContextoDelContrato(
        ficha: _ficha('lapacho', extras: 1, numero: '10, 12'),
        pagos: null,
      );
      expect(SacarMesas.filas(c), isNull);
      expect(SacarMesas.sacarAdicional(c, 1).problema,
          contains('No se pudieron leer sus pagos'));
    });

    test('un número que no está en su contrato es un número de más', () {
      final c = ContextoDelContrato(
        ficha: _ficha('guayacan', numero: '30, 31'),
        pagos: const [],
      );
      final filas = SacarMesas.filas(c)!;
      expect([for (final f in filas) f.rotulo],
          ['Principal · mesa 30', 'Número de más · 31']);
      final r = SacarMesas.sacarNumeroDeMas(c, 31);
      expect(r.sePuede, isTrue);
      expect(r.numeroMesaNuevo, '30');
      expect(r.hayQueDevolver, isFalse);
      expect(r.editado, same(c.ficha));
      expect(r.titulo, 'Sacar el número 31');
      // La principal no es un número de más.
      expect(SacarMesas.sacarNumeroDeMas(c, 30).problema,
          'La mesa 30 está en su contrato: no es un número de más.');
    });
  });

  group('sacar una mesa adicional', () {
    test('pagada en dos cobros: se devuelve entera, cada pedazo de su caja, '
        'del más nuevo al más viejo', () {
      final r = SacarMesas.sacarAdicional(_lapacho(), 1);
      expect(r.sePuede, isTrue);
      expect(r.mesaQueSale, 12);
      expect(r.numeroMesaNuevo, '10');
      expect(r.titulo, r'Sacar la mesa 12 y devolver $ 70.000');
      expect([for (final p in r.pedazos) (p.pagoId, p.sesionCajaId, p.monto)], [
        ('m2', 'B', 35000.0),
        ('m1', 'A', 35000.0),
      ]);
      // El renglón en negativo va con la fecha del cobro que devuelve.
      expect(r.pedazos.first.fechaCobro, '2026-11-10T17:30:00Z');
      expect(r.pedazos.first.concepto, 'Devolución Mesa Extra');
      final f = r.editado!;
      expect(f.mesaExtraCantidad, 0);
      expect(f.mesaExtraPrecio, 0);
      expect(f.montoTotalPactado, _base + 2 * _silla);
    });

    test('con otra adicional sin pagar, lo pagado pasa a esa: no se devuelve '
        'nada', () {
      final c = ContextoDelContrato(
        ficha: _ficha('ceibo', extras: 2, numero: '21, 22'),
        pagos: [
          _pago('a', 'Mesa Extra 1 (1/2)', 35000, cuando: '2026-10-01T10:00:00Z'),
          _pago('b', 'Mesa Extra 1 (2/2)', 35000, cuando: '2026-11-01T10:00:00Z'),
        ],
      );
      final filas = SacarMesas.filas(c)!;
      expect(filas[1].rotulo, r'Adicional 1 · mesa 22 · pagada $ 70.000');
      expect(filas[2].rotulo, 'Adicional 2 · sin número · sin pagos');
      final una = SacarMesas.sacarAdicional(c, 1);
      expect(una.sePuede, isTrue);
      expect(una.mesaQueSale, 22);
      expect(una.numeroMesaNuevo, '21');
      expect(una.hayQueDevolver, isFalse);
      expect(una.titulo, 'Sacar la mesa 22');
      expect(una.resumen,
          'Si se saca, lo pagado sigue pagando lo que queda: no se devuelve nada.');
      expect(una.editado!.mesaExtraCantidad, 1);
      final otra = SacarMesas.sacarAdicional(c, 2);
      expect(otra.sePuede, isTrue);
      expect(otra.mesaQueSale, isNull);
      expect(otra.numeroMesaNuevo, isNull);
      expect(otra.titulo, 'Sacar la Adicional 2');
    });

    test('dos adicionales pagas con número: se devuelve lo de la última, y la '
        'cantidad no vuelve a subir sola', () {
      final c = ContextoDelContrato(
        ficha: _ficha('tero', extras: 2, numero: '21, 22, 23'),
        pagos: [
          _pago('a', 'Mesa Extra 1', 70000,
              cuando: '2026-11-02T10:00:00Z', caja: 'X'),
          _pago('b', 'Mesa Extra 2', 70000,
              cuando: '2026-10-01T10:00:00Z', caja: 'Y'),
        ],
      );
      final r = SacarMesas.sacarAdicional(c, 2);
      expect(r.sePuede, isTrue, reason: r.problema);
      expect(r.mesaQueSale, 23);
      // De la mesa 2 aunque el de la 1 sea más nuevo.
      expect([for (final p in r.pedazos) (p.pagoId, p.sesionCajaId)], [('b', 'Y')]);
      expect(r.pedazos.single.concepto, 'Devolución Mesa Extra 2');
      final pagos = [...c.pagos!, ...r.renglonesDePrueba()];
      expect(MesasExtraUtils.maxMesaNumeradaEnPagos(pagos), 1);
      final estado = MesasExtraUtils.reconciliarDesdePagos(
        cantidad: 1,
        precioUnitario: _mesa,
        cuotasPlan: 1,
        pagos: pagos,
      );
      expect(estado.single.pagado, _mesa);
    });

    test('con descuento en el cobro se devuelve lo que entró a la caja', () {
      final c = ContextoDelContrato(
        ficha: _ficha('zorzal', extras: 1, numero: '5, 6'),
        pagos: [
          _pago('a', 'Mesa Extra', 66500,
              gross: 70000, cuando: '2026-10-01T10:00:00Z', caja: 'Z'),
        ],
      );
      final r = SacarMesas.sacarAdicional(c, 1);
      expect(r.devolver, 66500);
      expect(r.devolverGross, 70000);
      expect(r.renglonesDePrueba().single['monto'], -66500);
      expect(r.renglonesDePrueba().single['monto_gross'], -70000);
    });

    test('un cobro ya devuelto no se devuelve dos veces', () {
      final r = SacarMesas.sacarSillas(
        _lapacho(yaDevuelto: const {'s2': 12000}),
        1,
      );
      expect([for (final p in r.pedazos) p.pagoId], ['s1']);
    });

    test('lo que no se saca, y por qué', () {
      expect(SacarMesas.sacarAdicional(_lapacho(fijadas: {12}), 1).problema,
          'Está fijada en el plano: se suelta desde el PLANO.');
      expect(
        SacarMesas.sacarAdicional(_lapacho(compradas: 8), 1).problema,
        'Ya compró 8 entradas de sus lugares adicionales y sin esta mesa le '
        'quedan 2: primero anulá esa venta en VENTAS.',
      );
      final sillasDeMas = ContextoDelContrato(
        ficha: _ficha('nandubay', extras: 1, sillas: 4, numero: '50, 51'),
        pagos: const [],
      );
      expect(SacarMesas.sacarAdicional(sillasDeMas, 1).problema,
          'Tiene 4 sillas extra y con una mesa menos entran 2: primero sacá 2 '
          'con SACAR SILLAS.');
      final muchos = ContextoDelContrato(
        ficha: _ficha('chingolo', extras: 1, numero: '7, 8', acompanantes: 9),
        pagos: const [],
      );
      expect(SacarMesas.sacarAdicional(muchos, 1).problema,
          'Sin esa mesa no entran sus 10 personas.');
      expect(SacarMesas.sacarAdicional(_lapacho(), 2).problema,
          'Ya no tiene esa mesa adicional en su contrato.');
    });
  });

  group('sacar sillas extra', () {
    test('una: se devuelve del cobro más nuevo; dos: un pedazo de cada caja',
        () {
      final una = SacarMesas.sacarSillas(_lapacho(), 1);
      expect(una.titulo, r'Sacar 1 silla extra y devolver $ 12.000');
      expect([for (final p in una.pedazos) (p.pagoId, p.sesionCajaId)],
          [('s2', 'D')]);
      expect(una.pedazos.single.concepto, 'Devolución Sillas extra');
      expect(una.editado!.sillasExtraCantidad, 1);
      expect(una.editado!.sillasExtraPrecioTotal, _silla);
      expect(una.editado!.montoTotalPactado, _base + _mesa + _silla);
      final dos = SacarMesas.sacarSillas(_lapacho(), 2);
      expect([for (final p in dos.pedazos) (p.pagoId, p.sesionCajaId)],
          [('s2', 'D'), ('s1', 'C')]);
      expect(dos.devolver, 24000);
      expect(dos.editado!.sillasExtraCantidad, 0);
      expect(dos.editado!.sillasExtraPrecioTotal, 0);
    });

    test('sin pagos se sacan sin devolver nada', () {
      final c = ContextoDelContrato(
        ficha: _ficha('nandubay', extras: 1, sillas: 4, numero: '50, 51'),
        pagos: const [],
      );
      final r = SacarMesas.sacarSillas(c, 2);
      expect(r.sePuede, isTrue);
      expect(r.hayQueDevolver, isFalse);
      expect(r.titulo, 'Sacar 2 sillas extra');
      expect(r.editado!.sillasExtraCantidad, 2);
    });

    test('con las entradas de esas sillas compradas, no', () {
      expect(
        SacarMesas.sacarSillas(_lapacho(compradas: 10), 1).problema,
        'Ya compró 10 entradas de sus lugares adicionales y sin esa silla le '
        'quedan 9: primero anulá esa venta en VENTAS.',
      );
      expect(SacarMesas.sacarSillas(_lapacho(), 3).problema,
          'Tiene 2 sillas extra: se sacan de 1 a 2.');
    });
  });

  group('la cuenta con la devolución adentro', () {
    test('lo pagado de cada clase baja justo lo devuelto, y la base no cambia',
        () {
      final c = _lapacho();
      final r = SacarMesas.sacarAdicional(c, 1);
      final pagos = [...c.pagos!, ...r.renglonesDePrueba()];
      expect(grossHistoricoClaseCobro(pagos, CobroConceptoClase.mesa), 0);
      expect(grossHistoricoClaseCobro(pagos, CobroConceptoClase.sillas), 24000);
      expect(grossHistoricoClaseCobro(pagos, CobroConceptoClase.base), 80000);
    });

    test('lo mismo que se mostró es lo que se guarda', () {
      final antes = SacarMesas.sacarAdicional(_lapacho(), 1);
      expect(antes.esElMismoQue(SacarMesas.sacarAdicional(_lapacho(), 1)),
          isTrue);
      // La otra PC cobró algo de la mesa entretanto: ya no es lo mismo.
      final despues = SacarMesas.sacarSillas(_lapacho(), 1);
      expect(
        despues.esElMismoQue(SacarMesas.sacarSillas(
            _lapacho(yaDevuelto: const {'s2': 12000}), 1)),
        isFalse,
      );
    });
  });

  group('el − de Editar alumno', () {
    test('la mesa con número o con pagos va por SACAR', () {
      final c = _lapacho();
      expect(SacarMesas.menosDeMesaVaPorSacar(c.ficha, c.pagos, ahora: 1), isTrue);
      final sinNumeroNiPagos = _ficha('ceibo', extras: 2, numero: '21, 22');
      // Baja la Adicional 2: sin número ni pagos, va como siempre.
      expect(
          SacarMesas.menosDeMesaVaPorSacar(sinNumeroNiPagos, const [], ahora: 2),
          isFalse);
      // El segundo − baja la Adicional 1, que tiene la 22: va por SACAR.
      expect(
          SacarMesas.menosDeMesaVaPorSacar(sinNumeroNiPagos, const [], ahora: 1),
          isTrue);
      // Una que se sumó en la misma ficha y no se guardó: como siempre.
      expect(SacarMesas.menosDeMesaVaPorSacar(c.ficha, c.pagos, ahora: 2), isFalse);
    });

    test('la silla con pagos va por SACAR SILLAS, también en el segundo −', () {
      final f = _ficha('x', extras: 1, sillas: 2, numero: '1, 2');
      final unaPaga = [
        _pago('s1', 'Sillas extra (1/2)', 12000, cuando: '2026-10-20T14:00:00Z'),
      ];
      // Con una pagada, la primera que baja no tiene plata...
      expect(SacarMesas.menosDeSillaVaPorSacar(f, unaPaga, ahora: 2), isFalse);
      // ...y la segunda sí.
      expect(SacarMesas.menosDeSillaVaPorSacar(f, unaPaga, ahora: 1), isTrue);
      expect(SacarMesas.menosDeSillaVaPorSacar(f, const [], ahora: 2), isFalse);
      // Sin los pagos todavía, alcanza con lo que dice la ficha.
      expect(
        SacarMesas.menosDeSillaVaPorSacar(
            f.copyWith(sillasExtraPagado: 12000), null, ahora: 2),
        isTrue,
      );
      expect(SacarMesas.menosDeSillaVaPorSacar(f, null, ahora: 2), isFalse);
    });
  });

  group('lo que encontró la revisión del 3-dic', () {
    test('con la familia debiendo, el saldo no se recorta antes de sumar lo '
        'devuelto', () {
      final c = ContextoDelContrato(
        ficha: _ficha('lapacho', extras: 1, numero: '10, 12')
            .copyWith(saldoDeudor: 20000),
        pagos: [
          _pago('m1', 'Mesa Extra', 70000, cuando: '2026-10-01T10:00:00Z', caja: 'A'),
        ],
      );
      final r = SacarMesas.sacarAdicional(c, 1);
      // Debía 20.000; sin la mesa el total baja 70.000 y se le devuelven 70.000.
      expect(r.editado!.saldoDeudor, 20000);
    });

    test('si una devolución anterior no bajó entera de la otra PC, no se saca',
        () {
      final c = _lapacho(masPagos: [
        {
          ..._pago('neg', 'Devolución Sillas extra', -12000,
              cuando: '2026-11-15T12:00:00Z', caja: 'D'),
          'monto_gross': -12000,
        },
      ]);
      final conLaFila = ContextoDelContrato(
        ficha: c.ficha,
        pagos: c.pagos,
        yaDevuelto: const {'s2': 12000},
        renglonesDeDevolucion: const {'neg'},
      );
      final sinLaFila = ContextoDelContrato(
        ficha: c.ficha,
        pagos: c.pagos,
        renglonesDeDevolucion: const {},
      );
      expect(SacarMesas.sacarSillas(conLaFila, 1).sePuede, isTrue);
      expect(SacarMesas.sacarSillas(sinLaFila, 1).problema,
          contains('todavía no bajó entera'));
      expect(SacarMesas.sacarAdicional(sinLaFila, 1).problema,
          contains('todavía no bajó entera'));
    });

    test('en el Estado de cuenta el cobro y su devolución no se juntan como un '
        'mixto', () {
      final c = ContextoDelContrato(
        ficha: _ficha('lapacho', extras: 1, numero: '10, 12'),
        pagos: [
          _pago('m1', 'Mesa Extra - Entrega', 70000,
              cuando: '2026-10-01T10:00:00Z', caja: 'A', medio: 'Transferencia'),
        ],
      );
      final r = SacarMesas.sacarAdicional(c, 1);
      final pagos = [
        ...c.pagos!,
        for (final x in r.renglonesDePrueba())
          {...x, 'medio_pago': 'Efectivo', 'created_at': '2026-12-03T21:40:00Z'},
      ];
      final filas = ConceptoPagoDisplay.enriquecerPagosHistorial(c.ficha, pagos);
      expect(filas, hasLength(2));
      expect(filas.where((f) => f['es_devolucion'] == true), hasLength(1));
    });
  });

  group('la devolución se lee bien', () {
    test('devolver no cuenta como pagar después del sorteo', () {
      final c = _lapacho();
      final r = SacarMesas.sacarAdicional(c, 1);
      final conLaDevolucion = [
        ...c.pagos!,
        for (final x in r.renglonesDePrueba())
          {...x, 'created_at': '2026-12-03T21:40:00Z'},
      ];
      expect(PagoAlumno.desdePagos(conLaDevolucion).ultimo,
          DateTime.parse('2026-11-15T12:00:00Z'));
      expect(PagoAlumno.desdePagos(conLaDevolucion).mesas, 0);
    });

    test('el Estado de cuenta la muestra tal cual, marcada, con cuándo se '
        'devolvió', () {
      final c = _lapacho();
      final r = SacarMesas.sacarAdicional(c, 1);
      final pagos = [
        ...c.pagos!,
        for (final x in r.renglonesDePrueba())
          {...x, 'created_at': '2026-12-03T21:40:00Z'},
      ];
      final filas =
          ConceptoPagoDisplay.enriquecerPagosHistorial(c.ficha, pagos);
      final devoluciones = [
        for (final f in filas)
          if (f['es_devolucion'] == true) f,
      ];
      expect(devoluciones, hasLength(2));
      expect(devoluciones.first['concepto_detallado'], 'Devolución Mesa Extra');
      expect(devoluciones.first['subtexto_concepto'], 'devuelto el 03/12');
      // Los cobros siguen como estaban.
      expect(filas.where((f) => f['es_devolucion'] != true), hasLength(5));
    });
  });
}

