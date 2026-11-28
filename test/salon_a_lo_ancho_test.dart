// El plano a todo lo ancho en la tele acostada (28-nov-2026; aprobado con un
// dibujo: "grande y que muestre todo"). `SalonALoAncho` recorta cada hoja a lo
// dibujado: las mesas con sus sillas, todos los sectores y el ingreso, con un
// margen. Nada se mueve, nada se acuesta, y el camino a cada mesa queda adentro.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/plano/modelo/armados_predefinidos.dart';
import 'package:arguello_events/features/plano/modelo/medidas_salon.dart';
import 'package:arguello_events/features/plano/services/armar_a_medida.dart';
import 'package:arguello_events/features/totem/services/camino_a_la_mesa.dart';
import 'package:arguello_events/features/totem/services/cuadro_del_salon.dart';
import 'package:arguello_events/features/totem/services/salon_a_lo_ancho.dart';

void main() {
  const tele = Size(960, 540);
  const u = 303.75 / 27; // min(960, 540 × 9 / 16) / 27

  ArmadoSalon conHoja(RectPlano caja,
          {List<MesaPlano> mesas = const [],
          List<SectorPlano> sectores = const [],
          PuntoPlano? ingreso}) =>
      ArmadoSalon(
        clave: 'prueba@1',
        nombre: 'Prueba',
        radio: 10,
        hojas: [HojaPlano(id: 'A', titulo: 'A', caja: caja)],
        mesas: mesas,
        sectores: sectores,
        ingreso: ingreso,
      );

  MesaPlano mesa(int n, double x, double y) =>
      MesaPlano(numero: n, hoja: 'A', x: x, y: y);

  group('el recorte', () {
    test('a las mesas con sus sillas, los sectores y el ingreso, con medio radio '
        'de margen', () {
      // Un playón de 1000 × 1000 con las mesas en un rincón, el escenario
      // arriba y el ingreso a la derecha.
      final a = conHoja(
        const RectPlano(0, 0, 1000, 1000),
        mesas: [mesa(1, 300, 300), mesa(2, 400, 350)],
        sectores: [
          const SectorPlano(
              tipo: TipoSector.escenario,
              texto: 'ESCENARIO',
              hoja: 'A',
              caja: RectPlano(280, 200, 100, 40)),
        ],
        ingreso: const PuntoPlano('A', 520, 320),
      );
      final r = SalonALoAncho.recorteDe(a, 'A')!;
      final sillas = 10 * CaminoALaMesa.conSillas;
      const margen = 10 * SalonALoAncho.margenEnRadios;
      expect(r.x, closeTo(280 - margen, 1e-9), reason: 'el escenario, a la izquierda');
      expect(r.y, closeTo(200 - margen, 1e-9), reason: 'el escenario, arriba');
      expect(r.derecha, closeTo(520 + margen, 1e-9), reason: 'el ingreso, a la derecha');
      expect(r.abajo, closeTo(350 + sillas + margen, 1e-9),
          reason: 'la mesa 2 con sus sillas, abajo');
    });

    test('nunca más grande que la hoja', () {
      final a = conHoja(
        const RectPlano(0, 0, 200, 100),
        mesas: [mesa(1, 12, 12), mesa(2, 188, 88)],
      );
      expect(SalonALoAncho.recorteDe(a, 'A'), const RectPlano(0, 0, 200, 100));
      expect(identical(SalonALoAncho.recortar(a), a), isTrue,
          reason: 'si no cambia nada, el mismo salón');
    });

    test('una hoja sin mesas queda como estaba, aunque tenga un sector', () {
      final a = ArmadoSalon(
        clave: 'prueba@1',
        nombre: 'Prueba',
        radio: 10,
        hojas: const [
          HojaPlano(id: 'A', titulo: 'A', caja: RectPlano(0, 0, 1000, 1000)),
          HojaPlano(id: 'B', titulo: 'B', caja: RectPlano(0, 0, 500, 500)),
        ],
        mesas: [mesa(1, 100, 100)],
        sectores: const [
          SectorPlano(
              tipo: TipoSector.barra,
              texto: 'BARRA',
              hoja: 'B',
              caja: RectPlano(200, 200, 50, 30)),
        ],
      );
      final r = SalonALoAncho.recortar(a);
      expect(r.hoja('B')!.caja, const RectPlano(0, 0, 500, 500));
      expect(SalonALoAncho.recorteDe(a, 'B'), isNull);
      expect(r.hoja('A')!.caja.ancho, lessThan(1000));
    });

    test('nada cambia de lugar: mesas, números, sectores, ingreso y bordes', () {
      final a = ArmarAMedida.armar(
        const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 60),
      ).armado;
      final r = SalonALoAncho.recortar(a);
      expect([for (final m in r.mesas) (m.numero, m.hoja, m.x, m.y, m.pasto)],
          [for (final m in a.mesas) (m.numero, m.hoja, m.x, m.y, m.pasto)]);
      expect([for (final s in r.sectores) (s.tipo, s.texto, s.caja)],
          [for (final s in a.sectores) (s.tipo, s.texto, s.caja)]);
      expect(r.ingreso?.toJson(), a.ingreso?.toJson());
      expect(r.radio, a.radio);
      expect(r.cortes, a.cortes, reason: 'las mesas pegadas, las mismas');
      for (final h in a.hojas) {
        expect(r.hoja(h.id)!.contorno?.toJson(), h.contorno?.toJson(),
            reason: 'el borde del hormigón no cambia');
      }
      expect(r.problemas(), isEmpty, reason: 'ninguna mesa se sale de su hoja');
    });
  });

  group('en la tele', () {
    final salones = <String, ArmadoSalon>{
      'la Normal (página 3)': ArmadosPredefinidos.normal2aPagina3(),
      'la Técnica (1A y 1B)': ArmadosPredefinidos.tecnica1a1b(),
      'a medida de Costa Surubí, 60 mesas': ArmarAMedida.armar(
        const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 60),
      ).armado,
      'a medida de Costa Surubí, 132 mesas': ArmarAMedida.armar(
        const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 132),
      ).armado,
    };
    for (final MapEntry(key: nombre, value: a) in salones.entries) {
      test('$nombre: nunca más chico, y cada camino adentro de lo que se ve', () {
        final antes = CuadroDelSalon.para(a, pantalla: tele, u: u)!;
        final r = SalonALoAncho.recortar(a);
        final ahora = CuadroDelSalon.para(r, pantalla: tele, u: u)!;
        expect(ahora.radioPx, greaterThanOrEqualTo(antes.radioPx - 1e-6),
            reason: 'las mesas, igual o más grandes');
        expect(ahora.hoja, antes.hoja);
        for (final m in r.mesas) {
          final caja = r.hoja(m.hoja)!.caja;
          expect(caja.contieneCirculo(m.x, m.y, r.radio * CaminoALaMesa.conSillas),
              isTrue,
              reason: 'la mesa ${m.numero} con sus sillas, a la vista');
          for (final p in CaminoALaMesa.trazar(r, m.numero) ?? const <Offset>[]) {
            expect(
              p.dx >= caja.x - 0.5 &&
                  p.dx <= caja.derecha + 0.5 &&
                  p.dy >= caja.y - 0.5 &&
                  p.dy <= caja.abajo + 0.5,
              isTrue,
              reason: 'el camino a la mesa ${m.numero}, adentro: $p',
            );
          }
        }
      });
    }

    test('a medida de un playón grande con pocas mesas: el salón se agranda', () {
      final a = ArmarAMedida.armar(
        const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 30),
      ).armado;
      final antes = CuadroDelSalon.para(a, pantalla: tele, u: u)!;
      final ahora =
          CuadroDelSalon.para(SalonALoAncho.recortar(a), pantalla: tele, u: u)!;
      expect(ahora.radioPx, greaterThan(antes.radioPx * 1.1),
          reason: 'sin el playón vacío, las mesas se ven más grandes');
    });
  });
}
