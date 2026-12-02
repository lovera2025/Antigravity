// ENTREGAR POR EXCEPCIÓN en VENDER, con la pantalla de verdad (2-dic-2026,
// `docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`, maqueta aprobada): a la familia
// que debe se le entrega lo sin cargo con el PIN del jefe, queda anotado y su
// marca (ámbar mientras debe) pasa sola a verde cuando termina de pagar.
//
// PÉREZ debe su mesa adicional ($ 70.000). El PIN del jefe de fábrica es 2026.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/features/entradas/widgets/vender_entradas_screen.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';
import 'package:arguello_events/models/excepcion_de_entrega.dart';

import 'helpers/entradas_en_memoria.dart';
import 'helpers/entrega_en_memoria.dart';

const _perez = EntregaEnMemoria.idPerez;
const _lopez = EntregaEnMemoria.idLopez;

Future<EntregaEnMemoria> _montar(
  WidgetTester tester, {
  bool jefe = false,
  Size tamano = const Size(1100, 1500),
  void Function(EntregaEnMemoria)? preparar,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final e = EntregaEnMemoria();
  preparar?.call(e);
  final entradas = EntradasEnMemoria()..conPrecio(idFiestaEntrega);
  final c = ProviderContainer(overrides: [
    ...e.reemplazos(jefe: jefe),
    ...entradas.reemplazos,
    hoyEnArgentinaProvider.overrideWithValue(() => DateTime.utc(2026, 11, 20, 12)),
    abrirComprobanteDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
  ]);
  addTearDown(c.dispose);
  final carla = e.operador(vende: true);
  await c.read(appRoleProvider.notifier).entrarComoEntradas(
        carla,
        const PermisosEfectivos(entradas: true, vendeEntradas: true),
      );
  await entradas.abrirCaja(
    eventoId: idFiestaEntrega,
    operadorId: jefe ? null : carla.id,
    operadorNombre: jefe ? 'Jefe' : 'Carla',
    cambioInicial: 5000,
  );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VenderEntradasScreen(evento: fiestaDeLaEntrega),
                ),
              ),
              child: const Text('ir a vender'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('ir a vender'));
  await tester.pumpAndSettle();
  final entendido = find.byKey(const Key('agregaron_entendido'));
  if (entendido.evaluate().isNotEmpty) {
    await tester.tap(entendido);
    await tester.pumpAndSettle();
  }
  return e;
}

String _texto(WidgetTester tester, String clave) {
  final t = tester.widget<Text>(find.byKey(Key(clave)));
  return t.data ?? t.textSpan!.toPlainText();
}

/// El texto de la marca (o de un chip) con la clave [clave].
String _marca(WidgetTester tester, String clave) => tester
    .widget<Text>(find.descendant(of: find.byKey(Key(clave)), matching: find.byType(Text)))
    .data!;

Future<void> _tocar(WidgetTester tester, String clave) async {
  await tester.ensureVisible(find.byKey(Key(clave)));
  await tester.pump();
  await tester.tap(find.byKey(Key(clave)));
  await tester.pumpAndSettle();
}

Future<void> _elegir(WidgetTester tester, String id, {String? filtro}) async {
  if (filtro != null) await _tocar(tester, filtro);
  await _tocar(tester, 'vender_familia_$id');
}

/// ENTREGAR POR EXCEPCIÓN, el PIN (si se pide) y AUTORIZAR.
Future<void> _autorizar(WidgetTester tester, {String? pin = '2026', String obs = ''}) async {
  await _tocar(tester, 'vender_por_excepcion');
  expect(find.byKey(const Key('excepcion_ventana')), findsOneWidget);
  if (pin != null) await tester.enterText(find.byKey(const Key('excepcion_pin')), pin);
  if (obs.isNotEmpty) {
    await tester.enterText(find.byKey(const Key('excepcion_observacion')), obs);
  }
  await tester.tap(find.byKey(const Key('excepcion_autorizar')));
  await tester.pumpAndSettle();
}

/// ENTREGAR de [parte], quién retira y CONFIRMAR.
Future<void> _entregarParte(WidgetTester tester, ParteEntrega parte) async {
  await _tocar(tester, 'vender_entregar_${parte.clave}');
  final formulario = find.byKey(Key('vender_formulario_${parte.clave}'));
  Finder adentro(Finder f) => find.descendant(of: formulario, matching: f);
  await tester.ensureVisible(adentro(find.text('Padre')));
  await tester.tap(adentro(find.text('Padre')));
  await tester.enterText(
    adentro(find.widgetWithText(TextField, 'Nombre y apellido de quien retira')),
    'Hugo Pérez',
  );
  final planilla = adentro(find.text('Escribió su nombre y apellido en la planilla de papel'));
  await tester.ensureVisible(planilla);
  await tester.tap(planilla);
  await tester.pump();
  await _tocar(tester, 'entrega_confirmar_${parte.clave}');
}

void main() {
  testWidgets('quien debe tiene ENTREGAR POR EXCEPCIÓN al lado de MANDAR A CAJA; '
      'quien está al día, no', (tester) async {
    await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · TODAVÍA NO SE ENTREGA');
    expect(find.byKey(const Key('vender_por_excepcion')), findsOneWidget);
    expect(find.byKey(const Key('vender_mandar_a_caja')), findsOneWidget);
    expect(find.text('requiere el PIN del jefe'), findsOneWidget);
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsNothing);

    await _tocar(tester, 'vender_cambiar_familia');
    await _elegir(tester, _lopez, filtro: 'vender_filtro_puede');
    expect(find.byKey(const Key('vender_por_excepcion')), findsNothing);
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsOneWidget);
  });

  testWidgets('VOLVER no autoriza nada, y un PIN incorrecto no avanza', (tester) async {
    final e = await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _tocar(tester, 'vender_por_excepcion');
    expect(_texto(tester, 'excepcion_debe'), r'PÉREZ, JUAN debe $ 70.000 de su contrato.');
    await tester.tap(find.byKey(const Key('excepcion_volver')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsNothing);

    await _autorizar(tester, pin: '1111');
    expect(find.byKey(const Key('excepcion_ventana')), findsOneWidget, reason: 'no avanza');
    expect(find.text('PIN incorrecto.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('excepcion_volver')));
    await tester.pumpAndSettle();
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · TODAVÍA NO SE ENTREGA');
    expect(e.excepciones.filas, isEmpty);
    expect(e.partes.renglones, isEmpty);
  });

  testWidgets('con el PIN del jefe se entrega con el ENTREGAR de siempre, queda '
      'anotado, y la familia queda con la marca ámbar', (tester) async {
    final e = await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _autorizar(tester, obs: 'paga el lunes');
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · POR EXCEPCIÓN');
    expect(_texto(tester, 'vender_gratis_autorizada'),
        allOf(contains('Autorizó el jefe a las'), contains(r'debía $ 70.000'),
            contains('"paga el lunes"')));
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsOneWidget);
    expect(find.byKey(const Key('vender_entregar_generales')), findsOneWidget);

    await _entregarParte(tester, ParteEntrega.pulseras);
    final fila = e.excepciones.filas.single;
    expect(fila.esAutorizada, isTrue);
    expect(fila.entregaId, e.partes.renglones.single.id);
    expect(fila.autorizo, ExcepcionDeEntrega.kConElPin);
    expect(fila.observacion, 'paga el lunes');
    expect(fila.hechoPor, 'Carla');
    expect(fila.deudaCentavos, 7000000);
    // La marca va en lugar de "Debe $ 70.000".
    expect(_marca(tester, 'vender_familia_excepcion'), r'⚠ Excepción · debe $ 70.000');
    expect(find.byKey(const Key('vender_familia_estado')), findsNothing);

    // La otra parte, en la misma visita, sin volver a pedir el PIN.
    await _entregarParte(tester, ParteEntrega.generales);
    expect(e.excepciones.filas, hasLength(2));
    expect(find.byKey(const Key('vender_todo_entregado')), findsOneWidget);

    // Tocando la marca, el detalle.
    await _tocar(tester, 'vender_familia_excepcion');
    expect(find.byKey(const Key('excepcion_detalle')), findsOneWidget);
    expect(_texto(tester, 'excepcion_detalle_Autorizó'), 'el jefe, con su PIN');
    expect(_texto(tester, 'excepcion_detalle_Entregó'), 'Carla');
    expect(_texto(tester, r'excepcion_detalle_Debe hoy'), r'$ 70.000');
    expect(_texto(tester, 'excepcion_detalle_Observación'), 'paga el lunes');
  });

  testWidgets('cuando termina de pagar, la marca pasa sola a verde', (tester) async {
    final e = await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _autorizar(tester);
    await _entregarParte(tester, ParteEntrega.pulseras);
    await _entregarParte(tester, ParteEntrega.generales);
    await _tocar(tester, 'vender_cambiar_familia');
    await _tocar(tester, 'vender_filtro_ya');
    expect(_marca(tester, 'vender_excepcion_$_perez'), r'⚠ Excepción · debe $ 70.000');
    expect(find.byKey(const Key('vender_estado_$_perez')), findsNothing);

    // La otra PC cobra la mesa: baja, VENDER relee y la marca cambia sola.
    e.cobrar(_perez, 70000);
    await tester.pumpAndSettle();
    expect(_marca(tester, 'vender_excepcion_$_perez'), '✓ Excepción saldada');
  });

  testWidgets('en modo jefe no pide el PIN, y queda "Modo jefe"', (tester) async {
    final e = await _montar(tester, jefe: true);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _tocar(tester, 'vender_por_excepcion');
    expect(find.byKey(const Key('excepcion_modo_jefe')), findsOneWidget);
    expect(find.byKey(const Key('excepcion_pin')), findsNothing);
    await tester.tap(find.byKey(const Key('excepcion_autorizar')));
    await tester.pumpAndSettle();
    await _entregarParte(tester, ParteEntrega.pulseras);
    expect(e.excepciones.filas.single.autorizo, ExcepcionDeEntrega.kModoJefe);
  });

  testWidgets('es para esta visita: cambiar de familia la borra', (tester) async {
    await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _autorizar(tester);
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · POR EXCEPCIÓN');
    await _tocar(tester, 'vender_cambiar_familia');
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · TODAVÍA NO SE ENTREGA');
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsNothing);
  });

  testWidgets('si cambia lo que debe, se pide de nuevo', (tester) async {
    final e = await _montar(tester);
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    await _autorizar(tester);
    // Paga una parte en la otra PC: ya no es la deuda que vio el jefe.
    e.cobrar(_perez, 30000);
    await tester.pumpAndSettle();
    expect(_texto(tester, 'vender_gratis_titulo'), 'GRATIS · TODAVÍA NO SE ENTREGA');
    expect(find.byKey(const Key('vender_entregar_pulseras')), findsNothing);
    expect(find.byKey(const Key('vender_por_excepcion')), findsOneWidget);
    expect(e.excepciones.filas, isEmpty);
  });

  testWidgets('debiendo y sin mesa: sin el botón, y dice por qué', (tester) async {
    await _montar(
      tester,
      preparar: (e) {
        final i = e.contratos.alumnos.indexWhere((a) => a.id == _perez);
        e.contratos.alumnos[i] = e.contratos.alumnos[i].copyWith(numeroMesa: '');
      },
    );
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    expect(find.byKey(const Key('vender_por_excepcion')), findsNothing);
    expect(_texto(tester, 'vender_por_excepcion_no'),
        'Por excepción tampoco: no tiene mesa asignada. Pedile al jefe que lo revise.');
  });

  testWidgets('en un celular de 360: el botón, la ventana y la marca, sin cortes',
      (tester) async {
    await _montar(tester, tamano: const Size(360, 1400));
    await _elegir(tester, _perez, filtro: 'vender_filtro_debe');
    expect(tester.takeException(), isNull);
    await _tocar(tester, 'vender_por_excepcion');
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byKey(const Key('excepcion_pin')), '2026');
    await tester.tap(find.byKey(const Key('excepcion_autorizar')));
    await tester.pumpAndSettle();
    await _entregarParte(tester, ParteEntrega.pulseras);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('vender_familia_excepcion')), findsOneWidget);
  });
}
