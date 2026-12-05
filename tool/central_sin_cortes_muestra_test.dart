// Arnés manual: la central que no se corta (5-dic-2026), en PNG. Sin la base ni la nube: la
// tele con una central quieta, el cartel de TÓTEM y el celular con un cliente de mentira.
//
//   flutter test tool/central_sin_cortes_muestra_test.dart --dart-define=salida=<carpeta>
//
// Salen:
// - SinCortes_1_cartel_totem: "Usar este equipo como tótem" con dos celulares conectados (una
//   tele de 960 × 540).
// - SinCortes_2_tele_menu: el menú de la Tele 1 ("Es la central de los celulares · 2
//   conectados: Juli, Caro").
// - SinCortes_3_tele_celulares: "Celulares de la puerta", con SACAR LOS QUE NO ESTÁN.
// - SinCortes_4_tele_sacar: "¿Sacar a Pato?" (SÍ · NO).
// - SinCortes_5_celular_sin_tele: una chica que entró por el QR de Recepción, ya con la tele
//   de central: ve todo y "ELEGÍ TU TELE".
// - SinCortes_6_celular_le_tomaron: a quien otra le tomó la tele: la lista sigue a la vista.
// - SinCortes_7_celular_codigo: el código cambió: la lista sigue, con el cartel rojo.
// - SinCortes_8_celular_sacado: "Te sacaron desde la tele".

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/central_puerta.dart' show PuestoConectado;
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_puesto.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/tele/elegir_modo_tele.dart';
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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/helpers/cliente_de_prueba.dart';
import '../test/helpers/puerta_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

final _hoy = DateTime(2026, 12, 4, 21, 40);

class _ModoFijo extends ModoTeleNotifier {
  _ModoFijo([this.inicial = const ModoTele(PapelDeLaTele.principal)]);
  final ModoTele? inicial;
  @override
  ModoTele? build() => inicial;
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

List<PuestoConectado> _celulares() => [
      PuestoConectado(celular: 'cel-juli', nombre: 'Juli', conectado: true, ultimaVez: _hoy, marcados: 14, tele: 1),
      PuestoConectado(celular: 'cel-caro', nombre: 'Caro', conectado: true, ultimaVez: _hoy, marcados: 9),
      PuestoConectado(
        celular: 'cel-pato',
        nombre: 'Pato',
        conectado: false,
        ultimaVez: DateTime(2026, 12, 4, 20, 15),
        marcados: 0,
      ),
    ];

/// La Tele 1 de central, con Juli (que la tomó), Caro (entró por Recepción) y un celular de
/// una prueba de la tarde sin señal.
class _CentralConCelulares extends CentralDeLaPuerta {
  _CentralConCelulares({this.esTele = true});
  final bool esTele;

  @override
  EstadoCentral build() => esTele
      ? const EstadoCentral()
      : EstadoCentral(eventoId: eventoMasivo, codigo: '4821', puerto: 8787, puestos: _celulares().take(2).toList());

  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '4821',
      puerto: 8787,
      direcciones: const ['192.168.0.10'],
      esTele: comoTele,
      puestos: _celulares(),
      ocupadas: {1: TeleOcupada(nombre: 'Juli', celular: 'cel-juli', desde: _hoy, conectado: true)},
    );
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
      : Directory.systemTemp.createTempSync('central_sin_cortes_muestra').path;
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

  testWidgets('el cartel de TÓTEM', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        centralDeLaPuertaProvider.overrideWith(() => _CentralConCelulares(esTele: false)),
        modoTeleProvider.overrideWith(() => _ModoFijo(null)),
        fiestaDeLaTeleProvider.overrideWith(_FiestaFija.new),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        // La letra de los botones (en la app es Roboto; acá, la que viene cargada).
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Outfit_700'),
        builder: (context, child) => RepaintBoundary(key: clave, child: child),
        home: Scaffold(
          backgroundColor: const Color(0xFF141418),
          body: Consumer(
            builder: (context, ref, _) => Center(
              child: TextButton(onPressed: () => elegirModoTele(context, ref), child: const Text('TÓTEM')),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('TÓTEM'));
    await guardar(tester, clave, 'SinCortes_1_cartel_totem');
    expect(tester.takeException(), isNull);
  });

  testWidgets('la tele', (tester) async {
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
        centralDeLaPuertaProvider.overrideWith(_CentralConCelulares.new),
      ],
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(seconds: 13));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await guardar(tester, clave, 'SinCortes_2_tele_menu');
    await tester.ensureVisible(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
    await tester.tap(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
    await guardar(tester, clave, 'SinCortes_3_tele_celulares');
    await tester.tap(find.byKey(const ValueKey('tele_celular_cel-pato')));
    await guardar(tester, clave, 'SinCortes_4_tele_sacar');
    expect(tester.takeException(), isNull);
  });

  ClienteDePrueba celular() => ClienteDePrueba()
    ..p = PuertaDelEvento.particular([
      for (final (id, n, adentro) in [
        ('p1', 'CEIBO, MALENA', true),
        ('p2', 'ULMO, CELIA', true),
        ('p3', 'TALA, ROSA', false),
        ('p4', 'PINO, ANA', false),
      ])
        Invitado(
          id: id,
          eventoId: eventoMasivo,
          nombreCompleto: n,
          dni: '',
          estadoIngreso: adentro ? EstadoIngreso.ingresado : EstadoIngreso.pendiente,
        ),
    ])
    ..marcas = {'p1': 'Juli', 'p2': 'Caro'}
    ..tit = 'ESCUELA DEL CEIBO — Egresados (4/12) · masivo'
    ..n = 'Caro'
    ..tel = [
      TeleDelCelular(
        numero: 1,
        conectada: true,
        evento: eventoMasivo,
        titulo: 'ESCUELA DEL CEIBO',
        ocupada: TeleOcupada(nombre: 'Juli', celular: 'cel-juli', desde: _hoy, conectado: true),
      ),
    ]
    ..centralTele = 'Tele 1';

  Future<GlobalKey> abrirCelular(WidgetTester tester, ClienteDePrueba c) async {
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      builder: (context, child) => RepaintBoundary(key: clave, child: child),
      home: PantallaPuesto(cliente: c),
    ));
    await asentar(tester);
    return clave;
  }

  testWidgets('el celular', (tester) async {
    var clave = await abrirCelular(tester, celular());
    await guardar(tester, clave, 'SinCortes_5_celular_sin_tele');

    final tomada = celular()
      ..miTele = 1
      ..perdio = 1
      ..perdioPor = 'Juli';
    clave = await abrirCelular(tester, tomada);
    await guardar(tester, clave, 'SinCortes_6_celular_le_tomaron');

    final codigo = celular()
      ..e = EstadoDelPuesto.codigoMal
      ..pend = [];
    clave = await abrirCelular(tester, codigo);
    await guardar(tester, clave, 'SinCortes_7_celular_codigo');

    final sacado = celular()..e = EstadoDelPuesto.sacado;
    clave = await abrirCelular(tester, sacado);
    await guardar(tester, clave, 'SinCortes_8_celular_sacado');
    expect(tester.takeException(), isNull);
  });
}
