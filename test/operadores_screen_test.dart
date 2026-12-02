import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/caja_sesiones/repositories/operadores_caja_repository.dart';
import 'package:arguello_events/features/caja_sesiones/repositories/permisos_operador_repository.dart';
import 'package:arguello_events/features/caja_sesiones/services/lista_de_operadores_pdf.dart';
import 'package:arguello_events/features/caja_sesiones/services/pin_de_operador.dart';
import 'package:arguello_events/features/caja_sesiones/widgets/operadores_caja_screen.dart';

import 'helpers/leer_pdf.dart';
import 'helpers/operadores_en_memoria.dart';

const _maxi = 'a0000000-0000-4000-8000-000000000001';
const _juan = 'a0000000-0000-4000-8000-000000000002';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('qué le falta a la ficha', () {
    final maxi = operadorDePrueba(_maxi, 'Maxi', '1234');

    String? problema(String nombre, String pin, {String? id, bool maestro = false}) =>
        problemaDelOperador(
          nombre: nombre,
          pin: pin,
          idPropio: id,
          otros: [maxi],
          esMaestro: maestro,
        );

    test('el nombre y el PIN de al menos 4 dígitos', () {
      expect(problema('  ', '5555'), 'Falta el nombre.');
      expect(problema('Ana', '123'), contains('al menos 4'));
      expect(problema('Ana', '5555'), isNull);
    });

    test('los PIN no chocan: ni el de otro ni el maestro', () {
      expect(problema('Ana', '1234'), 'Ese PIN ya lo tiene Maxi.');
      expect(problema('Ana', '2026', maestro: true), contains('modo jefe'));
    });

    test('el suyo propio sí: editar a Maxi sin cambiarle el PIN', () {
      expect(problema('Maxi', '1234', id: _maxi), isNull);
    });

    test('en palabras, lo que puede hacer', () {
      expect(textoDePermisos(PermisosEfectivos.soloCobros), 'Cobros');
      expect(
        textoDePermisos(const PermisosEfectivos(cobros: true, entradas: true)),
        'Cobros · Entradas',
      );
      expect(textoDePermisos(const PermisosEfectivos()), 'Sin permisos: no puede entrar');
      expect(
        textoDePermisos(const PermisosEfectivos(cobros: true, encargadaBarra: true)),
        'Cobros · Encargada de barra',
      );
      expect(textoDePermisos(const PermisosEfectivos(barra: true)), 'Barra');
      expect(
        textoDePermisos(const PermisosEfectivos(cobros: true, vendeEntradas: true)),
        'Cobros · Entradas y venta',
        reason: 'quien vende también entrega: se dicen las dos',
      );
    });
  });

  group('la pantalla', () {
    late OperadoresEnMemoria operadores;
    late PermisosEnMemoria permisos;

    Future<void> abrir(WidgetTester tester, {bool jefe = true}) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          operadoresCajaRepositoryProvider.overrideWithValue(operadores),
          permisosOperadorRepositoryProvider.overrideWithValue(permisos),
          esRolJefeProvider.overrideWith((ref) => jefe),
        ],
        child: const MaterialApp(home: OperadoresCajaScreen()),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> editar(WidgetTester tester, String nombre) async {
      final fila = find.ancestor(of: find.text(nombre), matching: find.byType(ListTile));
      await tester.tap(find.descendant(of: fila, matching: find.byIcon(Icons.edit_outlined)));
      await tester.pumpAndSettle();
    }

    bool tildada(WidgetTester tester, String clave) =>
        tester.widget<CheckboxListTile>(find.byKey(Key(clave))).value!;

    Future<void> guardar(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('operador_guardar')));
      await tester.pumpAndSettle();
    }

    setUp(() {
      operadores = OperadoresEnMemoria([operadorDePrueba(_maxi, 'Maxi', '1234'), operadorDePrueba(_juan, 'Juan', '4321')]);
      permisos = PermisosEnMemoria();
    });

    testWidgets('se llama OPERADORES y dice qué puede hacer cada uno', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      expect(find.text('OPERADORES'), findsOneWidget);
      expect(find.text('OPERADORES DE CAJA'), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('permisos_de_$_maxi'))).data,
        'Cobros',
        reason: 'sin fila, es de Cobros',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('permisos_de_$_juan'))).data,
        'Sin permisos: no puede entrar',
      );
    });

    testWidgets('al abrir a uno de hoy, Cobros viene tildada', (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      expect(tildada(tester, 'permiso_cobros'), isTrue);
      expect(tildada(tester, 'permiso_entradas'), isFalse);
      expect(tildada(tester, 'permiso_barra'), isFalse);
      expect(find.byKey(const Key('aviso_sin_cobros')), findsNothing);
    });

    testWidgets('guardar a uno de hoy sin tocar nada no le saca Cobros ni escribe',
        (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      await guardar(tester);
      expect(permisos.filas, isEmpty);
      expect(permisos.guardados, isEmpty);
    });

    testWidgets('darle Entradas queda guardado, a nombre del jefe', (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      await tester.tap(find.byKey(const Key('permiso_entradas')));
      await tester.pump();
      await guardar(tester);
      expect(permisos.filas[_maxi]!.permisos,
          const PermisosEfectivos(cobros: true, entradas: true));
      expect(permisos.guardados, ['Jefe']);
      expect(find.text('Cobros · Entradas'), findsOneWidget);
    });

    testWidgets('Encargada de barra: tildarla tilda Barra, y se guarda con un 2 a nombre '
        'del jefe', (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      expect(tildada(tester, 'permiso_encargada_barra'), isFalse);
      await tester.tap(find.byKey(const Key('permiso_encargada_barra')));
      await tester.pump();
      expect(tildada(tester, 'permiso_barra'), isTrue, reason: 'ser encargada lleva Barra');
      await guardar(tester);
      final guardada = permisos.filas[_maxi]!;
      expect(guardada.permisos.encargadaBarra, isTrue);
      expect(guardada.toMap()['barra'], 2);
      expect(permisos.guardados, ['Jefe']);
      expect(find.text('Cobros · Encargada de barra'), findsOneWidget);
      // Al volver a abrirla, las dos tildadas.
      await editar(tester, 'Maxi');
      expect(tildada(tester, 'permiso_barra'), isTrue);
      expect(tildada(tester, 'permiso_encargada_barra'), isTrue);
    });

    testWidgets('Vende entradas: tildarla tilda Entradas, avisa lo de las versiones y se '
        'guarda con un 2 a nombre del jefe', (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      expect(tildada(tester, 'permiso_vende_entradas'), isFalse);
      expect(find.byKey(const Key('aviso_vende_entradas')), findsNothing);
      await tester.tap(find.byKey(const Key('permiso_vende_entradas')));
      await tester.pump();
      expect(tildada(tester, 'permiso_entradas'), isTrue,
          reason: 'quien vende también entrega');
      expect(find.byKey(const Key('aviso_vende_entradas')), findsOneWidget);
      await guardar(tester);
      final guardada = permisos.filas[_maxi]!;
      expect(guardada.permisos.vendeEntradas, isTrue);
      expect(guardada.toMap()['entradas'], 2);
      expect(permisos.guardados, ['Jefe']);
      expect(find.text('Cobros · Entradas y venta'), findsOneWidget);
      // Al volver a abrirla, las dos tildadas.
      await editar(tester, 'Maxi');
      expect(tildada(tester, 'permiso_entradas'), isTrue);
      expect(tildada(tester, 'permiso_vende_entradas'), isTrue);
    });

    testWidgets('destildar Entradas le saca también Vende entradas', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(vendeEntradas: true),
        ahora: DateTime.utc(2026, 11, 14),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_entradas'), isTrue);
      expect(tildada(tester, 'permiso_vende_entradas'), isTrue);
      await tester.tap(find.byKey(const Key('permiso_entradas')));
      await tester.pump();
      expect(tildada(tester, 'permiso_vende_entradas'), isFalse);
      await guardar(tester);
      expect(permisos.filas[_juan]!.permisos.ninguno, isTrue);
    });

    testWidgets('quien solo entrega sigue con su 1: abrir y guardar no lo hace vendedor',
        (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(entradas: true),
        ahora: DateTime.utc(2026, 11, 14),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_entradas'), isTrue);
      expect(tildada(tester, 'permiso_vende_entradas'), isFalse);
      await guardar(tester);
      expect(permisos.filas[_juan]!.toMap()['entradas'], 1);
    });

    testWidgets('Repositor de barra: se guarda con un 3, saca Barra y Encargada, y avisa lo '
        'de las versiones', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(encargadaBarra: true),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_repositor_barra'), isFalse);
      expect(find.byKey(const Key('aviso_repositor_barra')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('permiso_repositor_barra')));
      await tester.tap(find.byKey(const Key('permiso_repositor_barra')));
      await tester.pump();
      expect(tildada(tester, 'permiso_barra'), isFalse, reason: 'el repositor no vende');
      expect(tildada(tester, 'permiso_encargada_barra'), isFalse, reason: 'ni es encargada');
      expect(find.byKey(const Key('aviso_repositor_barra')), findsOneWidget);
      await guardar(tester);
      final guardada = permisos.filas[_juan]!;
      expect(guardada.permisos.repositorBarra, isTrue);
      expect(guardada.permisos.encargadaBarra, isFalse);
      expect(guardada.toMap()['barra'], 3);
      expect(find.textContaining('Repositor de barra'), findsOneWidget);
      // Al volver a abrirlo sigue siendo repositor: guardar otra cosa no le saca el 3.
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_repositor_barra'), isTrue);
      expect(tildada(tester, 'permiso_barra'), isFalse, reason: 'no vende: "Barra" no va tildada');
      expect(tildada(tester, 'permiso_encargada_barra'), isFalse);
      await guardar(tester);
      expect(permisos.filas[_juan]!.toMap()['barra'], 3);
    });

    testWidgets('tildar Barra o Encargada le saca el Repositor', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(repositorBarra: true),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_repositor_barra'), isTrue);
      await tester.ensureVisible(find.byKey(const Key('permiso_encargada_barra')));
      await tester.tap(find.byKey(const Key('permiso_encargada_barra')));
      await tester.pump();
      expect(tildada(tester, 'permiso_repositor_barra'), isFalse);
      expect(tildada(tester, 'permiso_barra'), isTrue);
      await guardar(tester);
      expect(permisos.filas[_juan]!.toMap()['barra'], 2);
    });

    testWidgets('solo Repositor no es "sin permisos": no sale ese aviso', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(repositorBarra: true),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_cobros'), isFalse);
      expect(find.byKey(const Key('aviso_sin_permisos')), findsNothing);
    });

    testWidgets('tildar Barra sola tambien le saca el Repositor: queda de cajera, con un 1', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(repositorBarra: true),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      await tester.ensureVisible(find.byKey(const Key('permiso_barra')));
      await tester.tap(find.byKey(const Key('permiso_barra')));
      await tester.pump();
      expect(tildada(tester, 'permiso_barra'), isTrue);
      expect(tildada(tester, 'permiso_repositor_barra'), isFalse, reason: 'quien vende no es repositor');
      await guardar(tester);
      expect(permisos.filas[_juan]!.toMap()['barra'], 1);
      expect(permisos.filas[_juan]!.permisos.repositorBarra, isFalse);
    });

    testWidgets('destildar Barra le saca también Encargada', (tester) async {
      permisos.filas[_juan] = PermisosOperador.para(
        operadorId: _juan,
        permisos: const PermisosEfectivos(encargadaBarra: true),
        ahora: DateTime.utc(2026, 11, 3),
      );
      await abrir(tester);
      await editar(tester, 'Juan');
      expect(tildada(tester, 'permiso_encargada_barra'), isTrue);
      await tester.tap(find.byKey(const Key('permiso_barra')));
      await tester.pump();
      expect(tildada(tester, 'permiso_encargada_barra'), isFalse);
      await guardar(tester);
      expect(permisos.filas[_juan]!.permisos.ninguno, isTrue);
    });

    testWidgets('destildar Cobros avisa lo de las PCs viejas, y destildar todo dice que '
        'no va a poder entrar', (tester) async {
      await abrir(tester);
      await editar(tester, 'Maxi');
      await tester.tap(find.byKey(const Key('permiso_cobros')));
      await tester.pump();
      expect(find.byKey(const Key('aviso_sin_cobros')), findsOneWidget);
      expect(find.byKey(const Key('aviso_sin_permisos')), findsOneWidget);
      await guardar(tester);
      expect(permisos.filas[_maxi]!.permisos.ninguno, isTrue);
      expect(find.text('Sin permisos: no puede entrar'), findsOneWidget);
    });

    testWidgets('un PIN repetido se dice adentro, sin perder lo escrito', (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const Key('operador_nuevo')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('operador_nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('operador_pin')), '1234');
      await guardar(tester);
      expect(find.text('Ese PIN ya lo tiene Maxi.'), findsOneWidget);
      expect(operadores.lista, hasLength(2), reason: 'no se guardó');
      expect(find.text('Ana'), findsOneWidget, reason: 'el nombre sigue escrito');
    });

    testWidgets('el PIN maestro tampoco se puede', (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const Key('operador_nuevo')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('operador_nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('operador_pin')), '2026');
      await guardar(tester);
      expect(find.byKey(const Key('operador_problema')), findsOneWidget);
      expect(operadores.lista, hasLength(2));
    });

    testWidgets('uno nuevo sin tocar las casillas es de Cobros, como hasta ahora',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const Key('operador_nuevo')));
      await tester.pumpAndSettle();
      expect(tildada(tester, 'permiso_cobros'), isTrue);
      await tester.enterText(find.byKey(const Key('operador_nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('operador_pin')), '5555');
      await guardar(tester);
      expect(operadores.lista.map((o) => o.nombre), contains('Ana'));
      expect(permisos.filas, isEmpty);
      expect(find.text('Cobros'), findsNWidgets(3));
    });

    testWidgets('sin modo jefe se ve todo, apagado y con el motivo', (tester) async {
      await abrir(tester, jefe: false);
      expect(find.text('Maxi'), findsOneWidget);
      final nuevo = tester.widget<IconButton>(find.byKey(const Key('operador_nuevo')));
      expect(nuevo.onPressed, isNull);
      expect(nuevo.tooltip, 'Solo en modo jefe');
      for (final b in tester.widgetList<IconButton>(find.descendant(
        of: find.byType(ListTile),
        matching: find.byType(IconButton),
      ))) {
        expect(b.onPressed, isNull);
        expect(b.tooltip, 'Solo en modo jefe');
      }
    });
  });

  group('el PIN con el ojito y la lista para imprimir (2-dic-2026)', () {
    late OperadoresEnMemoria operadores;
    late PermisosEnMemoria permisos;
    late List<(Uint8List, String)> entregadas;

    setUp(() {
      operadores = OperadoresEnMemoria([operadorDePrueba(_maxi, 'Maxi', '1234'), operadorDePrueba(_juan, 'Juan', '4321')]);
      permisos = PermisosEnMemoria();
      entregadas = [];
    });

    Future<ProviderContainer> abrir(WidgetTester tester, {bool jefe = true}) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          operadoresCajaRepositoryProvider.overrideWithValue(operadores),
          permisosOperadorRepositoryProvider.overrideWithValue(permisos),
          _jefe.overrideWith(() => _Jefe(jefe)),
          esRolJefeProvider.overrideWith((ref) => ref.watch(_jefe)),
          entregarListaDeOperadoresProvider.overrideWithValue((bytes, nombre, _) async {
            entregadas.add((bytes, nombre));
          }),
        ],
        child: const MaterialApp(home: OperadoresCajaScreen()),
      ));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(tester.element(find.byType(OperadoresCajaScreen)));
    }

    testWidgets('sin modo jefe, el PIN no se ve y el ojito está apagado con el motivo', (tester) async {
      await abrir(tester, jefe: false);
      expect(find.text('PIN ••••'), findsNWidgets(2));
      expect(find.text('PIN 1234'), findsNothing);
      final ojo = tester.widget<IconButton>(find.byKey(const Key('ver_pin_$_maxi')));
      expect(ojo.onPressed, isNull);
      expect(ojo.tooltip, 'Solo en modo jefe');
      final imprimir = tester.widget<IconButton>(find.byKey(const Key('operadores_imprimir')));
      expect(imprimir.onPressed, isNull);
    });

    testWidgets('en modo jefe, el ojito lo muestra y lo vuelve a esconder; uno por vez', (tester) async {
      await abrir(tester);
      expect(find.text('PIN 1234'), findsNothing, reason: 'sin tocar el ojito, nunca se ve');
      await tester.tap(find.byKey(const Key('ver_pin_$_maxi')));
      await tester.pump();
      expect(find.text('PIN 1234'), findsOneWidget);
      expect(find.text('PIN 4321'), findsNothing, reason: 'el de Juan sigue escondido');
      await tester.tap(find.byKey(const Key('ver_pin_$_maxi')));
      await tester.pump();
      expect(find.text('PIN 1234'), findsNothing);
    });

    testWidgets('si el modo jefe vence con un PIN a la vista, se esconde solo', (tester) async {
      final c = await abrir(tester);
      await tester.tap(find.byKey(const Key('ver_pin_$_maxi')));
      await tester.pump();
      expect(find.text('PIN 1234'), findsOneWidget);
      c.read(_jefe.notifier).poner(false);
      await tester.pump();
      expect(find.text('PIN 1234'), findsNothing);
      // Y vuelve el modo jefe: sigue escondido hasta tocar el ojito.
      c.read(_jefe.notifier).poner(true);
      await tester.pump();
      expect(find.text('PIN 1234'), findsNothing);
    });

    testWidgets('en la ficha, el PIN tiene su ojito', (tester) async {
      await abrir(tester);
      final fila = find.ancestor(of: find.text('Maxi'), matching: find.byType(ListTile));
      await tester.tap(find.descendant(of: fila, matching: find.byIcon(Icons.edit_outlined)));
      await tester.pumpAndSettle();
      EditableText campo() => tester.widget<EditableText>(
            find.descendant(of: find.byKey(const Key('operador_pin')), matching: find.byType(EditableText)),
          );
      expect(campo().obscureText, isTrue);
      await tester.tap(find.byKey(const Key('operador_ver_pin')));
      await tester.pump();
      expect(campo().obscureText, isFalse);
    });

    testWidgets('IMPRIMIR: primero el cartel; con CANCELAR no sale nada, con IMPRIMIR sale la hoja',
        (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const Key('operadores_imprimir')));
      await tester.pumpAndSettle();
      expect(find.textContaining('quien la tenga puede entrar'), findsOneWidget);
      await tester.tap(find.byKey(const Key('operadores_imprimir_no')));
      await tester.pumpAndSettle();
      expect(entregadas, isEmpty);
      await tester.tap(find.byKey(const Key('operadores_imprimir')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('operadores_imprimir_si')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(entregadas, hasLength(1));
      expect(entregadas.single.$2, 'Operadores.pdf');
      expect(entregadas.single.$1, isNotEmpty);
    });

    testWidgets('si el modo jefe vence con el cartel abierto, IMPRIMIR no saca la hoja', (tester) async {
      final c = await abrir(tester);
      await tester.tap(find.byKey(const Key('operadores_imprimir')));
      await tester.pumpAndSettle();
      // Mientras el cartel está abierto, el modo jefe vence.
      c.read(_jefe.notifier).poner(false);
      await tester.pump();
      await tester.tap(find.byKey(const Key('operadores_imprimir_si')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(entregadas, isEmpty, reason: 'la segunda llave, después del cartel');
    });

    test('la hoja: cada operador con su PIN y lo que puede, por nombre, y el aviso', () async {
      final bytes = await ListaDeOperadoresPdf.construir(
        operadores: [
          (operadorDePrueba(_maxi, 'Maxi', '1234'), PermisosEfectivos.soloCobros),
          (operadorDePrueba(_juan, 'Juan', '4321'), const PermisosEfectivos(cobros: true, entradas: true)),
        ],
        fecha: DateTime(2026, 12, 2, 15, 40),
      );
      final palabras = [for (final p in palabrasDelPdf(bytes)) p.texto];
      expect(palabras, containsAll(['OPERADORES', 'Maxi', '1234', 'Juan', '4321', 'Entradas', '02/12/2026']));
      expect(palabras.indexOf('Juan'), lessThan(palabras.indexOf('Maxi')), reason: 'por nombre');
      expect(palabras, contains('seguro.'));
    });
  });
}

class _Jefe extends Notifier<bool> {
  _Jefe([this.inicial = true]);
  final bool inicial;
  @override
  bool build() => inicial;
  void poner(bool v) => state = v;
}

final _jefe = NotifierProvider<_Jefe, bool>(_Jefe.new);
