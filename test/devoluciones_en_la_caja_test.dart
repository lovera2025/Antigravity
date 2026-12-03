// La caja de aquel momento con una devolución (6.9.13): una devolución nunca es
// un cobro; con la caja cerrada, la caja queda como cerró y va una línea; con la
// caja abierta, resta de lo que tiene que haber. Contra un SQLite de verdad en
// un temporal (el path_provider apunta ahí), nunca la base de la PC.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/cierre_caja/services/cobro_agrupado.dart';
import 'package:arguello_events/features/cierre_caja/services/datos_cierre_sesion.dart';
import 'package:arguello_events/features/cierre_caja/services/devoluciones_en_la_caja.dart';
import 'package:arguello_events/features/egresos/repositories/egresos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/devoluciones_repository.dart';
import 'package:arguello_events/models/devolucion.dart';
import 'package:arguello_events/features/mi_empresa/repositories/finanzas_repository.dart';

const _id = 'c0000000-0000-4000-8000-00000000000a';
const _evento = 'e0000000-0000-4000-8000-000000000001';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late FinanzasRepository finanzas;
  late EgresosRepository egresos;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('devoluciones_en_la_caja');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docs.path,
    );
    final nube = SupabaseClient('http://localhost:1', 'anon-de-test');
    final conexion = ConnectivityService();
    finanzas = FinanzasRepository(
      nube,
      conexion,
      SyncEngine(connectivity: conexion, supabase: nube),
    );
    egresos = EgresosRepository(nube, conexion);
  });

  tearDown(() async {
    await LocalDatabase.close();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  /// Una caja del 10/10, cerrada a las 21:05 con $ 115.000 en efectivo
  /// (la cuota y la mitad de la mesa), y una caja de hoy, abierta.
  Future<void> sembrar({required String devueltoEl, required String deLaCaja}) async {
    final db = await LocalDatabase.instance;
    await db.insert('eventos', {
      'id': _evento,
      'cliente_id': 'x',
      'tipo': 'Recepción',
      'fecha_evento': '2026-12-12',
      'estado': 'confirmado',
      'created_at': '2026-03-01T00:00:00Z',
    });
    await db.insert('contratos_alumnos', {
      'id': _id,
      'evento_id': _evento,
      'nombre_alumno': 'LAPACHO, SOFÍA',
      'monto_total_pactado': 544000.0,
      'saldo_deudor': 0.0,
      'created_at': '2026-03-01T00:00:00Z',
    });
    for (final s in [
      ('caja-1010', '2026-10-10T12:00:00.000Z', '2026-10-11T00:05:00.000Z'),
      ('caja-hoy', '2026-12-03T12:00:00.000Z', null),
    ]) {
      await db.insert('operadores_caja', {
        'id': 'op-${s.$1}',
        'nombre': 'Maxi',
        'pin': '1',
        'activo': 1,
        'created_at': s.$2,
        'updated_at': s.$2,
      });
      await db.insert('sesiones_caja', {
        'id': s.$1,
        'operador_id': 'op-${s.$1}',
        'abierta_at': s.$2,
        'cerrada_at': s.$3,
        'cambio_inicial': 0.0,
        'created_at': s.$2,
        'updated_at': s.$2,
      });
    }
    Future<void> pago(String id, String concepto, double monto, String fecha,
            String creado, String caja) =>
        db.insert('pagos_contrato_alumno', {
          'id': id,
          'contrato_alumno_id': _id,
          'monto': monto,
          'monto_gross': monto,
          'concepto': concepto,
          'fecha_pago': fecha,
          'created_at': creado,
          'medio_pago': 'Efectivo',
          'sesion_caja_id': caja,
          'anulado': 0,
        });
    final fechaCobro =
        deLaCaja == 'caja-1010' ? '2026-10-10T15:00:01.000Z' : '2026-12-03T15:00:01.000Z';
    await pago('p1', 'Cuota Base (1/9)', 80000, fechaCobro, fechaCobro, deLaCaja);
    await pago('p2', 'Mesa Extra (1/2)', 35000, fechaCobro, fechaCobro, deLaCaja);
    // La devolución: la fecha del cobro que devuelve, y creada cuando se hizo.
    await pago('d1', 'Devolución Mesa Extra', -35000, fechaCobro, devueltoEl,
        deLaCaja);
  }

  test('una caja cerrada queda como cerró: lo cobrado, lo que tenía que haber y '
      'la diferencia; y va la línea "Devuelto el…"', () async {
    await sembrar(devueltoEl: '2026-12-03T21:40:00.000Z', deLaCaja: 'caja-1010');
    final datos = await cargarDatosCierreSesion(
      sesionIds: {'caja-1010'},
      finanzasRepo: finanzas,
      egresosRepo: egresos,
    );
    expect(datos.ingresos.map((i) => i.id).toSet(), {'p1', 'p2'});
    expect(datos.efectivoBruto, 115000);
    expect(datos.efectivoNeto, 115000);
    expect(datos.efectivoEsperado(0), 115000);
    expect(datos.devoluciones, isEmpty);
    expect(datos.devueltoDespues.single.linea,
        r'Devuelto el 03/12: $ 35.000 · Mesa adicional de LAPACHO · efectivo');
  });

  test('con la caja abierta, la devolución sale del cajón: resta de lo que '
      'tiene que haber, y lo cobrado no cambia', () async {
    await sembrar(devueltoEl: '2026-12-03T18:45:00.000Z', deLaCaja: 'caja-hoy');
    final datos = await cargarDatosCierreSesion(
      sesionIds: {'caja-hoy'},
      finanzasRepo: finanzas,
      egresosRepo: egresos,
    );
    expect(datos.ingresos.map((i) => i.id).toSet(), {'p1', 'p2'});
    expect(datos.efectivoBruto, 115000);
    expect(datos.devolucionesEfectivo, 35000);
    expect(datos.efectivoEsperado(0), 80000);
    expect(datos.devoluciones.single.queYDeQuien, 'Mesa adicional de LAPACHO');
    expect(datos.devueltoDespues, isEmpty);
  });

  test('una devolución nunca se junta con su cobro, aunque lleve su fecha y su '
      'caja', () {
    final cobro = {
      'contrato_alumno_id': _id,
      'sesion_caja_id': 'caja-1010',
      'fecha_pago': '2026-10-10T15:00:01.000Z',
      'concepto': 'Mesa Extra (1/2)',
    };
    final devolucion = {...cobro, 'concepto': 'Devolución Mesa Extra'};
    expect(esDelMismoCobro(cobro, {...cobro, 'concepto': 'Cuota Base (1/9)'}),
        isTrue);
    expect(esDelMismoCobro(cobro, devolucion), isFalse);
    expect(esDelMismoCobro(devolucion, cobro), isFalse);
  });

  test('dos pedazos de la misma devolución en la misma caja son una sola línea',
      () {
    DevolucionEnLaCaja d(String id, double monto, int seg) => DevolucionEnLaCaja(
          renglonId: id,
          sesionCajaId: 'caja-1010',
          monto: monto,
          medioPago: 'Efectivo',
          concepto: 'Devolución Mesa Extra',
          alumno: 'LAPACHO, SOFÍA',
          creada: DateTime.utc(2026, 12, 3, 21, 40, seg),
          cerradaAt: DateTime.utc(2026, 10, 11),
        );
    final juntas = DevolucionEnLaCaja.juntar([d('a', 20000, 0), d('b', 15000, 1)]);
    expect(juntas.single.monto, 35000);
    expect(juntas.single.despuesDelCierre, isTrue);
  });

  test('un cobro ya devuelto y la devolución misma no se anulan ni se les '
      'cambia la fecha o el medio', () async {
    await sembrar(devueltoEl: '2026-12-03T21:40:00.000Z', deLaCaja: 'caja-1010');
    final db = await LocalDatabase.instance;
    await db.transaction((txn) => DevolucionesRepository.agregarEn(txn, [
          Devolucion(
            id: 'dv1',
            acto: 'acto1',
            eventoId: _evento,
            contratoAlumnoId: _id,
            que: Devolucion.queMesa,
            monto: 35000,
            montoGross: 35000,
            pagoId: 'p2',
            renglonId: 'd1',
            createdAt: DateTime.utc(2026, 12, 3, 21, 40),
            updatedAt: DateTime.utc(2026, 12, 3, 21, 40),
          ),
        ]));
    const pagos = 'pagos_contrato_alumno';
    await expectLater(
      finanzas.anularPagosConMotivo(
          [(tabla: pagos, id: 'p2')], 'me equivoqué de cobro'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      finanzas.anularPagosConMotivo(
          [(tabla: pagos, id: 'd1')], 'me equivoqué de cobro'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      finanzas.corregirMedioPagoVarios([(tabla: pagos, id: 'p2')], 'transferencia'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      finanzas.actualizarFechaPagoRegistro(
          tabla: pagos, id: 'd1', nuevaFecha: DateTime.utc(2026, 12, 1)),
      throwsA(isA<StateError>()),
    );
    // Nada cambió, y el cobro que no se devolvió se anula como siempre.
    expect(
        (await db.query(pagos, where: 'COALESCE(anulado, 0) <> 0')), isEmpty);
    await finanzas.anularPagosConMotivo(
        [(tabla: pagos, id: 'p1')], 'me equivoqué de cobro');
    expect((await db.query(pagos, where: 'COALESCE(anulado, 0) <> 0')).single['id'],
        'p1');
  });

  test('aunque la fila de devoluciones no haya bajado, el renglón en negativo '
      'frena anular su cobro; y cambiar la fecha tildando otra línea del mismo '
      'cobro, también', () async {
    await sembrar(devueltoEl: '2026-12-03T21:40:00.000Z', deLaCaja: 'caja-1010');
    const pagos = 'pagos_contrato_alumno';
    // Sin fila en `devoluciones`: el renglón d1 lleva la fecha y la caja de p2.
    await expectLater(
      finanzas.anularPagosConMotivo(
          [(tabla: pagos, id: 'p2')], 'me equivoqué de cobro'),
      throwsA(isA<StateError>()),
    );
    // p1 (la cuota) es del mismo cobro que p2: cambiarle la fecha movería
    // también la mesa ya devuelta.
    await expectLater(
      finanzas.actualizarFechaPagoRegistro(
          tabla: pagos, id: 'p1', nuevaFecha: DateTime.utc(2026, 10, 12)),
      throwsA(isA<StateError>()),
    );
    final db = await LocalDatabase.instance;
    expect(
      (await db.query(pagos, where: 'id = ?', whereArgs: ['p1'])).single['fecha_pago'],
      '2026-10-10T15:00:01.000Z',
    );
  });
}

