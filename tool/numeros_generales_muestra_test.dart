// Las muestras de NÚMEROS DE LAS GENERALES (6.9.9), con una fiesta como la
// Técnica del 30-nov pero con nombres inventados: 26 entregas de generales, 11
// anotadas corridas 100 ("6" por "106"), las demás sin número, y una cargada
// tarde (la de las 5 que faltaban para llegar al 249 del papel).
//
//   flutter test tool/numeros_generales_muestra_test.dart --dart-define=salida=C:\carpeta
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/eventos/repositories/entregar_parte_de_la_app.dart';
import 'package:arguello_events/features/eventos/services/entregar_parte.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/eventos/widgets/numeros_de_las_generales_screen.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';

import '../test/helpers/entrega_en_memoria.dart';
import '../test/helpers/entrega_por_partes_en_memoria.dart';
import '../test/helpers/tema_de_la_app.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

const _familias = [
  ('09:41', 'CEIBO, ANA', 5, ''),
  ('09:47', 'ULMO, CELIA', 6, '6-11'),
  ('09:53', 'TALA, ROSA', 6, '12-17'),
  ('09:56', 'LAPACHO, JUAN', 6, '18-23'),
  ('09:58', 'LAPACHO, PABLO', 6, '24-29'),
  ('10:01', 'ESPINILLO, BRUNO', 6, '30-35'),
  ('10:03', 'TIMBO, CARLOS', 6, '41-46'),
  ('10:26', 'ZORZAL, RUBEN', 6, ''),
  ('10:27', 'CALANDRIA, AGUSTIN', 6, '48-53'),
  ('10:29', 'HORNERO, ARIEL', 5, '54-58'),
  ('10:31', 'CARDENAL, JOSE', 6, '59-64'),
  ('10:33', 'ALGARROBO, MAXI', 6, '65-70'),
  ('10:40', 'QUEBRACHO, NAHUEL', 6, '71-76'),
  ('10:48', 'GUAYACAN, FACUNDO', 5, ''),
  ('10:52', 'SAUCE, BAUTISTA', 6, ''),
  ('10:56', 'CHAJA, MAURO', 5, ''),
  ('10:58', 'TERO, LEANDRO', 6, ''),
  ('11:02', 'BENTEVEO, FABIAN', 5, ''),
  ('11:06', 'JILGUERO, JONATHAN', 5, ''),
  ('11:19', 'PALO SANTO, DARIO', 6, ''),
  ('11:29', 'AROMITO, NAZARENO', 6, ''),
  ('11:34', 'MISTOL, BAUTISTA', 6, ''),
  ('11:49', 'CHAÑAR, ANGELO', 6, ''),
  ('11:55', 'TUSCA, JUAN', 5, ''),
  ('11:58', 'CINA CINA, CARLOS', 6, ''),
  // Se le dieron a las 11:36, pero se cargaron después.
  ('15:20', 'TIPA, MATEO', 5, ''),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('numeros_generales_muestra').path;
  Directory(carpeta).createSync(recursive: true);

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

  EquipoDeEntrega laTecnica({required bool conLaTarde}) {
    final alumnos = <ContratoAlumno>[];
    final equipo = EquipoDeEntrega(
      nombre: 'pc-jefe',
      nube: NubeDeEntregas(),
      reloj: RelojDeLaEntrega(DateTime.utc(2026, 11, 30, 19)),
      alumnos: alumnos,
    );
    final familias = conLaTarde ? _familias : _familias.sublist(0, _familias.length - 1);
    for (var i = 0; i < familias.length; i++) {
      final (hora, nombre, cantidad, anotado) = familias[i];
      final id = 'c0000000-0000-4000-8000-${(1000 + i).toString().padLeft(12, '0')}';
      alumnos.add(ContratoAlumno(
        id: id,
        eventoId: idFiestaEntrega,
        nombreAlumno: nombre,
        cantidadAcompanantes: 8 - cantidad - 1,
        nombresAcompanantes: const [],
        montoTotalPactado: 300000,
        saldoDeudor: 0,
        totalCuotas: 9,
        cuotasPagadas: 9,
        numeroMesa: MesasExtraUtils.formatearAsignacionMesas([i + 1]),
        createdAt: DateTime(2026, 2, 1),
      ));
      final partes = hora.split(':');
      final r = EntregaEntradas.entrega(
        contratoAlumnoId: id,
        eventoId: idFiestaEntrega,
        parte: ParteEntrega.generales,
        cantidad: cantidad,
        tramos: TramoTalonario.deTexto(anotado),
        parentesco: ParentescoRetiro.madre,
        nombre: 'MADRE, UNA',
        escribioEnPlanilla: true,
        hechoPor: 'Carla',
        deviceId: 'pc-carla',
        // Hora de Argentina (UTC−3).
        ahora: DateTime.utc(2026, 11, 30, int.parse(partes[0]) + 3, int.parse(partes[1])),
      );
      equipo.renglones[r.id] = r;
    }
    return equipo;
  }

  Future<GlobalKey> montar(WidgetTester tester, Size tamano, {required bool conLaTarde}) async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: [
      entregarParteProvider.overrideWithValue(EntregarParte(laTecnica(conLaTarde: conLaTarde))),
      esRolJefeProvider.overrideWithValue(true),
    ]);
    addTearDown(c.dispose);
    final clave = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaClaroDeLaApp(),
          home: NumerosDeLasGeneralesScreen(evento: fiestaDeLaEntrega),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return clave;
  }

  for (final (nombre, tamano) in [
    ('pc', const Size(820, 2150)),
    ('celular', const Size(400, 2400)),
  ]) {
    testWidgets('$nombre: sin las 5 cargadas faltan 5; cargadas, coincide y se ponen en su lugar',
        (tester) async {
      var clave = await montar(tester, tamano, conLaTarde: false);
      await guardar(tester, clave, 'Numeros_1_al_abrir_$nombre.png');
      await tester.enterText(find.byKey(const Key('numeros_inicio')), '101');
      await tester.enterText(find.byKey(const Key('numeros_papel')), '249');
      await tester.pumpAndSettle();
      expect(find.textContaining('faltan 5'), findsOneWidget);
      await guardar(tester, clave, 'Numeros_2_faltan_5_$nombre.png');

      // Con las 5 de la familia cargadas (al final, por la hora en que se
      // cargaron): ya coincide con el papel, pero ella queda del 244 al 248.
      clave = await montar(tester, tamano, conLaTarde: true);
      await tester.enterText(find.byKey(const Key('numeros_inicio')), '101');
      await tester.enterText(find.byKey(const Key('numeros_papel')), '249');
      await tester.pumpAndSettle();
      expect(find.textContaining('Coincide con el papel'), findsOneWidget);
      // Coincide: la lista no está a la vista.
      expect(find.byKey(const Key('numeros_ahora_25')), findsNothing);
      await guardar(tester, clave, 'Numeros_3_cargada_al_final_$nombre.png');

      // Va después de la de las 11:34: ella del 227 al 231 y la última del 243
      // al 248. Coincide con el papel: la lista está cerrada y se abre.
      await tester.tap(find.byKey(const Key('numeros_ver_lista')));
      await tester.pumpAndSettle();
      for (final i in [25, 24, 23]) {
        await tester.ensureVisible(find.byKey(Key('numeros_subir_$i')));
        await tester.tap(find.byKey(Key('numeros_subir_$i')));
        await tester.pumpAndSettle();
      }
      expect(tester.widget<Text>(find.byKey(const Key('numeros_ahora_22'))).data, '227 al 231');
      expect(tester.widget<Text>(find.byKey(const Key('numeros_ahora_25'))).data, '243 al 248');
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Numeros_4_en_su_lugar_$nombre.png');
    });
  }
}
