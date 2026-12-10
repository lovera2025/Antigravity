import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/impresion/canal_ble.dart';
import 'package:arguello_events/features/barra/impresion/impresora_bluetooth.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_providers.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_screen.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/providers/barra_providers.dart';
import 'package:arguello_events/features/barra/repositor/stock_de_la_fiesta.dart';
import 'package:arguello_events/features/barra/repositor/stock_de_las_barras_screen.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/operadores_en_memoria.dart';

class _CanalSinNada implements CanalBle {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// **STOCK GENERAL y el recordatorio para dividir** (8/9-dic-2026, el usuario: "si el jefe
/// no dividió, muestra el total en ambas fiestas"; "que el jefe, cuando tenga que poner los
/// precios de venta, no se olvide"). Dos fiestas el 12 (nombres de prueba): la pantalla de
/// verdad, con la barra en memoria.
void main() {
  late OperadoresEnPrueba operadores;
  late BarraEnPrueba prueba;
  late Evento gregoria, buenaVista;
  late ProductoBarra heineken;
  final hoy = DateTime(2026, 12, 10, 15);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    operadores = OperadoresEnPrueba();
    prueba = BarraEnPrueba();
    gregoria = fiestaDePrueba(BarraEnPrueba.id(12), 'GREGORIA', DateTime(2026, 12, 12, 21));
    buenaVista = fiestaDePrueba(BarraEnPrueba.id(13), 'BUENA VISTA', DateTime(2026, 12, 12, 22));
    prueba.eventos.addAll([gregoria, buenaVista]);
    final b = prueba.barra;
    b.fechasDeLasFiestas[gregoria.id] = gregoria.fechaEvento;
    b.fechasDeLasFiestas[buenaVista.id] = buenaVista.fechaEvento;
    heineken = b.producto('HEINEKEN 330', categoria: 'Cervezas');
    b.precio(gregoria.id, heineken, 6000, stock: 480);
    b.precio(buenaVista.id, heineken, 6000, stock: 480);
  });

  Future<void> abrir(
    WidgetTester tester, {
    Size tamano = const Size(1280, 860),
    bool esJefe = true,
    PestanaBarraJefe pestana = PestanaBarraJefe.precios,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...operadores.reemplazos,
        ...prueba.reemplazos,
        barraDelJefeProvider.overrideWithValue(prueba.barra),
        esRolJefeProvider.overrideWithValue(esJefe),
        enLaWebProvider.overrideWithValue(false),
        relojDelJefeProvider.overrideWithValue(() => hoy),
        impresoraDeLaBarraProvider.overrideWithValue(ImpresoraBluetooth(_CanalSinNada())),
      ],
      child: MaterialApp(home: BarraJefeScreen(pestanaInicial: pestana)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
    }
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, Finder f, String texto) async {
    await tester.ensureVisible(f);
    await tester.enterText(f, texto);
    await tester.pumpAndSettle();
  }

  /// La fiesta que abrió BARRA (la próxima) y la otra del mismo día.
  (Evento, Evento) lasDos(WidgetTester tester) {
    final nombre = tester.widget<Text>(find.byKey(const Key('jefe_fiesta_nombre'))).data;
    return nombre == 'GREGORIA' ? (gregoria, buenaVista) : (buenaVista, gregoria);
  }

  int? stockDe(Evento e) =>
      prueba.barra.preciosGuardados.where((p) => p.eventoId == e.id && p.productoId == heineken.id).single.stockInicial;

  test('el STOCK de cada fiesta resta lo vendido en las dos: el mismo número en las dos', () async {
    final caja = CajaBarra.abrir(eventoId: buenaVista.id, numeroCaja: 1, ahora: DateTime.utc(2026, 12, 13, 1));
    prueba.barra.cajasGuardadas.add(caja);
    prueba.barra.ventasGuardadas.add(VentaBarra.nueva(
      cajaBarraId: caja.id,
      eventoId: buenaVista.id,
      numero: 1,
      renglones: [RenglonVenta(productoId: heineken.id, nombre: 'HEINEKEN 330', precio: 6000, cantidad: 40)],
      medio: MedioBarra.efectivo,
      efectivo: 240000,
      ahora: DateTime.utc(2026, 12, 13, 1),
    ));
    final c = ProviderContainer(overrides: [
      ...prueba.reemplazos,
      barraDelJefeProvider.overrideWithValue(prueba.barra),
      relojDeLaBarraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 13, 2)),
    ]);
    addTearDown(c.dispose);
    for (final f in [gregoria, buenaVista]) {
      final s = await c.read(stockDeLaFiestaProvider(fiestaDelStock(f)).future);
      expect(s.stock.totales[heineken.id]!.queda, 440, reason: f.encabezadoEvento);
      expect(s.compartidos, {heineken.id});
    }
  });

  testWidgets('sin dividir, PRECIOS lo recuerda arriba y BARRA en una línea', (tester) async {
    await abrir(tester);
    final (_, otra) = lasDos(tester);
    expect(find.byKey(const Key('jefe_precios_compartido')), findsOneWidget);
    expect(find.textContaining('Ese día también está ${otra == buenaVista ? 'BUENA VISTA' : 'GREGORIA'}'), findsOneWidget);
    expect(find.byKey(const Key('jefe_stock_compartido')), findsOneWidget);
  });

  testWidgets('STOCK GENERAL: compartido muestra el total; DIVIDIR reparte y lo sin repartir se ve', (tester) async {
    await abrir(tester);
    final (esta, otra) = lasDos(tester);
    await tocar(tester, find.byKey(const Key('jefe_precios_dividir')));
    expect(find.byKey(const Key('stock_general_titulo')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(Key('stock_general_texto_${heineken.id}'))).data,
      startsWith('Cargaste 480 · Se vendieron 0 en'),
    );
    await tocar(tester, find.byKey(Key('stock_general_dividir_${heineken.id}')));
    await escribir(tester, find.byKey(Key('stock_general_lleva_${heineken.id}_${esta.id}')), '300');
    await escribir(tester, find.byKey(Key('stock_general_lleva_${heineken.id}_${otra.id}')), '150');
    expect(
      tester.widget<Text>(find.byKey(Key('stock_general_sin_repartir_${heineken.id}'))).data,
      'Sin repartir: 30',
    );
    await tocar(tester, find.byKey(const Key('stock_general_guardar')));
    expect(stockDe(esta), 300);
    expect(stockDe(otra), 150);
    final fila = prueba.barra.stockDelDiaGuardado.single;
    expect(fila.dividido, isTrue);
    expect(fila.total, 480);
    expect(fila.dia, '2026-12-12');
    expect(find.byKey(const Key('stock_general_dicho')), findsOneWidget);
    // Ya dividido, PRECIOS no lo recuerda más.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('jefe_precios_compartido')), findsNothing);
    expect(find.byKey(const Key('jefe_stock_compartido')), findsNothing);
  });

  testWidgets('no deja dividir por debajo de lo que una fiesta ya vendió', (tester) async {
    final caja = CajaBarra.abrir(eventoId: gregoria.id, numeroCaja: 1, ahora: DateTime.utc(2026, 12, 13, 1));
    prueba.barra.cajasGuardadas.add(caja);
    prueba.barra.ventasGuardadas.add(VentaBarra.nueva(
      cajaBarraId: caja.id,
      eventoId: gregoria.id,
      numero: 1,
      renglones: [RenglonVenta(productoId: heineken.id, nombre: 'HEINEKEN 330', precio: 6000, cantidad: 40)],
      medio: MedioBarra.efectivo,
      efectivo: 240000,
      ahora: DateTime.utc(2026, 12, 13, 1),
    ));
    await abrir(tester);
    await tocar(tester, find.byKey(const Key('jefe_precios_dividir')));
    await tocar(tester, find.byKey(Key('stock_general_dividir_${heineken.id}')));
    await escribir(tester, find.byKey(Key('stock_general_lleva_${heineken.id}_${gregoria.id}')), '10');
    await tocar(tester, find.byKey(const Key('stock_general_guardar')));
    expect(tester.widget<Text>(find.byKey(const Key('stock_general_dicho'))).data, contains('GREGORIA ya usó 40'));
    expect(prueba.barra.stockDelDiaGuardado, isEmpty);
  });

  testWidgets('sin modo jefe se ve pero no se divide', (tester) async {
    await abrir(tester, esJefe: false);
    await tocar(tester, find.byKey(const Key('jefe_stock_compartido_dividir')));
    expect(find.byKey(const Key('stock_general_sin_modo_jefe')), findsOneWidget);
    final dividir = tester.widget<TextButton>(find.byKey(Key('stock_general_dividir_${heineken.id}')));
    expect(dividir.onPressed, isNull);
  });

  testWidgets('en PRECIOS, cambiar el stock compartido lo cambia en las dos, y al guardar pregunta si se divide',
      (tester) async {
    await abrir(tester);
    final (esta, otra) = lasDos(tester);
    await escribir(tester, find.byKey(Key('jefe_stock_${heineken.id}')), '500');
    await tocar(tester, find.byKey(const Key('jefe_precios_guardar')));
    expect(stockDe(esta), 500);
    expect(stockDe(otra), 500, reason: 'el stock compartido es uno solo');
    expect(find.byKey(const Key('jefe_precios_dividir_pregunta')), findsOneWidget);
    await tocar(tester, find.byKey(const Key('jefe_precios_dividir_despues')));
    expect(find.byKey(const Key('jefe_precios_dividir_pregunta')), findsNothing);
    expect(find.byKey(const Key('jefe_precios_compartido')), findsOneWidget, reason: 'MÁS TARDE no lo saca');
  });

  // Revisión del 10-dic: con 100 compartidas, A vendió 10 y B 20; STOCK de A muestra 70. Contar 70 en el
  // depósito de A se leía contra la cuenta de A sola (90): un faltante de 20 que no existe, el total de las dos
  // bajaba a 50 y GANANCIA le sumaba esas 20 al proveedor. Lo compartido se divide antes de contarlo.
  test('lo compartido no se cuenta en el depósito; en una barra, sí', () async {
    final c = ProviderContainer(overrides: [
      ...prueba.reemplazos,
      barraDelJefeProvider.overrideWithValue(prueba.barra),
      relojDeLaBarraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 13, 2)),
    ]);
    addTearDown(c.dispose);
    final s = await c.read(stockDeLaFiestaProvider(fiestaDelStock(gregoria)).future);
    expect(s.porQueNoSeCuenta(kDeposito, heineken.id), kNoSeCuentaLoCompartido);
    expect(s.porQueNoSeCuenta('Barra 1', heineken.id), isNull, reason: 'las barras no se comparten');
    expect(s.porQueNoSeCuenta(kDeposito, 'otro'), isNull, reason: 'lo que no se comparte se cuenta');
  });

  testWidgets('ANOTAR LO QUE HAY de algo compartido no deja guardar y dice que primero se divide', (tester) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final nico = operadorDePrueba('a0000000-0000-4000-8000-000000000009', 'Nico', '5555');
    operadores.operadores.lista.add(nico);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...operadores.reemplazos,
        ...prueba.reemplazos,
        barraDelJefeProvider.overrideWithValue(prueba.barra),
        rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.repositor),
        relojDeLaBarraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 13, 2)),
        enLaWebProvider.overrideWithValue(false),
      ],
      child: MaterialApp(home: StockDeLasBarrasScreen(fiesta: gregoria)),
    ));
    final c = ProviderScope.containerOf(tester.element(find.byType(StockDeLasBarrasScreen)));
    await c.read(appRoleProvider.notifier).entrarComoBarra(nico, const PermisosEfectivos(repositorBarra: true));
    await tester.pumpAndSettle();
    await tocar(tester, find.byKey(const Key('stock_contar')));
    expect(tester.widget<Text>(find.byKey(const Key('conteo_error'))).data, kNoSeCuentaLoCompartido);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('conteo_guardar'))).onPressed, isNull);
    expect(prueba.barra.movimientosGuardados, isEmpty);
  });

  for (final (nombre, tamano) in [
    ('celular', const Size(390, 844)),
    ('tablet acostada', const Size(1024, 700)),
  ]) {
    testWidgets('en $nombre, sin desbordes', (tester) async {
      await abrir(tester, tamano: tamano);
      expect(tester.takeException(), isNull);
      await tocar(tester, find.byKey(const Key('jefe_precios_dividir')));
      await tocar(tester, find.byKey(Key('stock_general_dividir_${heineken.id}')));
      expect(tester.takeException(), isNull);
    });
  }
}
