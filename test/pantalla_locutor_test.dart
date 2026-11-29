import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart' show GuardadoDelCelular;
import 'package:arguello_events/features/recepcion/central/cliente_locutor.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_locutor.dart';
import 'package:arguello_events/features/recepcion/chat/mensaje_de_puesto.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/models/como_lo_nombran.dart';

import 'helpers/central_en_memoria.dart';
import 'helpers/puerta_en_memoria.dart' show alumnoDePrueba;

/// **La pantalla del locutor** (28-nov-2026), contra la central de verdad en esta PC.
const _evento = eventoDeLaCentral;
const _ana = 'a0000000-0000-4000-8000-000000000001';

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

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late PcEnMemoria pc;
  late CentralPuerta central;

  setUp(() {
    pc = PcEnMemoria();
    pc.alumnos
      ..add(alumnoDePrueba(_ana, 'CEIBO, ANA', acomp: ['ULMO, CELIA'], institucion: 'ESCUELA NORMAL', evento: _evento))
      ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000002', 'SAUCE, PEDRO',
          institucion: 'INSTITUTO SUR', evento: _evento));
    central = CentralPuerta(eventoId: _evento, codigo: '4821', codigoLocutor: '7391', pc: pc);
  });

  tearDown(() async => central.cerrar());

  PuertaDelEvento lista({bool nombrada = false}) => PuertaDelEvento.masivo(
        alumnos: pc.alumnos,
        invitados: const [],
        nombres: {
          if (nombrada)
            _ana: ComoLoNombran.para(
              eventoId: _evento,
              contratoAlumnoId: _ana,
              alumno: 'Ani',
              alumnoCargado: 'CEIBO, ANA',
              ahora: DateTime.now(),
            ),
        },
      );

  Future<void> esperar(WidgetTester tester, bool Function() listo, {String que = ''}) async {
    for (var i = 0; i < 250 && !listo(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(listo(), isTrue, reason: que);
  }

  Future<ClienteLocutor> abrir(WidgetTester tester, {String? codigo = '7391', Size tam = const Size(390, 1400)}) async {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late int puerto;
    await tester.runAsync(() async {
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });
    final c = ClienteLocutor(servidor: Uri.parse('http://127.0.0.1:$puerto/'), guardado: _Navegador());
    await tester.runAsync(() => c.iniciar(codigoDelEnlace: codigo));
    await tester.pumpWidget(MaterialApp(home: PantallaLocutor(cliente: c)));
    await tester.pump();
    return c;
  }

  Future<void> cerrar(WidgetTester tester, ClienteLocutor c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('la lista: institución, egresado y acompañantes; A+ agranda la letra', (tester) async {
    central.ponerPuerta(lista());
    final c = await abrir(tester);
    await esperar(tester, () => find.text('ANA CEIBO').evaluate().isNotEmpty, que: 'la lista');
    expect(find.text('ESCUELA NORMAL'), findsWidgets, reason: 'el título y su chip');
    expect(find.text('CELIA ULMO'), findsOneWidget);
    expect(find.text('Conectado'), findsOneWidget);
    final antes = tester.widget<Text>(find.text('ANA CEIBO')).style!.fontSize!;
    await tester.tap(find.byKey(const Key('locutor_mas')));
    await tester.pump();
    expect(tester.widget<Text>(find.text('ANA CEIBO')).style!.fontSize, greaterThan(antes));
    expect(tester.takeException(), isNull);
    await cerrar(tester, c);
  });

  testWidgets('lo cambiado: NUEVO hasta tocarlo, lo cargado chico al lado, CAMBIADOS y el buscador', (tester) async {
    central.ponerPuerta(lista());
    final c = await abrir(tester);
    await esperar(tester, () => find.text('ANA CEIBO').evaluate().isNotEmpty);
    central.ponerPuerta(lista(nombrada: true));
    await esperar(tester, () => find.text('Ani').evaluate().isNotEmpty, que: 'el nombre nuevo, sin recargar');
    expect(find.byKey(const Key('locutor_aviso')), findsOneWidget);
    expect(find.text('cargado: CEIBO, ANA'), findsOneWidget);
    expect(find.byKey(const Key('locutor_nuevo_$_ana')), findsOneWidget);
    await tester.tap(find.text('Ani'));
    await tester.pump();
    expect(find.byKey(const Key('locutor_nuevo_$_ana')), findsNothing, reason: 'tocarlo lo da por visto');

    await tester.tap(find.byKey(const Key('locutor_cambiadas')));
    await tester.pump();
    expect(find.text('PEDRO SAUCE'), findsNothing);
    expect(find.text('Ani'), findsOneWidget);
    await tester.tap(find.byKey(const Key('locutor_cambiadas')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('locutor_buscar')), 'sauce');
    await tester.pump();
    expect(find.text('PEDRO SAUCE'), findsOneWidget);
    expect(find.text('Ani'), findsNothing);
    await tester.pump(const Duration(seconds: 9));
    expect(find.byKey(const Key('locutor_aviso')), findsNothing, reason: 'el aviso se va solo');
    await cerrar(tester, c);
  });

  testWidgets('sin conexión: la franja lo dice y la lista sigue a la vista', (tester) async {
    central.ponerPuerta(lista());
    final c = await abrir(tester);
    await esperar(tester, () => find.text('ANA CEIBO').evaluate().isNotEmpty);
    await tester.runAsync(central.cerrar);
    await esperar(tester, () => c.estado == EstadoDelLocutor.sinConexion, que: 'sin conexión');
    await tester.pump();
    expect(find.byKey(const Key('locutor_franja')), findsOneWidget);
    expect(find.textContaining('Sin conexión con la PC'), findsOneWidget);
    expect(find.text('ANA CEIBO'), findsOneWidget);
    await cerrar(tester, c);
    central = CentralPuerta(eventoId: _evento, codigo: '4821', pc: pc);
  });

  testWidgets('sin código lo pide', (tester) async {
    final c = await abrir(tester, codigo: null);
    expect(find.byKey(const Key('locutor_pide_codigo')), findsOneWidget);
    expect(find.byKey(const Key('locutor_entrar')), findsOneWidget);
    await cerrar(tester, c);
  });

  testWidgets('una fiesta particular no tiene lista para el locutor', (tester) async {
    central.ponerPuerta(PuertaDelEvento.particular(const []));
    final c = await abrir(tester);
    await esperar(tester, () => find.byKey(const Key('locutor_sin_lista')).evaluate().isNotEmpty);
    await cerrar(tester, c);
  });

  // ── El chat de la puerta (29-nov-2026) ──

  testWidgets('el chat: el botón arriba, el aviso debajo del encabezado y contestar desde ahí', (tester) async {
    central.ponerPuerta(lista());
    final alaPc = <MensajeDePuesto>[];
    central.alLlegarALaPc = alaPc.add;
    final c = await abrir(tester);
    await esperar(tester, () => find.text('ANA CEIBO').evaluate().isNotEmpty);
    await esperar(tester, () => c.chat.conversaciones.any((x) => x.id == kPuestoDeLaPc), que: 'la lista del chat');
    expect(find.byKey(const ValueKey('boton_chat')), findsOneWidget);

    await tester.runAsync(() async {
      central.mandarDesdeLaPc(MensajeDePuesto(
        id: 'pc-1',
        de: kPuestoDeLaPc,
        deNombre: 'Juli',
        para: c.chat.yo,
        texto: 'Nombrá a la familia de la 12',
        hora: DateTime.now(),
      ));
    });
    await esperar(tester, () => find.byKey(const ValueKey('aviso_del_chat')).evaluate().isNotEmpty, que: 'el aviso');
    expect(find.byKey(const ValueKey('chat_sin_leer')), findsOneWidget);
    // Debajo del encabezado: arriba de la lista, no encima.
    final aviso = tester.getRect(find.byKey(const ValueKey('aviso_del_chat')));
    expect(aviso.top, greaterThan(tester.getRect(find.byKey(const Key('locutor_pastilla'))).bottom));
    expect(aviso.bottom, lessThanOrEqualTo(tester.getRect(find.text('ANA CEIBO')).top));

    await tester.tap(find.byKey(const ValueKey('aviso_del_chat')));
    await tester.pumpAndSettle();
    expect(find.text('Nombrá a la familia de la 12'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('texto_del_chat')), 'Ok, ya la nombro');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('enviar_chat')));
    await tester.pump();
    await esperar(tester, () => alaPc.any((m) => m.texto == 'Ok, ya la nombro'), que: 'la respuesta en la PC');
    expect(alaPc.last.deNombre, 'Locutor');
    expect(tester.takeException(), isNull);
    await cerrar(tester, c);
  });

  testWidgets('en un celular de 360 entra el encabezado con el chat, también esperando la lista', (tester) async {
    final c = await abrir(tester, tam: const Size(360, 780));
    await esperar(tester, () => c.conectado && c.esperando, que: 'conectado, esperando la lista');
    await tester.pump();
    expect(find.byKey(const ValueKey('boton_chat')), findsOneWidget);
    expect(find.byKey(const Key('locutor_mas')), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'nada se sale del encabezado');
    await cerrar(tester, c);
  });

  testWidgets('el salto a la Tele 2: llegó desde la Tele 1, lo dice un rato', (tester) async {
    central.ponerPuerta(lista());
    late int puerto;
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });
    final c = ClienteLocutor(servidor: Uri.parse('http://127.0.0.1:$puerto/'), guardado: _Navegador());
    await tester.runAsync(() => c.iniciar(codigoDelEnlace: '7391', deLaTele1: true));
    await tester.pumpWidget(MaterialApp(home: PantallaLocutor(cliente: c)));
    await tester.pump();
    expect(find.byKey(const Key('locutor_llegada')), findsOneWidget);
    expect(find.text('Ahora estás en la Tele 2: no hace falta escanear.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('locutor_llegada')));
    await tester.pump();
    expect(find.byKey(const Key('locutor_llegada')), findsNothing);
    await cerrar(tester, c);
  });
}
