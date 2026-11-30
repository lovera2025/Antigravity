// La tele acostada muestra el plano completo, tal como lo armó el jefe (29-nov-2026):
// capturas del tótem **con los salones de los eventos masivos de verdad**, acostada y
// parada, en la espera y con una llegada (el camino entero), para comparar antes y
// después del cambio.
//
//   python -I tool/copiar_base_solo_lectura.py build/copia_salones_tele.db
//   python -I tool/salones_de_verdad.py build/copia_salones_tele.db
//   flutter test tool/plano_completo_acostada_muestra_test.dart --dart-define=salida=build/capturas_acostada_antes
//
// A un salón sin Ingreso (la Técnica) le suma uno **solo en la prueba**, en el medio
// del lado de abajo del borde, para ver las flechas: el plano de verdad no se toca.
// Deja un PNG por salón, orientación y momento. Sin `build/salones_prueba/salones.json`,
// no corre. Los salones llevan solo el armado y los números de mesa: ningún nombre.

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/totem/estilos/escena_totem.dart';
import 'package:arguello_events/features/totem/estilos/fondo_totem.dart';
import 'package:arguello_events/features/totem/estilos/fuentes_totem.dart';
import 'package:arguello_events/features/totem/estilos/totem_estilo.dart';
import 'package:arguello_events/features/totem/services/camino_a_la_mesa.dart';
import 'package:arguello_events/features/totem/services/contenido_bienvenida.dart';
import 'package:arguello_events/models/totem_config.dart';

import 'raiz_del_proyecto.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
String get _carpeta =>
    _salida.isNotEmpty ? _salida : carpetaEnBuild('capturas_plano_completo').path;

/// Acostada: la tele, 960 × 540 puntos a 2 píxeles por punto (1920 × 1080). Con
/// `--dart-define=pc=true`, la ventana de una PC: 1920 × 1080 puntos a 1 píxel por
/// punto (lo que ve el usuario en el tótem de la PC). Con `--dart-define=solo=<texto>`,
/// solo los salones cuyo nombre lo contiene.
const _enLaPc = bool.fromEnvironment('pc');
const _solo = String.fromEnvironment('solo', defaultValue: '');
const _acostada = _enLaPc ? Size(1920, 1080) : Size(960, 540);
const _pixeles = _enLaPc ? 1.0 : 2.0;

class _Salon {
  _Salon(this.nombre, this.armado, this.familias);
  final String nombre;
  final ArmadoSalon armado;
  final List<int> familias;
}

/// Un Ingreso puesto solo en la prueba: 4 × 2 m, en el medio del lado más bajo del
/// borde. Null si el salón ya tiene uno o no tiene borde.
ArmadoSalon? _conIngresoDePrueba(ArmadoSalon a) {
  final hoja = a.hojas.first;
  if (CaminoALaMesa.ingresoEn(a, hoja.id) != null) return null;
  final borde = hoja.contorno;
  if (borde == null) return null;
  final abajo = borde.puntos.map((p) => p.y).reduce((x, y) => x > y ? x : y);
  final xs = [for (final p in borde.puntos) if ((p.y - abajo).abs() < 0.5) p.x];
  final medio = (xs.reduce((x, y) => x < y ? x : y) + xs.reduce((x, y) => x > y ? x : y)) / 2;
  final ancho = a.aUnidades(4), alto = a.aUnidades(2);
  return a.copyWith(sectores: [
    ...a.sectores,
    SectorPlano(
      tipo: TipoSector.ingreso,
      texto: 'Ingreso',
      hoja: hoja.id,
      caja: RectPlano(medio - ancho / 2, abajo, ancho, alto),
    ),
  ]);
}

/// Una Pista puesta solo en la prueba (30-nov-2026: en la Técnica, sin Pista, lo de la
/// espera iba al costado y el salón quedaba chico): 22 m de ancho, en el lugar vacío
/// entre la última fila de mesas y el borde de abajo. Null si ya tiene una, no tiene
/// borde o no queda lugar.
ArmadoSalon? _conPistaDePrueba(ArmadoSalon a) {
  if (a.sectores.any((s) => s.tipo == TipoSector.pista)) return null;
  final hoja = a.hojas.first;
  final borde = hoja.contorno;
  if (borde == null) return null;
  final abajo = borde.puntos.map((p) => p.y).reduce((x, y) => x > y ? x : y);
  final xs = [for (final p in borde.puntos) if ((p.y - abajo).abs() < 0.5) p.x];
  final medio = (xs.reduce((x, y) => x < y ? x : y) + xs.reduce((x, y) => x > y ? x : y)) / 2;
  final ancho = a.aUnidades(22);
  final x0 = medio - ancho / 2, x1 = medio + ancho / 2;
  final r = a.radio * CaminoALaMesa.conSillas;
  final debajo = a.mesasDeHoja(hoja.id).where((m) => m.x + r > x0 && m.x - r < x1).map((m) => m.y + r);
  if (debajo.isEmpty) return null;
  final y0 = debajo.reduce((x, y) => x > y ? x : y) + a.aUnidades(1.5);
  final y1 = abajo - a.aUnidades(1.5);
  if (y1 - y0 < a.aUnidades(5)) return null;
  return a.copyWith(sectores: [
    ...a.sectores,
    SectorPlano(tipo: TipoSector.pista, texto: 'Pista', hoja: hoja.id, caja: RectPlano(x0, y0, ancho, y1 - y0)),
  ]);
}

List<_Salon> _leerSalones() {
  final f = File('${carpetaEnBuild('salones_prueba').path}${Platform.pathSeparator}salones.json');
  if (!f.existsSync()) return const [];
  final lista = (jsonDecode(f.readAsStringSync()) as List).cast<Map<String, dynamic>>();
  final salones = <_Salon>[];
  for (final s in lista) {
    final armado = ArmadoSalon.fromJson(s['armado'] as Map<String, dynamic>);
    final familias = [
      for (final fam in s['familias'] as List)
        for (final n in fam as List) n as int,
    ];
    salones.add(_Salon(s['nombre'] as String, armado, familias));
    final con = _conIngresoDePrueba(armado);
    if (con != null) {
      salones.add(_Salon('${s['nombre']} con un Ingreso de prueba', con, familias));
      final conPista = _conPistaDePrueba(con);
      if (conPista != null) {
        salones.add(_Salon('${s['nombre']} con un Ingreso y una Pista de prueba', conPista, familias));
      }
    }
  }
  return salones;
}

/// La mesa con familia más lejos del Ingreso: el camino más largo.
int _masLejos(_Salon s) {
  final desde = CaminoALaMesa.ingresoEn(s.armado, s.armado.hojas.first.id);
  if (desde == null) return s.familias.reduce((a, b) => a < b ? a : b);
  double lejos(int n) {
    final m = s.armado.mesa(n);
    if (m == null) return -1;
    final dx = m.x - desde.dx, dy = m.y - desde.dy;
    return dx * dx + dy * dy;
  }

  return s.familias.reduce((a, b) => lejos(a) >= lejos(b) ? a : b);
}

ContenidoBienvenida _llegadaA(int mesa) => ContenidoBienvenida(
      saludo: '¡Bienvenidos!',
      nombres: const ['PÉREZ, JUAN MARTÍN'],
      conQuien: 'con GÓMEZ, ANA y PÉREZ, LUIS',
      mesa: '$mesa',
      musica: 'Tusa · Karol G',
    );

Future<void> _sacar(
  WidgetTester tester, {
  required ArmadoSalon salon,
  required ContenidoBienvenida? llegada,
  required String archivo,
}) async {
  final clave = GlobalKey();
  final cfg = TotemConfig.defaults('e0000000-0000-4000-8000-000000000001');
  await tester.pumpWidget(
    RepaintBoundary(
      key: clave,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: FuentesPlano.linea),
        home: EscenaTotem(
          key: ValueKey(archivo),
          estilo: EstiloTotem.neon,
          cfg: cfg,
          plano: salon,
          quieta: true,
          llegada: llegada,
          faseFija: FaseLlegada.acomodada,
          caminoFijo: 1,
          progresoFijo: 0.35,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final imagen = await boundary.toImage(pixelRatio: _pixeles);
    final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
    Directory(_carpeta).createSync(recursive: true);
    File('$_carpeta${Platform.pathSeparator}$archivo').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final salones = _leerSalones();

  setUpAll(() async {
    await cargarFuentesTotem();
    final iconos = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    await FondoTotem.precargar();
  });

  if (salones.isEmpty) {
    test('sin los salones de verdad (tool/salones_de_verdad.py)', () {}, skip: true);
    return;
  }

  for (final (i, s) in salones.indexed) {
    if (_solo.isNotEmpty && !s.nombre.contains(_solo)) continue;
    testWidgets(s.nombre, (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = _pixeles;
      final llegada = _llegadaA(_masLejos(s));
      final prefijo = 'Salon_${(i + 1).toString().padLeft(2, '0')}';
      for (final (orientacion, tamano) in [
        ('acostada', _acostada),
        ('parada', _acostada.flipped),
      ]) {
        tester.view.physicalSize = tamano * _pixeles;
        await _sacar(tester, salon: s.armado, llegada: null, archivo: '${prefijo}_${orientacion}_espera.png');
        await _sacar(tester,
            salon: s.armado, llegada: llegada, archivo: '${prefijo}_${orientacion}_llegada.png');
      }
      print('$prefijo: ${s.nombre} · la llegada va a la mesa ${llegada.mesa}');
    });
  }
}
