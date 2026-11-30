// NÚMEROS DE LAS GENERALES (6.9.9): la cuenta sin pantalla
// (`NumerosDeLasGenerales`), cómo la lee el estado de la entrega y la caja de
// entregas, y el guardado (`EntregarParte.corregirNumeros`) con dos equipos en
// memoria y una nube de mentira. El caso es el de la Técnica del 30-nov, en
// chico y con nombres inventados: una empezó a numerar en el 100 y anotó "6"
// por "106", otras quedaron sin número, y una entrega se cargó tarde.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/services/caja_de_entregas.dart';
import 'package:arguello_events/features/eventos/services/entrega_por_partes.dart';
import 'package:arguello_events/features/eventos/services/entregar_parte.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/eventos/services/numeros_de_las_generales.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';

import 'helpers/entrega_por_partes_en_memoria.dart';

const _evento = 'e0000000-0000-4000-8000-000000000001';

ContratoAlumno _alumno(String sufijo, String nombre, int mesa) => ContratoAlumno(
      id: 'c0000000-0000-4000-8000-0000000000$sufijo',
      eventoId: _evento,
      nombreAlumno: nombre,
      cantidadAcompanantes: 2,
      nombresAcompanantes: const ['MAMÁ', 'PAPÁ'],
      montoTotalPactado: 300000,
      saldoDeudor: 0,
      totalCuotas: 9,
      cuotasPagadas: 9,
      numeroMesa: MesasExtraUtils.formatearAsignacionMesas([mesa]),
      createdAt: DateTime(2026, 2, 1),
    );

final _ceibo = _alumno('01', 'CEIBO, ANA', 1);
final _ulmo = _alumno('02', 'ULMO, CELIA', 2);
final _cina = _alumno('03', 'CINA CINA, CARLOS', 3);
final _tala = _alumno('04', 'TALA, ROSA', 4);
final _nuevo = _alumno('05', 'SAUCE, BETO', 5);
final _todos = [_ceibo, _ulmo, _cina, _tala, _nuevo];

Map<String, List<Map<String, dynamic>>> _pagos() => {
      for (final a in _todos)
        a.id: [
          {
            'monto': 300000.0,
            'monto_gross': 300000.0,
            'concepto': 'Cuota Base (9/9)',
            'anulado': 0,
            'fecha_pago': '2026-08-10',
          },
        ],
    };

DatosDeLaParte _pulseras() => const DatosDeLaParte(
      parte: ParteEntrega.pulseras,
      cantidad: 3,
      parentesco: ParentescoRetiro.madre,
      nombre: 'MADRE, UNA',
      escribioEnPlanilla: true,
    );

DatosDeLaParte _generales([List<TramoTalonario> tramos = const []]) => DatosDeLaParte(
      parte: ParteEntrega.generales,
      cantidad: 5,
      tramos: tramos,
      parentesco: ParentescoRetiro.padre,
      nombre: 'PADRE, UNO',
      escribioEnPlanilla: true,
    );

GeneralesEntregadas _g(String familia, int cantidad, [String? id]) => GeneralesEntregadas(
      alumnoId: familia,
      familia: familia,
      hora: DateTime.utc(2026, 11, 30, 12),
      cantidad: cantidad,
      renglonId: id ?? familia,
    );

void main() {
  group('la cuenta', () {
    final orden = [_g('A', 5), _g('B', 6), _g('C', 6)];

    test('desde el número en que empezó, cada una con sus generales seguidas', () {
      final r = NumerosDeLasGenerales.recalcular(orden, desde: 101);
      expect(r.error, isNull);
      expect(r.tramos, [
        [const TramoTalonario(101, 105)],
        [const TramoTalonario(106, 111)],
        [const TramoTalonario(112, 117)],
      ]);
      expect(r.proximo, 118);
      expect(NumerosDeLasGenerales.total(orden), 17);
    });

    test('si el talonario saltó en una entrega, las que siguen continúan desde ahí', () {
      final r = NumerosDeLasGenerales.recalcular(
        orden,
        desde: 101,
        ajustes: {'B': const AjusteDeNumeros(141)},
      );
      expect(r.tramos[1], [const TramoTalonario(141, 146)]);
      expect(r.tramos[2], [const TramoTalonario(147, 152)]);
      expect(r.proximo, 153);
    });

    test('un salto en el medio de una entrega: dos tramos, como en ENTREGAR', () {
      final r = NumerosDeLasGenerales.recalcular(
        orden,
        desde: 101,
        ajustes: {'B': const AjusteDeNumeros(106, hasta1: 107, desde2: 200)},
      );
      expect(r.tramos[1], [const TramoTalonario(106, 107), const TramoTalonario(200, 203)]);
      expect(r.tramos[2], [const TramoTalonario(204, 209)]);
    });

    test('dos entregas con el mismo número: lo dice, con las dos familias', () {
      final r = NumerosDeLasGenerales.recalcular(
        orden,
        desde: 101,
        ajustes: {'C': const AjusteDeNumeros(103)},
      );
      expect(r.error, 'El 103 lo tienen A y C.');
    });

    test('un ajuste que no se entiende, o empezar en 0, es un error', () {
      expect(
        NumerosDeLasGenerales.recalcular(
          orden,
          desde: 101,
          ajustes: {'B': const AjusteDeNumeros(120, hasta1: 110, desde2: 200)},
        ).error,
        contains('no se entienden'),
      );
      expect(NumerosDeLasGenerales.recalcular(orden, desde: 0).error, isNotNull);
    });

    test('contra el papel: coincide, faltan o sobran, y contar para atrás', () {
      expect(NumerosDeLasGenerales.contraElPapel(249, 249).como, ComoDaElPapel.coincide);
      expect(NumerosDeLasGenerales.contraElPapel(244, 249),
          (como: ComoDaElPapel.faltan, cuantos: 5));
      expect(NumerosDeLasGenerales.contraElPapel(250, 249),
          (como: ComoDaElPapel.sobran, cuantos: 1));
      // Para que la última termine en el 248, con 17 generales, la primera
      // empieza en el 232.
      final desde = NumerosDeLasGenerales.desdeElPapel(orden, 249);
      expect(desde, 232);
      expect(NumerosDeLasGenerales.recalcular(orden, desde: desde).proximo, 249);
    });

    test('la Técnica: 148 generales desde el 101 dan el 249 del papel', () {
      // Las 25 de la nube y las 5 de la familia que se cargaron tarde, puestas
      // después de la de las 11:34.
      const cantidades = [5, 6, 6, 6, 6, 6, 6, 6, 6, 5, 6, 6, 6, 5, 6, 5, 6, 5, 5, 6, 6, 6];
      final tecnica = [
        for (var i = 0; i < cantidades.length; i++) _g('F$i', cantidades[i]),
        _g('TARDE', 5),
        _g('F22', 6),
        _g('F23', 5),
        _g('ULTIMA', 6),
      ];
      expect(NumerosDeLasGenerales.total(tecnica), 148);
      final r = NumerosDeLasGenerales.recalcular(tecnica, desde: 101);
      expect(r.tramos[22], [const TramoTalonario(227, 231)]);
      expect(r.tramos.last, [const TramoTalonario(243, 248)]);
      expect(r.proximo, 249);
    });

    test('cambios: solo las que cambian, por su clave', () {
      final conNumeros = [
        GeneralesEntregadas(
          alumnoId: 'A',
          familia: 'A',
          hora: DateTime.utc(2026),
          cantidad: 5,
          tramos: const [TramoTalonario(101, 105)],
          renglonId: 'A',
        ),
        _g('B', 6),
      ];
      final r = NumerosDeLasGenerales.recalcular(conNumeros, desde: 101);
      expect(NumerosDeLasGenerales.cambios(conNumeros, r.tramos).keys, ['B']);
    });
  });

  group('la corrección es un renglón que solo cambia los números', () {
    final entrega = EntregaEntradas.entrega(
      id: 'r1',
      contratoAlumnoId: _ulmo.id,
      eventoId: _evento,
      parte: ParteEntrega.generales,
      cantidad: 5,
      tramos: const [TramoTalonario(6, 10)],
      parentesco: ParentescoRetiro.padre,
      nombre: 'PADRE',
      escribioEnPlanilla: true,
      hechoPor: 'Carla',
      deviceId: 'pc',
      ahora: DateTime.utc(2026, 11, 30, 12, 47),
    );
    EntregaEntradas correccion(String corrige, int desde, DateTime ahora) =>
        EntregaEntradas.correccionDeNumeros(
          contratoAlumnoId: _ulmo.id,
          eventoId: _evento,
          corrige: corrige,
          cantidad: 5,
          tramos: [TramoTalonario(desde, desde + 4)],
          hechoPor: 'Jefe',
          deviceId: 'pc-jefe',
          ahora: ahora,
        );

    test('una versión que no la conoce la ignora (no es entrega ni anulación)', () {
      final c = correccion('r1', 106, DateTime.utc(2026, 11, 30, 14));
      expect(c.accion, isNull);
      expect(c.parte, ParteEntrega.generales);
      expect(c.corrigeA, 'r1');
      final leido = EntregaEntradas.fromMap(c.toMap());
      expect(leido.esCorreccionDeNumeros, isTrue);
      expect(leido.corrigeA, 'r1');
    });

    test('el estado sigue entregado, con los números de la última corrección', () {
      final e = EstadoDeLaEntrega.deAlumno(_ulmo, renglones: [
        entrega,
        correccion('r1', 106, DateTime.utc(2026, 11, 30, 14)),
        correccion('r1', 206, DateTime.utc(2026, 11, 30, 15)),
      ]).generales;
      expect(e.entregada, isTrue);
      expect(e.renglonId, 'r1');
      expect(e.entregadaAt, DateTime.utc(2026, 11, 30, 12, 47), reason: 'la hora no cambia');
      expect(e.tramos, const [TramoTalonario(206, 210)]);
    });

    test('vale por el id de la entrega, no por la hora (un reloj atrasado da igual)', () {
      final e = EstadoDeLaEntrega.deAlumno(_ulmo, renglones: [
        entrega,
        correccion('r1', 106, DateTime.utc(2026, 11, 30, 9)),
      ]).generales;
      expect(e.tramos, const [TramoTalonario(106, 110)]);
    });

    test('la corrección de otra entrega no toca a esta', () {
      final e = EstadoDeLaEntrega.deAlumno(_ulmo, renglones: [
        entrega,
        correccion('otra', 106, DateTime.utc(2026, 11, 30, 14)),
      ]).generales;
      expect(e.tramos, const [TramoTalonario(6, 10)]);
    });

    test('la caja de entregas muestra los números corregidos', () {
      final caja = CajaDeEntregas.de(
        alumnos: [_ulmo],
        todos: [_ulmo],
        retiros: const {},
        renglones: [entrega, correccion('r1', 106, DateTime.utc(2026, 11, 30, 14))],
      );
      final g = caja.todas.where((x) => x.parte == ParteEntrega.generales).single;
      expect(g.tramos, const [TramoTalonario(106, 110)]);
      expect(caja.todas, hasLength(1), reason: 'la corrección no es otra entrega');
    });
  });

  group('guardar (EntregarParte.corregirNumeros)', () {
    late NubeDeEntregas nube;
    late RelojDeLaEntrega reloj;
    late EquipoDeEntrega pc;
    late EquipoDeEntrega tablet;

    EquipoDeEntrega equipo(String nombre) => EquipoDeEntrega(
          nombre: nombre,
          nube: nube,
          reloj: reloj,
          alumnos: _todos,
          pagos: _pagos(),
        );

    Future<void> entregar(EquipoDeEntrega en, ContratoAlumno a, DatosDeLaParte d) async {
      final r = await EntregarParte(en).entregar(
        eventoId: _evento,
        contratoAlumnoId: a.id,
        datos: d,
        quien: 'Carla',
        seguirSinInternet: () async => true,
      );
      expect(r, isA<Entregada>(), reason: '${a.nombreAlumno} ${d.parte}');
    }

    setUp(() async {
      nube = NubeDeEntregas();
      reloj = RelojDeLaEntrega(DateTime.utc(2026, 11, 30, 12, 40));
      pc = equipo('pc-jefe');
      tablet = equipo('pc-carla');
      // Como en la Técnica: la primera sin número, la segunda con "6" por
      // "106", la tercera sin número y la última con las pulseras primero y
      // las generales cargadas tarde.
      for (final a in [_ceibo, _ulmo, _cina]) {
        await entregar(tablet, a, _pulseras());
        await entregar(
          tablet,
          a,
          _generales(a == _ulmo ? const [TramoTalonario(6, 10)] : const []),
        );
      }
      await entregar(tablet, _tala, _pulseras());
      await entregar(tablet, _tala, _generales());
      pc.bajar();
    });

    Future<ResultadoDeLosNumeros> corregir(
      List<GeneralesEntregadas> vistas,
      List<List<TramoTalonario>> nuevos, {
      bool esJefe = true,
    }) =>
        EntregarParte(pc).corregirNumeros(
          eventoId: _evento,
          vistas: vistas,
          nuevos: nuevos,
          quien: 'Jefe',
          esJefe: esJefe,
        );

    test('la lista va de la primera a la última, y la tarde se pone en su lugar', () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      expect([for (final e in lista) e.familia],
          ['CEIBO, ANA', 'ULMO, CELIA', 'CINA CINA, CARLOS', 'TALA, ROSA']);
      expect(lista[1].tramos, const [TramoTalonario(6, 10)]);
      final orden = [lista[0], lista[1], lista[3], lista[2]];
      final r = NumerosDeLasGenerales.recalcular(orden, desde: 101);
      expect(r.proximo, 121);

      final hecho = await corregir(orden, r.tramos);
      expect(hecho, isA<NumerosGuardados>());
      expect((hecho as NumerosGuardados).cambiadas, 4);
      expect(hecho.subio, isTrue);

      // En la otra PC, después de bajar.
      tablet.bajar();
      final enLaTablet = await EntregarParte(tablet).generalesEntregadas(_evento);
      final porFamilia = {for (final e in enLaTablet) e.familia: e.tramos};
      expect(porFamilia['CEIBO, ANA'], const [TramoTalonario(101, 105)]);
      expect(porFamilia['ULMO, CELIA'], const [TramoTalonario(106, 110)]);
      expect(porFamilia['TALA, ROSA'], const [TramoTalonario(111, 115)]);
      expect(porFamilia['CINA CINA, CARLOS'], const [TramoTalonario(116, 120)]);

      // Solo se agregaron renglones: los de antes siguen como estaban.
      expect(nube.renglones.values.where((r) => r.esCorreccionDeNumeros), hasLength(4));
      final original = nube.renglones.values
          .where((r) => r.contratoAlumnoId == _ulmo.id && r.esEntrega && r.parte == ParteEntrega.generales)
          .single;
      expect(original.tramos, const [TramoTalonario(6, 10)]);

      // La fila completa (la leen el plano, la planilla vieja y una 6.9.x),
      // con los números nuevos y la misma hora de entrega.
      final fila = nube.retiros[_ulmo.id]!;
      expect(fila.tramos, const [TramoTalonario(106, 110)]);
      final estado = EstadoDeLaEntrega.deAlumno(
        _ulmo,
        retiro: fila,
        renglones: nube.renglonesDe(_ulmo.id),
      );
      expect(estado.todoEntregado, isTrue);
      expect(estado.generales.deLaFila, isFalse, reason: 'la fila sigue siendo el reflejo');
    });

    test('después, ENTREGAR no deja repetir un número corregido', () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      final r = NumerosDeLasGenerales.recalcular(lista, desde: 101);
      expect(await corregir(lista, r.tramos), isA<NumerosGuardados>());
      tablet.bajar();
      final otra = await EntregarParte(tablet).entregar(
        eventoId: _evento,
        contratoAlumnoId: _nuevo.id,
        datos: _generales(const [TramoTalonario(118, 122)]),
        quien: 'Carla',
        seguirSinInternet: () async => true,
      );
      expect(otra, isA<CambioAlgo>());
      expect((otra as CambioAlgo).motivo, contains('El 118 ya se le dio'));
    });

    test('anulada y vuelta a entregar, la corrección vieja no vale', () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      final r = NumerosDeLasGenerales.recalcular(lista, desde: 101);
      expect(await corregir(lista, r.tramos), isA<NumerosGuardados>());
      tablet.bajar();
      final anulada = await EntregarParte(tablet).anularParte(
        eventoId: _evento,
        contratoAlumnoId: _ulmo.id,
        partes: {ParteEntrega.generales},
        motivo: 'se devolvieron',
        quien: 'Jefe',
        esJefe: true,
      );
      expect(anulada, isA<Anulada>());
      await entregar(tablet, _ulmo, _generales());
      final e = EstadoDeLaEntrega.deAlumno(
        _ulmo,
        retiro: tablet.retiros[_ulmo.id],
        renglones: tablet.renglonesDe(_ulmo.id),
      ).generales;
      expect(e.tramos, isEmpty);
    });

    test('sin modo jefe o sin internet no guarda nada', () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      final r = NumerosDeLasGenerales.recalcular(lista, desde: 101);
      final antes = nube.renglones.length;
      expect(await corregir(lista, r.tramos, esJefe: false), isA<NoSeCorrigieron>());
      pc.hayInternet = false;
      final sin = await corregir(lista, r.tramos);
      expect((sin as NoSeCorrigieron).motivo, contains('internet'));
      expect(nube.renglones.length, antes);
      expect(pc.colaDeRenglones, isEmpty);
    });

    test('si mientras se miraba otro equipo entregó, no guarda y pide abrirla de nuevo',
        () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      await entregar(tablet, _nuevo, _pulseras());
      await entregar(tablet, _nuevo, _generales());
      final r = NumerosDeLasGenerales.recalcular(lista, desde: 101);
      final antes = nube.renglones.length;
      final hecho = await corregir(lista, r.tramos);
      expect((hecho as NoSeCorrigieron).motivo, contains('volvé a abrirla'));
      expect(nube.renglones.length, antes);
    });

    test('dos con el mismo número no se guardan', () async {
      final lista = await EntregarParte(pc).generalesEntregadas(_evento);
      final nuevos = [
        for (var i = 0; i < lista.length; i++) [TramoTalonario(101 + i, 105 + i)],
      ];
      final hecho = await corregir(lista, nuevos);
      expect(hecho, isA<NoSeCorrigieron>());
      expect(nube.renglones.values.where((r) => r.esCorreccionDeNumeros), isEmpty);
    });
  });
}
