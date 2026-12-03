// La pregunta de IMPRIMIR en el plano: la hoja horizontal o vertical (3-dic-2026),
// en color o en blanco y negro, con la hoja de muestra; y que se acomode a cada
// pantalla sin encimar ni cortar nada.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/plano/widgets/imprimir_plano_dialog.dart';

/// Una imagen de 1 × 1 punto: lo que devuelve la hoja de muestra en la prueba.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xFF, 0xFF, 0x3F,
  0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  /// Abre el cartel en una pantalla de [ancho] × [alto] y devuelve lo que
  /// contesta al tocar [botones] en orden.
  Future<Object?> elegir(
    WidgetTester tester,
    List<String> botones, {
    int hojas = 1,
    bool hayFamilias = false,
    VistaDelPlano? vistaPrevia,
    Size pantalla = const Size(1366, 768),
  }) async {
    tester.view.physicalSize = pantalla;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Object? respuesta = 'sin contestar';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                respuesta = await elegirComoImprimirPlano(
                  context,
                  hojas: hojas,
                  hayFamilias: hayFamilias,
                  vistaPrevia: vistaPrevia,
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    for (final b in botones) {
      await tester.ensureVisible(find.byKey(Key(b)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(b)));
      await tester.pumpAndSettle();
    }
    return respuesta;
  }

  testWidgets('BLANCO Y NEGRO devuelve true', (tester) async {
    final r = await elegir(tester, ['imprimir_bn']) as ComoImprimirPlano;
    expect(r.blancoYNegro, isTrue);
  });

  testWidgets('EN COLOR devuelve false', (tester) async {
    final r = await elegir(tester, ['imprimir_color']) as ComoImprimirPlano;
    expect(r.blancoYNegro, isFalse);
  });

  testWidgets('CANCELAR no imprime nada', (tester) async {
    expect(await elegir(tester, ['imprimir_cancelar']), isNull);
  });

  testWidgets('viene elegida la hoja horizontal', (tester) async {
    final r = await elegir(tester, ['imprimir_color']) as ComoImprimirPlano;
    expect(r.vertical, isFalse);
  });

  testWidgets('se puede elegir la hoja vertical', (tester) async {
    final r = await elegir(tester, ['imprimir_vertical', 'imprimir_bn'])
        as ComoImprimirPlano;
    expect(r.vertical, isTrue);
    expect(r.blancoYNegro, isTrue);
  });

  testWidgets('dice cuántas hojas salen y que el plano sale completo',
      (tester) async {
    await elegir(tester, const [], hojas: 2);
    expect(find.textContaining('Salen 2 hojas A4'), findsOneWidget);
    expect(find.textContaining('plano completo'), findsOneWidget);
  });

  testWidgets('la hoja de muestra se arma con la hoja y la casilla elegidas',
      (tester) async {
    final pedidas = <(bool, bool)>[];
    Future<Uint8List?> vista({required bool vertical, required bool familias}) async {
      pedidas.add((vertical, familias));
      return _png;
    }

    final r = await elegir(
      tester,
      ['imprimir_vertical', 'imprimir_familias', 'imprimir_horizontal', 'imprimir_color'],
      hayFamilias: true,
      vistaPrevia: vista,
    ) as ComoImprimirPlano;
    // Horizontal con familias al abrir, vertical, vertical sin familias,
    // horizontal sin familias: cada una una vez.
    expect(pedidas, [(false, true), (true, true), (true, false), (false, false)]);
    expect(r.familias, isFalse);
    expect(r.vertical, isFalse);
  });

  testWidgets('sin la hoja de muestra, igual se imprime', (tester) async {
    final r = await elegir(
      tester,
      ['imprimir_color'],
      vistaPrevia: ({required vertical, required familias}) async => null,
    ) as ComoImprimirPlano;
    expect(r.blancoYNegro, isFalse);
  });

  group('se acomoda a cada pantalla sin encimar ni cortar nada', () {
    const pantallas = {
      'celular': Size(360, 780),
      'tablet vertical': Size(800, 1280),
      'tablet horizontal': Size(1280, 800),
      'escritorio': Size(1366, 768),
      'celular acostado': Size(780, 360),
    };
    for (final e in pantallas.entries) {
      testWidgets(e.key, (tester) async {
        await elegir(
          tester,
          const [],
          hayFamilias: true,
          vistaPrevia: ({required vertical, required familias}) async => _png,
          pantalla: e.value,
        );
        expect(tester.takeException(), isNull);
        final pantalla = Offset.zero & e.value;
        const llaves = [
          'imprimir_horizontal',
          'imprimir_vertical',
          'imprimir_familias',
          'imprimir_cancelar',
          'imprimir_bn',
          'imprimir_color',
          'imprimir_vista',
        ];
        final rects = <String, Rect>{};
        for (final k in llaves) {
          final f = find.byKey(Key(k));
          expect(f, findsOneWidget, reason: k);
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          final r = tester.getRect(f);
          rects[k] = r;
          expect(
            pantalla.contains(r.topLeft) && pantalla.contains(r.bottomRight - const Offset(0.1, 0.1)),
            isTrue,
            reason: '$k se sale de la pantalla: $r',
          );
        }
        // Los botones de abajo, uno al lado del otro o uno debajo del otro, sin
        // encimarse.
        const abajo = ['imprimir_cancelar', 'imprimir_bn', 'imprimir_color'];
        for (var i = 0; i < abajo.length; i++) {
          for (var j = i + 1; j < abajo.length; j++) {
            final a = tester.getRect(find.byKey(Key(abajo[i])));
            final b = tester.getRect(find.byKey(Key(abajo[j])));
            expect(a.overlaps(b), isFalse, reason: '${abajo[i]} y ${abajo[j]}');
          }
        }
        // Y ningún texto de los botones cortado.
        for (final t in ['CANCELAR', 'BLANCO Y NEGRO', 'EN COLOR', 'Horizontal', 'Vertical']) {
          final p = tester.renderObject<RenderParagraph>(find.text(t));
          expect(p.didExceedMaxLines, isFalse, reason: t);
        }
      });
    }

    testWidgets('en el celular, EN COLOR va arriba y a todo el ancho', (tester) async {
      await elegir(tester, const [], pantalla: const Size(360, 780));
      final color = tester.getRect(find.byKey(const Key('imprimir_color')));
      final bn = tester.getRect(find.byKey(const Key('imprimir_bn')));
      expect(color.top, lessThan(bn.top));
      expect(color.width, closeTo(bn.width, 0.5));
    });

    testWidgets('en una pantalla acostada, la hoja va a la izquierda',
        (tester) async {
      await elegir(tester, const [], pantalla: const Size(1366, 768));
      final vista = tester.getRect(find.byKey(const Key('imprimir_vista')));
      final color = tester.getRect(find.byKey(const Key('imprimir_color')));
      expect(vista.right, lessThan(color.left));
    });
  });
}
