import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/database/sync_queue.dart';
import 'package:arguello_events/features/barra/datos/proveedores_barra.dart';
import 'package:arguello_events/features/barra/jefe/pagos_a_proveedores.dart';

/// **El pago a un proveedor y su egreso van juntos** (8-dic-2026), contra una base SQLite
/// temporal: si se guarda uno, se guarda el otro, los dos en la cola de subida; el número
/// sigue al último; anular agrega la anulación y borra el egreso (el borrado sube).
void main() {
  late Directory docs;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    docs = Directory.systemTemp.createTempSync('pagos_proveedores');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docs.path,
    );
    await LocalDatabase.instance;
  });

  tearDown(() async {
    await LocalDatabase.close();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  final proveedor = ProveedorBarra.nuevo(nombre: 'GASEOSAS DE PRUEBA', marcas: ['coca'], ahora: DateTime.utc(2026, 12, 8));
  const renglon = RenglonDelPago(
    eventoId: 'e0000000-0000-4000-8000-000000000006',
    fiesta: 'ROTONDA',
    productoId: 'p0000000-0000-4000-8000-000000000001',
    producto: 'COCA-COLA 600',
    cantidad: 10,
    precioLista: 2100,
    centavos: 2100000,
  );

  test('el pago y el egreso, juntos y en la cola; el número sigue al último', () async {
    final pagos = PagosAProveedoresDeLaApp();
    final uno = await pagos.pagar(proveedor: proveedor, renglones: [renglon], medio: 'Efectivo', quien: 'Jefe');
    final dos = await pagos.pagar(proveedor: proveedor, renglones: [renglon], medio: 'Transferencia', quien: 'Jefe');
    expect(uno.numero, 1);
    expect(dos.numero, 2);
    final db = await LocalDatabase.instance;
    final egreso = (await db.query('egresos', where: 'id = ?', whereArgs: [uno.egresoId])).single;
    expect(egreso['monto'], 21000);
    expect(egreso['proveedor'], 'GASEOSAS DE PRUEBA');
    expect(egreso['categoria'], 'Proveedores');
    expect(egreso['medio_pago'], 'Efectivo');
    expect(egreso['sesion_caja_id'], isNull, reason: 'no cambia el cierre de COBROS');
    final cola = await SyncQueue.getPending(limit: null);
    expect({for (final e in cola) e.tabla}, {'egresos', 'barra_pagos_proveedor'});
    expect(cola.where((e) => e.tabla == 'barra_pagos_proveedor'), hasLength(2));
  });

  test('anular agrega la anulación y borra el egreso (y el borrado sube)', () async {
    final pagos = PagosAProveedoresDeLaApp();
    final pago = await pagos.pagar(proveedor: proveedor, renglones: [renglon], medio: 'Efectivo', quien: 'Jefe');
    final anulacion = await pagos.anular(pago, motivo: 'era otro proveedor', quien: 'Jefe');
    expect(anulacion.anulaA, pago.id);
    final db = await LocalDatabase.instance;
    expect(await db.query('egresos', where: 'id = ?', whereArgs: [pago.egresoId]), isEmpty);
    expect(await db.query('barra_pagos_proveedor'), hasLength(2), reason: 'solo se agregan filas');
    final cola = await SyncQueue.getPending(limit: null);
    final delEgreso = cola.where((e) => e.tabla == 'egresos' && e.registroId == pago.egresoId).single;
    expect(delEgreso.operacion, SyncOperation.delete);
  });
}
