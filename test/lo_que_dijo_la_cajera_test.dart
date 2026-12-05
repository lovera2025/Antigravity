// El cierre de la cajera deja de ser a ciegas (5-dic-2026, después de la Técnica: las 4
// cajas se cerraron con $0 contado). "Deberías tener en efectivo $X y en transferencia $Y",
// SÍ, ESTÁ o NO, TENGO OTRA CANTIDAD, y la encargada ve en una línea lo que dijo.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/cierre_de_barra.dart';
import 'package:arguello_events/features/barra/cuentas/lo_que_dijo_la_cajera.dart';
import 'package:arguello_events/features/barra/cuentas/pedido_de_cierre.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/widgets/ok_del_cierre.dart';

void main() {
  // 20.000 de cambio + 7.000 en efectivo; 6.000 por transferencia.
  const cuentas = CierreDeBarra(
    cambioInicial: 20000,
    ventas: 3,
    anuladas: 0,
    mixtos: 0,
    efectivo: 7000,
    transferencia: 6000,
    efectivoAnulado: 0,
    transferenciaAnulada: 0,
  );

  group('lo que se guarda', () {
    test('SÍ, ESTÁ en la transferencia: la nota queda como la escribió', () {
      expect(LoQueDijoLaCajera.notaConLaTransferencia('Se rompió una botella'), 'Se rompió una botella');
      expect(LoQueDijoLaCajera.notaConLaTransferencia('  '), isNull);
      expect(LoQueDijoLaCajera.transferenciaQueTiene('Se rompió una botella'), isNull);
    });

    test('otra cantidad de transferencia va al final de la nota, se lee y se saca', () {
      final nota = LoQueDijoLaCajera.notaConLaTransferencia('Faltó un pago', transferenciaQueTiene: 1300000);
      expect(nota, r'Faltó un pago [Transferencia: tiene $ 1.300.000]');
      expect(LoQueDijoLaCajera.transferenciaQueTiene(nota), 1300000);
      expect(LoQueDijoLaCajera.sinLaMarca(nota), 'Faltó un pago');
      // Sola, sin nota escrita.
      final sola = LoQueDijoLaCajera.notaConLaTransferencia(null, transferenciaQueTiene: 5000);
      expect(LoQueDijoLaCajera.transferenciaQueTiene(sola), 5000);
      expect(LoQueDijoLaCajera.sinLaMarca(sola), isEmpty);
    });

    test('después del OK se le agrega quién aceptó, y la marca se sigue leyendo', () {
      final nota = PedidoDeCierre.notaConElOk(
        notaDeLaCajera: LoQueDijoLaCajera.notaConLaTransferencia(null, transferenciaQueTiene: 5000),
        acepto: 'Romi',
      );
      expect(LoQueDijoLaCajera.transferenciaQueTiene(nota), 5000);
      expect(LoQueDijoLaCajera.sinLaMarca(nota), contains('Aceptó: Romi'));
    });
  });

  group('lo que ve la encargada, en una línea', () {
    test('todo bien: "dice que tiene todo"', () {
      expect(LoQueDijoLaCajera.resumen(nombre: 'Tino', cuentas: cuentas, efectivoContado: 27000, nota: null),
          'Tino dice que tiene todo');
      expect(LoQueDijoLaCajera.hayDiferencia(cuentas: cuentas, efectivoContado: 27000, nota: null), isFalse);
    });

    test('menos efectivo', () {
      expect(LoQueDijoLaCajera.resumen(nombre: 'Tino', cuentas: cuentas, efectivoContado: 7000, nota: null),
          r'Tino tiene $ 20.000 menos en efectivo');
      expect(LoQueDijoLaCajera.hayDiferencia(cuentas: cuentas, efectivoContado: 7000, nota: null), isTrue);
    });

    test('menos efectivo y de más en transferencia', () {
      final nota = LoQueDijoLaCajera.notaConLaTransferencia(null, transferenciaQueTiene: 7000);
      expect(LoQueDijoLaCajera.resumen(nombre: 'Tino', cuentas: cuentas, efectivoContado: 26500, nota: nota),
          r'Tino tiene $ 500 menos en efectivo y $ 1.000 de más en transferencia');
    });

    test('sin nombre: "La cajera"', () {
      expect(LoQueDijoLaCajera.resumen(nombre: null, cuentas: cuentas, efectivoContado: 27000, nota: null),
          'La cajera dice que tiene todo');
    });

    testWidgets('el cartel del OK lo dice arriba, en rojo si algo no da', (tester) async {
      final caja = CajaBarra.abrir(
        eventoId: 'e0000000-0000-4000-8000-000000000001',
        operadorNombre: 'Tino',
        numeroCaja: 2,
        sede: 'Barra 1',
        ahora: DateTime.utc(2026, 12, 5, 2),
      );
      final pedido = PasoDelCierre.pedir(
        caja: caja,
        efectivoContado: 27000,
        nota: LoQueDijoLaCajera.notaConLaTransferencia('Todo ok', transferenciaQueTiene: 5000),
        hechoPor: 'Tino',
        ahora: DateTime.utc(2026, 12, 5, 8),
      );
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: Scaffold(body: OkDelCierreDialog(caja: caja, pedido: pedido, cuentas: cuentas))),
      ));
      final dijo = tester.widget<Text>(find.byKey(const Key('ok_cierre_dijo')));
      expect(dijo.data, r'Tino tiene $ 1.000 menos en transferencia');
      expect(dijo.style!.color, Theme.of(tester.element(find.byType(OkDelCierreDialog))).colorScheme.error);
      expect(tester.widget<Text>(find.byKey(const Key('ok_cierre_transferencia_tiene'))).data, r'$ 5.000');
      expect(tester.widget<Text>(find.byKey(const Key('ok_cierre_nota'))).data, 'Nota de la cajera: Todo ok');
    });
  });
}
