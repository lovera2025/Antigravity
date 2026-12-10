import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/cuenta_del_proveedor.dart';
import 'package:arguello_events/features/barra/cuentas/deuda_con_proveedores.dart';
import 'package:arguello_events/features/barra/cuentas/dia_de_operacion.dart';
import 'package:arguello_events/features/barra/cuentas/proveedor_del_producto.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/comprobante_pago_proveedor_pdf.dart';
import 'package:arguello_events/features/barra/jefe/proveedores_providers.dart';
import 'package:arguello_events/features/barra/jefe/pagar_a_proveedor_screen.dart';
import 'package:arguello_events/features/barra/jefe/pagos_a_proveedores.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/providers/barra_providers.dart' show bajarParaPagarProvider;
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/leer_pdf.dart';

/// **Los proveedores de la barra y lo que se les paga** (8-dic-2026, pedido del usuario: que
/// cada marca ya sepa de qué proveedor es, sin cargarlo uno por uno; pagarle a cada uno con su
/// egreso en Finanzas y un comprobante A4 con firma; nada de esto en los vales). Los nombres de
/// los proveedores son de prueba: los de verdad viven solo en la base.
const _rotonda = 'e0000000-0000-4000-8000-000000000006';
const _guemes = 'e0000000-0000-4000-8000-000000000007';
const _coca = 'p0000000-0000-4000-8000-000000000001';
const _heineken = 'p0000000-0000-4000-8000-000000000002';
const _placer = 'p0000000-0000-4000-8000-000000000003';
const _corona = 'p0000000-0000-4000-8000-000000000004';

void main() {
  final ahora = DateTime.utc(2026, 12, 8, 12);
  final gaseosas = ProveedorBarra.nuevo(nombre: 'GASEOSAS DE PRUEBA', marcas: ['coca, sprite, fanta'], ahora: ahora);
  final cervezas = ProveedorBarra.nuevo(nombre: 'CERVEZAS DE PRUEBA', marcas: ['heineken, corona'], ahora: ahora);

  group('de qué proveedor es cada producto', () {
    test('por la marca, como palabra entera; si no, ninguno', () {
      final p = ProveedoresDeLaBarra(proveedores: [gaseosas, cervezas]);
      expect(p.de(_coca, 'COCA-COLA 600').proveedor?.id, gaseosas.id);
      expect(p.de(_coca, 'COCA-COLA 600').porQue, PorQueEsDeEse.porLaMarca);
      expect(p.de(_heineken, 'Heineken 330').proveedor?.id, cervezas.id);
      expect(p.de(_placer, 'PLACER MANZANA').proveedor, isNull);
      expect(p.de('x', 'COCAÍNA').proveedor, isNull, reason: 'palabra entera, no un pedazo');
    });

    test('lo elegido a mano gana; dado de baja no se elige por la marca', () {
      final aMano = ProveedorDeProducto.para(productoId: _coca, proveedorId: cervezas.id, ahora: ahora);
      final p = ProveedoresDeLaBarra(proveedores: [gaseosas, cervezas], elegidos: [aMano]);
      expect(p.de(_coca, 'COCA-COLA 600').proveedor?.id, cervezas.id);
      expect(p.de(_coca, 'COCA-COLA 600').porQue, PorQueEsDeEse.aMano);
      final deBaja = ProveedoresDeLaBarra(proveedores: [gaseosas.conCambios(activo: false)]);
      expect(deBaja.de(_coca, 'COCA-COLA 600').proveedor, isNull);
    });
  });

  GananciaDeUnaFiesta fiesta(String id, String nombre, List<UsoDelProveedor> usos) => GananciaDeUnaFiesta(
        eventoId: id,
        nombre: nombre,
        noche: DiaDeOperacion.delCalendario(DateTime(2026, 12, 6)),
        paraElProveedor: usos,
      );
  UsoDelProveedor uso(String id, String nombre, int sueltas, int? lista) => UsoDelProveedor(
        productoId: id,
        nombre: nombre,
        sueltas: sueltas,
        lista: lista,
        leDebo: lista == null ? 0 : sueltas * lista,
        faltaLaLista: lista == null,
      );
  final fiestas = [
    fiesta(_rotonda, 'ROTONDA', [
      uso(_coca, 'COCA-COLA 600', 100, 210000),
      uso(_heineken, 'HEINEKEN 330', 80, 258333),
      uso(_placer, 'PLACER MANZANA', 10, 150000),
      uso(_corona, 'CORONA 710', 5, null),
    ]),
    fiesta(_guemes, 'GÜEMES', [
      uso(_coca, 'COCA-COLA 600', 50, 210000),
      uso(_heineken, 'HEINEKEN 330', 60, null),
    ]),
  ];
  final proveedores = ProveedoresDeLaBarra(proveedores: [gaseosas, cervezas]);

  group('lo que se le debe a cada proveedor', () {
    test('por proveedor y producto, juntando las fiestas; lo sin proveedor va aparte', () {
      final d = DeudaConLosProveedores.de(fiestas: fiestas, proveedores: proveedores, pagos: const []);
      expect([for (final p in d.porProveedor) p.nombre], ['CERVEZAS DE PRUEBA', 'GASEOSAS DE PRUEBA', 'Sin proveedor']);
      final g = d.delProveedor(gaseosas.id)!;
      expect(g.debe, 150 * 210000);
      expect(g.falta, 150 * 210000);
      expect(d.sinProveedor!.productos.single.productoId, _placer);
      // Sin el precio de lista en ninguna fiesta, no se puede pagar; con el de alguna, se paga
      // lo de esas (revisión del 9-dic: una fiesta sin lista bloqueaba todo).
      final c = d.delProveedor(cervezas.id)!;
      expect(c.productos.firstWhere((p) => p.productoId == _corona).sePuedePagar, isFalse);
      final heineken = c.productos.firstWhere((p) => p.productoId == _heineken);
      expect(heineken.sePuedePagar, isTrue);
      expect(DeudaConLosProveedores.renglonesPara(c, {_heineken}).single.fiesta, 'ROTONDA');
    });

    // Revisión del 10-dic: con lo pagado atado al proveedor, cambiar de quién es un producto (otro
    // distribuidor, o el anterior dado de baja) mostraba toda su deuda ya pagada otra vez, a nombre del nuevo, y
    // PAGAR con "Seleccionar todos" se la pagaba de nuevo.
    test('cambiar de quién es un producto: lo ya pagado queda con quien se le pagó, lo nuevo va al nuevo', () {
      final d = DeudaConLosProveedores.de(fiestas: fiestas, proveedores: proveedores, pagos: const []);
      final pago = PagoAProveedor.pago(
        numero: 1,
        proveedor: gaseosas,
        medio: 'Efectivo',
        renglones: DeudaConLosProveedores.renglonesPara(d.delProveedor(gaseosas.id)!, {_coca}),
        egresoId: 'a0000000-0000-4000-8000-000000000001',
        ahora: ahora,
      );
      final otro = ProveedoresDeLaBarra(
        proveedores: [gaseosas, cervezas],
        elegidos: [ProveedorDeProducto.para(productoId: _coca, proveedorId: cervezas.id, ahora: ahora)],
      );
      const nueva = 'e0000000-0000-4000-8000-000000000008';
      final conOtraFiesta = [
        ...fiestas,
        fiesta(nueva, 'BUENA VISTA', [uso(_coca, 'COCA-COLA 600', 40, 210000)]),
      ];
      final despues = DeudaConLosProveedores.de(fiestas: conOtraFiesta, proveedores: otro, pagos: [pago]);
      final aGaseosas = despues.delProveedor(gaseosas.id)!.productos.single;
      expect(aGaseosas.productoId, _coca);
      expect([for (final f in aGaseosas.fiestas) f.fiesta], ['ROTONDA', 'GÜEMES'], reason: 'ya se le pagaron');
      expect(aGaseosas.falta, 0);
      expect(aGaseosas.pagado, 150 * 210000);
      final aCervezas = despues.delProveedor(cervezas.id)!.productos.firstWhere((p) => p.productoId == _coca);
      expect([for (final f in aCervezas.fiestas) f.fiesta], ['BUENA VISTA'], reason: 'lo que nadie cobró va al nuevo');
      expect(aCervezas.falta, 40 * 210000);
      expect(despues.falta, despues.debe - despues.pagado, reason: 'nada se paga dos veces');
      // Anulado el pago, esas fiestas no son de nadie en especial: van al proveedor de hoy.
      final anulado = DeudaConLosProveedores.de(
        fiestas: conOtraFiesta,
        proveedores: otro,
        pagos: [pago, PagoAProveedor.anulacion(pago: pago, motivo: 'era de otro', ahora: ahora)],
      );
      expect(anulado.delProveedor(gaseosas.id), isNull);
      expect(anulado.delProveedor(cervezas.id)!.productos.firstWhere((p) => p.productoId == _coca).falta,
          190 * 210000);
    });

    test('lo pagado se descuenta; anular el pago lo devuelve a la deuda', () {
      final antes = DeudaConLosProveedores.de(fiestas: fiestas, proveedores: proveedores, pagos: const []);
      final renglones = DeudaConLosProveedores.renglonesPara(antes.delProveedor(gaseosas.id)!, {_coca});
      expect(renglones, hasLength(2), reason: 'una por fiesta');
      expect(renglones.first.cantidad, 100);
      final pago = PagoAProveedor.pago(
        numero: 1,
        proveedor: gaseosas,
        medio: 'Efectivo',
        renglones: renglones,
        egresoId: 'a0000000-0000-4000-8000-000000000001',
        ahora: ahora,
      );
      expect(pago.total, 150 * 2100.0);
      final despues = DeudaConLosProveedores.de(fiestas: fiestas, proveedores: proveedores, pagos: [pago]);
      expect(despues.delProveedor(gaseosas.id)!.falta, 0);
      expect(despues.delProveedor(gaseosas.id)!.pagado, 150 * 210000);
      final anulado = DeudaConLosProveedores.de(
        fiestas: fiestas,
        proveedores: proveedores,
        pagos: [pago, PagoAProveedor.anulacion(pago: pago, motivo: 'era otro', ahora: ahora)],
      );
      expect(anulado.delProveedor(gaseosas.id)!.falta, 150 * 210000);
    });

    test('si después de pagar llegan más ventas, vuelve a aparecer solo lo que falta', () {
      final d = DeudaConLosProveedores.de(fiestas: fiestas, proveedores: proveedores, pagos: const []);
      final pago = PagoAProveedor.pago(
        numero: 1,
        proveedor: gaseosas,
        medio: 'Efectivo',
        renglones: DeudaConLosProveedores.renglonesPara(d.delProveedor(gaseosas.id)!, {_coca}),
        egresoId: 'a0000000-0000-4000-8000-000000000001',
        ahora: ahora,
      );
      final conMas = [
        fiesta(_rotonda, 'ROTONDA', [uso(_coca, 'COCA-COLA 600', 110, 210000)]),
        fiestas[1],
      ];
      final despues = DeudaConLosProveedores.de(fiestas: conMas, proveedores: proveedores, pagos: [pago]);
      expect(despues.delProveedor(gaseosas.id)!.falta, 10 * 210000);
    });
  });

  test('el comprobante A4: número, proveedor, cada renglón, total en letras y lugar para firmar', () async {
    final pago = PagoAProveedor.pago(
      numero: 3,
      proveedor: gaseosas,
      medio: 'Transferencia',
      referencia: 'op 4455',
      renglones: const [
        RenglonDelPago(
          eventoId: _rotonda,
          fiesta: 'ROTONDA',
          productoId: _coca,
          producto: 'COCA-COLA 600',
          cantidad: 100,
          precioLista: 2100,
          centavos: 21000000,
        ),
      ],
      egresoId: 'a0000000-0000-4000-8000-000000000001',
      ahora: ahora,
    );
    final bytes = await ComprobantePagoProveedorPdf.armar(pago, notasDelProveedor: 'Tel 111');
    final palabras = {for (final p in palabrasDelPdf(bytes)) p.texto};
    for (final w in ['COMPROBANTE', 'PROVEEDOR', '0003', 'GASEOSAS', 'COCA-COLA', 'ROTONDA', 'LISTA', 'Transferencia', 'Firma', 'Aclaración']) {
      expect(palabras, contains(w), reason: w);
    }
    expect(palabras, isNot(contains('costo')));
  });

  group('la pantalla de PAGAR', () {
    late BarraEnPrueba prueba;
    late _PagosEnMemoria pagos;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      prueba = BarraEnPrueba();
      prueba.barra.proveedoresGuardados.addAll([gaseosas, cervezas]);
      pagos = _PagosEnMemoria(prueba.barra);
    });

    Future<void> abrir(
      WidgetTester tester, {
      bool esJefe = true,
      Size tamano = const Size(1280, 860),
      Future<bool> Function()? bajar,
    }) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...prueba.reemplazos,
          barraDelJefeProvider.overrideWithValue(prueba.barra),
          esRolJefeProvider.overrideWithValue(esJefe),
          rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.jefe),
          deudaConProveedoresProvider.overrideWith((ref, ids) async => DeudaConLosProveedores.de(
                fiestas: fiestas,
                proveedores: await ref.watch(proveedoresDeLaBarraProvider.future),
                pagos: await ref.watch(pagosAProveedoresListaProvider.future),
              )),
          pagosAProveedoresProvider.overrideWithValue(pagos),
          bajarParaPagarProvider.overrideWithValue(bajar),
          abrirComprobanteDePagoProvider.overrideWithValue((pago, {notasDelProveedor, copia = false, anulado, context}) async {
            pagos.comprobantes.add(pago);
          }),
        ],
        child: MaterialApp(home: PagarAProveedorScreen(fiestas: const [])),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('elegir el proveedor, tildar todos, ver el total y registrar: pago, egreso y comprobante',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(Key('pagar_proveedor_${gaseosas.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pagar_todos')));
      await tester.pumpAndSettle();
      expect(find.textContaining('315.000'), findsWidgets);
      await tester.tap(find.byKey(const Key('pagar_registrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pagar_confirmar_si')));
      await tester.pumpAndSettle();
      expect(pagos.hechos.single.total, 315000);
      expect(pagos.hechos.single.renglones, hasLength(2));
      expect(pagos.comprobantes.single.id, pagos.hechos.single.id, reason: 'el comprobante se abre al registrar');
      expect(find.byKey(const Key('pagar_dicho')), findsOneWidget);
    });

    testWidgets('abre en el primer proveedor al que se le debe, nunca en "Sin proveedor"', (tester) async {
      await abrir(tester);
      expect(find.byKey(const Key('pagar_fila_$_placer')), findsNothing);
      expect(tester.widget<ChoiceChip>(find.byKey(Key('pagar_proveedor_${cervezas.id}'))).selected, isTrue, reason: 'el primero por nombre');
    });

    testWidgets('lo que no tiene precio de lista no se puede tildar', (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(Key('pagar_proveedor_${cervezas.id}')));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byKey(const Key('pagar_tilde_$_corona'))).onChanged, isNull);
      expect(find.text('Falta el precio de lista'), findsOneWidget);
      expect(find.text('sin precio de lista en 1 fiesta'), findsOneWidget, reason: 'Heineken: se paga lo de ROTONDA');
    });

    testWidgets('si al bajar aparece que otra PC ya pagó, no paga dos veces: lo dice', (tester) async {
      await abrir(tester, bajar: () async {
        // Otra PC le pagó la coca de ROTONDA a GASEOSAS mientras tanto.
        prueba.barra.pagosGuardados.add(PagoAProveedor.pago(
          numero: 7,
          proveedor: gaseosas,
          medio: 'Efectivo',
          renglones: const [
            RenglonDelPago(
              eventoId: _rotonda,
              fiesta: 'ROTONDA',
              productoId: _coca,
              producto: 'COCA-COLA 600',
              cantidad: 100,
              precioLista: 2100,
              centavos: 21000000,
            ),
          ],
          egresoId: 'a0000000-0000-4000-8000-000000000009',
          ahora: ahora,
        ));
        return true;
      });
      await tester.tap(find.byKey(Key('pagar_proveedor_${gaseosas.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pagar_todos')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pagar_registrar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pagar_confirmar')), findsNothing);
      expect(pagos.hechos, isEmpty);
      expect(tester.widget<Text>(find.byKey(const Key('pagar_dicho'))).data, contains('Cambió lo que se le debe'));
    });

    testWidgets('sin modo jefe no se paga', (tester) async {
      await abrir(tester, esJefe: false);
      expect(tester.widget<FilledButton>(find.byKey(const Key('pagar_registrar'))).onPressed, isNull);
    });

    testWidgets('en un celular, sin desbordes', (tester) async {
      await abrir(tester, tamano: const Size(390, 844));
      expect(tester.takeException(), isNull);
    });
  });

  test('ningún papel ni pantalla de la cajera nombra a un proveedor', () {
    final prohibidas = RegExp(r'ProveedorBarra|proveedoresDeLaBarraProvider|pagosAProveedores|ProveedoresDeLaBarra');
    for (final carpeta in ['impresion', 'widgets', 'repositor', 'pagina']) {
      for (final f in Directory('lib/features/barra/$carpeta').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final texto = f.readAsStringSync();
        if (f.path.replaceAll(r'\', '/').endsWith('pagina/barra_de_la_pagina.dart')) {
          // La página del iPhone cumple la interfaz sin tener nada: ninguno, siempre.
          expect(texto, contains('Future<List<ProveedorBarra>> proveedores() async => const [];'));
          expect(texto, contains('Future<List<PagoAProveedor>> pagosAProveedores() async => const [];'));
          continue;
        }
        expect(prohibidas.hasMatch(texto), isFalse, reason: f.path);
      }
    }
  });
}

class _PagosEnMemoria implements PagosAProveedores {
  _PagosEnMemoria(this.barra);
  final BarraEnMemoria barra;
  final hechos = <PagoAProveedor>[];
  final comprobantes = <PagoAProveedor>[];

  @override
  Future<PagoAProveedor> pagar({
    required ProveedorBarra proveedor,
    required List<RenglonDelPago> renglones,
    required String medio,
    String? referencia,
    required String quien,
  }) async {
    final p = PagoAProveedor.pago(
      numero: barra.pagosGuardados.length + 1,
      proveedor: proveedor,
      medio: medio,
      referencia: referencia,
      renglones: renglones,
      egresoId: 'a0000000-0000-4000-8000-00000000000${hechos.length + 1}',
      ahora: DateTime.utc(2026, 12, 9),
    );
    hechos.add(p);
    barra.pagosGuardados.add(p);
    return p;
  }

  @override
  Future<PagoAProveedor> anular(PagoAProveedor pago, {required String motivo, required String quien}) async {
    final a = PagoAProveedor.anulacion(pago: pago, motivo: motivo, ahora: DateTime.utc(2026, 12, 9));
    barra.pagosGuardados.add(a);
    return a;
  }
}
