import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/tele/toma_la_lista.dart';

/// **La Tele 2 toma la lista sola** (29-nov-2026): la regla, sin pantalla ni red.
void main() {
  final t0 = DateTime(2026, 12, 5, 0, 30);

  test('nunca se conectó a la Tele 1, o está conectada: no corresponde', () {
    expect(TomaLaLista.falta(estuvoConectada: false, conectada: false, sinLaTele1Desde: t0, ahora: t0.add(const Duration(hours: 1))), isNull,
        reason: 'una Tele 2 que recién arranca no se adelanta');
    expect(TomaLaLista.falta(estuvoConectada: true, conectada: true, sinLaTele1Desde: t0, ahora: t0), isNull);
    expect(TomaLaLista.falta(estuvoConectada: true, conectada: false, sinLaTele1Desde: null, ahora: t0), isNull);
  });

  test('sin la Tele 1: 3 minutos para que alguien la prenda, y después la toma', () {
    Duration? a(Duration d) => TomaLaLista.falta(estuvoConectada: true, conectada: false, sinLaTele1Desde: t0, ahora: t0.add(d));
    expect(TomaLaLista.espera, const Duration(minutes: 3));
    expect(a(Duration.zero), const Duration(minutes: 3));
    expect(a(const Duration(seconds: 19)), const Duration(minutes: 2, seconds: 41));
    expect(a(const Duration(minutes: 3)), Duration.zero);
    expect(a(const Duration(minutes: 10)), Duration.zero);
  });

  test('lo que dice la Tele 2', () {
    expect(TomaLaLista.reloj(const Duration(minutes: 2, seconds: 41)), '2:41');
    expect(TomaLaLista.reloj(const Duration(seconds: 5)), '0:05');
    expect(TomaLaLista.aviso(const Duration(minutes: 2, seconds: 41)), contains('en 2:41 esta tele toma la lista'));
    expect(TomaLaLista.aviso(const Duration(minutes: 2, seconds: 41)), contains('si prenden la Tele 1, todo vuelve solo'));
    expect(TomaLaLista.aviso(Duration.zero), contains('tomando la lista'));
  });
}
