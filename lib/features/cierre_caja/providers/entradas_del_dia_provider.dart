import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../common/widgets/operational_sync_coordinator.dart'
    show operationalSyncRevisionProvider;
import '../../entradas/cuentas/cierre_por_bloques.dart';
import '../../entradas/cuentas/entradas_del_dia.dart';
import '../../entradas/providers/entradas_providers.dart';
import '../../eventos/repositories/eventos_repository.dart';
import 'caja_de_entregas_provider.dart';

/// Las fiestas donde buscar las entradas de un día: los eventos masivos de
/// este equipo. Las pruebas y las ventanas de prueba lo reemplazan (sin eso,
/// irían a la base del equipo).
final fiestasDeEntradasDelDiaProvider = FutureProvider.autoDispose<List<Evento>>(
  (ref) => ref.read(eventosRepositoryProvider).getAll(modalidad: 'masivo'),
);

/// ENTRADAS del cierre de caja del jefe, **del día** [dia] (de Argentina, sin la
/// hora): las cajas de entradas que tuvieron algo ese día, de todas las fiestas,
/// y lo entregado sin cargo (6.9.10). Lee lo de este equipo; se relee cuando
/// baja algo de otro equipo. **Solo en el equipo**: la web no tiene esa base.
/// Las pruebas lo reemplazan.
final entradasDelDiaProvider =
    FutureProvider.autoDispose.family<EntradasDelDia, DateTime>((ref, dia) async {
  ref.watch(operationalSyncRevisionProvider);
  final eventos = await ref.watch(fiestasDeEntradasDelDiaProvider.future);
  final entradas = ref.read(entradasDeLaFiestaProvider);
  final (desde, hasta) = CierrePorBloques.ventanaDelDia(dia);
  final fiestas = <FiestaDelDia>[];
  for (final e in eventos) {
    // Para enterarse de lo escrito en este equipo: quien vende, anula o cierra
    // invalida esto (`avisarQueCambioLaVenta`), y "Recargar" también. Sin esto,
    // ENTRADAS seguía con lo viejo hasta que bajara algo (revisión del 30-nov).
    await ref.watch(cajasDeEntradasDeLaFiestaProvider(e.id).future);
    final cajas = await entradas.cajas(e.id);
    // Lo sin cargo se entrega antes de la fiesta (o esa noche): una fiesta que
    // ya pasó hace más de unos días y no tiene cajas no tiene nada de ese día.
    final fecha = e.fechaEvento;
    final puedeTenerEntregas =
        !fecha.isBefore(desde.subtract(const Duration(days: 3)));
    if (cajas.isEmpty && !puedeTenerEntregas) continue;
    final deLaFiesta = await ref.watch(cajaDeEntregasDeLaFiestaProvider(e.id).future);
    final entregoEseDia = deLaFiesta.todas.any(
      (r) => !r.cuando.isBefore(desde) && r.cuando.isBefore(hasta),
    );
    if (cajas.isEmpty && !entregoEseDia) continue;
    fiestas.add(FiestaDelDia(
      fiesta: e,
      cajas: cajas,
      ventas: cajas.isEmpty ? const [] : await entradas.ventas(e.id),
      anulaciones: cajas.isEmpty ? const [] : await entradas.anulaciones(e.id),
      entregas: deLaFiesta.todas,
    ));
  }
  return EntradasDelDia.armar(dia: dia, fiestas: fiestas, ahora: DateTime.now().toUtc());
});
