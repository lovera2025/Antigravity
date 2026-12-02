// CERRAR CAJA afuera de las fiestas (1-dic-2026, pedido del usuario: "un botón
// afuera de las fiestas que englobe todo lo vendido en esa sesión; abre a la
// mañana, vende y cierra al mediodía, después abre a la tarde y cierra a la
// noche, como pasa en cobros"). Montado de verdad, con la venta en memoria:
// la tarjeta del inicio de Entradas, el cierre de la sesión de dos fiestas, la
// caja que se abre sola en la segunda fiesta, y **el jefe, que queda como
// siempre** (decisión del usuario: su caja es por fiesta y se cierra sola).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/cuentas/pesos.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/entradas/cuentas/total_de_la_sesion.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/entradas_home_screen.dart';
import 'package:arguello_events/features/entradas/pdf/cierre_caja_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/features/entradas/widgets/vender_entradas_screen.dart';
import 'package:arguello_events/features/eventos/repositories/eventos_repository.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/entradas_en_memoria.dart';
import 'helpers/barra_en_memoria.dart' show fiestaDePrueba;
import 'helpers/entrega_en_memoria.dart';
import 'helpers/puerta_en_memoria.dart' show ConexionApagada, MotorDePrueba;

/// Los eventos de la base, en memoria.
class _Eventos extends EventosRepository {
  _Eventos(EntregaEnMemoria e, this.lista) : super(e.supabase, ConexionApagada(), MotorDePrueba());
  final List<Evento> lista;

  @override
  Future<List<Evento>> getAll({String? modalidad}) async =>
      [for (final e in lista) if (modalidad == null || e.modalidad == modalidad) e];
}

/// Dos fiestas que vienen, sea cual sea el día de hoy.
final _rotonda = fiestaDePrueba(
  'e0000000-0000-4000-8000-0000000000c1',
  'ROTONDA',
  DateTime.now().add(const Duration(days: 5)),
);
final _puerto = fiestaDePrueba(
  'e0000000-0000-4000-8000-0000000000c2',
  'PUERTO NUEVO',
  DateTime.now().add(const Duration(days: 9)),
);

/// El 1-dic a las 12 de Argentina (15 UTC): el reloj de la venta en memoria y
/// el "hoy" de la pantalla dicen el mismo día.
final _ahoraUtc = DateTime.utc(2026, 12, 1, 15);
final _hoyAr = DateTime.utc(2026, 12, 1, 12, 30);

class _Montada {
  final EntregaEnMemoria e;
  final EntradasEnMemoria entradas;
  final ProviderContainer c;
  final String? quien;
  final List<DatosDelCierreDeEntradas> hojas;

  /// Cada papel de la sesión entera que se pidió.
  final List<TotalDeLaSesion> papeles;
  _Montada(this.e, this.entradas, this.c, this.quien, this.hojas, this.papeles);

  Future<CajaEntradas> abrir(Evento fiesta, {double cambio = 0}) => entradas.abrirCaja(
        eventoId: fiesta.id,
        operadorId: quien,
        operadorNombre: quien == null ? 'Jefe' : 'Carla',
        cambioInicial: cambio,
      );

  Future<VentaEntradas> vender(
    CajaEntradas caja,
    int cuantas, {
    MedioBarra medio = MedioBarra.efectivo,
  }) =>
      entradas.vender(
        caja: caja,
        compradorNombre: 'AFUERA, UNO',
        renglones: [
          RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: cuantas),
        ],
        medio: medio,
        efectivo: medio == MedioBarra.efectivo ? 10000.0 * cuantas : 0,
        transferencia: medio == MedioBarra.transferencia ? 10000.0 * cuantas : 0,
        quien: 'Carla',
      );
}

/// Entra Carla, con "Vende entradas" ([jefe]: mira el jefe, en modo jefe).
Future<_Montada> _armar(WidgetTester tester, {bool jefe = false}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1100, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final e = EntregaEnMemoria();
  final entradas = EntradasEnMemoria(ahora: _ahoraUtc)
    ..conPrecio(_rotonda.id)
    ..conPrecio(_puerto.id)
    ..nombresDeLasFiestas.addAll({_rotonda.id: 'ROTONDA', _puerto.id: 'PUERTO NUEVO'});
  final hojas = <DatosDelCierreDeEntradas>[];
  final papelesDeLaSesion = <TotalDeLaSesion>[];
  final c = ProviderContainer(overrides: [
    ...e.reemplazos(jefe: jefe),
    ...entradas.reemplazos,
    eventosRepositoryProvider.overrideWithValue(_Eventos(e, [_rotonda, _puerto])),
    hoyEnArgentinaProvider.overrideWithValue(() => _hoyAr),
    abrirCierreDeEntradasProvider
        .overrideWithValue((datos, {context}) async => hojas.add(datos)),
    abrirCierreDeLaSesionProvider
        .overrideWithValue((datos, {context}) async => papelesDeLaSesion.add(datos)),
  ]);
  addTearDown(c.dispose);
  final carla = e.operador(vende: true);
  await c.read(appRoleProvider.notifier).entrarComoEntradas(
        carla,
        const PermisosEfectivos(entradas: true, vendeEntradas: true),
      );
  return _Montada(e, entradas, c, jefe ? null : carla.id, hojas, papelesDeLaSesion);
}

Future<void> _montar(WidgetTester tester, _Montada m, Widget pantalla) async {
  await tester.pumpWidget(UncontrolledProviderScope(
    container: m.c,
    child: MaterialApp(home: pantalla),
  ));
  await tester.pumpAndSettle();
}

String _texto(WidgetTester tester, String clave) {
  final t = tester.widget<Text>(find.byKey(Key(clave)));
  return t.data ?? t.textSpan!.toPlainText();
}

Future<void> _tocar(WidgetTester tester, String clave) async {
  final f = find.byKey(Key(clave));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('el inicio de Entradas: la caja abierta, con CERRAR CAJA', () {
    testWidgets('sin ninguna caja abierta no hay tarjeta', (tester) async {
      final m = await _armar(tester);
      await _montar(tester, m, const EntradasHomeScreen());
      expect(find.byKey(Key('fiesta_${_rotonda.id}')), findsOneWidget);
      expect(find.byKey(const Key('entradas_sesion')), findsNothing);
      expect(find.byKey(const Key('entradas_cerrar_caja')), findsNothing);
    });

    testWidgets('con la caja abierta en dos fiestas: lo dice, y CERRAR CAJA junta todo',
        (tester) async {
      final m = await _armar(tester);
      final a = await m.abrir(_rotonda, cambio: 5000);
      final b = await m.abrir(_puerto);
      await m.vender(a, 2); // $ 20.000 en efectivo
      await m.vender(b, 3, medio: MedioBarra.transferencia); // $ 30.000 por transferencia
      await _montar(tester, m, const EntradasHomeScreen());

      expect(_texto(tester, 'entradas_caja_abierta'), startsWith('Caja abierta desde las'));
      expect(_texto(tester, 'entradas_caja_fiestas'), startsWith('En 2 fiestas.'));
      await _tocar(tester, 'entradas_cerrar_caja');

      // El cartel: las dos fiestas y el total.
      expect(_texto(tester, 'sesion_alcance'), '2 fiestas · Carla');
      expect(_texto(tester, 'sesion_vendido_${_rotonda.id}'), r'$ 20.000');
      expect(_texto(tester, 'sesion_vendido_${_puerto.id}'), r'$ 30.000');
      expect(_texto(tester, 'sesion_vendido'), r'$ 50.000');
      expect(_texto(tester, 'sesion_efectivo'), r'$ 20.000');
      expect(m.entradas.listaCajas.every((c) => c.abierta), isTrue, reason: 'todavía no cerró');

      // Un solo "tiene que haber": el cambio con que abrió más el efectivo.
      await _tocar(tester, 'sesion_si_cerrar');
      expect(_texto(tester, 'sesion_tiene_que_haber'), r'$ 25.000');
      await tester.enterText(find.byKey(const Key('sesion_contado')), '24000');
      await tester.enterText(find.byKey(const Key('sesion_nota')), 'faltó un billete');
      await tester.pump();
      expect(_texto(tester, 'sesion_diferencia_previa'), contains('1.000'));
      await _tocar(tester, 'sesion_confirmar');

      // Las dos cerradas, juntas, con la misma hora; lo contado repartido.
      final cerradas = m.entradas.listaCajas;
      expect(cerradas.every((c) => !c.abierta), isTrue);
      expect(cerradas.map((c) => c.cerradaAt).toSet(), hasLength(1));
      expect(cerradas.map((c) => c.efectivoContado), [24000, 0]);
      expect(cerradas.map((c) => c.diferencia), [-1000, 0]);
      expect(cerradas.map((c) => c.notaCierre).toSet(), {'faltó un billete'});
      expect(_texto(tester, 'sesion_contaste'), r'$ 24.000');
      expect(_texto(tester, 'sesion_esperado'), r'$ 25.000');
      expect(_texto(tester, 'sesion_diferencia'), contains('1.000'));
      expect(_texto(tester, 'sesion_nota_guardada'), 'Nota: faltó un billete');

      // Cada fiesta tiene su hoja; ninguna se abre sola.
      expect(m.hojas, isEmpty);
      expect(m.papeles, isEmpty, reason: 'el papel de la sesión tampoco sale solo');
      await _tocar(tester, 'sesion_imprimir_${_puerto.id}');
      expect(m.hojas.single.caja.eventoId, _puerto.id);
      expect(m.hojas.single.fiesta, 'PUERTO NUEVO');

      // IMPRIMIR EL CIERRE DE LA SESIÓN (2-dic-2026): un solo papel con las dos
      // fiestas, y dice lo mismo que la pantalla.
      await _tocar(tester, 'sesion_imprimir_todo');
      expect(m.hojas, hasLength(1), reason: 'no abre otra hoja de una fiesta');
      final papel = m.papeles.single;
      expect(papel.fiestas.map((f) => f.fiesta), ['ROTONDA', 'PUERTO NUEVO'],
          reason: 'la principal (la del cambio) primero');
      expect(papel.quien, 'Carla');
      expect(papel.cerrada, isTrue);
      expect(pesos(papel.vendido), _texto(tester, 'sesion_vendido'));
      expect(pesos(papel.efectivo), _texto(tester, 'sesion_efectivo'));
      expect(pesos(papel.contado!), _texto(tester, 'sesion_contaste'));
      expect(pesos(papel.teniaQueHaber), _texto(tester, 'sesion_esperado'));
      expect(papel.diferencia, -1000);
      expect(papel.nota, 'faltó un billete');

      // LISTO: de vuelta en el inicio, sin la tarjeta.
      await _tocar(tester, 'sesion_listo');
      expect(find.byKey(const Key('entradas_sesion')), findsNothing);
      expect(find.byKey(Key('fiesta_${_rotonda.id}')), findsOneWidget);
    });

    testWidgets('sin contar también se cierra: queda "Sin contar"', (tester) async {
      final m = await _armar(tester);
      await m.abrir(_rotonda);
      await m.abrir(_puerto);
      await _montar(tester, m, const EntradasHomeScreen());
      await _tocar(tester, 'entradas_cerrar_caja');
      await _tocar(tester, 'sesion_si_cerrar');
      await _tocar(tester, 'sesion_confirmar');
      expect(m.entradas.listaCajas.every((c) => !c.abierta), isTrue);
      expect(m.entradas.listaCajas.map((c) => c.efectivoContado), everyElement(isNull));
      expect(_texto(tester, 'sesion_contaste'), 'Sin contar');
    });

    testWidgets('VOLVER no cierra nada', (tester) async {
      final m = await _armar(tester);
      await m.abrir(_rotonda);
      await m.abrir(_puerto);
      await _montar(tester, m, const EntradasHomeScreen());
      await _tocar(tester, 'entradas_cerrar_caja');
      await _tocar(tester, 'sesion_volver');
      expect(m.entradas.listaCajas.every((c) => c.abierta), isTrue);
      expect(find.byKey(const Key('entradas_sesion')), findsOneWidget);
    });

    testWidgets('con la caja en una sola fiesta, es el cierre de siempre', (tester) async {
      final m = await _armar(tester);
      final a = await m.abrir(_rotonda, cambio: 5000);
      await m.vender(a, 1);
      await _montar(tester, m, const EntradasHomeScreen());
      expect(_texto(tester, 'entradas_caja_fiestas'), startsWith('En 1 fiesta.'));
      await _tocar(tester, 'entradas_cerrar_caja');
      expect(find.byKey(const Key('cierre_si_cerrar')), findsOneWidget);
      expect(find.byKey(const Key('sesion_si_cerrar')), findsNothing);
    });

    testWidgets('en un celular nada se sale', (tester) async {
      final m = await _armar(tester);
      tester.view.physicalSize = const Size(360, 1900);
      await m.abrir(_rotonda, cambio: 5000);
      await m.abrir(_puerto);
      await _montar(tester, m, const EntradasHomeScreen());
      expect(tester.takeException(), isNull);
      await _tocar(tester, 'entradas_cerrar_caja');
      await _tocar(tester, 'sesion_si_cerrar');
      expect(tester.takeException(), isNull);
    });
  });

  group('VENDER: el cambio se pide una sola vez por sesión', () {
    testWidgets('con la caja abierta hoy en otra fiesta, la de esta se abre sola, con '
        'cambio 0', (tester) async {
      final m = await _armar(tester);
      await m.abrir(_rotonda, cambio: 5000);
      await _montar(tester, m, VenderEntradasScreen(evento: _puerto));
      expect(find.byKey(const Key('abrir_caja_abrir')), findsNothing,
          reason: 'no pregunta el cambio otra vez');
      final nueva = m.entradas.listaCajas.singleWhere((c) => c.eventoId == _puerto.id);
      expect(nueva.abierta, isTrue);
      expect(nueva.cambioInicial, 0);
      expect(nueva.operadorId, m.quien);
      expect(find.textContaining('se abrió sola'), findsOneWidget);
    });

    testWidgets('sin ninguna caja abierta, pregunta el cambio como siempre', (tester) async {
      final m = await _armar(tester);
      await _montar(tester, m, VenderEntradasScreen(evento: _puerto));
      expect(find.byKey(const Key('abrir_caja_abrir')), findsOneWidget);
      expect(m.entradas.listaCajas, isEmpty);
    });

    testWidgets('la caja de anoche no cuenta: a la mañana siguiente pregunta el cambio',
        (tester) async {
      final m = await _armar(tester);
      // Abierta el 30-nov a las 22 de Argentina (el 1-dic a la 1 UTC).
      final ayer = DateTime.utc(2026, 12, 1, 1);
      m.entradas.listaCajas.add(
        CajaEntradas.abrir(
          eventoId: _rotonda.id,
          operadorId: m.quien,
          operadorNombre: 'Carla',
          ahora: ayer,
        ).sellada(hechoPor: 'Carla', deviceId: m.entradas.equipo, ahora: ayer),
      );
      await _montar(tester, m, VenderEntradasScreen(evento: _puerto));
      expect(find.byKey(const Key('abrir_caja_abrir')), findsOneWidget);
    });
  });

  group('el jefe queda como siempre: su caja es por fiesta', () {
    testWidgets('con su caja abierta en otra fiesta, VENDER le pregunta el cambio',
        (tester) async {
      final m = await _armar(tester, jefe: true);
      await m.abrir(_rotonda, cambio: 5000);
      await _montar(tester, m, VenderEntradasScreen(evento: _puerto));
      expect(find.byKey(const Key('abrir_caja_abrir')), findsOneWidget);
      expect(m.entradas.listaCajas.where((c) => c.eventoId == _puerto.id), isEmpty);
    });

    testWidgets('el candado de VENDER cierra la caja de esa fiesta, no las dos',
        (tester) async {
      final m = await _armar(tester, jefe: true);
      await m.abrir(_rotonda, cambio: 5000);
      await m.abrir(_puerto);
      await _montar(tester, m, VenderEntradasScreen(evento: _rotonda));
      await _tocar(tester, 'vender_cerrar');
      expect(find.byKey(const Key('cierre_si_cerrar')), findsOneWidget);
      expect(find.byKey(const Key('sesion_si_cerrar')), findsNothing);
    });
  });

  group('quien vende, desde el candado de VENDER', () {
    testWidgets('con la caja abierta en dos fiestas, cierra la sesión entera', (tester) async {
      final m = await _armar(tester);
      await m.abrir(_rotonda, cambio: 5000);
      await m.abrir(_puerto);
      await _montar(tester, m, VenderEntradasScreen(evento: _rotonda));
      await _tocar(tester, 'vender_cerrar');
      expect(_texto(tester, 'sesion_alcance'), '2 fiestas · Carla');
      expect(find.text('VOLVER A VENDER'), findsOneWidget);
    });
  });
}
