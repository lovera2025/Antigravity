// Muestra (6-dic-2026, la foto de la tele): "SUMAR UN CELULAR" en una tele (960×540) con
// el locutor abierto. Antes se cortaba abajo; ahora baja solo hasta el QR del locutor y se
// llega hasta lo último.
//
//   flutter test tool/sumar_celular_tele_muestra_test.dart --dart-define=salida=<carpeta>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/recepcion_unified_screen.dart';
import 'package:arguello_events/features/totem/estilos/fuentes_totem.dart';

import '../test/helpers/puerta_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

class _CentralPrendida extends CentralDeLaPuerta {
  @override
  EstadoCentral build() => const EstadoCentral();

  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '8436',
      codigoLocutor: '7391',
      puerto: 8787,
      direcciones: const ['192.168.1.43'],
    );
  }

  @override
  Future<void> reanudar(String eventoId) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late SupabaseClient supabase;

  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('sumar_celular_tele').path;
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

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 2);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final f = File('$carpeta${Platform.pathSeparator}$nombre.png')..writeAsBytesSync(datos!.buffer.asUint8List());
      // ignore: avoid_print
      print('── PNG en: ${f.path}');
    });
  }

  testWidgets('SUMAR UN CELULAR en la tele, con el locutor', (tester) async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mundo = PuertaEnMemoria(supabase, alumnos: [
      alumnoDePrueba('c1000000-0000-4000-8000-000000000001', 'CEIBO, MALENA', mesas: [12]),
    ]);
    addTearDown(mundo.motor.bajo.close);
    await tester.pumpWidget(mundo.recepcion(
      const RecepcionUnifiedScreen(),
      elegido: eventoMasivo,
      tema: ThemeData(brightness: Brightness.light, fontFamily: FuentesTotem.linea, useMaterial3: true),
      builder: (context, child) => RepaintBoundary(key: clave, child: child!),
      extra: [centralDeLaPuertaProvider.overrideWith(_CentralPrendida.new)],
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('CELULARES'));
    await guardar(tester, clave, '1_sumar_un_celular');
    await tester.tap(find.byKey(const Key('sumar_al_locutor')));
    await guardar(tester, clave, '2_al_tocar_sumar_al_locutor');
    final desplaza = tester
        .state<ScrollableState>(find
            .descendant(of: find.byKey(const Key('sumar_celular_desplaza')), matching: find.byType(Scrollable))
            .first)
        .position;
    desplaza.jumpTo(desplaza.maxScrollExtent);
    await guardar(tester, clave, '3_hasta_abajo');
    expect(tester.takeException(), isNull);
  });
}
