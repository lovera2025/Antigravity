// Arnés manual (29-nov-2026): **el locutor en el chat de la puerta** y su llegada a la Tele 2,
// en PNG, contra la central de verdad en esta PC (sin base ni nube). Nombres inventados.
//
//   flutter test tool/locutor_chat_muestra_test.dart --dart-define=salida=<carpeta>
//
// Salen:
// - Locutor_1_le_escriben.png: el locutor con el aviso de un mensaje de Juli.
// - Locutor_2_la_conversacion.png: la conversación, con su respuesta.
// - Locutor_3_en_el_chat_de_juli.png: el chat de una recepcionista, con LOCUTOR en la lista.
// - Locutor_4_ya_en_la_tele2.png: la página del locutor ya en la Tele 2.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart' show GuardadoDelCelular;
import 'package:arguello_events/features/recepcion/central/cliente_locutor.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_locutor.dart';
import 'package:arguello_events/features/recepcion/chat/chat_del_puesto.dart';
import 'package:arguello_events/features/recepcion/chat/hoja_chat.dart';
import 'package:arguello_events/features/recepcion/chat/mensaje_de_puesto.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';

import '../test/helpers/central_en_memoria.dart';
import '../test/helpers/puerta_en_memoria.dart' show alumnoDePrueba;

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _evento = eventoDeLaCentral;

class _Navegador implements GuardadoDelCelular {
  final datos = <String, String>{};

  @override
  Future<String?> leer(String clave) async => datos[clave];

  @override
  Future<void> guardar(String clave, String? valor) async {
    if (valor == null) {
      datos.remove(clave);
    } else {
      datos[clave] = valor;
    }
  }
}

Future<void> _guardar(WidgetTester tester, GlobalKey clave, String nombre, String carpeta) async {
  await tester.runAsync(() async {
    final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final imagen = await boundary.toImage(pixelRatio: 2);
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$carpeta${Platform.pathSeparator}$nombre')..writeAsBytesSync(datos!.buffer.asUint8List());
    print('── PNG en: ${f.path}');
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('locutor_chat').path;
  Directory(carpeta).createSync(recursive: true);

  setUpAll(() async {
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    final regular = FontLoader('Outfit_regular')..addFont(rootBundle.load('assets/google_fonts/Outfit-Regular.ttf'));
    await regular.load();
    final negrita = FontLoader('Outfit_700')..addFont(rootBundle.load('assets/google_fonts/Outfit-Bold.ttf'));
    await negrita.load();
    // La letra de los textos sin Outfit (los filtros), la misma que trae la página.
    final roboto = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await roboto.load();
  });

  late PcEnMemoria pc;
  late CentralPuerta central;

  setUp(() {
    pc = PcEnMemoria();
    pc.alumnos
      ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000001', 'BENTEVEO, JOAQUÍN',
          acomp: ['BENTEVEO, MARTA'], institucion: 'ESCUELA DEL CEIBO', evento: _evento))
      ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000002', 'CALANDRIA, MÍA',
          acomp: ['CALANDRIA, ROSA'], institucion: 'ESCUELA DEL CEIBO', evento: _evento))
      ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000003', 'TERO, VALENTÍN',
          institucion: 'ESCUELA DEL CEIBO', evento: _evento));
    // Quien le escribe al locutor: Juli, desde la PC de la recepción.
    central = CentralPuerta(eventoId: _evento, codigo: '4821', codigoLocutor: '7391', pc: pc)..nombreDeLaPc = 'Juli';
    central.ponerPuerta(PuertaDelEvento.masivo(alumnos: pc.alumnos, invitados: const []));
  });

  tearDown(() async => central.cerrar());

  Future<void> esperar(WidgetTester tester, bool Function() listo) async {
    for (var i = 0; i < 250 && !listo(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<(ClienteLocutor, GlobalKey)> abrir(WidgetTester tester, {bool deLaTele1 = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late int puerto;
    await tester.runAsync(() async {
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });
    final c = ClienteLocutor(servidor: Uri.parse('http://127.0.0.1:$puerto/'), guardado: _Navegador());
    await tester.runAsync(() => c.iniciar(codigoDelEnlace: '7391', deLaTele1: deLaTele1));
    final clave = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      // Como `LocutorApp` (lib/puesto_main.dart).
      theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF141418), useMaterial3: true),
      home: RepaintBoundary(key: clave, child: PantallaLocutor(cliente: c)),
    ));
    await esperar(tester, () => c.conectado && c.hayLista && c.chat.conversaciones.length > 1);
    return (c, clave);
  }

  Future<void> cerrar(WidgetTester tester, ClienteLocutor c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('al locutor le escriben, y contesta', (tester) async {
    final (c, clave) = await abrir(tester);
    await tester.runAsync(() async {
      central.mandarDesdeLaPc(MensajeDePuesto(
        id: 'pc-1',
        de: kPuestoDeLaPc,
        deNombre: 'Juli',
        para: c.chat.yo,
        texto: 'Llegó la familia de la 12, nombrala que está en la puerta',
        hora: DateTime.now(),
      ));
    });
    await esperar(tester, () => find.byKey(const ValueKey('aviso_del_chat')).evaluate().isNotEmpty);
    await _guardar(tester, clave, 'Locutor_1_le_escriben.png', carpeta);

    await tester.tap(find.byKey(const ValueKey('aviso_del_chat')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('texto_del_chat')), 'Ok, la nombro ahora');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('enviar_chat')));
    await esperar(tester, () => find.text('Ok, la nombro ahora').evaluate().isNotEmpty);
    // La conversación es un diálogo encima de la pantalla: se guarda la ventana entera.
    final todo = GlobalKey();
    await _guardarLaVentana(tester, todo, 'Locutor_2_la_conversacion.png', carpeta);
    await cerrar(tester, c);
  });

  testWidgets('el chat de una recepcionista, con LOCUTOR en la lista', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = ChatDelPuesto(yo: 'cel-juli', nombre: 'Juli', enviar: (_) {})
      ..ponerPuestos([
        const PuestoDelChat(id: kPuestoDeLaPc, nombre: 'PC', conectado: true),
        const PuestoDelChat(id: 'cel-caro', nombre: 'Caro', conectado: true),
        PuestoDelChat(id: idDelLocutorEnElChat('loc-1'), nombre: kNombreDelLocutor, conectado: true, locutor: true),
      ]);
    addTearDown(chat.dispose);
    final clave = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: RepaintBoundary(
        key: clave,
        child: Scaffold(backgroundColor: const Color(0xFF141418), body: SafeArea(child: HojaChat(chat: chat))),
      ),
    ));
    await tester.pumpAndSettle();
    await _guardar(tester, clave, 'Locutor_3_en_el_chat_de_juli.png', carpeta);
  });

  testWidgets('la página del locutor, ya en la Tele 2', (tester) async {
    final (c, clave) = await abrir(tester, deLaTele1: true);
    await _guardar(tester, clave, 'Locutor_4_ya_en_la_tele2.png', carpeta);
    await cerrar(tester, c);
  });
}

/// La ventana entera (con los diálogos encima): la capa de la app.
Future<void> _guardarLaVentana(WidgetTester tester, GlobalKey _, String nombre, String carpeta) async {
  await tester.runAsync(() async {
    final capa = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final tam = tester.view.physicalSize / tester.view.devicePixelRatio;
    final imagen = await capa.toImage(Offset.zero & tam, pixelRatio: 2);
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$carpeta${Platform.pathSeparator}$nombre')..writeAsBytesSync(datos!.buffer.asUint8List());
    print('── PNG en: ${f.path}');
  });
}
