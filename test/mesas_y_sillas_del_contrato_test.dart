// "Mesas y sillas del contrato" (6.9.13), la sección de Editar alumno, montada
// con todo en memoria (`helpers/sacar_en_memoria.dart`). Los nombres son
// inventados.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/common/utils/solo_jefe.dart';
import 'package:arguello_events/features/eventos/pdf/comprobante_devolucion_pdf.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas_de_la_app.dart';
import 'package:arguello_events/features/eventos/widgets/mesas_y_sillas_del_contrato.dart';
import 'package:arguello_events/features/common/models/user_role_state.dart';
import 'package:arguello_events/features/common/providers/user_role_provider.dart';

import 'package:arguello_events/main.dart' show supabaseProvider;

import 'helpers/plano_en_memoria.dart' show supabaseDePrueba;
import 'helpers/sacar_en_memoria.dart';

void main() {
  late PuertosDeSacarEnMemoria p;
  late List<DatosDeLaDevolucion> impresos;
  Object? alCerrar;

  setUp(() {
    p = PuertosDeSacarEnMemoria();
    impresos = [];
    alCerrar = null;
  });

  Future<void> montar(WidgetTester tester, {bool esJefe = true, Size tamanio = const Size(900, 900)}) async {
    tester.view.physicalSize = tamanio;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sacarMesasProvider.overrideWithValue(
            SacarMesasDeLaApp(p, reloj: () => DateTime.utc(2026, 12, 3, 21, 42)),
          ),
          esRolJefeProvider.overrideWithValue(esJefe),
          supabaseProvider.overrideWithValue(supabaseDePrueba()),
          userRoleProvider.overrideWith(
            (ref) async => const UserRoleState(nombre: 'Jefe', isLoading: false),
          ),
          abrirComprobanteDeDevolucionProvider.overrideWithValue(
            (datos, {context}) async => impresos.add(datos),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('abrir'),
                  onPressed: () async {
                    alCerrar = await showDialog<Object?>(
                      context: context,
                      builder: (_) => Dialog(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: MesasYSillasDelContrato(
                            ficha: p.laFicha,
                            fiesta: 'ESCUELA 25 DE MAYO · fiesta 13/12/2026',
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('Editar'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('abrir')));
    await tester.pumpAndSettle();
  }

  String texto(WidgetTester tester, String clave) =>
      tester.widget<Text>(find.byKey(Key(clave))).data!;

  testWidgets('muestra la principal, la adicional pagada y las sillas', (tester) async {
    p.laFicha = fichaDeSacar(sillas: 2);
    p.losPagos.addAll([
      pagoDeSacar('s1', 'Sillas extra (1/2)', 12000, '2026-10-20T14:00:00Z', 'C'),
      pagoDeSacar('s2', 'Sillas extra (2/2)', 12000, '2026-11-15T12:00:00Z', 'D'),
    ]);
    await montar(tester);
    expect(texto(tester, 'rotulo_principal'), 'Principal · mesa 10');
    expect(texto(tester, 'rotulo_adicional_1'),
        r'Adicional 1 · mesa 12 · pagada $ 70.000');
    expect(texto(tester, 'rotulo_sillas'), r'Sillas extra: 2 · pagadas $ 24.000');
    expect(find.text('No se saca'), findsOneWidget);
    expect(find.text('SACAR Y DEVOLVER'), findsOneWidget);
    expect(find.text('SACAR SILLAS'), findsOneWidget);
  });

  testWidgets('sin modo jefe, los botones se ven apagados y con el motivo',
      (tester) async {
    await montar(tester, esJefe: false);
    final boton =
        tester.widget<OutlinedButton>(find.byKey(const Key('sacar_adicional_1')));
    expect(boton.onPressed, isNull);
    expect(texto(tester, 'solo_jefe_adicional_1'), kSoloEnModoJefe);
  });

  testWidgets('SACAR Y DEVOLVER: el cartel pide cómo y el motivo; guarda, dice '
      'Listo, imprime solo con el botón y vuelve a abrir la ficha', (tester) async {
    await montar(tester);
    await tester.tap(find.byKey(const Key('sacar_adicional_1')));
    await tester.pumpAndSettle();
    expect(find.text(r'Sacar la mesa 12 y devolver $ 70.000'), findsOneWidget);
    expect(find.text(r'$ 35.000 de la caja del 10/11 (jefe)'), findsOneWidget);
    expect(find.text(r'$ 35.000 de la caja del 10/10 (Maxi)'), findsOneWidget);
    FilledButton confirmar() =>
        tester.widget<FilledButton>(find.byKey(const Key('confirmar_sacar')));
    expect(confirmar().onPressed, isNull, reason: 'sin medio ni motivo');
    await tester.tap(find.text('Efectivo'));
    await tester.pump();
    expect(confirmar().onPressed, isNull, reason: 'sin motivo');
    await tester.enterText(
        find.byKey(const Key('motivo_devolucion')), 'Vienen con menos gente');
    await tester.pump();
    expect(confirmar().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('confirmar_sacar')));
    await tester.pumpAndSettle();

    expect(p.guardados.single.medio, 'Efectivo');
    expect(p.guardados.single.motivo, 'Vienen con menos gente');
    expect(texto(tester, 'texto_listo_sacar'),
        r'Se sacó la mesa 12 y se devolvieron $ 70.000 (efectivo), cada pedazo '
        'de la caja donde entró.');
    // Nada se imprime solo.
    expect(impresos, isEmpty);
    await tester.tap(find.byKey(const Key('imprimir_comprobante_devolucion')));
    await tester.pumpAndSettle();
    expect(impresos.single.queSeSaco, 'la mesa adicional 12');
    await tester.tap(find.byKey(const Key('cerrar_listo_sacar')));
    await tester.pumpAndSettle();
    expect(alCerrar, isA<FichaParaReabrir>());
    expect((alCerrar! as FichaParaReabrir).ficha.numeroMesa, '10');
  });

  testWidgets('arrepentirse en el cartel no guarda nada', (tester) async {
    await montar(tester);
    await tester.tap(find.byKey(const Key('sacar_adicional_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();
    expect(p.guardados, isEmpty);
    expect(find.byKey(const Key('mesas_y_sillas_del_contrato')), findsOneWidget);
  });

  testWidgets('SACAR SILLAS elige cuántas, y lo que se devuelve sigue a la '
      'cuenta', (tester) async {
    p.laFicha = fichaDeSacar(sillas: 2);
    p.losPagos.addAll([
      pagoDeSacar('s1', 'Sillas extra (1/2)', 12000, '2026-10-20T14:00:00Z', 'C'),
      pagoDeSacar('s2', 'Sillas extra (2/2)', 12000, '2026-11-15T12:00:00Z', 'D'),
    ]);
    await montar(tester);
    await tester.tap(find.byKey(const Key('sacar_sillas')));
    await tester.pumpAndSettle();
    expect(find.text(r'Sacar 1 silla extra y devolver $ 12.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sillas_mas')));
    await tester.pump();
    expect(find.text(r'Sacar 2 sillas extra y devolver $ 24.000'), findsOneWidget);
    expect(find.text(r'$ 12.000 de la caja del 20/10 (jefe)'), findsOneWidget);
  });

  testWidgets('si no se pudo, lo dice y no cierra la ficha', (tester) async {
    await montar(tester);
    p.otraPc = null;
    await tester.tap(find.byKey(const Key('sacar_adicional_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferencia'));
    await tester.enterText(
        find.byKey(const Key('motivo_devolucion')), 'Vienen con menos gente');
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirmar_sacar')));
    await tester.pumpAndSettle();
    expect(find.text('No se sacó'), findsOneWidget);
    expect(find.text(SacarMesasDeLaApp.sinInternet), findsOneWidget);
    await tester.tap(find.text('ENTENDIDO'));
    await tester.pumpAndSettle();
    expect(p.guardados, isEmpty);
    expect(alCerrar, isNull);
  });

  testWidgets('en un celular nada se sale de la pantalla', (tester) async {
    p.laFicha = fichaDeSacar(sillas: 2);
    await montar(tester, tamanio: const Size(360, 780));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('sacar_adicional_1')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
