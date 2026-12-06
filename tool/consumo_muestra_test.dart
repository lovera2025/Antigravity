// Muestras (6-dic-2026): **el consumo personal en la barra**, en cada tamaño (pedido del
// usuario: "acordate de los responsives para tablet, PC, tele"). Sin base ni nube:
//
//   flutter test tool/consumo_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Con la fiesta ROTONDA inventada, la Caja 1 de Marta y dos consumos ya anotados (Romi y
// Tino), así los nombres salen como botones. Salen:
//   • Consumo_1_cobro_<tamaño>.png: el cobro con "Es consumo personal" tildado, MAXI
//     elegido y la nota, en la tablet acostada y parada, el celular, la PC y la tele;
//   • Consumo_2_pregunta_<tamaño>.png: "¿Seguro que es consumo personal?";
//   • Consumo_3_vales_<tamaño>.png: los vales, con "Consumo anotado · No se cobra";
//   • Consumo_4_vale_en_papel.png: el vale, con CONSUMO y el nombre en grande;
//   • Consumo_5_ventas_<tamaño>.png: VENTAS de la cajera, con CONSUMO · Maxi;
//   • Consumo_6_las_cajas_<tamaño>.png y Consumo_7_la_caja_<tamaño>.png: LAS CAJAS de la
//     encargada y el jefe, con el consumo por persona y el filtro Consumo.
//
// Los nombres y los precios son inventados.

// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/vales_de_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/impresion/modelo_ticket.dart';
import 'package:arguello_events/features/barra/impresion/papel_en_pantalla.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/services/imagen_de_producto.dart';
import 'package:arguello_events/features/barra/widgets/las_cajas_screen.dart';
import 'package:arguello_events/features/barra/widgets/vender_screen.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/models/evento.dart';

import '../test/helpers/barra_en_memoria.dart';
import '../test/helpers/operadores_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _marta = 'a0000000-0000-4000-8000-000000000001';

const _tamanos = [
  ('tablet_acostada', Size(1280, 800)),
  ('tablet_parada', Size(800, 1280)),
  ('celular', Size(390, 844)),
  ('pc', Size(1366, 768)),
  ('tele', Size(960, 540)),
];

class _Noche {
  final OperadoresEnPrueba operadores;
  final BarraEnPrueba prueba;
  final Evento fiesta;
  final CajaBarra caja;
  final List<ProductoBarra> productos;
  const _Noche(this.operadores, this.prueba, this.fiesta, this.caja, this.productos);

  ProductoBarra de(String nombre) => productos.firstWhere((p) => p.nombre == nombre);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('consumo_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    expect(tester.takeException(), isNull, reason: nombre);
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 1.5);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final archivo = File('$carpeta${Platform.pathSeparator}$nombre')..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${archivo.path}');
    });
  }

  Future<_Noche> armar() async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    final operadores = OperadoresEnPrueba();
    operadores.operadores.lista.add(operadorDePrueba(_marta, 'Marta', '5555'));
    final prueba = BarraEnPrueba()..imagen = imagenDelProducto;
    final fiesta = fiestaDePrueba(BarraEnPrueba.id(1), 'ROTONDA', DateTime.now().add(const Duration(days: 5)));
    prueba.eventos.add(fiesta);
    final b = prueba.barra;
    b.reloj = () => DateTime.now().toUtc();
    final productos = <ProductoBarra>[];
    var orden = 0;
    for (final (n, cat, precio, stock) in [
      ('Fernet con coca', 'Tragos', 6000.0, 120),
      ('Quilmes lata', 'Cervezas', 3500.0, 96),
      ('Coca-Cola', 'Sin alcohol', 2500.0, 72),
      ('Speed', 'Sin alcohol', 3000.0, 48),
      ('Agua sin gas', 'Sin alcohol', 2000.0, null),
      ('Silla extra', 'Otros', 8000.0, null),
    ]) {
      final p = b.producto(n, categoria: cat);
      b.precio(fiesta.id, p, precio, orden: orden++, stock: stock, aviso: stock == null ? null : 10);
      productos.add(p);
    }
    final caja = await b.abrirCaja(
        eventoId: fiesta.id, operadorId: _marta, operadorNombre: 'Marta', numeroCaja: 1, sede: 'Barra 1');
    RenglonVenta r(String nombre, int n) {
      final p = productos.firstWhere((x) => x.nombre == nombre);
      final precio = b.preciosGuardados.firstWhere((x) => x.productoId == p.id).precio;
      return RenglonVenta(productoId: p.id, nombre: nombre, precio: precio, cantidad: n);
    }

    await b.vender(caja: caja, renglones: [r('Fernet con coca', 2)], medio: MedioBarra.efectivo, efectivo: 12000, quien: 'Marta');
    await b.anotarConsumo(caja: caja, renglones: [r('Speed', 1)], deQuien: 'Romi', quien: 'Marta');
    await b.vender(caja: caja, renglones: [r('Quilmes lata', 3)], medio: MedioBarra.transferencia, transferencia: 10500, quien: 'Marta');
    await b.anotarConsumo(caja: caja, renglones: [r('Coca-Cola', 1), r('Agua sin gas', 1)], deQuien: 'Tino', quien: 'Marta');
    // Lo de antes de la muestra ya subió: arriba dice "Todo subido", como en el salón.
    b.sinSubir.clear();
    b.otrosSinSubir.clear();
    return _Noche(operadores, prueba, fiesta, caja, productos);
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<GlobalKey> montarVender(WidgetTester tester, _Noche n, Size tamano) async {
    final clave = GlobalKey();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: ProviderScope(
        overrides: [...n.operadores.reemplazos, ...n.prueba.reemplazos],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
          home: VenderScreen(fiesta: n.fiesta, caja: n.caja),
        ),
      ),
    ));
    final c = ProviderScope.containerOf(tester.element(find.byType(VenderScreen)));
    await c.read(appRoleProvider.notifier).entrarComoBarra(
          n.operadores.operadores.lista.single,
          const PermisosEfectivos(barra: true),
        );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (final p in n.productos) {
        final img = imagenDelProducto(p);
        if (img != null) await precacheImage(img, tester.element(find.byType(VenderScreen)));
      }
    });
    await tester.pumpAndSettle();
    return clave;
  }

  for (final (nombre, tamano) in _tamanos) {
    testWidgets('el consumo en VENDER, en $nombre', (tester) async {
      final n = await armar();
      final clave = await montarVender(tester, n, tamano);
      for (final p in [n.de('Coca-Cola'), n.de('Coca-Cola'), n.de('Fernet con coca')]) {
        await tocar(tester, find.byKey(Key('producto_${p.id}')));
      }
      await tocar(tester, find.byKey(const Key('pagar_efectivo')));
      // Antes de tildar: dónde está el tilde (debajo del total).
      await guardar(tester, clave, 'Consumo_0_el_cobro_$nombre.png');
      await tocar(tester, find.byKey(const Key('cobro_consumo_tilde')));
      await tocar(tester, find.byKey(const Key('consumo_otro')));
      await tester.enterText(find.byKey(const Key('consumo_nombre')), 'Maxi');
      await tester.enterText(find.byKey(const Key('consumo_nota')), 'para el DJ');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Consumo_1_cobro_$nombre.png');

      await tocar(tester, find.byKey(const Key('cobro_anotar_consumo')));
      await guardar(tester, clave, 'Consumo_2_pregunta_$nombre.png');

      await tocar(tester, find.byKey(const Key('consumo_si')));
      await guardar(tester, clave, 'Consumo_3_vales_$nombre.png');

      await tocar(tester, find.byKey(const Key('vales_listo')));
      if (find.byKey(const Key('vales_salir_igual')).evaluate().isNotEmpty) {
        await tocar(tester, find.byKey(const Key('vales_salir_igual')));
      }
      await tocar(tester, find.byKey(const Key('vender_ventas')));
      await guardar(tester, clave, 'Consumo_5_ventas_$nombre.png');
    });

    testWidgets('LAS CAJAS con el consumo, en $nombre', (tester) async {
      final n = await armar();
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
            barraDelJefeProvider.overrideWithValue(n.prueba.barra),
            // LAS CAJAS de la encargada, como en su tablet o su celular.
            centralSePrendeAcaProvider.overrideWithValue(false),
            rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.encargada),
            mandaEnLaBarraProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
            home: LasCajasScreen(fiesta: n.fiesta),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(Key('jefe_caja_consumo_${n.caja.id}')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Consumo_6_las_cajas_$nombre.png');
      await tocar(tester, find.byKey(Key('jefe_caja_${n.caja.id}')));
      tester.widget<ChoiceChip>(find.byKey(const Key('jefe_filtro_consumo'))).onSelected!(true);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(Key('jefe_caja_consumos_${n.caja.id}')));
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Consumo_7_la_caja_$nombre.png');
    });
  }

  testWidgets('el vale en papel', (tester) async {
    final n = await armar();
    final consumo = n.prueba.barra.anulacionesGuardadas.firstWhere((a) => a.quienConsumio == 'Tino');
    final venta = n.prueba.barra.ventasGuardadas.firstWhere((v) => v.id == consumo.ventaId);
    final clave = GlobalKey();
    tester.view.physicalSize = const Size(420, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
        home: Scaffold(
          backgroundColor: const Color(0xFFE9E7EF),
          body: Center(
            child: SingleChildScrollView(
              child: PapelEnPantalla(ModeloTicket.deVale(
                Vale.todoJunto(venta),
                venta: venta,
                caja: n.caja,
                fiesta: 'ROTONDA',
                consumoDe: consumo.quienConsumio,
              )),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await guardar(tester, clave, 'Consumo_4_vale_en_papel.png');
  });
}
