// HISTORIAL de las familias (6.9.10): la cuenta (`HistorialDeLasFamilias`) y la
// pantalla, montada con la entrega y la venta en memoria. Solo se mira: las
// sumas de plata, solo el jefe; el monto de cada venta, todos.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/entradas/cuentas/historial_de_las_familias.dart';
import 'package:arguello_events/features/entradas/cuentas/para_rendir.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/widgets/historial_de_las_familias_screen.dart';
import 'package:arguello_events/features/eventos/services/caja_de_entregas.dart';
import 'package:arguello_events/features/eventos/services/retiro_entradas.dart';
import 'package:arguello_events/models/entradas_retiro.dart';
import 'package:arguello_events/models/entrega_entradas.dart';

import 'helpers/entradas_en_memoria.dart';
import 'helpers/entrega_en_memoria.dart';

const _perez = EntregaEnMemoria.idPerez;
const _gomez = EntregaEnMemoria.idGomez;
const _lopez = EntregaEnMemoria.idLopez;

/// La noche de PUERTO VIEJO, con nombres inventados:
/// - GÓMEZ retiró las 8 juntas el 7-nov (generales 1001 al 1007);
/// - PÉREZ retiró sus pulseras y sus generales por partes, compró 2
///   bonificadas (1 y 2) y 1 a precio entero (3), anulada con las entradas
///   devueltas;
/// - LÓPEZ todavía nada;
/// - TALA, MARTÍN se llevó 20 para rendir (50 al 69) y rindió 3;
/// - SOSA DIEGO, de afuera, compró la anticipada 70.
Future<({EntregaEnMemoria e, EntradasEnMemoria entradas, CajaEntradas carla})> _laNoche() async {
  final e = EntregaEnMemoria();
  e.entregadaEnOtroEquipo(_perez, ParteEntrega.pulseras, DateTime.utc(2026, 11, 20, 14));
  e.entregadaEnOtroEquipo(_perez, ParteEntrega.generales, DateTime.utc(2026, 11, 20, 14, 5));
  final entradas = EntradasEnMemoria()..conPrecio(idFiestaEntrega);
  final carla = await entradas.abrirCaja(
    eventoId: idFiestaEntrega,
    operadorId: 'carla',
    operadorNombre: 'Carla',
  );
  await entradas.vender(
    caja: carla,
    contratoAlumnoId: _perez,
    compradorNombre: 'PÉREZ, JUAN',
    renglones: [
      RenglonEntradas.lugar(
        nombre: 'Entrada de lugar adicional (50 %)',
        precioLista: 10000,
        descuentoPct: 50,
        cantidad: 2,
      ).conNumeros('1-2'),
    ],
    medio: MedioBarra.efectivo,
    efectivo: 10000,
    quien: 'Carla',
  );
  final mal = await entradas.vender(
    caja: carla,
    contratoAlumnoId: _perez,
    compradorNombre: 'PÉREZ, JUAN',
    renglones: [
      RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 1).conNumeros('3'),
    ],
    medio: MedioBarra.transferencia,
    transferencia: 10000,
    quien: 'Carla',
  );
  await entradas.anular(mal, motivo: 'era de otra familia', devueltas: true, quien: 'Jefe');
  final dio = await entradas.darParaRendir(
    eventoId: idFiestaEntrega,
    personaNombre: 'TALA, MARTÍN',
    cantidad: 20,
    numeros: const [TramoTalonario(50, 69)],
    precio: 8000,
    nombrePrecio: 'Entrada anticipada',
    quien: 'Jefe',
  );
  await entradas.rendir(caja: carla, bloque: dio, vendidas: 3, efectivo: 24000, quien: 'Carla');
  await entradas.vender(
    caja: carla,
    compradorNombre: 'SOSA DIEGO',
    renglones: [
      RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 1).conNumeros('70'),
    ],
    medio: MedioBarra.efectivo,
    efectivo: 10000,
    quien: 'Carla',
  );
  return (e: e, entradas: entradas, carla: carla);
}

HistorialDeLasFamilias _armar(EntregaEnMemoria e, EntradasEnMemoria entradas) {
  final alumnos = e.contratos.alumnos;
  return HistorialDeLasFamilias.de(
    alumnos: alumnos,
    entregas: CajaDeEntregas.de(
      alumnos: alumnos,
      todos: alumnos,
      retiros: e.entregas.filas,
      renglones: e.partes.renglones,
    ).todas,
    ventas: entradas.listaVentas,
    anulaciones: entradas.listaAnulaciones,
    cajas: entradas.listaCajas,
    paraRendir: ParaRendir.de(
      movimientos: entradas.listaParaRendir,
      ventas: entradas.listaVentas,
      anulaciones: entradas.listaAnulaciones,
    ),
  );
}

void main() {
  group('la cuenta', () {
    test('las familias por nombre y después los de afuera, cada una con lo suyo', () async {
      final n = await _laNoche();
      final h = _armar(n.e, n.entradas);
      expect(h.fichas.map((f) => f.nombre),
          ['GÓMEZ, ANA', 'LÓPEZ, SOFÍA', 'PÉREZ, JUAN', 'SOSA DIEGO', 'TALA, MARTÍN']);

      final gomez = h.ficha(_gomez)!;
      final cuenta = RetiroEntradas.entradasDe(n.e.contratos.alumnos.firstWhere((a) => a.id == _gomez));
      expect(gomez.pulseras, cuenta.vip);
      expect(gomez.generales, cuenta.generales);
      expect(gomez.movimientos.last.que, contains('1001 al 1007'));

      final perez = h.ficha(_perez)!;
      expect(perez.bonificadas, 2);
      expect(perez.precioEntero, 0, reason: 'la anulada no cuenta');
      expect(perez.efectivo, 10000);
      expect(perez.transferencia, 0, reason: 'la plata de la anulada no suma');
      final anulada = perez.movimientos.singleWhere((m) => !m.cuenta);
      expect(anulada.clase, ClaseDeMovimiento.precioEntero);
      expect(anulada.yaNoCuenta, contains('era de otra familia'));
      expect(anulada.yaNoCuenta, contains('quedan libres'));
      expect(anulada.monto, 10000, reason: 'el monto de la venta se sigue viendo');
      expect(perez.movimientos.where((m) => m.clase == ClaseDeMovimiento.sinCargo), hasLength(2));

      expect(h.ficha(_lopez)!.sinNada, isTrue);

      final tala = h.fichas.singleWhere((f) => f.nombre == 'TALA, MARTÍN');
      expect(tala.esDeAfuera, isTrue);
      expect((tala.seLlevo, tala.rindio, tala.leQuedan), (20, 3, 17));
      expect(tala.movimientos.first.que, 'Se llevó 20 para vender · n° 50 al 69');
      final rindio = tala.movimientos.singleWhere((m) => m.que.startsWith('Rindió'));
      expect(rindio.clase, ClaseDeMovimiento.paraRendir);
      expect(rindio.monto, 24000);
    });

    test('¿de quién es un número? en cada talonario, y lo anulado aparte', () async {
      final n = await _laNoche();
      final h = _armar(n.e, n.entradas);

      String? de(int numero, TalonarioDelHistorial t) =>
          h.delNumero(numero).firstWhere((d) => d.talonario == t).quien;

      expect(de(1003, TalonarioDelHistorial.generales), 'GÓMEZ, ANA');
      expect(de(1, TalonarioDelHistorial.bonificadas), 'PÉREZ, JUAN');
      expect(de(1, TalonarioDelHistorial.generales), isNull, reason: 'libre');
      expect(de(1, TalonarioDelHistorial.anticipadas), isNull, reason: 'libre');
      expect(de(55, TalonarioDelHistorial.anticipadas), 'TALA, MARTÍN');
      expect(de(70, TalonarioDelHistorial.anticipadas), 'SOSA DIEGO');

      final tres = h.delNumero(3).singleWhere((d) => d.talonario == TalonarioDelHistorial.anticipadas);
      expect(tres.quien, 'PÉREZ, JUAN');
      expect(tres.antes, isTrue);
      expect(tres.detalle, contains('anulada: el número quedó libre'));
      // Un número que nadie tiene: una línea "libre" por talonario.
      expect(h.delNumero(999).map((d) => d.libre), [true, true, true]);
    });

    // Revisión del 30-nov: una rendición anulada le devuelve el número a quien
    // se lo llevó (no queda "anulado").
    test('el número de una rendición anulada vuelve a quien la llevó', () async {
      final n = await _laNoche();
      final dio = n.entradas.listaParaRendir.firstWhere((m) => m.esDio);
      await n.entradas.rendir(
        caja: n.carla,
        bloque: dio,
        vendidas: 1,
        efectivo: 8000,
        quien: 'Carla',
      );
      final rendicion = n.entradas.listaVentas.last;
      // La rendición con un número (como si se hubiera anotado) y anulada.
      n.entradas.listaVentas[n.entradas.listaVentas.length - 1] = VentaEntradas.fromMap({
        ...rendicion.toMap(),
        'renglones': jsonEncode([for (final r in rendicion.renglones) r.conNumeros('60').toJson()]),
      });
      await n.entradas.anular(n.entradas.listaVentas.last,
          motivo: 'se cargó dos veces', devueltas: false, quien: 'Jefe');
      final h = _armar(n.e, n.entradas);
      final sesenta = h.delNumero(60).where((d) => d.talonario == TalonarioDelHistorial.anticipadas);
      final deLaVenta = sesenta.firstWhere((d) => d.detalle.startsWith('Venta'));
      expect(deLaVenta.quien, 'TALA, MARTÍN');
      expect(deLaVenta.detalle, contains('vuelve a quedar a cargo de quien la llevó'));
    });

    test('se busca por el nombre o por quien retiró, sin acentos', () async {
      final n = await _laNoche();
      final h = _armar(n.e, n.entradas);
      expect(h.buscar('perez').map((f) => f.clave), [_perez]);
      expect(h.buscar('tala').map((f) => f.nombre), ['TALA, MARTÍN']);
      // GÓMEZ la retiró "Ana Gómez" (así se escribió en la entrega).
      expect(h.buscar('ana gomez').map((f) => f.clave), contains(_gomez));
      expect(h.buscar(''), hasLength(5));
    });

    test('un número escrito se reconoce; con letras, no', () {
      expect(numeroBuscado(' 0230 '), 230);
      expect(numeroBuscado('230a'), isNull);
      expect(numeroBuscado(''), isNull);
    });
  });

  group('la pantalla', () {
    Future<ProviderContainer> montar(
      WidgetTester tester, {
      required bool jefe,
      Size tamano = const Size(1300, 1200),
      String? familiaId,
    }) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final n = await _laNoche();
      final c = ProviderContainer(overrides: [
        ...n.e.reemplazos(jefe: jefe),
        ...n.entradas.reemplazos,
      ]);
      addTearDown(c.dispose);
      if (!jefe) {
        await c.read(appRoleProvider.notifier).entrarComoEntradas(
              n.e.operador(vende: true),
              const PermisosEfectivos(entradas: true, vendeEntradas: true),
            );
      }
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: HistorialDeLasFamiliasScreen(evento: fiestaDeLaEntrega, familiaId: familiaId),
        ),
      ));
      await tester.pumpAndSettle();
      return c;
    }

    String texto(WidgetTester tester, String clave) =>
        tester.widget<Text>(find.byKey(Key(clave))).data!;

    testWidgets('el jefe busca una familia y ve su ficha, con la suma de la plata', (tester) async {
      await montar(tester, jefe: true);
      expect(find.byKey(const Key('historial_sin_elegir')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('historial_buscar')), 'pérez');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ficha_$_gomez')), findsNothing);
      await tester.tap(find.byKey(const Key('ficha_$_perez')));
      await tester.pumpAndSettle();
      expect(texto(tester, 'historial_bonificadas'), '2');
      expect(find.byKey(const Key('historial_plata')), findsOneWidget);
      expect(find.textContaining('ANULADA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('quien vende ve lo mismo, con el monto de cada venta y sin la suma', (tester) async {
      await montar(tester, jefe: false, familiaId: _perez);
      expect(texto(tester, 'historial_bonificadas'), '2');
      expect(find.byKey(const Key('historial_plata')), findsNothing);
      expect(find.textContaining(r'$ 10.000 · efectivo'), findsOneWidget);
    });

    testWidgets('con un número dice de quién es en cada talonario, y lleva a su ficha',
        (tester) async {
      await montar(tester, jefe: true);
      await tester.enterText(find.byKey(const Key('historial_buscar')), '1003');
      await tester.pumpAndSettle();
      expect(texto(tester, 'historial_numero_titulo'), 'El número 1003, en cada talonario');
      expect(
        find.descendant(of: find.byKey(const Key('numero_generales_0')), matching: find.text('GÓMEZ, ANA')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('numero_generales_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('historial_ficha')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('historial_ficha')), matching: find.text('GÓMEZ, ANA')),
          findsOneWidget);
    });

    testWidgets('en un celular, abierto en una familia (desde VENDER), muestra su ficha',
        (tester) async {
      await montar(tester, jefe: false, tamano: const Size(390, 900), familiaId: _perez);
      expect(find.byKey(const Key('historial_ficha')), findsOneWidget);
      expect(texto(tester, 'historial_bonificadas'), '2');
      expect(tester.takeException(), isNull);
    });

    testWidgets('en un celular la ficha se abre aparte, y nada se desborda', (tester) async {
      await montar(tester, jefe: true, tamano: const Size(390, 900));
      await tester.tap(find.byKey(const Key('ficha_$_perez')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('historial_ficha')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
