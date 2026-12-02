// Arnés manual: quién ocupa cada tele (2-dic-2026), en PNG. Sin la base ni la nube: la tele con
// una central quieta y el celular con un cliente de mentira.
//
//   flutter test tool/teles_ocupadas_muestra_test.dart --dart-define=salida=<carpeta>
//
// Salen:
// - Ocupada_1_tele_abajo: el tótem con la línea chica de abajo ("Tele 1 · Juli · desde…").
// - Ocupada_2_tele_menu: el menú, con quién la ocupa y LIBERAR ESTA TELE.
// - Ocupada_3_tele_liberar: el cartel SÍ · NO.
// - Ocupada_4_tele_libre: liberada, la línea de abajo dice "libre".
// - Ocupada_5_celular: el celular que la ocupa ("Ocupás la Tele 1…", "Tele 2 (la tiene Caro)").
// - Ocupada_6_celular_cartel: a quien le tomaron la tele (VOLVER A TOMAR).
// - Ocupada_7_celular_tu_tele: TU TELE con LAS TELES y DESVINCULARME.
// - Ocupada_8_celular_desvinculado: después de DESVINCULARME.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_puesto.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/tele/giro_de_la_tele.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:arguello_events/features/tele/pantalla_tele.dart';
import 'package:arguello_events/features/totem/estilos/fuentes_totem.dart';
import 'package:arguello_events/models/cliente.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:arguello_events/models/invitado.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/helpers/cliente_de_prueba.dart';
import '../test/helpers/puerta_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

final _hoy = DateTime(2026, 12, 4, 21, 40);

class _ModoFijo extends ModoTeleNotifier {
  @override
  ModoTele? build() => const ModoTele(PapelDeLaTele.principal);

  @override
  Future<void> poner(ModoTele? modo) async => state = modo;
}

class _GiroFijo extends GiroDeLaTeleNotifier {
  @override
  int build() => 0;

  @override
  Future<void> poner(int cuartos) async => state = Giro.normal(cuartos);
}

class _FiestaFija extends FiestaDeLaTeleNotifier {
  @override
  String? build() => eventoMasivo;

  @override
  Future<void> elegir(String eventoId) async => state = eventoId;
}

/// La Tele 1 ocupada por Juli desde las 21:40; LIBERAR la deja libre.
class _CentralOcupada extends CentralDeLaPuerta {
  @override
  EstadoCentral build() => const EstadoCentral();

  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '4821',
      puerto: 8787,
      direcciones: const ['192.168.0.10'],
      esTele: comoTele,
      ocupadas: {1: TeleOcupada(nombre: 'Juli', desde: _hoy, conectado: true)},
    );
  }

  @override
  bool liberarTele(int n) {
    state = EstadoCentral(
      eventoId: state.eventoId,
      codigo: state.codigo,
      puerto: state.puerto,
      direcciones: state.direcciones,
      esTele: state.esTele,
    );
    return true;
  }

  @override
  Future<void> apagar() async => state = const EstadoCentral();
}

Evento _escuela(String id, String nombre) => Evento(
      id: id,
      clienteId: 'c0000000-0000-4000-8000-0000000000${id.substring(id.length - 2)}',
      cliente: Cliente(id: 'c0000000-0000-4000-8000-0000000000${id.substring(id.length - 2)}', nombreCompleto: nombre),
      tipo: 'Egresados',
      fechaEvento: DateTime(2026, 12, 4),
      estado: EstadoEvento.confirmado,
      modalidad: 'masivo',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late SupabaseClient supabase;

  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('teles_ocupadas_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  setUpAll(() async {
    supabase = SupabaseClient('http://127.0.0.1:9', 'anon-de-prueba');
    LocalDatabase.cerrarParaLaPrueba();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    final regular = FontLoader('Outfit_regular')
      ..addFont(rootBundle.load('assets/google_fonts/Outfit-Regular.ttf'));
    await regular.load();
    final negrita = FontLoader('Outfit_700')..addFont(rootBundle.load('assets/google_fonts/Outfit-Bold.ttf'));
    await negrita.load();
    await cargarFuentesTotem();
  });

  Future<void> asentar(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    await asentar(tester);
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 1);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final f = File('$carpeta${Platform.pathSeparator}$nombre.png')..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${f.path}');
    });
  }

  testWidgets('la tele', (tester) async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mundo = PuertaEnMemoria(
      supabase,
      alumnos: [alumnoDePrueba('c1000000-0000-4000-8000-000000000001', 'CEIBO, MALENA', mesas: [12])],
    );
    await tester.pumpWidget(mundo.recepcion(
      PantallaTele(ahora: () => _hoy),
      eventos: [_escuela(eventoMasivo, 'ESCUELA DEL CEIBO')],
      builder: (context, child) => RepaintBoundary(key: clave, child: GiroDeLaApp(child: child!)),
      extra: [
        modoTeleProvider.overrideWith(_ModoFijo.new),
        giroDeLaTeleProvider.overrideWith(_GiroFijo.new),
        fiestaDeLaTeleProvider.overrideWith(_FiestaFija.new),
        centralDeLaPuertaProvider.overrideWith(_CentralOcupada.new),
      ],
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    // La ayuda del principio se va a los 12 s.
    await tester.pump(const Duration(seconds: 13));
    await guardar(tester, clave, 'Ocupada_1_tele_abajo');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await guardar(tester, clave, 'Ocupada_2_tele_menu');
    await tester.ensureVisible(find.byKey(const ValueKey('tele_liberar')));
    await tester.tap(find.byKey(const ValueKey('tele_liberar')));
    await guardar(tester, clave, 'Ocupada_3_tele_liberar');
    await tester.tap(find.byKey(const ValueKey('tele_liberar_si')));
    await tester.pump(const Duration(seconds: 9));
    await guardar(tester, clave, 'Ocupada_4_tele_libre');
    expect(tester.takeException(), isNull);
  });

  ClienteDePrueba celular() => ClienteDePrueba()
    ..p = PuertaDelEvento.particular([
      for (final (id, n) in [('p1', 'CEIBO, MALENA'), ('p2', 'ULMO, CELIA'), ('p3', 'TALA, ROSA')])
        Invitado(id: id, eventoId: eventoMasivo, nombreCompleto: n, dni: '', estadoIngreso: EstadoIngreso.pendiente),
    ])
    ..tit = 'ESCUELA DEL CEIBO — Egresados (4/12) · masivo'
    ..tel = [
      TeleDelCelular(
        numero: 1,
        conectada: true,
        evento: eventoMasivo,
        titulo: 'ESCUELA DEL CEIBO',
        ocupada: TeleOcupada(nombre: 'Juli', celular: 'cel-yo', desde: _hoy, conectado: true),
      ),
      TeleDelCelular(
        numero: 2,
        conectada: true,
        evento: eventoMasivo,
        titulo: 'ESCUELA DEL CEIBO',
        ocupada: TeleOcupada(nombre: 'Caro', celular: 'cel-caro', desde: _hoy.subtract(const Duration(minutes: 5)), conectado: true),
      ),
    ]
    ..miTele = 1
    ..centralTele = 'Tele 1';

  Future<GlobalKey> abrirCelular(WidgetTester tester, ClienteDePrueba c) async {
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      // Toda la app, así salen también la hoja y los carteles.
      builder: (context, child) => RepaintBoundary(key: clave, child: child),
      home: PantallaPuesto(cliente: c),
    ));
    await asentar(tester);
    return clave;
  }

  testWidgets('el celular', (tester) async {
    final c = celular();
    var clave = await abrirCelular(tester, c);
    await guardar(tester, clave, 'Ocupada_5_celular');
    await tester.tap(find.byKey(const ValueKey('tu_tele_hoja')));
    await asentar(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('desvincularme')));
    await guardar(tester, clave, 'Ocupada_7_celular_tu_tele');
    await tester.ensureVisible(find.byKey(const ValueKey('desvincularme')));
    await tester.tap(find.byKey(const ValueKey('desvincularme')));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('desvincular_si')));
    await asentar(tester);
    await guardar(tester, clave, 'Ocupada_8_celular_desvinculado');

    // Caro escaneó la Tele 1: la lista dice que la tiene ella.
    final tomada = celular()
      ..perdio = 1
      ..perdioPor = 'Caro';
    tomada.tel = [
      TeleDelCelular(
        numero: 1,
        conectada: true,
        evento: eventoMasivo,
        titulo: 'ESCUELA DEL CEIBO',
        ocupada: TeleOcupada(nombre: 'Caro', celular: 'cel-caro', desde: _hoy.add(const Duration(minutes: 3)), conectado: true),
      ),
      tomada.tel[1],
    ];
    clave = await abrirCelular(tester, tomada);
    await guardar(tester, clave, 'Ocupada_6_celular_cartel');
    expect(tester.takeException(), isNull);
  });
}
