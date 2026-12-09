import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../cuentas/deuda_con_proveedores.dart';
import '../cuentas/proveedor_del_producto.dart';
import '../cuentas/reglas_de_la_barra.dart';
import '../datos/proveedores_barra.dart';
import '../providers/barra_del_jefe_provider.dart';
import 'ganancia_del_jefe.dart';

/// **Los proveedores de la barra y el de cada producto** (8-dic-2026). Solo el jefe: a
/// cualquier otro, ninguno (sin tirar un error: Riverpod reintentaría y la pantalla quedaría
/// cargando).
final proveedoresDeLaBarraProvider = FutureProvider<ProveedoresDeLaBarra>((ref) async {
  ref.watch(operationalSyncRevisionProvider);
  if (!ReglasDeLaBarra.veElCostoYLaGanancia(ref.watch(rolEnLaBarraProvider))) return ProveedoresDeLaBarra.ninguno;
  final barra = ref.read(barraDelJefeProvider);
  return ProveedoresDeLaBarra(
    proveedores: await barra.proveedores(),
    elegidos: await barra.proveedoresDeProductos(),
  );
});

/// Lo que se les pagó a los proveedores, con las anulaciones. Solo el jefe.
final pagosAProveedoresListaProvider = FutureProvider<List<PagoAProveedor>>((ref) async {
  ref.watch(operationalSyncRevisionProvider);
  if (!ReglasDeLaBarra.veElCostoYLaGanancia(ref.watch(rolEnLaBarraProvider))) return const [];
  return ref.read(barraDelJefeProvider).pagosAProveedores();
});

/// **Lo que se le debe a cada proveedor** en las fiestas [ids] (separadas por coma, como
/// GANANCIA): la cuenta de GANANCIA, los proveedores y lo pagado.
final deudaConProveedoresProvider = FutureProvider.family<DeudaConLosProveedores, String>((ref, ids) async {
  final cuenta = await ref.watch(gananciaDelJefeProvider(ids).future);
  final proveedores = await ref.watch(proveedoresDeLaBarraProvider.future);
  final pagos = await ref.watch(pagosAProveedoresListaProvider.future);
  return DeudaConLosProveedores.de(fiestas: cuenta.fiestas, proveedores: proveedores, pagos: pagos);
});

/// Las fiestas de las que se le puede deber a un proveedor: las que ya empezaron (hasta
/// mañana), de la más vieja a la más nueva. Lo que se paga junta todas: lo pagado se descuenta.
List<Evento> fiestasParaPagar(List<Evento> todas, DateTime ahora) => [
      for (final e in todas)
        if (!e.fechaEvento.isAfter(ahora.add(const Duration(days: 1)))) e,
    ]..sort((a, b) => a.fechaEvento.compareTo(b.fechaEvento));

/// La clave de [fiestas] para [deudaConProveedoresProvider] y GANANCIA.
String claveDeFiestas(Iterable<Evento> fiestas) => ([for (final e in fiestas) e.id]..sort()).join(',');
