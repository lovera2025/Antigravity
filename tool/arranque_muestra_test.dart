// Muestras (6-dic-2026): **cada fiesta arranca con lo que quedó de la anterior**. Sin base
// ni nube:
//
//   flutter test tool/arranque_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Con la noche inventada de TÉCNICA PINAROLI (4-dic, `test/helpers/noche_de_barra.dart`) y
// el jefe entrando en BARRA el 12-dic a la mañana, a ROTONDA (vacía):
//   • Arranque_1_pinaroli_con_cajas_abiertas.png: no arranca (y dice por qué);
//   • Arranque_2_rotonda_arranco_pc.png: arrancó sola, con el aviso y PRECIOS ya cargado;
//   • Arranque_3_rotonda_arranco_celular.png: lo mismo en un celular.

// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_providers.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_screen.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/providers/barra_providers.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';

import '../test/helpers/barra_en_memoria.dart';
import '../test/helpers/noche_de_barra.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('arranque_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 1);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final archivo = File('$carpeta${Platform.pathSeparator}$nombre')..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${archivo.path}');
    });
  }

  /// La noche de PINAROLI con dos botellas de los tragos cargadas como stock (sin tildar) y
  /// la receta del Fernet con coca; [cerrarLasCajas]: la noche terminó y todo subió.
  Future<GlobalKey> montar(WidgetTester tester, Size tamano,
      {required bool cerrarLasCajas, bool dosElDoce = false, bool rotondaAMano = false}) async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    final n = await nocheDeBarra(fotos: false);
    final b = n.prueba.barra;
    final pinaroli = n.pinaroliId;
    // Dos fiestas el 12 (como GREGORIA MORALES y BUENA VISTA): ROTONDA y BUENA VISTA.
    if (dosElDoce) n.prueba.eventos.add(fiestaDePrueba(BarraEnPrueba.id(12), 'BUENA VISTA', DateTime(2026, 12, 12, 23)));
    final ahora = DateTime(2026, 12, 4, 20);
    final fernetConCoca = b.productosGuardados.where((p) => p.nombre.toLowerCase().contains('fernet')).first;
    final botella = b.producto('Fernet Branca 750', categoria: 'Para los tragos');
    b.preciosGuardados.add(PrecioBarra.para(
        eventoId: pinaroli, productoId: botella.id, precio: 0, activo: false, stockInicial: 24, ahora: ahora));
    await b.guardarCosto(
        CostoBarra.para(eventoId: pinaroli, productoId: botella.id, precioLista: 17916, contenidoCc: 750, ahora: ahora),
        quien: 'Jefe');
    await b.guardarReceta(
        RecetaBarra.para(
          eventoId: pinaroli,
          productoId: fernetConCoca.id,
          ingredienteId: botella.id,
          cantidad: 150,
          unidad: UnidadDeReceta.cc,
          ahora: ahora,
        ),
        quien: 'Jefe');
    if (cerrarLasCajas) {
      for (var i = 0; i < b.cajasGuardadas.length; i++) {
        final c = b.cajasGuardadas[i];
        if (c.abierta) {
          b.cajasGuardadas[i] = c.cerrada(efectivoContado: 0, diferencia: 0, ahora: DateTime(2026, 12, 5, 5));
        }
      }
    }
    // Rotonda cargada a mano (como el 6-dic, antes de la 6.9.15): dos productos, sin precio
    // de lista ni recetas.
    if (rotondaAMano) {
      final rotonda = n.prueba.eventos.firstWhere((e) => e.id == BarraEnPrueba.id(2));
      b.precio(rotonda.id, fernetConCoca, 6000, orden: 0);
      b.precio(rotonda.id, botella, 0, orden: 1, stock: 20);
    }
    final clave = GlobalKey();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: ProviderScope(
        overrides: [
          ...n.operadores.reemplazos,
          ...n.prueba.reemplazos,
          barraDelJefeProvider.overrideWithValue(b),
          esRolJefeProvider.overrideWithValue(true),
          // El 12-dic a la mañana: BARRA abre en ROTONDA (vacía).
          relojDelJefeProvider.overrideWithValue(() => DateTime(2026, 12, 12, 10)),
          relojDeLaBarraProvider.overrideWithValue(() => DateTime(2026, 12, 12, 10)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
          home: const BarraJefeScreen(pestanaInicial: PestanaBarraJefe.precios),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    return clave;
  }

  testWidgets('con cajas abiertas en la anterior, no arranca y dice por qué', (tester) async {
    final clave = await montar(tester, const Size(1280, 900), cerrarLasCajas: false);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('jefe_arranque_aviso')), findsOneWidget);
    await guardar(tester, clave, 'Arranque_1_pinaroli_con_cajas_abiertas.png');
  });

  testWidgets('arrancó sola, en la PC', (tester) async {
    final clave = await montar(tester, const Size(1280, 900), cerrarLasCajas: true);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Esta fiesta arrancó con lo que quedó de TÉCNICA PINAROLI'), findsOneWidget);
    await guardar(tester, clave, 'Arranque_2_rotonda_arranco_pc.png');
  });

  testWidgets('dos fiestas el mismo día: la primera avisa de la otra, y la otra arranca con el resto', (tester) async {
    final clave = await montar(tester, const Size(1280, 900), cerrarLasCajas: true, dosElDoce: true);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Ese día también está BUENA VISTA'), findsOneWidget);
    await guardar(tester, clave, 'Arranque_4_dos_el_mismo_dia_la_primera.png');
    await tester.tap(find.byKey(const Key('jefe_cambiar_fiesta')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('jefe_fiesta_${BarraEnPrueba.id(12)}')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.textContaining('menos lo que se llevó ROTONDA'), findsOneWidget);
    await guardar(tester, clave, 'Arranque_5_dos_el_mismo_dia_la_otra.png');
  });

  // 6-dic-2026: una fiesta cargada a mano se completa con el precio de lista y las recetas
  // que le faltan, sin tocar lo que ya tiene.
  for (final (nombre, tamano) in [('pc', const Size(1280, 900)), ('celular', const Size(400, 860))]) {
    testWidgets('cargada a mano: se completa lo que falta, en $nombre', (tester) async {
      final clave = await montar(tester, tamano, cerrarLasCajas: true, rotondaAMano: true);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('A esta fiesta le faltaba'), findsOneWidget);
      await guardar(tester, clave, 'Arranque_6_rotonda_a_mano_se_completa_$nombre.png');
    });
  }

  testWidgets('arrancó sola, en un celular', (tester) async {
    final clave = await montar(tester, const Size(400, 860), cerrarLasCajas: true);
    expect(tester.takeException(), isNull);
    await guardar(tester, clave, 'Arranque_3_rotonda_arranco_celular.png');
  });
}
