import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../main.dart' show supabaseProvider;
import '../datos/barra_local.dart';
import 'comprobacion_con_la_nube.dart';
import 'subida_de_lo_de_otros.dart';

/// **La comprobación final con la nube** de este equipo (6-dic-2026). Es null salvo en la
/// app (`main.dart` la reemplaza con [comprobacionDeLaApp]): ninguna prueba ni ventana de
/// prueba le pide nada a la nube.
final comprobacionConLaNubeProvider = Provider<ComprobacionConLaNube?>((ref) => null);

/// La de verdad: la base del equipo y Supabase. En la web no hay base: no se comprueba.
ComprobacionConLaNube? comprobacionDeLaApp(Ref ref) {
  if (kIsWeb) return null;
  return ComprobacionConLaNube(aca: BarraLocal(), nube: NubeParaComprobarSupabase(ref.watch(supabaseProvider)));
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
