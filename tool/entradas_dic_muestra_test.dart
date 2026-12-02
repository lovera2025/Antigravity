// Muestras de lo del 1-dic-2026 en la venta de entradas, sin base ni nube, para
// mirarlas:
//
//   flutter test tool/entradas_dic_muestra_test.dart --dart-define=salida=C:\carpeta
//
// Salen, con el tema claro de la app:
//   • Dic_01 y 02: VENDER con un número que figura en otra venta (el aviso rojo) y
//     la ventana "TENGO EL PAPEL: VENDER IGUAL";
//   • Dic_03: una familia sin descuento: de qué talonario sale el papel;
//   • Dic_04: VENTAS, en modo jefe, con "3 números para revisar";
//   • Dic_05 y 05b: REVISAR Y CORREGIR (PC y celular);
//   • Dic_06 y 06b: el editor, con los desplegables y la sugerencia (PC y celular);
//   • Dic_07: después de corregir: "Ya revisadas", con EDITAR;
//   • Dic_08 y 08b: el inicio de quien vende con la caja abierta y CERRAR CAJA;
//   • Dic_09 a 11: el cierre de la sesión de dos fiestas (el cartel, lo que tiene
//     que haber y cerrada);
//   • Dic_12: el aviso de quienes agregaron después, con la familia nueva marcada.
//
// Los nombres, los números y el precio de $ 10.000 son inventados (el caso es el
// que pasó).

// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/providers/app_role_provider.dart';
import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/entradas/cuentas/total_de_la_sesion.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/entradas_home_screen.dart';
import 'package:arguello_events/features/entradas/pdf/cierre_sesion_entradas_pdf.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/providers/entradas_providers.dart';
import 'package:arguello_events/features/entradas/widgets/numeros_para_revisar_screen.dart';
import 'package:arguello_events/features/entradas/widgets/vender_entradas_screen.dart';
import 'package:arguello_events/features/entradas/widgets/ventas_de_entradas_screen.dart';
import 'package:arguello_events/features/eventos/repositories/eventos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/sorteos_mesas_repository.dart';
import 'package:arguello_events/features/eventos/services/lugares_al_sorteo.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/plano/estilos/fuentes_plano.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;
import 'package:arguello_events/models/evento.dart';

import '../test/helpers/barra_en_memoria.dart' show fiestaDePrueba;
import '../test/helpers/entradas_en_memoria.dart';
import '../test/helpers/entrega_en_memoria.dart';
import '../test/helpers/puerta_en_memoria.dart' show ConexionApagada, MotorDePrueba;
import '../test/helpers/tema_de_la_app.dart';

const _salida = String.fromEnvironment('salida', defaultValue: '');
const _rotonda = 'e0000000-0000-4000-8000-0000000000b0';
const _perez = EntregaEnMemoria.idPerez;

class _Eventos extends EventosRepository {
  _Eventos(EntregaEnMemoria e, this.lista) : super(e.supabase, ConexionApagada(), MotorDePrueba());
  final List<Evento> lista;

  @override
  Future<List<Evento>> getAll({String? modalidad}) async =>
      [for (final e in lista) if (modalidad == null || e.modalidad == modalidad) e];
}

int _cuantos(String numeros) =>
    TramoTalonario.deTexto(numeros).fold(0, (s, t) => s + t.cantidad);

VentaEntradas _bonificada(String fiesta, String comprador, String hora, String numeros) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja-$fiesta',
      eventoId: fiesta,
      numero: 1,
      contratoAlumnoId: 'familia-$comprador',
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.lugar(
          nombre: 'Entrada de lugar adicional (50 %)',
          precioLista: 10000,
          descuentoPct: 50,
          cantidad: _cuantos(numeros),
        ).conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 5000.0 * _cuantos(numeros),
      numeros: numeros,
      hechoPor: 'Carla',
      ahora: DateTime.parse(hora),
    );

VentaEntradas _anticipada(String comprador, String hora, String numeros, {bool familia = false}) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja',
      eventoId: idFiestaEntrega,
      numero: 1,
      contratoAlumnoId: familia ? 'familia-$comprador' : null,
      compradorNombre: comprador,
      renglones: [
        RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: _cuantos(numeros))
            .conNumeros(numeros),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 10000.0 * _cuantos(numeros),
      numeros: numeros,
      hechoPor: 'Carla',
      ahora: DateTime.parse(hora),
    );

/// Lo vendido del caso: una familia sin descuento anotada 13 al 21 (con el papel
/// de bonificados), la venta nueva del 13, y una bonificada de otra fiesta con
/// el número propuesto.
List<VentaEntradas> _elCaso({bool conLaDelTrece = true}) => [
      _anticipada('AFUERA, UNO', '2026-11-30T21:55:00Z', '9-12'),
      _bonificada(idFiestaEntrega, 'ALAMO, EVA', '2026-11-30T22:03:00Z', '97-113'),
      _anticipada('CEIBO, MARCOS', '2026-11-30T22:40:00Z', '13-21', familia: true),
      _bonificada(idFiestaEntrega, 'TILO, LUCAS', '2026-11-30T22:44:00Z', '123-130'),
      if (conLaDelTrece) _anticipada('ZORZAL, ANA', '2026-12-01T19:30:00Z', '13-13'),
      _anticipada('AFUERA, DOS', '2026-12-01T19:32:00Z', '23-25'),
      _bonificada(idFiestaEntrega, 'TERO, MAXI', '2026-12-01T21:05:00Z', '227-236'),
      _anticipada('AFUERA, TRES', '2026-12-01T22:41:00Z', '36-37'),
      _anticipada('JACARANDA, JOAQUIN', '2026-12-01T23:04:00Z', '38-43', familia: true),
      _bonificada(idFiestaEntrega, 'ROBLE, AGUSTIN', '2026-12-01T23:09:00Z', '281-281'),
      _bonificada(_rotonda, 'SAUCE, SILVANA', '2026-12-01T19:23:00Z', '219-226'),
      _bonificada(_rotonda, 'BENTEVEO, MORA', '2026-12-01T21:35:00Z', '227-240'),
      _bonificada(_rotonda, 'PINO, FATIMA', '2026-12-01T21:56:00Z', '251-258'),
      _bonificada(_rotonda, 'OMBU, ANDREA', '2026-12-01T22:33:00Z', '267-274'),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carpeta = _salida.isNotEmpty
      ? _salida
      : Directory.systemTemp.createTempSync('entradas_dic_muestra').path;
  Directory(carpeta).createSync(recursive: true);

  // Cada papel de la sesión entera que pidió la pantalla (IMPRIMIR EL CIERRE DE
  // LA SESIÓN): la muestra lo arma con las letras de la app y lo deja en PDF.
  final papelesDeLaSesion = <TotalDeLaSesion>[];

  Future<void> letras() async {
    SharedPreferences.setMockInitialValues({});
    await cargarFuentesPlano();
    final iconos = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconos.load();
  }

  Future<void> guardar(WidgetTester tester, GlobalKey clave, String nombre) async {
    await tester.runAsync(() async {
      final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await boundary.toImage(pixelRatio: 1);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final archivo = File('$carpeta${Platform.pathSeparator}$nombre')
        ..writeAsBytesSync(datos!.buffer.asUint8List());
      print('── PNG en: ${archivo.path}');
    });
  }

  /// Monta [pantalla] con el tema de la app y la venta en memoria. Entra Carla,
  /// con "Vende entradas" (o mira el jefe).
  Future<(GlobalKey, EntregaEnMemoria, EntradasEnMemoria, String)> montar(
    WidgetTester tester, {
    required Widget Function(EntregaEnMemoria e) pantalla,
    required Size tamano,
    bool jefe = false,
    DateTime? ahora,
    List<Override> extra = const [],
    Future<void> Function(EntradasEnMemoria entradas, String carla)? antes,
    void Function(EntregaEnMemoria)? preparar,
  }) async {
    await letras();
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final e = EntregaEnMemoria();
    preparar?.call(e);
    final entradas = EntradasEnMemoria(ahora: ahora ?? DateTime.utc(2026, 12, 2, 13))
      ..conPrecio(idFiestaEntrega)
      ..nombresDeLasFiestas[_rotonda] = 'ROTONDA';
    final c = ProviderContainer(overrides: [
      ...e.reemplazos(jefe: jefe),
      ...entradas.reemplazos,
      hoyEnArgentinaProvider.overrideWithValue(() => DateTime.utc(2026, 12, 2, 10, 30)),
      abrirComprobanteDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
      abrirHistorialDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
      abrirCierreDeEntradasProvider.overrideWithValue((datos, {context}) async {}),
      abrirCierreDeLaSesionProvider
          .overrideWithValue((datos, {context}) async => papelesDeLaSesion.add(datos)),
      ...extra,
    ]);
    addTearDown(c.dispose);
    final carla = e.operador(vende: true);
    await c.read(appRoleProvider.notifier).entrarComoEntradas(
          carla,
          const PermisosEfectivos(entradas: true, vendeEntradas: true),
        );
    if (antes != null) await antes(entradas, carla.id);
    final clave = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: clave,
      child: UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaClaroDeLaApp(),
          home: pantalla(e),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (clave, e, entradas, carla.id);
  }

  Future<void> tocar(WidgetTester tester, String clave) async {
    final f = find.byKey(Key(clave));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> poner(WidgetTester tester, String clave, String texto) async {
    await tester.enterText(find.byKey(Key(clave)), texto);
    await tester.pump();
  }

  testWidgets('VENDER: el número repetido avisa, y la ventana de "tengo el papel"',
      (tester) async {
    final (clave, _, _, _) = await montar(
      tester,
      tamano: const Size(1100, 1150),
      pantalla: (_) => VenderEntradasScreen(evento: fiestaDeLaEntrega),
      antes: (entradas, carla) async {
        entradas.listaVentas.addAll(_elCaso(conLaDelTrece: false));
        await entradas.abrirCaja(
          eventoId: idFiestaEntrega,
          operadorId: carla,
          operadorNombre: 'Carla',
          cambioInicial: 5000,
        );
      },
    );
    await tester.tap(find.text('Alguien de afuera'));
    await tester.pump();
    await tocar(tester, 'vender_sueltas_mas');
    await poner(tester, 'vender_comprador', 'ZORZAL, ANA');
    await poner(tester, 'vender_del', '13');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await guardar(tester, clave, 'Dic_01_vender_numero_repetido.png');
    await tocar(tester, 'vender_efectivo');
    await guardar(tester, clave, 'Dic_02_tengo_el_papel.png');
  });

  testWidgets('VENDER: una familia sin descuento, de qué talonario sale el papel',
      (tester) async {
    final (clave, _, _, _) = await montar(
      tester,
      tamano: const Size(1100, 1500),
      pantalla: (_) => VenderEntradasScreen(evento: fiestaDeLaEntrega),
      // PÉREZ tenía solo su contrato al sorteo: la mesa adicional es de después.
      extra: [
        fotoDeLosLugaresProvider.overrideWithValue(
          (_) async => FotoDeLosLugares.anotada(
            {_perez: LugaresCargados.soloElContrato},
            sorteoEl: DateTime.utc(2026, 11, 13, 0, 40),
          ),
        ),
      ],
      preparar: (e) => e.cobrar(_perez, 70000),
      antes: (entradas, carla) async {
        await entradas.abrirCaja(
          eventoId: idFiestaEntrega,
          operadorId: carla,
          operadorNombre: 'Carla',
          cambioInicial: 5000,
        );
      },
    );
    final entendido = find.byKey(const Key('agregaron_entendido'));
    if (entendido.evaluate().isNotEmpty) {
      await tester.tap(entendido);
      await tester.pumpAndSettle();
    }
    await poner(tester, 'vender_buscar', 'perez');
    await tester.tap(find.byKey(const Key('vender_familia_$_perez')));
    await tester.pumpAndSettle();
    await poner(tester, 'vender_comprador', 'PEREZ, MARTA');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await guardar(tester, clave, 'Dic_03_familia_sin_descuento.png');
  });

  testWidgets('VENTAS, en modo jefe: "3 números para revisar"', (tester) async {
    final (clave, _, _, _) = await montar(
      tester,
      jefe: true,
      tamano: const Size(1200, 1300),
      pantalla: (_) => VentasDeEntradasScreen(evento: fiestaDeLaEntrega),
      antes: (entradas, _) async => entradas.listaVentas.addAll(_elCaso()),
    );
    await guardar(tester, clave, 'Dic_04_ventas_para_revisar.png');
  });

  for (final (nombre, sufijo, tamano) in [
    ('en la PC', '', const Size(1200, 2150)),
    ('en el celular', 'b_celular', const Size(400, 3300)),
  ]) {
    testWidgets('REVISAR Y CORREGIR · $nombre', (tester) async {
      final (clave, _, _, _) = await montar(
        tester,
        jefe: true,
        tamano: tamano,
        pantalla: (_) => NumerosParaRevisarScreen(evento: fiestaDeLaEntrega),
        antes: (entradas, _) async => entradas.listaVentas.addAll(_elCaso()),
      );
      await guardar(tester, clave, 'Dic_05${sufijo}_revisar_y_corregir.png');
      // El caso del 13 es el segundo (primero van los de la bonificada).
      await tocar(tester, 'caso_corregir_1');
      await guardar(tester, clave, 'Dic_06${sufijo}_editor.png');
      if (sufijo.isEmpty) {
        await tocar(tester, 'corregir_guardar');
        await guardar(tester, clave, 'Dic_07_ya_revisadas.png');
      }
    });
  }

  for (final (nombre, sufijo, tamano) in [
    ('en la PC', '', const Size(900, 620)),
    ('en el celular', 'b_celular', const Size(380, 760)),
  ]) {
    testWidgets('el inicio de quien vende, con la caja abierta · $nombre', (tester) async {
      final rotonda = fiestaDePrueba(_rotonda, 'ROTONDA', DateTime.now().add(const Duration(days: 4)));
      final puerto = fiestaDePrueba(
        idFiestaEntrega,
        'PUERTO VIEJO',
        DateTime.now().add(const Duration(days: 8)),
      );
      late EntregaEnMemoria laEntrega;
      final (clave, _, entradas, _) = await montar(
        tester,
        tamano: tamano,
        ahora: DateTime.utc(2026, 12, 2, 12),
        preparar: (e) => laEntrega = e,
        pantalla: (_) => const EntradasHomeScreen(),
        extra: [
          // Se arma después: el repositorio necesita la entrega ya creada.
          eventosRepositoryProvider.overrideWith((ref) => _Eventos(laEntrega, [rotonda, puerto])),
        ],
        antes: (entradas, carla) async {
          entradas
            ..conPrecio(_rotonda)
            ..nombresDeLasFiestas[idFiestaEntrega] = 'PUERTO VIEJO';
          final a = await entradas.abrirCaja(
            eventoId: _rotonda,
            operadorId: carla,
            operadorNombre: 'Carla',
            cambioInicial: 5000,
          );
          final b = await entradas.abrirCaja(
            eventoId: idFiestaEntrega,
            operadorId: carla,
            operadorNombre: 'Carla',
          );
          Future<void> vender(CajaEntradas caja, int n, MedioBarra medio, String numeros) =>
              entradas.vender(
                caja: caja,
                compradorNombre: 'AFUERA, UNO',
                renglones: [
                  RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: n)
                      .conNumeros(numeros),
                ],
                medio: medio,
                efectivo: medio == MedioBarra.efectivo ? 10000.0 * n : 0,
                transferencia: medio == MedioBarra.transferencia ? 10000.0 * n : 0,
                numeros: numeros,
                quien: 'Carla',
              );
          await vender(a, 2, MedioBarra.efectivo, '501-502');
          await vender(a, 4, MedioBarra.efectivo, '503-506');
          await vender(b, 3, MedioBarra.transferencia, '21-23');
        },
      );
      await guardar(tester, clave, 'Dic_08${sufijo}_inicio_cerrar_caja.png');
      if (sufijo.isNotEmpty) return;
      tester.view.physicalSize = const Size(900, 1250);
      await tester.pumpAndSettle();
      await tocar(tester, 'entradas_cerrar_caja');
      await guardar(tester, clave, 'Dic_09_cierre_de_la_sesion.png');
      await tocar(tester, 'sesion_si_cerrar');
      await poner(tester, 'sesion_contado', '64000');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await guardar(tester, clave, 'Dic_10_tiene_que_haber.png');
      await tocar(tester, 'sesion_confirmar');
      expect(entradas.listaCajas.every((c) => !c.abierta), isTrue);
      await guardar(tester, clave, 'Dic_11_caja_cerrada.png');
      // El papel de la sesión entera, con su botón: una sola hoja.
      papelesDeLaSesion.clear();
      await tocar(tester, 'sesion_imprimir_todo');
      final papel = papelesDeLaSesion.single;
      await tester.runAsync(() async {
        final bytes = await CierreSesionEntradasPdf.armar(
          papel,
          fuentes: await PdfService.fuentesOutfit(),
          logo: await isotipoDeLosPapeles(),
          emitido: DateTime.utc(2026, 12, 2, 16, 5),
        );
        final archivo = File('$carpeta${Platform.pathSeparator}Dic_13_papel_de_la_sesion.pdf')
          ..writeAsBytesSync(bytes);
        print('── PDF en: ${archivo.path}');
      });
    });
  }

  testWidgets('el aviso de quienes agregaron después, con la familia nueva marcada',
      (tester) async {
    final (clave, e, _, _) = await montar(
      tester,
      tamano: const Size(1100, 900),
      pantalla: (_) => Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VenderEntradasScreen(evento: fiestaDeLaEntrega),
                ),
              ),
              child: const Text('ir a vender'),
            ),
          ),
        ),
      ),
      extra: [
        fotoDeLosLugaresProvider.overrideWithValue(
          (_) async => FotoDeLosLugares.anotada(
            {_perez: LugaresCargados.soloElContrato},
            sorteoEl: DateTime.utc(2026, 11, 13, 0, 40),
          ),
        ),
      ],
      preparar: (e) => e.cobrar(_perez, 70000),
      antes: (entradas, carla) async {
        await entradas.abrirCaja(
          eventoId: idFiestaEntrega,
          operadorId: carla,
          operadorNombre: 'Carla',
          cambioInicial: 5000,
        );
      },
    );
    // La primera vez: ENTENDIDO.
    await tester.tap(find.text('ir a vender'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agregaron_entendido')));
    await tester.pumpAndSettle();
    // Después otra familia agrega 3 sillas, y al volver a entrar sale de nuevo.
    const sillas = 'a0000000-0000-4000-8000-000000000399';
    e.contratos.alumnos.add(ContratoAlumno(
      id: sillas,
      eventoId: idFiestaEntrega,
      nombreAlumno: 'SAUCE, TOMAS',
      cantidadAcompanantes: 0,
      montoTotalPactado: 324000,
      saldoDeudor: 0,
      totalCuotas: 9,
      cuotasPagadas: 9,
      sillasExtraCantidad: 3,
      sillasExtraPrecioTotal: 24000,
      sillasExtraCuotas: 1,
      numeroMesa: MesasExtraUtils.formatearAsignacionMesas(const [40]),
      cursoDivision: '5° B',
      createdAt: DateTime(2026, 2, 1),
    ));
    e.contratos.pagos
      ..add(pagoDeLaEntrega(sillas, 300000, 'Cuota Base (9/9)'))
      ..add(pagoDeLaEntrega(sillas, 24000, 'Sillas extra (1/1)'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ir a vender'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agregaron_nuevo_$sillas')), findsOneWidget);
    await guardar(tester, clave, 'Dic_12_aviso_con_la_nueva.png');
  });
}
