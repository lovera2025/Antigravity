// Las capturas de sacar mesas y sillas con la devolución (6.9.13), con la app
// de verdad y todo en memoria: la tarjeta de la familia de baja con LIBERAR,
// "Mesas y sillas del contrato" (en la PC y en un celular), el cartel de SACAR
// Y DEVOLVER, el "Listo" y el COMPROBANTE DE DEVOLUCIÓN en PDF. Nombres
// inventados.
//
//   flutter test tool/sacar_mesas_muestra_test.dart --dart-define=salida=<carpeta>

// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/common/models/user_role_state.dart';
import 'package:arguello_events/features/common/providers/user_role_provider.dart';
import 'package:arguello_events/features/eventos/pdf/comprobante_devolucion_pdf.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas_de_la_app.dart';
import 'package:arguello_events/features/eventos/widgets/mesas_y_sillas_del_contrato.dart';
import 'package:arguello_events/features/plano/dibujo/pintor_plano.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/features/plano/modelo/medidas_salon.dart';
import 'package:arguello_events/features/plano/services/armar_a_medida.dart';
import 'package:arguello_events/features/plano/widgets/vista_plano.dart';
import 'package:arguello_events/main.dart' show supabaseProvider;
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:arguello_events/models/plano_evento.dart';

import '../test/helpers/plano_en_memoria.dart';
import '../test/helpers/sacar_en_memoria.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('sacar_muestra').path;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    Directory(carpeta).createSync(recursive: true);
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
    for (final (familia, archivo) in [
      ('Outfit', 'Outfit-Regular.ttf'),
      ('Outfit_regular', 'Outfit-Regular.ttf'),
      ('Outfit_700', 'Outfit-Bold.ttf'),
    ]) {
      final f = FontLoader(familia)
        ..addFont(rootBundle.load('assets/google_fonts/$archivo'));
      await f.load();
    }
  });

  Future<void> guardar(WidgetTester tester, String archivo) async {
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final vista = tester.binding.renderViews.first;
      final capa = vista.layer! as OffsetLayer;
      final imagen = await capa.toImage(
        Offset.zero & (vista.size * tester.view.devicePixelRatio),
      );
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final f = File('$carpeta${Platform.pathSeparator}$archivo')
        ..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${f.path}');
    });
  }

  // ── El PLANO: la familia de baja ──────────────────────────────────────
  testWidgets('1 · el PLANO: la tarjeta de la familia de baja con LIBERAR',
      (tester) async {
    const eventoId = 'e0000000-0000-4000-8000-000000000001';
    ContratoAlumno alumno(String id, String nombre, List<int> mesas,
            {int extras = 0}) =>
        ContratoAlumno(
          id: id,
          eventoId: eventoId,
          nombreAlumno: nombre,
          cantidadAcompanantes: 3,
          montoTotalPactado: 300000 + 70000.0 * extras,
          saldoDeudor: 0,
          mesaExtraPrecio: 70000.0 * extras,
          mesaExtraCantidad: extras,
          numeroMesa: MesasExtraUtils.formatearAsignacionMesas(mesas),
          cursoDivision: '5° B',
        );
    final alumnos = [
      alumno('chaja', '[BAJA] CHAJÁ, PEDRO', [14, 15], extras: 1),
      for (var i = 1; i <= 12; i++)
        alumno('f$i', 'FAMILIA $i, ALUMNO', [i == 13 ? 30 : i]),
    ];
    await montarPlanoDeLaFiesta(
      tester,
      evento: Evento(
        id: eventoId,
        clienteId: 'c',
        tipo: 'Recepción',
        fechaEvento: DateTime(2026, 12, 13),
        estado: EstadoEvento.confirmado,
        modalidad: 'masivo',
      ),
      plano: PlanoEvento.nuevo(
        eventoId: eventoId,
        armado: ArmarAMedida.armar(
          const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 40),
        ).armado,
        estilo: EstiloPlano.arquitecto,
        modo: ModoSorteo.entera,
        ahora: DateTime.utc(2026, 12, 3),
      ),
      alumnos: alumnos,
      tamanio: const Size(1400, 860),
    );
    final vista = tester.widget<VistaPlano>(find.byType(VistaPlano));
    final caja = tester.getRect(find.byType(VistaPlano));
    final m = vista.armado.mesa(14)!;
    await tester.tapAt(caja.topLeft +
        EncuadrePlano.de(vista.armado.hoja(m.hoja)!.caja, caja.size)
            .aPantalla(Offset(m.x, m.y)));
    await asentar(tester);
    await guardar(tester, 'sacar_01_plano_tarjeta_liberar.png');
    await tester.tap(find.byKey(const Key('liberar_de_baja')));
    await asentar(tester);
    await guardar(tester, 'sacar_02_plano_cartel_liberar.png');
    await tester.tap(find.byKey(const Key('confirmar')));
    await asentar(tester);
    await guardar(tester, 'sacar_03_plano_liberadas.png');
  });

  // ── Editar alumno: la sección ─────────────────────────────────────────
  Future<PuertosDeSacarEnMemoria> seccion(
    WidgetTester tester, {
    required Size tamanio,
    double escala = 1,
  }) async {
    final p = PuertosDeSacarEnMemoria()
      ..laFicha = fichaDeSacar(sillas: 2)
      ..losPagos.addAll([
        pagoDeSacar('s1', 'Sillas extra (1/2)', 12000, '2026-10-20T14:00:00Z', 'C'),
        pagoDeSacar('s2', 'Sillas extra (2/2)', 12000, '2026-11-15T12:00:00Z', 'D'),
      ]);
    tester.view.physicalSize = tamanio * escala;
    tester.view.devicePixelRatio = escala;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sacarMesasProvider.overrideWithValue(
            SacarMesasDeLaApp(p, reloj: () => DateTime.utc(2026, 12, 3, 21, 42)),
          ),
          esRolJefeProvider.overrideWithValue(true),
          supabaseProvider.overrideWithValue(supabaseDePrueba()),
          userRoleProvider.overrideWith(
            (ref) async => const UserRoleState(nombre: 'Jefe', isLoading: false),
          ),
          abrirComprobanteDeDevolucionProvider
              .overrideWithValue((datos, {context}) async {}),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Outfit', useMaterial3: true),
          home: Scaffold(
            backgroundColor: const Color(0xFF555555),
            body: Center(
              child: Container(
                width: 700,
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0x55D4AF37), width: 1.5),
                ),
                child: SingleChildScrollView(
                  child: MesasYSillasDelContrato(
                    ficha: p.laFicha,
                    fiesta: 'ESCUELA 25 DE MAYO · fiesta 13/12/2026',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return p;
  }

  testWidgets('4 · Editar alumno: Mesas y sillas del contrato, en la PC',
      (tester) async {
    await seccion(tester, tamanio: const Size(900, 560), escala: 2);
    await guardar(tester, 'sacar_04_seccion_pc.png');
    await tester.tap(find.byKey(const Key('sacar_adicional_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo'));
    await tester.enterText(
        find.byKey(const Key('motivo_devolucion')), 'Vienen con menos gente');
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(900, 900) * 2;
    await tester.pumpAndSettle();
    await guardar(tester, 'sacar_05_cartel_sacar_y_devolver.png');
    await tester.tap(find.byKey(const Key('confirmar_sacar')));
    await tester.pumpAndSettle();
    await guardar(tester, 'sacar_06_listo.png');
  });

  testWidgets('7 · en un celular', (tester) async {
    await seccion(tester, tamanio: const Size(390, 760), escala: 2);
    await guardar(tester, 'sacar_07_seccion_celular.png');
    await tester.tap(find.byKey(const Key('sacar_sillas')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sillas_mas')));
    await tester.pumpAndSettle();
    await guardar(tester, 'sacar_08_cartel_sillas_celular.png');
  });

  test('9 · el COMPROBANTE DE DEVOLUCIÓN', () async {
    final bytes = await ComprobanteDevolucionPdf.armar(
      const DatosDeLaDevolucion(
        familia: 'LAPACHO, SOFÍA',
        division: '5° A',
        fiesta: 'ESCUELA 25 DE MAYO · fiesta 13/12/2026',
        queSeSaco: 'la mesa adicional 12',
        pedazos: [
          PedazoDelComprobante(
            caja: 'la caja del 10/11 (modo jefe)',
            cobro: 'cobro del 10/11 · Mesa Extra (2/2)',
            monto: 35000,
          ),
          PedazoDelComprobante(
            caja: 'la caja del 10/10 (Maxi)',
            cobro: 'cobro del 10/10 · Mesa Extra (1/2)',
            monto: 35000,
          ),
        ],
        medio: 'Efectivo',
        motivo: 'Vienen con menos gente',
        hechoPor: 'Jefe',
        cuando: '03/12/2026 18:42 hs',
      ),
    );
    final f = File('$carpeta${Platform.pathSeparator}sacar_09_comprobante.pdf')
      ..writeAsBytesSync(bytes);
    print('── PDF en: ${f.path}');
  });
}
