// El cartel de TÓTEM ("Usar este equipo como tótem") con celulares conectados a la central de
// Recepción de este equipo (5-dic-2026, lo que pasó en la Técnica): dice cuántos hay y qué les
// pasa con cada botón, y con TELE 1 la tele sigue con la escuela de Recepción (sus celulares no
// cambian de lista). Y los textos de "Celulares de la puerta" en la tele.
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/central_puerta.dart' show PuestoConectado;
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/features/tele/celulares_de_la_tele.dart';
import 'package:arguello_events/features/tele/elegir_modo_tele.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _escuela = 'e0000000-0000-4000-8000-00000000000a';

PuestoConectado _puesto(String nombre, {bool conectado = true, int marcados = 0, DateTime? ultimaVez}) =>
    PuestoConectado(
      celular: 'cel-${nombre.toLowerCase()}',
      nombre: nombre,
      conectado: conectado,
      ultimaVez: ultimaVez ?? DateTime(2026, 12, 4, 22),
      marcados: marcados,
    );

class _CentralDeRecepcion extends CentralDeLaPuerta {
  _CentralDeRecepcion(this.puestos, {this.esTele = false});
  final List<PuestoConectado> puestos;
  final bool esTele;

  @override
  EstadoCentral build() => EstadoCentral(
        eventoId: _escuela,
        codigo: '1111',
        puerto: 8787,
        puestos: puestos,
        esTele: esTele,
      );
}

class _Modo extends ModoTeleNotifier {
  final puestos = <ModoTele?>[];
  @override
  ModoTele? build() => null;
  @override
  Future<void> poner(ModoTele? modo) async {
    puestos.add(modo);
    state = modo;
  }
}

class _Fiesta extends FiestaDeLaTeleNotifier {
  final elegidas = <String>[];
  @override
  String? build() => null;
  @override
  Future<void> elegir(String eventoId) async {
    elegidas.add(eventoId);
    state = eventoId;
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _Modo modo;
  late _Fiesta fiesta;

  Future<void> abrir(WidgetTester tester, CentralDeLaPuerta Function() central) async {
    modo = _Modo();
    fiesta = _Fiesta();
    // Como una tele de Google TV: 960 × 540 de ancho y alto.
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        centralDeLaPuertaProvider.overrideWith(central),
        modoTeleProvider.overrideWith(() => modo),
        fiestaDeLaTeleProvider.overrideWith(() => fiesta),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => elegirModoTele(context, ref),
              child: const Text('TÓTEM'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('TÓTEM'));
    await tester.pumpAndSettle();
  }

  testWidgets('con celulares conectados lo dice; TELE 1 sigue con la escuela de Recepción', (tester) async {
    await abrir(tester, () => _CentralDeRecepcion([_puesto('Juli'), _puesto('Caro'), _puesto('Vieja', conectado: false)]));
    expect(find.text('Hay 2 celulares conectados a este equipo (Juli, Caro).'), findsOneWidget);
    expect(find.textContaining('Con TELE 1 siguen conectados, sin volver a escanear'), findsOneWidget);
    expect(find.textContaining('Con TELE 2 se desconectan.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('modo_tele_principal')));
    await tester.pumpAndSettle();
    expect(fiesta.elegidas, [_escuela], reason: 'la tele muestra la escuela de Recepción');
    expect(modo.puestos.single!.papel, PapelDeLaTele.principal);
  });

  testWidgets('sin celulares no dice nada de más', (tester) async {
    await abrir(tester, () => _CentralDeRecepcion(const []));
    expect(find.byKey(const ValueKey('modo_tele_conectados')), findsNothing);
  });

  testWidgets('volviendo al tótem con la central de la tele: los cuenta y no cambia la escuela', (tester) async {
    await abrir(tester, () => _CentralDeRecepcion([_puesto('Juli')], esTele: true));
    expect(find.text('Hay 1 celular conectado a este equipo (Juli).'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('modo_tele_principal')));
    await tester.pumpAndSettle();
    expect(fiesta.elegidas, isEmpty);
  });

  group('los textos de "Celulares de la puerta"', () {
    test('la línea de la central', () {
      expect(textoDeLaCentralEnLaTele(const []), 'Es la central de los celulares · ninguno conectado');
      expect(textoDeLaCentralEnLaTele([_puesto('Juli'), _puesto('Caro', conectado: false)]),
          'Es la central de los celulares · 1 conectado: Juli');
      expect(textoDeLaCentralEnLaTele([_puesto('Juli'), _puesto('Caro')]),
          'Es la central de los celulares · 2 conectados: Juli, Caro');
    });

    test('cada celular: en línea o sin señal, la tele que tiene y cuántos marcó', () {
      final ocupadas = {
        1: TeleOcupada(nombre: 'Juli', celular: 'cel-juli', desde: DateTime(2026, 12, 4, 21), conectado: true),
      };
      expect(textoDelCelularEnLaTele(_puesto('Juli', marcados: 12), ocupadas: ocupadas),
          'Juli · en línea · tiene la Tele 1 · marcó 12');
      expect(
        textoDelCelularEnLaTele(
          _puesto('Caro', conectado: false, ultimaVez: DateTime(2026, 12, 4, 21, 5)),
          ocupadas: ocupadas,
        ),
        'Caro · sin señal desde las 21:05',
      );
      expect(sinSenal([_puesto('Juli'), _puesto('Caro', conectado: false)]), 1);
    });

    test('lo que viaja a la Tele 2 se lee igual (sin la hora de los conectados)', () {
      final p = _puesto('Caro', conectado: false, marcados: 3, ultimaVez: DateTime(2026, 12, 4, 21, 5));
      final leido = PuestoConectado.fromJson(p.toJson())!;
      expect(leido.nombre, 'Caro');
      expect(leido.conectado, isFalse);
      expect(leido.marcados, 3);
      expect(leido.ultimaVez, DateTime(2026, 12, 4, 21, 5));
      final sinHora = PuestoConectado.fromJson({..._puesto('Juli').toJson(), 'ultimaVez': null});
      expect(sinHora!.conectado, isTrue);
      expect(PuestoConectado.fromJson({'nombre': 'x'}), isNull);
    });
  });
}
