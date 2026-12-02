// Arnés manual: Recepción en la tablet de los videos (2-dic-2026), en PNG. Sin la base ni la
// nube.
//
//   flutter test tool/recepcion_tablet_muestra_test.dart --dart-define=salida=<carpeta>
//
// Salen:
// - Tablet_1_app_acostada / Tablet_2_app_parada: Recepción de la app (853×533 y 533×853).
// - Tablet_3_pagina_acostada / Tablet_4_pagina_parada: la página del QR en la tablet.
// - Tablet_5_celular: la página del QR en un celular (390×844), que no cambia.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:arguello_events/features/common/utils/pantalla_tactil.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_puesto.dart';
import 'package:arguello_events/features/recepcion/recepcion_unified_screen.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/totem/estilos/fondo_totem.dart';
import 'package:arguello_events/features/totem/estilos/fuentes_totem.dart';
import 'package:arguello_events/features/totem/repositories/totem_config_repository.dart';
import 'package:arguello_events/models/totem_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/helpers/cliente_de_prueba.dart';
import '../test/helpers/ficha_de_prueba.dart';
import '../test/helpers/personalizar_en_memoria.dart' show RepoTotemEnMemoria;
import '../test/helpers/puerta_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late SupabaseClient supabase;
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('recepcion_tablet').path;
  Directory(carpeta).createSync(recursive: true);

  setUpAll(() async {
    supabase = SupabaseClient('http://127.0.0.1:9', 'anon-de-prueba');
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    final regular = FontLoader('Outfit_regular')
      ..addFont(rootBundle.load('assets/google_fonts/Outfit-Regular.ttf'));
    await regular.load();
    final negrita = FontLoader('Outfit_700')..addFont(rootBundle.load('assets/google_fonts/Outfit-Bold.ttf'));
    await negrita.load();
    final oswald = FontLoader('Oswald_700')..addFont(rootBundle.load('assets/google_fonts/Oswald-Bold.ttf'));
    try {
      await oswald.load();
    } catch (_) {}
    await cargarFuentesTotem();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FondoTotem.precargar();
  });

  Future<void> asentar(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 40));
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

  Future<GlobalKey> app(WidgetTester tester, Size tamano) async {
    final clave = GlobalKey();
    final mundo = PuertaEnMemoria(supabase, alumnos: alumnosDeLaFicha());
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(mundo.motor.bajo.close);
    final extra = <Override>[
      totemConfigRepositoryProvider.overrideWithValue(RepoTotemEnMemoria()),
      pantallaTactilProvider.overrideWithValue(true),
    ];
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: mundo.recepcion(
        const RecepcionUnifiedScreen(),
        elegido: eventoMasivo,
        extra: extra,
        config: const {eventoMasivo: TotemConfig(eventoId: eventoMasivo, titulo: 'PROMOCIÓN 2026')},
        tema: ThemeData(brightness: Brightness.dark, fontFamily: FuentesTotem.linea, useMaterial3: true),
      ),
    ));
    await asentar(tester);
    return clave;
  }

  ClienteDePrueba celular() => ClienteDePrueba()
    ..p = PuertaDelEvento.masivo(alumnos: alumnosDeLaFicha(), invitados: const [])
    ..tit = 'ESCUELA DEL CEIBO — Egresados (4/12) · masivo'
    ..tel = const [
      TeleDelCelular(numero: 1, conectada: true, evento: eventoMasivo, titulo: 'ESCUELA DEL CEIBO'),
      TeleDelCelular(numero: 2, conectada: true, evento: eventoMasivo, titulo: 'ESCUELA DEL CEIBO'),
    ]
    ..miTele = 1
    ..centralTele = 'Tele 1';

  Future<GlobalKey> pagina(WidgetTester tester, Size tamano) async {
    final clave = GlobalKey();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      builder: (context, child) => RepaintBoundary(key: clave, child: child),
      home: PantallaPuesto(cliente: celular()),
    ));
    await asentar(tester);
    return clave;
  }

  testWidgets('la app', (tester) async {
    var clave = await app(tester, const Size(853, 533));
    await guardar(tester, clave, 'Tablet_1_app_acostada');
    clave = await app(tester, const Size(533, 853));
    await guardar(tester, clave, 'Tablet_2_app_parada');
  });

  testWidgets('la página del QR', (tester) async {
    var clave = await pagina(tester, const Size(853, 533));
    await guardar(tester, clave, 'Tablet_3_pagina_acostada');
    clave = await pagina(tester, const Size(533, 853));
    await guardar(tester, clave, 'Tablet_4_pagina_parada');
    clave = await pagina(tester, const Size(390, 844));
    await guardar(tester, clave, 'Tablet_5_celular');
  });
}
