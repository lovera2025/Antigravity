// REVISAR Y CORREGIR, la pantalla (1-dic-2026): los números que están en dos
// ventas, con la sugerencia; el editor con los desplegables de cuál venta y de
// qué talonario; EDITAR y VOLVER A LO ANOTADO; y la llave del jefe. Montada de
// verdad, con la venta en memoria. El caso es el que pasó (nombres inventados).
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/common/utils/solo_jefe.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/pdf/comprobante_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/historial_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/features/entradas/widgets/numeros_para_revisar_screen.dart';
import 'package:arguello_events/features/entradas/widgets/ventas_de_entradas_screen.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;

import 'helpers/entradas_en_memoria.dart';
import 'helpers/entrega_en_memoria.dart';

const _rotonda = 'e0000000-0000-4000-8000-0000000000b0';

int _cuantos(String numeros) =>
    TramoTalonario.deTexto(numeros).fold(0, (s, t) => s + t.cantidad);

VentaEntradas _bonificada(String fiesta, String comprador, String hora, String numeros) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja-$fiesta',
      eventoId: fiesta,
      numero: 1,
      contratoAlumnoId: 'familia-$comprador',
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.lugar(
          nombre: 'Entrada de lugar adicional (50 %)',
          precioLista: 10000,
          descuentoPct: 50,
          cantidad: _cuantos(numeros),
        ).conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 5000.0 * _cuantos(numeros),
      numeros: numeros,
      hechoPor: 'Carla',
      ahora: DateTime.parse(hora),
    );

VentaEntradas _anticipada(
  String comprador,
  String hora,
  String numeros, {
  bool familia = false,
}) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja',
      eventoId: idFiestaEntrega,
      numero: 1,
      contratoAlumnoId: familia ? 'familia-$comprador' : null,
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.suelta(
          nombre: 'Entrada',
          precioLista: 10000,
          cantidad: _cuantos(numeros),
        ).conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 10000.0 * _cuantos(numeros),
      numeros: numeros,
      hechoPor: 'Carla',
      ahora: DateTime.parse(hora),
    );

class _Montada {
  final EntradasEnMemoria entradas;
  final ProviderContainer c;
  final VentaEntradas ceibo, zorzal, jacaranda, tero, benteveo;
  _Montada(this.entradas, this.c, this.ceibo, this.zorzal, this.jacaranda, this.tero,
      this.benteveo);
}

/// La venta del caso, en memoria. [enVentas]: monta VENTAS; si no, la pantalla
/// de REVISAR Y CORREGIR.
Future<_Montada> _montar(
  WidgetTester tester, {
  bool jefe = true,
  bool Function()? jefeAhora,
  bool enVentas = false,
  Size tamano = const Size(1200, 2200),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final e = EntregaEnMemoria();
  final entradas = EntradasEnMemoria()
    ..conPrecio(idFiestaEntrega)
    ..nombresDeLasFiestas[_rotonda] = 'ROTONDA';
  final ceibo =
      _anticipada('CEIBO, MARCOS', '2026-11-30T22:40:00Z', '13-21', familia: true);
  final zorzal = _anticipada('ZORZAL, ANA', '2026-12-01T19:30:00Z', '13-13');
  final jacaranda =
      _anticipada('JACARANDA, JOAQUIN', '2026-12-01T23:04:00Z', '38-43', familia: true);
  final tero =
      _bonificada(idFiestaEntrega, 'TERO, MAXI', '2026-12-01T21:05:00Z', '227-236');
  final benteveo =
      _bonificada(_rotonda, 'BENTEVEO, MORA', '2026-12-01T21:35:00Z', '227-240');
  entradas.listaVentas.addAll([
    _anticipada('AFUERA, UNO', '2026-11-30T21:55:00Z', '9-12'),
    _bonificada(idFiestaEntrega, 'ALAMO, EVA', '2026-11-30T22:03:00Z', '97-113'),
    ceibo,
    _bonificada(idFiestaEntrega, 'TILO, LUCAS', '2026-11-30T22:44:00Z', '123-130'),
    zorzal,
    _anticipada('AFUERA, DOS', '2026-12-01T19:32:00Z', '23-25'),
    tero,
    _anticipada('AFUERA, TRES', '2026-12-01T22:41:00Z', '36-37'),
    jacaranda,
    _bonificada(idFiestaEntrega, 'ROBLE, AGUSTIN', '2026-12-01T23:09:00Z', '281-281'),
    _bonificada(_rotonda, 'SAUCE, SILVANA', '2026-12-01T19:23:00Z', '219-226'),
    benteveo,
    _bonificada(_rotonda, 'PINO, FATIMA', '2026-12-01T21:56:00Z', '251-258'),
    _bonificada(_rotonda, 'OMBU, ANDREA', '2026-12-01T22:33:00Z', '267-274'),
  ]);
  final c = ProviderContainer(overrides: [
    ...e.reemplazos(jefe: jefeAhora == null ? jefe : null),
    if (jefeAhora != null) esRolJefeProvider.overrideWith((ref) => jefeAhora()),
    ...entradas.reemplazos,
    hoyEnArgentinaProvider.overrideWithValue(() => DateTime.utc(2026, 12, 2, 12)),
    abrirComprobanteDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
    abrirHistorialDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
  ]);
  addTearDown(c.dispose);
  entradas.escrituras = 0;
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      home: enVentas
          ? VentasDeEntradasScreen(evento: fiestaDeLaEntrega)
          : NumerosParaRevisarScreen(evento: fiestaDeLaEntrega),
    ),
  ));
  await tester.pumpAndSettle();
  return _Montada(entradas, c, ceibo, zorzal, jacaranda, tero, benteveo);
}

String _texto(WidgetTester tester, String clave) {
  final t = tester.widget<Text>(find.byKey(Key(clave)));
  return t.data ?? t.textSpan!.toPlainText();
}

Future<void> _tocar(WidgetTester tester, String clave) async {
  final f = find.byKey(Key(clave));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

bool _apagado(WidgetTester tester, String clave) =>
    tester.widget<ButtonStyleButton>(find.byKey(Key(clave))).onPressed == null;

String _campo(WidgetTester tester, String clave) =>
    tester.widget<TextField>(find.byKey(Key(clave))).controller!.text;

// Los casos salen primero los de la bonificada: el 0 es el 227, el 1 es el 13.
const _casoDel227 = 0;
const _casoDel13 = 1;

void main() {
  // No vigilan nada del diseño: los PDF no se arman acá.
  ComprobanteEntradasPdf;
  HistorialEntradasPdf;

  group('lo que se ve', () {
    testWidgets('tres para revisar: los dos repetidos y la venta para mirar', (tester) async {
      await _montar(tester);
      expect(_texto(tester, 'revisar_resumen'), '3 números para revisar.');
      expect(_texto(tester, 'caso_titulo_$_casoDel227'),
          'El 227 de BONIFICADOS está en dos ventas, de dos fiestas');
      expect(_texto(tester, 'caso_titulo_$_casoDel13'),
          'El 13 de ANTICIPADAS de PUERTO VIEJO está en dos ventas');
      expect(
        _texto(tester, 'caso_sugerencia_$_casoDel13'),
        'Sugerencia · muy probable. Corregir la de CEIBO, MARCOS: Bonificados 114 al '
        '122. En el talonario de bonificados faltan justo 9 números, del 114 al 122, '
        'entre una venta de las 19:03 (97 al 113) y otra de las 19:44 (123 al 130). '
        'Esta venta es de las 19:40 y lleva 9.',
      );
      expect(_texto(tester, 'caso_sugerencia_$_casoDel227'),
          contains('Corregir la de BENTEVEO, MORA: Bonificados 237 al 250.'));
      expect(_texto(tester, 'mirar_sugerencia_0'), contains('Bonificados 275 al 280'));
      expect(find.byKey(const Key('mirar_1')), findsNothing);
    });

    testWidgets('los números que nadie tiene anotados, por talonario', (tester) async {
      await _montar(tester);
      expect(_texto(tester, 'huecos_anticipadas'),
          'Anticipadas de PUERTO VIEJO: 22 · 26 al 35');
      expect(
        _texto(tester, 'huecos_bonificada'),
        'Bonificados (todas las fiestas): 114 al 122 · 131 al 218 · 241 al 250 · '
        '259 al 266 · 275 al 280',
      );
    });

    testWidgets('sin modo jefe se ve, apagado y con el motivo', (tester) async {
      await _montar(tester, jefe: false);
      expect(_texto(tester, 'revisar_motivo'), startsWith(kSoloEnModoJefe));
      expect(_apagado(tester, 'caso_corregir_$_casoDel13'), isTrue);
      expect(_apagado(tester, 'mirar_bien_0'), isTrue);
      expect(_apagado(tester, 'mirar_corregir_0'), isTrue);
    });

    testWidgets('entra en un celular sin que nada se salga', (tester) async {
      await _montar(tester, tamano: const Size(360, 2600));
      expect(tester.takeException(), isNull);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('corregir_guardar')), findsOneWidget);
    });
  });

  group('el editor', () {
    testWidgets('viene con la sugerencia: cuál venta, de qué talonario y qué números',
        (tester) async {
      await _montar(tester);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      expect(_texto(tester, 'corregir_titulo'), 'Corregir los números');
      // El desplegable de cuál: la sugerida viene elegida.
      expect(find.textContaining('CEIBO, MARCOS'), findsWidgets);
      expect(find.textContaining('← sugerida'), findsOneWidget);
      expect(_texto(tester, 'corregir_anotado'), 'Anotado al vender: 13 al 21');
      // El talonario sugerido (en dos renglones) y los números.
      final talonario = find.byKey(const Key('corregir_talonario_0'));
      expect(
        find.descendant(of: talonario, matching: find.textContaining('Bonificados  ← sugerido')),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: talonario, matching: find.text('Uno solo, para todas las fiestas')),
        findsOneWidget,
      );
      expect(_campo(tester, 'corregir_del_0'), '114');
      expect(_texto(tester, 'corregir_al_calculado_0'), 'al 122');
      expect(_texto(tester, 'corregir_porque_0'),
          contains('faltan justo 9 números, del 114 al 122'));
      expect(_campo(tester, 'corregir_motivo'),
          'El papel salió del talonario de bonificados');
      expect(_apagado(tester, 'corregir_guardar'), isFalse);
      // Ya es la sugerencia: no ofrece USAR.
      expect(find.byKey(const Key('corregir_usar_0')), findsNothing);
    });

    testWidgets('GUARDAR anota la corrección, sin tocar la venta: el 13 deja de estar '
        'repetido y la venta queda en "Ya revisadas", con EDITAR', (tester) async {
      final m = await _montar(tester);
      final antes = m.ceibo.toMap();
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      await _tocar(tester, 'corregir_guardar');

      final c = m.entradas.listaCorrecciones.single;
      expect(c.ventaId, m.ceibo.id);
      expect(c.renglones.single,
          const NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-122'));
      expect(c.motivo, 'El papel salió del talonario de bonificados');
      // Quién corrigió queda anotado (acá nadie entró con su usuario).
      expect(c.hechoPor, isNotEmpty);
      expect(m.entradas.listaVentas.firstWhere((v) => v.id == m.ceibo.id).toMap(), antes,
          reason: 'la venta no se toca');
      expect(m.entradas.escrituras, 1, reason: 'una sola escritura: la corrección');

      expect(_texto(tester, 'revisar_resumen'), '2 números para revisar.');
      expect(find.textContaining('El 13 de ANTICIPADAS'), findsNothing);
      expect(_texto(tester, 'corregida_ahora_${m.ceibo.id}'),
          'Ahora: Bonificada 114 al 122 (corregido)');
      expect(_texto(tester, 'corregida_antes_${m.ceibo.id}'), 'Antes: 13 al 21');
      expect(find.byKey(Key('editar_${m.ceibo.id}')), findsOneWidget);
      // El hueco de bonificados se cerró.
      expect(_texto(tester, 'huecos_bonificada'), isNot(contains('114 al 122')));
    });

    testWidgets('EDITAR abre lo que quedó, y VOLVER A LO ANOTADO AL VENDER deshace',
        (tester) async {
      final m = await _montar(tester);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      await _tocar(tester, 'corregir_guardar');

      await _tocar(tester, 'editar_${m.ceibo.id}');
      expect(_texto(tester, 'corregir_titulo'), 'Editar los números');
      expect(_texto(tester, 'corregir_anotado'),
          'Anotado al vender: 13 al 21 · Ahora: Bonificada 114 al 122 (corregido)');
      expect(_campo(tester, 'corregir_del_0'), '114');
      // Lo cambia: del 115.
      await tester.enterText(find.byKey(const Key('corregir_del_0')), '115');
      await tester.pump();
      expect(_texto(tester, 'corregir_al_calculado_0'), 'al 123');
      await _tocar(tester, 'corregir_guardar');
      expect(m.entradas.listaCorrecciones, hasLength(2));
      expect(_texto(tester, 'corregida_ahora_${m.ceibo.id}'),
          'Ahora: Bonificada 115 al 123 (corregido)');

      // Y vuelve a lo anotado: el caso del 13 vuelve a salir.
      await _tocar(tester, 'editar_${m.ceibo.id}');
      await _tocar(tester, 'corregir_volver');
      expect(m.entradas.listaCorrecciones, hasLength(3));
      expect(m.entradas.listaCorrecciones.last.esVuelta, isTrue);
      expect(_texto(tester, 'revisar_resumen'), '3 números para revisar.');
      expect(find.byKey(Key('editar_${m.ceibo.id}')), findsNothing);
    });

    testWidgets('se puede elegir la otra venta del caso: cambian los casilleros',
        (tester) async {
      final m = await _montar(tester);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      await tester.tap(find.byKey(const Key('corregir_cual')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ZORZAL, ANA').last);
      await tester.pumpAndSettle();
      expect(_campo(tester, 'corregir_del_0'), '22');
      expect(_texto(tester, 'corregir_al_calculado_0'), 'al 22');
      await _tocar(tester, 'corregir_guardar');
      expect(m.entradas.listaCorrecciones.single.ventaId, m.zorzal.id);
      expect(m.entradas.listaCorrecciones.single.renglones.single.numeros, '22-22');
    });

    testWidgets('un número que figura en otra venta avisa y deja guardar; uno mal '
        'escrito no deja', (tester) async {
      await _montar(tester);
      await _tocar(tester, 'mirar_corregir_0');
      // JACARANDÁ: viene con la sugerencia (bonificados 275 al 280).
      expect(_campo(tester, 'corregir_del_0'), '275');
      await tester.enterText(find.byKey(const Key('corregir_del_0')), '270');
      await tester.pump();
      expect(_texto(tester, 'corregir_repetido_0'),
          startsWith('El 270 figura dado a OMBU, ANDREA, en ROTONDA (267 al 274).'));
      expect(_apagado(tester, 'corregir_guardar'), isFalse);
      expect(find.byKey(const Key('corregir_usar_0')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('corregir_del_0')), '');
      await tester.pump();
      expect(_texto(tester, 'corregir_error_0'), 'Escribí el primer número del papel.');
      expect(_apagado(tester, 'corregir_guardar'), isTrue);
      // USAR LA SUGERENCIA lo vuelve a escribir.
      await _tocar(tester, 'corregir_usar_0');
      expect(_campo(tester, 'corregir_del_0'), '275');
      expect(_apagado(tester, 'corregir_guardar'), isFalse);
    });

    // 1-dic-2026: a 360 de ancho los dos desplegables se cortaban ("CEIBO,
    // MARCOS · 30/11/2…") y no se llegaba a leer "← sugerida"; el motivo tampoco.
    for (final ancho in [360.0, 400.0]) {
      testWidgets('en un celular de ${ancho.toInt()} de ancho se lee entero: los dos '
          'desplegables sin recortar y el motivo en más de un renglón', (tester) async {
        await _montar(tester, tamano: Size(ancho, 3300));
        await _tocar(tester, 'caso_corregir_$_casoDel13');
        expect(tester.takeException(), isNull);

        for (final clave in ['corregir_cual', 'corregir_talonario_0']) {
          final textos = find.descendant(
            of: find.byKey(Key(clave)),
            matching: find.byType(RichText),
          );
          expect(textos, findsWidgets, reason: clave);
          for (final e in textos.evaluate()) {
            final p = e.renderObject! as RenderParagraph;
            expect(p.didExceedMaxLines, isFalse,
                reason: '$clave: "${p.text.toPlainText()}" sale recortado');
            expect(p.size.width, lessThanOrEqualTo(ancho), reason: clave);
          }
        }
        final cual = find.byKey(const Key('corregir_cual'));
        expect(
          find.descendant(of: cual, matching: find.textContaining('CEIBO, MARCOS  ← sugerida')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cual, matching: find.textContaining('9 entradas')),
          findsOneWidget,
        );

        // El motivo sugerido entra: el casillero crece hasta tres renglones.
        final motivo = tester.widget<TextField>(find.byKey(const Key('corregir_motivo')));
        expect(motivo.maxLines, 3);
        final editable = tester
            .state<EditableTextState>(find.descendant(
              of: find.byKey(const Key('corregir_motivo')),
              matching: find.byType(EditableText),
            ))
            .renderEditable;
        final pintor = TextPainter(
          text: TextSpan(text: motivo.controller!.text, style: editable.text!.style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: editable.size.width);
        expect(pintor.computeLineMetrics().length, lessThanOrEqualTo(3));
        expect(editable.size.height, greaterThanOrEqualTo(pintor.height - 0.5),
            reason: 'el motivo se ve entero');

        // Y la otra venta se puede elegir: el menú abre con las dos, enteras.
        await tester.tap(cual);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('ZORZAL, ANA'), findsWidgets);
        for (final e in find.byType(RichText).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          if (!p.text.toPlainText().contains('ZORZAL, ANA')) continue;
          expect(p.didExceedMaxLines, isFalse);
        }
        await tester.tap(find.textContaining('ZORZAL, ANA').last);
        await tester.pumpAndSettle();
        expect(_campo(tester, 'corregir_del_0'), '22');
      });
    }

    testWidgets('sin motivo no se guarda', (tester) async {
      final m = await _montar(tester);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      await tester.enterText(find.byKey(const Key('corregir_motivo')), '  ');
      await tester.pump();
      expect(_apagado(tester, 'corregir_guardar'), isTrue);
      await _tocar(tester, 'corregir_cancelar');
      expect(m.entradas.listaCorrecciones, isEmpty);
    });
  });

  group('ESTÁ BIEN ASÍ', () {
    testWidgets('la venta para mirar deja de salir, y queda como revisada, con EDITAR',
        (tester) async {
      final m = await _montar(tester);
      await _tocar(tester, 'mirar_bien_0');
      final c = m.entradas.listaCorrecciones.single;
      expect(c.ventaId, m.jacaranda.id);
      expect(c.renglones.single,
          const NumerosCorregidos(talonario: NumerosCorregidos.anticipadas, numeros: '38-43'));
      expect(_texto(tester, 'revisar_resumen'), '2 números para revisar.');
      expect(find.byKey(const Key('mirar_0')), findsNothing);
      expect(_texto(tester, 'corregida_ahora_${m.jacaranda.id}'),
          'Revisada: está bien así (38 al 43)');
      expect(find.byKey(Key('editar_${m.jacaranda.id}')), findsOneWidget);
    });
  });

  group('la llave del jefe', () {
    testWidgets('si el modo jefe se cierra con el editor abierto, no se guarda nada',
        (tester) async {
      var jefe = true;
      final m = await _montar(tester, jefeAhora: () => jefe);
      await _tocar(tester, 'caso_corregir_$_casoDel13');
      jefe = false;
      m.c.invalidate(esRolJefeProvider);
      await _tocar(tester, 'corregir_guardar');
      expect(m.entradas.listaCorrecciones, isEmpty);
      expect(find.textContaining(kSoloEnModoJefe), findsWidgets);
    });
  });

  group('desde VENTAS', () {
    testWidgets('el aviso dice cuántos hay para revisar y abre la pantalla', (tester) async {
      await _montar(tester, enVentas: true);
      expect(_texto(tester, 'ventas_para_revisar_texto'), '3 números para revisar.');
      await _tocar(tester, 'ventas_revisar');
      expect(_texto(tester, 'revisar_resumen'), '3 números para revisar.');
    });

    testWidgets('CORREGIR NÚMEROS de una venta abre su editor, y después dice EDITAR '
        'NÚMEROS con lo de antes tachado', (tester) async {
      final m = await _montar(tester, enVentas: true);
      expect(
        tester.widget<TextButton>(find.byKey(Key('numeros_${m.ceibo.id}'))).child,
        isA<Text>().having((t) => t.data, 'texto', 'CORREGIR NÚMEROS'),
      );
      await _tocar(tester, 'numeros_${m.ceibo.id}');
      expect(_texto(tester, 'corregir_titulo'), 'Corregir los números');
      expect(_texto(tester, 'corregir_venta'), startsWith('CEIBO, MARCOS'));
      expect(_campo(tester, 'corregir_del_0'), '114');
      await _tocar(tester, 'corregir_guardar');
      expect(m.entradas.listaCorrecciones.single.ventaId, m.ceibo.id);
      // Vuelve a VENTAS.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_texto(tester, 'ventas_para_revisar_texto'), '2 números para revisar.');
      expect(_texto(tester, 'corregida_${m.ceibo.id}'),
          'Antes: 13 al 21 · El papel salió del talonario de bonificados');
      expect(
        tester.widget<TextButton>(find.byKey(Key('numeros_${m.ceibo.id}'))).child,
        isA<Text>().having((t) => t.data, 'texto', 'EDITAR NÚMEROS'),
      );
      expect(find.textContaining('Talonario Bonificada 114 al 122 (corregido)'),
          findsOneWidget);
    });

    testWidgets('sin modo jefe el aviso se ve, con el botón apagado', (tester) async {
      await _montar(tester, enVentas: true, jefe: false);
      // Sin caja y sin modo jefe no ve ventas, pero el aviso sí.
      expect(_texto(tester, 'ventas_para_revisar_texto'), '3 números para revisar.');
      expect(_apagado(tester, 'ventas_revisar'), isTrue);
    });
  });
}
