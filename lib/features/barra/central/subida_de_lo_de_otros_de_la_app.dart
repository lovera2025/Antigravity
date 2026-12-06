import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/sync_engine.dart';
import '../../../main.dart' show supabaseProvider;
import '../providers/barra_del_jefe_provider.dart';
import 'subida_de_lo_de_otros.dart';
import 'subidor_de_lo_de_otros.dart';

/// La nube de verdad para [SubidaDeLoDeOtros]: Supabase, con la misma limpieza de cada
/// fila que usa el motor al subir lo propio ([SyncEngine.filaParaLaNube]).
class NubeDeLaSubidaSupabase implements NubeDeLaSubida {
  NubeDeLaSubidaSupabase(this._supabase, this._limpiar);

  final SupabaseClient _supabase;
  final Map<String, dynamic> Function(String tabla, Map<String, dynamic> fila) _limpiar;

  /// La nube devuelve de a 1000 filas.
  static const _pagina = 1000;

  List<Map<String, dynamic>> _limpias(String tabla, List<Map<String, Object?>> filas) =>
      [for (final f in filas) _limpiar(tabla, Map<String, dynamic>.from(f))];

  /// Con "ignorar duplicados" la nube devuelve solo las que agregó (6-dic-2026): las que
  /// ya estaban se releen y se comparan antes de confirmarlas.
  @override
  Future<Set<String>> agregarSinPisar(String tabla, List<Map<String, Object?>> filas) async {
    if (filas.isEmpty) return const {};
    final agregadas = await _supabase
        .from(tabla)
        .upsert(_limpias(tabla, filas), ignoreDuplicates: true)
        .select('id');
    return {
      for (final f in agregadas)
        if (f['id'] case final String id) id,
    };
  }

  @override
  Future<Map<String, Map<String, Object?>>> porId(String tabla, Iterable<String> ids) async {
    final todas = <String, Map<String, Object?>>{};
    final lista = ids.toList();
    // De a 100: la lista de ids va en la dirección del pedido.
    for (var i = 0; i < lista.length; i += 100) {
      final tanda = lista.sublist(i, i + 100 > lista.length ? lista.length : i + 100);
      final filas = await _supabase.from(tabla).select().inFilter('id', tanda);
      for (final f in filas) {
        final id = f['id'];
        if (id is String) todas[id] = Map<String, Object?>.from(f);
      }
    }
    return todas;
  }

  @override
  Map<String, Object?> limpia(String tabla, Map<String, Object?> fila) =>
      _limpiar(tabla, Map<String, dynamic>.from(fila));

  @override
  Future<void> poner(String tabla, List<Map<String, Object?>> filas) async {
    if (filas.isEmpty) return;
    await _supabase.from(tabla).upsert(_limpias(tabla, filas));
  }

  @override
  Future<Map<String, Map<String, Object?>>> deLaFiesta(String tabla, String eventoId, List<String> columnas) async {
    final todas = <String, Map<String, Object?>>{};
    for (var desde = 0;; desde += _pagina) {
      // `order` va siempre con `ascending: true`: sin eso el paquete ordena al revés.
      final filas = await _supabase
          .from(tabla)
          .select(columnas.join(','))
          .eq('evento_id', eventoId)
          .order('id', ascending: true)
          .range(desde, desde + _pagina - 1);
      for (final f in filas) {
        final id = f['id'];
        if (id is String) todas[id] = Map<String, Object?>.from(f);
      }
      if (filas.length < _pagina) return todas;
    }
  }
}

/// Las fiestas con lo de otros equipos por subir, en las preferencias de este equipo.
class MarcaDeLoDeOtrosGuardada implements MarcaDeLoDeOtros {
  const MarcaDeLoDeOtrosGuardada();

  static const _clave = 'barra_lo_de_otros_por_subir';

  @override
  Future<Set<String>> fiestas() async {
    final p = await SharedPreferences.getInstance();
    return {...?p.getStringList(_clave)};
  }

  @override
  Future<void> poner(String eventoId) async {
    final p = await SharedPreferences.getInstance();
    final ya = {...?p.getStringList(_clave)};
    if (ya.add(eventoId)) await p.setStringList(_clave, ya.toList());
  }

  @override
  Future<void> sacar(String eventoId) async {
    final p = await SharedPreferences.getInstance();
    final ya = {...?p.getStringList(_clave)};
    if (ya.remove(eventoId)) await p.setStringList(_clave, ya.toList());
  }
}

/// **El que sube lo de los otros equipos de la barra** en este equipo: uno solo por app,
/// vivo mientras la app esté abierta. **Sin reemplazo es null** (no hace nada): lo pone
/// la app al arrancar (`main.dart`, con [subidorDeLaApp]), así ninguna ventana de prueba ni
/// test le pide nada a la nube ni abre la base sin quererlo. En la web no hay (no hay base
/// ni central).
final subidorDeLoDeOtrosProvider = Provider<SubidorDeLoDeOtros?>((ref) => null);

/// El de verdad: la base del equipo, Supabase y las preferencias. Vuelve a subir lo
/// marcado cuando vuelve internet.
SubidorDeLoDeOtros? subidorDeLaApp(Ref ref) {
  if (kIsWeb) return null;
  final conectividad = ref.watch(connectivityServiceProvider);
  final motor = ref.watch(syncEngineProvider);
  final subidor = SubidorDeLoDeOtros(
    barra: ref.watch(barraDeEsteEquipoProvider),
    nube: NubeDeLaSubidaSupabase(ref.watch(supabaseProvider), motor.filaParaLaNube),
    marca: const MarcaDeLoDeOtrosGuardada(),
    hayInternet: () => conectividad.currentStatus == AppConnectivity.online,
  );
  final escucha = conectividad.stream.listen((estado) {
    if (estado == AppConnectivity.online) unawaited(subidor.alVolverInternet());
  });
  ref.onDispose(() {
    unawaited(escucha.cancel());
    subidor.cerrar();
  });
  return subidor;
}
