import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/sync_queue.dart';
import '../../../core/services/instalacion_id.dart';
import '../../../core/utils/uuid_utils.dart';
import '../../../main.dart' show supabaseProvider;
import '../../common/services/pdf_service.dart';
import '../../egresos/repositories/egresos_repository.dart';
import '../../entradas/pdf/papeles_de_entradas.dart' show isotipoDeLosPapeles;
import '../datos/proveedores_barra.dart';
import '../providers/barra_del_jefe_provider.dart';
import 'comprobante_pago_proveedor_pdf.dart';

/// **Registrar un pago a un proveedor, o anularlo** (8-dic-2026, pedido del usuario). Lo
/// usa PAGAR A UN PROVEEDOR, solo en la PC y en modo jefe.
abstract interface class PagosAProveedores {
  /// Guarda **en una sola transacción** el pago (sus renglones) y el **egreso** de Finanzas
  /// (categoría Proveedores, a nombre del proveedor, sin caja de cobros: no cambia el cierre
  /// de COBROS). El número es el que sigue al más alto que tiene este equipo (antes se baja
  /// lo de la nube).
  Future<PagoAProveedor> pagar({
    required ProveedorBarra proveedor,
    required List<RenglonDelPago> renglones,
    required String medio,
    String? referencia,
    required String quien,
  });

  /// Agrega la anulación del pago y borra su egreso de Finanzas (el borrado cruza a las
  /// otras PCs), en una sola transacción. **Con motivo.** Lo pagado vuelve a figurar como
  /// deuda.
  Future<PagoAProveedor> anular(PagoAProveedor pago, {required String motivo, required String quien});
}

/// El de verdad: la base de este equipo y su cola de subida.
class PagosAProveedoresDeLaApp implements PagosAProveedores {
  PagosAProveedoresDeLaApp({this.creadoPor});

  /// El usuario de la nube, como en los demás egresos.
  final String? creadoPor;

  @override
  Future<PagoAProveedor> pagar({
    required ProveedorBarra proveedor,
    required List<RenglonDelPago> renglones,
    required String medio,
    String? referencia,
    required String quien,
  }) async {
    final db = await LocalDatabase.instance;
    final equipo = await InstalacionId.inicializar();
    final ahora = DateTime.now();
    return db.transaction((txn) async {
      final max = await txn.rawQuery('SELECT MAX(numero) AS n FROM barra_pagos_proveedor');
      final numero = ((max.first['n'] as num?)?.toInt() ?? 0) + 1;
      final egresoId = UuidUtils.generate();
      final pago = PagoAProveedor.pago(
        numero: numero,
        proveedor: proveedor,
        medio: medio,
        referencia: referencia,
        renglones: renglones,
        egresoId: egresoId,
        ahora: ahora,
      ).sellado(hechoPor: quien, deviceId: equipo, ahora: ahora);
      await EgresosRepository.guardarEgresoEn(
        txn,
        EgresosRepository.filaSinEvento(
          id: egresoId,
          monto: pago.total,
          proveedor: proveedor.nombre,
          categoria: 'Proveedores',
          fecha: ahora,
          medioPago: medio,
          createdBy: creadoPor,
        ),
      );
      final fila = pago.toMap();
      await txn.insert('barra_pagos_proveedor', fila);
      await SyncQueue.enqueue(
        executor: txn,
        tabla: 'barra_pagos_proveedor',
        operacion: SyncOperation.insert,
        registroId: pago.id,
        payload: fila,
      );
      return pago;
    });
  }

  @override
  Future<PagoAProveedor> anular(PagoAProveedor pago, {required String motivo, required String quien}) async {
    final db = await LocalDatabase.instance;
    final equipo = await InstalacionId.inicializar();
    final ahora = DateTime.now();
    return db.transaction((txn) async {
      // Ya anulado (desde otra pantalla u otra PC): queda como está.
      final ya = await txn.query('barra_pagos_proveedor', where: 'anula_a = ?', whereArgs: [pago.id], limit: 1);
      if (ya.isNotEmpty) return PagoAProveedor.fromMap(ya.first);
      final anulacion = PagoAProveedor.anulacion(pago: pago, motivo: motivo, ahora: ahora)
          .sellado(hechoPor: quien, deviceId: equipo, ahora: ahora);
      final fila = anulacion.toMap();
      await txn.insert('barra_pagos_proveedor', fila);
      await SyncQueue.enqueue(
        executor: txn,
        tabla: 'barra_pagos_proveedor',
        operacion: SyncOperation.insert,
        registroId: anulacion.id,
        payload: fila,
      );
      if (pago.egresoId != null) await EgresosRepository.eliminarEgresoEn(txn, pago.egresoId!);
      return anulacion;
    });
  }
}

/// Quién registra los pagos. **Null en la web**: ahí se mira y se paga desde la PC. Los
/// tests y las ventanas de prueba lo reemplazan.
final pagosAProveedoresProvider = Provider<PagosAProveedores?>((ref) {
  if (ref.watch(enLaWebProvider)) return null;
  // El usuario de la nube, como en los demás egresos.
  return PagosAProveedoresDeLaApp(creadoPor: ref.read(supabaseProvider).auth.currentUser?.id);
});

/// Abre el comprobante A4 de un pago (al registrarlo y desde HISTORIAL DE PAGOS). Los tests
/// lo reemplazan.
typedef AbrirComprobanteDePago = Future<void> Function(
  PagoAProveedor pago, {
  String? notasDelProveedor,
  bool copia,
  String? anulado,
  BuildContext? context,
});

final abrirComprobanteDePagoProvider = Provider<AbrirComprobanteDePago>((ref) {
  return (pago, {notasDelProveedor, copia = false, anulado, context}) async {
    final bytes = await ComprobantePagoProveedorPdf.armar(
      pago,
      notasDelProveedor: notasDelProveedor,
      fuentes: await PdfService.fuentesOutfit(),
      logo: await isotipoDeLosPapeles(),
      copia: copia,
      anulado: anulado,
    );
    if (context != null && !context.mounted) return;
    await PdfService.entregarPdf(
      bytes,
      'Pago ${ComprobantePagoProveedorPdf.numeroDe(pago.numero).replaceAll('N° ', '')} - ${pago.proveedorNombre}',
      context: context,
    );
  };
});
