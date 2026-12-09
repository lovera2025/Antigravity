// Muestras (9-dic-2026): **el stock general y los proveedores**, en cada tamaño (pedido del
// usuario: probar en celular, tablet, PC y tele). Sin base ni nube:
//
//   flutter test tool/stock_general_y_proveedores_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Dos fiestas inventadas el mismo día (GREGORIA y BUENA VISTA), con ventas en las dos, y dos
// proveedores de prueba. Salen:
//   • SG_1_precios_<tamaño>.png: PRECIOS con el recordatorio para dividir;
//   • SG_2_stock_general_<tamaño>.png: STOCK GENERAL compartido (y CORONA ya dividida);
//   • SG_3_ganancia_pc.png: GANANCIA con "Le debo a cada proveedor";
//   • SG_4_pagar_<tamaño>.png: PAGAR A UN PROVEEDOR con todo tildado;
//   • SG_5_proveedores_pc.png y SG_6_historial_pc.png;
//   • SG_7_comprobante.pdf: el comprobante A4.
//
// Los nombres, los precios y los proveedores son inventados.

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/impresion/canal_ble.dart';
import 'package:arguello_events/features/barra/impresion/impresora_bluetooth.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_providers.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_screen.dart';
import 'package:arguello_events/features/barra/jefe/comprobante_pago_proveedor_pdf.dart';
import 'package:arguello_events/features/barra/jefe/historial_de_pagos_screen.dart';
import 'package:arguello_events/features/barra/jefe/los_proveedores_screen.dart';
import 'package:arguello_events/features/barra/jefe/pagar_a_proveedor_screen.dart';
import 'package:arguello_events/features/barra/jefe/pagos_a_proveedores.dart';
import 'package:arguello_events/features/barra/jefe/stock_general_screen.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/providers/barra_providers.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/models/evento.dart';

import '../test/helpers/barra_en_memoria.dart';
import '../test/helpers/operadores_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

const _tamanos = [
  ('pc', Size(1366, 768)),
  ('tablet_acostada', Size(1280, 800)),
  ('celular', Size(390, 844)),
  ('tele', Size(960, 540)),
];

class _CanalSinNada implements CanalBle {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PagosDeMuestra implements PagosAProveedores {
  _PagosDeMuestra(this.b);
  final BarraEnMemoria b;

  @override
  Future<PagoAProveedor> pagar({
    required ProveedorBarra proveedor,
    required List<RenglonDelPago> renglones,
    required String medio,
    String? referencia,
    required String quien,
  }) async {
    final p = PagoAProveedor.pago(
      numero: b.pagosGuardados.length + 1,
      proveedor: proveedor,
      medio: medio,
      renglones: renglones,
      egresoId: 'a0000000-0000-4000-8000-000000000001',
      ahora: DateTime.now(),
    );
    b.pagosGuardados.add(p);
    return p;
  }

  @override
  Future<PagoAProveedor> anular(PagoAProveedor pago, {required String motivo, required String quien}) async =>
      PagoAProveedor.anulacion(pago: pago, motivo: motivo, ahora: DateTime.now());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty ? _salida : Directory.systemTemp.createTempSync('sg_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  late BarraEnPrueba prueba;
  late OperadoresEnPrueba operadores;
  late Evento gregoria, buenaVista;
  late ProveedorBarra gaseosas, cervezas;
  final hoy = DateTime(2026, 12, 13, 10);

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

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    operadores = OperadoresEnPrueba();
    prueba = BarraEnPrueba();
    gregoria = fiestaDePrueba(BarraEnPrueba.id(12), 'GREGORIA', DateTime(2026, 12, 12, 21));
    buenaVista = fiestaDePrueba(BarraEnPrueba.id(13), 'BUENA VISTA', DateTime(2026, 12, 12, 22));
    prueba.eventos.addAll([gregoria, buenaVista]);
    final b = prueba.barra;
    b.reloj = () => DateTime.utc(2026, 12, 13, 2);
    b.fechasDeLasFiestas[gregoria.id] = gregoria.fechaEvento;
    b.fechasDeLasFiestas[buenaVista.id] = buenaVista.fechaEvento;
    gaseosas = ProveedorBarra.nuevo(nombre: 'Distribuidora de gaseosas', marcas: ['coca', 'sprite'], notas: 'Tel 362 400-0000', ahora: DateTime(2026, 12, 4));
    cervezas = ProveedorBarra.nuevo(nombre: 'Cervezas del Norte', marcas: ['heineken', 'corona'], ahora: DateTime(2026, 12, 4));
    b.proveedoresGuardados.addAll([gaseosas, cervezas]);
    final productos = <String, ProductoBarra>{};
    for (final (n, cat, precio, stock, lista) in [
      ('HEINEKEN 330', 'Cervezas', 6000.0, 480, 2583.33),
      ('CORONA 710', 'Cervezas', 12000.0, 240, 4583.33),
      ('COCA-COLA 600', 'Sin alcohol', 3000.0, 300, 2100.0),
      ('PLACER MANZANA', 'Sin alcohol', 2500.0, 60, 1500.0),
    ]) {
      final p = b.producto(n, categoria: cat);
      productos[n] = p;
      for (final f in [gregoria, buenaVista]) {
        b.precio(f.id, p, precio, stock: n == 'CORONA 710' ? (f == gregoria ? 120 : 80) : stock);
        b.costosGuardados.add(CostoBarra.para(eventoId: f.id, productoId: p.id, precioLista: lista, ahora: DateTime(2026, 12, 10)));
      }
    }
    b.stockDelDiaGuardado.add(
      StockDelDia.para(dia: '2026-12-12', productoId: productos['CORONA 710']!.id, dividido: true, total: 240, ahora: DateTime(2026, 12, 11)),
    );
    for (final (f, ventas) in [
      (gregoria, {'HEINEKEN 330': 120, 'CORONA 710': 43, 'COCA-COLA 600': 60}),
      (buenaVista, {'HEINEKEN 330': 95, 'CORONA 710': 30, 'COCA-COLA 600': 41, 'PLACER MANZANA': 12}),
    ]) {
      final caja = await b.abrirCaja(eventoId: f.id, operadorId: 'o', operadorNombre: 'Marta', numeroCaja: 1, sede: 'Barra 1');
      for (final e in ventas.entries) {
        final precio = b.preciosGuardados.firstWhere((x) => x.eventoId == f.id && x.productoId == productos[e.key]!.id).precio;
        await b.vender(
          caja: caja,
          renglones: [RenglonVenta(productoId: productos[e.key]!.id, nombre: e.key, precio: precio, cantidad: e.value)],
          medio: MedioBarra.efectivo,
          efectivo: precio * e.value,
          quien: 'Marta',
        );
      }
    }
  });

  List<Override> reemplazos() => [
        ...operadores.reemplazos,
        ...prueba.reemplazos,
        barraDelJefeProvider.overrideWithValue(prueba.barra),
        esRolJefeProvider.overrideWithValue(true),
        rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.jefe),
        enLaWebProvider.overrideWithValue(false),
        relojDelJefeProvider.overrideWithValue(() => hoy),
        relojDeLaBarraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 13, 2)),
        impresoraDeLaBarraProvider.overrideWithValue(ImpresoraBluetooth(_CanalSinNada())),
        pagosAProveedoresProvider.overrideWithValue(_PagosDeMuestra(prueba.barra)),
        abrirComprobanteDePagoProvider
            .overrideWithValue((pago, {notasDelProveedor, copia = false, anulado, context}) async {}),
      ];

  Future<GlobalKey> montar(WidgetTester tester, Widget home, Size tamano) async {
    final clave = GlobalKey();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: ProviderScope(
        overrides: reemplazos(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: FuentesPlano.linea, useMaterial3: true),
          home: home,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return clave;
  }

  for (final (nombre, tamano) in _tamanos) {
    testWidgets('PRECIOS y STOCK GENERAL · $nombre', (tester) async {
      final c = await montar(tester, const BarraJefeScreen(pestanaInicial: PestanaBarraJefe.precios), tamano);
      await guardar(tester, c, 'SG_1_precios_$nombre.png');
      final s = await montar(tester, StockGeneralScreen(fiesta: gregoria, todas: [gregoria, buenaVista]), tamano);
      await guardar(tester, s, 'SG_2_stock_general_$nombre.png');
    });

    testWidgets('PAGAR · $nombre', (tester) async {
      final c = await montar(tester, PagarAProveedorScreen(fiestas: [gregoria, buenaVista]), tamano);
      await tester.tap(find.byKey(const Key('pagar_todos')));
      await tester.pumpAndSettle();
      await guardar(tester, c, 'SG_4_pagar_$nombre.png');
    });
  }

  testWidgets('GANANCIA, LOS PROVEEDORES e HISTORIAL · pc', (tester) async {
    const pc = Size(1366, 900);
    final g = await montar(tester, const BarraJefeScreen(pestanaInicial: PestanaBarraJefe.ganancia), pc);
    await guardar(tester, g, 'SG_3_ganancia_pc.png');
    final p = await montar(tester, const LosProveedoresScreen(), pc);
    await guardar(tester, p, 'SG_5_proveedores_pc.png');
    final pago = PagoAProveedor.pago(
      numero: 1,
      proveedor: gaseosas,
      medio: 'Efectivo',
      renglones: const [
        RenglonDelPago(
          eventoId: 'e',
          fiesta: 'GREGORIA',
          productoId: 'p',
          producto: 'COCA-COLA 600',
          cantidad: 60,
          precioLista: 2100,
          centavos: 12600000,
        ),
      ],
      egresoId: 'a0000000-0000-4000-8000-000000000001',
      ahora: DateTime(2026, 12, 13, 11),
    );
    prueba.barra.pagosGuardados.add(pago);
    final h = await montar(tester, const HistorialDePagosScreen(), pc);
    await guardar(tester, h, 'SG_6_historial_pc.png');
  }, skip: false);

  test('el comprobante A4', () async {
    final pago = PagoAProveedor.pago(
      numero: 3,
      proveedor: cervezas,
      medio: 'Transferencia',
      referencia: 'op 4455',
      renglones: [
        for (final (prod, fiesta, n, lista) in [
          ('HEINEKEN 330', 'GREGORIA', 120, 2583.33),
          ('HEINEKEN 330', 'BUENA VISTA', 95, 2583.33),
          ('CORONA 710', 'GREGORIA', 43, 4583.33),
          ('CORONA 710', 'BUENA VISTA', 30, 4583.33),
        ])
          RenglonDelPago(
            eventoId: fiesta,
            fiesta: fiesta,
            productoId: prod,
            producto: prod,
            cantidad: n,
            precioLista: lista,
            centavos: (n * lista * 100).round(),
          ),
      ],
      egresoId: 'a0000000-0000-4000-8000-000000000001',
      ahora: DateTime(2026, 12, 13, 11, 20),
    );
    final bytes = await ComprobantePagoProveedorPdf.armar(pago, notasDelProveedor: 'Tel 362 400-0000');
    final archivo = File('$carpeta${Platform.pathSeparator}SG_7_comprobante.pdf')..writeAsBytesSync(bytes);
    print('── PDF en: ${archivo.path}');
  });
}
