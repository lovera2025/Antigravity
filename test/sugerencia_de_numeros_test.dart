// REVISAR Y CORREGIR, sin pantalla (1-dic-2026): las sugerencias de qué números
// tiene de verdad una venta. Los casos son los que pasaron (con nombres
// inventados): a una familia sin descuento se le dio el papel del talonario de
// bonificados y quedó anotado el número propuesto de las anticipadas; y una caja
// de otra fiesta anotó una bonificada con el número que le propuso el programa,
// con el talonario diez números más adelante.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/entradas/cuentas/numeros_de_entradas.dart';
import 'package:arguello_events/features/entradas/cuentas/sugerencia_de_numeros.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;

const _tecnica = 'e0000000-0000-4000-8000-00000000000a';
const _rotonda = 'e0000000-0000-4000-8000-00000000000b';

int _cuantos(String numeros) =>
    TramoTalonario.deTexto(numeros).fold(0, (s, t) => s + t.cantidad);

/// Una venta con descuento (de una familia), del talonario de bonificados.
VentaEntradas _bonificada(String fiesta, String comprador, String hora, String numeros) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja-$fiesta',
      eventoId: fiesta,
      numero: 1,
      contratoAlumnoId: 'familia-$comprador',
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.lugar(
          nombre: 'Entrada de lugar adicional (50 %)',
          precioLista: 10000,
          descuentoPct: 50,
          cantidad: _cuantos(numeros),
        ).conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 5000.0 * _cuantos(numeros),
      numeros: numeros,
      ahora: DateTime.parse(hora),
    );

/// Una venta sin descuento: de una familia ([familia]) o de alguien de afuera.
VentaEntradas _anticipada(
  String fiesta,
  String comprador,
  String hora,
  String numeros, {
  bool familia = false,
}) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja-$fiesta',
      eventoId: fiesta,
      numero: 1,
      contratoAlumnoId: familia ? 'familia-$comprador' : null,
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.suelta(
          nombre: 'Entrada',
          precioLista: 10000,
          cantidad: _cuantos(numeros),
        ).conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 10000.0 * _cuantos(numeros),
      numeros: numeros,
      ahora: DateTime.parse(hora),
    );

String _fiesta(String id) => id == _tecnica ? 'TÉCNICA' : 'ROTONDA';

void main() {
  // Lo de la Técnica.
  final ceibo = _anticipada(_tecnica, 'CEIBO, MARCOS', '2026-11-30T22:40:00Z', '13-21',
      familia: true);
  final zorzal = _anticipada(_tecnica, 'ZORZAL, ANA', '2026-12-01T19:30:00Z', '13-13');
  final jacaranda = _anticipada(
      _tecnica, 'JACARANDA, JOAQUIN', '2026-12-01T23:04:00Z', '38-43',
      familia: true);
  final tero = _bonificada(_tecnica, 'TERO, MAXI', '2026-12-01T21:05:00Z', '227-236');
  final deTecnica = [
    _anticipada(_tecnica, 'AFUERA, UNO', '2026-11-30T21:55:00Z', '9-12'),
    _bonificada(_tecnica, 'ALAMO, EVA', '2026-11-30T22:03:00Z', '97-113'),
    ceibo,
    _bonificada(_tecnica, 'TILO, LUCAS', '2026-11-30T22:44:00Z', '123-130'),
    zorzal,
    _anticipada(_tecnica, 'AFUERA, DOS', '2026-12-01T19:32:00Z', '23-25'),
    tero,
    _anticipada(_tecnica, 'AFUERA, TRES', '2026-12-01T22:41:00Z', '36-37'),
    jacaranda,
    _bonificada(_tecnica, 'ROBLE, AGUSTIN', '2026-12-01T23:09:00Z', '281-281'),
  ];
  // Lo de la Rotonda (otra fiesta, el mismo talonario de bonificados).
  final benteveo =
      _bonificada(_rotonda, 'BENTEVEO, MORA', '2026-12-01T21:35:00Z', '227-240');
  final deRotonda = [
    _bonificada(_rotonda, 'SAUCE, SILVANA', '2026-12-01T19:23:00Z', '219-226'),
    benteveo,
    _bonificada(_rotonda, 'PINO, FATIMA', '2026-12-01T21:56:00Z', '251-258'),
    _bonificada(_rotonda, 'OMBU, ANDREA', '2026-12-01T22:33:00Z', '267-274'),
  ];

  RevisionDeNumeros revisar(List<VentaEntradas> tecnica) => RevisionDeNumeros.de(
        eventoId: _tecnica,
        ventas: tecnica,
        anulaciones: const [],
        deOtras: deRotonda,
        fiesta: _fiesta,
      );

  group('el caso del 13: una familia sin descuento con el papel de bonificados', () {
    final r = revisar(deTecnica);
    final caso = r.casos.firstWhere((c) => c.talonario == TalonarioDeEntradas.anticipadas);

    test('el 13 de las anticipadas está en dos ventas: la vieja y la nueva', () {
      expect(caso.numero, 13);
      expect(caso.vieja.compradorNombre, 'CEIBO, MARCOS');
      expect(caso.nueva.compradorNombre, 'ZORZAL, ANA');
    });

    test('sugiere corregir la de la familia: del 114 al 122 de bonificados, el hueco justo',
        () {
      final s = caso.sugerida!;
      expect(s.venta.id, ceibo.id);
      expect(s.renglon, 0);
      expect(s.talonario, TalonarioDeEntradas.bonificada);
      expect(s.tramos, [const TramoTalonario(114, 122)]);
      expect(s.grado, GradoDeSugerencia.muyProbable);
      expect(
        s.porque,
        'En el talonario de bonificados faltan justo 9 números, del 114 al 122, '
        'entre una venta de las 19:03 (97 al 113) y otra de las 19:44 (123 al 130). '
        'Esta venta es de las 19:40 y lleva 9.',
      );
    });

    test('la otra del caso también tiene su sugerencia, por si el jefe la elige', () {
      final s = caso.sugerencias[zorzal.id]!;
      expect(s.talonario, TalonarioDeEntradas.anticipadas);
      expect(s.tramos, [const TramoTalonario(22, 22)]);
    });
  });

  group('la corrida: una bonificada anotada con el número propuesto en otra fiesta', () {
    final r = revisar(deTecnica);
    final caso = r.casos.firstWhere((c) => c.talonario == TalonarioDeEntradas.bonificada);

    test('el 227 de bonificados está en dos ventas, de dos fiestas', () {
      expect(caso.numero, 227);
      expect(caso.vieja.id, tero.id);
      expect(caso.nueva.id, benteveo.id);
      expect(caso.nueva.eventoId, _rotonda);
    });

    test('sugiere corregir la de la otra fiesta: del 237 al 250', () {
      final s = caso.sugerida!;
      expect(s.venta.id, benteveo.id);
      expect(s.talonario, TalonarioDeEntradas.bonificada);
      expect(s.tramos, [const TramoTalonario(237, 250)]);
      expect(s.grado, GradoDeSugerencia.muyProbable);
      expect(s.porque, contains('del 237 al 250'));
    });

    test('la más vieja no tiene pista: no se sugiere moverla', () {
      expect(caso.sugerencias[tero.id]!.grado, GradoDeSugerencia.sinPista);
    });

    test('primero los casos de la bonificada, después los de las anticipadas', () {
      expect([for (final c in r.casos) c.talonario], [
        TalonarioDeEntradas.bonificada,
        TalonarioDeEntradas.anticipadas,
      ]);
    });
  });

  group('para mirar: no está repetida, pero es lo mismo que pasó', () {
    test('la familia sin descuento con un hueco justo en bonificados a su hora', () {
      final r = revisar(deTecnica);
      final s = r.paraMirar.single;
      expect(s.venta.id, jacaranda.id);
      expect(s.talonario, TalonarioDeEntradas.bonificada);
      expect(s.tramos, [const TramoTalonario(275, 280)]);
      expect(s.grado, GradoDeSugerencia.muyProbable);
    });

    test('alguien de afuera nunca: su papel no sale del talonario de bonificados', () {
      final r = revisar(deTecnica);
      expect(r.paraMirar.map((s) => s.venta.compradorNombre),
          isNot(contains('AFUERA, TRES')));
    });

    test('una venta que el jefe ya revisó (con corrección) no vuelve a salir', () {
      final revisada = jacaranda.conCorreccion(CorreccionEntradas.de(
        jacaranda,
        renglones: const [
          NumerosCorregidos(talonario: NumerosCorregidos.anticipadas, numeros: '38-43'),
        ],
        motivo: 'Revisado: está bien',
        ahora: DateTime.utc(2026, 12, 2, 12),
      ));
      final r = revisar([
        for (final v in deTecnica) v.id == jacaranda.id ? revisada : v,
      ]);
      expect(r.paraMirar, isEmpty);
    });
  });

  group('los números que nadie tiene anotados', () {
    test('por talonario, entre el primero y el último anotado', () {
      final r = revisar(deTecnica);
      expect(r.huecos[TalonarioDeEntradas.anticipadas], const [
        TramoTalonario(22, 22),
        TramoTalonario(26, 35),
      ]);
      expect(r.huecos[TalonarioDeEntradas.bonificada], const [
        TramoTalonario(114, 122),
        TramoTalonario(131, 218),
        TramoTalonario(241, 250),
        TramoTalonario(259, 266),
        TramoTalonario(275, 280),
      ]);
    });

    test('lo dado para rendir cuenta como anotado', () {
      final r = RevisionDeNumeros.de(
        eventoId: _tecnica,
        ventas: deTecnica,
        anulaciones: const [],
        deOtras: deRotonda,
        reservados: const {
          'PEREZ, JUAN, para rendir': [TramoTalonario(26, 35)],
        },
        fiesta: _fiesta,
      );
      expect(r.huecos[TalonarioDeEntradas.anticipadas], const [TramoTalonario(22, 22)]);
    });
  });

  group('después de corregir', () {
    final corregida = ceibo.conCorreccion(CorreccionEntradas.de(
      ceibo,
      renglones: const [
        NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-122'),
      ],
      motivo: 'El papel salió del talonario de bonificados',
      ahora: DateTime.utc(2026, 12, 2, 12),
    ));
    final r = revisar([for (final v in deTecnica) v.id == ceibo.id ? corregida : v]);

    test('el 13 deja de estar repetido', () {
      expect(
        r.casos.where((c) => c.talonario == TalonarioDeEntradas.anticipadas),
        isEmpty,
      );
    });

    test('el hueco de bonificados se cierra, y queda el de las anticipadas', () {
      expect(r.huecos[TalonarioDeEntradas.bonificada],
          isNot(contains(const TramoTalonario(114, 122))));
      expect(r.huecos[TalonarioDeEntradas.anticipadas],
          contains(const TramoTalonario(14, 22)));
    });

    test('la venta corregida ocupa lo corregido, en el talonario de la corrección', () {
      expect(NumerosDeEntradas.deLaVenta(corregida, TalonarioDeEntradas.anticipadas), isEmpty);
      expect(NumerosDeEntradas.deLaVenta(corregida, TalonarioDeEntradas.bonificada),
          [const TramoTalonario(114, 122)]);
      expect(NumerosDeEntradas.legibleDeLaVenta(corregida),
          'Bonificada 114 al 122 (corregido)');
      expect(
        NumerosDeEntradas.ocupadosDeLaVenta([corregida, zorzal], const []),
        {
          'ZORZAL, ANA': [const TramoTalonario(13, 13)],
        },
        reason: 'el 13 al 21 vuelve a estar libre para vender',
      );
    });
  });

  group('una venta anulada', () {
    test('con las entradas devueltas no arma un caso', () {
      final r = RevisionDeNumeros.de(
        eventoId: _tecnica,
        ventas: deTecnica,
        anulaciones: [
          AnulacionEntradas.de(
            zorzal,
            motivo: 'se equivocó',
            devueltas: true,
            ahora: DateTime.utc(2026, 12, 1, 20),
          ),
        ],
        deOtras: deRotonda,
        fiesta: _fiesta,
      );
      expect(
        r.casos.where((c) => c.talonario == TalonarioDeEntradas.anticipadas),
        isEmpty,
      );
    });
  });

  group('la sugerencia para una venta cualquiera (CORREGIR NÚMEROS)', () {
    test('una que no está repetida: está bien como está, no se sugiere moverla', () {
      final r = revisar(deTecnica);
      final tres = deTecnica.firstWhere((v) => v.compradorNombre == 'AFUERA, TRES');
      final s = r.sugerenciaPara(tres, 0)!;
      expect(s.grado, GradoDeSugerencia.comoEsta);
      expect(s.talonario, TalonarioDeEntradas.anticipadas);
      expect(s.tramos, [const TramoTalonario(36, 37)]);
      expect(s.porque,
          'Lo anotado (36 al 37 de anticipadas de TÉCNICA) no está repetido con '
          'ninguna otra venta.');
      expect(r.sugerenciaPara(tres, 5), isNull, reason: 'ese renglón no existe');
    });

    test('sin ninguna pista: el primero libre después de lo último anotado antes', () {
      // Dos ventas con el mismo número y nada alrededor que diga cuál está mal.
      final a = _anticipada(_tecnica, 'AFUERA, UNO', '2026-12-01T10:00:00Z', '50-51');
      final b = _anticipada(_tecnica, 'AFUERA, DOS', '2026-12-01T10:00:00Z', '50-51');
      final r = RevisionDeNumeros.de(
        eventoId: _tecnica,
        ventas: [a, b],
        anulaciones: const [],
        fiesta: _fiesta,
      );
      final caso = r.casos.single;
      expect(caso.numero, 50);
      final vieja = caso.sugerencias[caso.vieja.id]!;
      expect(vieja.grado, GradoDeSugerencia.sinPista);
      expect(vieja.tramos, [const TramoTalonario(52, 53)]);
      expect(vieja.porque, contains('mirá el talón'));
    });
  });
}
