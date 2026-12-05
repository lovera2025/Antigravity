import 'dart:async';
import 'dart:convert';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/codigo_central.dart';
import 'package:arguello_events/features/recepcion/central/central_puerta.dart' show PuestoConectado;
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/core/services/app_update_checker.dart';
import 'package:arguello_events/features/tele/actualizar_la_tele.dart';
import 'package:arguello_events/features/tele/calidad_de_la_tele.dart';
import 'package:arguello_events/features/tele/cliente_de_la_tele.dart';
import 'package:arguello_events/features/tele/giro_de_la_tele.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:arguello_events/features/tele/pantalla_tele.dart';
import 'package:arguello_events/features/tele/tele_segunda_provider.dart';
import 'package:arguello_events/features/tele/toma_la_lista.dart';
import 'package:arguello_events/features/totem/widgets/totem_local.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'helpers/puerta_en_memoria.dart';

/// La Tele 1 vista desde la Tele 2, sin red (29-nov-2026): apenas se conecta le
/// manda los códigos, como `CentralPuerta`.
class _CanalDeLaTele1 implements WebSocketChannel {
  /// [apagada]: la Tele 1 no está (29-nov-2026): el canal se cierra enseguida.
  _CanalDeLaTele1(String evento, {bool apagada = false}) {
    if (apagada) {
      scheduleMicrotask(_entra.close);
      return;
    }
    _entra.add(jsonEncode({
      't': 'central',
      'codigo': '4821',
      'codigoLocutor': '7391',
      'evento': evento,
      'escuelas': [evento],
    }));
  }

  final _entra = StreamController<dynamic>();

  /// Se apaga la Tele 1.
  void cortar() => unawaited(_entra.close());

  @override
  Stream<dynamic> get stream => _entra.stream;

  @override
  WebSocketSink get sink => _SinSalida();

  @override
  Future<void> get ready => Future<void>.value();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _SinSalida implements WebSocketSink {
  @override
  void add(dynamic data) {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// La pantalla de la tele (24-nov-2026), entera, con la fiesta y la lista en
/// memoria y manejada con las teclas del control.
class _ModoFijo extends ModoTeleNotifier {
  _ModoFijo(this.inicial);
  final ModoTele inicial;
  final puestos = <ModoTele?>[];

  @override
  ModoTele? build() => inicial;

  @override
  Future<void> poner(ModoTele? modo) async {
    puestos.add(modo);
    state = modo;
  }
}

/// La escuela de la tele, sin escribir las preferencias.
class _FiestaFija extends FiestaDeLaTeleNotifier {
  _FiestaFija(this.inicial);
  final String? inicial;

  @override
  String? build() => inicial;

  @override
  Future<void> elegir(String eventoId) async => state = eventoId;
}

/// El giro de la tele, sin escribir las preferencias.
class _GiroFijo extends GiroDeLaTeleNotifier {
  _GiroFijo(this.inicial);
  final int inicial;

  @override
  int build() => inicial;

  @override
  Future<void> poner(int cuartos) async => state = Giro.normal(cuartos);
}

final _hoy = DateTime(2026, 12, 12, 21, 40);
late SupabaseClient _supabase;

void main() {
  setUpAll(() {
    // Fuera de la zona de cada prueba: el reloj de su sesión no queda pendiente.
    _supabase = SupabaseClient('http://127.0.0.1:9', 'anon-de-prueba');
    GoogleFonts.config.allowRuntimeFetching = false;
    LocalDatabase.cerrarParaLaPrueba();
  });

  late _ModoFijo modo;
  late _GiroFijo giro;
  late _FiestaFija fiestaFija;
  late PuertaEnMemoria mundo;

  Future<void> abrir(
    WidgetTester tester, {
    PapelDeLaTele papel = PapelDeLaTele.principal,
    bool conDiagnostico = false,
    Map<String, Object> preferencias = const {},
    int cuartos = 0,
    List<Evento>? eventos,
    String? fiesta,
    CentralDeLaPuerta Function() central = _CentralQuieta.new,
    String? direccion,
    List<Override> otros = const [],
    DateTime Function()? ahora,
  }) async {
    SharedPreferences.setMockInitialValues(preferencias);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    modo = _ModoFijo(ModoTele(papel, direccionAMano: direccion));
    giro = _GiroFijo(cuartos);
    fiestaFija = _FiestaFija(fiesta);
    mundo = PuertaEnMemoria(
      _supabase,
      alumnos: [alumnoDePrueba('c1000000-0000-4000-8000-000000000001', 'PÉREZ, JUAN', mesas: [12])],
    );
    await tester.pumpWidget(mundo.recepcion(
      PantallaTele(ahora: ahora ?? () => _hoy, conDiagnostico: conDiagnostico),
      eventos: eventos ?? [eventoDePrueba(eventoMasivo, 'masivo')],
      // Como en la app: todo girado como la tele.
      builder: (context, child) => GiroDeLaApp(child: child!),
      extra: [
        modoTeleProvider.overrideWith(() => modo),
        giroDeLaTeleProvider.overrideWith(() => giro),
        fiestaDeLaTeleProvider.overrideWith(() => fiestaFija),
        // La central de verdad no se prende acá (eso lo prueba
        // `tele_central_test`): solo se mira lo que la tele muestra.
        centralDeLaPuertaProvider.overrideWith(central),
        ...otros,
      ],
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> tecla(WidgetTester tester, LogicalKeyboardKey k) async {
    // Atrás del control de una tele Android llega como "volver" del sistema,
    // no como tecla: lo atiende el PopScope de la pantalla.
    if (k == LogicalKeyboardKey.goBack) {
      await tester.binding.handlePopRoute();
    } else {
      await tester.sendKeyEvent(k);
    }
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('OK del control abre el menú; Atrás lo cierra', (tester) async {
    await abrir(tester);
    expect(find.text('TELE 1'), findsNothing);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('TELE 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_sumar_celular')), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.goBack);
    expect(find.text('TELE 1'), findsNothing);
    // Esc del teclado, igual.
    await tecla(tester, LogicalKeyboardKey.enter);
    expect(find.text('TELE 1'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.escape);
    expect(find.text('TELE 1'), findsNothing);
  });

  // En la Quint (Android 15 o anterior) Atrás llega como tecla y, al soltarla, también
  // como el "volver" del sistema. Atendido dos veces, el menú se cerraba y se volvía a
  // abrir: "no sale" (30-nov-2026).
  Future<void> atrasComoEnLaQuint(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape, platform: 'android');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape, platform: 'android');
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('Atrás como en la Quint (tecla y volver): un solo paso', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('TELE 1'), findsOneWidget);
    await atrasComoEnLaQuint(tester);
    expect(find.text('TELE 1'), findsNothing, reason: 'el menú se cierra y queda cerrado');
    await atrasComoEnLaQuint(tester);
    expect(find.text('TELE 1'), findsOneWidget, reason: 'sobre el tótem, Atrás abre el menú una vez');
    // Desde un panel vuelve un solo nivel: al menú, no al tótem.
    await tester.ensureVisible(find.byKey(const ValueKey('tele_salir')));
    await tester.tap(find.byKey(const ValueKey('tele_salir')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('PIN del jefe'), findsOneWidget);
    await atrasComoEnLaQuint(tester);
    expect(find.text('PIN del jefe'), findsNothing);
    expect(find.text('TELE 1'), findsOneWidget, reason: 'del PIN vuelve al menú, un solo nivel');
  });

  testWidgets('con el control se recorre el menú y se elige con OK', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    // Arranca en "Sumar un celular"; flecha abajo va a "La fiesta".
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('LA FIESTA'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.goBack);
    expect(find.text('TELE 1'), findsOneWidget);
  });

  /// Escribe [texto] con el teclado de la tele (tocando sus teclas).
  Future<void> escribir(WidgetTester tester, String texto) async {
    for (final c in texto.split('')) {
      final k = switch (c) {
        '.' => 'tecla_punto',
        ':' => 'tecla_dos_puntos',
        _ => 'tecla_$c',
      };
      await tester.ensureVisible(find.byKey(ValueKey(k)));
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
  }

  Future<void> listo(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('tecla_listo')));
    await tester.tap(find.byKey(const ValueKey('tecla_listo')));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('salir del modo tele pide el PIN del jefe: con otro, la tele sigue', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_salir')));
    await tester.tap(find.byKey(const ValueKey('tele_salir')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('PIN del jefe'), findsOneWidget);
    // Con el teclado de la tele, no el del sistema (el de Google TV no gira).
    expect(find.byType(TextField), findsNothing);
    await escribir(tester, '1111');
    expect(find.text('••••'), findsOneWidget, reason: 'el PIN no se ve');
    await listo(tester);
    expect(find.text('Ese no es el PIN del jefe.'), findsOneWidget);
    expect(modo.puestos, isEmpty);
    // Atrás vuelve al menú, sin salir.
    await tecla(tester, LogicalKeyboardKey.goBack);
    expect(find.text('TELE 1'), findsOneWidget);
    expect(modo.puestos, isEmpty);
  });

  testWidgets('salir del modo tele no apaga la central: los celulares siguen (5-dic-2026)', (tester) async {
    final central = _CentralConCelulares();
    await abrir(tester, central: () => central);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Los celulares siguen conectados a esta tele.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_salir')));
    await tester.tap(find.byKey(const ValueKey('tele_salir')));
    await tester.pump(const Duration(milliseconds: 300));
    await escribir(tester, '2026');
    await listo(tester);
    expect(modo.puestos, [null]);
    expect(central.apagadas, 0, reason: 'la central sigue prendida');
  });

  testWidgets('Celulares de la puerta: quiénes están, y SACAR con SÍ · NO (5-dic-2026)', (tester) async {
    final central = _CentralConCelulares();
    await abrir(tester, central: () => central);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(
      find.text('Es la central de los celulares · 1 conectado: Juli'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
    await tester.tap(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('CELULARES DE LA PUERTA'), findsOneWidget);
    expect(find.text('Juli · en línea · tiene la Tele 1 · marcó 12'), findsOneWidget);
    expect(find.text('Caro · sin señal desde las 21:10 · marcó 3'), findsOneWidget);
    // Sacar a Caro: pregunta antes, y NO no saca.
    await tester.tap(find.byKey(const ValueKey('tele_celular_cel-caro')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('¿Sacar a Caro?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tele_sacar_no')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(central.sacados, isEmpty);
    await tester.tap(find.byKey(const ValueKey('tele_celular_cel-caro')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tele_sacar_si')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(central.sacados, ['cel-caro']);
    expect(find.text('CELULARES DE LA PUERTA'), findsOneWidget, reason: 'vuelve a la lista');
    expect(find.textContaining('Caro ·'), findsNothing, reason: 'la lista se actualiza al instante');
    // Atrás: al menú.
    await tecla(tester, LogicalKeyboardKey.goBack);
    expect(find.text('TELE 1'), findsOneWidget);
  });

  testWidgets('con el PIN del jefe sale del modo tele', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_salir')));
    await tester.tap(find.byKey(const ValueKey('tele_salir')));
    await tester.pump(const Duration(milliseconds: 300));
    await escribir(tester, '2026');
    await listo(tester);
    expect(modo.puestos, [null]);
  });

  // La versión nueva en la tele (30-nov-2026): un renglón en el menú, con el PIN del jefe.
  const nueva = AppUpdateInfo(
    currentVersion: '6.9.6',
    latestVersion: '6.9.7',
    releaseUrl: 'https://x/r',
    apkDownloadUrl: 'https://x/Junior.Eventos.v6.9.7.32.bits.apk',
    hayNueva: true,
    notes: '',
  );

  Future<List<String>> abrirConVersionNueva(WidgetTester tester, {String contesta = InstalarEnLaTele.instalador}) async {
    final pedidos = <String>[];
    await abrir(tester, otros: [
      versionNuevaEnLaTeleProvider.overrideWith((ref) async => nueva),
      instalarEnLaTeleProvider.overrideWithValue((url, avance) async {
        pedidos.add(url);
        avance(1);
        return contesta;
      }),
    ]);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 300));
    return pedidos;
  }

  Future<void> tocarInstalar(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('tele_instalar')));
    await tester.tap(find.byKey(const ValueKey('tele_instalar')));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('con el control se baja por todo el menú hasta la versión nueva y Volver al tótem: '
      'lo que tiene el foco siempre se ve (2-dic-2026)', (tester) async {
    final central = _CentralOcupada();
    await abrir(tester, central: () => central, otros: [
      versionNuevaEnLaTeleProvider.overrideWith((ref) async => nueva),
    ]);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 300));
    final alto = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final vistos = <String>{};
    for (var i = 0; i < 20; i++) {
      final foco = FocusManager.instance.primaryFocus!;
      final r = foco.rect;
      expect(r.top, greaterThanOrEqualTo(-0.5), reason: 'lo que tiene el foco se ve (arriba)');
      expect(r.bottom, lessThanOrEqualTo(alto + 0.5), reason: 'lo que tiene el foco se ve (abajo)');
      final clave = foco.context?.findAncestorWidgetOfExactType<Padding>()?.key ??
          foco.context?.widget.key;
      if (clave is ValueKey<String>) vistos.add(clave.value);
      for (final e in [foco.context!]) {
        e.visitAncestorElements((a) {
          final k = a.widget.key;
          if (k is ValueKey<String> && k.value.startsWith('tele_')) {
            vistos.add(k.value);
            return false;
          }
          return true;
        });
      }
      await tecla(tester, LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(vistos, containsAll(['tele_liberar', 'tele_instalar', 'tele_cerrar']));
  });

  testWidgets('sin versión nueva, el menú no tiene el renglón de instalar', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('TELE 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_instalar')), findsNothing);
  });

  testWidgets('INSTALAR pide el PIN del jefe: con otro, no se baja nada', (tester) async {
    final pedidos = await abrirConVersionNueva(tester);
    expect(find.text('Versión nueva 6.9.7 · INSTALAR (PIN del jefe)'), findsOneWidget);
    await tocarInstalar(tester);
    expect(find.text('PIN del jefe'), findsOneWidget);
    await escribir(tester, '1111');
    await listo(tester);
    expect(find.text('Ese no es el PIN del jefe.'), findsOneWidget);
    expect(pedidos, isEmpty);
  });

  testWidgets('con el PIN del jefe baja el APK de la tele y abre el instalador', (tester) async {
    final pedidos = await abrirConVersionNueva(tester);
    await tocarInstalar(tester);
    await escribir(tester, '2026');
    await listo(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(pedidos, ['https://x/Junior.Eventos.v6.9.7.32.bits.apk']);
    expect(find.text('Se abrió el instalador: apretá INSTALAR.'), findsOneWidget);
  });

  testWidgets('sin el permiso de Android, dice cómo seguir', (tester) async {
    final pedidos = await abrirConVersionNueva(tester, contesta: InstalarEnLaTele.faltaElPermiso);
    await tocarInstalar(tester);
    await escribir(tester, '2026');
    await listo(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(pedidos, hasLength(1));
    expect(find.text('Permití instalar desde Junior Eventos y volvé a tocar INSTALAR.'), findsOneWidget);
  });

  testWidgets('el PIN se escribe también con las flechas y OK del control', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_salir')));
    await tester.tap(find.byKey(const ValueKey('tele_salir')));
    await tester.pump(const Duration(milliseconds: 300));
    // Arranca en el 1: OK, derecha (2), abajo (5), OK.
    await tecla(tester, LogicalKeyboardKey.select);
    await tecla(tester, LogicalKeyboardKey.arrowRight);
    await tecla(tester, LogicalKeyboardKey.arrowDown);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('••'), findsOneWidget);
  });

  group('girar la pantalla, sin PIN', () {
    testWidgets('Vertical gira todo y deja la tele parada (540 × 960)', (tester) async {
      await abrir(tester);
      expect(giro.state, 0);
      expect(MediaQuery.sizeOf(tester.element(find.byType(PantallaTele))), const Size(960, 540));
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.ensureVisible(find.byKey(const ValueKey('tele_girar')));
      await tester.tap(find.byKey(const ValueKey('tele_girar')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('GIRAR LA PANTALLA'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tele_giro_vertical')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(giro.state, 1);
      // Quien mira la ve parada: 540 de ancho y 960 de alto.
      expect(MediaQuery.sizeOf(tester.element(find.byType(PantallaTele))), const Size(540, 960));
      // El panel sigue abierto y entra entero en lo parado.
      expect(find.text('GIRAR LA PANTALLA'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Dar vuelta: para el otro lado.
      await tester.tap(find.byKey(const ValueKey('tele_giro_dar_vuelta')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(giro.state, 3);
      // Vertical otra vez no la cambia: ya está parada.
      await tester.tap(find.byKey(const ValueKey('tele_giro_vertical')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(giro.state, 3);
      await tester.tap(find.byKey(const ValueKey('tele_giro_horizontal')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(giro.state, 0);
      expect(MediaQuery.sizeOf(tester.element(find.byType(PantallaTele))), const Size(960, 540));
    });

    testWidgets('parada, la flecha de abajo baja en lo que se ve', (tester) async {
      await abrir(tester, cuartos: 1);
      await tecla(tester, LogicalKeyboardKey.select);
      // Arranca en "Sumar un celular"; abajo es "La fiesta", como acostada.
      await tecla(tester, LogicalKeyboardKey.arrowDown);
      await tecla(tester, LogicalKeyboardKey.select);
      expect(find.text('LA FIESTA'), findsOneWidget);
    });

    testWidgets('dada vuelta del otro lado (3), también', (tester) async {
      await abrir(tester, cuartos: 3);
      await tecla(tester, LogicalKeyboardKey.select);
      await tecla(tester, LogicalKeyboardKey.arrowDown);
      await tecla(tester, LogicalKeyboardKey.arrowDown);
      await tecla(tester, LogicalKeyboardKey.select);
      expect(find.text('GIRAR LA PANTALLA'), findsOneWidget);
    });

    testWidgets('parada, todos los paneles entran sin desbordar', (tester) async {
      await abrir(tester, cuartos: 1, papel: PapelDeLaTele.segunda);
      await tecla(tester, LogicalKeyboardKey.select);
      for (final k in ['tele_sumar_celular', 'tele_fiesta', 'tele_girar', 'tele_direccion', 'tele_salir']) {
        await tester.ensureVisible(find.byKey(ValueKey(k)));
        await tester.tap(find.byKey(ValueKey(k)));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: k);
        await tecla(tester, LogicalKeyboardKey.goBack);
        expect(find.text('TELE 2'), findsOneWidget, reason: k);
      }
    });

    testWidgets('parada, "Celulares de la puerta" y SACAR entran sin desbordar (5-dic-2026)', (tester) async {
      await abrir(tester, cuartos: 1, central: _CentralConCelulares.new);
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.ensureVisible(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
      await tester.tap(find.byKey(const ValueKey('tele_celulares_de_la_puerta')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('tele_celular_cel-juli')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('¿Sacar a Juli?'), findsOneWidget);
    });
  });

  group('cada tele con su escuela, con el control', () {
    Future<void> conDos(WidgetTester tester) async {
      await abrir(tester,
          eventos: [eventoDePrueba(eventoMasivo, 'masivo'), eventoDePrueba(eventoParticular, 'masivo')],
          fiesta: eventoMasivo);
    }

    testWidgets('cambiar la escuela no pide PIN, pero sí un cartel que confirma', (tester) async {
      await conDos(tester);
      expect(tester.widget<TotemLocal>(find.byType(TotemLocal)).eventoId, eventoMasivo);
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.tap(find.byKey(const ValueKey('tele_fiesta')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('tele_fiesta_$eventoParticular')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('CAMBIAR LA ESCUELA'), findsOneWidget);
      expect(find.textContaining('¿Pasar la Tele 1 a'), findsOneWidget);
      expect(find.text('PIN del jefe'), findsNothing);
      // Volver: no cambia nada.
      await tester.tap(find.byKey(const ValueKey('tele_escuela_volver')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(fiestaFija.state, eventoMasivo);
      await tester.tap(find.byKey(const ValueKey('tele_fiesta_$eventoParticular')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('tele_escuela_cambiar')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(fiestaFija.state, eventoParticular);
      expect(tester.widget<TotemLocal>(find.byType(TotemLocal)).eventoId, eventoParticular);
    });

    testWidgets('lo que cambian desde un celular se dice en un cartel chico', (tester) async {
      await conDos(tester);
      final contenedor = ProviderScope.containerOf(tester.element(find.byType(PantallaTele)));
      contenedor.read(avisoEnLaTeleProvider.notifier).decir('Caro pasó la Tele 1 a ESCUELA B');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Caro pasó la Tele 1 a ESCUELA B'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Caro pasó la Tele 1 a ESCUELA B'), findsNothing);
    });

    testWidgets('el menú explica las dos teles en routers separados', (tester) async {
      await abrir(tester);
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.ensureVisible(find.byKey(const ValueKey('tele_dos_redes')));
      await tester.tap(find.byKey(const ValueKey('tele_dos_redes')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('poné las dos como Tele 1'), findsOneWidget);
      expect(find.textContaining('no se ven'), findsWidgets);
    });
  });

  group('todas las escuelas listas sin internet', () {
    testWidgets('LA FIESTA dice cómo quedó cada una', (tester) async {
      await abrir(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      // Se preparó sola al abrir, con internet.
      expect(mundo.sinInternet.listasDeFiestas, [eventoMasivo]);
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.tap(find.byKey(const ValueKey('tele_fiesta')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Lista sin internet · al día'), findsOneWidget);
    });

    testWidgets('LA FIESTA dice algo de cada una, también de la que no se prepara '
        '(26-nov: salía sin ninguna línea)', (tester) async {
      final lejos = Evento(
        id: 'e0000000-0000-4000-8000-00000000a1e0',
        clienteId: 'c0000000-0000-4000-8000-000000000001',
        tipo: 'Egresados',
        fechaEvento: DateTime(2027, 1, 30),
        estado: EstadoEvento.confirmado,
        modalidad: 'masivo',
      );
      await abrir(tester, eventos: [eventoDePrueba(eventoMasivo, 'masivo'), lejos]);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(mundo.sinInternet.listasDeFiestas, [eventoMasivo],
          reason: 'la de enero no se prepara todavía');
      await tecla(tester, LogicalKeyboardKey.select);
      await tester.tap(find.byKey(const ValueKey('tele_fiesta')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Lista sin internet · al día'), findsOneWidget);
      expect(find.text('Se prepara sola cuando falte un mes'), findsOneWidget);
    });

    testWidgets('lo guardado en Personalizar en otra PC se vuelve a leer al momento', (tester) async {
      await abrir(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(mundo.sinInternet.aparienciasLeidas, 1);
      mundo.motor.apariencias.add({eventoMasivo});
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(mundo.sinInternet.aparienciasLeidas, 2);
    });
  });

  testWidgets('la dirección de la Tele 1 se escribe con el teclado de la tele', (tester) async {
    await abrir(tester, papel: PapelDeLaTele.segunda);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_direccion')));
    await tester.tap(find.byKey(const ValueKey('tele_direccion')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TextField), findsNothing);
    await escribir(tester, '192.168.0.10:8787');
    await listo(tester);
    expect(modo.puestos.single?.direccionAMano, '192.168.0.10:8787');
    // VACIAR: que la busque sola.
    await tester.ensureVisible(find.byKey(const ValueKey('tele_direccion')));
    await tester.tap(find.byKey(const ValueKey('tele_direccion')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.byKey(const ValueKey('tecla_vaciar')));
    await tester.tap(find.byKey(const ValueKey('tecla_vaciar')));
    await tester.pump();
    await listo(tester);
    expect(modo.puestos.last?.direccionAMano, isNull);
  });

  testWidgets('en la app de verdad el menú no muestra ningún número (25-nov)', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('TELE 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_como_anda')), findsNothing);
    expect(find.textContaining('Cómo anda'), findsNothing);
    expect(find.textContaining('por segundo'), findsNothing);
  });

  testWidgets('la app de prueba sí dice cómo anda, con los números', (tester) async {
    await abrir(tester, conDiagnostico: true);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.byKey(const ValueKey('tele_como_anda')), findsOneWidget);
    expect(find.textContaining('Cómo anda'), findsOneWidget);
    expect(find.textContaining('fondo a la mitad'), findsOneWidget);
  });

  testWidgets('el tótem de la tele va con lo quieto en foto y el fondo a la mitad', (tester) async {
    await abrir(tester);
    final totem = tester.widget<TotemLocal>(find.byType(TotemLocal));
    expect(totem.enLaTele, isTrue);
    expect(totem.escalaDelFondo, FondoDeLaTele.mitad.escala);
    expect(totem.fondoQuieto, isFalse);
  });

  testWidgets('la tele recuerda que tuvo que bajar el fondo', (tester) async {
    await abrir(tester, preferencias: {AjusteDeLaTele.clave: 'quieto'});
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
    final totem = tester.widget<TotemLocal>(find.byType(TotemLocal));
    expect(totem.fondoQuieto, isTrue);
    // Desde el menú se vuelve a animar (en chico).
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_fondo')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<TotemLocal>(find.byType(TotemLocal)).escalaDelFondo,
        FondoDeLaTele.tercio.escala);
  });

  testWidgets('el fondo quieto se elige desde el menú y queda en la tele', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_fondo')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(modo.puestos.single?.fondoQuieto, isTrue);
  });

  testWidgets('la Tele 2 tiene "Pasar a principal" y escribir la dirección; la 1 no',
      (tester) async {
    await abrir(tester, papel: PapelDeLaTele.segunda);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('TELE 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_pasar_a_principal')), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_direccion')), findsOneWidget);
  });

  testWidgets('pasó a principal con la Tele 1 apagada: un QR por escuela, el de la que '
      'no tiene tele con &t=2 (revisión del 26-nov)', (tester) async {
    await abrir(
      tester,
      central: _CentralConLaOtra.new,
      eventos: [eventoDePrueba(eventoMasivo, 'masivo'), eventoDePrueba(eventoParticular, 'particular')],
      fiesta: eventoMasivo,
    );
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_sumar_celular')));
    await tester.pump(const Duration(milliseconds: 300));
    final qrs = tester.widgetList<QrImageView>(find.byType(QrImageView)).toList();
    expect(qrs, hasLength(2));
    expect(find.byKey(const ValueKey('tele_qr_otra')), findsOneWidget);
    expect(find.textContaining('SIN TELE'), findsOneWidget);
  });

  testWidgets('parada, los dos QR entran en la pantalla (28-nov, la noche simulada: el '
      'segundo se salía 70 puntos)', (tester) async {
    await abrir(
      tester,
      cuartos: 1,
      central: _CentralConLaOtra.new,
      eventos: [eventoDePrueba(eventoMasivo, 'masivo'), eventoDePrueba(eventoParticular, 'particular')],
      fiesta: eventoMasivo,
    );
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_sumar_celular')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final pantalla = Offset.zero & MediaQuery.sizeOf(tester.element(find.byType(PantallaTele)));
    for (final k in const [ValueKey('tele_qr'), ValueKey('tele_qr_otra')]) {
      await tester.ensureVisible(find.byKey(k));
      await tester.pump(const Duration(milliseconds: 300));
      final qr = tester.getRect(find.byKey(k));
      final enPantalla = tester.getRect(find.byType(PantallaTele));
      // Lo que se ve de la tele parada, en las medidas de la tele girada.
      expect(qr.width, greaterThanOrEqualTo(150), reason: '$k: se escanea');
      expect(enPantalla.contains(qr.topLeft) && enPantalla.contains(qr.bottomRight - const Offset(1, 1)), isTrue,
          reason: '$k entero a la vista ($qr en $enPantalla, $pantalla)');
    }
  });

  testWidgets('el QR del locutor, en SUMAR UN CELULAR, con su código', (tester) async {
    await abrir(
      tester,
      central: _CentralConLocutor.new,
      eventos: [eventoDePrueba(eventoMasivo, 'masivo')],
      fiesta: eventoMasivo,
    );
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_sumar_celular')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('tele_qr_locutor')), findsOneWidget);
    expect(tester.widgetList<QrImageView>(find.byType(QrImageView)), hasLength(2), reason: 'el de los celulares y el suyo');
    expect(tester.widget<Text>(find.byKey(const ValueKey('tele_locutor'))).data, contains('7391'));
  });

  testWidgets('la Tele 2 también muestra el QR del locutor, que lleva a la Tele 1 (29-nov)', (tester) async {
    await abrir(
      tester,
      papel: PapelDeLaTele.segunda,
      direccion: '192.168.0.10:8787',
      eventos: [eventoDePrueba(eventoMasivo, 'masivo')],
      fiesta: eventoMasivo,
      otros: [abrirCanalDeLaTeleProvider.overrideWithValue((uri) => _CanalDeLaTele1(eventoMasivo))],
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.tap(find.byKey(const ValueKey('tele_sumar_celular')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('tele_qr_locutor')), findsOneWidget);
    final qrs = tester.widgetList<QrImageView>(find.byType(QrImageView)).toList();
    expect(qrs, hasLength(2), reason: 'el de los celulares de la Tele 2 y el del locutor');
    expect(tester.widget<Text>(find.byKey(const ValueKey('tele_locutor'))).data, contains('7391'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  // ── La Tele 2 toma la lista sola (29-nov-2026) ──

  testWidgets('con la Tele 1 conectada no hay cuenta ni "tomar la lista"; sin ella cuenta 3 minutos '
      'y la toma sola, sin PIN', (tester) async {
    var reloj = _hoy;
    var tele1Apagada = false;
    _CanalDeLaTele1? canal;
    await abrir(
      tester,
      papel: PapelDeLaTele.segunda,
      direccion: '192.168.0.10:8787',
      eventos: [eventoDePrueba(eventoMasivo, 'masivo')],
      fiesta: eventoMasivo,
      ahora: () => reloj,
      otros: [
        abrirCanalDeLaTeleProvider.overrideWithValue(
          (uri) => canal = _CanalDeLaTele1(eventoMasivo, apagada: tele1Apagada),
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 2));
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.byKey(const ValueKey('tele_pasar_a_principal')), findsNothing,
        reason: 'con las dos andando no aparece');
    await tecla(tester, LogicalKeyboardKey.goBack);
    expect(find.textContaining('esta tele toma la lista'), findsNothing);

    // Se apaga la Tele 1.
    tele1Apagada = true;
    canal!.cortar();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('en 3:00 esta tele toma la lista'), findsOneWidget);
    reloj = reloj.add(const Duration(minutes: 1, seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('en 1:30 esta tele toma la lista'), findsOneWidget);
    expect(modo.puestos, isEmpty, reason: 'todavía no');
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.byKey(const ValueKey('tele_pasar_a_principal')), findsOneWidget,
        reason: 'sin la Tele 1 se puede tomar antes, sin PIN');
    await tecla(tester, LogicalKeyboardKey.goBack);

    reloj = reloj.add(const Duration(minutes: 1, seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(modo.puestos.last?.papel, PapelDeLaTele.principal, reason: 'a los 3 minutos, sola');
    expect(find.text('PIN del jefe'), findsNothing);
    expect(find.text('SUMAR UN CELULAR'), findsNothing, reason: 'sola no abre nada encima del tótem');
    final guardada = await TomaGuardada.leer();
    expect(guardada?.escuela, eventoMasivo, reason: 'si se reinicia esa noche, la vuelve a tomar');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('la Tele 1 que vuelve y ve que otra tomó la lista se pone sola como Tele 2 (29-nov)', (tester) async {
    await abrir(tester);
    final contenedor = ProviderScope.containerOf(tester.element(find.byType(PantallaTele)));
    contenedor.read(otraTeleTomoLaListaProvider.notifier).vio();
    await tester.pump(const Duration(milliseconds: 300));
    expect(modo.puestos.last?.papel, PapelDeLaTele.segunda);
    expect(find.textContaining('esta pasó a ser la Tele 2'), findsOneWidget);
    expect(contenedor.read(otraTeleTomoLaListaProvider), isFalse);
  });

  testWidgets('la que tomó la lista ve a la Tele 1 viva: se la devuelve y vuelve a ser la Tele 2 (29-nov)',
      (tester) async {
    await abrir(tester);
    final contenedor = ProviderScope.containerOf(tester.element(find.byType(PantallaTele)));
    contenedor.read(laTele1EstaVivaProvider.notifier).vio();
    await tester.pump(const Duration(seconds: 3));
    expect(modo.puestos.last?.papel, PapelDeLaTele.segunda);
    expect(find.textContaining('le devolvió la lista'), findsOneWidget);
  });

  testWidgets('la noche siguiente, la tele que había tomado la lista vuelve a ser la Tele 2 (29-nov)',
      (tester) async {
    await abrir(tester, preferencias: {TomaGuardada.clave: 'tele-2026-12-04|$eventoMasivo'});
    await tester.pump(const Duration(seconds: 1));
    expect(modo.puestos.last?.papel, PapelDeLaTele.segunda);
    expect(await TomaGuardada.leer(), isNull);
  });

  testWidgets('la misma noche, reiniciada, sigue de principal y vuelve a tomar la escuela (29-nov)',
      (tester) async {
    final noche = CodigoCentral.claveDeLaNoche(_hoy);
    await abrir(tester, preferencias: {TomaGuardada.clave: '$noche|$eventoMasivo'});
    await tester.pump(const Duration(seconds: 1));
    expect(modo.puestos, isEmpty, reason: 'sigue como estaba');
    expect((await TomaGuardada.leer())?.escuela, eventoMasivo);
  });

  testWidgets('la Tele 1 que pasó a Tele 2 lo anota solo por esta noche (2-dic)', (tester) async {
    await abrir(tester);
    final contenedor = ProviderScope.containerOf(tester.element(find.byType(PantallaTele)));
    contenedor.read(otraTeleTomoLaListaProvider.notifier).vio();
    await tester.pump(const Duration(milliseconds: 300));
    expect(modo.puestos.last?.papel, PapelDeLaTele.segunda);
    expect(await VueltaComoTele2.leer(), CodigoCentral.claveDeLaNoche(_hoy));
  });

  testWidgets('la noche siguiente vuelve sola a ser la Tele 1: nunca quedan dos Tele 2 (2-dic)',
      (tester) async {
    await abrir(tester,
        papel: PapelDeLaTele.segunda, preferencias: {VueltaComoTele2.clave: 'tele-2026-12-04'});
    await tester.pump(const Duration(seconds: 1));
    expect(modo.puestos.last?.papel, PapelDeLaTele.principal);
  });

  testWidgets('esa misma noche sigue de Tele 2: la otra tiene la lista (2-dic)', (tester) async {
    await abrir(tester,
        papel: PapelDeLaTele.segunda,
        preferencias: {VueltaComoTele2.clave: CodigoCentral.claveDeLaNoche(_hoy)});
    await tester.pump(const Duration(seconds: 1));
    expect(modo.puestos, isEmpty);
  });

  testWidgets('quién la ocupa: abajo, apenas visible, y en el menú; LIBERAR con SÍ · NO (2-dic)',
      (tester) async {
    final central = _CentralOcupada();
    await abrir(tester, central: () => central);
    // La ayuda del principio se va y queda quién la ocupa, chico.
    await tester.pump(const Duration(seconds: 13));
    expect(find.text('Tele 1 · Juli · desde las 21:40'), findsOneWidget);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Ocupada por Juli · desde las 21:40'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_liberar')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tele_liberar')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('¿Liberar la Tele 1?'), findsOneWidget);
    expect(find.textContaining('Juli queda desvinculada'), findsOneWidget);
    // NO: no pasa nada.
    await tester.tap(find.byKey(const ValueKey('tele_liberar_no')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(central.liberadas, isEmpty);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_liberar')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tele_liberar')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tele_liberar_si')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(central.liberadas, [1]);
    expect(find.textContaining('La Tele 1 quedó libre'), findsOneWidget);
    expect(find.text('Tele 1 · libre'), findsOneWidget);
  });

  testWidgets('la Tele 2: cuando la Tele 1 le dice quién la ocupa, lo muestra en el momento '
      '(revisión del 2-dic)', (tester) async {
    final segunda = _SegundaDePrueba();
    await abrir(tester,
        papel: PapelDeLaTele.segunda, otros: [teleSegundaProvider.overrideWith(() => _SegundaFija(segunda))]);
    await tester.pump(const Duration(seconds: 13));
    expect(find.text('Tele 2 · libre'), findsOneWidget);
    // Caro escaneó el QR de la Tele 2: la Tele 1 se lo cuenta, y la tele lo dice sin que nadie la toque.
    segunda.poner(TeleOcupada(nombre: 'Caro', desde: DateTime(2026, 12, 4, 21, 40), conectado: true));
    await tester.pump();
    expect(find.text('Tele 2 · Caro · desde las 21:40'), findsOneWidget);
    await tester.pump(const Duration(seconds: 13));
  });

  testWidgets('libre: lo dice y no ofrece LIBERAR (2-dic)', (tester) async {
    await abrir(tester);
    await tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Libre · ningún celular la ocupa'), findsOneWidget);
    expect(find.byKey(const ValueKey('tele_liberar')), findsNothing);
  });

  testWidgets('tomar la lista a mano pide el PIN si la Tele 2 nunca encontró a la Tele 1 (29-nov)',
      (tester) async {
    await abrir(tester, papel: PapelDeLaTele.segunda);
    await tecla(tester, LogicalKeyboardKey.select);
    await tester.ensureVisible(find.byKey(const ValueKey('tele_pasar_a_principal')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tele_pasar_a_principal')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('PIN del jefe'), findsOneWidget);
    expect(modo.puestos, isEmpty);
  });

  testWidgets('sin fiesta que venga, lo dice', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    modo = _ModoFijo(const ModoTele(PapelDeLaTele.principal));
    final mundo = PuertaEnMemoria(
      _supabase,
      alumnos: const [],
    );
    await tester.pumpWidget(mundo.recepcion(
      PantallaTele(ahora: () => _hoy),
      eventos: const <Evento>[],
      extra: [
        modoTeleProvider.overrideWith(() => modo),
        centralDeLaPuertaProvider.overrideWith(_CentralQuieta.new),
      ],
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No hay ninguna fiesta que venga en esta tele.'), findsOneWidget);
  });
}

/// La central, sin abrir puertos: anota que se pidió prenderla.
/// La que quedó con la escuela de la Tele 1 apagada, sin Tele 2.
class _CentralConLaOtra extends _CentralQuieta {
  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '4821',
      puerto: 8787,
      direcciones: const ['192.168.0.10'],
      esTele: comoTele,
      atiende: [eventoId, eventoParticular],
    );
  }
}

class _CentralConLocutor extends _CentralQuieta {
  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '4821',
      codigoLocutor: '7391',
      puerto: 8787,
      direcciones: const ['192.168.0.10'],
      esTele: comoTele,
      atiende: [eventoId],
    );
  }
}

/// Una central con la Tele 1 ocupada por Juli (2-dic-2026), que anota lo que se libera.
class _CentralOcupada extends _CentralQuieta {
  final liberadas = <int>[];

  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    await super.prender(eventoId, comoTele: comoTele);
    state = EstadoCentral(
      eventoId: eventoId,
      codigo: '4821',
      puerto: 8787,
      direcciones: const ['192.168.0.10'],
      esTele: comoTele,
      ocupadas: {1: TeleOcupada(nombre: 'Juli', desde: DateTime(2026, 12, 12, 21, 40), conectado: true)},
    );
  }

  @override
  bool liberarTele(int n) {
    liberadas.add(n);
    state = EstadoCentral(
      eventoId: state.eventoId,
      codigo: state.codigo,
      puerto: state.puerto,
      direcciones: state.direcciones,
      esTele: state.esTele,
    );
    return true;
  }
}

/// Una central con dos celulares (5-dic-2026): Juli en línea con la Tele 1, Caro sin señal.
/// Anota a quién se saca y si se apagó.
class _CentralConCelulares extends _CentralQuieta {
  final sacados = <String>[];
  var apagadas = 0;

  List<PuestoConectado> get _celulares => [
        PuestoConectado(
          celular: 'cel-juli',
          nombre: 'Juli',
          conectado: true,
          ultimaVez: DateTime(2026, 12, 12, 22),
          marcados: 12,
          tele: 1,
        ),
        PuestoConectado(
          celular: 'cel-caro',
          nombre: 'Caro',
          conectado: false,
          ultimaVez: DateTime(2026, 12, 12, 21, 10),
          marcados: 3,
        ),
      ].where((p) => !sacados.contains(p.celular)).toList();

  EstadoCentral _estado(String eventoId, bool comoTele) => EstadoCentral(
        eventoId: eventoId,
        codigo: '4821',
        puerto: 8787,
        direcciones: const ['192.168.0.10'],
        esTele: comoTele,
        puestos: _celulares,
        ocupadas: {
          1: TeleOcupada(nombre: 'Juli', celular: 'cel-juli', desde: DateTime(2026, 12, 12, 21, 40), conectado: true),
        },
      );

  @override
  Future<void> prender(String eventoId, {bool comoTele = false}) async =>
      state = _estado(eventoId, comoTele);

  @override
  bool sacarCelular(String celular) {
    sacados.add(celular);
    state = _estado(state.eventoId!, state.esTele);
    return true;
  }

  @override
  Future<void> apagar() async {
    apagadas++;
    await super.apagar();
  }
}

class _CentralQuieta extends CentralDeLaPuerta {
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
    );
  }

  @override
  Future<void> apagar() async => state = const EstadoCentral();
}

/// La Tele 2 enganchada a una Tele 1 de mentira: lo que la Tele 1 le cuenta, lo pone la prueba.
class _SegundaDePrueba extends ClienteDeLaTele {
  _SegundaDePrueba()
      : super(
          eventoId: eventoMasivo,
          numero: 2,
          alRecibirFilas: (_) async {},
          alRecibirBienvenidas: (_) {},
          direccionAMano: '127.0.0.1:1',
        );

  TeleOcupada? _o;

  @override
  TeleOcupada? get ocupada => _o;

  @override
  EstadoDeLaSegunda get estado => EstadoDeLaSegunda.conectada;

  void poner(TeleOcupada? o) {
    _o = o;
    notifyListeners();
  }
}

class _SegundaFija extends TeleSegunda {
  _SegundaFija(this._cliente);
  final ClienteDeLaTele _cliente;

  @override
  ClienteDeLaTele? build() => _cliente;

  /// Ya está enganchada a la Tele 1 de mentira: no se busca otra.
  @override
  void conectar(String eventoId, {String? direccionAMano, int numero = 2}) {}
}
