// La pantalla del plano, sin base: el encabezado, el plano con zoom y regla,
// el buscador, la familia elegida, las divisiones, los avisos y los botones.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/common/utils/solo_jefe.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/plano/dibujo/pintor_acomodo.dart';
import 'package:arguello_events/features/plano/dibujo/pintor_plano.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/plano/modelo/armados_predefinidos.dart';
import 'package:arguello_events/features/plano/modelo/medidas_salon.dart';
import 'package:arguello_events/features/plano/services/armar_a_medida.dart';
import 'package:arguello_events/features/plano/services/colores_y_textos.dart';
import 'package:arguello_events/features/plano/services/editar_armado.dart';
import 'package:arguello_events/features/plano/services/plano_de_la_fiesta.dart';
import 'package:arguello_events/features/plano/widgets/plano_evento_cuerpo.dart';
import 'package:arguello_events/features/plano/widgets/vista_plano.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/plano_evento.dart';

ContratoAlumno _alumno(
  String id,
  String nombre, {
  int extras = 0,
  int sillas = 0,
  List<int> mesas = const [],
  String division = '5° A',
}) =>
    ContratoAlumno(
      id: id,
      eventoId: 'e',
      nombreAlumno: nombre,
      cantidadAcompanantes: 3,
      montoTotalPactado: 300000,
      saldoDeudor: 0,
      mesaExtraPrecio: 70000.0 * extras,
      mesaExtraCantidad: extras,
      sillasExtraCantidad: sillas,
      sillasExtraPrecioTotal: 8000.0 * sillas,
      numeroMesa:
          mesas.isEmpty ? null : MesasExtraUtils.formatearAsignacionMesas(mesas),
      cursoDivision: division,
    );

final _alumnos = [
  _alumno('gomez', 'GÓMEZ, SOFÍA', extras: 1, sillas: 3, mesas: [8, 9]),
  _alumno('sosa', 'SOSA, LUZ', mesas: [20], division: '5° B'),
  _alumno('vega', 'VEGA, ANA', extras: 1, division: '5° B'),
];

ArmadoSalon _armado({int? partirEnFila}) => ArmarAMedida.armar(
      OpcionesAMedida(
        playon: PlayonReal.costaSurubi,
        cantidad: 40,
        partirEnFila: partirEnFila,
      ),
    ).armado;

/// Otra familia de dos mesas: con GÓMEZ sí puede cambiar de lugar.
final _ruiz = _alumno('ruiz', 'RUIZ, TOMÁS',
    extras: 1, mesas: [25, 26], division: '5° B');

PlanoDeLaFiesta _plano({
  ArmadoSalon? armado,
  ConfigPlano config = ConfigPlano.vacia,
  List<ContratoAlumno>? alumnos,
}) =>
    PlanoDeLaFiesta.desde(
      armado: armado ?? _armado(),
      config: config,
      alumnos: alumnos ?? _alumnos,
    );

Future<void> _mostrar(
  WidgetTester tester, {
  PlanoDeLaFiesta? plano,
  List<ContratoAlumno>? alumnos,
  String? resaltar,
  bool ocupado = false,
  VoidCallback? onEstiloYArmado,
  VoidCallback? onRearmar,
  AccionesPlano? acciones,
  VoidCallback? onImprimir,
  VoidCallback? onHistorial,
  bool soloJefe = false,
  AvisoDelPlano? aviso,
  PendienteDelPlano? pendiente,
}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
      home: Scaffold(
        body: PlanoEventoCuerpo(
          plano: plano ?? _plano(alumnos: alumnos),
          estilo: EstiloPlano.arquitecto,
          alumnos: alumnos ?? _alumnos,
          resaltarAlumnoId: resaltar,
          ocupado: ocupado,
          onEstiloYArmado: onEstiloYArmado,
          onRearmar: onRearmar,
          acciones: acciones,
          onImprimir: onImprimir,
          onHistorial: onHistorial,
          soloJefe: soloJefe,
          aviso: aviso,
          pendiente: pendiente,
        ),
      ),
    ),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
}

/// Las acciones de Personalizar, anotando en [tocados] lo que se pidió.
AccionesPlano _acciones(
  List<String> tocados, {
  List<MedidasPlano>? medidas,
  List<ColoresYTextos>? colores,
  List<(ArmadoSalon, ArmadoSalon)>? salon,
  List<bool>? rehechos,
  bool unaSola = false,
}) =>
    AccionesPlano(
      onMoverUna: unaSola
          ? (a, m, d) => tocados.add('mover la $m de $a a la $d')
          : null,
      onCambiarUna: unaSola
          ? (a, m, d) => tocados.add('cambiar la $m de $a por la $d')
          : null,
      onGuardarMedidas: medidas == null ? null : (m, _) => medidas.add(m),
      onGuardarColoresYTextos:
          colores == null ? null : (c, _) => colores.add(c),
      onGuardarArmado: salon == null
          ? null
          : (b, n, _, rehecho, _, _, _) {
              salon.add((b, n));
              rehechos?.add(rehecho);
            },
      onFijarEnMesa: (m) => tocados.add('fijar en $m'),
      onFijar: (a, m) => tocados.add('fijar $a desde $m'),
      onQuitarFijadas: (a) => tocados.add('quitar fijadas de $a'),
      onQuitarFijadaDeMesa: (m) => tocados.add('quitar fijada de la $m'),
      onDejarLibre: (m) => tocados.add('libre $m'),
      onVolverAUsar: (m) => tocados.add('usar $m'),
      onCambiar: (a, b) => tocados.add('cambiar $a con $b'),
      onMover: (a, m) => tocados.add('mover $a a $m'),
      onLiberarDeBaja: (a) => tocados.add('liberar $a'),
    );

/// Los textos de la tarjeta de lo elegido.
List<String> _elegido(WidgetTester tester) => [
      for (final t in tester.widgetList<Text>(
        find.descendant(
          of: find.byKey(const Key('elegido')),
          matching: find.byType(Text),
        ),
      ))
        t.data ?? '',
    ];

VistaPlano _vista(WidgetTester tester) =>
    tester.widget<VistaPlano>(find.byType(VistaPlano));

double _zoom(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value
    .getMaxScaleOnAxis();

/// Toca una mesa del plano, en su lugar de la pantalla.
Future<void> _tocarMesa(WidgetTester tester, ArmadoSalon armado, int numero) async {
  final caja = tester.getRect(find.byType(VistaPlano));
  final m = armado.mesa(numero)!;
  final punto = EncuadrePlano.de(armado.hoja(m.hoja)!.caja, caja.size)
      .aPantalla(Offset(m.x, m.y));
  await tester.tapAt(caja.topLeft + punto);
  await tester.pump();
}

/// Dónde está una mesa en la pantalla, según el armado que se está dibujando.
Offset _enPantalla(WidgetTester tester, int numero) {
  final vista = _vista(tester);
  final caja = tester.getRect(find.byType(VistaPlano));
  final m = vista.armado.mesa(numero)!;
  return caja.topLeft +
      EncuadrePlano.de(vista.armado.hoja(m.hoja)!.caja, caja.size)
          .aPantalla(Offset(m.x, m.y));
}

/// Arrastra una mesa [metros] para un lado (x, y), como con el mouse.
Future<void> _arrastrarMesa(
  WidgetTester tester,
  int numero,
  Offset metros,
) async {
  final vista = _vista(tester);
  final caja = tester.getRect(find.byType(VistaPlano));
  final m = vista.armado.mesa(numero)!;
  final escala =
      EncuadrePlano.de(vista.armado.hoja(m.hoja)!.caja, caja.size).escala;
  final gesto = await tester.startGesture(_enPantalla(tester, numero));
  await tester.pump();
  final total = metros * vista.armado.aUnidades(1) * escala;
  for (var i = 0; i < 4; i++) {
    await gesto.moveBy(total / 4);
    await tester.pump();
  }
  await gesto.up();
  await tester.pump();
}

// ── Las manijas (6.1.0) ───────────────────────────────────────────────────

/// Un punto del plano (hoja A), en la pantalla, sin zoom.
Offset _puntoEnPantalla(WidgetTester tester, Offset enPlano) {
  final vista = _vista(tester);
  final caja = tester.getRect(find.byType(VistaPlano));
  return caja.topLeft +
      EncuadrePlano.de(vista.armado.hoja('A')!.caja, caja.size)
          .aPantalla(enPlano);
}

/// Arrastra desde un punto del plano [metros] para un lado, como con el
/// mouse.
Future<void> _arrastrar(
  WidgetTester tester,
  Offset desde,
  Offset metros,
) async {
  final vista = _vista(tester);
  final caja = tester.getRect(find.byType(VistaPlano));
  final escala =
      EncuadrePlano.de(vista.armado.hoja('A')!.caja, caja.size).escala;
  final gesto = await tester.startGesture(_puntoEnPantalla(tester, desde));
  await tester.pump();
  final total = metros * vista.armado.aUnidades(1) * escala;
  for (var i = 0; i < 4; i++) {
    await gesto.moveBy(total / 4);
    await tester.pump();
  }
  await gesto.up();
  await tester.pump();
}

int _escenario(WidgetTester tester) => _vista(tester)
    .armado
    .sectores
    .indexWhere((s) => s.tipo == TipoSector.escenario);

/// Toca el medio de un sector para elegirlo.
Future<void> _tocarSector(WidgetTester tester, int i) async {
  final c = _vista(tester).armado.sectores[i].caja;
  await tester.tapAt(_puntoEnPantalla(tester, Offset(c.centroX, c.centroY)));
  await tester.pump();
}

/// Ancho y fondo de un sector, en metros redondos a 1 cm.
(double, double) _metrosSector(WidgetTester tester, int i) {
  final a = _vista(tester).armado;
  final c = a.sectores[i].caja;
  double cm(double v) => (v * 100).round() / 100;
  return (cm(a.aMetros(c.ancho)), cm(a.aMetros(c.alto)));
}

/// Frente, fondo y profundidad del playón a la vista, redondos a 1 cm.
(double, double, double) _playon(WidgetTester tester) {
  final p = ArmarAMedida.playonDe(_vista(tester).armado)!;
  double cm(double v) => (v * 100).round() / 100;
  return (cm(p.frenteM), cm(p.fondoM), cm(p.profundidadM));
}

/// Un punto del piso sin mesas ni sectores: cerca del fondo, del lado
/// izquierdo.
Offset _pisoVacio(WidgetTester tester) {
  final a = _vista(tester).armado;
  final p = a.hoja('A')!.contorno!.puntos;
  return Offset(p[3].x * 0.7 + p[2].x * 0.3, p[3].y - a.aUnidades(3));
}

PintorAcomodo _pintor(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<PintorAcomodo>()
    .single;

String _casillero(WidgetTester tester, String clave) =>
    tester.widget<TextField>(find.byKey(Key(clave))).controller!.text;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(cargarFuentesPlano);

  group('el encabezado', () {
    testWidgets('dice cómo está el salón y lo que mide', (tester) async {
      await _mostrar(tester);
      // Tres familias: 2 + 1 + 2 mesas.
      final titular = find.descendant(
        of: find.byKey(const Key('titular')),
        matching: find.byType(Text),
      );
      expect(tester.widget<Text>(titular).data, 'Entran las 5');
      expect(find.textContaining('40 mesas · ocupa '), findsOneWidget);
      expect(find.textContaining('en el playón entran hasta 284'), findsOneWidget);
      // El playón todavía no se midió con cinta.
      expect(find.text('Medidas aproximadas'), findsOneWidget);
      // La regla, siempre a la vista.
      expect(tester.widget<Text>(find.byKey(const Key('regla'))).data, endsWith(' m'));
    });

    testWidgets('con el playón medido con cinta no dice "aproximadas"',
        (tester) async {
      await _mostrar(
        tester,
        plano: _plano(
          config: const ConfigPlano(
            medidas: MedidasPlano(
              playon: PlayonReal(frenteM: 30, fondoM: 46, profundidadM: 39),
            ),
          ),
        ),
      );
      expect(find.text('Medidas aproximadas'), findsNothing);
    });
  });

  group('elegir en el plano', () {
    testWidgets('tocar la mesa de una familia la elige entera', (tester) async {
      final armado = _armado();
      await _mostrar(tester, plano: _plano(armado: armado));
      expect(find.byKey(const Key('elegido')), findsNothing);

      await _tocarMesa(tester, armado, 9);
      final textos = _elegido(tester);
      expect(textos.first, 'GÓMEZ, SOFÍA');
      expect(textos, contains('5° A · 4 personas'));
      // Tres sillas extra: dos en la principal y una en la adicional.
      expect(textos, containsAll(['Mesa 8: 10 sillas', 'Mesa 9: 9 sillas']));
      // Y cómo se ocupa la principal, igual que en la planilla del sorteo.
      // La egresada y sus 3 acompañantes cenan; las generales son las 4 que
      // completan las 8 sin cargo de la mesa. Las entradas de las sillas extra
      // se compran aparte: no son generales (17-nov-2026; antes decía 6).
      expect(textos, contains('En la principal: 4 con cena · 4 generales'));
      expect(_vista(tester).resaltadas, {8, 9});
      // Corre el pulso de lo resaltado: se suelta antes de terminar.
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
      expect(find.byKey(const Key('elegido')), findsNothing);
      expect(_vista(tester).resaltadas, isEmpty);
    });

    testWidgets('una mesa vacía se elige sola', (tester) async {
      final armado = _armado();
      await _mostrar(tester, plano: _plano(armado: armado));
      await _tocarMesa(tester, armado, 30);
      expect(_elegido(tester), ['Mesa 30', 'Vacía']);
      expect(_vista(tester).seleccionada, 30);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('una fijada o una libre dicen para quién y por qué',
        (tester) async {
      final armado = _armado();
      await _mostrar(
        tester,
        plano: _plano(
          armado: armado,
          config: const ConfigPlano(
            fijadas: {
              31: MesaFijada(alumnoId: 'vega', motivo: 'Cerca del ingreso'),
            },
            libres: {32: MesaLibre(motivo: 'Columna')},
          ),
        ),
      );
      await _tocarMesa(tester, armado, 31);
      expect(_elegido(tester),
          ['Mesa 31', 'Fijada para VEGA, ANA', 'Motivo: Cerca del ingreso']);
      await _tocarMesa(tester, armado, 32);
      expect(_elegido(tester),
          ['Mesa 32', 'Se dejó libre: el sorteo no la da', 'Motivo: Columna']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('se abre con la familia resaltada si se llega desde la grilla',
        (tester) async {
      await _mostrar(tester, resaltar: 'sosa');
      expect(_elegido(tester).first, 'SOSA, LUZ');
      expect(_vista(tester).resaltadas, {20});
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });
  });

  group('el buscador', () {
    testWidgets('por apellido, sin importar tildes ni mayúsculas', (tester) async {
      await _mostrar(tester);
      await tester.enterText(find.byKey(const Key('buscar')), 'gomez');
      await tester.pump();
      expect(find.byKey(const Key('resultado_gomez')), findsOneWidget);
      expect(find.byKey(const Key('resultado_sosa')), findsNothing);
      expect(find.text('5° A · Mesa 8-9 (1 extra)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('resultado_gomez')));
      await tester.pump();
      expect(_elegido(tester).first, 'GÓMEZ, SOFÍA');
      // Va a la mesa: queda con zoom.
      expect(_zoom(tester), greaterThan(1.5));
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('por número de mesa', (tester) async {
      await _mostrar(tester);
      await tester.enterText(find.byKey(const Key('buscar')), '20');
      await tester.pump();
      expect(find.byKey(const Key('resultado_mesa_20')), findsOneWidget);
      await tester.tap(find.byKey(const Key('resultado_mesa_20')));
      await tester.pump();
      expect(_elegido(tester).first, 'SOSA, LUZ');
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('una familia que todavía no tiene mesa', (tester) async {
      await _mostrar(tester);
      await tester.enterText(find.byKey(const Key('buscar')), 'vega');
      await tester.pump();
      expect(find.text('5° B · Todavía sin mesa'), findsOneWidget);
      await tester.tap(find.byKey(const Key('resultado_vega')));
      await tester.pump();
      expect(_elegido(tester), contains('Todavía sin mesa. Le corresponden 2.'));
      expect(_vista(tester).resaltadas, isEmpty);
    });

    testWidgets('si no hay nada, lo dice', (tester) async {
      await _mostrar(tester);
      await tester.enterText(find.byKey(const Key('buscar')), 'zzz');
      await tester.pump();
      expect(find.text('No hay ninguna familia ni mesa con "zzz".'), findsOneWidget);
    });
  });

  group('las divisiones y los avisos', () {
    testWidgets('cada división con su color y sus mesas', (tester) async {
      await _mostrar(tester);
      expect(find.text('DIVISIONES'), findsOneWidget);
      expect(find.text('5° A'), findsOneWidget);
      expect(find.text('2 mesas'), findsOneWidget);
      expect(find.text('5° B'), findsOneWidget);
      expect(find.text('1 mesa'), findsOneWidget);
    });

    testWidgets('un aviso se toca y lleva a su mesa', (tester) async {
      await _mostrar(tester);
      // Las dos mesas de GÓMEZ llevan sillas extra y aprietan contra sus
      // vecinas: un aviso por mesa, no uno por vecina.
      expect(find.text('AVISOS (2)'), findsOneWidget);
      expect(find.textContaining('La mesa 8 lleva 10 sillas'), findsOneWidget);
      expect(find.textContaining('La mesa 9 lleva 9 sillas'), findsOneWidget);
      await tester.tap(find.byKey(const Key('aviso_0')));
      await tester.pump();
      expect(_elegido(tester).first, 'GÓMEZ, SOFÍA');
      expect(_zoom(tester), greaterThan(1.5));
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('sin avisos no aparece la sección', (tester) async {
      await _mostrar(
        tester,
        plano: PlanoDeLaFiesta.desde(
          armado: _armado(),
          config: ConfigPlano.vacia,
          alumnos: [_alumnos[1]],
        ),
      );
      expect(find.text('AVISO'), findsNothing);
      expect(find.textContaining('AVISOS'), findsNothing);
    });
  });

  group('el zoom y las hojas', () {
    testWidgets('acercar, alejar y ajustar', (tester) async {
      await _mostrar(tester);
      expect(_zoom(tester), closeTo(1, 1e-9));
      final regla = tester.getSize(find.byKey(const Key('regla')));
      expect(regla.width, greaterThan(0));

      await tester.tap(find.byKey(const Key('acercar')));
      await tester.pump();
      expect(_zoom(tester), closeTo(1.5, 1e-6));
      await tester.tap(find.byKey(const Key('acercar')));
      await tester.pump();
      expect(_zoom(tester), closeTo(2.25, 1e-6));
      await tester.tap(find.byKey(const Key('alejar')));
      await tester.pump();
      expect(_zoom(tester), closeTo(1.5, 1e-6));
      await tester.tap(find.byKey(const Key('ajustar')));
      await tester.pump();
      expect(_zoom(tester), closeTo(1, 1e-9));
      // Alejar desde el encuadre no achica el plano.
      await tester.tap(find.byKey(const Key('alejar')));
      await tester.pump();
      expect(_zoom(tester), closeTo(1, 1e-9));
    });

    testWidgets('con dos hojas se cambia de una a otra', (tester) async {
      final armado = _armado(partirEnFila: 2);
      await _mostrar(tester, plano: _plano(armado: armado));
      expect(_vista(tester).hoja, 'A');
      await tester.tap(find.text('Al fondo'));
      await tester.pump();
      expect(_vista(tester).hoja, 'B');
    });

    testWidgets('con una sola hoja no hay nada que elegir', (tester) async {
      await _mostrar(tester);
      expect(find.byKey(const Key('hojas')), findsNothing);
    });

    testWidgets('ir a una mesa de la otra hoja cambia de hoja', (tester) async {
      final armado = _armado(partirEnFila: 2);
      await _mostrar(tester, plano: _plano(armado: armado));
      expect(armado.mesa(20)!.hoja, 'B');
      await tester.enterText(find.byKey(const Key('buscar')), 'sosa');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_sosa')));
      await tester.pump();
      expect(_vista(tester).hoja, 'B');
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });
  });

  // Armar y personalizar el plano lo hace solo el jefe. Sin modo jefe la
  // pantalla llega sin esas dos acciones, y en vez de esconder los botones los
  // muestra apagados con el motivo.
  group('sin modo jefe', () {
    bool prendido(WidgetTester tester, String clave) =>
        tester.widget<ButtonStyleButton>(find.byKey(Key(clave))).enabled;

    testWidgets('ESTILO Y ARMADO y PERSONALIZAR se ven, apagados, con el motivo',
        (tester) async {
      await _mostrar(
        tester,
        soloJefe: true,
        onImprimir: () {},
        onHistorial: () {},
      );
      expect(prendido(tester, 'estilo_y_armado'), isFalse);
      expect(prendido(tester, 'personalizar'), isFalse);
      expect(
        find.text('Armar y personalizar el plano: solo en modo jefe.'),
        findsOneWidget,
      );
      // Tocarlos no prende nada.
      await tester.tap(find.byKey(const Key('personalizar')),
          warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
    });

    testWidgets('IMPRIMIR e HISTORIAL andan igual', (tester) async {
      final tocados = <String>[];
      await _mostrar(
        tester,
        soloJefe: true,
        onImprimir: () => tocados.add('imprimir'),
        onHistorial: () => tocados.add('historial'),
      );
      expect(prendido(tester, 'imprimir'), isTrue);
      expect(prendido(tester, 'historial'), isTrue);
      await tester.tap(find.byKey(const Key('imprimir')));
      await tester.tap(find.byKey(const Key('historial')));
      expect(tocados, ['imprimir', 'historial']);
    });

    testWidgets('tocar una mesa muestra de quién es, sin ofrecer cambios',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester, plano: _plano(armado: armado), soloJefe: true);
      await _tocarMesa(tester, armado, 30);
      expect(find.byKey(const Key('accion_dejar_libre')), findsNothing);
      expect(find.byKey(const Key('accion_fijar_en_mesa')), findsNothing);
      await _tocarMesa(tester, armado, 8);
      expect(find.byKey(const Key('accion_mover')), findsNothing);
      expect(find.byKey(const Key('soltar')), findsOneWidget);
    });

    testWidgets('en modo jefe no aparece el motivo', (tester) async {
      await _mostrar(
        tester,
        onEstiloYArmado: () {},
        acciones: _acciones([]),
      );
      expect(prendido(tester, 'estilo_y_armado'), isTrue);
      expect(prendido(tester, 'personalizar'), isTrue);
      expect(find.byKey(const Key('motivo_solo_jefe')), findsNothing);
    });

    testWidgets('sin modo jefe pero con las acciones, mandan las acciones',
        (tester) async {
      // No es un caso de la app (la pantalla nunca las pasa sin modo jefe),
      // pero el aviso no tiene que aparecer al lado de un botón que anda.
      await _mostrar(
        tester,
        soloJefe: true,
        onEstiloYArmado: () {},
        acciones: _acciones([]),
      );
      expect(prendido(tester, 'personalizar'), isTrue);
      expect(find.byKey(const Key('motivo_solo_jefe')), findsNothing);
    });
  });

  // Lo último que pasó va al lado de los botones del pie: ahí no tapa nada.
  group('el aviso del pie', () {
    testWidgets('sin aviso no hay nada', (tester) async {
      await _mostrar(tester, onImprimir: () {}, onHistorial: () {});
      expect(find.byKey(const Key('aviso_del_pie')), findsNothing);
    });

    testWidgets('dice lo que pasó, a la derecha de los botones', (tester) async {
      await _mostrar(
        tester,
        onEstiloYArmado: () {},
        acciones: _acciones([]),
        onImprimir: () {},
        onHistorial: () {},
        aviso: const AvisoDelPlano('La mesa 30 quedó libre.'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('aviso_del_pie_texto')))
            .data,
        'La mesa 30 quedó libre.',
      );
      expect(find.byKey(const Key('aviso_del_pie_accion')), findsNothing);
      final aviso = tester.getRect(find.byKey(const Key('aviso_del_pie')));
      for (final boton in ['estilo_y_armado', 'personalizar', 'imprimir', 'historial']) {
        expect(
          aviso.left,
          greaterThanOrEqualTo(tester.getRect(find.byKey(Key(boton))).right),
          reason: boton,
        );
      }
    });

    testWidgets('con algo para hacer, trae su botón', (tester) async {
      var deshechos = 0;
      await _mostrar(
        tester,
        onHistorial: () {},
        aviso: AvisoDelPlano(
          'SOSA pasó a la 30.',
          accion: 'DESHACER',
          onAccion: () => deshechos++,
        ),
      );
      await tester.tap(find.byKey(const Key('aviso_del_pie_accion')));
      expect(deshechos, 1);
    });

    testWidgets('un error va en rojo, con el detalle al pasar el mouse',
        (tester) async {
      await _mostrar(
        tester,
        onHistorial: () {},
        aviso: const AvisoDelPlano(
          'No se pudo guardar.',
          esError: true,
          detalle: 'SqliteException(5)',
        ),
      );
      final texto =
          tester.widget<Text>(find.byKey(const Key('aviso_del_pie_texto')));
      expect(texto.style!.color, Colors.red.shade700);
      expect(find.byIcon(Icons.error_outline), findsWidgets);
      expect(
        tester
            .widget<Tooltip>(find.ancestor(
              of: find.byKey(const Key('aviso_del_pie_texto')),
              matching: find.byType(Tooltip),
            ))
            .message,
        'No se pudo guardar.\nSqliteException(5)',
      );
    });

    testWidgets('uno largo no desborda: se corta, y entero al pasar el mouse',
        (tester) async {
      const largo = 'El salón quedó guardado. Para darle mesa a quien todavía '
          'no tiene, tocá SORTEO en la fiesta: los que ya tienen no se mueven.';
      await _mostrar(
        tester,
        onEstiloYArmado: () {},
        acciones: _acciones([]),
        onImprimir: () {},
        onHistorial: () {},
        aviso: const AvisoDelPlano(largo),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<Tooltip>(find.ancestor(
              of: find.byKey(const Key('aviso_del_pie_texto')),
              matching: find.byType(Tooltip),
            ))
            .message,
        largo,
      );
    });

    test('queda a la vista lo que lleva leerlo, y más si trae un botón', () {
      expect(
        AvisoDelPlano.duracion('Medidas guardadas.', conAccion: false),
        const Duration(seconds: 4),
      );
      expect(
        AvisoDelPlano.duracion('SOSA pasó a la 30.', conAccion: true),
        const Duration(seconds: 8),
      );
      // Uno de 125 letras necesita más de cuatro segundos.
      expect(
        AvisoDelPlano.duracion('x' * 125, conAccion: false),
        const Duration(seconds: 8),
      );
      // Pero no se queda para siempre.
      expect(
        AvisoDelPlano.duracion('x' * 900, conAccion: false),
        const Duration(seconds: 12),
      );
    });
  });

  group('personalizar las mesas', () {
    Future<void> prender(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
    }

    String franja(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(
          of: find.byKey(const Key('franja_personalizar')),
          matching: find.byType(Text),
        ))
        .first
        .data!;

    testWidgets('apagado, la pantalla solo muestra: no hay nada que tocar',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester, plano: _plano(armado: armado), acciones: _acciones([]));
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
      await _tocarMesa(tester, armado, 30);
      expect(find.byKey(const Key('accion_dejar_libre')), findsNothing);
      await _tocarMesa(tester, armado, 8);
      expect(find.byKey(const Key('accion_mover')), findsNothing);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('sin acciones no hay botón PERSONALIZAR', (tester) async {
      await _mostrar(tester, onEstiloYArmado: () {});
      expect(find.byKey(const Key('personalizar')), findsNothing);
    });

    testWidgets('una mesa vacía se puede fijar o dejar libre', (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      expect(franja(tester),
          'Personalizar las mesas: tocá una mesa o buscá una familia.');
      await _tocarMesa(tester, armado, 30);
      await tester.tap(find.byKey(const Key('accion_fijar_en_mesa')));
      await tester.tap(find.byKey(const Key('accion_dejar_libre')));
      expect(tocados, ['fijar en 30', 'libre 30']);
      // De una mesa vacía no se mueve ni se cambia nada.
      expect(find.byKey(const Key('accion_mover')), findsNothing);
    });

    testWidgets('mover: se elige la familia y después la mesa a donde va',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      expect(
        franja(tester),
        'Tocá la primera mesa para GÓMEZ: va a esa y a las que le siguen '
        '(2 seguidas y libres).',
      );
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover gomez a 30']);
      // Ya no espera nada.
      expect(franja(tester), startsWith('Personalizar las mesas'));
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('cambiar: hay que tocar una mesa de otra familia',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final todos = [..._alumnos, _ruiz];
      await _mostrar(tester,
          plano: _plano(armado: armado, alumnos: todos),
          alumnos: todos,
          acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_cambiar')));
      await tester.pump();
      expect(franja(tester),
          'Tocá una mesa de la familia con la que cambia GÓMEZ, o buscala.');

      // Una vacía y la suya no sirven: lo dice y sigue esperando.
      await _tocarMesa(tester, armado, 30);
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          'En esa mesa no hay ninguna familia. Para pasar a una mesa vacía '
          'usá Mover.');
      await _tocarMesa(tester, armado, 9);
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          contains('su propia mesa'));
      // SOSA tiene una sola mesa: con ella no puede cambiar. Lo dice y sigue
      // esperando.
      await _tocarMesa(tester, armado, 20);
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          contains('tienen que tener la misma cantidad'));
      expect(tocados, isEmpty);

      await _tocarMesa(tester, armado, 25);
      expect(tocados, ['cambiar gomez con ruiz']);
      expect(find.byKey(const Key('pista')), findsNothing);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('cambiar: la otra familia también se puede buscar',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final todos = [..._alumnos, _ruiz];
      await _mostrar(tester,
          plano: _plano(armado: armado, alumnos: todos),
          alumnos: todos,
          acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_cambiar')));
      await tester.pump();
      // Ella misma no sirve: lo dice.
      await tester.enterText(find.byKey(const Key('buscar')), 'gomez');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_gomez')));
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          'Es la misma familia: elegí otra.');
      await tester.enterText(find.byKey(const Key('buscar')), 'ruiz');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_ruiz')));
      await tester.pump();
      expect(tocados, ['cambiar gomez con ruiz']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    // "¿Cuál mesa querés mover?" (11-nov-2026): con varias mesas, una sola o
    // todas juntas.
    Future<void> abrirCartel(WidgetTester tester, String boton) async {
      await tester.tap(find.byKey(Key(boton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> seguir(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('cual_seguir')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('con dos mesas pregunta cuál, y viene elegida la que se tocó',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones(tocados, unaSola: true));
      await prender(tester);
      await _tocarMesa(tester, armado, 9);
      await abrirCartel(tester, 'accion_mover');
      expect(find.text('¿Cuál mesa querés mover?'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('cual_mesa_familia'))).data,
        'GÓMEZ · mesas 8 y 9',
      );
      expect(find.text('La que tocaste.'), findsOneWidget);
      await seguir(tester);
      expect(
        franja(tester),
        'Tocá a dónde va la 9 de GÓMEZ: una mesa vacía, o la de otra familia '
        'para cambiarla.',
      );
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover la 9 de gomez a la 30']);
      expect(franja(tester), startsWith('Personalizar las mesas'));
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('una sola mesa: tocar la de otra familia las cambia',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones(tocados, unaSola: true));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await abrirCartel(tester, 'accion_cambiar');
      expect(find.text('¿Cuál mesa querés cambiar?'), findsOneWidget);
      // Elige la otra, no la que tocó.
      await tester.tap(find.byKey(const Key('cual_9')));
      await tester.pump();
      await seguir(tester);
      // La suya no sirve: lo dice y sigue esperando.
      await _tocarMesa(tester, armado, 8);
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          'La mesa 8 también es de GÓMEZ: tocá la de otra familia.');
      expect(tocados, isEmpty);
      // SOSA tiene una sola mesa: igual se puede, es mesa por mesa.
      await _tocarMesa(tester, armado, 20);
      expect(tocados, ['cambiar la 9 de gomez por la 20']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('"Las dos juntas" es lo de siempre, y CANCELAR no deja nada',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones(tocados, unaSola: true));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await abrirCartel(tester, 'accion_mover');
      await tester.tap(find.text('CANCELAR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(franja(tester), startsWith('Personalizar las mesas'));

      await abrirCartel(tester, 'accion_mover');
      await tester.tap(find.byKey(const Key('cual_todas')));
      await tester.pump();
      await seguir(tester);
      expect(franja(tester), startsWith('Tocá la primera mesa para GÓMEZ'));
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover gomez a 30']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('con una sola mesa no pregunta nada', (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones(tocados, unaSola: true));
      await prender(tester);
      await _tocarMesa(tester, armado, 20);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      expect(find.byKey(const Key('cual_seguir')), findsNothing);
      expect(franja(tester), 'Tocá la mesa libre a donde va SOSA.');
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover sosa a 30']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('una sola mesa: la otra familia también se puede buscar',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final todos = [..._alumnos, _ruiz];
      await _mostrar(tester,
          plano: _plano(armado: armado, alumnos: todos),
          alumnos: todos,
          acciones: _acciones(tocados, unaSola: true));
      await prender(tester);
      await _tocarMesa(tester, armado, 9);
      await abrirCartel(tester, 'accion_cambiar');
      await seguir(tester);
      // RUIZ tiene dos: hay que tocar cuál.
      await tester.enterText(find.byKey(const Key('buscar')), 'ruiz');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_ruiz')));
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          'Esa familia tiene 2 mesas: tocá en el plano la que cambia por la 9.');
      expect(tocados, isEmpty);
      // SOSA tiene una: es esa.
      await tester.enterText(find.byKey(const Key('buscar')), 'sosa');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_sosa')));
      await tester.pump();
      expect(tocados, ['cambiar la 9 de gomez por la 20']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('mover a un lugar que no sirve: dice por qué y sigue esperando',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      // La 19 y la 20: la 20 es de SOSA.
      await _tocarMesa(tester, armado, 19);
      expect(tocados, isEmpty);
      expect(tester.widget<Text>(find.byKey(const Key('pista'))).data,
          startsWith('La mesa 20 es de SOSA'));
      expect(franja(tester), startsWith('Tocá la primera mesa para GÓMEZ'));
      // "Elegí otra" es tocar otra, sin empezar de nuevo.
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover gomez a 30']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('mientras se espera, un aviso lleva a su mesa y no mueve a nadie',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 20);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      // El aviso de la mesa 8 (lleva diez sillas): se toca para ir a verla.
      await tester.tap(find.byKey(const Key('aviso_0')));
      await tester.pump();
      expect(tocados, isEmpty);
      expect(franja(tester), 'Tocá la mesa libre a donde va SOSA.');
      expect(_elegido(tester).first, 'SOSA, LUZ');
      expect(_zoom(tester), greaterThan(1.5));
      // Lo mismo buscando una mesa por número.
      await tester.enterText(find.byKey(const Key('buscar')), '30');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_mesa_30')));
      await tester.pump();
      expect(tocados, isEmpty);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('mientras se muda a una, buscar a otra no cambia a quién se muda',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('buscar')), 'sosa');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_sosa')));
      await tester.pump();
      // La tarjeta y la franja siguen hablando de GÓMEZ.
      expect(_elegido(tester).first, 'GÓMEZ, SOFÍA');
      expect(franja(tester), startsWith('Tocá la primera mesa para GÓMEZ'));
      await _tocarMesa(tester, armado, 30);
      expect(tocados, ['mover gomez a 30']);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('salir de Personalizar con algo a medias lo cancela',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      // El botón de abajo, que ahora dice SALIR DE PERSONALIZAR.
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
      await _tocarMesa(tester, armado, 30);
      expect(tocados, isEmpty);
      expect(_elegido(tester).first, 'Mesa 30');
    });

    testWidgets('si la familia que se estaba mudando ya no está, deja de esperar',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final acciones = _acciones(tocados);
      await _mostrar(tester, plano: _plano(armado: armado), acciones: acciones);
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      expect(find.byKey(const Key('cancelar_espera')), findsOneWidget);

      // Baja un cambio de la otra PC: GÓMEZ ya no está en la fiesta.
      final sinGomez = [_alumnos[1], _alumnos[2]];
      await _mostrar(
        tester,
        plano: _plano(armado: armado, alumnos: sinGomez),
        alumnos: sinGomez,
        acciones: acciones,
      );
      expect(find.byKey(const Key('cancelar_espera')), findsNothing);
      expect(find.byKey(const Key('salir_personalizar')), findsOneWidget);
      await _tocarMesa(tester, armado, 30);
      expect(tocados, isEmpty);
    });

    testWidgets('mientras se guarda se ve, y no se puede empezar otro cambio',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final acciones = _acciones(tocados);
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: acciones,
          onEstiloYArmado: () => tocados.add('estilo'));
      await prender(tester);
      await _tocarMesa(tester, armado, 30);
      expect(find.byKey(const Key('guardando')), findsNothing);

      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: acciones,
          ocupado: true,
          onEstiloYArmado: () => tocados.add('estilo'));
      expect(find.byKey(const Key('guardando')), findsOneWidget);
      // Los botones siguen en su lugar, apagados.
      await tester.tap(find.byKey(const Key('accion_dejar_libre')),
          warnIfMissed: false);
      await tester.tap(find.byKey(const Key('estilo_y_armado')),
          warnIfMissed: false);
      expect(tocados, isEmpty);
    });

    testWidgets('una familia sin mesa dice cuáles tiene fijadas', (tester) async {
      final armado = _armado();
      await _mostrar(
        tester,
        plano: _plano(
          armado: armado,
          config: const ConfigPlano(fijadas: {
            31: MesaFijada(alumnoId: 'vega'),
            32: MesaFijada(alumnoId: 'vega'),
          }),
        ),
        acciones: _acciones([]),
      );
      await prender(tester);
      await tester.enterText(find.byKey(const Key('buscar')), 'vega');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_vega')));
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('fijadas_de_la_familia'))).data,
        'Tiene fijadas la 31 y la 32.',
      );
      expect(find.text('Fijarle otras mesas'), findsOneWidget);
      expect(find.text('Quitar sus mesas fijadas'), findsOneWidget);
    });

    testWidgets('una baja que conserva su mesa se ve, y no se la toca',
        (tester) async {
      final armado = _armado();
      final conBaja = [
        ..._alumnos,
        _alumno('paz', '[BAJA] PAZ, IVÁN', mesas: [33]),
      ];
      await _mostrar(tester,
          plano: _plano(armado: armado, alumnos: conBaja),
          alumnos: conBaja,
          acciones: _acciones([]));
      await prender(tester);
      await _tocarMesa(tester, armado, 33);
      expect(_elegido(tester).first, '[BAJA] PAZ, IVÁN');
      expect(find.textContaining('Está de baja y conserva su mesa'), findsOneWidget);
      expect(find.byKey(const Key('accion_mover')), findsNothing);
      expect(find.byKey(const Key('accion_cambiar')), findsNothing);
      await tester.tap(find.byKey(const Key('soltar')));
      await tester.pump();
    });

    testWidgets('a una baja con mesa se le liberan las mesas desde su tarjeta '
        '(6.9.13)', (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      final conBaja = [
        ..._alumnos,
        _alumno('paz', '[BAJA] PAZ, IVÁN', mesas: [33]),
      ];
      await _mostrar(tester,
          plano: _plano(armado: armado, alumnos: conBaja),
          alumnos: conBaja,
          acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 33);
      expect(
        find.textContaining('Si no vuelve, liberá sus mesas desde acá.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('motivo_liberar_de_baja')), findsNothing);
      await tester.tap(find.byKey(const Key('liberar_de_baja')));
      await tester.pump();
      expect(tocados, ['liberar paz']);
    });

    testWidgets('sin modo jefe, LIBERAR SUS MESAS se ve apagado y con el motivo',
        (tester) async {
      final conBaja = [
        ..._alumnos,
        _alumno('paz', '[BAJA] PAZ, IVÁN', mesas: [33]),
      ];
      await _mostrar(tester,
          plano: _plano(alumnos: conBaja),
          alumnos: conBaja,
          resaltar: 'paz',
          soloJefe: true);
      final boton = tester
          .widget<ButtonStyleButton>(find.byKey(const Key('liberar_de_baja')));
      expect(boton.onPressed, isNull);
      expect(
        tester.widget<Text>(find.byKey(const Key('motivo_liberar_de_baja'))).data,
        kSoloEnModoJefe,
      );
    });

    testWidgets('una baja sin mesa no tiene nada que liberar', (tester) async {
      final conBaja = [..._alumnos, _alumno('paz', '[BAJA] PAZ, IVÁN')];
      await _mostrar(tester,
          plano: _plano(alumnos: conBaja), alumnos: conBaja, resaltar: 'paz');
      expect(find.byKey(const Key('liberar_de_baja')), findsNothing);
      expect(find.textContaining('Está de baja y no tiene mesa'), findsOneWidget);
    });

    testWidgets('se puede cancelar lo que se estaba por hacer', (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await _tocarMesa(tester, armado, 8);
      await tester.tap(find.byKey(const Key('accion_mover')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cancelar_espera')));
      await tester.pump();
      // Ahora tocar una mesa la elige, no mueve a nadie.
      await _tocarMesa(tester, armado, 30);
      expect(tocados, isEmpty);
      expect(_elegido(tester).first, 'Mesa 30');
    });

    testWidgets('a una familia sin mesa se le fijan desde donde se toca',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await tester.enterText(find.byKey(const Key('buscar')), 'vega');
      await tester.pump();
      await tester.tap(find.byKey(const Key('resultado_vega')));
      await tester.pump();
      // Sin mesa no hay qué mover ni qué cambiar.
      expect(find.byKey(const Key('accion_mover')), findsNothing);
      expect(find.byKey(const Key('accion_quitar_fijada')), findsNothing);
      await tester.tap(find.byKey(const Key('accion_fijar')));
      await tester.pump();
      expect(franja(tester),
          'Tocá la mesa donde empieza VEGA: se le fijan 2 mesas seguidas.');
      await _tocarMesa(tester, armado, 31);
      expect(tocados, ['fijar vega desde 31']);
    });

    testWidgets('una libre vuelve a usarse; una fijada se puede quitar',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(
        tester,
        plano: _plano(
          armado: armado,
          config: const ConfigPlano(
            fijadas: {
              31: MesaFijada(alumnoId: 'vega'),
              32: MesaFijada(alumnoId: 'vega'),
              // Para una familia que ya no está en la fiesta.
              35: MesaFijada(alumnoId: 'fantasma'),
            },
            libres: {34: MesaLibre()},
          ),
        ),
        acciones: _acciones(tocados),
      );
      await prender(tester);
      await _tocarMesa(tester, armado, 34);
      await tester.tap(find.byKey(const Key('accion_volver_a_usar')));
      await _tocarMesa(tester, armado, 31);
      await tester.tap(find.byKey(const Key('accion_quitar_fijada')));
      await _tocarMesa(tester, armado, 35);
      // No se dibuja como fijada, pero lo está: no se puede fijar ni dejar
      // libre hasta quitarla.
      expect(find.byKey(const Key('accion_dejar_libre')), findsNothing);
      await tester.tap(find.byKey(const Key('accion_quitar_fijada')));
      expect(tocados, [
        'usar 34',
        'quitar fijadas de vega',
        'quitar fijada de la 35',
      ]);
    });

    testWidgets('LISTO apaga Personalizar y lo que se estaba por hacer',
        (tester) async {
      final tocados = <String>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones(tocados));
      await prender(tester);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
      await _tocarMesa(tester, armado, 30);
      expect(find.byKey(const Key('accion_dejar_libre')), findsNothing);
      expect(tocados, isEmpty);
    });
  });

  group('los botones', () {
    testWidgets('solo aparecen los que tienen acción', (tester) async {
      var estilo = 0;
      await _mostrar(tester, onEstiloYArmado: () => estilo++);
      expect(find.byKey(const Key('personalizar')), findsNothing);
      expect(find.byKey(const Key('imprimir')), findsNothing);
      expect(find.byKey(const Key('historial')), findsNothing);
      await tester.tap(find.byKey(const Key('estilo_y_armado')));
      expect(estilo, 1);
    });

    testWidgets('con todas las acciones, los cuatro', (tester) async {
      final tocados = <String>[];
      await _mostrar(
        tester,
        onEstiloYArmado: () => tocados.add('estilo'),
        acciones: _acciones(tocados),
        onImprimir: () => tocados.add('imprimir'),
        onHistorial: () => tocados.add('historial'),
      );
      for (final k in ['estilo_y_armado', 'imprimir', 'historial']) {
        await tester.tap(find.byKey(Key(k)));
      }
      expect(tocados, ['estilo', 'imprimir', 'historial']);
      expect(find.byKey(const Key('personalizar')), findsOneWidget);
    });
  });

  group('personalizar: las pestañas y Medidas', () {
    Future<void> abrirMedidas(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_medidas')));
      await tester.pump();
    }

    String texto(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const Key('texto_personalizar')))
        .data!;

    testWidgets('sin con qué guardar medidas no hay pestañas: queda como antes',
        (tester) async {
      await _mostrar(tester, acciones: _acciones([]));
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsOneWidget);
      expect(find.byKey(const Key('pestanas_personalizar')), findsNothing);
    });

    testWidgets('Personalizar abre en Mesas, y Medidas cambia el panel',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], medidas: []));
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('pestanas_personalizar')), findsOneWidget);
      expect(texto(tester), startsWith('Personalizar las mesas'));
      expect(find.byKey(const Key('buscar')), findsOneWidget);
      expect(find.byKey(const Key('panel_medidas')), findsNothing);
      expect(_vista(tester).lugares, isNull);

      await tester.tap(find.byKey(const Key('pestana_medidas')));
      await tester.pump();
      expect(texto(tester), startsWith('Los lados del playón'));
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(find.byKey(const Key('buscar')), findsNothing);
      // El plano muestra el lugar de cada mesa, y no se elige nada.
      expect(_vista(tester).lugares, const MedidasPlano());
      expect(_vista(tester).onTapMesa, isNull);

      // De vuelta en Mesas, todo como estaba.
      await tester.tap(find.byKey(const Key('pestana_mesas')));
      await tester.pump();
      expect(find.byKey(const Key('buscar')), findsOneWidget);
      expect(_vista(tester).lugares, isNull);
      await _tocarMesa(tester, armado, 30);
      expect(find.byKey(const Key('accion_dejar_libre')), findsOneWidget);
    });

    testWidgets('lo que se escribe se ve en el plano antes de guardar',
        (tester) async {
      await _mostrar(tester, acciones: _acciones([], medidas: []));
      await abrirMedidas(tester);
      await tester.enterText(find.byKey(const Key('medida_lugar')), '2,4');
      await tester.pump();
      expect(_vista(tester).lugares!.lugarMesaM, 2.4);
      // Algo que no sirve no se dibuja: vuelve a lo guardado.
      await tester.enterText(find.byKey(const Key('medida_lugar')), '9');
      await tester.pump();
      expect(_vista(tester).lugares, const MedidasPlano());
    });

    testWidgets('con medidas sin guardar no se sale ni se cambia de pestaña',
        (tester) async {
      final guardadas = <MedidasPlano>[];
      await _mostrar(tester, acciones: _acciones([], medidas: guardadas));
      await abrirMedidas(tester);
      await tester.enterText(find.byKey(const Key('medida_lugar')), '2,4');
      await tester.pump();

      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('pista'))).data,
        'Hay medidas sin guardar: tocá GUARDAR MEDIDAS o DESCARTAR.',
      );
      await tester.tap(find.byKey(const Key('pestana_mesas')));
      await tester.pump();
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      // El botón de abajo tampoco saca.
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(guardadas, isEmpty);

      // Descartando, se sale.
      await tester.tap(find.byKey(const Key('descartar_medidas')));
      await tester.pump();
      expect(find.byKey(const Key('pista')), findsNothing);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
    });

    testWidgets('GUARDAR avisa las medidas; al llegar guardadas, sigue en '
        'Medidas y ya no hay nada pendiente', (tester) async {
      final guardadas = <MedidasPlano>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones([], medidas: guardadas));
      await abrirMedidas(tester);
      await tester.enterText(find.byKey(const Key('medida_lugar')), '2,4');
      await tester.pump();
      await tester.tap(find.byKey(const Key('guardar_medidas')));
      await tester.pump();
      expect(guardadas.single.lugarMesaM, 2.4);

      // La pantalla vuelve con lo guardado.
      await _mostrar(
        tester,
        plano: _plano(
          armado: armado,
          config: ConfigPlano(medidas: guardadas.single),
        ),
        acciones: _acciones([], medidas: guardadas),
      );
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(find.text('MEDIDAS GUARDADAS'), findsOneWidget);
      expect(_vista(tester).lugares!.lugarMesaM, 2.4);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
    });

    testWidgets('si el salón quedó armado a otra distancia, lo dice y lleva a '
        'armarlo de nuevo', (tester) async {
      var abrio = 0;
      final sinMesa = [_alumno('vega', 'VEGA, ANA', extras: 1)];
      await _mostrar(
        tester,
        alumnos: sinMesa,
        plano: _plano(
          alumnos: sinMesa,
          config: const ConfigPlano(medidas: MedidasPlano(lugarMesaM: 2.5)),
        ),
        acciones: _acciones([], medidas: []),
        onEstiloYArmado: () => abrio++,
      );
      await abrirMedidas(tester);
      final aviso = tester
          .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('aviso_medidas')),
            matching: find.byType(Text),
          ))
          .first
          .data!;
      expect(aviso, contains('El salón está armado a 2 m entre mesas'));
      expect(aviso, contains('la medida guardada es 2,5 m'));
      expect(aviso, contains('ESTILO Y ARMADO → A medida del playón'));
      await tester.ensureVisible(find.byKey(const Key('accion_aviso_medidas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion_aviso_medidas')));
      expect(abrio, 1);
    });

    testWidgets('el botón del aviso abre para armar de nuevo, no como siempre',
        (tester) async {
      final tocados = <String>[];
      final sinMesa = [_alumno('vega', 'VEGA, ANA', extras: 1)];
      await _mostrar(
        tester,
        alumnos: sinMesa,
        plano: _plano(
          alumnos: sinMesa,
          config: const ConfigPlano(medidas: MedidasPlano(lugarMesaM: 2.5)),
        ),
        acciones: _acciones([], medidas: []),
        onEstiloYArmado: () => tocados.add('como siempre'),
        onRearmar: () => tocados.add('armar de nuevo'),
      );
      await abrirMedidas(tester);
      await tester.ensureVisible(find.byKey(const Key('accion_aviso_medidas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accion_aviso_medidas')));
      expect(tocados, ['armar de nuevo']);
      // El botón del pie sigue abriendo como siempre.
      await tester.tap(find.byKey(const Key('estilo_y_armado')));
      expect(tocados, ['armar de nuevo', 'como siempre']);
    });

    testWidgets('la barra de desplazamiento de Medidas queda a la vista',
        (tester) async {
      await _mostrar(tester, acciones: _acciones([], medidas: []));
      await abrirMedidas(tester);
      final barra =
          tester.widget<Scrollbar>(find.byKey(const Key('barra_medidas')));
      expect(barra.thumbVisibility, isTrue);
      expect(barra.controller, isNotNull);
    });

    testWidgets('con familias ya sentadas no ofrece armar de nuevo',
        (tester) async {
      await _mostrar(
        tester,
        plano: _plano(
          config: const ConfigPlano(medidas: MedidasPlano(lugarMesaM: 2.5)),
        ),
        acciones: _acciones([], medidas: []),
        onEstiloYArmado: () {},
      );
      await abrirMedidas(tester);
      final aviso = tester
          .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('aviso_medidas')),
            matching: find.byType(Text),
          ))
          .first
          .data!;
      expect(aviso, contains('Ya hay familias con mesa'));
      expect(find.byKey(const Key('accion_aviso_medidas')), findsNothing);
    });

    testWidgets('un armado del Canva no lleva ese aviso', (tester) async {
      await _mostrar(
        tester,
        plano: _plano(
          armado: ArmadosPredefinidos.normal2aPagina3(),
          config: const ConfigPlano(medidas: MedidasPlano(lugarMesaM: 2.5)),
        ),
        acciones: _acciones([], medidas: []),
      );
      await abrirMedidas(tester);
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(find.byKey(const Key('aviso_medidas')), findsNothing);
    });

    testWidgets('si se redibuja el hormigón, sigue en Medidas con el zoom en '
        'su lugar', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], medidas: []));
      await abrirMedidas(tester);
      await tester.tap(find.byKey(const Key('acercar')));
      await tester.pump();
      expect(_zoom(tester), greaterThan(1));

      const nuevo = PlayonReal(frenteM: 34, fondoM: 52, profundidadM: 45);
      await _mostrar(
        tester,
        plano: _plano(
          armado: ArmarAMedida.conPlayon(armado, nuevo),
          config: const ConfigPlano(medidas: MedidasPlano(playon: nuevo)),
        ),
        acciones: _acciones([], medidas: []),
      );
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      // La hoja cambió de tamaño: el zoom de antes ya no apunta a lo mismo.
      expect(_zoom(tester), 1);
    });
  });

  group('personalizar: Colores y textos', () {
    Future<void> abrirColores(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_colores')));
      await tester.pump();
    }

    testWidgets('la pestaña aparece si hay con qué guardar, al lado de las '
        'otras', (tester) async {
      await _mostrar(tester, acciones: _acciones([], medidas: []));
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('pestana_medidas')), findsOneWidget);
      expect(find.byKey(const Key('pestana_colores')), findsNothing);

      await _mostrar(tester, acciones: _acciones([], medidas: [], colores: []));
      expect(find.byKey(const Key('pestana_colores')), findsOneWidget);
    });

    testWidgets('lista las divisiones de la fiesta: las de la leyenda y las '
        'que todavía no tienen mesa', (tester) async {
      final alumnos = [
        ..._alumnos,
        _alumno('paz', 'PAZ, LEO', division: '6° A'),
        _alumno('rey', 'REY, EMA', division: '4° C'),
      ];
      await _mostrar(tester,
          alumnos: alumnos, acciones: _acciones([], colores: []));
      await abrirColores(tester);
      expect(find.byKey(const Key('panel_colores')), findsOneWidget);
      expect(find.byKey(const Key('buscar')), findsNothing);
      // 5° A y 5° B ya tienen mesa: van primero, con su color marcado. Las
      // otras dos, después, en orden.
      final nombres = tester
          .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('panel_colores')),
            matching: find.byType(Text),
          ))
          .map((t) => t.data)
          .where((t) => t != null && t.contains('°'))
          .toList();
      expect(nombres, ['5° A', '5° B', '4° C', '6° A']);
      expect(_vista(tester).onTapMesa, isNull);
    });

    testWidgets('antes del sorteo dice que el color todavía no se ve en el '
        'plano', (tester) async {
      final sinSortear = [
        _alumno('gomez', 'GÓMEZ, SOFÍA'),
        _alumno('sosa', 'SOSA, LUZ', division: '5° B'),
      ];
      await _mostrar(
        tester,
        alumnos: sinSortear,
        plano: _plano(alumnos: sinSortear),
        acciones: _acciones([], colores: []),
      );
      await abrirColores(tester);
      expect(
        tester.widget<Text>(find.byKey(const Key('colores_sin_sorteo'))).data,
        'Todavía no hay mesas sorteadas: el color de cada división se va a '
        'ver en el plano cuando tenga sus mesas.',
      );
      // Ninguna lleva el rótulo suelto: lo dice el aviso de arriba.
      expect(find.textContaining('todavía sin mesas'), findsNothing);
    });

    testWidgets('con la escuela sorteada, la división que todavía no tiene '
        'mesas lo dice', (tester) async {
      final alumnos = [..._alumnos, _alumno('paz', 'PAZ, LEO', division: '6° A')];
      await _mostrar(tester,
          alumnos: alumnos, acciones: _acciones([], colores: []));
      await abrirColores(tester);
      expect(find.byKey(const Key('colores_sin_sorteo')), findsNothing);
      expect(find.byKey(const Key('sin_mesas_6A')), findsOneWidget);
      expect(find.byKey(const Key('sin_mesas_5A')), findsNothing);
    });

    testWidgets('dice que en papel sale el mismo color, y la barra queda a la '
        'vista', (tester) async {
      await _mostrar(tester, acciones: _acciones([], colores: []));
      await abrirColores(tester);
      expect(
        tester.widget<Text>(find.byKey(const Key('colores_en_papel'))).data,
        'En el plano impreso sale el mismo color, en tono claro.',
      );
      expect(
        tester
            .widget<Scrollbar>(find.byKey(const Key('barra_colores')))
            .thumbVisibility,
        isTrue,
      );
    });

    testWidgets('el color elegido se ve en el plano y en la leyenda antes de '
        'guardar', (tester) async {
      final guardados = <ColoresYTextos>[];
      await _mostrar(tester, acciones: _acciones([], colores: guardados));
      expect(_vista(tester).tema.colorDivision(0),
          TemaPlano.arquitecto.divisiones[0]);
      await abrirColores(tester);
      await tester.tap(find.byKey(const Key('color_5A_5')));
      await tester.pump();
      expect(_vista(tester).tema.colorDivision(0),
          TemaPlano.arquitecto.divisiones[5]);
      // La otra división no cambió.
      expect(_vista(tester).tema.colorDivision(1),
          TemaPlano.arquitecto.divisiones[1]);
      expect(guardados, isEmpty);

      // Sin guardar no se sale.
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_colores')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('pista'))).data,
        'Hay colores o textos sin guardar: tocá GUARDAR o DESCARTAR.',
      );

      await tester.tap(find.byKey(const Key('guardar_colores')));
      await tester.pump();
      expect(guardados.single.colores, {'5A': 5});
    });

    testWidgets('con lo guardado, el plano y la leyenda llevan ese color, '
        'también fuera de Personalizar', (tester) async {
      await _mostrar(
        tester,
        plano: _plano(config: const ConfigPlano(colores: {'5B': 6})),
        acciones: _acciones([], colores: []),
      );
      expect(_vista(tester).tema.colorDivision(0),
          TemaPlano.arquitecto.divisiones[0]);
      expect(_vista(tester).tema.colorDivision(1),
          TemaPlano.arquitecto.divisiones[6]);
    });

    testWidgets('el título y el subtítulo se ven arriba, y mientras se '
        'escriben', (tester) async {
      await _mostrar(tester, acciones: _acciones([], colores: []));
      expect(find.byKey(const Key('titulo_del_plano')), findsNothing);
      await abrirColores(tester);
      await tester.enterText(
          find.byKey(const Key('texto_titulo')), 'Egresados 2026');
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const Key('titulo_del_plano')),
          matching: find.text('Egresados 2026'),
        ),
        findsOneWidget,
      );

      await _mostrar(
        tester,
        plano: _plano(
          config: const ConfigPlano(
            titulo: 'Egresados 2026',
            subtitulo: 'Costa Surubí',
          ),
        ),
        acciones: _acciones([], colores: []),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('titulo_del_plano')),
          matching: find.text('Costa Surubí'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('el texto de un sector se ve en el plano mientras se escribe, '
        'y las mesas no se mueven', (tester) async {
      final guardados = <ColoresYTextos>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones([], colores: guardados));
      await abrirColores(tester);
      final i = armado.sectores
          .indexWhere((s) => s.tipo == TipoSector.escenario);
      await tester.ensureVisible(find.byKey(Key('texto_sector_$i')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(Key('texto_sector_$i')), 'Escenario Mayor');
      await tester.pump();
      final visto = _vista(tester).armado;
      expect(visto.sectores[i].texto, 'Escenario Mayor');
      expect(visto.sectores[i].caja, armado.sectores[i].caja);
      expect(visto.numeros, armado.numeros);

      await tester.tap(find.byKey(const Key('guardar_colores')));
      await tester.pump();
      expect(guardados.single.sectores.single.texto, 'Escenario Mayor');
      expect(
        identical(guardados.single.sectores.single.sector, armado.sectores[i]),
        isTrue,
      );
    });

    testWidgets('al llegar guardado, sigue en la pestaña y ya no hay nada '
        'pendiente', (tester) async {
      final guardados = <ColoresYTextos>[];
      await _mostrar(tester, acciones: _acciones([], colores: guardados));
      await abrirColores(tester);
      await tester.tap(find.byKey(const Key('color_5A_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('guardar_colores')));
      await tester.pump();

      await _mostrar(
        tester,
        plano: _plano(config: const ConfigPlano(colores: {'5A': 5})),
        acciones: _acciones([], colores: guardados),
      );
      expect(find.byKey(const Key('panel_colores')), findsOneWidget);
      expect(find.text('GUARDADO'), findsOneWidget);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
      // Y el color queda.
      expect(_vista(tester).tema.colorDivision(0),
          TemaPlano.arquitecto.divisiones[5]);
    });
  });

  group('personalizar: Acomodar', () {
    // Una mesa vacía de la última fila: correrla hacia el fondo no la deja
    // encima de ninguna otra.
    final fondo = () {
      final a = _armado();
      final libres = a.mesas.where((m) => !{8, 9, 20}.contains(m.numero));
      final abajo = libres.map((m) => m.y).reduce((x, y) => x > y ? x : y);
      return libres.firstWhere((m) => m.y == abajo).numero;
    }();

    Future<void> abrir(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_acomodar')));
      await tester.pump();
    }

    String texto(WidgetTester tester, String clave) =>
        tester.widget<Text>(find.byKey(Key(clave))).data!;

    String elegido(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(
          of: find.byKey(const Key('elegido_acomodar')),
          matching: find.byType(Text),
        ))
        .first
        .data!;

    bool prendido(WidgetTester tester, String clave) =>
        tester.widget<ButtonStyleButton>(find.byKey(Key(clave))).onPressed !=
        null;

    /// Separa todo el salón a 2,5 m: dos mesas quedan fuera del hormigón.
    Future<void> separar(WidgetTester tester) async {
      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(2.5);
      await tester.pump();
      await tester.tap(find.byKey(const Key('separar_aplicar')));
      await tester.pump();
    }

    testWidgets('un aviso dice de qué mesas habla, se toca y lleva a ellas, '
        'de a una', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await separar(tester);

      // El del panel (el encabezado también lo dice, más corto).
      final aviso = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('aviso_acomodar_0')),
          matching: find.byType(Text),
        ),
      );
      expect(aviso.data, startsWith('2 mesas no entran en el hormigón: la '));
      expect(aviso.data, endsWith('. Correlas o marcalas de pasto.'));
      final mesas = [
        for (final m in RegExp(r'la (\d+)').allMatches(aviso.data!))
          int.parse(m.group(1)!),
      ];
      expect(mesas, hasLength(2));
      expect(elegido(tester),
          'Tocá una mesa, un sector o el piso del playón, o arrastralo.');

      // Toca el aviso: va a la primera y la deja elegida, con el plano
      // acercado a ella.
      await tester.ensureVisible(find.byKey(const Key('aviso_acomodar_0')));
      await tester.tap(find.byKey(const Key('aviso_acomodar_0')));
      await tester.pump();
      expect(elegido(tester), 'Mesa ${mesas[0]} · vacía');
      expect(_zoom(tester), greaterThan(2));
      // Otro toque: la que sigue. Y después vuelve a la primera.
      await tester.tap(find.byKey(const Key('aviso_acomodar_0')));
      await tester.pump();
      expect(elegido(tester), 'Mesa ${mesas[1]} · vacía');
      await tester.tap(find.byKey(const Key('aviso_acomodar_0')));
      await tester.pump();
      expect(elegido(tester), 'Mesa ${mesas[0]} · vacía');
    });

    testWidgets('por qué no se puede guardar va pegado a GUARDAR, fuera de lo '
        'que se desliza, y lleva a la mesa', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      final a = armado.mesa(30)!;
      final vecina = armado.mesasDeHoja(a.hoja).firstWhere(
          (m) => m.numero != 30 && armado.distanciaM(30, m.numero)! < 2.1);
      await _arrastrarMesa(
        tester,
        30,
        Offset(armado.aMetros(vecina.x - a.x), armado.aMetros(vecina.y - a.y)),
      );
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      final bloqueo = find.byKey(const Key('bloqueo_0'));
      expect(bloqueo, findsOneWidget);
      // No está adentro de la lista que se desliza.
      expect(
        find.ancestor(of: bloqueo, matching: find.byType(ListView)),
        findsNothing,
      );
      // Y queda justo arriba del botón.
      final caja = tester.getRect(bloqueo);
      final guardar = tester.getRect(find.byKey(const Key('guardar_acomodo')));
      expect(caja.bottom, lessThanOrEqualTo(guardar.top));
      expect(guardar.top - caja.bottom, lessThan(24));

      // Se toca y lleva a una de las dos que se pisan; otro toque, a la otra.
      await tester.tap(bloqueo);
      await tester.pump();
      final primera = elegido(tester);
      await tester.tap(bloqueo);
      await tester.pump();
      final segunda = elegido(tester);
      expect({primera, segunda}, hasLength(2));
      expect(
        {primera, segunda}.map((t) => t.split(' · ').first).toSet(),
        {'Mesa 30', 'Mesa ${vecina.numero}'},
      );
    });

    testWidgets('con la vista previa de separar abierta, dice por qué GUARDAR '
        'está gris', (tester) async {
      await _mostrar(tester,
          plano: _plano(armado: _armado()), acciones: _acciones([], salon: []));
      await abrir(tester);
      await tester.tap(find.byKey(const Key('acomodar_agregar')));
      await tester.pump();
      expect(find.byKey(const Key('motivo_sin_guardar')), findsNothing);
      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(2.2);
      await tester.pump();
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      expect(
        texto(tester, 'motivo_sin_guardar'),
        'Para guardar, primero tocá APLICAR o CANCELAR en Separar o juntar.',
      );
    });

    testWidgets('la barra de desplazamiento del panel queda a la vista',
        (tester) async {
      await _mostrar(tester,
          plano: _plano(armado: _armado()), acciones: _acciones([], salon: []));
      await abrir(tester);
      final barra =
          tester.widget<Scrollbar>(find.byKey(const Key('barra_acomodar')));
      expect(barra.thumbVisibility, isTrue);
      expect(barra.controller, isNotNull);
    });

    testWidgets('el encabezado dice lo que se está probando, no lo guardado',
        (tester) async {
      await _mostrar(tester,
          plano: _plano(armado: _armado()), acciones: _acciones([], salon: []));
      await abrir(tester);
      expect(texto(tester, 'encabezado_detalle'), startsWith('40 mesas'));
      expect(find.byKey(const Key('encabezado_sin_guardar')), findsNothing);

      await tester.tap(find.byKey(const Key('acomodar_agregar')));
      await tester.pump();
      expect(texto(tester, 'encabezado_detalle'), startsWith('41 mesas'));
      expect(find.byKey(const Key('encabezado_sin_guardar')), findsOneWidget);

      // Deshecho, vuelve a decir lo guardado.
      await tester.tap(find.byKey(const Key('acomodar_deshacer')));
      await tester.pump();
      expect(texto(tester, 'encabezado_detalle'), startsWith('40 mesas'));
      expect(find.byKey(const Key('encabezado_sin_guardar')), findsNothing);
    });

    testWidgets('con mesas fuera del hormigón, el encabezado ya no dice que '
        'entran', (tester) async {
      await _mostrar(tester,
          plano: _plano(armado: _armado()), acciones: _acciones([], salon: []));
      await abrir(tester);
      final antes =
          tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('titular')),
        matching: find.byType(Text),
      )).data!;
      await separar(tester);
      final despues =
          tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('titular')),
        matching: find.byType(Text),
      )).data!;
      expect(antes, startsWith('Entran'));
      expect(despues, '2 mesas no entran en el hormigón');
      expect(find.byKey(const Key('encabezado_sin_guardar')), findsOneWidget);
    });

    testWidgets('con el plano acercado, la mesa que se agrega queda a la vista',
        (tester) async {
      await _mostrar(tester,
          plano: _plano(armado: _armado()), acciones: _acciones([], salon: []));
      await abrir(tester);
      await tester.tap(find.byKey(const Key('acercar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('acercar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('acomodar_agregar')));
      await tester.pump();
      // `_enPantalla` ya da el lugar con el zoom puesto.
      final vista = tester.getRect(find.byType(InteractiveViewer));
      expect(vista.contains(_enPantalla(tester, 41)), isTrue);
      expect(_zoom(tester), greaterThan(2));
    });

    testWidgets('la pestaña va segunda, y abre con el salón como está',
        (tester) async {
      final armado = _armado();
      await _mostrar(
        tester,
        plano: _plano(armado: armado),
        acciones: _acciones([], medidas: [], colores: [], salon: []),
      );
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      final pestanas = tester
          .widget<SegmentedButton<ModoPersonalizar>>(
              find.byKey(const Key('pestanas_personalizar')))
          .segments
          .map((s) => s.value)
          .toList();
      expect(pestanas, ModoPersonalizar.values);

      await tester.tap(find.byKey(const Key('pestana_acomodar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_acomodar')), findsOneWidget);
      expect(find.byKey(const Key('buscar')), findsNothing);
      expect(elegido(tester), startsWith('Tocá una mesa'));
      // Se ve el lugar que pide cada mesa, y no hay nada para guardar.
      expect(_vista(tester).lugares, const MedidasPlano());
      expect(identical(_vista(tester).armado, armado), isTrue);
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      expect(find.text('SALÓN GUARDADO'), findsOneWidget);
      expect(find.byKey(const Key('descartar_acomodo')), findsNothing);
      expect(prendido(tester, 'acomodar_sacar'), isFalse);
      expect(prendido(tester, 'acomodar_deshacer'), isFalse);
    });

    testWidgets('apretar una mesa la elige y dice si se puede sacar',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await tester.tapAt(_enPantalla(tester, 30));
      await tester.pump();
      expect(elegido(tester), 'Mesa 30 · vacía');
      // Y a cuánto está de las tres más cercanas.
      expect(texto(tester, 'detalle_acomodar'), startsWith('A 2 m de la '));
      await tester.tapAt(_enPantalla(tester, 8));
      await tester.pump();
      expect(elegido(tester), 'Mesa 8 · la tiene GÓMEZ');
      // Tocarla no la corrió: no hay nada para guardar ni deshacer.
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      expect(prendido(tester, 'acomodar_deshacer'), isFalse);
    });

    testWidgets('arrastrar corre la mesa de a cuartos de metro, sin guardar',
        (tester) async {
      final guardados = <(ArmadoSalon, ArmadoSalon)>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones([], salon: guardados));
      await abrir(tester);
      await _arrastrarMesa(tester, fondo, const Offset(0, 3));
      final antes = armado.mesa(fondo)!;
      final ahora = _vista(tester).armado.mesa(fondo)!;
      final corrida = armado.aMetros(ahora.y - antes.y);
      expect(corrida, closeTo(3, 0.26));
      expect((corrida / 0.25 - (corrida / 0.25).round()).abs(), lessThan(1e-6));
      expect(ahora.x, antes.x);
      // El plano no se desplazó mientras se arrastraba.
      expect(_zoom(tester), 1);
      expect(guardados, isEmpty);
      expect(elegido(tester), 'Mesa $fondo · vacía');
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
      expect(find.text('GUARDAR EL SALÓN'), findsOneWidget);

      // Deshacer la devuelve.
      await tester.tap(find.byKey(const Key('acomodar_deshacer')));
      await tester.pump();
      expect(_vista(tester).armado.mesa(fondo)!.y, antes.y);
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
    });

    testWidgets('GUARDAR avisa el salón del que se partió y el que quedó',
        (tester) async {
      final guardados = <(ArmadoSalon, ArmadoSalon)>[];
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones([], salon: guardados));
      await abrir(tester);
      await _arrastrarMesa(tester, fondo, const Offset(0, 3));
      await tester.tap(find.byKey(const Key('guardar_acomodo')));
      await tester.pump();
      final (base, nuevo) = guardados.single;
      expect(identical(base, armado), isTrue);
      expect(nuevo.mesa(fondo)!.y, greaterThan(armado.mesa(fondo)!.y));

      // Vuelve guardado: sigue en Acomodar, con la mesa elegida, sin nada
      // pendiente.
      await _mostrar(tester,
          plano: _plano(armado: nuevo),
          acciones: _acciones([], salon: guardados));
      expect(find.byKey(const Key('panel_acomodar')), findsOneWidget);
      expect(find.text('SALÓN GUARDADO'), findsOneWidget);
      expect(elegido(tester), 'Mesa $fondo · vacía');
      expect(prendido(tester, 'acomodar_deshacer'), isFalse);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
    });

    testWidgets('con cambios sin guardar no se sale; DESCARTAR pide dos veces',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await _arrastrarMesa(tester, 30, const Offset(0, 3));
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_acomodar')), findsOneWidget);
      expect(texto(tester, 'pista'), contains('cambios del salón sin guardar'));

      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      expect(find.text('¿DESCARTAR TODO?'), findsOneWidget);
      expect(_vista(tester).armado.mesa(30)!.y, isNot(armado.mesa(30)!.y));
      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      expect(identical(_vista(tester).armado, armado), isTrue);
      await tester.tap(find.byKey(const Key('salir_personalizar')));
      await tester.pump();
      expect(find.byKey(const Key('franja_personalizar')), findsNothing);
    });

    testWidgets('agregar da el número que sigue; una con familia no se saca',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await tester.tap(find.byKey(const Key('acomodar_agregar')));
      await tester.pump();
      expect(_vista(tester).armado.existe(41), isTrue);
      expect(elegido(tester), 'Mesa 41 · vacía');
      expect(texto(tester, 'mensaje_acomodar'),
          'Mesa 41 agregada: arrastrala a su lugar.');
      // La nueva se puede sacar.
      await tester.tap(find.byKey(const Key('acomodar_sacar')));
      await tester.pump();
      expect(_vista(tester).armado.existe(41), isFalse);
      // Una con familia, no: dice por qué y queda.
      await tester.tapAt(_enPantalla(tester, 8));
      await tester.pump();
      await tester.tap(find.byKey(const Key('acomodar_sacar')));
      await tester.pump();
      expect(_vista(tester).armado.existe(8), isTrue);
      expect(texto(tester, 'mensaje_acomodar'),
          'La mesa 8 no se saca: la tiene GÓMEZ. Se puede correr.');
    });

    testWidgets('marcar de pasto y volver', (tester) async {
      await _mostrar(tester, acciones: _acciones([], salon: []));
      await abrir(tester);
      await tester.tapAt(_enPantalla(tester, 30));
      await tester.pump();
      await tester.tap(find.byKey(const Key('acomodar_pasto')));
      await tester.pump();
      expect(_vista(tester).armado.pasto, {30});
      expect(elegido(tester), 'Mesa 30 · vacía · en el pasto');
      expect(find.text('Sacar del pasto'), findsOneWidget);
    });

    testWidgets('una mesa encima de otra no deja guardar, y lo dice',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      final a = armado.mesa(30)!;
      final vecina = armado.mesasDeHoja(a.hoja).firstWhere(
          (m) => m.numero != 30 && armado.distanciaM(30, m.numero)! < 2.1);
      final metros = Offset(
        armado.aMetros(vecina.x - a.x),
        armado.aMetros(vecina.y - a.y),
      );
      await _arrastrarMesa(tester, 30, metros);
      expect(find.byKey(const Key('bloqueo_0')), findsOneWidget);
      expect(find.textContaining('se pisan'), findsOneWidget);
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
    });

    testWidgets('separar o juntar: se ve antes, y recién cambia con APLICAR',
        (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      expect(texto(tester, 'separar_metros'), '2 m');
      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(2.5);
      await tester.pump();
      expect(texto(tester, 'separar_metros'), '2,5 m');
      // Se mide con el lugar que pide cada mesa, como los avisos de después.
      expect(texto(tester, 'separar_previa'), '2 quedan fuera del hormigón.');
      expect(
        tester.widget<Text>(find.byKey(const Key('texto_personalizar'))).data,
        startsWith('Así quedaría'),
      );
      // El plano ya lo muestra, pero no se puede guardar ni arrastrar.
      expect(_vista(tester).armado.distanciaM(1, 2), closeTo(2.5, 1e-6));
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      await _arrastrarMesa(tester, 30, const Offset(0, 2));
      expect(_vista(tester).armado.distanciaM(1, 2), closeTo(2.5, 1e-6));

      await tester.tap(find.byKey(const Key('separar_cancelar')));
      await tester.pump();
      expect(identical(_vista(tester).armado, armado), isTrue);
      expect(texto(tester, 'separar_metros'), '2 m');

      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(2.5);
      await tester.pump();
      await tester.tap(find.byKey(const Key('separar_aplicar')));
      await tester.pump();
      expect(_vista(tester).armado.distanciaM(1, 2), closeTo(2.5, 1e-6));
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
      expect(texto(tester, 'separar_metros'), '2,5 m');
      // Lo que dijo la vista previa es lo que avisa el salón ya aplicado: en
      // el panel, con sus mesas, y arriba, en el encabezado.
      expect(
        find.descendant(
          of: find.byKey(const Key('panel_acomodar')),
          matching: find.textContaining('2 mesas no entran en el hormigón: '),
        ),
        findsOneWidget,
      );
      expect(find.text('2 mesas no entran en el hormigón'), findsOneWidget);
    });

    testWidgets('separar: a una distancia que borraría un pasillo, APLICAR '
        'queda gris y dice hasta dónde se puede', (tester) async {
      final armado = ArmadosPredefinidos.normal2a2b();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(4.0);
      await tester.pump();
      expect(texto(tester, 'separar_previa'), contains('pasillo'));
      expect(texto(tester, 'separar_previa'), contains('Se puede hasta'));
      expect(prendido(tester, 'separar_aplicar'), isFalse);
      expect(prendido(tester, 'separar_cancelar'), isTrue);
      // Más cerca sí se puede, y los pasillos quedan donde estaban.
      tester
          .widget<Slider>(find.byKey(const Key('separar_paso')))
          .onChanged!(2.3);
      await tester.pump();
      expect(prendido(tester, 'separar_aplicar'), isTrue);
      await tester.tap(find.byKey(const Key('separar_aplicar')));
      await tester.pump();
      expect(_vista(tester).armado.cortes, armado.cortes);
    });

    testWidgets('si la otra PC sortea mientras se acomoda, lo dice, no deja '
        'guardar y apaga "volver al armado original"', (tester) async {
      final sinMesa = [_alumno('vega', 'VEGA, ANA', extras: 1)];
      final armado = _armado();
      final salon = <(ArmadoSalon, ArmadoSalon)>[];
      await _mostrar(tester,
          alumnos: sinMesa,
          plano: _plano(armado: armado, alumnos: sinMesa),
          acciones: _acciones([], salon: salon));
      await abrir(tester);
      // Medio metro: se corre sin encimarse con la de atrás.
      await _arrastrarMesa(tester, 30, const Offset(0, 0.5));
      final corrida = _vista(tester).armado.mesa(30)!.y;
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
      expect(find.byKey(const Key('motivo_sin_original')), findsNothing);

      // Baja el sorteo de la otra PC: VEGA ya tiene sus mesas.
      final sorteados = [
        _alumno('vega', 'VEGA, ANA', extras: 1, mesas: [29, 30]),
      ];
      await _mostrar(tester,
          alumnos: sorteados,
          plano: _plano(armado: armado, alumnos: sorteados),
          acciones: _acciones([], salon: salon));
      expect(texto(tester, 'pista'),
          contains('Cambiaron las mesas de las familias'));
      // Lo acomodado sigue a la vista, pero ya no se guarda.
      expect(_vista(tester).armado.mesa(30)!.y, corrida);
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      expect(find.textContaining('cambiaron las mesas de las familias'),
          findsOneWidget);
      // Con "El espacio" (6.1.0) el panel es más largo: se baja hasta ahí.
      await tester.ensureVisible(find.byKey(const Key('acomodar_original')));
      await tester.pump();
      expect(prendido(tester, 'acomodar_original'), isFalse);
      expect(texto(tester, 'motivo_sin_original'), contains('deshacé el sorteo'));
      expect(salon, isEmpty);
    });

    testWidgets('si la otra PC sortea y acá no se acomodó nada, la pestaña '
        'sigue con las familias nuevas, sin trabar nada', (tester) async {
      final sinMesa = [_alumno('vega', 'VEGA, ANA', extras: 1)];
      final armado = _armado();
      await _mostrar(tester,
          alumnos: sinMesa,
          plano: _plano(armado: armado, alumnos: sinMesa),
          acciones: _acciones([], salon: []));
      await abrir(tester);
      final sorteados = [
        _alumno('vega', 'VEGA, ANA', extras: 1, mesas: [29, 30]),
      ];
      await _mostrar(tester,
          alumnos: sorteados,
          plano: _plano(armado: armado, alumnos: sorteados),
          acciones: _acciones([], salon: []));
      expect(find.byKey(const Key('pista')), findsNothing);
      expect(texto(tester, 'motivo_sin_original'), contains('deshacé el sorteo'));
      // Y lo que se acomode ahora sí se puede guardar.
      await _arrastrarMesa(tester, 10, const Offset(0, 0.5));
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
    });

    testWidgets('volver al armado original: con familias sentadas está '
        'apagado, con el motivo', (tester) async {
      await _mostrar(tester, acciones: _acciones([], salon: []));
      await abrir(tester);
      expect(prendido(tester, 'acomodar_original'), isFalse);
      expect(texto(tester, 'motivo_sin_original'), contains('deshacé el sorteo'));
    });

    testWidgets('volver al armado original: antes del sorteo vuelve, sin '
        'guardar', (tester) async {
      final sinMesa = [_alumno('vega', 'VEGA, ANA', extras: 1)];
      final armado = _armado();
      await _mostrar(tester,
          alumnos: sinMesa,
          plano: _plano(armado: armado, alumnos: sinMesa),
          acciones: _acciones([], salon: []));
      await abrir(tester);
      expect(find.byKey(const Key('motivo_sin_original')), findsNothing);
      await _arrastrarMesa(tester, 30, const Offset(0, 3));
      await tester.ensureVisible(find.byKey(const Key('acomodar_original')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('acomodar_original')));
      await tester.pump();
      expect(_vista(tester).armado.mesa(30)!.y,
          closeTo(armado.mesa(30)!.y, 1e-6));
      expect(texto(tester, 'mensaje_acomodar'),
          startsWith('Volvió el armado original'));
    });

    testWidgets('si la otra PC cambia el salón mientras se acomoda, lo dice y '
        'no pierde lo hecho', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await _arrastrarMesa(tester, 30, const Offset(0, 3));
      final corrida = _vista(tester).armado.mesa(30)!.y;

      final deLaOtra = EditarArmado.marcarPasto(armado, 1, true);
      await _mostrar(tester,
          plano: _plano(armado: deLaOtra), acciones: _acciones([], salon: []));
      expect(texto(tester, 'pista'), contains('El salón guardado cambió'));
      expect(_vista(tester).armado.mesa(30)!.y, corrida);
      // Descartando se ve cómo quedó.
      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      expect(_vista(tester).armado.pasto, {1});
      expect(find.byKey(const Key('pista')), findsNothing);
    });

    testWidgets('con algo acomodado sin guardar, ESTILO Y ARMADO, IMPRIMIR e '
        'HISTORIAL no se abren: la franja dice qué falta', (tester) async {
      final tocados = <String>[];
      final pendiente = PendienteDelPlano();
      await _mostrar(tester,
          acciones: _acciones([], salon: []),
          onEstiloYArmado: () => tocados.add('estilo'),
          onImprimir: () => tocados.add('imprimir'),
          onHistorial: () => tocados.add('historial'),
          pendiente: pendiente);
      await abrir(tester);
      // Quien muestra el plano pregunta por acá antes de dejar salir.
      expect(pendiente.sinGuardar, isNull);
      await _arrastrarMesa(tester, 30, const Offset(0, 0.5));
      expect(pendiente.sinGuardar, contains('sin guardar'));
      for (final clave in ['estilo_y_armado', 'imprimir', 'historial']) {
        await tester.tap(find.byKey(Key(clave)));
        await tester.pump();
        expect(texto(tester, 'pista'), contains('sin guardar'), reason: clave);
      }
      expect(tocados, isEmpty);
      // Deshaciendo no queda nada pendiente, y vuelven a andar.
      await tester.tap(find.byKey(const Key('acomodar_deshacer')));
      await tester.pump();
      expect(pendiente.sinGuardar, isNull);
      await tester.tap(find.byKey(const Key('imprimir')));
      await tester.pump();
      expect(tocados, ['imprimir']);
    });

    testWidgets('un clic para elegir una mesa no la corre, aunque el mouse '
        'tiemble un par de píxeles', (tester) async {
      await _mostrar(tester, acciones: _acciones([], salon: []));
      await abrir(tester);
      final antes = _vista(tester).armado.mesa(30)!;
      final gesto = await tester.startGesture(_enPantalla(tester, 30));
      await tester.pump();
      await gesto.moveBy(const Offset(2, 2));
      await tester.pump();
      await gesto.up();
      await tester.pump();
      final despues = _vista(tester).armado.mesa(30)!;
      expect(despues.x, antes.x);
      expect(despues.y, antes.y);
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
      // Quedó elegida, que es lo que se quería.
      expect(elegido(tester), isNot(startsWith('Tocá una mesa')));
    });

    testWidgets('DESCARTAR dos veces vuelve al salón guardado, y Deshacer '
        'trae de vuelta lo acomodado', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado), acciones: _acciones([], salon: []));
      await abrir(tester);
      await _arrastrarMesa(tester, 30, const Offset(0, 0.5));
      final corrida = _vista(tester).armado.mesa(30)!.y;
      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('descartar_acomodo')));
      await tester.pump();
      expect(_vista(tester).armado.mesa(30)!.y, armado.mesa(30)!.y);
      expect(texto(tester, 'mensaje_acomodar'), contains('Con Deshacer vuelve'));
      await tester.tap(find.byKey(const Key('acomodar_deshacer')));
      await tester.pump();
      expect(_vista(tester).armado.mesa(30)!.y, corrida);
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
    });

    testWidgets('Medidas: con un casillero vacío no se cambia de pestaña, y '
        'lo demás que se corrigió no se pierde', (tester) async {
      await _mostrar(tester,
          acciones: _acciones([], medidas: [], colores: [], salon: []));
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_medidas')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('medida_frente')), '32');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('medida_costado')), '');
      await tester.pump();
      // No está "guardado": el botón lo dice y DESCARTAR sigue a la vista.
      expect(find.text('MEDIDAS GUARDADAS'), findsNothing);
      expect(find.byKey(const Key('descartar_medidas')), findsOneWidget);
      await tester.tap(find.byKey(const Key('pestana_acomodar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_medidas')), findsOneWidget);
      expect(texto(tester, 'pista'), contains('mal escrita'));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('medida_frente')))
            .controller!
            .text,
        '32',
      );
      // Descartando ya se puede cambiar de pestaña.
      await tester.tap(find.byKey(const Key('descartar_medidas')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_acomodar')));
      await tester.pump();
      expect(find.byKey(const Key('panel_medidas')), findsNothing);
    });

    testWidgets('Medidas: al corregir un lado del playón, el plano ya dibuja '
        'el hormigón con esa medida', (tester) async {
      final armado = _armado();
      await _mostrar(tester,
          plano: _plano(armado: armado),
          acciones: _acciones([], medidas: [], colores: [], salon: []));
      await tester.tap(find.byKey(const Key('personalizar')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pestana_medidas')));
      await tester.pump();
      double frente() {
        final borde = _vista(tester).armado.hoja('A')!.contorno!.puntos;
        return borde[1].x - borde[0].x;
      }

      final antes = frente();
      await tester.enterText(find.byKey(const Key('medida_frente')), '24');
      await tester.pump();
      expect(frente(), lessThan(antes));
      // Las mesas siguen siendo las mismas, con sus números.
      expect(_vista(tester).armado.numeros, armado.numeros);
      // Descartando, el hormigón vuelve a ser el guardado.
      await tester.tap(find.byKey(const Key('descartar_medidas')));
      await tester.pump();
      expect(frente(), closeTo(antes, 1e-6));
    });

    testWidgets('un sector se elige, se le escribe la medida y se saca',
        (tester) async {
      await _mostrar(tester, acciones: _acciones([], salon: []));
      await abrir(tester);
      final vista = _vista(tester);
      final i = vista.armado.sectores
          .indexWhere((s) => s.tipo == TipoSector.escenario);
      final c = vista.armado.sectores[i].caja;
      await tester.tapAt(_puntoEnPantalla(tester, Offset(c.centroX, c.centroY)));
      await tester.pump();
      expect(elegido(tester), 'Sector: Escenario');
      // Las cuatro flechitas de la 6.0.0 ya no están: quedan Ancho y Fondo.
      expect(find.byKey(const Key('sector_mas_ancho')), findsNothing);
      expect(_casillero(tester, 'sector_ancho'), '30');
      await tester.enterText(find.byKey(const Key('sector_ancho')), '30,5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(_metrosSector(tester, i).$1, closeTo(30.5, 1e-6));
      await tester.ensureVisible(find.byKey(const Key('acomodar_sacar_sector')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('acomodar_sacar_sector')));
      await tester.pump();
      expect(_vista(tester).armado.sectores.length,
          vista.armado.sectores.length - 1);
      expect(elegido(tester), startsWith('Tocá una mesa'));
    });

    testWidgets('lo que no es una medida vuelve a lo que estaba', (tester) async {
      await _mostrar(tester, acciones: _acciones([], salon: []));
      await abrir(tester);
      final i = _escenario(tester);
      await _tocarSector(tester, i);
      final antes = _metrosSector(tester, i);
      for (final mal in ['abc', '0,2', '']) {
        await tester.enterText(find.byKey(const Key('sector_fondo')), mal);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(_metrosSector(tester, i), antes, reason: mal);
      }
      expect(prendido(tester, 'guardar_acomodo'), isFalse);
    });

    // 6.1.0, "el salón primero": las manijas sobre el dibujo.
    group('las manijas', () {
      testWidgets('un sector elegido muestra sus ocho, y una lo estira de a '
          'medio metro', (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        final i = _escenario(tester);
        await _tocarSector(tester, i);
        expect(_pintor(tester).manijas, hasLength(8));
        expect(_pintor(tester).medidaSector, startsWith('30 × '));
        final (ancho, fondo) = _metrosSector(tester, i);
        final c = _vista(tester).armado.sectores[i].caja;
        await _arrastrar(
            tester, Offset(c.derecha, c.centroY), const Offset(1.1, 0.3));
        // 1,1 m cae en 1 m, y la manija del costado no cambia el fondo.
        expect(_metrosSector(tester, i), (ancho + 1, fondo));
        expect(_casillero(tester, 'sector_ancho'), '31');
        // Un arrastre es un paso de Deshacer.
        await tester.tap(find.byKey(const Key('acomodar_deshacer')));
        await tester.pump();
        expect(_metrosSector(tester, i), (ancho, fondo));
      });

      testWidgets('apretar una manija sin arrastrar no cambia nada',
          (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        final i = _escenario(tester);
        await _tocarSector(tester, i);
        final c = _vista(tester).armado.sectores[i].caja;
        await tester
            .tapAt(_puntoEnPantalla(tester, Offset(c.derecha, c.centroY)));
        await tester.pump();
        expect(prendido(tester, 'acomodar_deshacer'), isFalse);
        expect(prendido(tester, 'guardar_acomodo'), isFalse);
      });

      testWidgets('tocar el piso elige el playón; su manija del fondo lo '
          'estira y la del medio lo mueve entero', (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        await tester.tapAt(_puntoEnPantalla(tester, _pisoVacio(tester)));
        await tester.pump();
        expect(elegido(tester), 'Playón · 30 × 46 × 39 m');
        expect(_pintor(tester).manijas, hasLength(8));
        expect(_pintor(tester).centroPlayon, isNotNull);
        // Apretar el piso no agarra nada: no hay nada para deshacer.
        expect(prendido(tester, 'acomodar_deshacer'), isFalse);

        final p = _vista(tester).armado.hoja('A')!.contorno!.puntos;
        final fondo = Offset((p[2].x + p[3].x) / 2, p[2].y);
        await _arrastrar(tester, fondo, const Offset(0, 2));
        expect(_playon(tester), (30.0, 46.0, 41.0));
        expect(elegido(tester), 'Playón · 30 × 46 × 41 m');

        final antes = _vista(tester).armado.hoja('A')!.contorno!.puntos;
        await _arrastrar(
            tester, _pintor(tester).centroPlayon!, const Offset(2, 0));
        final despues = _vista(tester).armado.hoja('A')!.contorno!.puntos;
        final a = _vista(tester).armado;
        for (var k = 0; k < 4; k++) {
          expect(a.aMetros(despues[k].x - antes[k].x), closeTo(2, 0.01));
          expect(despues[k].y, closeTo(antes[k].y, 1e-6));
        }
        expect(_playon(tester), (30.0, 46.0, 41.0));
      });

      testWidgets('con el plano acercado, arrastrar el piso mueve la vista y '
          'no el playón', (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        await tester.tap(find.byKey(const Key('acercar')));
        await tester.pumpAndSettle();
        final zoom = tester
            .widget<InteractiveViewer>(find.byType(InteractiveViewer))
            .transformationController!;
        final vistaAntes = zoom.value.getTranslation().x;
        final borde = _vista(tester).armado.hoja('A')!.contorno!.puntos;
        final caja = tester.getRect(find.byType(VistaPlano));
        // El medio de la pantalla: el piso, lejos de las mesas.
        final gesto = await tester.startGesture(caja.center);
        await tester.pump();
        for (var k = 0; k < 4; k++) {
          await gesto.moveBy(const Offset(-30, 0));
          await tester.pump();
        }
        await gesto.up();
        await tester.pump();
        expect(_vista(tester).armado.hoja('A')!.contorno!.puntos, borde);
        expect(zoom.value.getTranslation().x, isNot(vistaAntes));
        expect(prendido(tester, 'acomodar_deshacer'), isFalse);
      });

      testWidgets('"El espacio" lista el playón y los sectores, y elige desde '
          'ahí', (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        expect(find.byKey(const Key('espacio_playon')), findsOneWidget);
        final i = _escenario(tester);
        await tester.ensureVisible(find.byKey(Key('espacio_sector_$i')));
        await tester.tap(find.byKey(Key('espacio_sector_$i')));
        await tester.pump();
        expect(elegido(tester), 'Sector: Escenario');
        await tester.tap(find.byKey(const Key('espacio_playon')));
        await tester.pump();
        expect(elegido(tester), startsWith('Playón · '));
      });

      testWidgets('un armado del Canva no tiene playón para tocar',
          (tester) async {
        final canva = ArmadosPredefinidos.normal2a2b();
        await _mostrar(tester,
            plano: _plano(armado: canva), acciones: _acciones([], salon: []));
        await abrir(tester);
        expect(find.byKey(const Key('espacio_playon')), findsNothing);
      });
    });

    testWidgets('el salón vacío: se arma el espacio y GUARDAR anda, sin mesas',
        (tester) async {
      final salon = <(ArmadoSalon, ArmadoSalon)>[];
      final vacio = ArmarAMedida.vacio(PlayonReal.costaSurubi);
      await _mostrar(tester,
          plano: _plano(armado: vacio), acciones: _acciones([], salon: salon));
      await abrir(tester);
      final i = _escenario(tester);
      await _tocarSector(tester, i);
      await tester.enterText(find.byKey(const Key('sector_ancho')), '20');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.textContaining('quedó sin mesas'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('guardar_acomodo')));
      expect(prendido(tester, 'guardar_acomodo'), isTrue);
      await tester.tap(find.byKey(const Key('guardar_acomodo')));
      await tester.pump();
      expect(salon, hasLength(1));
      expect(salon.single.$2.mesas, isEmpty);
    });

    // 6.1.0, etapa 4: ACOMODAR LAS MESAS y VACIAR EL SALÓN.
    group('acomodar y vaciar', () {
      final sinMesa = [
        for (var i = 0; i < 10; i++)
          _alumno('a$i', 'APELLIDO$i, NOMBRE', division: i < 5 ? '5° A' : '5° B'),
      ];

      String rotulo(WidgetTester tester, String clave) => tester
          .widgetList<Text>(find.descendant(
            of: find.byKey(Key(clave)),
            matching: find.byType(Text),
          ))
          .first
          .data!;

      testWidgets('en el salón vacío pone las mesas de la fiesta, y GUARDAR '
          'avisa que se rehízo', (tester) async {
        final salon = <(ArmadoSalon, ArmadoSalon)>[];
        final rehechos = <bool>[];
        final vacio = ArmarAMedida.vacio(PlayonReal.costaSurubi);
        await _mostrar(tester,
            alumnos: sinMesa,
            plano: _plano(armado: vacio, alumnos: sinMesa),
            acciones: _acciones([], salon: salon, rehechos: rehechos));
        await abrir(tester);
        expect(rotulo(tester, 'acomodar_mesas'), 'ACOMODAR LAS MESAS (10)');
        // Vacío no hay nada que vaciar: apagado, con el motivo.
        expect(prendido(tester, 'vaciar_salon'), isFalse);
        expect(texto(tester, 'motivo_sin_vaciar'), 'El salón ya está vacío.');

        await tester.tap(find.byKey(const Key('acomodar_mesas')));
        await tester.pump();
        expect(_vista(tester).armado.mesas, hasLength(10));
        expect(texto(tester, 'mensaje_acomodar'),
            'Se acomodaron las 10 mesas. Todavía no se guardó.');
        expect(rotulo(tester, 'acomodar_mesas'), 'ACOMODAR OTRA VEZ (10)');
        expect(find.text('Entran las 10'), findsOneWidget);
        expect(prendido(tester, 'vaciar_salon'), isTrue);

        await tester.ensureVisible(find.byKey(const Key('guardar_acomodo')));
        await tester.tap(find.byKey(const Key('guardar_acomodo')));
        await tester.pump();
        expect(salon.single.$2.mesas, hasLength(10));
        expect(rehechos, [true]);
      });

      testWidgets('VACIAR saca las mesas, y antes de guardar dice qué fijadas '
          'y libres se van', (tester) async {
        final salon = <(ArmadoSalon, ArmadoSalon)>[];
        final rehechos = <bool>[];
        const config = ConfigPlano(
          fijadas: {5: MesaFijada(alumnoId: 'a3')},
          libres: {12: MesaLibre()},
        );
        await _mostrar(tester,
            alumnos: sinMesa,
            plano: _plano(alumnos: sinMesa, config: config),
            acciones: _acciones([], salon: salon, rehechos: rehechos));
        await abrir(tester);
        final sectores = _vista(tester).armado.sectores;
        await tester.tap(find.byKey(const Key('vaciar_salon')));
        await tester.pump();
        expect(_vista(tester).armado.mesas, isEmpty);
        expect(_vista(tester).armado.sectores, sectores);
        expect(find.text('Sin mesas todavía'), findsOneWidget);
        expect(
          find.textContaining('Al guardar se quitan la mesa fijada para '
              'APELLIDO3 y la mesa libre (12)'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(const Key('guardar_acomodo')));
        await tester.tap(find.byKey(const Key('guardar_acomodo')));
        await tester.pump();
        expect(salon.single.$2.mesas, isEmpty);
        expect(rehechos, [true]);
      });

      testWidgets('Deshacer trae de vuelta lo acomodado y deja de avisar',
          (tester) async {
        const config = ConfigPlano(libres: {12: MesaLibre()});
        await _mostrar(tester,
            alumnos: sinMesa,
            plano: _plano(alumnos: sinMesa, config: config),
            acciones: _acciones([], salon: []));
        await abrir(tester);
        final mesas = _vista(tester).armado.mesas.length;
        await tester.tap(find.byKey(const Key('vaciar_salon')));
        await tester.pump();
        expect(find.textContaining('Al guardar se quitan'), findsOneWidget);
        await tester.tap(find.byKey(const Key('acomodar_deshacer')));
        await tester.pump();
        expect(_vista(tester).armado.mesas, hasLength(mesas));
        expect(find.textContaining('Al guardar se quitan'), findsNothing);
      });

      testWidgets('con familias sentadas, los dos apagados con el motivo',
          (tester) async {
        await _mostrar(tester, acciones: _acciones([], salon: []));
        await abrir(tester);
        expect(prendido(tester, 'acomodar_mesas'), isFalse);
        expect(prendido(tester, 'vaciar_salon'), isFalse);
        expect(texto(tester, 'motivo_sin_acomodar'),
            'Ya hay familias con mesa: deshacé el sorteo primero.');
        // El mismo motivo no se repite.
        expect(find.byKey(const Key('motivo_sin_vaciar')), findsNothing);
      });

      testWidgets('en un armado del Canva, apagados con el motivo',
          (tester) async {
        await _mostrar(tester,
            alumnos: sinMesa,
            plano: _plano(armado: ArmadosPredefinidos.normal2a2b(), alumnos: sinMesa),
            acciones: _acciones([], salon: []));
        await abrir(tester);
        expect(prendido(tester, 'acomodar_mesas'), isFalse);
        expect(texto(tester, 'motivo_sin_acomodar'), contains('del Canva'));
      });
    });

    testWidgets('Medidas avisa si el playón se dibujó a mano', (tester) async {
      Future<void> medidas(ArmadoSalon armado) async {
        // Una pantalla nueva: la anterior quedaba con Personalizar abierto.
        await tester.pumpWidget(const SizedBox());
        await _mostrar(tester,
            plano: _plano(armado: armado),
            acciones: _acciones([], medidas: [], salon: []));
        await tester.tap(find.byKey(const Key('personalizar')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('pestana_medidas')));
        await tester.pump();
      }

      final vacio = ArmarAMedida.vacio(PlayonReal.costaSurubi);
      await medidas(vacio);
      expect(find.byKey(const Key('borde_a_mano')), findsNothing);
      await medidas(EditarArmado.estirarPlayon(vacio, 'A', Manija.ne, 0, 2));
      expect(find.byKey(const Key('borde_a_mano')), findsOneWidget);
    });
  });

  for (final e in EstiloPlano.values) {
    testWidgets('${e.name}: se dibuja sin desbordar en una pantalla chica',
        (tester) async {
      tester.view.physicalSize = const Size(1100, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
          home: Scaffold(
            body: PlanoEventoCuerpo(
              plano: _plano(armado: _armado(partirEnFila: 2)),
              estilo: e,
              alumnos: _alumnos,
              mostrarLugares: true,
              onEstiloYArmado: () {},
              acciones: _acciones([]),
              onImprimir: () {},
              onHistorial: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
