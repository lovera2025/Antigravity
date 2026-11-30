// Cuándo se cierra sola una caja de entradas (6.9.10): como cobros, salvo la
// noche de su fiesta, que sigue hasta el mediodía siguiente (revisión del
// 30-nov: a las 00:00 la caja de la puerta se cerraba con la fiesta en marcha).
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/entradas/cuentas/caja_de_otro_dia.dart';

/// Una hora de Argentina (UTC−3), en UTC.
DateTime _ar(int mes, int dia, int hora, [int minuto = 0, int segundo = 0]) =>
    DateTime.utc(2026, mes, dia, hora + 3, minuto, segundo);

void main() {
  group('como cobros', () {
    test('la de ayer se cierra sola, sellada a las 23:59:59 de su día', () {
      expect(
        CajaDeOtroDia.sello(ultima: _ar(11, 30, 18), ahora: _ar(12, 1, 9)),
        _ar(11, 30, 23, 59, 59),
      );
    });

    test('la de hoy sigue abierta', () {
      expect(CajaDeOtroDia.sello(ultima: _ar(11, 30, 9), ahora: _ar(11, 30, 23, 59)), isNull);
    });

    test('una caja de una fiesta, con lo último días antes de la noche, se cierra como cobros',
        () {
      expect(
        CajaDeOtroDia.sello(
          ultima: _ar(12, 1, 15),
          ahora: _ar(12, 2, 9),
          noche: DateTime(2026, 12, 4),
        ),
        _ar(12, 1, 23, 59, 59),
      );
    });
  });

  group('la noche de la fiesta sigue hasta el mediodía siguiente', () {
    final noche = DateTime(2026, 12, 4);

    test('a las 00:10, con la última venta a las 23:50, la caja sigue', () {
      expect(CajaDeOtroDia.sello(ultima: _ar(12, 4, 23, 50), ahora: _ar(12, 5, 0, 10), noche: noche),
          isNull);
    });

    test('a las 11:59 sigue; a las 12:00 se cierra, sellada a las 23:59:59 de la noche', () {
      expect(CajaDeOtroDia.sello(ultima: _ar(12, 4, 23, 50), ahora: _ar(12, 5, 11, 59), noche: noche),
          isNull);
      expect(
        CajaDeOtroDia.sello(ultima: _ar(12, 4, 23, 50), ahora: _ar(12, 5, 12), noche: noche),
        _ar(12, 4, 23, 59, 59),
      );
    });

    test('con una venta pasada la medianoche, se sella al final de la noche, nunca antes de esa '
        'venta', () {
      expect(CajaDeOtroDia.sello(ultima: _ar(12, 5, 0, 30), ahora: _ar(12, 5, 9), noche: noche),
          isNull);
      final sello = CajaDeOtroDia.sello(ultima: _ar(12, 5, 0, 30), ahora: _ar(12, 5, 13), noche: noche)!;
      expect(sello, _ar(12, 5, 11, 59, 59));
      expect(sello.isAfter(_ar(12, 5, 0, 30)), isTrue);
    });

    test('pasado el mediodía, lo de la mañana siguiente ya no es de la noche: como cobros', () {
      expect(
        CajaDeOtroDia.sello(ultima: _ar(12, 5, 15), ahora: _ar(12, 6, 9), noche: noche),
        _ar(12, 5, 23, 59, 59),
      );
    });
  });
}
