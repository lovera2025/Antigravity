import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/recepcion/central/salto_a_la_tele_2.dart';

/// **La regla del salto a la Tele 2** (29-nov-2026), sin red.
void main() {
  final servidor = Uri.parse('http://192.168.0.10:8787/');
  final t0 = DateTime.utc(2026, 12, 5, 0, 30);

  test('solo una IPv4 sirve de respaldo (va dentro de un link)', () {
    expect(SaltoALaTele2.direccionValida('192.168.0.11'), '192.168.0.11');
    expect(SaltoALaTele2.direccionValida('::ffff:192.168.0.11'), '192.168.0.11');
    for (final mal in ['', 'tele2', '192.168.0', '192.168.0.300', '1.2.3.4/x', 'a.b.c.d', null, 5]) {
      expect(SaltoALaTele2.direccionValida(mal), isNull, reason: '$mal');
    }
  });

  test('sin respaldo, o con la Tele 1 recién cortada, siempre la Tele 1', () {
    final s = SaltoALaTele2();
    s.cortadaDesde = t0;
    expect(s.destino(servidor, t0.add(const Duration(minutes: 5))), servidor, reason: 'sin respaldo');
    s.respaldo = '192.168.0.11';
    for (var i = 0; i < 4; i++) {
      expect(s.destino(servidor, t0.add(const Duration(seconds: 19))), servidor);
    }
    expect(s.esperandoALaTele2(t0.add(const Duration(seconds: 19))), isFalse);
    s.cortadaDesde = null;
    expect(s.esperandoALaTele2(t0.add(const Duration(hours: 1))), isFalse, reason: 'conectado');
  });

  test('pasados 20 s: una vez la Tele 1 y otra la Tele 2; el 8787 en cada otra vuelta', () {
    final s = SaltoALaTele2(puertos: () => [8787, 8788, 8789])
      ..respaldo = '192.168.0.11'
      ..cortadaDesde = t0;
    final luego = t0.add(SaltoALaTele2.espera);
    expect(s.esperandoALaTele2(luego), isTrue);
    final vueltas = [for (var i = 0; i < 10; i++) s.destino(servidor, luego).toString()];
    expect(vueltas, [
      'http://192.168.0.10:8787/',
      'http://192.168.0.11:8787/',
      'http://192.168.0.10:8787/',
      'http://192.168.0.11:8788/',
      'http://192.168.0.10:8787/',
      'http://192.168.0.11:8787/',
      'http://192.168.0.10:8787/',
      'http://192.168.0.11:8789/',
      'http://192.168.0.10:8787/',
      'http://192.168.0.11:8787/',
    ]);
    // Con otro código en la Tele 2 no se la prueba más: solo la Tele 1.
    s.tele2Descartada = true;
    expect({for (var i = 0; i < 4; i++) s.destino(servidor, luego).host}, {'192.168.0.10'});
    expect(SaltoALaTele2.esOtraTele(Uri.parse(vueltas[1]), servidor), isTrue);
    expect(SaltoALaTele2.esOtraTele(Uri.parse(vueltas[0]), servidor), isFalse);
  });

  test('cada celular vuelve a su escuela: la Tele 1 pasa a "sin tele" y la 2 a la 1', () {
    expect(SaltoALaTele2.teleDespuesDelSalto(null), 2);
    expect(SaltoALaTele2.teleDespuesDelSalto(1), 2);
    expect(SaltoALaTele2.teleDespuesDelSalto(2), 1);
    expect(SaltoALaTele2.teleDespuesDelSalto(0), 0, reason: '"Las dos" sigue igual');
  });

  test('el link de la Tele 2 lleva lo necesario para seguir siendo el mismo puesto', () {
    final u = SaltoALaTele2.paginaDelCelular(
      Uri.parse('ws://192.168.0.11:8787/vivo?c=1&id=2'),
      codigo: '4821',
      nombre: 'Juli Pérez',
      celular: 'cel-1',
      tele: 1,
    );
    expect(u.scheme, 'http');
    expect(u.host, '192.168.0.11');
    expect(u.port, 8787);
    expect(u.path, '/');
    expect(u.queryParameters, {'c': '4821', 't': '2', 'p': 'Juli Pérez', 'id': 'cel-1', 'de_la_tele1': '1'});
    final l = SaltoALaTele2.paginaDelLocutor(Uri.parse('http://192.168.0.11:8787/'), codigo: '7391', celular: 'loc-1');
    expect(l.queryParameters, {'locutor': '7391', 'id': 'loc-1', 'de_la_tele1': '1'});
  });
}
