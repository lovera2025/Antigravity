// Cerrar la caja de entradas como la caja de cobros (6.9.10, pedido del usuario
// el 30-nov-2026: "como el cierre de cobros, tal cual"): CERRAR CAJA en VENDER,
// el cartel con lo de la sesión en bloques, "tiene que haber" con lo contado
// (opcional) y la nota, y la hoja A4 del cierre que se abre sola. Montada de
// verdad, con la venta en memoria. Y la hoja A4: entera, detallada y que se
// adapta a cuánto hay.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/cierre_caja/providers/caja_de_entregas_provider.dart';
import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/entradas/cuentas/cierre_por_bloques.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/pdf/cierre_caja_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/widgets/abrir_caja_entradas_dialog.dart';
import 'package:arguello_events/features/entradas/widgets/cerrar_caja_entradas_screen.dart';
import 'package:arguello_events/features/entradas/widgets/vender_entradas_screen.dart';
import 'package:arguello_events/features/eventos/services/caja_de_entregas.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';

import 'helpers/cierre_en_memoria.dart' show cajaDeEntregasVacia;
import 'helpers/entradas_en_memoria.dart';
import 'helpers/entrega_en_memoria.dart';
import 'helpers/leer_pdf.dart';

class _Montada {
  final EntregaEnMemoria e;
  final EntradasEnMemoria entradas;
  final CajaEntradas caja;
  final List<DatosDelCierreDeEntradas> papeles;
  final ProviderContainer c;
  _Montada(this.e, this.entradas, this.caja, this.papeles, this.c);

  CajaEntradas get guardada => entradas.listaCajas.single;
}

/// Una caja que tarda en cerrar hasta que la prueba la suelta ([freno]).
class _CierreQueTarda extends EntradasEnMemoria {
  final freno = Completer<void>();

  @override
  Future<CajaEntradas> cerrarCaja(
    CajaEntradas caja, {
    double? efectivoContado,
    double? diferencia,
    String? nota,
    required String quien,
  }) async {
    await freno.future;
    return super.cerrarCaja(
      caja,
      efectivoContado: efectivoContado,
      diferencia: diferencia,
      nota: nota,
      quien: quien,
    );
  }
}

/// La caja de Carla, con $ 5.000 de cambio y tres ventas de afuera: 2 en
/// efectivo ($ 20.000), 1 por transferencia ($ 10.000) y 1 en efectivo anulada
/// ($ 10.000). Tiene que haber $ 25.000 de efectivo.
Future<CajaEntradas> _unaNoche(EntradasEnMemoria entradas, String operadorId) async {
  final caja = await entradas.abrirCaja(
    eventoId: idFiestaEntrega,
    operadorId: operadorId,
    operadorNombre: 'Carla',
    cambioInicial: 5000,
  );
  RenglonEntradas sueltas(int n) =>
      RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: n);
  await entradas.vender(
    caja: caja,
    compradorNombre: 'PEREZ, MARTA',
    renglones: [sueltas(2)],
    medio: MedioBarra.efectivo,
    efectivo: 20000,
    numeros: '301-302',
    quien: 'Carla',
  );
  await entradas.vender(
    caja: caja,
    compradorNombre: 'GOMEZ, LUIS',
    renglones: [sueltas(1)],
    medio: MedioBarra.transferencia,
    transferencia: 10000,
    quien: 'Carla',
  );
  final sosa = await entradas.vender(
    caja: caja,
    compradorNombre: 'SOSA, DIEGO',
    renglones: [sueltas(1)],
    medio: MedioBarra.efectivo,
    efectivo: 10000,
    quien: 'Carla',
  );
  await entradas.anular(sosa, motivo: 'se cargó dos veces', devueltas: true, quien: 'Jefe');
  entradas.escrituras = 0;
  return caja;
}

/// Entra Carla con "Vende entradas" ([vende] false: sin el permiso). Con
/// [directo] se monta la pantalla de cerrar sola, con [caja]; si no, VENDER, y
/// se toca CERRAR CAJA. [entregas]: lo sin cargo de la fiesta.
Future<_Montada> _montar(
  WidgetTester tester, {
  bool vende = true,
  bool directo = false,
  CajaEntradas Function(CajaEntradas)? caja,
  EntradasEnMemoria? entradas,
  bool fallaElPapel = false,
  Completer<void>? papelQueTarda,
  CajaDeEntregas Function(EntregaEnMemoria e, CajaEntradas caja)? entregas,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1100, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final e = EntregaEnMemoria();
  final memoria = (entradas ?? EntradasEnMemoria())..conPrecio(idFiestaEntrega);
  final papeles = <DatosDelCierreDeEntradas>[];
  final carla = e.operador();
  var laCaja = await _unaNoche(memoria, carla.id);
  if (caja != null) {
    laCaja = caja(laCaja);
    memoria.listaCajas[0] = laCaja;
  }
  final sinCargo = entregas?.call(e, laCaja) ?? cajaDeEntregasVacia;
  final c = ProviderContainer(overrides: [
    ...e.reemplazos(jefe: false),
    ...memoria.reemplazos,
    cajaDeEntregasDeLaFiestaProvider.overrideWith((ref, id) async => sinCargo),
    abrirCierreDeEntradasProvider.overrideWithValue((datos, {context}) async {
      if (fallaElPapel) throw StateError('sin impresora (prueba)');
      if (papelQueTarda != null) await papelQueTarda.future;
      papeles.add(datos);
    }),
  ]);
  addTearDown(c.dispose);
  await c.read(appRoleProvider.notifier).entrarComoEntradas(
        carla,
        PermisosEfectivos(entradas: true, vendeEntradas: vende),
      );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => directo
                      ? CerrarCajaEntradasScreen(caja: laCaja, evento: fiestaDeLaEntrega)
                      : VenderEntradasScreen(evento: fiestaDeLaEntrega),
                ),
              ),
              child: const Text('ir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('ir'));
  await tester.pumpAndSettle();
  if (!directo) {
    await tester.tap(find.byKey(const Key('vender_cerrar')));
    await tester.pumpAndSettle();
  }
  return _Montada(e, memoria, laCaja, papeles, c);
}

String _texto(WidgetTester tester, String clave) =>
    tester.widget<Text>(find.byKey(Key(clave))).data!;

/// Del cartel al arqueo, con [monto] contado (null: sin contar), y CERRAR CAJA.
Future<void> _cerrar(WidgetTester tester, {String? monto, String? nota}) async {
  await tester.tap(find.byKey(const Key('cierre_si_cerrar')));
  await tester.pumpAndSettle();
  if (monto != null) {
    await tester.enterText(find.byKey(const Key('cierre_contado')), monto);
    await tester.pump();
  }
  if (nota != null) {
    await tester.enterText(find.byKey(const Key('cierre_nota')), nota);
    await tester.pump();
  }
  await tester.ensureVisible(find.byKey(const Key('cierre_confirmar')));
  await tester.tap(find.byKey(const Key('cierre_confirmar')));
  await tester.pumpAndSettle();
}

void main() {
  // Para leer las letras de la app (Outfit) y el logo de los assets.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CERRAR CAJA, desde VENDER, como cobros', () {
    testWidgets('el cartel muestra lo de la sesión en bloques y sus totales antes de contar '
        '(ya no a ciegas), y no cierra nada', (tester) async {
      final m = await _montar(tester);
      expect(find.byType(CerrarCajaEntradasScreen), findsOneWidget);
      expect(find.text('Revisá los totales antes de confirmar.'), findsOneWidget);
      expect(find.byKey(const Key('bloque_deAfuera')), findsOneWidget);
      expect(find.byKey(const Key('bloque_sin_cargo')), findsOneWidget);
      expect(_texto(tester, 'cierre_efectivo'), r'$ 20.000');
      expect(_texto(tester, 'cierre_vendido'), r'$ 30.000');
      expect(find.byKey(const Key('bloque_anuladas')), findsOneWidget);
      expect(m.guardada.abierta, isTrue);
    });

    testWidgets('SÍ, CERRAR CAJA: "tiene que haber", lo contado con su diferencia, y al '
        'cerrar se abre sola la hoja A4 entera', (tester) async {
      final m = await _montar(tester);
      await tester.tap(find.byKey(const Key('cierre_si_cerrar')));
      await tester.pumpAndSettle();
      expect(_texto(tester, 'cierre_tiene_que_haber'), r'$ 25.000');
      await tester.enterText(find.byKey(const Key('cierre_contado')), '24500');
      await tester.pump();
      expect(_texto(tester, 'cierre_diferencia_previa'), r'Faltan $ 500');
      await tester.enterText(find.byKey(const Key('cierre_nota')), 'un billete roto');
      await tester.ensureVisible(find.byKey(const Key('cierre_confirmar')));
      await tester.tap(find.byKey(const Key('cierre_confirmar')));
      await tester.pumpAndSettle();

      final caja = m.guardada;
      expect(caja.abierta, isFalse);
      expect(caja.efectivoContado, 24500);
      expect(caja.diferencia, -500);
      expect(caja.notaCierre, 'un billete roto');
      expect(_texto(tester, 'cierre_esperado'), r'$ 25.000');
      expect(_texto(tester, 'cierre_contaste'), r'$ 24.500');
      expect(_texto(tester, 'cierre_diferencia'), r'Faltan $ 500');
      // Como la hoja de cierre de cobros: se abre sola, entera.
      final hoja = m.papeles.single;
      expect(hoja.caja.diferencia, -500);
      expect(hoja.conDetalle, isTrue);
      expect(hoja.filtro, FiltroDelCierre.todo);
      expect(hoja.bloques.tieneQueHaber, 25000);
      expect(hoja.fiesta, 'PUERTO VIEJO');

      // LISTO: se va el cierre y también VENDER.
      await tester.tap(find.byKey(const Key('cierre_listo')));
      await tester.pumpAndSettle();
      expect(find.byType(CerrarCajaEntradasScreen), findsNothing);
      expect(find.byType(VenderEntradasScreen), findsNothing);
      expect(find.text('ir'), findsOneWidget);
    });

    testWidgets('lo contado es opcional, como el arqueo de cobros: sin contar dice "Sin contar"',
        (tester) async {
      final m = await _montar(tester);
      await _cerrar(tester);
      expect(m.guardada.abierta, isFalse);
      expect(m.guardada.efectivoContado, isNull);
      expect(m.guardada.diferencia, isNull);
      expect(_texto(tester, 'cierre_diferencia'), 'Sin contar');
      expect(_texto(tester, 'cierre_contaste'), 'Sin contar');
      expect(m.papeles, hasLength(1));
    });

    testWidgets('justo: lo dice así', (tester) async {
      await _montar(tester);
      await _cerrar(tester, monto: '25000');
      expect(_texto(tester, 'cierre_diferencia'), 'Justo, sin diferencia');
    });

    testWidgets('VOLVER vuelve al cartel y VOLVER A VENDER vuelve a VENDER: no cierran nada',
        (tester) async {
      final m = await _montar(tester);
      await tester.tap(find.byKey(const Key('cierre_si_cerrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cierre_atras')));
      await tester.pumpAndSettle();
      expect(find.text('Revisá los totales antes de confirmar.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cierre_volver')));
      await tester.pumpAndSettle();
      expect(find.byType(CerrarCajaEntradasScreen), findsNothing);
      expect(find.byType(VenderEntradasScreen), findsOneWidget);
      expect(m.guardada.abierta, isTrue);
      expect(m.entradas.escrituras, 0);
    });

    // Revisión del 15-nov: Atrás no sale mientras se cierra la caja ni mientras
    // sale la hoja; cerrada, Atrás es LISTO (VENDER se va).
    testWidgets('Atrás espera a que se cierre la caja y a que se abra la hoja; después es LISTO',
        (tester) async {
      final entradas = _CierreQueTarda();
      final papel = Completer<void>();
      final m = await _montar(tester, entradas: entradas, papelQueTarda: papel);
      await _cerrar(tester, monto: '25000');

      // 1. Cerrando: Atrás no sale y la caja sigue abierta.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CerrarCajaEntradasScreen), findsOneWidget);
      expect(m.guardada.abierta, isTrue);

      // 2. Cerrada; mientras se abre la hoja, Atrás tampoco sale.
      entradas.freno.complete();
      await tester.pumpAndSettle();
      expect(m.guardada.abierta, isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CerrarCajaEntradasScreen), findsOneWidget);

      // 3. Se abrió la hoja: Atrás es LISTO, y se van el cierre y VENDER.
      papel.complete();
      await tester.pumpAndSettle();
      expect(m.papeles, hasLength(1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CerrarCajaEntradasScreen), findsNothing);
      expect(find.byType(VenderEntradasScreen), findsNothing);
      expect(find.text('ir'), findsOneWidget);
    });

    testWidgets('si la hoja no abre, la caja queda cerrada y lo dice', (tester) async {
      final m = await _montar(tester, fallaElPapel: true);
      await _cerrar(tester, monto: '25000');
      expect(m.guardada.abierta, isFalse);
      expect(_texto(tester, 'cierre_aviso'), contains('IMPRIMIR EL CIERRE'));
    });

    testWidgets('si la base no anda, lo dice y la caja queda abierta', (tester) async {
      final m = await _montar(tester);
      m.entradas.falla = true;
      await _cerrar(tester, monto: '25000');
      expect(m.guardada.abierta, isTrue);
      expect(_texto(tester, 'cierre_aviso'), 'No se pudo cerrar la caja. Probá de nuevo.');
      expect(m.papeles, isEmpty);
    });

    testWidgets('si baja algo con la caja ya cerrada, VENDER no pide abrir otra', (tester) async {
      final m = await _montar(tester);
      await _cerrar(tester, monto: '25000');
      m.e.motor.bajo.add({'entradas_ventas'});
      await tester.pumpAndSettle();
      expect(find.text('Abrir la caja de entradas'), findsNothing);
      expect(find.byKey(const Key('cierre_diferencia')), findsOneWidget);
    });

    testWidgets('lo sin cargo que entregó quien abrió la caja, mientras estuvo abierta, entra '
        'en el cartel; lo de otro, no', (tester) async {
      await _montar(
        tester,
        entregas: (e, caja) {
          final abrio = DateTime.parse(caja.abiertaAt);
          // Cada una a otra familia: dos entregas de la misma parte, a la misma
          // familia y en el mismo segundo, dejaban al azar cuál quedaba vigente
          // (la prueba fallaba a veces).
          EntregaEntradas entrega(String quien, int pulseras, String alumno) =>
              EntregaEntradas.entrega(
                contratoAlumnoId: alumno,
                eventoId: idFiestaEntrega,
                parte: ParteEntrega.pulseras,
                cantidad: pulseras,
                parentesco: ParentescoRetiro.madre,
                nombre: 'MADRE, UNA',
                escribioEnPlanilla: true,
                hechoPor: quien,
                deviceId: 'pc-1',
                ahora: abrio.add(const Duration(minutes: 5)),
              );
          return CajaDeEntregas.de(
            alumnos: e.contratos.alumnos,
            todos: e.contratos.alumnos,
            retiros: const {},
            renglones: [
              entrega('Carla', 3, EntregaEnMemoria.idLopez),
              entrega('Sofi', 2, EntregaEnMemoria.idPerez),
            ],
          );
        },
      );
      final sinCargo = tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('bloque_sin_cargo')),
        matching: find.textContaining('pulseras VIP'),
      ));
      expect(sinCargo.data, startsWith('3 pulseras VIP'));
    });
  });

  // Revisión del 30-nov: si la caja se cerró sola (al cambiar el día) mientras
  // se contaba, lo contado no quedó: se dice en rojo, no "Caja cerrada.".
  testWidgets('si la caja ya se había cerrado sola, avisa que lo contado no quedó', (tester) async {
    final m = await _montar(tester);
    await tester.tap(find.byKey(const Key('cierre_si_cerrar')));
    await tester.pumpAndSettle();
    // Mientras cuenta, se cierra sola (otro VENDER, otra pestaña).
    m.entradas.listaCajas[0] = m.entradas.listaCajas[0].cerradaSola(sello: DateTime.utc(2026, 11, 21, 2, 59, 59));
    await tester.enterText(find.byKey(const Key('cierre_contado')), '26000');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('cierre_confirmar')));
    await tester.tap(find.byKey(const Key('cierre_confirmar')));
    await tester.pumpAndSettle();
    final aviso = tester.widget<Text>(find.byKey(const Key('cierre_aviso'))).data!;
    expect(aviso, contains('ya estaba cerrada'));
    expect(aviso, contains('no quedó guardado'));
    expect(m.guardada.efectivoContado, isNull);
  });

  test('una nota en una caja que se cerró sola no le saca la marca', () {
    final sola = CajaEntradas.abrir(eventoId: idFiestaEntrega, ahora: DateTime.utc(2026, 11, 20, 15))
        .cerradaSola(sello: DateTime.utc(2026, 11, 21, 2, 59, 59));
    final conNota = sola.conNota('faltaban 500');
    expect(conNota.seCerroSola, isTrue);
    expect(conNota.notaCierre, '${CajaEntradas.kNotaSeCerroSola} · faltaban 500');
    expect(conNota.conNota(conNota.notaCierre).notaCierre, conNota.notaCierre,
        reason: 'no la repite');
    expect(sola.conNota(null).seCerroSola, isTrue);
  });

  group('la caja cerrada', () {
    testWidgets('solo se le agrega la nota: lo contado y la diferencia no cambian',
        (tester) async {
      final m = await _montar(tester);
      await _cerrar(tester, monto: '26000');
      expect(_texto(tester, 'cierre_diferencia'), r'Sobran $ 1.000');
      await tester.tap(find.byKey(const Key('cierre_anotar')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('motivo_texto')), 'sobró de un vuelto');
      await tester.pump();
      await tester.tap(find.byKey(const Key('nota_guardar')));
      await tester.pumpAndSettle();
      expect(m.guardada.notaCierre, 'sobró de un vuelto');
      expect(m.guardada.efectivoContado, 26000);
      expect(m.guardada.diferencia, 1000);
      expect(_texto(tester, 'cierre_nota_guardada'), 'Nota: sobró de un vuelto');
      expect(find.byKey(const Key('cierre_contado')), findsNothing);
    });

    testWidgets('una caja que llega cerrada va directo al cierre', (tester) async {
      await _montar(
        tester,
        directo: true,
        caja: (c) => c.cerrada(
          efectivoContado: 25000,
          diferencia: 0,
          ahora: DateTime.utc(2026, 11, 21, 3),
        ),
      );
      expect(find.byKey(const Key('cierre_contado')), findsNothing);
      expect(_texto(tester, 'cierre_diferencia'), 'Justo, sin diferencia');
      expect(_texto(tester, 'cierre_esperado'), r'$ 25.000');
    });

    testWidgets('una caja que se cerró sola lo dice', (tester) async {
      await _montar(
        tester,
        directo: true,
        caja: (c) => c.cerradaSola(sello: DateTime.utc(2026, 11, 21, 2, 59, 59)),
      );
      expect(_texto(tester, 'cierre_diferencia'), 'Se cerró sola al cambiar el día');
      expect(_texto(tester, 'cierre_contaste'), 'Sin contar');
    });

    testWidgets('IMPRIMIR EL CIERRE deja elegir: solo el resumen, y un solo bloque',
        (tester) async {
      final m = await _montar(tester);
      await _cerrar(tester, monto: '25000');
      expect(m.papeles, hasLength(1));
      await tester.tap(find.byKey(const Key('cierre_imprimir')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('papel_resumen')));
      await tester.tap(find.byKey(const Key('papel_filtro_deAfuera')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('papel_imprimir')));
      await tester.pumpAndSettle();
      expect(m.papeles, hasLength(2));
      expect(m.papeles.last.conDetalle, isFalse);
      expect(m.papeles.last.filtro, FiltroDelCierre.deAfuera);
    });
  });

  testWidgets('sin el permiso de vender la función frena igual: no cierra y lo dice',
      (tester) async {
    final m = await _montar(tester, vende: false, directo: true);
    await _cerrar(tester, monto: '25000');
    expect(m.guardada.abierta, isTrue);
    expect(m.entradas.escrituras, 0);
    expect(find.text(kSinPermisoParaVender), findsOneWidget);
  });

  group('la hoja A4 del cierre', () {
    Future<DatosDelCierreDeEntradas> datos({
      bool despues = false,
      int ventasDeMas = 0,
      bool conDetalle = true,
      FiltroDelCierre filtro = FiltroDelCierre.todo,
    }) async {
      final entradas = EntradasEnMemoria();
      final caja = await _unaNoche(entradas, 'carla');
      for (var i = 0; i < ventasDeMas; i++) {
        await entradas.vender(
          caja: caja,
          compradorNombre: 'COMPRADOR $i',
          renglones: [RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 1)],
          medio: MedioBarra.efectivo,
          efectivo: 10000,
          quien: 'Carla',
        );
      }
      final cerrada = await entradas.cerrarCaja(
        caja,
        efectivoContado: 24500 + 10000.0 * ventasDeMas,
        diferencia: -500,
        nota: 'faltó un billete',
        quien: 'Carla',
      );
      if (despues) {
        entradas.adelantar(const Duration(hours: 10));
        final perez = entradas.listaVentas.first;
        await entradas.anular(perez, motivo: 'pagó dos veces', devueltas: true, quien: 'Jefe');
      }
      return DatosDelCierreDeEntradas(
        caja: cerrada,
        bloques: CierrePorBloques.deLaCaja(cerrada, entradas.listaVentas, entradas.listaAnulaciones),
        fiesta: 'INSTITUTO SAN LORENZO',
        fechaFiesta: DateTime(2026, 12, 4),
        conDetalle: conDetalle,
        filtro: filtro,
      );
    }

    Set<String> palabras(List<int> bytes) => {
          for (final p in palabrasDelPdf(bytes as dynamic)) p.texto,
        };

    test('A4 entera: el resumen, el detalle, las anuladas y el efectivo paso a paso', () async {
      final bytes = await CierreCajaEntradasPdf.armar(await datos());
      expect(paginasDelPdf(bytes), 1);
      expect(altoDeLaHoja(bytes), closeTo(PdfPageFormat.a4.height, 0.5));
      final t = palabras(bytes);
      expect(t, containsAll(['RESUMEN', 'AFUERA', 'ANULADAS', 'EFECTIVO', 'PEREZ,', 'MARTA', 'SOSA,']));
      expect(t, containsAll(['Tenía', '25.000', 'Contado', '24.500', 'Diferencia', 'Faltan']));
      expect(t, containsAll(['301', 'al', '302']), reason: 'los números del talonario');
      expect(t, containsAll(['Hoja', '1', 'de']));
      // Sin lugar para firmas (pedido del usuario, 2-dic-2026).
      expect(t, isNot(contains('Firma')));
    });

    test('con muchas ventas sigue en otra hoja numerada, y nada se sale de la hoja', () async {
      final bytes = await CierreCajaEntradasPdf.armar(await datos(ventasDeMas: 120));
      expect(paginasDelPdf(bytes), greaterThan(1));
      final ancho = PdfPageFormat.a4.width;
      for (final p in palabrasDelPdf(bytes)) {
        expect(p.x, greaterThanOrEqualTo(0), reason: '"${p.texto}" empieza fuera de la hoja');
        expect(p.x + p.ancho, lessThanOrEqualTo(ancho + 0.5),
            reason: '"${p.texto}" termina fuera de la hoja');
      }
      expect(palabras(bytes), containsAll(['COMPRADOR', '119']));
    });

    test('solo el resumen: sin el detalle de cada venta', () async {
      final bytes = await CierreCajaEntradasPdf.armar(await datos(conDetalle: false));
      final t = palabras(bytes);
      expect(t, contains('RESUMEN'));
      expect(t, isNot(contains('MARTA')));
      expect(t, isNot(contains('ANULADAS')));
    });

    test('con un filtro, el resumen y solo ese bloque', () async {
      final bytes =
          await CierreCajaEntradasPdf.armar(await datos(filtro: FiltroDelCierre.bonificadas));
      final t = palabras(bytes);
      expect(t, contains('Bonificadas'));
      expect(t, isNot(contains('MARTA')), reason: 'lo de afuera no va');
    });

    test('lo anulado después del cierre va aparte, y el cierre no cambia', () async {
      final d = await datos(despues: true);
      expect(d.cuentas.hayAnuladoDespues, isTrue);
      expect(d.caja.diferencia, -500);
      final t = palabras(await CierreCajaEntradasPdf.armar(d));
      expect(t, containsAll(['después', 'corrige)']));
      // "Tenía que haber" es lo del momento de cerrar ($ 25.000, como la
      // pantalla), con el renglón de lo anulado después para que la cuenta
      // cierre (revisión del 30-nov: decía $ 5.000 y "Justo" se contradecía).
      expect(t, containsAll(['25.000', 'contar)', '20.000']));
    });

    test('con las letras de la app y el logo se arma sin error', () async {
      final fuentes = (await PdfService.fuentesOutfit())!;
      final logo = await isotipoDeLosPapeles();
      final bytes = await CierreCajaEntradasPdf.armar(
        await datos(despues: true, ventasDeMas: 40),
        fuentes: fuentes,
        logo: logo,
      );
      expect(paginasDelPdf(bytes), greaterThanOrEqualTo(1));
    });
  });
}
