// Las capturas de la 6.9.21 (10-dic-2026): **las tablets le entregan todo al celu**. Con las
// piezas de verdad (la línea de VENDER y el panel de la central), sin base ni nube:
//
//   flutter test tool/entregar_al_celu_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Salen Vender_<tamaño>.png (lo que dice la línea de la cajera) y Central_<tamaño>.png (el
// panel del celu, con el interruptor "Las tablets le entregan todo a este celular"),
// prendido y apagado, en celular parado y acostado, tablet y PC.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/linea_de_la_caja.dart';
import 'package:arguello_events/features/barra/central/panel_central_barra.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/estilos/disenio_barra.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';

import '../test/helpers/barra_en_memoria.dart';
import '../test/helpers/operadores_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _fiesta = 'e0000000-0000-4000-8000-000000000001';
final _ahora = DateTime(2026, 12, 12, 23, 14);

List<(String, TextosDeLaCaja)> _casosDeVender() => [
      (
        'Sin internet, con el celu: le entregó todo',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: false, contado: true, pendientes: PendientesDeLaBarra(otros: 1)),
          central: EstadoDeLaCentral.conectada,
          cajas: 4,
          porEntregar: 0,
          enLaCola: 1,
          ahora: _ahora,
        ),
      ),
      (
        'Se cortó el wifi: vende igual y lo guarda para el celu',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(
            hayInternet: false,
            contado: true,
            pendientes: PendientesDeLaBarra(ventas: 3, otros: 1),
          ),
          central: EstadoDeLaCentral.sinCentral,
          desde: DateTime(2026, 12, 12, 23, 5),
          porMandar: 3,
          porEntregar: 3,
          enLaCola: 4,
          ahora: _ahora,
        ),
      ),
      (
        'Volvió el wifi: se lo pasa y queda en cero',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: false, contado: true, pendientes: PendientesDeLaBarra(otros: 1)),
          central: EstadoDeLaCentral.conectada,
          cajas: 4,
          porEntregar: 0,
          enLaCola: 1,
          ahora: _ahora,
        ),
      ),
      (
        'Con una central de antes (sin "lo tengo"): lo de siempre',
        TextosDeLaCaja.de(
          const DatosSinInternetBarra(hayInternet: false, contado: true, pendientes: PendientesDeLaBarra(ventas: 36, otros: 4)),
          central: EstadoDeLaCentral.conectada,
          cajas: 4,
          ahora: _ahora,
        ),
      ),
    ];

EstadoCentralBarra _estado({required bool recibeTodo}) => EstadoCentralBarra(
      eventoId: _fiesta,
      puerto: kPuertoCentralBarra,
      direcciones: const ['192.168.43.1'],
      contestaBusqueda: true,
      lasDos: true,
      recibeTodo: recibeTodo,
      subida: const EstadoDeLaSubida(faltan: 412, sinNube: true),
      cajas: [
        CajaConectada(
          equipo: 'tablet-a',
          nombre: 'Caja 1 · Marta',
          conectada: true,
          ultimaVez: DateTime(2026, 12, 12, 23),
          faltan: PendientesDeLaBarra.nada,
        ),
        CajaConectada(
          equipo: 'tablet-b',
          nombre: 'Caja 7 · Tino',
          conectada: false,
          ultimaVez: DateTime(2026, 12, 12, 23, 5),
          barra: 'Barra 2',
          faltan: PendientesDeLaBarra.nada,
        ),
        CajaConectada(
          equipo: 'tablet-c',
          nombre: 'Caja 8 · Lucía',
          conectada: true,
          ultimaVez: DateTime(2026, 12, 12, 23),
          barra: 'Barra 2',
          faltan: PendientesDeLaBarra.nada,
        ),
      ],
    );

class _CentralFija extends CentralDeLaBarra {
  _CentralFija(this.estado);
  final EstadoCentralBarra estado;
  @override
  EstadoCentralBarra build() => estado;
  @override
  Future<void> reanudar(String eventoId, {DateTime? fechaDeLaFiesta}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('entregar_muestra').path;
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

  Future<void> fuentes() async {
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
  }

  const tamanos = [
    ('celular', Size(360, 760)),
    ('celular_acostado', Size(760, 360)),
    ('tablet', Size(800, 1280)),
    ('pc', Size(1280, 800)),
  ];

  for (final (nombre, tam) in tamanos) {
    testWidgets('VENDER en $nombre', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await fuentes();
      final clave = GlobalKey();
      tester.view.physicalSize = tam;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final base = ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true);
      const disenio = DisenioBarra.nocheDorada;
      final tema = TemaBarra.de(disenio);
      await tester.pumpWidget(RepaintBoundary(
        key: clave,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: base,
          home: Theme(
            data: temaDeVender(disenio, base: base),
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: tema.fondo),
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (que, textos) in _casosDeVender())
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(que, style: TextStyle(fontSize: 12, color: tema.textoSuave)),
                              const SizedBox(height: 3),
                              LineaDeLaCajaVista(textos: textos, alTocarLaCentral: () {}),
                            ],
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
      expect(tester.takeException(), isNull, reason: 'nada se sale');
      await guardar(tester, clave, 'Vender_$nombre.png');
    });

    for (final prendida in [true, false]) {
      if (!prendida && nombre != 'celular') continue;
      testWidgets('el panel del celu en $nombre (llave ${prendida ? 'prendida' : 'apagada'})', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await fuentes();
        final clave = GlobalKey();
        tester.view.physicalSize = Size(tam.width, tam.height < 900 ? 1500 : tam.height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final prueba = BarraEnPrueba();
        final operadores = OperadoresEnPrueba();
        await tester.pumpWidget(RepaintBoundary(
          key: clave,
          child: ProviderScope(
            overrides: [
              ...operadores.reemplazos,
              ...prueba.reemplazos,
              centralDeLaBarraProvider.overrideWith(() => _CentralFija(_estado(recibeTodo: prendida))),
              esteEquipoEsAndroidProvider.overrideWithValue(nombre.startsWith('celular')),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
              // Como en BARRA (`barra_jefe_screen.dart`): el tema de la barra, Noche.
              home: Builder(
                builder: (context) => Theme(
                  data: temaDeVender(DisenioBarra.nocheDorada, base: Theme.of(context)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: TemaBarra.de(DisenioBarra.nocheDorada).fondo),
                    child: const Material(
                      type: MaterialType.transparency,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(12),
                        child: PanelCentralDeLaBarra(eventoId: _fiesta),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'nada se sale');
        expect(find.byKey(const Key('central_barra_recibe_todo')), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('central_barra_recibe_todo_texto'))).data,
          prendida ? contains('lo sube') : contains('Apagado'),
        );
        await guardar(tester, clave, 'Central_${nombre}_${prendida ? 'prendida' : 'apagada'}.png');
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
