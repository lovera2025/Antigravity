// El puntero de la tele sobre la pantalla del PIN de verdad (30-nov-2026), al tamaño de la
// tele (960 × 540 puntos a 2 píxeles por punto): para que el usuario vea cómo se mueve con
// las flechas y qué pasa con OK, antes de probarlo en la Quint.
//
//   flutter test tool/puntero_muestra_test.dart --dart-define=salida=build/capturas_puntero
//
// Sin base ni nube: los operadores en memoria (`OperadoresEnPrueba`).

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:arguello_events/features/caja_sesiones/widgets/role_gate_screen.dart';
import 'package:arguello_events/features/dashboard/widgets/actualizar_app.dart';
import 'package:arguello_events/features/tele/puntero_de_la_tele.dart';

import '../test/helpers/operadores_en_memoria.dart';
import 'raiz_del_proyecto.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
String get _carpeta => _salida.isNotEmpty ? _salida : carpetaEnBuild('capturas_puntero').path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUpAll(() async {
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    // Las letras de la app, así la captura se lee (sin esto salen cuadraditos).
    final roboto = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await roboto.load();
    final outfit = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/google_fonts/Outfit-Regular.ttf'))
      ..addFont(rootBundle.load('assets/google_fonts/Outfit-Bold.ttf'));
    await outfit.load();
  });

  testWidgets('el puntero sobre la pantalla del PIN', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    PunteroDeLaTele.olvidar();
    final clave = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: ProviderScope(
        overrides: [
          ...OperadoresEnPrueba().reemplazos,
          versionNuevaEnLaTabletProvider.overrideWith((ref) async => null),
          esTeleProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Roboto'),
          builder: (context, child) => PunteroDeLaTele(child: child!),
          home: const RoleGateScreen(),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    var n = 0;
    Future<void> foto(String que) async {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() async {
        final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final imagen = await boundary.toImage(pixelRatio: 2);
        final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
        Directory(_carpeta).createSync(recursive: true);
        n++;
        File('$_carpeta${Platform.pathSeparator}${n.toString().padLeft(2, '0')}_$que.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await foto('al_entrar_el_puntero_en_el_medio');
    // Hasta MODO JEFE: donde esté, se busca su botón y se lleva el puntero encima.
    final jefe = tester.getCenter(find.byKey(const Key('entrar_jefe')));
    final centro = tester.getCenter(find.byType(RoleGateScreen));
    Future<void> llevar(LogicalKeyboardKey k, double cuanto) async {
      var hecho = 0.0;
      while (hecho < cuanto - 6) {
        await tester.sendKeyEvent(k);
        hecho += MovimientoDelPuntero.pasoInicial;
      }
    }

    final dy = jefe.dy - centro.dy, dx = jefe.dx - centro.dx;
    await llevar(dy >= 0 ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp, dy.abs());
    await llevar(dx >= 0 ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft, dx.abs());
    await foto('con_las_flechas_sobre_modo_jefe');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await foto('ok_abre_el_pin');
    print('── Las imágenes, en $_carpeta');
  });
}
