import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';
import 'package:arguello_events/features/barra/services/fiestas_de_la_barra.dart';
import 'package:arguello_events/features/barra/widgets/barra_home_screen.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart' show relojDeLaBarraProvider;
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/models/evento.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/operadores_en_memoria.dart';

/// La pantalla de quien entra a la Barra: las fiestas con precios, la línea sin
/// internet y abrir (o retomar) su caja, sin cambio ni turno.
const _marta = 'a0000000-0000-4000-8000-000000000001';

void main() {
  // La fecha de la barra en memoria (su reloj: 5-dic a las 2, hora de la nube). Con la
  // fecha real, desde el 9-dic "PASADA" (hace 3 días) quedaba después del reloj de la barra.
  final hoy = DateTime(2026, 12, 4, 23);
  late OperadoresEnPrueba operadores;
  late BarraEnPrueba barra;
  late Evento puertoViejo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    operadores = OperadoresEnPrueba();
    operadores.operadores.lista.add(operadorDePrueba(_marta, 'Marta', '5555'));
    barra = BarraEnPrueba();
    puertoViejo = fiestaDePrueba(BarraEnPrueba.id(1), 'PUERTO VIEJO', hoy.add(const Duration(days: 10)));
    barra.eventos.addAll([
      puertoViejo,
      fiestaDePrueba(BarraEnPrueba.id(2), 'SIN PRECIOS', hoy.add(const Duration(days: 3))),
      fiestaDePrueba(BarraEnPrueba.id(3), 'PASADA', hoy.subtract(const Duration(days: 3))),
    ]);
    final cerveza = barra.barra.producto('Cerveza lata');
    barra.barra.precio(puertoViejo.id, cerveza, 3500);
    barra.barra.precio(BarraEnPrueba.id(3), cerveza, 3500);
  });

  group('las fiestas que se eligen', () {
    test('con precios, por hacer y por fecha; masivas o particulares', () {
      final e = [
        fiestaDePrueba('c', 'C', DateTime(2026, 12, 12), modalidad: 'particular'),
        fiestaDePrueba('a', 'A', DateTime(2026, 11, 3, 9)),
        fiestaDePrueba('b', 'B', DateTime(2026, 12, 1)),
        fiestaDePrueba('sin', 'SIN', DateTime(2026, 12, 2)),
        fiestaDePrueba('vieja', 'VIEJA', DateTime(2026, 11, 2)),
      ];
      final lista = fiestasParaLaBarra(e, {'a', 'b', 'c', 'vieja'}, DateTime(2026, 11, 3, 22));
      expect([for (final f in lista) f.id], ['a', 'b', 'c']);
    });

    // La fiesta pasa las 00:00 y las cajas se cierran de madrugada: hasta la 6.8.0,
    // a medianoche la fiesta desaparecía y nadie podía volver a su caja.
    test('la de anoche sigue de madrugada, hasta el mediodía', () {
      final e = [
        fiestaDePrueba('anoche', 'ANOCHE', DateTime(2026, 11, 14, 21)),
        fiestaDePrueba('hoy', 'HOY', DateTime(2026, 11, 15, 21)),
      ];
      List<String> a(DateTime ahora) =>
          [for (final f in fiestasParaLaBarra(e, {'anoche', 'hoy'}, ahora)) f.id];

      expect(a(DateTime(2026, 11, 14, 23, 59)), ['anoche', 'hoy']);
      expect(a(DateTime(2026, 11, 15, 0, 1)), ['anoche', 'hoy'], reason: 'recién pasó la medianoche');
      expect(a(DateTime(2026, 11, 15, 6)), ['anoche', 'hoy'], reason: 'el cierre de la caja');
      expect(a(DateTime(2026, 11, 15, 11, 59)), ['anoche', 'hoy']);
      // Con dos fiestas seguidas, la segunda noche la de anoche ya no está: si
      // estuviera, saldría primera y se abriría la caja en la fiesta equivocada.
      expect(a(DateTime(2026, 11, 15, 12)), ['hoy']);
      expect(a(DateTime(2026, 11, 15, 21)), ['hoy']);
      expect(a(DateTime(2026, 11, 16, 3)), ['hoy'], reason: 'la madrugada de la segunda');
    });
  });

  Future<ProviderContainer> abrir(
    WidgetTester tester, {
    Size tamano = const Size(1024, 800),
    void Function(BuildContext, Evento, CajaBarra)? alAbrir,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...operadores.reemplazos,
        ...barra.reemplazos,
        // La hora de la barra en memoria (la de sus cajas): con la hora real, pasado el
        // mediodía del 5-dic la caja era "de otra noche" (falló el 5-dic).
        relojDeLaBarraProvider.overrideWithValue(() => barra.barra.reloj()),
      ],
      child: MaterialApp(home: BarraHomeScreen(onCajaLista: alAbrir ?? (_, _, _) {})),
    ));
    final c = ProviderScope.containerOf(tester.element(find.byType(BarraHomeScreen)));
    await c.read(appRoleProvider.notifier).entrarComoBarra(
          operadores.operadores.lista.single,
          const PermisosEfectivos(barra: true),
        );
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('dice quién es y lista solo las fiestas con precios que vienen', (tester) async {
    await abrir(tester);
    expect(find.text('BARRA · MARTA'), findsOneWidget);
    expect(find.text('PUERTO VIEJO'), findsOneWidget);
    expect(find.text('SIN PRECIOS'), findsNothing);
    expect(find.text('PASADA'), findsNothing);
  });

  // Revisión del 15-nov: con fiestas dos noches seguidas, la de anoche con la
  // caja olvidada salía primera y sin marca, y se vendía en la fiesta equivocada.
  testWidgets('una fiesta que ya pasó, con la caja abierta, va al final y marcada', (tester) async {
    await barra.barra.abrirCaja(
      eventoId: BarraEnPrueba.id(3),
      operadorId: _marta,
      operadorNombre: 'Marta',
      numeroCaja: 1,
    );
    await abrir(tester);
    expect(find.text('PASADA'), findsOneWidget);
    expect(find.byKey(Key('barra_caja_abierta_${BarraEnPrueba.id(3)}')), findsOneWidget);
    expect(find.byKey(Key('barra_caja_abierta_${puertoViejo.id}')), findsNothing);
    expect(
      tester.getTopLeft(find.text('PASADA')).dy,
      greaterThan(tester.getTopLeft(find.text('PUERTO VIEJO')).dy),
      reason: 'la que ya pasó va al final',
    );
  });

  testWidgets('sin fiestas con precios, lo dice', (tester) async {
    barra.barra.preciosGuardados.clear();
    await abrir(tester);
    expect(find.byKey(const Key('barra_sin_fiestas')), findsOneWidget);
  });

  testWidgets('abrir la caja pide solo el número y la barra, sin cambio ni turno', (tester) async {
    CajaBarra? lista;
    await abrir(tester, alAbrir: (_, _, caja) => lista = caja);
    await tester.tap(find.byKey(Key('barra_fiesta_${puertoViejo.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Abrir tu caja'), findsOneWidget);
    expect(find.textContaining('ambio'), findsNothing, reason: 'nada de cambio');
    expect(find.textContaining('urno'), findsNothing, reason: 'nada de turno');
    expect(find.textContaining('Mañana'), findsNothing);
    expect(
      tester.widget<ButtonStyleButton>(find.byKey(const Key('caja_abrir'))).onPressed,
      isNull,
      reason: 'sin barra ni número no abre (25-nov: cada barra tiene su central)',
    );
    expect(find.byKey(const Key('caja_numero_sin_barra')), findsOneWidget, reason: 'primero la barra');
    // 26-nov: cada barra tiene sus números; la Barra 2, de la 7 a la 12.
    await tester.tap(find.byKey(const Key('caja_barra_2')));
    await tester.pump();
    expect(find.byKey(const Key('caja_numero_2')), findsNothing);
    expect(
      tester.widget<ButtonStyleButton>(find.byKey(const Key('caja_abrir'))).onPressed,
      isNull,
      reason: 'sin número no abre',
    );
    await tester.tap(find.byKey(const Key('caja_numero_8')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('caja_abrir')));
    await tester.pumpAndSettle();
    expect(lista, isNotNull);
    expect(lista!.numeroCaja, 8);
    expect(lista!.sede, 'Barra 2');
    expect(lista!.cambioInicial, 0);
    expect(lista!.operadorNombre, 'Marta');
    expect(barra.barra.cajasGuardadas, hasLength(1));
  });

  testWidgets('con la caja ya abierta en este equipo, entra derecho', (tester) async {
    await barra.barra.abrirCaja(
      eventoId: puertoViejo.id,
      operadorId: _marta,
      operadorNombre: 'Marta',
      numeroCaja: 3,
    );
    CajaBarra? lista;
    await abrir(tester, alAbrir: (_, _, caja) => lista = caja);
    await tester.tap(find.byKey(Key('barra_fiesta_${puertoViejo.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Abrir tu caja'), findsNothing);
    expect(lista!.numeroCaja, 3);
    expect(barra.barra.cajasGuardadas, hasLength(1));
  });

  testWidgets('si otra caja abierta tiene ese número, lo avisa y deja seguir', (tester) async {
    await barra.barra.abrirCaja(
      eventoId: puertoViejo.id,
      operadorId: 'a0000000-0000-4000-8000-000000000009',
      operadorNombre: 'Juan',
      numeroCaja: 2,
    );
    CajaBarra? lista;
    await abrir(tester, alAbrir: (_, _, caja) => lista = caja);
    await tester.tap(find.byKey(Key('barra_fiesta_${puertoViejo.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('caja_barra_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('caja_numero_2')));
    await tester.pump();
    expect(find.byKey(const Key('caja_numero_ocupada')), findsOneWidget);
    expect(find.textContaining('Juan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('caja_abrir')));
    await tester.pumpAndSettle();
    expect(lista!.numeroCaja, 2);
  });

  testWidgets('SALIR vuelve a la entrada', (tester) async {
    final c = await abrir(tester);
    await tester.tap(find.byKey(const Key('barra_salir')));
    await tester.pumpAndSettle();
    expect(c.read(appRoleProvider).kind, AppRoleKind.none);
  });

  testWidgets('la línea sin internet se pone al día al abrir', (tester) async {
    await abrir(tester);
    expect(barra.bajadas, 1);
    expect(find.textContaining('Lista para trabajar sin internet'), findsOneWidget);
  });

  testWidgets('en un celular, con un nombre largo, no se desborda', (tester) async {
    operadores.operadores.lista
      ..clear()
      ..add(operadorDePrueba(_marta, 'MARIA DE LOS ANGELES FERNANDEZ DE LA TORRE', '5555'));
    await abrir(tester, tamano: const Size(360, 700));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('barra_salir')), findsOneWidget);
  });

  group('lo que dice la línea sin internet', () {
    final ahora = DateTime(2026, 12, 4, 23, 50);
    String texto(DatosSinInternetBarra d) => EstadoSinInternetBarra.de(d, ahora: ahora).texto;

    // "Todo subido" cuando no queda nada (pedido del 7-nov: "para quedarnos tranquilos").
    test('con internet, al día y sin nada por subir: Todo subido', () {
      expect(
        texto(DatosSinInternetBarra(hayInternet: true, alDia: DateTime(2026, 12, 4, 21, 40), fiestas: 2, contado: true)),
        'Lista para trabajar sin internet · al día hoy 21:40 · Todo subido',
      );
    });

    // Sin la cuenta nunca dice "Todo subido" (6-dic-2026).
    test('antes de contar, o si no se pudo, no dice "Todo subido"', () {
      expect(
        texto(DatosSinInternetBarra(hayInternet: true, alDia: DateTime(2026, 12, 4, 21, 40), fiestas: 2)),
        'Lista para trabajar sin internet · al día hoy 21:40 · Contando lo que falta subir…',
      );
      expect(
        texto(DatosSinInternetBarra(
          hayInternet: true,
          alDia: DateTime(2026, 12, 4, 21, 40),
          fiestas: 2,
          contado: true,
          noSePudoContar: true,
        )),
        'Lista para trabajar sin internet · al día hoy 21:40 · No se pudo contar lo que falta subir',
      );
    });

    test('con internet y ventas subiendo', () {
      expect(
        texto(DatosSinInternetBarra(
          hayInternet: true,
          alDia: DateTime(2026, 12, 4, 21, 40),
          fiestas: 2,
          sinSubir: 3,
          contado: true,
        )),
        'Lista para trabajar sin internet · al día hoy 21:40 · Subiendo 0 de 3 · 0 %',
      );
    });

    test('cuenta también lo que no es una venta: una caja cerrada, una anulación', () {
      expect(
        texto(DatosSinInternetBarra(
          hayInternet: true,
          alDia: DateTime(2026, 12, 4, 21, 40),
          fiestas: 2,
          pendientes: const PendientesDeLaBarra(ventas: 2, otros: 1),
          contado: true,
        )),
        'Lista para trabajar sin internet · al día hoy 21:40 · Subiendo 0 de 3 · 0 %',
      );
      expect(
        texto(DatosSinInternetBarra(
          hayInternet: true,
          alDia: DateTime(2026, 12, 4, 21, 40),
          fiestas: 2,
          pendientes: const PendientesDeLaBarra(otros: 1),
          contado: true,
        )),
        isNot(contains('Todo subido')),
        reason: 'una caja cerrada sin subir no es "todo subido"',
      );
    });

    test('sin internet y sin nada por subir lo dice', () {
      expect(
        texto(DatosSinInternetBarra(hayInternet: false, alDia: DateTime(2026, 12, 4, 21, 40), fiestas: 1, contado: true)),
        'Sin internet · se sigue con lo de este equipo (al día 21:40) · nada por subir',
      );
    });

    test('nunca bajó: se está poniendo al día, o no pudo', () {
      expect(texto(const DatosSinInternetBarra(hayInternet: true, bajando: true)),
          'Poniéndose al día para trabajar sin internet…');
      expect(texto(const DatosSinInternetBarra(hayInternet: true, fallo: true)),
          'Todavía no está lista para trabajar sin internet: no se pudo bajar. Se vuelve a intentar sola.');
    });

    test('sin internet, sigue con lo de este equipo y cuenta lo que espera subir', () {
      final e = EstadoSinInternetBarra.de(
        DatosSinInternetBarra(hayInternet: false, alDia: DateTime(2026, 12, 4, 21, 40), fiestas: 1, sinSubir: 1, contado: true),
        ahora: ahora,
      );
      expect(e.tipo, TipoSinInternet.sinInternet);
      expect(e.texto,
          'Sin internet · se sigue con lo de este equipo (al día 21:40) · 1 por subir: se suben cuando vuelva');
    });

    test('sin internet y sin precios, pide conectarlo', () {
      final e = EstadoSinInternetBarra.de(const DatosSinInternetBarra(hayInternet: false), ahora: ahora);
      expect(e.tipo, TipoSinInternet.sinLista);
      expect(e.texto, contains('conectalo un momento a internet'));
    });
  });

  group('la puesta al día', () {
    test('con internet baja, anota la hora y cuenta; sin internet no intenta', () async {
      final b = BarraEnPrueba();
      final p = b.barra.producto('Agua');
      b.barra.precio(BarraEnPrueba.id(1), p, 1000);
      DateTime? anotada;
      final puesta = PuestaAlDiaBarra(
        accesos: AccesosBarra(
          bajar: () async {
            b.bajadas++;
            return true;
          },
          contarFiestas: () async => (await b.barra.fiestasConPrecio()).length,
          contarSinSubir: b.barra.ventasSinSubir,
          leerAlDia: () async => null,
          anotarAlDia: (c) async => anotada = c,
          ahora: () => DateTime.utc(2026, 12, 5),
        ),
        hayInternet: true,
      );
      addTearDown(puesta.dispose);
      await puesta.arrancar();
      expect(b.bajadas, 1);
      expect(anotada, DateTime.utc(2026, 12, 5));
      expect(puesta.datos.fiestas, 1);

      puesta.conexion(false);
      await puesta.ponerAlDia();
      expect(b.bajadas, 1, reason: 'sin internet no baja');
      puesta.conexion(true);
      await Future<void>.delayed(Duration.zero);
      expect(b.bajadas, 2, reason: 'al volver internet, baja');
    });

    test('si no bajó, lo dice y no anota la hora', () async {
      var anoto = false;
      final puesta = PuestaAlDiaBarra(
        accesos: AccesosBarra(
          bajar: () async => false,
          contarFiestas: () async => 0,
          contarSinSubir: () async => 0,
          leerAlDia: () async => null,
          anotarAlDia: (_) async => anoto = true,
        ),
        hayInternet: true,
      );
      addTearDown(puesta.dispose);
      await puesta.arrancar();
      expect(puesta.datos.fallo, isTrue);
      expect(puesta.datos.alDia, isNull);
      expect(anoto, isFalse);
    });

    // Pedido del usuario el 7-nov: ahorrar también la cuenta. Solo corre sola mientras hay
    // internet y algo está subiendo; si no, se cuenta cuando pasa algo.
    test('la cuenta corre sola solo mientras hay internet y algo está subiendo', () async {
      var pendientes = PendientesDeLaBarra.nada;
      var cuentas = 0;
      final puesta = PuestaAlDiaBarra(
        accesos: AccesosBarra(
          bajar: () async => true,
          contarFiestas: () async => 1,
          contarSinSubir: () async => pendientes.ventas,
          contarPendientes: () async {
            cuentas++;
            return pendientes;
          },
          leerAlDia: () async => null,
          anotarAlDia: (_) async {},
        ),
        hayInternet: true,
        cadaCuenta: const Duration(milliseconds: 20),
      );
      addTearDown(puesta.dispose);
      await puesta.arrancar();
      expect(puesta.cuentaAndando, isFalse, reason: 'sin nada por subir, no se vuelve a contar sola');
      final antes = cuentas;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(cuentas, antes, reason: 'quieta');

      // La caja vende: se cuenta enseguida y, mientras sube, cada tanto.
      pendientes = const PendientesDeLaBarra(ventas: 1);
      puesta.escribio();
      await Future<void>.delayed(Duration.zero);
      expect(puesta.datos.porSubir.ventas, 1);
      expect(puesta.cuentaAndando, isTrue);

      // Subió: la próxima cuenta lo ve y se queda quieta otra vez.
      pendientes = PendientesDeLaBarra.nada;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(puesta.datos.porSubir.vacio, isTrue);
      expect(puesta.cuentaAndando, isFalse);

      // Sin internet y con algo pendiente, el número no cambia solo: no se cuenta.
      pendientes = const PendientesDeLaBarra(ventas: 2);
      puesta.conexion(false);
      puesta.escribio();
      await Future<void>.delayed(Duration.zero);
      expect(puesta.datos.porSubir.ventas, 2);
      expect(puesta.cuentaAndando, isFalse);
    });
  });
}
