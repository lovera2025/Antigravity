import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/cierre_de_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_providers.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/cierre_caja/cierre_caja_screen.dart';
import 'package:arguello_events/features/cierre_caja/providers/caja_de_entregas_provider.dart';
import 'package:arguello_events/features/cierre_caja/providers/entradas_del_dia_provider.dart';
import 'package:arguello_events/features/cierre_caja/services/sector_del_cierre.dart';
import 'package:arguello_events/features/cierre_caja/widgets/sector_barra.dart';
import 'package:arguello_events/features/cierre_caja/widgets/sector_entradas.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart'
    hide MedioBarra;
import 'package:arguello_events/features/entradas/pdf/cierre_caja_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/cierre_en_memoria.dart';
import 'helpers/entradas_en_memoria.dart';
import 'helpers/noche_de_barra.dart';

/// El cierre de caja por sector (6.4.0, decidido el 5-nov): COBROS · BARRA · ENTRADAS
/// arriba, en modo jefe. BARRA va por fiesta, una línea por caja, solo para mirar; la
/// plata de cada sector no se mezcla.
void main() {
  late BarraEnPrueba prueba;
  late Evento pinaroli, rotonda;
  late CajaBarra marta, lucas;
  final hoy = DateTime(2026, 12, 5, 11); // la mañana siguiente a PINAROLI

  RenglonVenta renglon(ProductoBarra p, double precio, int cantidad) =>
      RenglonVenta(productoId: p.id, nombre: p.nombre, precio: precio, cantidad: cantidad);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prueba = BarraEnPrueba();
    pinaroli = fiestaDePrueba(BarraEnPrueba.id(1), 'TÉCNICA PINAROLI', DateTime(2026, 12, 4, 22));
    rotonda = fiestaDePrueba(BarraEnPrueba.id(2), 'ROTONDA', DateTime(2026, 12, 12, 22));
    prueba.eventos.addAll([pinaroli, rotonda]);
    final b = prueba.barra;
    final fernet = b.producto('Fernet con Coca');
    final silla = b.producto('Silla extra');
    b.precio(pinaroli.id, fernet, 6000);
    b.precio(pinaroli.id, silla, 8000);
    marta = await b.abrirCaja(
      eventoId: pinaroli.id,
      operadorId: 'm',
      operadorNombre: 'Marta',
      numeroCaja: 1,
      cambioInicial: 20000,
    );
    await b.vender(
      caja: marta,
      renglones: [renglon(fernet, 6000, 3)],
      medio: MedioBarra.efectivo,
      efectivo: 18000,
      quien: 'Marta',
    );
    await b.vender(
      caja: marta,
      renglones: [renglon(silla, 8000, 2)],
      medio: MedioBarra.mixto,
      efectivo: 6000,
      transferencia: 10000,
      quien: 'Marta',
    );
    lucas = await b.abrirCaja(
      eventoId: pinaroli.id,
      operadorId: 'l',
      operadorNombre: 'Lucas',
      numeroCaja: 2,
      cambioInicial: 10000,
    );
    await b.vender(
      caja: lucas,
      renglones: [renglon(fernet, 6000, 4)],
      medio: MedioBarra.efectivo,
      efectivo: 24000,
      quien: 'Lucas',
    );
    lucas = await b.cerrarCaja(lucas, efectivoContado: 33500, diferencia: -500, quien: 'Lucas');
  });

  group('lo que decide', () {
    test('sin modo jefe, solo Cobros; con modo jefe, los tres', () {
      expect(sectoresDelCierre(modoJefe: false), [SectorDelCierre.cobros]);
      expect(
        sectoresDelCierre(modoJefe: true),
        [SectorDelCierre.cobros, SectorDelCierre.barra, SectorDelCierre.entradas],
      );
      expect([for (final s in SectorDelCierre.values) s.nombre], ['COBROS', 'BARRA', 'ENTRADAS']);
    });

    test('el resumen suma las sillas y el cambio de todas las cajas', () async {
      final b = prueba.barra;
      final r = ResumenDeCajas.de(
        cajas: await b.cajas(pinaroli.id),
        ventas: await b.ventas(pinaroli.id),
        anulaciones: await b.anulaciones(pinaroli.id),
      );
      expect(r.sillas, 2);
      expect(r.cambio, 30000);
      expect(r.mixtos, 1);
    });
  });

  Future<void> abrir(WidgetTester tester, {Size tamano = const Size(1100, 900)}) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...prueba.reemplazos,
        barraDelJefeProvider.overrideWithValue(prueba.barra),
        relojDelJefeProvider.overrideWithValue(() => hoy),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: SectorBarraDelCierre(isDark: false))),
      ),
    ));
    await tester.pumpAndSettle();
  }

  String texto(WidgetTester tester, String clave) =>
      tester.widget<Text>(find.byKey(Key(clave))).data!;

  testWidgets('BARRA: la fiesta de anoche, una línea por caja, los totales y las sillas',
      (tester) async {
    await abrir(tester);
    expect(texto(tester, 'cierre_barra_fiesta'), 'TÉCNICA PINAROLI');
    expect(find.text('viernes 4 de diciembre · anoche'), findsOneWidget,
        reason: 'la de anoche sigue al otro día');
    expect(texto(tester, 'cierre_barra_caja_${marta.id}'), 'Caja 1 · Marta · abierta');
    expect(texto(tester, 'cierre_barra_caja_${lucas.id}'), 'Caja 2 · Lucas');
    expect(find.text(r'$ 20.000'), findsOneWidget, reason: 'el cambio de Marta');
    expect(find.text(r'Faltan $ 500'), findsNWidgets(2), reason: 'la caja y el total');
    expect(find.byKey(const Key('cierre_barra_total')), findsOneWidget);
    expect(find.text(r'$ 30.000'), findsOneWidget, reason: 'el cambio de las dos');
    expect(find.text('2 vendidas'), findsOneWidget, reason: 'las sillas');
    expect(find.text(r'$ 58.000'), findsOneWidget, reason: 'lo vendido');
    expect(tester.takeException(), isNull);
  });

  testWidgets('CAMBIAR DE FIESTA: otra fiesta sin cajas lo dice', (tester) async {
    await abrir(tester);
    await tester.tap(find.byKey(const Key('cierre_barra_cambiar_fiesta')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('jefe_fiesta_${rotonda.id}')));
    await tester.pumpAndSettle();
    expect(texto(tester, 'cierre_barra_fiesta'), 'ROTONDA');
    expect(find.byKey(const Key('cierre_barra_sin_cajas')), findsOneWidget);
  });

  testWidgets('en un celular no se desborda: la tabla se desliza de costado', (tester) async {
    await abrir(tester, tamano: const Size(360, 740));
    expect(tester.takeException(), isNull);
  });

  // ENTRADAS (6.9.10): por día, como COBROS: las cajas de ese día, de todas las
  // fiestas, cada una con lo suyo en bloques, y el total del día.
  group('ENTRADAS', () {
    /// El día de las ventas de [EntradasEnMemoria] (su reloj arranca el 20-nov
    /// a las 12 de Argentina).
    final dia20 = DateTime(2026, 11, 20);

    Future<void> abrirEntradas(
      WidgetTester tester,
      EntradasEnMemoria entradas, {
      Size tamano = const Size(1100, 900),
      bool enLaWeb = false,
      List<DatosDelCierreDeEntradas>? papeles,
      DateTime? dia,
    }) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...prueba.reemplazos,
          // PAPEL DEL CIERRE: se anota, no se abre.
          abrirCierreDeEntradasProvider.overrideWithValue((datos, {context}) async {
            papeles?.add(datos);
          }),
          // En la web no hay base del equipo: la pantalla no la tiene que leer.
          if (!enLaWeb) ...entradas.reemplazos,
          if (enLaWeb) entradasEnEsteEquipoProvider.overrideWithValue(false),
          barraDelJefeProvider.overrideWithValue(prueba.barra),
          relojDelJefeProvider.overrideWithValue(() => hoy),
          // La caja de entregas, vacía, y las fiestas: sin esto leería la base.
          cajaDeEntregasDeLaFiestaProvider.overrideWith((ref, id) async => cajaDeEntregasVacia),
          fiestasDeEntradasDelDiaProvider.overrideWith((ref) async => [pinaroli, rotonda]),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SectorEntradasDelCierre(isDark: false, diaDelCierre: dia ?? dia20),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    RenglonEntradas sueltas(int n, {double descuento = 0}) => RenglonEntradas.suelta(
          nombre: 'Entrada',
          precioLista: 10000,
          descuentoPct: descuento,
          cantidad: n,
        );

    /// Carla, abierta: $ 5.000 de cambio, 2 en efectivo y 1 con el 50 % a mano por
    /// transferencia. Maxi, cerrada con $ 500 de menos: 3 en efectivo, una venta
    /// anulada antes de cerrar y otra después.
    Future<(CajaEntradas, CajaEntradas)> dosCajas(EntradasEnMemoria e) async {
      e.conPrecio(pinaroli.id);
      final carla = await e.abrirCaja(
          eventoId: pinaroli.id, operadorId: 'carla', operadorNombre: 'Carla', cambioInicial: 5000);
      final maxi = await e.abrirCaja(
          eventoId: pinaroli.id, operadorId: 'maxi', operadorNombre: 'Maxi', cambioInicial: 2000);
      await e.vender(
          caja: carla, compradorNombre: 'A', renglones: [sueltas(2)],
          medio: MedioBarra.efectivo, efectivo: 20000, quien: 'Carla');
      await e.vender(
          caja: carla, compradorNombre: 'B', renglones: [sueltas(1, descuento: 50)],
          medio: MedioBarra.transferencia, transferencia: 5000, quien: 'Carla');
      await e.vender(
          caja: maxi, compradorNombre: 'C', renglones: [sueltas(3)],
          medio: MedioBarra.efectivo, efectivo: 30000, quien: 'Maxi');
      final antes = await e.vender(
          caja: maxi, compradorNombre: 'D', renglones: [sueltas(1)],
          medio: MedioBarra.efectivo, efectivo: 10000, quien: 'Maxi');
      final despues = await e.vender(
          caja: maxi, compradorNombre: 'E', renglones: [sueltas(1)],
          medio: MedioBarra.efectivo, efectivo: 10000, quien: 'Maxi');
      await e.anular(antes, motivo: 'error', devueltas: true, quien: 'Jefe');
      // Tenía que haber 2.000 + 30.000 + 10.000 = 42.000; contó 41.500.
      final cerrada = await e.cerrarCaja(maxi,
          efectivoContado: 41500, diferencia: -500, quien: 'Maxi');
      e.adelantar(const Duration(hours: 3));
      await e.anular(despues, motivo: 'pagó dos veces', devueltas: true, quien: 'Jefe');
      return (carla, cerrada);
    }

    testWidgets('un día sin ventas ni entregas lo dice', (tester) async {
      await abrirEntradas(tester, EntradasEnMemoria()..conPrecio(pinaroli.id));
      expect(texto(tester, 'cierre_entradas_titulo'), 'Entradas del 20/11/2026');
      expect(texto(tester, 'cierre_entradas_sin_nada'),
          'Ese día no se vendió ni se entregó ninguna entrada.');
    });

    testWidgets('el día: cada caja con su fiesta, sus bloques y lo contado; el total y lo '
        'anulado después', (tester) async {
      final e = EntradasEnMemoria();
      final (carla, maxi) = await dosCajas(e);
      await abrirEntradas(tester, e);
      expect(find.byKey(Key('cierre_entradas_caja_${carla.id}')), findsOneWidget);
      expect(find.byKey(Key('cierre_entradas_caja_${maxi.id}')), findsOneWidget);
      expect(find.text('Caja de Carla'), findsOneWidget);
      expect(find.textContaining('TÉCNICA PINAROLI · abrió'), findsNWidgets(2));
      expect(texto(tester, 'cierre_entradas_diferencia_${maxi.id}'),
          r'Contó $ 41.500 · Faltan $ 500');
      expect(find.byKey(Key('cierre_entradas_diferencia_${carla.id}')), findsNothing,
          reason: 'la de Carla sigue abierta');
      // Lo vendido del día: 20.000 + 5.000 + 30.000, sin las dos anuladas.
      expect(texto(tester, 'cierre_entradas_vendido'), r'$ 55.000');
      expect(find.byKey(const Key('cierre_entradas_total')), findsOneWidget);
      expect(find.textContaining('Anulado después del cierre'), findsOneWidget);
      expect(find.text('2 cajas'), findsOneWidget);
      // Debajo de las cajas, la caja de entregas de esa fiesta (20-nov-2026):
      // una rotura a propósito mostró que nadie miraba que siguiera ahí.
      expect(find.byKey(const Key('cierre_entregas')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Revisión del 30-nov: lo escrito en este equipo no baja de ningún lado;
    // quien vende avisa (`avisarQueCambioLaVenta`) y ENTRADAS se relee.
    testWidgets('una venta hecha en este equipo aparece al avisar, sin esperar una bajada',
        (tester) async {
      final e = EntradasEnMemoria();
      final (carla, _) = await dosCajas(e);
      await abrirEntradas(tester, e);
      expect(texto(tester, 'cierre_entradas_vendido'), r'$ 55.000');
      await e.vender(
          caja: carla, compradorNombre: 'F', renglones: [sueltas(1)],
          medio: MedioBarra.efectivo, efectivo: 10000, quien: 'Carla');
      final ref = ProviderScope.containerOf(tester.element(find.byType(SectorEntradasDelCierre)));
      ref.invalidate(cajasDeEntradasDeLaFiestaProvider(pinaroli.id));
      await tester.pumpAndSettle();
      expect(texto(tester, 'cierre_entradas_vendido'), r'$ 65.000');
    });

    testWidgets('otro día: esas cajas no aparecen', (tester) async {
      final e = EntradasEnMemoria();
      await dosCajas(e);
      await abrirEntradas(tester, e, dia: DateTime(2026, 11, 21));
      expect(find.byKey(const Key('cierre_entradas_sin_nada')), findsOneWidget);
    });

    testWidgets('PAPEL DEL CIERRE: solo en la caja cerrada; se elige qué va y se abre la hoja '
        'de la caja entera', (tester) async {
      final e = EntradasEnMemoria();
      final (carla, maxi) = await dosCajas(e);
      e.escrituras = 0;
      final papeles = <DatosDelCierreDeEntradas>[];
      await abrirEntradas(tester, e, papeles: papeles);
      expect(find.byKey(Key('cierre_entradas_papel_${carla.id}')), findsNothing,
          reason: 'la caja abierta todavía no tiene cierre');
      await tester.ensureVisible(find.byKey(Key('cierre_entradas_papel_${maxi.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('cierre_entradas_papel_${maxi.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('papel_imprimir')));
      await tester.pumpAndSettle();
      final papel = papeles.single;
      expect(papel.caja.id, maxi.id);
      expect(papel.caja.efectivoContado, 41500);
      expect(papel.caja.diferencia, -500);
      expect(papel.bloques.entradasVendidas, 3, reason: 'solo lo de su caja, sin las anuladas');
      expect(papel.conDetalle, isTrue);
      expect(papel.fiesta, 'TÉCNICA PINAROLI');
      expect(e.escrituras, 0, reason: 'el papel no escribe nada');
    });

    testWidgets('la caja de otra fiesta del mismo día también está', (tester) async {
      final e = EntradasEnMemoria();
      await dosCajas(e);
      e.conPrecio(rotonda.id);
      final otra = await e.abrirCaja(
          eventoId: rotonda.id, operadorId: 'juan', operadorNombre: 'Juan', cambioInicial: 0);
      await e.vender(
          caja: otra, compradorNombre: 'F', renglones: [sueltas(1)],
          medio: MedioBarra.efectivo, efectivo: 10000, quien: 'Juan');
      await abrirEntradas(tester, e);
      expect(find.byKey(Key('cierre_entradas_caja_${otra.id}')), findsOneWidget);
      expect(find.textContaining('ROTONDA · abrió'), findsOneWidget);
      expect(texto(tester, 'cierre_entradas_vendido'), r'$ 65.000');
    });

    testWidgets('en la web no puede abrir la base del equipo: lo dice', (tester) async {
      final e = EntradasEnMemoria();
      await dosCajas(e);
      await abrirEntradas(tester, e, enLaWeb: true);
      expect(texto(tester, 'cierre_entradas_web'), kEntradasDesdeLaPc);
      expect(find.byKey(const Key('cierre_entradas_total')), findsNothing);
    });

    testWidgets('en un celular no se desborda', (tester) async {
      final e = EntradasEnMemoria();
      await dosCajas(e);
      await abrirEntradas(tester, e, tamano: const Size(360, 740));
      expect(tester.takeException(), isNull);
    });
  });

  group('la pantalla de verdad', () {
    Future<void> abrirCierre(WidgetTester tester, {required bool modoJefe}) async {
      tester.view.physicalSize = const Size(1100, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final noche = await tester.runAsync(() => nocheDeBarra(fotos: false));
      await tester.pumpWidget(ProviderScope(
        overrides: reemplazosDelCierre(noche!, modoJefe: modoJefe),
        child: const MaterialApp(home: CierreCajaScreen()),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('sin modo jefe, el cierre de siempre, sin las pestañas', (tester) async {
      await abrirCierre(tester, modoJefe: false);
      expect(find.byKey(const Key('cierre_sector')), findsNothing);
      expect(find.text('REGISTRAR RETIRO'), findsOneWidget);
    });

    testWidgets('en modo jefe: COBROS como siempre, BARRA con sus cajas y sin REGISTRAR '
        'RETIRO, ENTRADAS con su fiesta, y vuelve a COBROS', (tester) async {
      await abrirCierre(tester, modoJefe: true);
      expect(find.byKey(const Key('cierre_sector')), findsOneWidget);
      expect(find.text('REGISTRAR RETIRO'), findsOneWidget);
      expect(find.text('MOVIMIENTOS DEL DÍA'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cierre_sector_barra')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cierre_barra_fiesta')), findsOneWidget);
      expect(find.byKey(const Key('cierre_barra_total')), findsOneWidget);
      expect(find.text('REGISTRAR RETIRO'), findsNothing, reason: 'el retiro es de Cobros');
      expect(find.text('MOVIMIENTOS DEL DÍA'), findsNothing);

      await tester.tap(find.byKey(const Key('cierre_sector_entradas')));
      await tester.pumpAndSettle();
      // Por día, como COBROS (6.9.10).
      expect(find.byKey(const Key('cierre_entradas_titulo')), findsOneWidget);
      expect(find.byKey(const Key('cierre_entradas_sin_nada')), findsOneWidget);
      expect(find.text('REGISTRAR RETIRO'), findsNothing);

      await tester.tap(find.byKey(const Key('cierre_sector_cobros')));
      await tester.pumpAndSettle();
      expect(find.text('REGISTRAR RETIRO'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('la pantalla del cierre: el selector solo en modo jefe, y los movimientos y la barra '
      'de abajo (REGISTRAR RETIRO, PDF) solo en COBROS', () {
    final f = File('lib/features/cierre_caja/cierre_caja_screen.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    expect(f, contains('final sectores = sectoresDelCierre(modoJefe: modoJefe);'));
    expect(f, contains('if (sectores.length > 1) ...['));
    expect(f, contains('bottomNavigationBar: esCobros ? _bottomBar(context, state, isDark) : null,'));
    final i = f.indexOf('if (esCobros) ...[');
    expect(i, greaterThanOrEqualTo(0));
    expect(f.indexOf("'MOVIMIENTOS SIN SESIÓN'"), greaterThan(i));
    expect(f.indexOf('_movimientoTile(context, m, isDark, muted)'), greaterThan(i));
    // La plata de la barra no entra en las cuentas de Cobros.
    for (final ruta in [
      'lib/features/cierre_caja/providers/cierre_caja_provider.dart',
      'lib/features/cierre_caja/services/datos_cierre_sesion.dart',
    ]) {
      expect(File(ruta).readAsStringSync(), isNot(contains('barra')), reason: ruta);
    }
  });
}
