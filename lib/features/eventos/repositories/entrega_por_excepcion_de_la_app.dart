import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/instalacion_id.dart';
import '../../../core/utils/ar_time.dart';
import '../../../models/excepcion_de_entrega.dart';
import '../services/entrega_por_excepcion.dart';
import '../services/retiro_entradas.dart';
import 'contratos_repository.dart';
import 'entregas_por_excepcion_repository.dart';

/// La entrega por excepción con la base del equipo: **la fila "saldada" después
/// de un cobro** (2-dic-2026). No decide nada: la regla es
/// `EntregarPorExcepcion.hayQueAnotarSaldada`.
///
/// La marca de la familia pasa a verde sola aunque esta fila no se anote (lo que
/// manda es que hoy no deba nada): la fila guarda quién cobró y cuándo.
class ExcepcionesDeLaApp {
  ExcepcionesDeLaApp({
    required ContratosRepository contratos,
    required EntregasPorExcepcionRepository excepciones,
    String? Function()? equipo,
    DateTime Function()? ahora,
  })  : _contratos = contratos,
        _excepciones = excepciones,
        _equipo = equipo ?? (() => InstalacionId.valor),
        _ahora = ahora ?? ArTime.nowUtc;

  final ContratosRepository _contratos;
  final EntregasPorExcepcionRepository _excepciones;
  final String? Function() _equipo;
  final DateTime Function() _ahora;

  /// Después de un cobro a [contratoAlumnoId], cobrado por [quien]: si tenía una
  /// excepción y con este cobro ya no debe nada, anota la fila "saldada". True
  /// si la anotó. Anda sin internet (queda en la cola, con el cobro).
  Future<bool> anotarSiSeSaldo({
    required String contratoAlumnoId,
    required String quien,
  }) async {
    final filas = (await _excepciones.deContratos([contratoAlumnoId]))[contratoAlumnoId] ??
        const <ExcepcionDeEntrega>[];
    // Lo común: la familia no tiene ninguna excepción. No se lee nada más.
    if (!filas.any((f) => f.esAutorizada)) return false;
    final a = await _contratos.getContratoById(contratoAlumnoId);
    if (a == null) return false;
    final pagos = await _contratos.getPagosForContratoIds([a.id]);
    final mora = await _contratos.sumMoraCobradaHistorialPorContratos([a.id]);
    final deuda = RetiroEntradas.deudaDe(
      a,
      pagos: pagos,
      moraCobradaHistorial: mora[a.id] ?? 0,
    );
    if (!EntregarPorExcepcion.hayQueAnotarSaldada(filas, deuda: deuda)) return false;
    final ultima = EntregarPorExcepcion.estadoDe(filas, deuda: deuda).ultima;
    // Después de todo lo que este equipo ya vio de esta familia: la "saldada"
    // tiene que quedar después de la última autorización.
    var ahora = _ahora().toUtc();
    for (final f in filas) {
      if (!ahora.isAfter(f.createdAt)) {
        ahora = f.createdAt.toUtc().add(const Duration(milliseconds: 1));
      }
    }
    await _excepciones.agregar([
      ExcepcionDeEntrega.saldada(
        contratoAlumnoId: a.id,
        eventoId: a.eventoId,
        deudaAntes: ultima?.deuda ?? 0,
        hechoPor: quien,
        deviceId: _equipo(),
        ahora: ahora,
      ),
    ]);
    return true;
  }
}

final excepcionesDeLaAppProvider = Provider<ExcepcionesDeLaApp>(
  (ref) => ExcepcionesDeLaApp(
    contratos: ref.watch(contratosRepositoryProvider),
    excepciones: ref.watch(entregasPorExcepcionRepositoryProvider),
  ),
);
