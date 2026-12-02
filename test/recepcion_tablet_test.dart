// Recepción en la tablet (2-dic-2026, los videos del 1-dic): acostada, lo fijo de arriba
// compacto y la lista con el resto del alto; INGRESAR siempre entero; la lista recortada
// debajo de los filtros; el teclado no se abre solo (DESHACER, girar); y los botones de la
// familia en una fila. Recepción entera, con la puerta en memoria y sin internet.
import 'package:arguello_events/features/common/utils/cortes_pantalla.dart';
import 'package:arguello_events/features/common/utils/pantalla_tactil.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_puesto.dart';
import 'package:arguello_events/features/recepcion/providers/recepcion_provider.dart' show puertaDelEventoProvider;
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/recepcion/recepcion_unified_screen.dart';
import 'package:arguello_events/features/recepcion/widgets/panel_puerta.dart';
import 'package:arguello_events/features/totem/estilos/fondo_totem.dart';
import 'package:arguello_events/features/totem/estilos/fuentes_totem.dart';
import 'package:arguello_events/features/totem/repositories/totem_config_repository.dart';
import 'package:arguello_events/models/totem_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/cliente_de_prueba.dart';
import 'helpers/ficha_de_prueba.dart';
import 'helpers/personalizar_en_memoria.dart' show RepoTotemEnMemoria;
import 'helpers/puerta_en_memoria.dart';

late SupabaseClient _supabase;

/// La tablet de los videos (1280×800 a 1,5), acostada y parada, y una de 960×600.
const _acostada = Size(853, 533);
const _acostadaGrande = Size(960, 600);
const _parada = Size(533, 853);

Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

Future<void> _abrir(
  WidgetTester tester, {
  required Size tamano,
  bool tactil = true,
  double letra = 1,
  List<Override> extra = const [],
  Widget home = const RecepcionUnifiedScreen(),
}) async {
  final mundo = PuertaEnMemoria(_supabase, alumnos: alumnosDeLaFicha());
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(mundo.motor.bajo.close);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    mundo.recepcion(
      home,
      elegido: eventoMasivo,
      extra: [
        totemConfigRepositoryProvider.overrideWithValue(RepoTotemEnMemoria()),
        pantallaTactilProvider.overrideWithValue(tactil),
        ...extra,
      ],
      config: const {eventoMasivo: TotemConfig(eventoId: eventoMasivo, titulo: 'PROMOCIÓN 2026')},
      tema: ThemeData(brightness: Brightness.dark, fontFamily: FuentesTotem.linea, useMaterial3: true),
    ),
  );
  await _asentar(tester);
}

Rect _rect(WidgetTester tester, Finder f) => tester.getRect(f);

/// El primer botón de la familia que empieza con [prefijo] ("sumar_silla_").
Finder _boton(String prefijo) => find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith(prefijo);
    }).first;

/// La lista de la puerta (la de adentro del panel).
Finder get _lista => find.descendant(of: find.byType(PanelPuerta), matching: find.byType(ListView));

EditableText _buscador(WidgetTester tester) => tester.widget<EditableText>(
      find.descendant(of: find.byType(PanelPuerta), matching: find.byType(EditableText)).first,
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    _supabase = SupabaseClient('http://localhost:1', 'anon-de-test');
    await cargarFuentesTotem();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FondoTotem.precargar();
  });

  tearDown(FondoTotem.olvidar);

  test('acostada y baja: la tablet acostada sí, parada no, la PC no', () {
    expect(CortesPantalla.acostadaBaja(_acostada), isTrue);
    expect(CortesPantalla.acostadaBaja(_acostadaGrande), isTrue);
    expect(CortesPantalla.acostadaBaja(_parada), isFalse);
    expect(CortesPantalla.acostadaBaja(const Size(1366, 768)), isFalse);
    expect(CortesPantalla.acostadaBaja(const Size(1366, 690)), isFalse, reason: 'una ventana de PC baja');
    expect(CortesPantalla.acostadaBaja(const Size(500, 300)), isFalse, reason: 'más angosta que un celular');
  });

  for (final tamano in [_acostada, _acostadaGrande]) {
    testWidgets('acostada ${tamano.width.round()}×${tamano.height.round()}: lo de arriba compacto y '
        'la lista con más del 60 % del alto', (tester) async {
      await _abrir(tester, tamano: tamano);
      expect(tester.takeException(), isNull);
      // La lista se queda con el resto del alto.
      final alto = _rect(tester, _lista).height;
      expect(alto / tamano.height, greaterThanOrEqualTo(0.6),
          reason: 'la lista mide ${alto.round()} de ${tamano.height.round()}');
      // El contador y la barra en un renglón, con el selector de la fiesta al lado.
      final contador = _rect(tester, find.textContaining(' adentro'));
      final barra = _rect(tester, find.byType(LinearProgressIndicator).first);
      final selector = _rect(tester, find.byType(DropdownButtonFormField<String>));
      expect((barra.center.dy - contador.center.dy).abs(), lessThan(14));
      expect((selector.center.dy - contador.center.dy).abs(), lessThan(14));
      // El buscador y los filtros en una fila.
      final buscador = _rect(tester, find.descendant(of: find.byType(PanelPuerta), matching: find.byType(TextField)));
      final todos = _rect(tester, find.textContaining('Todos'));
      expect((todos.center.dy - buscador.center.dy).abs(), lessThan(14));
      // Las pestañas, en la barra de arriba, que es más baja.
      expect(find.byKey(const ValueKey('pestana_chica_0')), findsOneWidget);
      expect(tester.getSize(find.byType(AppBar).first).height, 44);
    });
  }

  testWidgets('parada, como siempre: el selector arriba y los filtros debajo del buscador', (tester) async {
    await _abrir(tester, tamano: _parada);
    expect(tester.takeException(), isNull);
    final buscador = _rect(tester, find.descendant(of: find.byType(PanelPuerta), matching: find.byType(TextField)));
    final todos = _rect(tester, find.textContaining('Todos'));
    expect(todos.top, greaterThan(buscador.bottom - 1));
    expect(find.byKey(const ValueKey('pestana_chica_0')), findsNothing);
    expect(tester.getSize(find.byType(AppBar).first).height, 56, reason: 'la barra de siempre');
  });

  for (final tamano in [_acostada, _acostadaGrande, _parada]) {
    for (final letra in [1.0, 1.3]) {
      testWidgets('INGRESAR entero a ${tamano.width.round()}×${tamano.height.round()} con la letra a '
          '$letra', (tester) async {
        await _abrir(tester, tamano: tamano, letra: letra);
        expect(tester.takeException(), isNull, reason: 'nada se sale de su lugar');
        final botones = find.widgetWithText(FilledButton, 'INGRESAR');
        expect(botones, findsWidgets);
        for (final b in botones.evaluate()) {
          final r = tester.getRect(find.byWidget(b.widget));
          final visible = _rect(tester, _lista);
          if (r.bottom < visible.top || r.top > visible.bottom) continue;
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(tamano.width), reason: 'INGRESAR cortado a la derecha');
        }
      });
    }
  }

  testWidgets('acostada, si la lista no se puede leer, el selector de la fiesta sigue a la vista '
      '(revisión del 2-dic)', (tester) async {
    await _abrir(tester, tamano: _acostada, extra: [
      puertaDelEventoProvider.overrideWith(
        (ref, _) => AsyncValue<PuertaDelEvento>.error('no se pudo', StackTrace.empty),
      ),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('No se pudo leer la lista de esta PC.'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget, reason: 'para pasar a otra fiesta');
  });

  testWidgets('dos pantallas de Recepción a la vez (un doble toque en la tarjeta): cada una con '
      'su panel, sin chocar (revisión del 2-dic)', (tester) async {
    await _abrir(
      tester,
      tamano: const Size(1400, 800),
      home: const Row(
        children: [
          Expanded(child: RecepcionUnifiedScreen()),
          Expanded(child: RecepcionUnifiedScreen()),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(PanelPuerta), findsNWidgets(2));
  });

  testWidgets('la lista se recorta debajo de los filtros, con una línea que los separa', (tester) async {
    await _abrir(tester, tamano: _acostada);
    expect(find.ancestor(of: _lista, matching: find.byType(ClipRect)), findsWidgets);
    final linea = find.descendant(of: find.byType(PanelPuerta), matching: find.byType(Divider));
    expect(linea, findsOneWidget);
    expect(_rect(tester, _lista).top, greaterThanOrEqualTo(_rect(tester, linea).bottom - 0.5));
  });

  group('el teclado no se abre solo', () {
    testWidgets('con el dedo: al abrir, el buscador no toma el foco', (tester) async {
      await _abrir(tester, tamano: _acostada);
      expect(_buscador(tester).focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('en la PC sí: se escribe enseguida', (tester) async {
      await _abrir(tester, tamano: const Size(1366, 768), tactil: false);
      expect(_buscador(tester).focusNode.hasFocus, isTrue);
    });

    testWidgets('DESHACER: al cerrarse el cartel, el buscador no vuelve a tomar el foco', (tester) async {
      await _abrir(tester, tamano: _acostada);
      await tester.tap(find.widgetWithText(FilledButton, 'INGRESAR').first);
      await _asentar(tester);
      // La recepcionista toca el buscador (se abre el teclado) y después deshace un ingreso.
      await tester.tap(find.descendant(of: find.byType(PanelPuerta), matching: find.byType(TextField)));
      await _asentar(tester);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.byTooltip('Deshacer el ingreso').first);
      await _asentar(tester);
      await tester.tap(find.text('DESHACER'));
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    // Tocar afuera ya suelta el teclado (`onTapUpOutside`). Estas dos van sin ese toque (el
    // botón se aprieta directo, como con un lápiz o un teclado): lo suelta `_soltarElBuscador`,
    // antes de abrir el cartel o el menú.
    testWidgets('DESHACER apretado sin tocar afuera: el cartel no le devuelve el foco', (tester) async {
      await _abrir(tester, tamano: _acostada);
      await tester.tap(find.widgetWithText(FilledButton, 'INGRESAR').first);
      await _asentar(tester);
      _buscador(tester).focusNode.requestFocus();
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isTrue);
      final deshacer = tester.widget<IconButton>(find
          .ancestor(of: find.byTooltip('Deshacer el ingreso').first, matching: find.byType(IconButton))
          .first);
      deshacer.onPressed!();
      await _asentar(tester);
      await tester.tap(find.text('DESHACER'));
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('el menú "⋯" abierto sin tocar afuera tampoco le devuelve el foco', (tester) async {
      await _abrir(tester, tamano: _acostada);
      _buscador(tester).focusNode.requestFocus();
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isTrue);
      tester
          .state<PopupMenuButtonState<String>>(
              find.byWidgetPredicate((w) => w is PopupMenuButton<String> && w.tooltip == 'Más'))
          .showButtonMenu();
      await _asentar(tester);
      await tester.tapAt(const Offset(5, 5));
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isFalse);
    });

    testWidgets('el menú "⋯" tampoco le devuelve el foco', (tester) async {
      await _abrir(tester, tamano: _acostada);
      await tester.tap(find.descendant(of: find.byType(PanelPuerta), matching: find.byType(TextField)));
      await _asentar(tester);
      await tester.tap(find.byTooltip('Más'));
      await _asentar(tester);
      await tester.tapAt(const Offset(5, 5));
      await _asentar(tester);
      expect(_buscador(tester).focusNode.hasFocus, isFalse);
    });

    testWidgets('girar la tablet no borra la búsqueda ni el filtro, ni abre el teclado', (tester) async {
      await _abrir(tester, tamano: _acostada);
      await tester.enterText(
        find.descendant(of: find.byType(PanelPuerta), matching: find.byType(TextField)),
        'PÉREZ',
      );
      await tester.tap(find.textContaining('Faltan'));
      await _asentar(tester);
      // Se suelta el teclado (toca afuera) y se gira.
      await tester.tapAt(const Offset(5, 300));
      await _asentar(tester);
      tester.view.physicalSize = _parada;
      await _asentar(tester);
      expect(tester.takeException(), isNull);
      expect(_buscador(tester).controller.text, 'PÉREZ');
      final faltan = tester.widget<ChoiceChip>(find.ancestor(
        of: find.textContaining('Faltan'),
        matching: find.byType(ChoiceChip),
      ));
      expect(faltan.selected, isTrue);
      expect(tester.testTextInput.isVisible, isFalse);
    });
  });

  testWidgets('acostada, los botones de la familia van compactos y en una fila debajo del nombre',
      (tester) async {
    await _abrir(tester, tamano: _acostada);
    final sumar = _boton('sumar_silla_');
    final suelta = _boton('silla_suelta_');
    final a = _rect(tester, sumar);
    final b = _rect(tester, suelta);
    expect((a.center.dy - b.center.dy).abs(), lessThan(1), reason: 'en la misma fila');
    expect(a.height, lessThanOrEqualTo(40));
    final nombre = _rect(tester, find.text('ACOSTA, LUCÍA'));
    expect(a.top, greaterThan(nombre.bottom));
  });

  testWidgets('la página del QR acostada en la tablet: la lista con más del 60 % del alto', (tester) async {
    tester.view.physicalSize = _acostada;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ClienteDePrueba()
      ..p = PuertaDelEvento.masivo(alumnos: alumnosDeLaFicha(), invitados: const [])
      ..tel = const [
        TeleDelCelular(numero: 1, conectada: true, evento: eventoMasivo, titulo: 'ESCUELA A'),
        TeleDelCelular(numero: 2, conectada: true, evento: eventoMasivo, titulo: 'ESCUELA A'),
      ]
      ..miTele = 1
      ..centralTele = 'Tele 1';
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: PantallaPuesto(cliente: c),
    ));
    await _asentar(tester);
    expect(tester.takeException(), isNull);
    final alto = _rect(tester, _lista).height;
    expect(alto / _acostada.height, greaterThanOrEqualTo(0.6), reason: 'la lista mide ${alto.round()}');
    // TU TELE en un renglón.
    final rotulo = _rect(tester, find.text('TU TELE · AHÍ SE SALUDA LO QUE MARCÁS'));
    final tele1 = _rect(tester, find.byKey(const ValueKey('tu_tele_1')));
    expect((rotulo.center.dy - tele1.center.dy).abs(), lessThan(14));
  });

  testWidgets('en el celular, los botones como siempre', (tester) async {
    await _abrir(tester, tamano: const Size(390, 844));
    expect(tester.takeException(), isNull);
    final a = _rect(tester, _boton('sumar_silla_'));
    expect(a.height, greaterThanOrEqualTo(36));
    // Uno debajo del otro, como antes; compactos irían en la misma fila.
    final b = _rect(tester, _boton('silla_suelta_'));
    expect(b.top, greaterThanOrEqualTo(a.bottom - 1), reason: 'en el celular, uno debajo del otro');
  });
}
