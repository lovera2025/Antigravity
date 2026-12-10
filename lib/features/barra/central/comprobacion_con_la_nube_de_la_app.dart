import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../main.dart' show supabaseProvider;
import '../datos/barra_local.dart';
import 'comprobacion_con_la_nube.dart';
import 'subida_de_lo_de_otros.dart';

/// **La comprobación final con la nube** de este equipo (6-dic-2026). Es null salvo en la
/// app (`main.dart` la reemplaza con [comprobacionDeLaApp]): ninguna prueba ni ventana de
/// prueba le pide nada a la nube.
final comprobacionConLaNubeProvider = Provider<ComprobacionConLaNube?>((ref) => null);

/// La de verdad: la base del equipo y Supabase. En la web no hay base: no se comprueba.
///
/// **Y la red por si el celu se pierde** (10-dic-2026): si esta tablet le entregó algo a la
/// central ([EntregadoALaCentral]), cada vez que vuelve internet compara lo de sus cajas con
/// la nube y vuelve a encolar lo que falte ([comprobarLoEntregado]).
ComprobacionConLaNube? comprobacionDeLaApp(Ref ref) {
  if (kIsWeb) return null;
  final comprobacion =
      ComprobacionConLaNube(aca: BarraLocal(), nube: NubeParaComprobarSupabase(ref.watch(supabaseProvider)));
  final conectividad = ref.watch(connectivityServiceProvider);
  final escucha = conectividad.stream.listen((estado) {
    if (estado == AppConnectivity.online) unawaited(comprobarLoEntregado(comprobacion));
  });
  ref.onDispose(() => unawaited(escucha.cancel()));
  if (conectividad.currentStatus == AppConnectivity.online) unawaited(comprobarLoEntregado(comprobacion));
  return comprobacion;
}

/// **Esta tablet le entregó algo a la central y todavía no lo comparó con la nube**
/// (10-dic-2026, "las tablets le pasan todo al celu y el celu sube"). Lo que la central
/// tiene sale de la cola de la tablet: si el celu se pierde o se rompe antes de subir, la
/// próxima vez que la tablet tenga internet se compara con la nube y sube ella lo que falte.
///
/// Guarda **desde cuándo** (la primera entrega sin comparar: se mira desde ahí, aunque
/// pasen días) y **cuántas veces** se entregó (si hubo una entrega mientras se comparaba,
/// la marca queda). Se anota **antes** de sacar nada de la cola.
class EntregadoALaCentral {
  EntregadoALaCentral._();

  static const _desde = 'barra_entregado_desde_v1';
  static const _veces = 'barra_entregado_veces_v1';

  static Future<void> anotar({DateTime? ahora}) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString(_desde) == null) {
        await p.setString(_desde, (ahora ?? DateTime.now()).toUtc().toIso8601String());
      }
      await p.setInt(_veces, (p.getInt(_veces) ?? 0) + 1);
    } catch (e) {
      debugPrint('No se pudo anotar que se entregó algo a la central: $e');
    }
  }

  /// La marca: desde cuándo y cuántas veces. Null: nada entregado sin comparar.
  static Future<({DateTime desde, int veces})?> leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      final desde = DateTime.tryParse(p.getString(_desde) ?? '');
      if (desde == null) return null;
      return (desde: desde, veces: p.getInt(_veces) ?? 0);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> pendiente() async => await leer() != null;

  /// Saca la marca **solo si no hubo otra entrega** desde que se leyó ([veces]).
  static Future<void> sacarSiNoCambio(int veces) async {
    try {
      final p = await SharedPreferences.getInstance();
      if ((p.getInt(_veces) ?? 0) != veces) return;
      await p.remove(_desde);
      await p.remove(_veces);
    } catch (_) {}
  }
}

/// **Compara con la nube lo de este equipo, con la marca de [EntregadoALaCentral]**: desde
/// la primera entrega sin comparar (o los últimos 3 días, lo que sea antes) y, si salió
/// bien, saca la marca (si no hubo otra entrega mientras tanto). Lo usan la vuelta de
/// VENDER (la cola quedó en cero) y la red por si el celu se pierde. Tira como
/// [ComprobacionConLaNube.comprobar].
Future<ResultadoDeLaComprobacion> comprobarConLaMarca(ComprobacionConLaNube comprobacion, {DateTime? ahora}) async {
  final marca = await EntregadoALaCentral.leer();
  final tresDias = (ahora ?? DateTime.now()).subtract(ComprobacionConLaNube.cuantoAtras);
  final desde = marca == null || marca.desde.isAfter(tresDias) ? tresDias : marca.desde;
  final r = await comprobacion.comprobar(desde: desde);
  if (marca != null) await EntregadoALaCentral.sacarSiNoCambio(marca.veces);
  return r;
}

var _comprobandoLoEntregado = false;

/// Si quedó la marca de [EntregadoALaCentral]: compara con la nube y vuelve a encolar lo
/// que falte (sube solo). Solo con internet; si la nube no contesta, la marca queda para
/// la próxima.
Future<void> comprobarLoEntregado(ComprobacionConLaNube comprobacion) async {
  if (_comprobandoLoEntregado || !await EntregadoALaCentral.pendiente()) return;
  _comprobandoLoEntregado = true;
  try {
    final r = await comprobarConLaMarca(comprobacion);
    if (r.volvieronASubir > 0) {
      debugPrint('Barra: ${r.volvieronASubir} filas entregadas a la central no estaban en la nube; vuelven a subir');
    }
  } catch (e) {
    debugPrint('Barra: no se pudo comparar con la nube lo entregado a la central: $e');
  } finally {
    _comprobandoLoEntregado = false;
  }
}

/// La nube de verdad para la comprobación final ([ComprobacionConLaNube], 6-dic-2026):
/// solo lee.
class NubeParaComprobarSupabase implements NubeParaComprobar {
  NubeParaComprobarSupabase(this._supabase);

  final SupabaseClient _supabase;

  /// De a 100 ids por pedido (van en la dirección) y de a 1000 filas por respuesta.
  static const _ids = 100, _pagina = 1000;

  @override
  Future<Map<String, Map<String, Object?>>> cajas(Iterable<String> ids) async {
    final r = <String, Map<String, Object?>>{};
    final lista = ids.toList();
    for (var i = 0; i < lista.length; i += _ids) {
      final tanda = lista.sublist(i, i + _ids > lista.length ? lista.length : i + _ids);
      final filas = await _supabase.from('barra_cajas').select(columnasDeLaCaja.join(',')).inFilter('id', tanda);
      for (final f in filas) {
        if (f['id'] case final String id) r[id] = Map<String, Object?>.from(f);
      }
    }
    return r;
  }

  @override
  Future<Set<String>> idsQueTiene(String tabla, Iterable<String> ids) async {
    final r = <String>{};
    final lista = ids.toList();
    for (var i = 0; i < lista.length; i += _ids) {
      final tanda = lista.sublist(i, i + _ids > lista.length ? lista.length : i + _ids);
      final filas = await _supabase.from(tabla).select('id').inFilter('id', tanda);
      for (final f in filas) {
        if (f['id'] case final String id) r.add(id);
      }
    }
    return r;
  }

  @override
  Future<Set<String>> idsDeLasCajas(String tabla, Iterable<String> cajas) async {
    final r = <String>{};
    final lista = cajas.toList();
    for (var i = 0; i < lista.length; i += _ids) {
      final tanda = lista.sublist(i, i + _ids > lista.length ? lista.length : i + _ids);
      for (var desde = 0;; desde += _pagina) {
        // `order` va siempre con `ascending: true`: sin eso el paquete ordena al revés.
        final filas = await _supabase
            .from(tabla)
            .select('id')
            .inFilter('caja_barra_id', tanda)
            .order('id', ascending: true)
            .range(desde, desde + _pagina - 1);
        for (final f in filas) {
          if (f['id'] case final String id) r.add(id);
        }
        if (filas.length < _pagina) break;
      }
    }
    return r;
  }
}
