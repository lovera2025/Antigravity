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

  // La tele acostada muestra el plano completo, tal como lo armó el jefe (el
  // usuario, 29-nov-2026, mirando la Técnica: "en horizontal muestre el plano
  // completo y vertical quede como esté"). Con `conElBorde` entra también el
  // borde del playón; sin él (la tele parada), el recorte de siempre.
  group('con el borde (la tele acostada)', () {
    bool adentro(({double x, double y}) p, RectPlano r) =>
        p.x >= r.x - 1e-9 && p.x <= r.derecha + 1e-9 && p.y >= r.y - 1e-9 && p.y <= r.abajo + 1e-9;

    // Como la Técnica: un trapecio más ancho abajo, las mesas sin llegar a las
    // puntas, el escenario arriba y el Ingreso abajo, en el medio.
    const trapecio = ContornoPlano([
      (x: 480, y: 110),
      (x: 2055, y: 110),
      (x: 2475, y: 2157.5),
      (x: 60, y: 2157.5),
    ]);
    final tecnica = ArmadoSalon(
      clave: 'a_medida@1',
      nombre: 'Prueba',
      radio: 38,
      hojas: const [
        HojaPlano(id: 'A', titulo: 'Playón', caja: RectPlano(-157, -121, 3158, 2374), contorno: trapecio),
      ],
      mesas: [
        for (var f = 0; f < 8; f++)
          for (var c = 0; c < 8; c++)
            MesaPlano(numero: f * 8 + c + 1, hoja: 'A', x: 560.0 + c * 220, y: 200.0 + f * 190),
      ],
      sectores: const [
        SectorPlano(tipo: TipoSector.escenario, texto: 'Escenario', hoja: 'A', caja: RectPlano(480, 60, 1575, 50)),
        SectorPlano(tipo: TipoSector.ingreso, texto: 'Ingreso', hoja: 'A', caja: RectPlano(1162.5, 2157.5, 210, 105)),
      ],
    );

    test('entran las cuatro puntas del borde, y sin el borde las de abajo quedaban afuera', () {
      final sin = SalonALoAncho.recorteDe(tecnica, 'A')!;
      final con = SalonALoAncho.recorteDe(tecnica, 'A', conElBorde: true)!;
      expect(adentro(trapecio.puntos[2], sin), isFalse, reason: 'sin el borde, la punta de abajo a la derecha se cortaba');
      expect(adentro(trapecio.puntos[3], sin), isFalse, reason: 'sin el borde, la punta de abajo a la izquierda se cortaba');
      for (final p in trapecio.puntos) {
        expect(adentro(p, con), isTrue, reason: 'con el borde, la punta $p a la vista');
      }
      // Lo de antes sigue entrando, y nunca se pasa de la hoja.
      expect(con.x <= sin.x && con.y <= sin.y && con.derecha >= sin.derecha && con.abajo >= sin.abajo, isTrue);
      final hoja = tecnica.hoja('A')!.caja;
      expect(con.x >= hoja.x && con.y >= hoja.y && con.derecha <= hoja.derecha && con.abajo <= hoja.abajo, isTrue);
      // Lo vacío más allá del borde queda afuera: la hoja es mucho más ancha.
      expect(con.derecha, lessThan(hoja.derecha));
      expect(con.derecha, closeTo(2475 + 38 * SalonALoAncho.margenEnRadios, 1e-9));
      expect(con.x, closeTo(60 - 38 * SalonALoAncho.margenEnRadios, 1e-9));
    });

    test('sin conElBorde, el recorte de siempre: la tele parada no cambia', () {
      expect(SalonALoAncho.recortar(tecnica, conElBorde: false).hoja('A')!.caja,
          SalonALoAncho.recortar(tecnica).hoja('A')!.caja);
      expect(SalonALoAncho.recorteDe(tecnica, 'A', conElBorde: false), SalonALoAncho.recorteDe(tecnica, 'A'));
    });

    test('con el borde ya adentro de lo dibujado, el mismo recorte que hoy', () {
      // Barras y sectores fuera del borde, como en la mayoría de las fiestas: el
      // borde ya entraba entero, así que no cambia nada.
      final conBarras = tecnica.copyWith(sectores: [
        ...tecnica.sectores,
        const SectorPlano(tipo: TipoSector.barra, texto: 'Barra', hoja: 'A', caja: RectPlano(-100, 300, 200, 300)),
        const SectorPlano(tipo: TipoSector.barra, texto: 'Barra', hoja: 'A', caja: RectPlano(2450, 300, 200, 300)),
        const SectorPlano(tipo: TipoSector.otro, texto: 'Cabina', hoja: 'A', caja: RectPlano(900, 2200, 700, 100)),
      ]);
      expect(SalonALoAncho.recorteDe(conBarras, 'A', conElBorde: true), SalonALoAncho.recorteDe(conBarras, 'A'));
    });

    test('una hoja sin borde (un armado del Canva) queda igual que sin él', () {
      final normal = ArmadosPredefinidos.normal2aPagina3();
      for (final h in normal.hojas) {
        expect(h.contorno, isNull);
        expect(SalonALoAncho.recorteDe(normal, h.id, conElBorde: true), SalonALoAncho.recorteDe(normal, h.id));
      }
      expect(
        [for (final h in SalonALoAncho.recortar(normal, conElBorde: true).hojas) h.caja],
        [for (final h in SalonALoAncho.recortar(normal).hojas) h.caja],
      );
    });

    test('a medida de un playón con pocas mesas: el borde entero, y cada camino adentro', () {
      final a = ArmarAMedida.armar(
        const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 30),
      ).armado;
      final con = SalonALoAncho.recortar(a, conElBorde: true);
      for (final h in con.hojas) {
        final borde = a.hoja(h.id)!.contorno;
        if (borde == null) continue;
        for (final p in borde.puntos) {
          expect(adentro(p, h.caja), isTrue, reason: 'la punta $p del borde, a la vista');
        }
      }
      for (final m in con.mesas) {
        final ruta = CaminoALaMesa.trazar(con, m.numero);
        if (ruta == null) continue;
        final caja = con.hoja(m.hoja)!.caja;
        for (final p in ruta) {
          expect(p.dx >= caja.x - 0.5 && p.dx <= caja.derecha + 0.5 && p.dy >= caja.y - 0.5 && p.dy <= caja.abajo + 0.5,
              isTrue,
              reason: 'el camino a la mesa ${m.numero}, adentro: $p');
        }
      }
    });

    test('el camino desde el Ingreso, adentro de lo que se ve', () {
      final con = SalonALoAncho.recortar(tecnica, conElBorde: true);
      final caja = con.hoja('A')!.caja;
      for (final m in con.mesas) {
        final ruta = CaminoALaMesa.trazar(con, m.numero);
        expect(ruta, isNotNull, reason: 'con el Ingreso, la mesa ${m.numero} tiene camino');
        for (final p in ruta!) {
          expect(p.dx >= caja.x - 0.5 && p.dx <= caja.derecha + 0.5 && p.dy >= caja.y - 0.5 && p.dy <= caja.abajo + 0.5,
              isTrue,
              reason: 'el camino a la mesa ${m.numero}, adentro: $p');
        }
      }
    });
  });
}
