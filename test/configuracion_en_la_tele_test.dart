// CONFIGURACIÓN en la tele y en la tablet (2-dic-2026, lo vio el usuario en la tele): la hoja
// es más alta que la pantalla y BUSCAR ACTUALIZACIÓN queda abajo de todo. Tiene que poder
// bajarse hasta ahí: en la tele con el control (el puntero contra el borde de abajo), en la
// tablet y el celular con el dedo.
import 'package:arguello_events/core/services/app_update_checker.dart';
import 'package:arguello_events/features/dashboard/widgets/configuracion_sheet.dart';
import 'package:arguello_events/features/tele/puntero_de_la_tele.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

late SupabaseClient _supabase;

final _buscar = find.text('BUSCAR ACTUALIZACIÓN');

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    _supabase = SupabaseClient('http://localhost:1', 'anon-de-test');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PunteroDeLaTele.olvidar();
    AppUpdateChecker.enAndroidEnLaPrueba = true;
  });

  tearDown(() => AppUpdateChecker.enAndroidEnLaPrueba = null);

  Future<void> abrir(WidgetTester tester, Size tamano, {required bool esTele}) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [esTeleProvider.overrideWith((ref) async => esTele)],
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        builder: (context, child) => PunteroDeLaTele(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                // Como en el inicio: la hoja con isScrollControlled.
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => ConfiguracionSheet(
                    supabase: _supabase,
                    appVersionDisplay: '6.9.11 · compilación 86',
                  ),
                ),
                child: const Text('CONFIGURACIÓN'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('CONFIGURACIÓN'));
    await tester.pumpAndSettle();
  }

  Future<void> mantenerAbajo(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 60; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
  }

  testWidgets('en la tele (960×540): con el control se baja hasta BUSCAR ACTUALIZACIÓN', (tester) async {
    await abrir(tester, const Size(960, 540), esTele: true);
    expect(_buscar, findsOneWidget);
    expect(tester.getRect(_buscar).bottom, greaterThan(540), reason: 'al abrir queda abajo, fuera de la vista');
    await mantenerAbajo(tester);
    expect(tester.getRect(_buscar).bottom, lessThanOrEqualTo(540), reason: 'el control la baja hasta el botón');
  });

  testWidgets('el borde de abajo de la pantalla cae sobre lo que se desliza, no sobre un margen quieto '
      '(así baja también sin buscar la lista más arriba)', (tester) async {
    await abrir(tester, const Size(960, 540), esTele: true);
    final resultado = HitTestResult();
    tester.binding.hitTestInView(resultado, const Offset(480, 539), tester.view.viewId);
    final enLaHoja = resultado.path.any((e) => e.target is RenderAbstractViewport);
    expect(enLaHoja, isTrue);
  });

  for (final (nombre, tamano) in [('la tablet acostada', const Size(853, 533)), ('el celular', const Size(390, 844))]) {
    testWidgets('en $nombre, con el dedo se baja hasta BUSCAR ACTUALIZACIÓN', (tester) async {
      await abrir(tester, tamano, esTele: false);
      expect(_buscar, findsOneWidget);
      await tester.dragUntilVisible(_buscar, find.byType(SingleChildScrollView).last, const Offset(0, -120));
      await tester.pumpAndSettle();
      final r = tester.getRect(_buscar);
      expect(r.bottom, lessThanOrEqualTo(tamano.height));
      expect(r.top, greaterThanOrEqualTo(0));
    });
  }
}
