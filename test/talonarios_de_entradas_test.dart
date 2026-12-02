// Los dos talonarios de lo que se vende (30-nov-2026, regla del usuario):
// - las ANTICIPADAS: todo lo sin descuento (alguien de afuera, para rendir y lo
//   que una familia agregó después del sorteo: el renglón `suelta`);
// - la ENTRADA BONIFICADA: lo que una familia compra con descuento (el renglón
//   `lugar`). "Los de afuera no tienen descuento".
// Un número de un talonario no frena el otro. El caso del 30-nov: VENDER no
// dejaba anotar el 1 de una mesa adicional porque "ya se vendió a alguien de
// afuera".
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/cobro_barra.dart';
import 'package:arguello_events/features/entradas/cuentas/lugares_de_la_familia.dart';
import 'package:arguello_events/features/entradas/cuentas/numeros_de_entradas.dart';
import 'package:arguello_events/features/entradas/cuentas/para_rendir.dart';
import 'package:arguello_events/features/entradas/cuentas/pedido_de_entradas.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/datos/movimiento_para_rendir.dart';

import 'package:arguello_events/features/entradas/pdf/comprobante_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/historial_entradas_pdf.dart';
import 'package:arguello_events/models/entradas_retiro.dart';

const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _familia = 'a0000000-0000-4000-8000-000000000001';
final _ahora = DateTime.utc(2026, 11, 30, 15);

ConfigEntradas _config() => ConfigEntradas.vacia(_fiesta, ahora: _ahora).conPrecios(
      valorEntrada: 10000,
      precioAnticipada: null,
      anticipadaHasta: null,
      descuentoLugaresPct: 50,
      recargoPct: 0,
      descuentoAMano: false,
    );

final _caja = CajaEntradas.abrir(eventoId: _fiesta, operadorNombre: 'F1', ahora: _ahora);

/// 8 con descuento (de la mesa adicional) y 2 sin descuento, todo pago.
const _lugares = LugaresDeLaFamilia(
  leCorresponden: 8,
  pagas: 8,
  compradas: 0,
  sinDescuento: 2,
  pagasSinDescuento: 2,
);

/// Una venta a alguien de afuera con [numeros].
VentaEntradas _deAfuera(String comprador, String numeros, {int cantidad = 1, String caja = 'caja', int numero = 1}) =>
    VentaEntradas.nueva(
      cajaEntradasId: caja,
      eventoId: _fiesta,
      numero: numero,
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: cantidad)
            .conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 10000.0 * cantidad,
      numeros: numeros,
      ahora: _ahora,
    );

/// Una venta a la familia: [bon] entradas bonificadas con [numBon] y [ant] sin
/// descuento con [numAnt]. Sin números por renglón con [viejo] (como las de antes
/// del 30-nov).
VentaEntradas _deLaFamilia(
  String comprador, {
  int bon = 0,
  String? numBon,
  int ant = 0,
  String? numAnt,
  bool viejo = false,
  String caja = 'caja',
  int numero = 1,
}) {
  final renglones = [
    if (bon > 0)
      RenglonEntradas.lugar(
        nombre: 'Entrada de lugar adicional (50 %)',
        precioLista: 10000,
        descuentoPct: 50,
        cantidad: bon,
      ).conNumeros(viejo ? null : numBon),
    if (ant > 0)
      RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: ant)
          .conNumeros(viejo ? null : numAnt),
  ];
  final juntos = [numBon, numAnt].whereType<String>().join(',');
  return VentaEntradas.nueva(
    cajaEntradasId: caja,
    eventoId: _fiesta,
    numero: numero,
    contratoAlumnoId: _familia,
    compradorNombre: comprador,
    renglones: renglones,
    medio: MedioBarra.efectivo,
    efectivo: 5000.0 * bon + 10000.0 * ant,
    numeros: juntos.isEmpty ? null : juntos,
    ahora: _ahora,
  );
}

PedidoDeEntradas _pedidoDeLaFamilia(List<VentaEntradas> ventas, {int bon = 8, int ant = 0}) =>
    PedidoDeEntradas.nuevo(
      config: _config(),
      hoyAr: _ahora,
      ocupados: NumerosDeEntradas.ocupadosAlVender(ventas, const [], const []),
      ocupadosBonificada: NumerosDeEntradas.ocupadosDeLaBonificada(ventas, const []),
    )
        .paraLaFamilia(_familia, _lugares)
        .conDeLugar(bon)
        .conSueltas(ant)
        .conComprador('PEREZ, ANA');

void main() {
  group('el caso del 30-nov: un talonario no frena el otro', () {
    test('el 1 vendido afuera no frena el 1 de la entrada bonificada', () {
      final afuera = _deAfuera('SOSA, LUIS', '1-1');
      final p = _pedidoDeLaFamilia([afuera], bon: 1)
          .conTramosBonificada(const [TramoTalonario(1, 1)]);
      expect(p.falta, isNull);
      expect(p.puedeConfirmar, isTrue);
    });

    test('el 1 de una bonificada no frena el 1 de alguien de afuera', () {
      final fam = _deLaFamilia('PEREZ, ANA', bon: 1, numBon: '1-1');
      final p = PedidoDeEntradas.nuevo(
        config: _config(),
        hoyAr: _ahora,
        ocupados: NumerosDeEntradas.ocupadosAlVender([fam], const [], const []),
        ocupadosBonificada: NumerosDeEntradas.ocupadosDeLaBonificada([fam], const []),
      ).paraAlguienDeAfuera().conSueltas(1).conComprador('SOSA, LUIS').conTramos(
          const [TramoTalonario(1, 1)]);
      expect(p.falta, isNull);
    });

    // Desde el 1-dic-2026 un número que figura en otra venta **avisa y no
    // frena** (el papel en la mano manda): no está en `falta`, está en
    // `repetidos`, y la venta se guarda solo si se aceptó venderlo igual.
    test('dentro de la bonificada, el repetido avisa y no frena', () {
      final otra = _deLaFamilia('GOMEZ, EVA', bon: 2, numBon: '1-2');
      final p = _pedidoDeLaFamilia([otra], bon: 1)
          .conTramosBonificada(const [TramoTalonario(2, 2)]);
      expect(p.falta, isNull);
      expect(p.repetidos.single.aQuien, 'GOMEZ, EVA');
      expect(p.repetidos.single.talonario, TalonarioDeEntradas.bonificada);
      expect(p.repetidosSinAceptar, isTrue);
      expect(p.conRepetidosAceptados().repetidosSinAceptar, isFalse);
    });

    test('dentro de las anticipadas también avisa, también lo sin descuento de una familia',
        () {
      final afuera = _deAfuera('SOSA, LUIS', '5-5');
      final p = _pedidoDeLaFamilia([afuera], bon: 0, ant: 1)
          .conTramos(const [TramoTalonario(5, 5)]);
      expect(p.falta, isNull);
      expect(p.repetidos.single.texto, 'El 5 figura dado a SOSA, LUIS (5).');
      expect(p.repetidos.single.talonario, TalonarioDeEntradas.anticipadas);
    });

    test('lo aceptado vale para esos números: si cambia uno, hay que aceptar de nuevo', () {
      final p = _pedidoDeLaFamilia(
        [_deAfuera('SOSA, LUIS', '5-5'), _deAfuera('RUIZ, EVA', '6-6')],
        bon: 0,
        ant: 1,
      ).conTramos(const [TramoTalonario(5, 5)]).conRepetidosAceptados();
      expect(p.repetidosSinAceptar, isFalse);
      // Cambia al 6, que también figura: es otro repetido.
      expect(p.conTramos(const [TramoTalonario(6, 6)]).repetidosSinAceptar, isTrue);
      // Cambia a uno libre: ya no hay nada que aceptar.
      final libre = p.conTramos(const [TramoTalonario(7, 7)]);
      expect(libre.repetidos, isEmpty);
      expect(libre.repetidosSinAceptar, isFalse);
    });

    test('con los números mal escritos no se mira si están repetidos', () {
      final afuera = _deAfuera('SOSA, LUIS', '5-5');
      final p = _pedidoDeLaFamilia([afuera], bon: 0, ant: 1)
          .conTramos(const [TramoTalonario(5, 6)]);
      expect(p.falta, isNotNull, reason: 'son 2 números y lleva 1');
      expect(p.repetidos, isEmpty);
    });
  });

  group('la entrada bonificada es un solo talonario para todas las fiestas', () {
    VentaEntradas deOtraFiesta(String comprador, String numeros, {String? hora}) =>
        VentaEntradas.nueva(
          cajaEntradasId: 'caja-otra',
          eventoId: 'otra-fiesta',
          numero: 1,
          contratoAlumnoId: 'familia-de-otra',
          compradorNombre: comprador,
          renglones: [
            RenglonEntradas.lugar(
              nombre: 'Entrada de lugar adicional (50 %)',
              precioLista: 10000,
              descuentoPct: 50,
              cantidad: TramoTalonario.deTexto(numeros)
                  .fold<int>(0, (s, t) => s + t.cantidad),
            ).conNumeros(numeros),
          ],
          medio: MedioBarra.efectivo,
          efectivo: 5000.0 *
              TramoTalonario.deTexto(numeros).fold<int>(0, (s, t) => s + t.cantidad),
          numeros: numeros,
          ahora: hora == null ? _ahora : DateTime.parse(hora),
        );

    String? fiesta(String id) => id == 'otra-fiesta' ? 'ROTONDA' : null;

    test('una bonificada vendida en otra fiesta avisa, con el nombre de la fiesta', () {
      final otra = deOtraFiesta('RUIZ, EVA', '227-236');
      final p = PedidoDeEntradas.nuevo(
        config: _config(),
        hoyAr: _ahora,
        ocupadosBonificada: NumerosDeEntradas.ocupadosDeLaBonificada(
          [otra],
          const [],
          fiesta: fiesta,
        ),
      )
          .paraLaFamilia(_familia, _lugares)
          .conDeLugar(8)
          .conSueltas(0)
          .conComprador('PEREZ, ANA')
          .conTramosBonificada(const [TramoTalonario(230, 237)]);
      expect(p.falta, isNull);
      expect(
        p.repetidos.single.texto,
        'El 230 figura dado a RUIZ, EVA, en ROTONDA (227 al 236).',
      );
    });

    test('el propuesto sigue a la última bonificada vendida, en cualquier fiesta', () {
      final aca = _deLaFamilia('PEREZ, ANA', bon: 8, numBon: '219-226');
      final enOtra =
          deOtraFiesta('RUIZ, EVA', '227-236', hora: '2026-12-01T21:05:00Z');
      expect(NumerosDeEntradas.siguienteDeLaBonificada([aca], const []), 227);
      expect(NumerosDeEntradas.siguienteDeLaBonificada([aca, enOtra], const []), 237);
      expect(NumerosDeEntradas.siguienteDeLaBonificada(const [], const []), isNull);
    });

    test('la última es la más nueva, no la del número más alto: un número mal '
        'escrito no arruina la propuesta', () {
      final malEscrita =
          deOtraFiesta('RUIZ, EVA', '9001-9002', hora: '2026-11-20T10:00:00Z');
      final despues =
          deOtraFiesta('SOSA, LUIS', '11-12', hora: '2026-11-21T10:00:00Z');
      expect(
        NumerosDeEntradas.siguienteDeLaBonificada([malEscrita, despues], const []),
        13,
      );
    });

    test('el repetido entre dos fiestas sale en la lista para revisar', () {
      final aca = _deLaFamilia('PEREZ, ANA', bon: 8, numBon: '227-234');
      final enOtra = deOtraFiesta('RUIZ, EVA', '227-236');
      expect(NumerosDeEntradas.repetidosDeLaVenta([aca], const []), isEmpty);
      final r = NumerosDeEntradas.repetidosDeLaVenta(
        [aca],
        const [],
        bonificadasDeOtrasFiestas: [enOtra],
        fiesta: fiesta,
      ).single;
      expect(r.numero, 227);
      expect(r.otro, 'RUIZ, EVA, en ROTONDA');
      expect(r.bonificada, isTrue);
    });

    test('la temporada es el año calendario de Argentina', () {
      final hoy = DateTime.utc(2026, 12, 1, 20);
      // El 1 de enero a las 00:00 de Argentina son las 03:00 de UTC.
      expect(TemporadaDeEntradas.desde(hoy), DateTime.utc(2026, 1, 1, 3));
      expect(TemporadaDeEntradas.esDeEsta('2026-11-30T22:40:03Z', hoy), isTrue);
      expect(TemporadaDeEntradas.esDeEsta('2025-12-10T22:40:03Z', hoy), isFalse);
      expect(TemporadaDeEntradas.esDeEsta('2026-01-01T02:59:00Z', hoy), isFalse,
          reason: 'todavía es el 31 de diciembre en Argentina');
      expect(TemporadaDeEntradas.esDeEsta('no es una fecha', hoy), isTrue,
          reason: 'lo que no se entiende cuenta: ningún número queda libre de más');
    });
  });

  group('una venta de familia con las dos cosas', () {
    test('pide los dos talonarios, cada uno con su cantidad, y el mismo número en los dos se puede', () {
      var p = _pedidoDeLaFamilia(const [], bon: 2, ant: 1);
      expect(p.llevaDeLosDos, isTrue);
      expect(p.falta, kTalonarioBonificadaObligatorio);
      p = p.conTramosBonificada(const [TramoTalonario(5, 6)]);
      expect(p.falta, kTalonarioAnticipadasObligatorio);
      p = p.conTramos(const [TramoTalonario(5, 5)]);
      expect(p.falta, isNull);
      // La cantidad de cada casillero es la suya.
      expect(
        p.conTramosBonificada(const [TramoTalonario(5, 7)]).falta,
        'Son 3 números y la venta lleva 2 entradas bonificadas.',
      );
    });

    test('cada renglón guarda los suyos, y la venta todos juntos', () {
      final p = _pedidoDeLaFamilia(const [], bon: 2, ant: 1)
          .conTramosBonificada(const [TramoTalonario(5, 6)])
          .conTramos(const [TramoTalonario(5, 5)]);
      final v = p.venta(
        caja: _caja,
        numero: 1,
        cobro: CobroBarra.de(p.total, medio: MedioBarra.efectivo),
        ahora: _ahora,
      );
      expect(v.renglones.first.numeros, '5-6');
      expect(v.renglones.last.numeros, '5-5');
      expect(v.numeros, '5-6,5-5');
      expect(NumerosDeEntradas.deLaVenta(v, TalonarioDeEntradas.bonificada),
          const [TramoTalonario(5, 6)]);
      expect(NumerosDeEntradas.deLaVenta(v, TalonarioDeEntradas.anticipadas),
          const [TramoTalonario(5, 5)]);
      expect(NumerosDeEntradas.legibleDeLaVenta(v), 'Bonificada 5 al 6 · Anticipadas 5');
      expect(ComprobanteEntradasPdf.talonario(v), 'Bonificada 5 al 6 · Anticipadas 5');
      expect(HistorialEntradasPdf.talonario(v), 'Bonificada 5-6 · Anticipadas 5-5');
    });

    test('una venta de un solo talonario se lee y se imprime como siempre', () {
      final v = _deAfuera('SOSA, LUIS', '1043-1044', cantidad: 2);
      expect(NumerosDeEntradas.llevaDeLosDos(v), isFalse);
      expect(ComprobanteEntradasPdf.talonario(v), TramoTalonario.legible(const [TramoTalonario(1043, 1044)]));
      expect(HistorialEntradasPdf.talonario(v), '1043-1044');
    });

    test('un renglón con números que no son su cantidad no se guarda', () {
      expect(
        () => VentaEntradas.nueva(
          cajaEntradasId: 'caja',
          eventoId: _fiesta,
          numero: 1,
          compradorNombre: 'SOSA, LUIS',
          renglones: [
            RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 2)
                .conNumeros('1-1'),
          ],
          medio: MedioBarra.efectivo,
          efectivo: 20000,
          numeros: '1-1',
          ahora: _ahora,
        ),
        throwsArgumentError,
      );
    });

    test('los números del renglón van y vuelven por la base', () {
      final v = _deLaFamilia('PEREZ, ANA', bon: 2, numBon: '7-8', ant: 1, numAnt: '30-30');
      final otra = VentaEntradas.fromMap(v.toMap());
      expect(otra.toMap(), v.toMap());
      expect(otra.renglones.first.numeros, '7-8');
    });
  });

  group('las ventas de antes, sin números por renglón', () {
    test('sueltas: anticipadas; de lugar: bonificada; mezcladas: en los dos', () {
      final suelta = _deAfuera('SOSA, LUIS', '1-1');
      final vieja = VentaEntradas.fromMap(suelta.toMap()..['renglones'] =
          '[{"tipo":"suelta","nombre":"Entrada","precio_lista":10000,"descuento_pct":0,"precio":10000,"cantidad":1}]');
      expect(NumerosDeEntradas.deLaVenta(vieja, TalonarioDeEntradas.anticipadas),
          const [TramoTalonario(1, 1)]);
      expect(NumerosDeEntradas.deLaVenta(vieja, TalonarioDeEntradas.bonificada), isEmpty);

      final lugar = _deLaFamilia('PEREZ, ANA', bon: 2, numBon: '3-4', viejo: true);
      expect(NumerosDeEntradas.deLaVenta(lugar, TalonarioDeEntradas.bonificada),
          const [TramoTalonario(3, 4)]);
      expect(NumerosDeEntradas.deLaVenta(lugar, TalonarioDeEntradas.anticipadas), isEmpty);

      final mezcla = _deLaFamilia('PEREZ, ANA', bon: 1, numBon: '9-9', ant: 1, numAnt: '10-10', viejo: true);
      expect(NumerosDeEntradas.deLaVenta(mezcla, TalonarioDeEntradas.bonificada), hasLength(2));
      expect(NumerosDeEntradas.deLaVenta(mezcla, TalonarioDeEntradas.anticipadas), hasLength(2));
      expect(NumerosDeEntradas.llevaDeLosDos(mezcla), isFalse,
          reason: 'una venta de antes se imprime como siempre');
    });
  });

  group('lo que propone VENDER y los repetidos, por talonario', () {
    test('el que sigue es el de cada talonario', () {
      final ventas = [
        _deAfuera('SOSA, LUIS', '300-300', numero: 1),
        _deLaFamilia('PEREZ, ANA', bon: 1, numBon: '500-500', numero: 2),
      ];
      expect(NumerosDeEntradas.siguienteDeLaCaja('caja', ventas, const []), 301);
      expect(
        NumerosDeEntradas.siguienteDeLaCaja('caja', ventas, const [],
            talonario: TalonarioDeEntradas.bonificada),
        501,
      );
    });

    test('el mismo número en una anticipada y en una bonificada no es un repetido', () {
      final ventas = [
        _deAfuera('SOSA, LUIS', '5-5'),
        _deLaFamilia('PEREZ, ANA', bon: 1, numBon: '5-5'),
      ];
      expect(NumerosDeEntradas.repetidosDeLaVenta(ventas, const []), isEmpty);
    });

    test('en dos bonificadas sí, y lo dice', () {
      final ventas = [
        _deLaFamilia('PEREZ, ANA', bon: 1, numBon: '5-5'),
        _deLaFamilia('GOMEZ, EVA', bon: 1, numBon: '5-5'),
      ];
      final r = NumerosDeEntradas.repetidosDeLaVenta(ventas, const []);
      expect(r.single.texto,
          'El 5 de la entrada bonificada está en dos ventas (PEREZ, ANA y GOMEZ, EVA): revisar.');
    });

    test('en dos anticipadas, con las palabras de siempre', () {
      final ventas = [_deAfuera('SOSA, LUIS', '5-5'), _deAfuera('RUIZ, ANA', '5-5')];
      expect(NumerosDeEntradas.repetidosDeLaVenta(ventas, const []).single.texto,
          'El 5 está en dos ventas (SOSA, LUIS y RUIZ, ANA): revisar.');
    });
  });

  group('para rendir es de las anticipadas', () {
    test('un bloque para rendir no se cruza con una bonificada', () {
      final dio = MovimientoParaRendir.dio(
        eventoId: _fiesta,
        personaNombre: 'LOPEZ, JUAN',
        cantidad: 10,
        tramos: const [TramoTalonario(1, 10)],
        precio: 10000,
        nombrePrecio: 'Entrada',
        hechoPor: 'Jefe',
        ahora: _ahora,
      );
      final bloque =
          ParaRendir.de(movimientos: [dio], ventas: const [], anulaciones: const [])
              .bloques
              .single;
      final ventas = [_deLaFamilia('PEREZ, ANA', bon: 2, numBon: '1-2')];
      expect(NumerosDeEntradas.repetidosConParaRendir([bloque], ventas, const []), isEmpty);
      final afuera = [_deAfuera('SOSA, LUIS', '3-3')];
      expect(NumerosDeEntradas.repetidosConParaRendir([bloque], afuera, const []), hasLength(1));
    });
  });
}
