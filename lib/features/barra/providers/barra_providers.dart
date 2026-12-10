import 'dart:async';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../caja_sesiones/repositories/operadores_caja_repository.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/utils/ar_time.dart';
import '../../../core/services/sync_engine.dart';
import '../../../models/evento.dart';
import '../../common/services/pdf_service.dart';
import '../../common/utils/subir_ya.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../../eventos/repositories/eventos_repository.dart';
import '../cuentas/dia_de_operacion.dart';
import '../datos/barra_nube.dart';
import '../datos/barra_repositorio.dart';
import '../impresion/canal_universal_ble.dart';
import '../impresion/impresora_bluetooth.dart';
import '../impresion/papel_pdf.dart';
import '../impresion/ticket_esc_pos.dart';
import '../services/barra_sin_internet.dart';
import '../services/fiestas_de_la_barra.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../services/papel_de_la_barra.dart';
import '../central/comprobacion_con_la_nube_de_la_app.dart';
import 'barra_del_jefe_provider.dart';

export 'barra_del_jefe_provider.dart' show enLaWebProvider, relojDeLaBarraProvider;

/// La barra de este equipo: la base y la cola de subida, y la red del salón
/// (`barraDeEsteEquipoProvider`). Los tests la reemplazan.
final barraDeLaCajaProvider = Provider<BarraDeLaCaja>((ref) => ref.watch(barraDeEsteEquipoProvider));

/// Todos los eventos de este equipo; **en la web, los de la nube** (etapa 8: en la web
/// no hay base). Los tests lo reemplazan.
final eventosDeLaBarraProvider = FutureProvider<List<Evento>>((ref) async {
  ref.watch(operationalSyncRevisionProvider);
  final barra = ref.watch(barraDelJefeProvider);
  if (barra is BarraNube) return barra.eventos();
  return ref.read(eventosRepositoryProvider).getAll();
});

/// Las fiestas que la cajera puede elegir: con precios en este equipo y por hacer. Se
/// vuelve a leer cuando baja algo de la nube: en una tablet recién preparada, los
/// precios llegan después de abrir esto.
///
/// Más las que ya pasaron donde la cajera tiene su caja abierta en este equipo
/// (revisión final de la 6.9.0): así la puede cerrar. **Y las que ya pasaron con cajas
/// abiertas de su noche, de cualquiera** ([FiestasQueSiguen], 25-nov-2026): la fiesta
/// sigue a la vista de la cajera y de la encargada hasta que se cierra la última caja de
/// esa noche, aunque pase el mediodía.
final fiestasDeLaBarraProvider = FutureProvider<List<Evento>>((ref) async {
  ref.watch(operationalSyncRevisionProvider);
  final eventos = await ref.watch(eventosDeLaBarraProvider.future);
  final conPrecio = await ref.read(barraDeLaCajaProvider).fiestasConPrecio();
  // Se cuenta acá, no se toma de [fiestasQueSiguenProvider]: volver a leer la lista
  // tiene que ver la caja recién cerrada.
  final siguen = await _queSiguen(ref);
  return fiestasParaLaBarra(
    eventos,
    conPrecio,
    // En hora de Argentina: la noche de una caja se cuenta así (26-nov-2026).
    ArTime.toAr(ref.read(relojDeLaBarraProvider)()),
    conCajaAbierta: {...siguen.conSuCaja, ...siguen.conCajasDeSuNoche},
  );
});

/// Por qué una fiesta que ya pasó sigue en la lista de la barra de este equipo.
class FiestasQueSiguen {
  /// Donde quien entró tiene su caja abierta en este equipo (de la noche que sea).
  final Set<String> conSuCaja;

  /// Donde quedan cajas abiertas **de su noche**, de cualquiera (`quedanCajasDeSuNoche`):
  /// una caja de prueba de otro día que quedó abierta no cuenta.
  final Set<String> conCajasDeSuNoche;

  const FiestasQueSiguen({this.conSuCaja = const {}, this.conCajasDeSuNoche = const {}});
}

/// Las fiestas que ya pasaron y siguen a la vista en la barra de este equipo, con el
/// porqué (la pantalla lo dice en cada una). Solo mira las que tienen precios y ya no
/// están "por delante".
final fiestasQueSiguenProvider = FutureProvider<FiestasQueSiguen>((ref) async {
  ref.watch(operationalSyncRevisionProvider);
  return _queSiguen(ref);
});

Future<FiestasQueSiguen> _queSiguen(Ref ref) async {
  final operador = ref.watch(appRoleProvider).operador;
  final eventos = await ref.watch(eventosDeLaBarraProvider.future);
  final barra = ref.read(barraDeLaCajaProvider);
  final conPrecio = await barra.fiestasConPrecio();
  final ahora = ArTime.toAr(ref.read(relojDeLaBarraProvider)());
  final porDelante = {for (final e in fiestasParaLaBarra(eventos, conPrecio, ahora)) e.id};
  final conSuCaja = <String>{};
  final deSuNoche = <String>{};
  for (final e in eventos) {
    if (porDelante.contains(e.id) || !conPrecio.contains(e.id)) continue;
    try {
      if (operador != null &&
          await barra.cajaAbierta(eventoId: e.id, operadorId: operador.id) != null) {
        conSuCaja.add(e.id);
      }
      if (quedanCajasDeSuNoche(await barra.cajasAbiertas(e.id), e.fechaEvento)) {
        deSuNoche.add(e.id);
      }
    } catch (_) {
      // Si no se puede leer, la lista sale como siempre.
    }
  }
  return FiestasQueSiguen(conSuCaja: conSuCaja, conCajasDeSuNoche: deSuNoche);
}

/// La impresora de este equipo, una sola mientras dure la app: se conecta sola a la
/// recordada.
final impresoraDeLaBarraProvider = Provider<ImpresoraBluetooth>(
  (ref) => ImpresoraBluetooth(CanalUniversalBle(), recordada: const ImpresoraRecordada()),
);

/// Por dónde salen los papeles de la barra. Los tests lo reemplazan por uno en memoria.
final papelDeLaBarraProvider = Provider<PapelDeLaBarra>(
  (ref) => PapelPorBluetooth(ref.watch(impresoraDeLaBarraProvider)),
);

/// Sube ya una venta recién guardada, si hay internet: así el jefe la ve enseguida.
/// Sin internet queda en la cola y sube sola al volver. Los tests lo reemplazan.
final subirVentaProvider = Provider<Future<void> Function(VentaBarra venta)>((ref) {
  return (venta) async {
    if (ref.read(connectivityServiceProvider).currentStatus == AppConnectivity.offline) return;
    try {
      await ref.read(subidaInmediataProvider).subir(
            tabla: 'barra_ventas',
            registroId: venta.id,
            desde: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
          );
    } catch (_) {}
  };
});

/// Sube ya una fila de la barra que no es una venta (una anulación, un vale que salió),
/// si hay internet: así el jefe la ve enseguida, y una anulación llega a la puerta. Sin
/// internet queda en la cola. **En la web no hace nada:** `BarraNube` ya escribió en la
/// nube, y acá no hay cola. Los tests lo reemplazan.
final subirDeLaBarraProvider =
    Provider<Future<void> Function(String tabla, String registroId)>((ref) {
  if (ref.watch(enLaWebProvider)) return (tabla, registroId) async {};
  return (tabla, registroId) async {
    if (ref.read(connectivityServiceProvider).currentStatus == AppConnectivity.offline) return;
    try {
      await ref.read(subidaInmediataProvider).subir(
            tabla: tabla,
            registroId: registroId,
            desde: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
          );
    } catch (_) {}
  };
});

/// **Antes de que BARRA arme sola una fiesta** (el arranque, lo que le falta), lo de la
/// barra y el precio de lista se bajan de la nube: así se decide con lo que tiene la nube y no
/// con lo de este equipo (8-dic-2026, `docs/SPEC_subir_sin_pisar_2026-12-08.md`). Devuelve si
/// bajó todo.
///
/// Es null salvo en la app (`main.dart` lo reemplaza con [bajarAntesDelArranqueDeLaApp]):
/// ninguna prueba ni ventana de prueba le pide nada a la nube.
final bajarAntesDelArranqueProvider = Provider<Future<bool> Function()?>((ref) => null);

/// El de verdad: el motor de este equipo. En la web no hace falta: `BarraNube` lee la nube.
Future<bool> Function()? bajarAntesDelArranqueDeLaApp(Ref ref) {
  if (ref.watch(enLaWebProvider)) return null;
  return () => ref.read(syncEngineProvider).bajarParaElArranque();
}

/// **Antes de pagarle a un proveedor**, lo vendido y lo pagado se bajan de la nube
/// (8-dic-2026): que lo que se le debe esté completo. Null salvo en la app (`main.dart` lo
/// reemplaza con [bajarParaPagarDeLaApp]): ninguna prueba ni ventana le pide nada a la nube.
final bajarParaPagarProvider = Provider<Future<bool> Function()?>((ref) => null);

Future<bool> Function()? bajarParaPagarDeLaApp(Ref ref) {
  if (ref.watch(enLaWebProvider)) return null;
  return () => ref.read(syncEngineProvider).bajarParaPagar();
}

/// Le pregunta a la nube por los pasos de cierre (`barra_cierres`) y los deja en este
/// equipo. Lo usa la tablet que espera el OK de la encargada, cada unos segundos y solo
/// mientras espera (`SyncEngine.bajarCierresDeLaBarra`). Sin internet no hace nada, y en
/// la web tampoco: ahí no hay base. Los tests lo reemplazan.
final bajarCierresDeLaBarraProvider = Provider<Future<void> Function()>((ref) {
  if (ref.watch(enLaWebProvider)) return () async {};
  return () async {
    try {
      await ref.read(syncEngineProvider).bajarCierresDeLaBarra();
    } catch (_) {}
  };
});

/// Guarda un papel de la barra como PDF de 58 mm (`PapelPdf`, con las letras de la app)
/// y lo entrega: en Windows con el menú de ver o guardar, en Android para compartir. Los
/// tests lo reemplazan.
typedef GuardarPdfDeLaBarra = Future<void> Function(
  List<LineaTicket> lineas, {
  required String titulo,
  required String nombre,
  BuildContext? context,
});

final guardarPdfDeLaBarraProvider = Provider<GuardarPdfDeLaBarra>((ref) {
  return (lineas, {required titulo, required nombre, context}) async {
    final bytes = await PapelPdf.armar(
      lineas,
      titulo: titulo,
      fuentes: await PdfService.fuentesOutfit(),
    );
    if (context != null && !context.mounted) return;
    await PdfService.entregarPdf(bytes, nombre, context: context);
  };
});

/// Con qué se pone al día la barra en este equipo. Los tests lo reemplazan.
final accesosBarraProvider = Provider<AccesosBarra>((ref) {
  final barra = ref.watch(barraDeLaCajaProvider);
  final motor = ref.watch(syncEngineProvider);
  return AccesosBarra(
    bajar: motor.bajarParaLaBarra,
    contarFiestas: () async => (await barra.fiestasConPrecio()).length,
    contarSinSubir: barra.ventasSinSubir,
    // Todo lo de la barra en la cola, no solo las ventas: "Todo subido" tiene que ser cierto.
    contarPendientes: ref.watch(barraDeEsteEquipoProvider).pendientesDeLaBarra,
    // Los PIN en este equipo (5-dic-2026): sin ellos, sin internet nadie entra.
    contarOperadores: () async => (await ref.read(operadoresCajaRepositoryProvider).listar(soloActivos: true)).length,
    // La comprobación final con la nube (6-dic-2026): solo en la app.
    // Con la marca de lo entregado a la central (10-dic-2026): desde la primera entrega.
    comprobar: switch (ref.watch(comprobacionConLaNubeProvider)) {
      null => null,
      final c => () => comprobarConLaMarca(c),
    },
    entregoSinComprobar: EntregadoALaCentral.pendiente,
  );
});

/// "Lista para trabajar sin internet" de la barra: se pone al día mientras la cajera
/// tiene abierta su pantalla, y sigue a la conexión.
final puestaAlDiaBarraProvider = Provider.autoDispose<PuestaAlDiaBarra>((ref) {
  final conexion = ref.watch(connectivityServiceProvider);
  // "Con internet" es que **la nube contesta** (6-dic-2026), no "hay wifi": con el wifi
  // de la barra sin internet (el campo) se dice "Sin internet", no "subiendo".
  final puesta = PuestaAlDiaBarra(
    accesos: ref.watch(accesosBarraProvider),
    hayInternet: conexion.currentStatus == AppConnectivity.online,
  );
  unawaited(puesta.arrancar());
  final sub = conexion.stream.listen(
    (estado) => puesta.conexion(estado == AppConnectivity.online),
  );
  // Lo que escribe este equipo se vuelve a contar enseguida (la cuenta no corre sola).
  final escrituras = ref.watch(avisoALaRedProvider).escrituras;
  void escribio() => puesta.escribio();
  escrituras.addListener(escribio);
  ref.onDispose(() {
    sub.cancel();
    escrituras.removeListener(escribio);
    puesta.dispose();
  });
  return puesta;
});

/// Con qué arranca el recargo de un cobro: **el que puso el jefe para la fiesta**
/// (decidido el 3-nov; en 0, apagado) y, si no lo puso, el último que usó el equipo.
/// La cajera lo puede cambiar en ese cobro; el siguiente vuelve a arrancar acá.
({bool prendido, double pct}) recargoDeArranque(
  RecargoBarra? deLaFiesta,
  ({bool prendido, double pct}) recordado,
) {
  if (deLaFiesta == null) return recordado;
  if (deLaFiesta.prendido) return (prendido: true, pct: deLaFiesta.pct);
  return (prendido: false, pct: recordado.pct);
}

/// El recargo por transferencia como lo dejó este equipo la última vez: prendido o no,
/// y el porcentaje. Vale cuando el jefe no puso el de la fiesta ([recargoDeArranque]);
/// la primera vez, 5 %.
class RecargoRecordado {
  static const _prendido = 'barra.recargo.prendido';
  static const _pct = 'barra.recargo.pct';
  static const pctDeArranque = 5.0;

  const RecargoRecordado();

  Future<({bool prendido, double pct})> leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (
        prendido: p.getBool(_prendido) ?? true,
        pct: p.getDouble(_pct) ?? pctDeArranque,
      );
    } catch (_) {
      return (prendido: true, pct: pctDeArranque);
    }
  }

  Future<void> guardar({required bool prendido, required double pct}) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prendido, prendido);
      await p.setDouble(_pct, pct);
    } catch (_) {}
  }
}

final recargoRecordadoProvider = Provider<RecargoRecordado>((ref) => const RecargoRecordado());
