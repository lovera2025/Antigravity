// Las capturas de la guía del repositor de barra (3-dic-2026), sin base ni nube, en el tamaño
// de un celular:
//
//   flutter test tool/guia_repositor_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Salen, con una noche inventada en TÉCNICA PINAROLI (Nico es el repositor):
//   • guia_0_pin.png: la página del iPhone, el PIN;
//   • guia_1_stock.png: STOCK en la Barra 1, con lo que no queda y lo que queda poco;
//   • guia_2_en_camino.png: después de VOY EN CAMINO;
//   • guia_3_reponer.png: REPONER desde el aviso;
//   • guia_4_faltante.png: FALTANTE, 2 cervezas rotas;
//   • guia_5_contar.png: ANOTAR LO QUE HAY, con la cuenta que no da;
//   • guia_6_deposito.png: el DEPÓSITO, con ENTRÓ MERCADERÍA;
//   • guia_7_entro.png: ENTRÓ MERCADERÍA;
//   • guia_8_movimientos.png: VER LOS MOVIMIENTOS.

// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/pagina/cliente_de_la_pagina.dart';
import 'package:arguello_events/features/barra/pagina/pagina_de_la_barra.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/repositor/stock_de_las_barras_screen.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/models/evento.dart';

import '../test/helpers/barra_en_memoria.dart';
import '../test/helpers/operadores_en_memoria.dart';
import '../test/helpers/tema_de_la_app.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _nico = 'a0000000-0000-4000-8000-000000000009';
const _marta = 'a0000000-0000-4000-8000-000000000001';

/// Un celular: 390 de ancho; las ventanas largas entran enteras.
const _celular = Size(390, 1000);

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
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('guia_repositor').path;
  Directory(carpeta).createSync(recursive: true);

  // La noche de la fiesta (4-dic, 23:30 en Argentina).
  final ahora = DateTime.utc(2026, 12, 5, 2, 30);

  late BarraEnPrueba prueba;
  late Evento fiesta;
  late ProductoBarra speed, cerveza, agua;

  BarraEnMemoria b() => prueba.barra;

  Future<void> reparto(ProductoBarra p, String barra, int arranque, {int? aviso}) => b().guardarReparto(
        StockEnLaBarra.para(
          eventoId: fiesta.id,
          productoId: p.id,
          barra: barra,
          arranque: arranque,
          aviso: aviso,
          ahora: ahora,
        ),
        quien: 'Jefe',
      );

  Future<void> vender(CajaBarra caja, ProductoBarra p, int cantidad) => b().vender(
        caja: caja,
        renglones: [RenglonVenta(productoId: p.id, nombre: p.nombre, precio: 5000, cantidad: cantidad)],
        medio: MedioBarra.efectivo,
        efectivo: 5000.0 * cantidad,
        quien: 'Marta',
      );

  Future<void> armarLaNoche() async {
    SharedPreferences.setMockInitialValues({});
    prueba = BarraEnPrueba();
    b().reloj = () => ahora;
    fiesta = fiestaDePrueba(BarraEnPrueba.id(1), 'TÉCNICA PINAROLI', DateTime(2026, 12, 4, 22));
    prueba.eventos.add(fiesta);
    speed = b().producto('Speed', categoria: 'Sin alcohol');
    cerveza = b().producto('Cerveza lata', categoria: 'Cervezas');
    agua = b().producto('Agua sin gas', categoria: 'Sin alcohol');
    b().precio(fiesta.id, speed, 5000, orden: 0, stock: 96);
    b().precio(fiesta.id, cerveza, 4000, orden: 1, stock: 240);
    b().precio(fiesta.id, agua, 2500, orden: 2, stock: 60);
    await reparto(speed, 'Barra 1', 24, aviso: 6);
    await reparto(speed, 'Barra 2', 24, aviso: 6);
    await reparto(cerveza, 'Barra 1', 60, aviso: 10);
    await reparto(cerveza, 'Barra 2', 60, aviso: 10);
    await reparto(agua, 'Barra 1', 20, aviso: 5);
    await reparto(agua, 'Barra 2', 20, aviso: 5);
    final cajaDeMarta = await b().abrirCaja(
      eventoId: fiesta.id,
      operadorId: _marta,
      operadorNombre: 'Marta',
      numeroCaja: 2,
      sede: 'Barra 1',
    );
    final cajaDeLu = await b().abrirCaja(
      eventoId: fiesta.id,
      operadorId: 'l',
      operadorNombre: 'Lu',
      numeroCaja: 7,
      sede: 'Barra 2',
    );
    // La Barra 1 se quedó sin Speed; la cerveza, en aviso.
    await vender(cajaDeMarta, speed, 24);
    await vender(cajaDeMarta, cerveza, 52);
    await vender(cajaDeMarta, agua, 6);
    await vender(cajaDeLu, speed, 9);
    await vender(cajaDeLu, cerveza, 31);
  }

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 2);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final archivo = File('$carpeta${Platform.pathSeparator}$nombre')..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${archivo.path}');
    });
  }

  Future<void> letras() async {
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    // La página del iPhone usa la letra de base (Roboto, que viene con la app).
    final roboto = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await roboto.load();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder opcion(String texto) => find.widgetWithText(ChoiceChip, texto).last;

  testWidgets('la página del iPhone: el PIN', (tester) async {
    await letras();
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cliente = ClienteDeLaPagina(servidor: Uri.parse('http://192.168.0.10:8797/'), guardado: _Navegador())
      ..fiesta = 'TÉCNICA PINAROLI'
      ..barraDelSalon = 'Barra 1';
    await tester.pumpWidget(RepaintBoundary(key: clave, child: PaginaDeLaBarraApp(cliente: cliente)));
    await tester.pumpAndSettle();
    expect(find.text('ENTRAR'), findsOneWidget);
    await guardar(tester, clave, 'guia_0_pin.png');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('STOCK del repositor, paso por paso', (tester) async {
    await letras();
    await armarLaNoche();
    final operadores = OperadoresEnPrueba();
    operadores.operadores.lista.add(operadorDePrueba(_nico, 'Nico', '5555'));
    final clave = GlobalKey();
    tester.view.physicalSize = _celular;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: ProviderScope(
        overrides: [
          ...operadores.reemplazos,
          ...prueba.reemplazos,
          barraDelJefeProvider.overrideWithValue(b()),
          rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.repositor),
          relojDeLaBarraProvider.overrideWithValue(() => ahora),
          enLaWebProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaClaroDeLaApp(),
          home: StockDeLasBarrasScreen(fiesta: fiesta),
        ),
      ),
    ));
    final c = ProviderScope.containerOf(tester.element(find.byType(StockDeLasBarrasScreen)));
    await c.read(appRoleProvider.notifier).entrarComoBarra(
          operadores.operadores.lista.single,
          const PermisosEfectivos(repositorBarra: true),
        );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await guardar(tester, clave, 'guia_1_stock.png');

    // VOY EN CAMINO con el Speed a la Barra 1.
    final voy = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('stock_voy_'),
    );
    await tocar(tester, voy.first);
    expect(find.textContaining('EN CAMINO'), findsWidgets);
    await guardar(tester, clave, 'guia_2_en_camino.png');

    // REPONER desde el aviso: 24 Speed del depósito.
    final reponer = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('stock_reponer_'),
    );
    // La ventana de REPONER es larga: un celular más alto para que entre entera, desde arriba.
    tester.view.physicalSize = const Size(390, 1180);
    await tester.pumpAndSettle();
    await tocar(tester, reponer.first);
    await tester.tap(find.byKey(const Key('reponer_cantidad_mas_12')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await guardar(tester, clave, 'guia_3_reponer.png');
    await tocar(tester, find.byKey(const Key('reponer_guardar')));
    tester.view.physicalSize = _celular;
    await tester.pumpAndSettle();

    // FALTANTE: 2 cervezas rotas en la Barra 1.
    await tocar(tester, find.byKey(const Key('stock_faltante')));
    await tocar(tester, opcion('Cerveza lata'));
    await tocar(tester, find.byKey(const Key('faltante_cantidad_mas')));
    await tocar(tester, opcion('Rota'));
    expect(find.byKey(const Key('faltante_error')), findsNothing);
    await guardar(tester, clave, 'guia_4_faltante.png');
    await tocar(tester, find.byKey(const Key('faltante_guardar')));

    // ANOTAR LO QUE HAY: el agua, la cuenta da 14 y hay 12.
    await tocar(tester, find.byKey(const Key('stock_contar')));
    await tocar(tester, opcion('Agua sin gas'));
    await tocar(tester, find.byKey(const Key('conteo_contadas_menos')));
    await tocar(tester, find.byKey(const Key('conteo_contadas_menos')));
    await tocar(tester, opcion('Vencida'));
    await guardar(tester, clave, 'guia_5_contar.png');
    await tocar(tester, find.byKey(const Key('conteo_guardar')));

    // El DEPÓSITO y ENTRÓ MERCADERÍA.
    await tocar(tester, find.byKey(const Key('stock_lugar_deposito')));
    expect(find.byKey(const Key('stock_entrada')), findsOneWidget);
    await tester.drag(find.byKey(const Key('stock_lista')), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await guardar(tester, clave, 'guia_6_deposito.png');
    await tocar(tester, find.byKey(const Key('stock_entrada')));
    await tocar(tester, find.byKey(const Key('entrada_cantidad_mas_24')));
    await tester.enterText(find.byKey(const Key('entrada_de_donde')), 'Lo trajo el proveedor');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entrada_error')), findsNothing);
    await guardar(tester, clave, 'guia_7_entro.png');
    await tocar(tester, find.byKey(const Key('entrada_guardar')));

    // VER LOS MOVIMIENTOS.
    await tocar(tester, find.byKey(const Key('stock_movimientos')));
    expect(tester.takeException(), isNull);
    await guardar(tester, clave, 'guia_8_movimientos.png');
  });
}
