// La cuenta de cuánto va la subida y sus palabras (6-dic-2026, pedido del usuario: "dice
// por subir y no sé si avanza o quedó trabado"). Subido es solo lo que la nube confirmó.
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/services/avance_de_la_subida.dart';

final _t0 = DateTime(2026, 12, 12, 23, 0);

AvanceDeLaSubida? _paso(
  AvanceDeLaSubida? antes, {
  required int quedan,
  required int confirmadas,
  bool internet = true,
  Duration despues = Duration.zero,
}) =>
    AvanceDeLaSubida.siguiente(
      antes,
      quedan: quedan,
      confirmadas: confirmadas,
      conInternet: internet,
      ahora: _t0.add(despues),
    );

void main() {
  group('la tanda', () {
    test('arranca con lo que había y sube con lo que confirma la nube', () {
      var a = _paso(null, quedan: 40, confirmadas: 100);
      expect(a!.subidas, 0);
      expect(a.total, 40);
      expect(a.porcentaje, 0);
      a = _paso(a, quedan: 28, confirmadas: 112, despues: const Duration(seconds: 10));
      expect(a!.subidas, 12);
      expect(a.total, 40);
      expect(a.porcentaje, 30);
    });

    test('crece si se suma algo mientras sube', () {
      var a = _paso(null, quedan: 10, confirmadas: 0);
      a = _paso(a, quedan: 13, confirmadas: 2);
      expect(a!.subidas, 2);
      expect(a.total, 15);
    });

    test('lo que salió de la cola sin que la nube lo confirme no cuenta como subido', () {
      var a = _paso(null, quedan: 10, confirmadas: 5);
      // Bajó a 7, pero la nube no confirmó nada.
      a = _paso(a, quedan: 7, confirmadas: 5);
      expect(a!.subidas, 0);
      expect(a.total, 7);
      expect(a.porcentaje, 0);
    });

    test('termina al llegar a cero, y la siguiente vuelve a empezar', () {
      var a = _paso(null, quedan: 3, confirmadas: 0);
      a = _paso(a, quedan: 0, confirmadas: 3);
      expect(a, isNull);
      a = _paso(a, quedan: 2, confirmadas: 3);
      expect(a!.subidas, 0);
      expect(a.total, 2);
    });

    test('el porcentaje nunca baja de 0 ni pasa de 100', () {
      for (var q = 1; q < 30; q++) {
        for (var c = 0; c < 30; c++) {
          final a = _paso(_paso(null, quedan: 10, confirmadas: 5), quedan: q, confirmadas: c);
          expect(a!.porcentaje, inInclusiveRange(0, 100));
          expect(a.subidas, greaterThanOrEqualTo(0));
        }
      }
    });
  });

  group('no avanza', () {
    test('3 minutos con internet sin ninguna confirmación', () {
      var a = _paso(null, quedan: 10, confirmadas: 0);
      a = _paso(a, quedan: 10, confirmadas: 0, despues: const Duration(minutes: 2, seconds: 59));
      expect(a!.noAvanza(_t0.add(const Duration(minutes: 2, seconds: 59))), isFalse);
      expect(a.noAvanza(_t0.add(const Duration(minutes: 3))), isTrue);
    });

    test('se mide desde la última confirmación', () {
      var a = _paso(null, quedan: 10, confirmadas: 0);
      a = _paso(a, quedan: 9, confirmadas: 1, despues: const Duration(minutes: 2));
      expect(a!.noAvanza(_t0.add(const Duration(minutes: 4))), isFalse);
      expect(a.noAvanza(_t0.add(const Duration(minutes: 5))), isTrue);
    });

    test('sin internet no corre el reloj, y al volver empieza de nuevo', () {
      var a = _paso(null, quedan: 10, confirmadas: 0);
      a = _paso(a, quedan: 10, confirmadas: 0, internet: false, despues: const Duration(hours: 2));
      expect(a!.noAvanza(_t0.add(const Duration(hours: 3))), isFalse, reason: 'esperando internet, no trabado');
      a = _paso(a, quedan: 10, confirmadas: 0, despues: const Duration(hours: 3));
      expect(a!.noAvanza(_t0.add(const Duration(hours: 3, minutes: 1))), isFalse,
          reason: 'recién volvió internet');
      expect(a.noAvanza(_t0.add(const Duration(hours: 3, minutes: 3))), isTrue);
    });
  });

  group('las palabras', () {
    PalabrasDeLaSubida p({
      int? quedan,
      AvanceDeLaSubida? avance,
      bool internet = true,
      bool noSePudo = false,
      String rechazadas = '',
      String? motivo,
      bool porLaCentral = false,
      DateTime? comprobadoA,
      Duration despues = Duration.zero,
    }) =>
        PalabrasDeLaSubida.de(
          quedan: quedan,
          avance: avance,
          conInternet: internet,
          ahora: _t0.add(despues),
          noSePudo: noSePudo,
          rechazadas: rechazadas,
          motivo: motivo,
          porLaCentral: porLaCentral,
          comprobadoA: comprobadoA,
        );

    test('subiendo, con el porcentaje', () {
      final a = _paso(_paso(null, quedan: 40, confirmadas: 0), quedan: 28, confirmadas: 12);
      final r = p(quedan: 28, avance: a);
      expect(r.texto, 'Subiendo 12 de 40 · 30 %');
      expect(r.tono, TonoDeLaSubida.avanza);
    });

    test('no avanza, en rojo, con la hora', () {
      final a = _paso(null, quedan: 28, confirmadas: 0);
      final r = p(quedan: 28, avance: a, despues: const Duration(minutes: 3));
      expect(r.texto, 'No avanza desde las 23:00 · quedan 28');
      expect(r.tono, TonoDeLaSubida.mal);
    });

    test('sin internet: esperando, no trabado', () {
      final r = p(quedan: 40, internet: false);
      expect(r.texto, 'Sin internet · 40 por subir: se suben cuando vuelva');
      expect(r.tono, TonoDeLaSubida.espera);
    });

    test('la nube no aceptó algo: se dice, con el motivo', () {
      final r = p(quedan: 3, rechazadas: '1 venta', motivo: 'hay que volver a entrar');
      expect(r.texto, 'La nube no aceptó 1 venta: hay que volver a entrar');
      expect(r.tono, TonoDeLaSubida.mal);
    });

    test('todo subido, comprobado con la nube, o por la central', () {
      expect(p(quedan: 0).texto, 'Todo subido');
      expect(p(quedan: 0, porLaCentral: true).texto, 'Todo subido · por la central');
      expect(p(quedan: 0, comprobadoA: DateTime(2026, 12, 12, 23, 41)).texto,
          'Todo subido · comprobado con la nube a las 23:41');
      expect(p(quedan: 0).tono, TonoDeLaSubida.bien);
      expect(p(quedan: 0, internet: false).texto, 'Sin internet · nada por subir');
      expect(p(quedan: 0, internet: false, porLaCentral: true).texto, 'Todo subido · por la central');
    });

    test('sin la cuenta nunca dice "Todo subido"', () {
      expect(p(quedan: null).texto, 'Contando lo que falta subir…');
      final r = p(quedan: 0, noSePudo: true);
      expect(r.texto, 'No se pudo contar lo que falta subir');
      expect(r.tono, TonoDeLaSubida.mal);
    });
  });
}
