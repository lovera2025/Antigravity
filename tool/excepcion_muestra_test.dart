// Las capturas de ENTREGAR POR EXCEPCIÓN (2-dic-2026), con VENDER de verdad, el tema
// de la app y datos inventados (PÉREZ debe su mesa adicional, $ 70.000):
//
//   flutter test tool/excepcion_muestra_test.dart --dart-define=salida=<carpeta>
//
// La grilla del evento masivo no se puede montar entera (son casi 10.000
// renglones): su captura es la marca de verdad (`MarcaDeExcepcion`, compacta) en
// una celda como la de la grilla.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/features/entradas/widgets/vender_entradas_screen.dart';
import 'package:arguello_events/features/eventos/services/entrega_por_excepcion.dart';
import 'package:arguello_events/features/eventos/services/retiro_entradas.dart';
import 'package:arguello_events/features/eventos/widgets/marca_de_excepcion.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/models/entrega_entradas.dart';
import 'package:arguello_events/models/excepcion_de_entrega.dart';

import '../test/helpers/entradas_en_memoria.dart';
import '../test/helpers/entrega_en_memoria.dart';
import '../test/helpers/tema_de_la_app.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _perez = EntregaEnMemoria.idPerez;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('excepcion_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  Future<void> letras() async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
  }

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 1);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final archivo = File('$carpeta${Platform.pathSeparator}$nombre')
        ..writeAsBytesSync(datos!.buffer.asUint8List());
      // ignore: avoid_print
      print('── PNG en: ${archivo.path}');
    });
  }

  Future<(GlobalKey, EntregaEnMemoria)> montar(WidgetTester tester, Size tamano) async {
    await letras();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final e = EntregaEnMemoria();
    final entradas = EntradasEnMemoria()..conPrecio(idFiestaEntrega);
    final c = ProviderContainer(overrides: [
      ...e.reemplazos(),
      ...entradas.reemplazos,
      hoyEnArgentinaProvider.overrideWithValue(() => DateTime.utc(2026, 12, 2, 10, 30)),
      abrirComprobanteDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
    ]);
    addTearDown(c.dispose);
    final carla = e.operador(vende: true);
    await c.read(appRoleProvider.notifier).entrarComoEntradas(
          carla,
          const PermisosEfectivos(entradas: true, vendeEntradas: true),
        );
    await entradas.abrirCaja(
      eventoId: idFiestaEntrega,
      operadorId: carla.id,
      operadorNombre: 'Carla',
      cambioInicial: 5000,
    );
    final clave = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaClaroDeLaApp(),
          home: VenderEntradasScreen(evento: fiestaDeLaEntrega),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final entendido = find.byKey(const Key('agregaron_entendido'));
    if (entendido.evaluate().isNotEmpty) {
      await tester.tap(entendido);
      await tester.pumpAndSettle();
    }
    return (clave, e);
  }

  Future<void> tocar(WidgetTester tester, String clave) async {
    final f = find.byKey(Key(clave));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> entregarParte(WidgetTester tester, ParteEntrega parte) async {
    await tocar(tester, 'vender_entregar_${parte.clave}');
    final formulario = find.byKey(Key('vender_formulario_${parte.clave}'));
    Finder adentro(Finder f) => find.descendant(of: formulario, matching: f);
    await tester.ensureVisible(adentro(find.text('Padre')));
    await tester.tap(adentro(find.text('Padre')));
    await tester.enterText(
      adentro(find.widgetWithText(TextField, 'Nombre y apellido de quien retira')),
      'Hugo Pérez',
    );
    final planilla = adentro(find.text('Escribió su nombre y apellido en la planilla de papel'));
    await tester.ensureVisible(planilla);
    await tester.tap(planilla);
    await tester.pump();
    await tocar(tester, 'entrega_confirmar_${parte.clave}');
  }

  for (final (sufijo, tamano) in [('', const Size(1000, 1250)), ('_celular', const Size(390, 1500))]) {
    testWidgets('el recorrido entero$sufijo', (tester) async {
      final (clave, e) = await montar(tester, tamano);
      await tocar(tester, 'vender_filtro_debe');
      await tocar(tester, 'vender_familia_$_perez');
      await tester.ensureVisible(find.byKey(const Key('vender_familia_elegida')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Excepcion_1_el_boton$sufijo.png');

      await tocar(tester, 'vender_por_excepcion');
      await guardar(tester, clave, 'Excepcion_2_la_ventana_del_pin$sufijo.png');

      await tester.enterText(find.byKey(const Key('excepcion_pin')), '1111');
      await tester.enterText(find.byKey(const Key('excepcion_observacion')), 'paga el lunes');
      await tester.tap(find.byKey(const Key('excepcion_autorizar')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Excepcion_3_pin_incorrecto$sufijo.png');

      await tester.enterText(find.byKey(const Key('excepcion_pin')), '2026');
      await tester.tap(find.byKey(const Key('excepcion_autorizar')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('vender_familia_elegida')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Excepcion_4_autorizado$sufijo.png');

      await entregarParte(tester, ParteEntrega.pulseras);
      await tester.ensureVisible(find.byKey(const Key('vender_familia_elegida')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Excepcion_5_entregada_la_marca$sufijo.png');

      await tocar(tester, 'vender_familia_excepcion');
      await guardar(tester, clave, 'Excepcion_6_el_detalle$sufijo.png');
      await tester.tap(find.text('CERRAR'));
      await tester.pumpAndSettle();

      // Termina de pagar en la otra PC: la marca pasa sola a verde.
      await entregarParte(tester, ParteEntrega.generales);
      e.cobrar(_perez, 70000);
      await tester.pumpAndSettle();
      await tocar(tester, 'vender_cambiar_familia');
      await tocar(tester, 'vender_filtro_ya');
      await guardar(tester, clave, 'Excepcion_7_la_lista_saldada$sufijo.png');
      await tocar(tester, 'vender_excepcion_$_perez');
      await guardar(tester, clave, 'Excepcion_8_el_detalle_saldada$sufijo.png');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('la marca en la grilla del evento (la celda del alumno)', (tester) async {
    await letras();
    tester.view.physicalSize = const Size(520, 260);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = DateTime.utc(2026, 12, 3, 0, 40);
    ExcepcionDeLaFamilia marca(double debe) => EntregarPorExcepcion.estadoDe(
          [
            ExcepcionDeEntrega.autorizada(
              contratoAlumnoId: 'x',
              eventoId: idFiestaEntrega,
              entregaId: 'r',
              parte: ParteEntrega.pulseras,
              deuda: 70000,
              autorizo: ExcepcionDeEntrega.kConElPin,
              hechoPor: 'Carla',
              deviceId: 't',
              ahora: t,
            ),
          ],
          deuda: DeudaAlumno(saldoFicha: debe, saldoPagos: debe, mora: 0),
        );
    Widget celda(String nombre, String division, ExcepcionDeLaFamilia? e) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Container(
                margin: const EdgeInsets.only(top: 3),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                ),
                child: Text(division,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blue)),
              ),
              if (e != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: MarcaDeExcepcion(excepcion: e, alumno: nombre, compacta: true),
                ),
            ],
          ),
        );
    final clave = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: temaClaroDeLaApp(),
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              celda('BENÍTEZ, TOMÁS', '5° B', marca(33333)),
              const Divider(height: 1),
              celda('CEIBO, ANA', '5° A', marca(0)),
              const Divider(height: 1),
              celda('GÓMEZ, LUIS', '5° B', null),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await guardar(tester, clave, 'Excepcion_9_la_grilla.png');
  });
}
