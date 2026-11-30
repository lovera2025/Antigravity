// El puntero de la tele (30-nov-2026, pedido del usuario: "que al entrar en la app me dé
// un mouse para seleccionar"): las flechas lo mueven y OK hace clic. Solo en una tele y
// fuera del tótem; en la PC y las tablets no cambia nada.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/tele/puntero_de_la_tele.dart';

void main() {
  test('va en la app entera y el tótem lo apaga', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('PunteroDeLaTele(child:'), reason: 'el puntero va en el builder del MaterialApp');
    final tele = File('lib/features/tele/pantalla_tele.dart').readAsStringSync();
    expect(tele, contains('return SinPuntero('), reason: 'en el tótem no hay puntero: su menú va con las flechas');
  });

  group('la cuenta del movimiento', () {
    test('arranca en el medio, se acelera mientras se mantiene la flecha y tiene tope', () {
      final m = MovimientoDelPuntero(const Size(800, 600));
      expect(m.posicion, const Offset(400, 300));
      expect(m.mover(const Offset(1, 0)), isNull);
      expect(m.posicion.dx, 400 + MovimientoDelPuntero.pasoInicial);
      final antes = m.posicion.dx;
      m.mover(const Offset(1, 0), repite: true);
      expect(m.posicion.dx - antes, MovimientoDelPuntero.pasoInicial + MovimientoDelPuntero.aceleracion);
      for (var i = 0; i < 40; i++) {
        m.mover(const Offset(0, 1), repite: true);
      }
      expect(m.paso, MovimientoDelPuntero.pasoMaximo);
      m.mover(const Offset(0, 1));
      expect(m.paso, MovimientoDelPuntero.pasoInicial, reason: 'soltar la flecha vuelve a la velocidad de arranque');
    });

    test('contra un borde no sale de la pantalla y pide desplazar', () {
      final m = MovimientoDelPuntero(const Size(800, 600));
      Offset? desplazar;
      for (var i = 0; i < 100 && desplazar == null; i++) {
        desplazar = m.mover(const Offset(0, 1), repite: true);
      }
      expect(m.posicion.dy, 599);
      expect(desplazar, const Offset(0, MovimientoDelPuntero.desplazamiento));
      m.tamano = const Size(300, 200);
      expect(m.posicion, const Offset(299, 199), reason: 'al achicarse la pantalla, queda adentro');
    });
  });

  group('en la pantalla', () {
    setUp(PunteroDeLaTele.olvidar);

    Future<void> montar(
      WidgetTester tester, {
      required bool esTele,
      required Widget home,
    }) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [esTeleProvider.overrideWith((ref) async => esTele)],
        child: MaterialApp(
          builder: (context, child) => PunteroDeLaTele(child: child!),
          home: home,
        ),
      ));
      await tester.pump();
      await tester.pump();
    }

    Future<void> flecha(WidgetTester tester, LogicalKeyboardKey k, [int veces = 1]) async {
      for (var i = 0; i < veces; i++) {
        await tester.sendKeyEvent(k);
      }
      await tester.pump();
    }

    // A tiene el foco desde el arranque; B está a la derecha del medio, donde llega el
    // puntero con tres flechas.
    Widget dosBotones(List<String> apretados) => Scaffold(
          body: Stack(children: [
            Positioned(
              left: 20,
              top: 20,
              child: ElevatedButton(
                autofocus: true,
                onPressed: () => apretados.add('A'),
                child: const Text('A'),
              ),
            ),
            Positioned(
              left: 430,
              top: 280,
              width: 80,
              height: 40,
              child: ElevatedButton(onPressed: () => apretados.add('B'), child: const Text('B')),
            ),
          ]),
        );

    testWidgets('las flechas mueven el puntero y OK aprieta lo que está debajo, no lo que tiene el foco',
        (tester) async {
      final apretados = <String>[];
      await montar(tester, esTele: true, home: dosBotones(apretados));
      expect(find.byKey(const ValueKey('puntero_de_la_tele')), findsOneWidget);
      await flecha(tester, LogicalKeyboardKey.arrowRight, 3);
      await flecha(tester, LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(apretados, ['B']);
      // Enter del teclado, igual.
      await flecha(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(apretados, ['B', 'B']);
    });

    testWidgets('mantener OK es un toque largo', (tester) async {
      var largo = 0, corto = 0;
      await montar(
        tester,
        esTele: true,
        home: Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () => corto++,
              onLongPress: () => largo++,
              child: Container(width: 200, height: 200, color: Colors.blue),
            ),
          ),
        ),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(largo, 1);
      expect(corto, 0);
    });

    testWidgets('Atrás cierra un diálogo, como siempre', (tester) async {
      await montar(
        tester,
        esTele: true,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const AlertDialog(content: Text('EL DIÁLOGO')),
                ),
                child: const Text('ABRIR'),
              ),
            ),
          ),
        ),
      );
      await flecha(tester, LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('EL DIÁLOGO'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('EL DIÁLOGO'), findsNothing);
    });

    testWidgets('contra el borde de abajo, la flecha desplaza la lista', (tester) async {
      final control = ScrollController();
      await montar(
        tester,
        esTele: true,
        home: Scaffold(
          body: ListView.builder(
            controller: control,
            itemCount: 200,
            itemBuilder: (_, i) => SizedBox(height: 40, child: Text('renglón $i')),
          ),
        ),
      );
      // Unas flechas sueltas: el puntero baja sin llegar al borde y la lista no se mueve.
      await flecha(tester, LogicalKeyboardKey.arrowDown, 3);
      await tester.pumpAndSettle();
      expect(control.offset, 0, reason: 'todavía no llegó al borde');
      // Mantener la flecha: se acelera, llega al borde y desplaza la lista.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(control.offset, greaterThan(0));
    });

    Future<void> mantenerAbajo(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    testWidgets(
        'contra el borde de abajo, con una barra fija debajo de la lista, igual desplaza '
        'la lista (6.9.10)', (tester) async {
      final control = ScrollController();
      await montar(
        tester,
        esTele: true,
        home: Scaffold(
          body: ListView.builder(
            controller: control,
            itemCount: 200,
            itemBuilder: (_, i) => SizedBox(height: 40, child: Text('renglón $i')),
          ),
          bottomNavigationBar: const SizedBox(height: 90, child: Text('BARRA FIJA')),
        ),
      );
      await mantenerAbajo(tester);
      expect(control.offset, greaterThan(0));
    });

    testWidgets(
        'en un cartel como el de Cerrar caja, contra el borde de abajo (fuera del cartel) '
        'desplaza lo de adentro (6.9.10)', (tester) async {
      final control = ScrollController();
      await montar(
        tester,
        esTele: true,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('¿Cerrar la caja?'),
                    content: SizedBox(
                      width: 400,
                      height: 300,
                      child: SingleChildScrollView(
                        controller: control,
                        child: Column(children: [
                          for (var i = 0; i < 60; i++)
                            SizedBox(height: 30, child: Text('total $i')),
                        ]),
                      ),
                    ),
                    actions: const [Text('SÍ, CERRAR CAJA')],
                  ),
                ),
                child: const Text('ABRIR'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ABRIR'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar la caja?'), findsOneWidget);
      await mantenerAbajo(tester);
      expect(control.offset, greaterThan(0));
    });

    testWidgets('en la PC o una tablet (no es tele) no hay puntero y las teclas hacen lo de siempre',
        (tester) async {
      final apretados = <String>[];
      await montar(tester, esTele: false, home: dosBotones(apretados));
      expect(find.byKey(const ValueKey('puntero_de_la_tele')), findsNothing);
      await flecha(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(apretados, ['A'], reason: 'OK aprieta el botón con el foco, como hoy');
      // Las flechas mueven el foco, como hoy.
      await flecha(tester, LogicalKeyboardKey.arrowRight);
      await flecha(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(apretados, ['A', 'B']);
    });

    testWidgets('con SinPuntero (el tótem) no hay puntero y OK va al foco, como hoy', (tester) async {
      final apretados = <String>[];
      await montar(tester, esTele: true, home: SinPuntero(child: dosBotones(apretados)));
      await tester.pump();
      expect(find.byKey(const ValueKey('puntero_de_la_tele')), findsNothing);
      await flecha(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(apretados, ['A'], reason: 'OK aprieta el botón con el foco, como en el menú del tótem');
    });

    testWidgets('al salir del tótem, el puntero vuelve', (tester) async {
      final ver = ValueNotifier<bool>(true);
      addTearDown(ver.dispose);
      await montar(
        tester,
        esTele: true,
        home: ValueListenableBuilder<bool>(
          valueListenable: ver,
          builder: (_, tele, _) => tele ? const SinPuntero(child: Scaffold()) : const Scaffold(),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('puntero_de_la_tele')), findsNothing);
      ver.value = false;
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('puntero_de_la_tele')), findsOneWidget);
    });
  });
}
