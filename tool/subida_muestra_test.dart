// La captura de la etapa 4 (6-dic-2026): cómo dice la barra lo que sube, en cada caso,
// con las piezas de verdad (la línea de VENDER y las palabras del panel de la central),
// sin base ni nube:
//
//   flutter test tool/subida_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Salen Subida_tablet.png y Subida_celular.png (360 de ancho). Con
// `--dart-define=disenio=blanco`, en Blanco.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/core/services/avance_de_la_subida.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/linea_de_la_caja.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/estilos/disenio_barra.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
final _disenio = DisenioBarra.deClave(const String.fromEnvironment('disenio'));

final _ahora = DateTime(2026, 12, 12, 23, 14);

AvanceDeLaSubida _avance({required int subidas, required int quedan, DateTime? desde}) => AvanceDeLaSubida(
      base: 0,
      subidas: subidas,
      quedan: quedan,
      desde: desde ?? _ahora,
      conInternet: true,
    );

/// Los casos de la línea de VENDER: qué pasa y cómo lo dice.
List<(String, TextosDeLaCaja)> _casosDeVender() => [
      (
        'Con internet, subiendo',
        TextosDeLaCaja.de(
          DatosSinInternetBarra(hayInternet: true, contado: true, sinSubir: 28, avance: _avance(subidas: 12, quedan: 28)),
          ahora: _ahora,
        ),
      ),
      (
        'Con internet, 3 minutos sin que la nube tome nada',
        TextosDeLaCaja.de(
          DatosSinInternetBarra(
            hayInternet: true,
            contado: true,
            sinSubir: 28,
            avance: _avance(subidas: 12, quedan: 28, desde: DateTime(2026, 12, 12, 23, 10)),
          ),
          ahora: _ahora,
        ),
      ),
      (
        'La nube no aceptó algo (la sesión vencida)',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(
            hayInternet: true,
            contado: true,
            pendientes: PendientesDeLaBarra(ventas: 3, rechazadasVentas: 3, motivo: 'hay que volver a entrar'),
          ),
          ahora: _ahora,
        ),
      ),
      (
        'Sin internet (el campo): esperando, no trabado',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: false, contado: true, pendientes: PendientesDeLaBarra(ventas: 36, otros: 4)),
          central: EstadoDeLaCentral.conectada,
          cajas: 4,
          ahora: _ahora,
        ),
      ),
      (
        'Sin internet, y la central ya lo subió',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: false, contado: true),
          central: EstadoDeLaCentral.conectada,
          cajas: 4,
          porLaCentral: true,
          ahora: _ahora,
        ),
      ),
      (
        'Todo subido y comprobado con la nube',
        TextosDeLaCaja.de(
          DatosSinInternetBarra(hayInternet: true, contado: true, comprobadoA: DateTime(2026, 12, 12, 23, 41)),
          ahora: _ahora,
        ),
      ),
      (
        'No se pudo contar (nunca "Todo subido")',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: true, contado: true, noSePudoContar: true),
          ahora: _ahora,
        ),
      ),
    ];

/// Lo que dice el panel de la central (el celular del jefe).
List<(String, PalabrasDeLaSubida)> _casosDeLaCentral() => [
      (
        'Subiendo lo de todas las cajas',
        EstadoDeLaSubida(faltan: 687, avance: _avance(subidas: 120, quedan: 687)).palabras(ahora: _ahora),
      ),
      (
        'El celular sin datos',
        const EstadoDeLaSubida(faltan: 807, sinNube: true).palabras(ahora: _ahora),
      ),
      (
        'Todo en la nube',
        const EstadoDeLaSubida().palabras(ahora: _ahora),
      ),
      (
        'La nube tiene otra versión de 2 cosas: las sube su tablet',
        const EstadoDeLaSubida(lasSubeSuTablet: 2).palabras(ahora: _ahora),
      ),
      (
        'Este celular, lo suyo',
        PalabrasDeLaSubida.de(quedan: 3, avance: _avance(subidas: 1, quedan: 3), conInternet: true, ahora: _ahora),
      ),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('subida_muestra').path;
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

  for (final (nombre, ancho) in [('tablet', 900.0), ('celular', 360.0)]) {
    testWidgets('la subida en $nombre', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await cargarFuentesPlano();
      final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await iconos.load();
      final clave = GlobalKey();
      tester.view.physicalSize = Size(ancho, nombre == 'tablet' ? 1100 : 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final base = ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true);
      final tema = TemaBarra.de(_disenio);
      Widget titulo(String t) => Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: tema.texto)),
          );
      Widget caso(String que, Widget como) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(que, style: TextStyle(fontSize: 12, color: tema.textoSuave)),
                const SizedBox(height: 3),
                como,
              ],
            ),
          );
      Color color(TonoDeLaSubida t) => switch (t) {
            TonoDeLaSubida.bien => tema.bien,
            TonoDeLaSubida.mal => tema.mal,
            TonoDeLaSubida.avanza => tema.atencion,
            TonoDeLaSubida.espera => tema.textoMedio,
          };
      await tester.pumpWidget(RepaintBoundary(
        key: clave,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: base,
          home: Theme(
            data: temaDeVender(_disenio, base: base),
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: tema.fondo),
              child: Material(
                type: MaterialType.transparency,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titulo('VENDER · LA LÍNEA DE ARRIBA'),
                      for (final (que, textos) in _casosDeVender())
                        caso(que, LineaDeLaCajaVista(textos: textos, alTocarLaCentral: () {})),
                      titulo('LA CENTRAL (EL CELULAR DEL JEFE)'),
                      for (final (que, palabras) in _casosDeLaCentral())
                        caso(
                          que,
                          Text(
                            que == 'Este celular, lo suyo' ? 'Este celular: ${palabras.texto}' : palabras.texto,
                            style: TextStyle(fontSize: 13, color: color(palabras.tono)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'nada se sale de la pantalla');
      await guardar(tester, clave, 'Subida_$nombre.png');
    });
  }
}
