// La entrega por excepción, con el PIN del jefe (2-dic-2026,
// `docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`): la regla pura, el camino que
// guarda (`EntregarParte` con la autorización), la fila "saldada" después de un
// cobro, el detalle de la marca y quién escribe la tabla.
//
// Las familias son las de `EntregaEnMemoria`: PÉREZ debe su mesa adicional
// ($ 70.000), LÓPEZ está al día, GÓMEZ ya retiró.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/repositories/entrega_por_excepcion_de_la_app.dart';
import 'package:arguello_events/features/eventos/services/entrega_por_excepcion.dart';
import 'package:arguello_events/features/eventos/services/entregar_parte.dart';
import 'package:arguello_events/features/eventos/services/retiro_entradas.dart';
import 'package:arguello_events/features/eventos/widgets/marca_de_excepcion.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';
import 'package:arguello_events/models/excepcion_de_entrega.dart';

import 'helpers/entrega_en_memoria.dart';

const _perez = EntregaEnMemoria.idPerez;
const _lopez = EntregaEnMemoria.idLopez;

DatosDeLaParte _pulseras(int cantidad) => DatosDeLaParte(
      parte: ParteEntrega.pulseras,
      cantidad: cantidad,
      parentesco: ParentescoRetiro.madre,
      nombre: 'MADRE, UNA',
      escribioEnPlanilla: true,
    );

AutorizacionDeExcepcion _aut(
  String alumno,
  double deuda, {
  String autorizo = ExcepcionDeEntrega.kConElPin,
  String? obs = 'paga el lunes',
}) =>
    AutorizacionDeExcepcion(
      contratoAlumnoId: alumno,
      deuda: deuda,
      autorizo: autorizo,
      observacion: obs,
      cuando: DateTime.utc(2026, 12, 2, 0, 40),
    );

DeudaAlumno _deuda(double saldo, {double mora = 0}) =>
    DeudaAlumno(saldoFicha: saldo, saldoPagos: saldo, mora: mora);

ExcepcionDeEntrega _autorizada(
  String alumno,
  DateTime hora, {
  double deuda = 70000,
  ParteEntrega parte = ParteEntrega.pulseras,
}) =>
    ExcepcionDeEntrega.autorizada(
      contratoAlumnoId: alumno,
      eventoId: idFiestaEntrega,
      entregaId: 'r-$alumno-${hora.millisecondsSinceEpoch}',
      parte: parte,
      deuda: deuda,
      autorizo: ExcepcionDeEntrega.kConElPin,
      observacion: 'paga el lunes',
      hechoPor: 'Carla',
      deviceId: 'tablet-1',
      ahora: hora,
    );

ExcepcionDeEntrega _saldada(String alumno, DateTime hora) => ExcepcionDeEntrega.saldada(
      contratoAlumnoId: alumno,
      eventoId: idFiestaEntrega,
      deudaAntes: 70000,
      hechoPor: 'Maxi',
      deviceId: 'pc-1',
      ahora: hora,
    );

String _codigo(String ruta) => File(ruta)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('la regla', () {
    final e = EntregaEnMemoria();
    ContratoAlumno alumno(String id) => e.contratos.alumnos.firstWhere((a) => a.id == id);

    test('se puede solo si lo único que frena es la deuda', () {
      final perez = alumno(_perez);
      expect(EntregarPorExcepcion.sePuede(perez, _deuda(70000)), isTrue);
      expect(EntregarPorExcepcion.porQueNo(perez, _deuda(70000)), isNull);
      // Al día: no hay excepción que pedir.
      expect(EntregarPorExcepcion.sePuede(perez, _deuda(0)), isFalse);
      // La ficha y los pagos no coinciden: lo revisa el jefe.
      const noCoincide = DeudaAlumno(saldoFicha: 70000, saldoPagos: 0, mora: 0);
      expect(EntregarPorExcepcion.sePuede(perez, noCoincide), isFalse);
      // Sin mesa: debe (eso frena primero), pero por excepción tampoco.
      final sinMesa = perez.copyWith(numeroMesa: '');
      expect(RetiroEntradas.bloqueo(sinMesa, _deuda(70000)), BloqueoRetiro.debe);
      expect(EntregarPorExcepcion.sePuede(sinMesa, _deuda(70000)), isFalse);
      expect(EntregarPorExcepcion.porQueNo(sinMesa, _deuda(70000)),
          'Por excepción tampoco: no tiene mesa asignada. Pedile al jefe que lo revise.');
    });

    test('la autorización vale para esa familia y esa deuda, al centavo', () {
      final a = _aut(_perez, 70000);
      expect(EntregarPorExcepcion.sigueValiendo(a, alumnoId: _perez, deuda: _deuda(70000)), isTrue);
      expect(EntregarPorExcepcion.sigueValiendo(a, alumnoId: _lopez, deuda: _deuda(70000)), isFalse);
      expect(EntregarPorExcepcion.sigueValiendo(a, alumnoId: _perez, deuda: _deuda(40000)), isFalse);
      expect(
        EntregarPorExcepcion.sigueValiendo(a, alumnoId: _perez, deuda: _deuda(70000, mora: 1)),
        isFalse,
        reason: 'le subió la mora: se pide de nuevo',
      );
      expect(EntregarPorExcepcion.sigueValiendo(null, alumnoId: _perez, deuda: _deuda(70000)),
          isFalse);
    });

    test('sin autorizaciones no hay marca; debiendo, ámbar; sin deber, verde', () {
      final t = DateTime.utc(2026, 12, 2, 1);
      expect(EntregarPorExcepcion.estadoDe(const [], deuda: _deuda(70000)).hay, isFalse);
      // Una "saldada" sola (sin autorización) no es nada.
      expect(EntregarPorExcepcion.estadoDe([_saldada(_perez, t)], deuda: _deuda(0)).hay, isFalse);

      final pendiente = EntregarPorExcepcion.estadoDe([_autorizada(_perez, t)], deuda: _deuda(70000));
      expect(pendiente.estado, EstadoDeExcepcion.pendiente);
      expect(pendiente.debeHoy, 70000);
      expect(textoDeExcepcion(pendiente), r'⚠ Excepción · debe $ 70.000');

      // Pagó en otro equipo (sin la fila "saldada"): verde igual, sin quién.
      final sinFila = EntregarPorExcepcion.estadoDe([_autorizada(_perez, t)], deuda: _deuda(0));
      expect(sinFila.estado, EstadoDeExcepcion.saldada);
      expect(sinFila.saldada, isNull);
      expect(textoDeExcepcion(sinFila), '✓ Excepción saldada');

      // Con la fila "saldada" después: quién cobró.
      final conFila = EntregarPorExcepcion.estadoDe(
        [_saldada(_perez, t.add(const Duration(days: 1))), _autorizada(_perez, t)],
        deuda: _deuda(0),
      );
      expect(conFila.saldada?.hechoPor, 'Maxi');

      // Se anuló el pago: vuelve sola a ámbar, aunque la fila "saldada" quede.
      final anulado = EntregarPorExcepcion.estadoDe(
        [_autorizada(_perez, t), _saldada(_perez, t.add(const Duration(days: 1)))],
        deuda: _deuda(70000),
      );
      expect(anulado.estado, EstadoDeExcepcion.pendiente);
      expect(anulado.saldada, isNull);

      // Sin la cuenta: pendiente (no se dice verde sin saberlo).
      expect(EntregarPorExcepcion.estadoDe([_autorizada(_perez, t)]).estado,
          EstadoDeExcepcion.pendiente);
    });

    test('la "saldada" se anota una vez, y solo si ya no debe', () {
      final t = DateTime.utc(2026, 12, 2, 1);
      final aut = _autorizada(_perez, t);
      expect(EntregarPorExcepcion.hayQueAnotarSaldada([aut], deuda: _deuda(70000)), isFalse);
      expect(EntregarPorExcepcion.hayQueAnotarSaldada([aut], deuda: _deuda(0)), isTrue);
      expect(
        EntregarPorExcepcion.hayQueAnotarSaldada(
          [aut, _saldada(_perez, t.add(const Duration(hours: 1)))],
          deuda: _deuda(0),
        ),
        isFalse,
      );
      // Una "saldada" de antes de una autorización nueva no cuenta.
      expect(
        EntregarPorExcepcion.hayQueAnotarSaldada(
          [
            _saldada(_perez, t),
            _autorizada(_perez, t.add(const Duration(days: 2))),
          ],
          deuda: _deuda(0),
        ),
        isTrue,
      );
      expect(EntregarPorExcepcion.hayQueAnotarSaldada(const [], deuda: _deuda(0)), isFalse);
    });

    test('la fila guarda centavos enteros y la observación limpia', () {
      expect(ExcepcionDeEntrega.aCentavos(33333.33), 3333333);
      expect(ExcepcionDeEntrega.aCentavos(-5), 0);
      expect(ExcepcionDeEntrega.observacionLimpia('   '), isNull);
      expect(ExcepcionDeEntrega.observacionLimpia('  paga   el\nlunes '), 'paga el lunes');
      expect(ExcepcionDeEntrega.observacionLimpia('x' * 500)!.length,
          ExcepcionDeEntrega.kLargoDeLaObservacion);
      final f = _autorizada(_perez, DateTime.utc(2026, 12, 2, 1));
      expect(ExcepcionDeEntrega.fromMap(f.toMap()).toMap(), f.toMap());
      // Una acción que esta versión no conoce no es una autorización.
      final rara = ExcepcionDeEntrega.fromMap({...f.toMap(), 'accion': 'otra'});
      expect(rara.esAutorizada, isFalse);
      expect(EntregarPorExcepcion.estadoDe([rara], deuda: _deuda(70000)).hay, isFalse);
    });

    test('el detalle de la marca', () {
      final t = DateTime.utc(2026, 12, 3, 0, 40); // 02/12 21:40 en Argentina
      final pend = EntregarPorExcepcion.estadoDe([_autorizada(_perez, t)], deuda: _deuda(70000));
      expect(renglonesDelDetalle(pend), [
        ('Autorizó', 'el jefe, con su PIN'),
        ('Cuándo', '02/12/2026 21:40 hs'),
        ('Entregó', 'Carla'),
        ('Qué se llevó', 'pulseras VIP con cena'),
        ('Debía al entregar', r'$ 70.000'),
        ('Debe hoy', r'$ 70.000'),
        ('Observación', 'paga el lunes'),
      ]);
      final saldada = EntregarPorExcepcion.estadoDe(
        [_autorizada(_perez, t), _saldada(_perez, DateTime.utc(2026, 12, 5, 13, 15))],
        deuda: _deuda(0),
      );
      expect(renglonesDelDetalle(saldada), contains(('Saldó', 'cobró Maxi el 05/12/2026 10:15 hs')));
      expect(renglonesDelDetalle(saldada).map((r) => r.$1), isNot(contains('Debe hoy')));
    });
  });

  group('EntregarParte con la autorización', () {
    Future<ResultadoDeLaEntrega> entregar(
      EntregaEnMemoria e,
      String alumno, {
      AutorizacionDeExcepcion? aut,
      int cantidad = 1,
    }) =>
        EntregarParte(PuertosEnMemoria(e)).entregar(
          eventoId: idFiestaEntrega,
          contratoAlumnoId: alumno,
          datos: _pulseras(cantidad),
          quien: 'Carla',
          seguirSinInternet: () async => true,
          excepcion: aut,
        );

    test('sin la autorización, quien debe no se lleva nada (como siempre)', () async {
      final e = EntregaEnMemoria();
      final r = await entregar(e, _perez);
      expect(r, isA<CambioAlgo>());
      expect(e.partes.renglones, isEmpty);
      expect(e.excepciones.filas, isEmpty);
    });

    test('con la autorización se entrega, y en la misma tanda queda anotada', () async {
      final e = EntregaEnMemoria();
      final r = await entregar(e, _perez, aut: _aut(_perez, 70000));
      expect(r, isA<Entregada>());
      final entregada = r as Entregada;
      expect(e.partes.renglones, hasLength(1));
      final fila = e.excepciones.filas.single;
      expect(entregada.porExcepcion?.id, fila.id);
      expect(fila.esAutorizada, isTrue);
      expect(fila.entregaId, e.partes.renglones.single.id);
      expect(fila.parte, ParteEntrega.pulseras);
      expect(fila.deudaCentavos, 7000000);
      expect(fila.autorizo, ExcepcionDeEntrega.kConElPin);
      expect(fila.observacion, 'paga el lunes');
      expect(fila.hechoPor, 'Carla');
      expect(fila.eventoId, idFiestaEntrega);
      // La entrega en sí es un renglón común.
      expect(e.partes.renglones.single.esEntrega, isTrue);
    });

    test('si lo que debe cambió desde que el jefe lo autorizó, no se guarda nada', () async {
      final e = EntregaEnMemoria();
      final r = await entregar(e, _perez, aut: _aut(_perez, 50000));
      expect((r as CambioAlgo).motivo, contains('hay que volver a pedir el PIN del jefe'));
      expect(e.partes.renglones, isEmpty);
      expect(e.excepciones.filas, isEmpty);
    });

    test('la autorización de otra familia no sirve', () async {
      final e = EntregaEnMemoria();
      final r = await entregar(e, _perez, aut: _aut(_lopez, 70000));
      expect(r, isA<CambioAlgo>());
      expect(e.partes.renglones, isEmpty);
    });

    test('debiendo y sin mesa: tampoco por excepción', () async {
      final e = EntregaEnMemoria();
      final i = e.contratos.alumnos.indexWhere((a) => a.id == _perez);
      e.contratos.alumnos[i] = e.contratos.alumnos[i].copyWith(numeroMesa: '');
      final r = await entregar(e, _perez, aut: _aut(_perez, 70000));
      expect((r as CambioAlgo).motivo, contains('Por excepción tampoco'));
      expect(e.partes.renglones, isEmpty);
      expect(e.excepciones.filas, isEmpty);
    });

    test('si al guardar ya pagó todo, es una entrega común: sin fila', () async {
      final e = EntregaEnMemoria();
      e.cobrar(_perez, 70000);
      final r = await entregar(e, _perez, aut: _aut(_perez, 70000));
      expect(r, isA<Entregada>());
      expect((r as Entregada).porExcepcion, isNull);
      expect(e.partes.renglones, hasLength(1));
      expect(e.excepciones.filas, isEmpty);
    });

    test('la otra parte en la misma visita: otra fila, atada a su renglón', () async {
      final e = EntregaEnMemoria();
      final aut = _aut(_perez, 70000);
      await entregar(e, _perez, aut: aut);
      final cuenta = e.estadoDe(_perez).generales.leToca;
      final r = await EntregarParte(PuertosEnMemoria(e)).entregar(
        eventoId: idFiestaEntrega,
        contratoAlumnoId: _perez,
        datos: DatosDeLaParte(
          parte: ParteEntrega.generales,
          cantidad: cuenta,
          parentesco: ParentescoRetiro.padre,
          nombre: 'PADRE, UNO',
          escribioEnPlanilla: true,
        ),
        quien: 'Carla',
        seguirSinInternet: () async => true,
        excepcion: aut,
      );
      expect(r, isA<Entregada>());
      expect((r as Entregada).todoEntregado, isTrue);
      expect(e.excepciones.filas, hasLength(2));
      expect({for (final f in e.excepciones.filas) f.entregaId},
          {for (final x in e.partes.renglones) x.id});
    });
  });

  group('la fila "saldada" después de un cobro', () {
    ExcepcionesDeLaApp app(EntregaEnMemoria e) => ExcepcionesDeLaApp(
          contratos: e.contratos,
          excepciones: e.excepciones,
          equipo: () => 'pc-1',
          ahora: () => DateTime.utc(2026, 12, 5, 13),
        );

    test('sin excepción no lee nada ni anota nada', () async {
      final e = EntregaEnMemoria();
      expect(await app(e).anotarSiSeSaldo(contratoAlumnoId: _lopez, quien: 'Maxi'), isFalse);
      expect(e.excepciones.filas, isEmpty);
    });

    test('debiendo todavía, no; pagado todo, una vez, con quién cobró', () async {
      final e = EntregaEnMemoria();
      await e.excepciones.agregar([_autorizada(_perez, DateTime.utc(2026, 12, 3))]);
      e.cobrar(_perez, 30000);
      expect(await app(e).anotarSiSeSaldo(contratoAlumnoId: _perez, quien: 'Maxi'), isFalse);
      e.cobrar(_perez, 40000);
      expect(await app(e).anotarSiSeSaldo(contratoAlumnoId: _perez, quien: 'Maxi'), isTrue);
      final s = e.excepciones.filas.last;
      expect(s.esSaldada, isTrue);
      expect(s.hechoPor, 'Maxi');
      expect(s.deviceId, 'pc-1');
      expect(s.deudaCentavos, 7000000, reason: 'lo que debía al entregar');
      // Otra vez: ya está.
      expect(await app(e).anotarSiSeSaldo(contratoAlumnoId: _perez, quien: 'Maxi'), isFalse);
      expect(e.excepciones.filas.where((f) => f.esSaldada), hasLength(1));
    });

    test('con la hora del equipo atrasada, igual queda después de la autorización', () async {
      final e = EntregaEnMemoria();
      final aut = _autorizada(_perez, DateTime.utc(2026, 12, 9));
      await e.excepciones.agregar([aut]);
      e.cobrar(_perez, 70000);
      await app(e).anotarSiSeSaldo(contratoAlumnoId: _perez, quien: 'Maxi');
      final s = e.excepciones.filas.last;
      expect(s.createdAt.isAfter(aut.createdAt), isTrue);
      expect(
        EntregarPorExcepcion.estadoDe(e.excepciones.filas, deuda: _deuda(0)).saldada?.id,
        s.id,
      );
    });
  });

  group('quién escribe y quién lo usa', () {
    test('la tabla la escriben solo la entrega y el paso del cobro', () {
      final escriben = <String>{};
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final c = _codigo(f.path);
        final escribe = RegExp(r"(insert|update|delete|upsert)\s*\(\s*'entregas_por_excepcion'")
                .hasMatch(c) ||
            RegExp(r'\b_?excepciones\s*\.\s*(agregar|agregarEn)\s*\(').hasMatch(c) ||
            RegExp(r'entregasPorExcepcionRepositoryProvider\s*\)\s*\.\s*(agregar|agregarEn)\s*\(')
                .hasMatch(c);
        if (escribe) escriben.add(f.path.replaceAll('\\', '/'));
      }
      expect(escriben, {
        'lib/features/eventos/repositories/entregar_parte_de_la_app.dart',
        'lib/features/eventos/repositories/entrega_por_excepcion_de_la_app.dart',
      });
    });

    test('el repositorio solo agrega: nunca borra ni cambia una fila', () {
      final c = _codigo('lib/features/eventos/repositories/entregas_por_excepcion_repository.dart');
      expect(c, isNot(matches(RegExp(r'\.(delete|rawDelete|update|rawUpdate)\('))));
      expect(c, contains('SyncQueue.enqueue('));
    });

    test('el cobro anota la "saldada" antes de subir, con lo leído antes de esperar', () {
      final c = _codigo('lib/features/eventos/detalle_evento_masivo_screen.dart');
      final paso = c.indexOf("'la entrega por excepción'");
      final subida = c.indexOf("'la subida a la nube'");
      expect(paso, greaterThan(0));
      expect(paso, lessThan(subida));
      final leido = c.indexOf('ref.read(excepcionesDeLaAppProvider)');
      expect(leido, greaterThan(0));
      expect(leido, lessThan(paso));
    });

    test('VENDER entrega solo por su _entregar de siempre', () {
      final c = _codigo('lib/features/entradas/widgets/vender_entradas_screen.dart');
      expect(RegExp(r'\.entregar\(').allMatches(c), hasLength(1));
      expect(c, contains('excepcion: aut'));
    });

    test('la grilla y VENDER muestran la misma marca', () {
      expect(_codigo('lib/features/eventos/detalle_evento_masivo_screen.dart'),
          contains('MarcaDeExcepcion('));
      expect(_codigo('lib/features/entradas/widgets/vender_lista.dart'),
          contains('MarcaDeExcepcion('));
      expect(_codigo('lib/features/entradas/widgets/vender_entradas_screen.dart'),
          contains('MarcaDeExcepcion('));
    });
  });
}
