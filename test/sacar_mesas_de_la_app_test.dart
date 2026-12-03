// El que guarda SACAR (6.9.13), con todo en memoria: solo en modo jefe, con
// internet, con lo último bajado y si la cuenta da lo mismo que se mostró.
// Los nombres son inventados.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/services/sacar_mesas.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas_de_la_app.dart';
import 'package:arguello_events/models/devolucion.dart';

import 'helpers/sacar_en_memoria.dart';

const _evento = eventoDeSacar;
Map<String, dynamic> _pago(String id, double monto, String cuando, String caja) =>
    pagoDeSacar(id, 'Mesa Extra (1/2)', monto, cuando, caja);
final _ficha = fichaDeSacar;

void main() {
  late PuertosDeSacarEnMemoria p;
  late SacarMesasDeLaApp app;

  setUp(() {
    p = PuertosDeSacarEnMemoria();
    app = SacarMesasDeLaApp(p, reloj: () => DateTime.utc(2026, 12, 3, 21, 42));
  });

  Future<ResultadoDeSacar> devolverLaMesa({bool esJefe = true, String motivo = 'Vienen con menos gente'}) async {
    final mostrado = SacarMesas.sacarAdicional(await app.leer(p.laFicha), 1);
    return app.hacer(
      esJefe: esJefe,
      contratoId: 'lapacho',
      mostrado: mostrado,
      calcular: (c) => SacarMesas.sacarAdicional(c, 1),
      medio: 'Efectivo',
      motivo: motivo,
      quien: 'Jefe',
      fiesta: 'ESCUELA 25 DE MAYO · fiesta 13/12/2026',
    );
  }

  test('saca la mesa 12 y devuelve: guarda una vez, con la ficha sin el N° de '
      'mesa, el renglón del HISTORIAL sin plata, y arma el comprobante', () async {
    final r = await devolverLaMesa();
    expect(r.hecho, isTrue, reason: r.problema);
    expect(r.acto, 'acto1');
    expect(r.texto,
        r'Se sacó la mesa 12 y se devolvieron $ 70.000 (efectivo), cada pedazo de '
        'la caja donde entró.');
    expect(p.bajadas, 1);
    expect(p.despuesLlamado, 1);
    final g = p.guardados.single;
    expect(g.datos!.containsKey('numero_mesa'), isFalse);
    expect(g.datos!['mesa_extra_cantidad'], 0);
    expect(g.movimiento!.antes, {'lapacho': '10, 12'});
    expect(g.movimiento!.despues, {'lapacho': '10'});
    expect(g.movimiento!.motivo, SacarMesasDeLaApp.motivoMesaDevuelta);
    expect(g.movimiento!.motivo, isNot(contains(r'$')));
    final c = r.comprobante!;
    expect(c.familia, 'LAPACHO, SOFÍA');
    expect(c.queSeSaco, 'la mesa adicional 12');
    expect([for (final x in c.pedazos) x.caja],
        ['la caja del 10/11 (jefe)', 'la caja del 10/10 (Maxi)']);
    expect(c.total, 70000);
    expect(c.motivo, 'Vienen con menos gente');
  });

  test('sin modo jefe, sin internet, con mesas de la otra PC sin bajar o si no '
      'baja lo último: no guarda nada', () async {
    expect((await devolverLaMesa(esJefe: false)).problema,
        SacarMesasDeLaApp.soloEnModoJefe);
    p.otraPc = null;
    expect((await devolverLaMesa()).problema, SacarMesasDeLaApp.sinInternet);
    p.otraPc = 2;
    expect((await devolverLaMesa()).problema, contains('La otra PC cambió mesas'));
    p.otraPc = 0;
    p.baja = false;
    expect((await devolverLaMesa()).problema, SacarMesasDeLaApp.sinInternet);
    expect(p.guardados, isEmpty);
    expect(p.despuesLlamado, 0);
  });

  test('sin motivo no se devuelve', () async {
    expect((await devolverLaMesa(motivo: 'corto')).problema,
        contains('8 letras'));
    expect(p.guardados, isEmpty);
  });

  test('si la otra PC devolvió o cobró algo mientras se confirmaba, no guarda: '
      'la ficha cambió', () async {
    p.alBajar = () => p
      ..losPagos.add({
        ..._pago('neg', -35000, '2026-11-10T15:00:00Z', 'B'),
        'concepto': 'Devolución Mesa Extra',
      })
      ..lasDevoluciones.add(Devolucion(
          id: 'otra',
          acto: 'otro',
          eventoId: _evento,
          contratoAlumnoId: 'lapacho',
          que: Devolucion.queMesa,
          monto: 35000,
          montoGross: 35000,
          pagoId: 'm2',
          renglonId: 'neg',
          createdAt: DateTime.utc(2026, 12, 3),
          updatedAt: DateTime.utc(2026, 12, 3),
        ));
    expect((await devolverLaMesa()).problema, SacarMesasDeLaApp.cambioEnLaOtraPc);
    expect(p.guardados, isEmpty);
  });

  test('un número de más: solo el N° de mesa, sin ficha ni comprobante', () async {
    p.laFicha = _ficha(numero: '10, 12, 15');
    final mostrado = SacarMesas.sacarNumeroDeMas(await app.leer(p.laFicha), 15);
    final r = await app.hacer(
      esJefe: true,
      contratoId: 'lapacho',
      mostrado: mostrado,
      calcular: (c) => SacarMesas.sacarNumeroDeMas(c, 15),
      medio: 'Efectivo',
      motivo: '',
      quien: 'Jefe',
      fiesta: 'ESCUELA 25 DE MAYO',
    );
    expect(r.hecho, isTrue, reason: r.problema);
    expect(r.acto, isNull);
    expect(r.comprobante, isNull);
    expect(r.texto, 'Se sacó el número 15.');
    final g = p.guardados.single;
    expect(g.datos, isNull);
    expect(g.movimiento!.despues, {'lapacho': '10, 12'});
    expect(g.movimiento!.motivo, SacarMesasDeLaApp.motivoNumeroDeMas);
  });

  test('de la caja abierta de otra PC no se devuelve: que la cierren primero',
      () async {
    p.cajas['B'] = (cerradaAt: null, deEstaPc: false);
    final r = await devolverLaMesa();
    expect(r.problema, contains('sigue abierta en otra PC'));
    expect(r.problema, contains('la caja del 10/11 (jefe)'));
    expect(p.guardados, isEmpty);
  });

  test('de la caja abierta de esta PC sí, a la hora de ahora; de una cerrada, '
      'siempre después de su cierre aunque el reloj esté atrasado', () async {
    p.cajas['B'] = (cerradaAt: null, deEstaPc: true);
    // La caja A cerró "en el futuro" para el reloj de esta PC.
    p.cajas['A'] = (cerradaAt: DateTime.utc(2026, 12, 3, 22, 0), deEstaPc: false);
    final r = await devolverLaMesa();
    expect(r.hecho, isTrue, reason: r.problema);
    final horas = p.horasGuardadas.single;
    expect(horas.containsKey('B'), isFalse, reason: 'abierta: la hora de ahora');
    expect(horas['A'], DateTime.utc(2026, 12, 3, 22, 0, 1));
  });
}

